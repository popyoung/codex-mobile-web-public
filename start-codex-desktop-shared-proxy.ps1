param(
    [string]$CodexDesktopExe = "",
    [string]$MuxCommand = "",
    [string]$MuxScript = "",
    [string]$RealCodexExe = "",
    [string]$ProxyUrl = "",
    [string]$ProxyTestUrl = "",
    [int]$ProxyEnvTtlSec = 60,
    [switch]$ForceRestartMux,
    [switch]$NoMuxKeepAlive,
    [switch]$SkipNtfy,
    [switch]$NoProxy,
    [switch]$SetAllProxy,
    [switch]$PrintOnly
)

$ErrorActionPreference = "Stop"

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$runtimeRoot = if ($env:CODEX_MOBILE_RUNTIME_DIR) { $env:CODEX_MOBILE_RUNTIME_DIR } else { Join-Path $scriptRoot ".runtime" }
New-Item -ItemType Directory -Force -Path $runtimeRoot | Out-Null

function Read-LocalRuntimeConfig {
    param([string]$RuntimeRoot)

    $configFile = Join-Path $RuntimeRoot "local-config.json"
    if (-not (Test-Path -LiteralPath $configFile)) {
        return $null
    }

    try {
        return Get-Content -LiteralPath $configFile -Raw | ConvertFrom-Json
    } catch {
        Write-Warning "Failed to read local runtime config: $($_.Exception.Message)"
        return $null
    }
}

function Get-ConfigValue {
    param(
        [object]$Config,
        [string]$Name
    )

    if (-not $Config) {
        return $null
    }
    $property = $Config.PSObject.Properties[$Name]
    if (-not $property) {
        return $null
    }
    return $property.Value
}

function Test-Truthy {
    param([object]$Value)

    return [string]$Value -match '^(1|true|yes|on)$'
}

function Add-NoProxyEntry {
    param(
        [ref]$Entries,
        [string]$Value
    )

    $text = [string]$Value
    foreach ($part in $text.Split(",")) {
        $entry = $part.Trim()
        if (-not [string]::IsNullOrWhiteSpace($entry) -and $Entries.Value -notcontains $entry) {
            $Entries.Value += $entry
        }
    }
}

function Add-NoProxyEntries {
    param(
        [ref]$Entries,
        [object]$Value
    )

    if ($null -eq $Value) {
        return
    }
    if ($Value -is [System.Array]) {
        foreach ($item in $Value) {
            Add-NoProxyEntry -Entries $Entries -Value ([string]$item)
        }
        return
    }
    Add-NoProxyEntry -Entries $Entries -Value ([string]$Value)
}

function Add-NoProxyHostFromUrl {
    param(
        [ref]$Entries,
        [string]$Url
    )

    if ([string]::IsNullOrWhiteSpace($Url)) {
        return
    }
    try {
        $uri = [System.Uri]$Url
    } catch {
        return
    }
    if ([string]::IsNullOrWhiteSpace($uri.Host)) {
        return
    }
    Add-NoProxyEntry -Entries $Entries -Value $uri.Host
    if ($uri.Port -gt 0) {
        Add-NoProxyEntry -Entries $Entries -Value "$($uri.Host):$($uri.Port)"
    }
}

function Get-NtfyNoProxyEntries {
    param([string]$RuntimeRoot)

    $entries = @()
    $configFile = $env:CODEX_MOBILE_NOTIFY_CONFIG_FILE
    if ([string]::IsNullOrWhiteSpace($configFile)) {
        $configFile = Join-Path $RuntimeRoot "notify.json"
    }

    $config = $null
    if (Test-Path -LiteralPath $configFile) {
        try {
            $config = Get-Content -LiteralPath $configFile -Raw | ConvertFrom-Json
        } catch {
            $config = $null
        }
    }

    Add-NoProxyHostFromUrl -Entries ([ref]$entries) -Url $env:CODEX_MOBILE_NTFY_URL
    Add-NoProxyHostFromUrl -Entries ([ref]$entries) -Url $env:CODEX_MOBILE_NTFY_SERVER
    if ($config) {
        Add-NoProxyHostFromUrl -Entries ([ref]$entries) -Url ([string](Get-ConfigValue -Config $config -Name "ntfyUrl"))
        Add-NoProxyHostFromUrl -Entries ([ref]$entries) -Url ([string](Get-ConfigValue -Config $config -Name "topicUrl"))
        Add-NoProxyHostFromUrl -Entries ([ref]$entries) -Url ([string](Get-ConfigValue -Config $config -Name "url"))
        Add-NoProxyHostFromUrl -Entries ([ref]$entries) -Url ([string](Get-ConfigValue -Config $config -Name "ntfyServer"))
        Add-NoProxyHostFromUrl -Entries ([ref]$entries) -Url ([string](Get-ConfigValue -Config $config -Name "server"))
    }

    return $entries
}

