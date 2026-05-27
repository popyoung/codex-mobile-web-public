param(
    [string]$CodexDesktopExe = "",
    [string]$CodexBundledCliExe = "",
    [string]$MuxCommand = "",
    [string]$MuxScript = "",
    [string]$RealCodexExe = "",
    [switch]$ForceRestartMux,
    [switch]$NoMuxKeepAlive,
    [switch]$SkipNtfy,
    [switch]$PrintOnly
)

$ErrorActionPreference = "Stop"

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$runtimeRoot = if ($env:CODEX_MOBILE_RUNTIME_DIR) { $env:CODEX_MOBILE_RUNTIME_DIR } else { Join-Path $scriptRoot ".runtime" }
$runtimeCodexExe = Join-Path $runtimeRoot "codex.exe"
New-Item -ItemType Directory -Force -Path $runtimeRoot | Out-Null

function Find-CSharpCompiler {
    $candidates = @(
        (Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"),
        (Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe")
    )

    $pathCompiler = Get-Command "csc.exe" -ErrorAction SilentlyContinue
    if ($pathCompiler -and $pathCompiler.Source) {
        $candidates += $pathCompiler.Source
    }

    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
    }

    return $null
}

function Ensure-MuxShim {
    param(
        [Parameter(Mandatory = $true)][string]$SourcePath,
        [Parameter(Mandatory = $true)][string]$OutputPath
    )

    if (-not (Test-Path -LiteralPath $SourcePath)) {
        throw "Mux shim source not found: $SourcePath"
    }

    $needsBuild = -not (Test-Path -LiteralPath $OutputPath)
    if (-not $needsBuild) {
        $sourceInfo = Get-Item -LiteralPath $SourcePath
        $outputInfo = Get-Item -LiteralPath $OutputPath
        $needsBuild = $sourceInfo.LastWriteTimeUtc -gt $outputInfo.LastWriteTimeUtc
    }

    if (-not $needsBuild) {
        return
    }

    $compiler = Find-CSharpCompiler
    if (-not $compiler) {
        throw "C# compiler not found. Cannot build mux shim exe for CODEX_CLI_PATH."
    }

    & $compiler /nologo /target:exe /optimize+ "/out:$OutputPath" $SourcePath
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to build mux shim exe: $OutputPath"
    }
}

function Test-LocalNtfyNotificationConfig {
    param([string]$RuntimeRoot)

    if ($env:CODEX_MOBILE_NOTIFY_DISABLED -match '^(1|true|yes|on)$') {
        return $false
    }

    $configFile = $env:CODEX_MOBILE_NOTIFY_CONFIG_FILE
    if ([string]::IsNullOrWhiteSpace($configFile)) {
        $configFile = Join-Path $RuntimeRoot "notify.json"
    }

    $config = $null
    if (Test-Path -LiteralPath $configFile) {
        try {
            $config = Get-Content -LiteralPath $configFile -Raw | ConvertFrom-Json
        } catch {
            Write-Warning "Failed to read notification config: $($_.Exception.Message)"
            return $false
        }
    }

    $type = if ($config) { [string]$config.type } else { "" }
    if ($type -and $type.Trim().ToLowerInvariant() -ne "ntfy") {
        return $false
    }

    $directUrl = $env:CODEX_MOBILE_NTFY_URL
    if ([string]::IsNullOrWhiteSpace($directUrl) -and $config) {
        $directUrl = [string]$config.ntfyUrl
    }
    if ([string]::IsNullOrWhiteSpace($directUrl) -and $config) {
        $directUrl = [string]$config.topicUrl
    }
    if ([string]::IsNullOrWhiteSpace($directUrl) -and $config) {
        $directUrl = [string]$config.url
    }

    $serverUrl = $env:CODEX_MOBILE_NTFY_SERVER
    if ([string]::IsNullOrWhiteSpace($serverUrl) -and $config) {
        $serverUrl = [string]$config.ntfyServer
    }
    if ([string]::IsNullOrWhiteSpace($serverUrl) -and $config) {
        $serverUrl = [string]$config.server
    }

    $urlText = $directUrl
    if ([string]::IsNullOrWhiteSpace($urlText)) {
        $urlText = $serverUrl
    }
    if ([string]::IsNullOrWhiteSpace($urlText)) {
        return $false
    }

    try {
        $uri = [System.Uri]$urlText
    } catch {
        Write-Warning "Invalid ntfy URL in notification config."
        return $false
    }

    $localHosts = @(
        "127.0.0.1",
        "localhost",
        "::1",
        $env:COMPUTERNAME,
        "$($env:COMPUTERNAME).local"
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.ToLowerInvariant() }

    $hostName = $uri.Host.ToLowerInvariant()
    if ($localHosts -contains $hostName) {
        return $true
    }

    return $uri.Port -eq 2586 -and ($hostName -like "*.local" -or $hostName -like "*.et.net" -or $hostName -like "*.codex")
}