function Resolve-DesktopProxySettings {
    param(
        [string]$RuntimeRoot,
        [string]$ProxyUrl,
        [string]$ProxyTestUrl,
        [switch]$NoProxy,
        [switch]$SetAllProxy
    )

    if ($NoProxy) {
        return [pscustomobject]@{ Enabled = $false }
    }

    $config = Read-LocalRuntimeConfig -RuntimeRoot $RuntimeRoot
    $url = $ProxyUrl
    if ([string]::IsNullOrWhiteSpace($url)) {
        $url = $env:CODEX_MOBILE_PROXY_URL
    }
    if ([string]::IsNullOrWhiteSpace($url)) {
        $url = [string](Get-ConfigValue -Config $config -Name "proxyUrl")
    }
    $url = [string]$url
    if ([string]::IsNullOrWhiteSpace($url)) {
        return [pscustomobject]@{ Enabled = $false }
    }

    try {
        $uri = [System.Uri]$url
    } catch {
        throw "Invalid proxy URL: $url"
    }
    if ($uri.Scheme -ne "http" -and $uri.Scheme -ne "https") {
        throw "Proxy URL must use http or https: $url"
    }

    $testUrl = $ProxyTestUrl
    if ([string]::IsNullOrWhiteSpace($testUrl)) {
        $testUrl = $env:CODEX_MOBILE_PROXY_TEST_URL
    }
    if ([string]::IsNullOrWhiteSpace($testUrl)) {
        $testUrl = [string](Get-ConfigValue -Config $config -Name "proxyTestUrl")
    }
    if ([string]::IsNullOrWhiteSpace($testUrl)) {
        $testUrl = "https://api.openai.com/v1/models"
    }

    $noProxyEntries = @()
    Add-NoProxyEntry -Entries ([ref]$noProxyEntries) -Value "localhost,127.0.0.1,::1,192.168.1.100"
    Add-NoProxyEntries -Entries ([ref]$noProxyEntries) -Value $env:CODEX_MOBILE_NO_PROXY
    Add-NoProxyEntries -Entries ([ref]$noProxyEntries) -Value (Get-ConfigValue -Config $config -Name "noProxy")
    Add-NoProxyEntries -Entries ([ref]$noProxyEntries) -Value (Get-ConfigValue -Config $config -Name "proxyNoProxy")
    foreach ($entry in (Get-NtfyNoProxyEntries -RuntimeRoot $RuntimeRoot)) {
        Add-NoProxyEntry -Entries ([ref]$noProxyEntries) -Value $entry
    }

    $setAll = $SetAllProxy.IsPresent `
        -or (Test-Truthy $env:CODEX_MOBILE_SET_ALL_PROXY) `
        -or (Test-Truthy (Get-ConfigValue -Config $config -Name "setAllProxy"))

    return [pscustomobject]@{
        Enabled = $true
        Url = $url
        TestUrl = $testUrl
        SetAllProxy = $setAll
        NoProxy = ($noProxyEntries -join ",")
    }
}

function Test-ProxyReady {
    param(
        [Parameter(Mandatory = $true)][string]$ProxyUrl,
        [Parameter(Mandatory = $true)][string]$TestUrl
    )

    try {
        $response = Invoke-WebRequest -Uri $TestUrl -Proxy $ProxyUrl -UseBasicParsing -TimeoutSec 8 -Method Get
        $status = [int]$response.StatusCode
        return $status -ge 200 -and $status -lt 500 -and $status -ne 407
    } catch {
        $response = $_.Exception.Response
        if ($response -and $response.StatusCode) {
            $status = [int]$response.StatusCode
            return $status -ge 200 -and $status -lt 500 -and $status -ne 407
        }
        return $false
    }
}

function Wait-ProxyReady {
    param(
        [Parameter(Mandatory = $true)][string]$ProxyUrl,
        [Parameter(Mandatory = $true)][string]$TestUrl
    )

    while (-not (Test-ProxyReady -ProxyUrl $ProxyUrl -TestUrl $TestUrl)) {
        Write-Host "Proxy is not ready: $ProxyUrl -> $TestUrl. Waiting 5 seconds; press Ctrl+C to stop."
        Start-Sleep -Seconds 5
    }
}

function Get-UserEnvironmentValueInfo {
    param([string]$Name)

    $property = Get-ItemProperty -Path "HKCU:\Environment" -Name $Name -ErrorAction SilentlyContinue
    $exists = $false
    $value = ""
    if ($property -and $property.PSObject.Properties[$Name]) {
        $exists = $true
        $value = [string]$property.$Name
    }
    return [pscustomobject]@{
        Exists = $exists
        Value = $value
    }
}

function Get-ProcessEnvironmentValueInfo {
    param([string]$Name)

    $value = [Environment]::GetEnvironmentVariable($Name, "Process")
    return [pscustomobject]@{
        Exists = $null -ne $value
        Value = [string]$value
    }
}

function Set-UserEnvironmentValue {
    param(
        [string]$Name,
        [string]$Value
    )

    $null = & reg.exe add "HKCU\Environment" /v $Name /t REG_SZ /d $Value /f
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to set user environment variable: $Name"
    }
}

function Remove-UserEnvironmentValue {
    param([string]$Name)

    $null = & reg.exe delete "HKCU\Environment" /v $Name /f
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to delete user environment variable: $Name"
    }
}

function Merge-NoProxyForLaunch {
    param(
        [string]$ExistingValue,
        [string]$LaunchValue
    )

    $entries = @()
    Add-NoProxyEntries -Entries ([ref]$entries) -Value $ExistingValue
    Add-NoProxyEntries -Entries ([ref]$entries) -Value $LaunchValue
    return $entries -join ","
}

function Apply-TemporaryProxyUserEnvironment {
    param([object]$Settings)

    $variables = @(
        [pscustomobject]@{ Name = "HTTP_PROXY"; Value = $Settings.Url },
        [pscustomobject]@{ Name = "HTTPS_PROXY"; Value = $Settings.Url }
    )
    if ($Settings.SetAllProxy) {
        $variables += [pscustomobject]@{ Name = "ALL_PROXY"; Value = $Settings.Url }
    }

    $noProxyUserInfo = Get-UserEnvironmentValueInfo -Name "NO_PROXY"
    $noProxyProcessInfo = Get-ProcessEnvironmentValueInfo -Name "NO_PROXY"
    $existingNoProxy = Merge-NoProxyForLaunch -ExistingValue $noProxyUserInfo.Value -LaunchValue $noProxyProcessInfo.Value
    $noProxyValue = Merge-NoProxyForLaunch -ExistingValue $existingNoProxy -LaunchValue $Settings.NoProxy
    $variables += [pscustomobject]@{ Name = "NO_PROXY"; Value = $noProxyValue }

    $snapshot = @()
    foreach ($variable in $variables) {
        $userInfo = if ($variable.Name -eq "NO_PROXY") { $noProxyUserInfo } else { Get-UserEnvironmentValueInfo -Name $variable.Name }
        $processInfo = if ($variable.Name -eq "NO_PROXY") { $noProxyProcessInfo } else { Get-ProcessEnvironmentValueInfo -Name $variable.Name }
        $snapshot += [pscustomobject]@{
            Name = $variable.Name
            UserExisted = $userInfo.Exists
            UserOriginalValue = $userInfo.Value
            ProcessExisted = $processInfo.Exists
            ProcessOriginalValue = $processInfo.Value
            AppliedValue = [string]$variable.Value
        }
        Set-Item -Path "Env:\$($variable.Name)" -Value ([string]$variable.Value)
        Set-UserEnvironmentValue -Name $variable.Name -Value ([string]$variable.Value)
    }

    return $snapshot
}

function Restore-TemporaryProxyUserEnvironment {
    param([object[]]$Snapshot)

    foreach ($item in $Snapshot) {
        $current = Get-UserEnvironmentValueInfo -Name $item.Name
        if ($current.Exists -and $current.Value -ne $item.AppliedValue) {
            Write-Warning "Skipping user environment restore for $($item.Name) because it changed after launch."
        } elseif ($item.UserExisted) {
            Set-UserEnvironmentValue -Name $item.Name -Value $item.UserOriginalValue
        } elseif ($current.Exists) {
            Remove-UserEnvironmentValue -Name $item.Name
        }

        if ($item.ProcessExisted) {
            Set-Item -Path "Env:\$($item.Name)" -Value $item.ProcessOriginalValue
        } else {
            Remove-Item -Path "Env:\$($item.Name)" -ErrorAction SilentlyContinue
        }
    }
}