function Start-LocalNtfyIfConfigured {
    param([string]$RuntimeRoot)

    if ($SkipNtfy) {
        Write-Host "Skipping local ntfy startup because -SkipNtfy was passed."
        return
    }
    if (-not (Test-LocalNtfyNotificationConfig -RuntimeRoot $RuntimeRoot)) {
        return
    }

    $ntfyStartScript = Join-Path $RuntimeRoot "ntfy\start-ntfy-server.ps1"
    if (-not (Test-Path -LiteralPath $ntfyStartScript)) {
        Write-Warning "Local ntfy notification config is enabled, but startup script was not found: $ntfyStartScript"
        return
    }

    try {
        Write-Host "Ensuring local ntfy notification service is running."
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ntfyStartScript
    } catch {
        Write-Warning "Failed to start local ntfy notification service: $($_.Exception.Message)"
    }
}

function Get-CodexDesktopPackagePaths {
    $package = Get-AppxPackage -Name "OpenAI.Codex" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $package -or [string]::IsNullOrWhiteSpace($package.InstallLocation)) {
        return $null
    }

    return [pscustomobject]@{
        DesktopExe = Join-Path $package.InstallLocation "app\Codex.exe"
        BundledCliExe = Join-Path $package.InstallLocation "app\resources\codex.exe"
    }
}

function Get-CodexFileVersion {
    param([string]$Path)

    try {
        $versionInfo = (Get-Item -LiteralPath $Path).VersionInfo
        if (-not [string]::IsNullOrWhiteSpace($versionInfo.ProductVersion)) {
            return [string]$versionInfo.ProductVersion
        }
        if (-not [string]::IsNullOrWhiteSpace($versionInfo.FileVersion)) {
            return [string]$versionInfo.FileVersion
        }
    } catch {
        return ""
    }
    return ""
}

function Test-SameCodexExecutable {
    param(
        [Parameter(Mandatory = $true)][string]$SourcePath,
        [Parameter(Mandatory = $true)][string]$DestinationPath
    )

    if (-not (Test-Path -LiteralPath $DestinationPath)) {
        return $false
    }

    $source = Get-Item -LiteralPath $SourcePath
    $destination = Get-Item -LiteralPath $DestinationPath
    if ($source.Length -ne $destination.Length) {
        return $false
    }

    $sourceVersion = Get-CodexFileVersion -Path $SourcePath
    $destinationVersion = Get-CodexFileVersion -Path $DestinationPath
    if (-not [string]::IsNullOrWhiteSpace($sourceVersion) -or -not [string]::IsNullOrWhiteSpace($destinationVersion)) {
        return $sourceVersion -eq $destinationVersion
    }

    return $source.LastWriteTimeUtc -eq $destination.LastWriteTimeUtc
}

function Sync-CodexBundledCli {
    param(
        [Parameter(Mandatory = $true)][string]$SourcePath,
        [Parameter(Mandatory = $true)][string]$DestinationPath
    )

    if (-not (Test-Path -LiteralPath $SourcePath)) {
        throw "Codex bundled CLI not found: $SourcePath"
    }

    if (Test-SameCodexExecutable -SourcePath $SourcePath -DestinationPath $DestinationPath) {
        return $DestinationPath
    }

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $DestinationPath) | Out-Null
    Copy-Item -LiteralPath $SourcePath -Destination $DestinationPath -Force
    return $DestinationPath
}

if ([string]::IsNullOrWhiteSpace($MuxScript)) {
    $MuxScript = Join-Path $scriptRoot "codex-app-server-mux.js"
}

if (-not (Test-Path -LiteralPath $MuxScript)) {
    throw "Mux script not found: $MuxScript"
}

if ([string]::IsNullOrWhiteSpace($MuxCommand)) {
    $MuxCommand = Join-Path $runtimeRoot "codex-app-server-mux.exe"
}

$muxExtension = [System.IO.Path]::GetExtension($MuxCommand).ToLowerInvariant()
if ($muxExtension -eq ".cmd" -or $muxExtension -eq ".bat") {
    throw "Codex Desktop requires CODEX_CLI_PATH to be a real .exe; use codex-app-server-mux.exe instead of $muxExtension."
}

if ($muxExtension -eq ".exe") {
    Ensure-MuxShim -SourcePath (Join-Path $scriptRoot "codex-app-server-mux-shim.cs") -OutputPath $MuxCommand
}

if (-not (Test-Path -LiteralPath $MuxCommand)) {
    throw "Mux command not found: $MuxCommand"
}