function Test-MuxEndpointReady {
    param([string]$EndpointFile)

    if (-not (Test-Path -LiteralPath $EndpointFile)) {
        return $false
    }

    try {
        $endpoint = Get-Content -LiteralPath $EndpointFile -Raw | ConvertFrom-Json
    } catch {
        return $false
    }

    $pidValue = 0
    try {
        $pidValue = [int]$endpoint.pid
    } catch {
        return $false
    }
    if ($pidValue -le 0) {
        return $false
    }

    return $null -ne (Get-Process -Id $pidValue -ErrorAction SilentlyContinue)
}

function Wait-MuxEndpointReady {
    param(
        [string]$EndpointFile,
        [int]$TimeoutSec
    )

    $deadline = [DateTime]::UtcNow.AddSeconds([Math]::Max(1, $TimeoutSec))
    while ([DateTime]::UtcNow -lt $deadline) {
        if (Test-MuxEndpointReady -EndpointFile $EndpointFile) {
            Write-Host "Mux endpoint is ready: $EndpointFile"
            return $true
        }
        Start-Sleep -Milliseconds 500
    }

    Write-Warning "Timed out waiting for mux endpoint: $EndpointFile"
    return $false
}

function SharedLauncherArguments {
    $arguments = @{}
    if (-not [string]::IsNullOrWhiteSpace($CodexDesktopExe)) { $arguments.CodexDesktopExe = $CodexDesktopExe }
    if (-not [string]::IsNullOrWhiteSpace($MuxCommand)) { $arguments.MuxCommand = $MuxCommand }
    if (-not [string]::IsNullOrWhiteSpace($MuxScript)) { $arguments.MuxScript = $MuxScript }
    if (-not [string]::IsNullOrWhiteSpace($RealCodexExe)) { $arguments.RealCodexExe = $RealCodexExe }
    if ($ForceRestartMux) { $arguments.ForceRestartMux = $true }
    if ($NoMuxKeepAlive) { $arguments.NoMuxKeepAlive = $true }
    if ($SkipNtfy) { $arguments.SkipNtfy = $true }
    if ($PrintOnly) { $arguments.PrintOnly = $true }
    return $arguments
}

$sharedLauncher = Join-Path $scriptRoot "start-codex-desktop-shared.ps1"
if (-not (Test-Path -LiteralPath $sharedLauncher)) {
    throw "Shared launcher not found: $sharedLauncher"
}

$sharedArgs = SharedLauncherArguments
if ($PrintOnly) {
    & $sharedLauncher @sharedArgs
    return
}

$proxySettings = Resolve-DesktopProxySettings `
    -RuntimeRoot $runtimeRoot `
    -ProxyUrl $ProxyUrl `
    -ProxyTestUrl $ProxyTestUrl `
    -NoProxy:$NoProxy `
    -SetAllProxy:$SetAllProxy

$muxRuntimeDir = Join-Path $runtimeRoot "app-server-mux"
$endpointFile = if ($env:CODEX_MUX_ENDPOINT_FILE) { $env:CODEX_MUX_ENDPOINT_FILE } else { Join-Path $muxRuntimeDir "endpoint.json" }

$proxySnapshot = $null
try {
    if ($proxySettings.Enabled) {
        Write-Host "Waiting for proxy: $($proxySettings.Url)"
        Wait-ProxyReady -ProxyUrl $proxySettings.Url -TestUrl $proxySettings.TestUrl
        Write-Host "Temporarily setting user proxy environment for Codex Desktop."
        $proxySnapshot = Apply-TemporaryProxyUserEnvironment -Settings $proxySettings
        Write-Host "  HTTP_PROXY=$($proxySettings.Url)"
        Write-Host "  HTTPS_PROXY=$($proxySettings.Url)"
        if ($proxySettings.SetAllProxy) {
            Write-Host "  ALL_PROXY=$($proxySettings.Url)"
        }
        Write-Host "  NO_PROXY=$env:NO_PROXY"
    }

    & $sharedLauncher @sharedArgs

    if ($proxySnapshot) {
        $ttl = [Math]::Max(1, $ProxyEnvTtlSec)
        Write-Host "Proxy environment will be restored when mux endpoint is ready, or after $ttl seconds."
        $null = Wait-MuxEndpointReady -EndpointFile $endpointFile -TimeoutSec $ttl
    }
} finally {
    if ($proxySnapshot) {
        Restore-TemporaryProxyUserEnvironment -Snapshot $proxySnapshot
        Write-Host "Temporary proxy environment restored."
    }
}