$muxRuntimeDir = Join-Path $runtimeRoot "app-server-mux"
$endpointFile = Join-Path $muxRuntimeDir "endpoint.json"
if ($ForceRestartMux) {
    if (Test-Path -LiteralPath $endpointFile) {
        try {
            $endpoint = Get-Content -LiteralPath $endpointFile -Raw | ConvertFrom-Json
            $muxPid = [int]($endpoint.pid)
            if ($muxPid -gt 0) {
                $muxProcess = Get-Process -Id $muxPid -ErrorAction SilentlyContinue
                if ($muxProcess) {
                    Write-Host "Stopping existing mux PID $muxPid before launch."
                    Stop-Process -Id $muxPid -Force
                    Start-Sleep -Milliseconds 800
                }
            }
        } catch {
            Write-Warning "Failed to stop existing mux from endpoint file: $($_.Exception.Message)"
        }
        Remove-Item -LiteralPath $endpointFile -Force -ErrorAction SilentlyContinue
    }
}

$packagePaths = $null
if ([string]::IsNullOrWhiteSpace($CodexDesktopExe) -or [string]::IsNullOrWhiteSpace($CodexBundledCliExe)) {
    $packagePaths = Get-CodexDesktopPackagePaths
}

if ([string]::IsNullOrWhiteSpace($CodexDesktopExe) -and $packagePaths -and (Test-Path -LiteralPath $packagePaths.DesktopExe)) {
    $CodexDesktopExe = $packagePaths.DesktopExe
}

if ([string]::IsNullOrWhiteSpace($CodexDesktopExe) -or -not (Test-Path -LiteralPath $CodexDesktopExe)) {
    throw "Codex Desktop executable not found. Pass -CodexDesktopExe explicitly."
}

if ([string]::IsNullOrWhiteSpace($CodexBundledCliExe) -and $packagePaths -and (Test-Path -LiteralPath $packagePaths.BundledCliExe)) {
    $CodexBundledCliExe = $packagePaths.BundledCliExe
}

if ([string]::IsNullOrWhiteSpace($CodexBundledCliExe)) {
    $candidate = Join-Path (Split-Path -Parent $CodexDesktopExe) "resources\codex.exe"
    if (Test-Path -LiteralPath $candidate) {
        $CodexBundledCliExe = $candidate
    }
}

if ([string]::IsNullOrWhiteSpace($RealCodexExe)) {
    if ([string]::IsNullOrWhiteSpace($CodexBundledCliExe) -or -not (Test-Path -LiteralPath $CodexBundledCliExe)) {
        throw "Codex bundled CLI not found. Pass -RealCodexExe explicitly, or install/start the Codex Desktop app once."
    }
    $RealCodexExe = Sync-CodexBundledCli -SourcePath $CodexBundledCliExe -DestinationPath $runtimeCodexExe
}

if (($RealCodexExe -match '[\\/]') -and -not (Test-Path -LiteralPath $RealCodexExe)) {
    throw "Real Codex executable not found: $RealCodexExe"
}

$env:CODEX_CLI_PATH = $MuxCommand
$env:CODEX_MUX_SCRIPT_PATH = $MuxScript
$env:CODEX_MUX_CODEX_EXE = $RealCodexExe
$env:CODEX_MOBILE_RUNTIME_DIR = $runtimeRoot
$env:CODEX_MUX_RUNTIME_DIR = $muxRuntimeDir
$env:CODEX_MUX_ENDPOINT_FILE = $endpointFile
if ($NoMuxKeepAlive) {
    Remove-Item Env:\CODEX_MUX_KEEP_ALIVE -ErrorAction SilentlyContinue
} else {
    $env:CODEX_MUX_KEEP_ALIVE = "1"
}
$nodeCommand = Get-Command "node.exe" -ErrorAction SilentlyContinue
if ($nodeCommand -and $nodeCommand.Source) {
    $env:CODEX_MUX_NODE_EXE = $nodeCommand.Source
}

Write-Host "Codex Desktop shared app-server launch environment:"
Write-Host "  CODEX_CLI_PATH=$env:CODEX_CLI_PATH"
Write-Host "  CODEX_MUX_SCRIPT_PATH=$env:CODEX_MUX_SCRIPT_PATH"
Write-Host "  CODEX_MUX_CODEX_EXE=$env:CODEX_MUX_CODEX_EXE"
if ($env:CODEX_MUX_NODE_EXE) {
    Write-Host "  CODEX_MUX_NODE_EXE=$env:CODEX_MUX_NODE_EXE"
}
Write-Host "  CODEX_MUX_KEEP_ALIVE=$env:CODEX_MUX_KEEP_ALIVE"
Write-Host "  Endpoint file: $endpointFile"

if ($PrintOnly) {
    return
}

Start-LocalNtfyIfConfigured -RuntimeRoot $runtimeRoot
Start-Process -FilePath $CodexDesktopExe -WorkingDirectory (Split-Path -Parent $CodexDesktopExe)
