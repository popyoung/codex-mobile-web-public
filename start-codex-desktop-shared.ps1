param(
    [string]$CodexDesktopExe = "",
    [string]$CodexBundledCliExe = "",
    [string]$CodexSandboxSetupExe = "",
    [string]$MuxCommand = "",
    [string]$MuxScript = "",
    [string]$RealCodexExe = "",
    [string]$MuxProxyUrl = "",
    [string]$MuxNoProxy = "",
    [switch]$MuxSetAllProxy,
    [string]$ProfileId = "",
    [string]$CodexHome = "",
    [switch]$ForceRestartMux,
    [switch]$NoMuxKeepAlive,
    [switch]$SkipNtfy,
    [switch]$PrintOnly
)

$ErrorActionPreference = "Stop"

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$runtimeRoot = if ($env:CODEX_MOBILE_RUNTIME_DIR) { $env:CODEX_MOBILE_RUNTIME_DIR } else { Join-Path $scriptRoot ".runtime" }
$runtimeCodexBin = Join-Path $runtimeRoot "codex-bin"
$runtimeCodexExe = Join-Path $runtimeCodexBin "codex.exe"
New-Item -ItemType Directory -Force -Path $runtimeRoot | Out-Null

function Resolve-CodexExecutable {
    param(
        [string]$RuntimeCodexExe,
        [string]$RequestedCodexExe
    )

    if (-not [string]::IsNullOrWhiteSpace($RequestedCodexExe)) {
        return $RequestedCodexExe
    }
    if (-not [string]::IsNullOrWhiteSpace($env:CODEX_MUX_CODEX_EXE)) {
        return $env:CODEX_MUX_CODEX_EXE
    }
    if (-not [string]::IsNullOrWhiteSpace($env:CODEX_MOBILE_CODEX_EXE)) {
        return $env:CODEX_MOBILE_CODEX_EXE
    }

    $candidates = @()
    $localBin = Join-Path $env:LOCALAPPDATA "OpenAI\Codex\bin"
    if (Test-Path -LiteralPath $localBin) {
        $candidates += Get-ChildItem -LiteralPath $localBin -Recurse -Filter "codex.exe" -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $RuntimeCodexExe) {
        $candidates += Get-Item -LiteralPath $RuntimeCodexExe
    }
    $selected = $candidates |
        Where-Object { $_ -and $_.FullName -and (Test-Path -LiteralPath $_.FullName) } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if ($selected -and $selected.FullName) {
        return $selected.FullName
    }
    return "codex"
}

function Resolve-CodexHomeFromProfile {
    param(
        [string]$RequestedProfileId,
        [string]$RequestedCodexHome,
        [string]$RuntimePath,
        [string]$UserProfilePath
    )

    if (-not [string]::IsNullOrWhiteSpace($RequestedCodexHome)) {
        return [System.IO.Path]::GetFullPath($RequestedCodexHome)
    }

    $profile = if ([string]::IsNullOrWhiteSpace($RequestedProfileId)) { "default" } else { $RequestedProfileId.Trim().ToLowerInvariant() }
    if ($profile -eq "default") {
        return (Join-Path $UserProfilePath ".codex")
    }
    if ($profile -eq "current" -or $profile -eq "previous") {
        return (Join-Path (Join-Path $UserProfilePath ".codex-homes") $profile)
    }

    $storePath = Join-Path $RuntimePath "codex-profiles.json"
    if (Test-Path -LiteralPath $storePath) {
        try {
            $store = Get-Content -LiteralPath $storePath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($item in @($store.profiles)) {
                if ([string]$item.id -eq $profile -and -not [string]::IsNullOrWhiteSpace([string]$item.codexHome)) {
                    return [System.IO.Path]::GetFullPath([string]$item.codexHome)
                }
            }
        } catch {
            throw "Failed to read Codex profile store ${storePath}: $($_.Exception.Message)"
        }
    }

    throw "Unknown Codex profile '$RequestedProfileId'. Use default/current/previous or pass -CodexHome."
}

function Normalize-PathKey {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        return ""
    }
    return ([System.IO.Path]::GetFullPath($Path).TrimEnd("\")).ToLowerInvariant()
}

function Backup-ProfileAuthFiles {
    param(
        [string]$CodexHome,
        [string]$RuntimePath
    )
    if ([string]::IsNullOrWhiteSpace($CodexHome) -or [string]::IsNullOrWhiteSpace($RuntimePath)) {
        return
    }
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $profileName = Split-Path -Leaf ([System.IO.Path]::GetFullPath($CodexHome))
    if ([string]::IsNullOrWhiteSpace($profileName)) {
        $profileName = "default"
    }
    $backupRoot = Join-Path (Join-Path $RuntimePath "profile-auth-backups") $profileName
    $backupDir = Join-Path $backupRoot $timestamp
    foreach ($name in @("auth.json", "config.toml")) {
        $source = Join-Path $CodexHome $name
        if (Test-Path -LiteralPath $source) {
            New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
            Copy-Item -LiteralPath $source -Destination (Join-Path $backupDir $name) -Force
        }
    }
}

function Backup-AndRemove-StatePath {
    param(
        [string]$Path,
        [string]$BackupRoot
    )
    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }
    New-Item -ItemType Directory -Force -Path $BackupRoot | Out-Null
    $name = Split-Path -Leaf $Path
    $destination = Join-Path $BackupRoot $name
    if (Test-Path -LiteralPath $destination) {
        $destination = Join-Path $BackupRoot ("{0}-{1}" -f $name, (Get-Date -Format "HHmmssfff"))
    }
    Move-Item -LiteralPath $Path -Destination $destination -Force
}

function Ensure-LinkedStatePath {
    param(
        [string]$Source,
        [string]$Target,
        [string]$Kind,
        [string]$BackupRoot
    )
    if (-not (Test-Path -LiteralPath $Source)) {
        return
    }
    Backup-AndRemove-StatePath -Path $Target -BackupRoot $BackupRoot
    if ($Kind -eq "Directory") {
        New-Item -ItemType Junction -Path $Target -Target $Source | Out-Null
    } else {
        New-Item -ItemType HardLink -Path $Target -Target $Source | Out-Null
    }
}

function Ensure-SharedProfileState {
    param(
        [string]$ProfilePath,
        [string]$CodexHome,
        [string]$RuntimePath
    )
    if ([string]::IsNullOrWhiteSpace($ProfilePath) -or [string]::IsNullOrWhiteSpace($CodexHome)) {
        return
    }
    $defaultHome = Join-Path $ProfilePath ".codex"
    if ((Normalize-PathKey $CodexHome) -eq (Normalize-PathKey $defaultHome)) {
        return
    }
    if (-not (Test-Path -LiteralPath $defaultHome)) {
        return
    }
    New-Item -ItemType Directory -Force -Path $CodexHome | Out-Null
    Backup-ProfileAuthFiles -CodexHome $CodexHome -RuntimePath $RuntimePath

    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $profileName = Split-Path -Leaf ([System.IO.Path]::GetFullPath($CodexHome))
    $backupRoot = Join-Path (Join-Path $RuntimePath "profile-state-backups") (Join-Path $profileName $timestamp)
    foreach ($item in @(
        @{ Name = ".codex-global-state.json"; Kind = "File" },
        @{ Name = "state_5.sqlite"; Kind = "File" },
        @{ Name = "state_5.sqlite-wal"; Kind = "File" },
        @{ Name = "state_5.sqlite-shm"; Kind = "File" },
        @{ Name = "goals_1.sqlite"; Kind = "File" },
        @{ Name = "goals_1.sqlite-wal"; Kind = "File" },
        @{ Name = "goals_1.sqlite-shm"; Kind = "File" },
        @{ Name = "session_index.jsonl"; Kind = "File" },
        @{ Name = "sessions"; Kind = "Directory" },
        @{ Name = "archived_sessions"; Kind = "Directory" }
    )) {
        Ensure-LinkedStatePath `
            -Source (Join-Path $defaultHome $item.Name) `
            -Target (Join-Path $CodexHome $item.Name) `
            -Kind $item.Kind `
            -BackupRoot $backupRoot
    }
}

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

    & $compiler /nologo /target:winexe /optimize+ "/out:$OutputPath" $SourcePath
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

function Test-SameFile {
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

function Test-CodexCliRuntime {
    param([string]$CodexExe)

    if ([string]::IsNullOrWhiteSpace($CodexExe) -or -not (Test-Path -LiteralPath $CodexExe)) {
        return $false
    }

    $directory = Split-Path -Parent $CodexExe
    foreach ($required in @("codex-command-runner.exe", "codex-windows-sandbox-setup.exe")) {
        if (-not (Test-Path -LiteralPath (Join-Path $directory $required))) {
            return $false
        }
    }

    return $true
}

function Test-SandboxSetupLaunchBlocked {
    param([string]$SetupPath)

    if ([string]::IsNullOrWhiteSpace($SetupPath) -or -not (Test-Path -LiteralPath $SetupPath)) {
        return $false
    }

    $process = $null
    try {
        $startInfo = New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName = $SetupPath
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $process = [System.Diagnostics.Process]::Start($startInfo)
        if ($process -and -not $process.WaitForExit(2000)) {
            $process.Kill()
        }
        return $false
    } catch [System.ComponentModel.Win32Exception] {
        return ($_.Exception.NativeErrorCode -eq 5 -or $_.Exception.NativeErrorCode -eq 740)
    } catch {
        return $false
    } finally {
        if ($process) {
            $process.Dispose()
        }
    }
}

$selectedCodexHome = Resolve-CodexHomeFromProfile -RequestedProfileId $ProfileId -RequestedCodexHome $CodexHome -RuntimePath $runtimeRoot -UserProfilePath $env:USERPROFILE
if (-not (Test-Path -LiteralPath $selectedCodexHome)) {
    New-Item -ItemType Directory -Force -Path $selectedCodexHome | Out-Null
}
Ensure-SharedProfileState -ProfilePath $env:USERPROFILE -CodexHome $selectedCodexHome -RuntimePath $runtimeRoot

$realCodexExeRequested = -not [string]::IsNullOrWhiteSpace($RealCodexExe)
$RealCodexExe = Resolve-CodexExecutable -RuntimeCodexExe $runtimeCodexExe -RequestedCodexExe $RealCodexExe

function Resolve-CodexSandboxSetupPath {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDirectory,
        [string]$ExplicitSandboxSetupPath
    )

    if (-not [string]::IsNullOrWhiteSpace($ExplicitSandboxSetupPath)) {
        if (-not (Test-Path -LiteralPath $ExplicitSandboxSetupPath)) {
            throw "Codex sandbox setup helper not found: $ExplicitSandboxSetupPath"
        }
        return $ExplicitSandboxSetupPath
    }

    $bundledSetup = Join-Path $SourceDirectory "codex-windows-sandbox-setup.exe"
    if (-not (Test-Path -LiteralPath $bundledSetup)) {
        throw "Codex sandbox setup helper not found: $bundledSetup"
    }

    if (-not (Test-SandboxSetupLaunchBlocked -SetupPath $bundledSetup)) {
        return $bundledSetup
    }

    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $localSetup = Join-Path $env:LOCALAPPDATA "OpenAI\Codex\bin\codex-windows-sandbox-setup.exe"
        if ((Test-Path -LiteralPath $localSetup) -and -not (Test-SandboxSetupLaunchBlocked -SetupPath $localSetup)) {
            Write-Host "Using non-elevating Codex sandbox setup helper: $localSetup"
            return $localSetup
        }
    }

    Write-Warning "Bundled Codex sandbox setup helper may require package context or elevation; using it because no non-elevating helper was found."
    return $bundledSetup
}

function Sync-CodexCliRuntime {
    param(
        [Parameter(Mandatory = $true)][string]$SourcePath,
        [Parameter(Mandatory = $true)][string]$DestinationDirectory,
        [string]$SandboxSetupPath
    )

    if (-not (Test-Path -LiteralPath $SourcePath)) {
        throw "Codex bundled CLI not found: $SourcePath"
    }

    if (-not (Test-CodexCliRuntime -CodexExe $SourcePath)) {
        throw "Codex bundled CLI runtime is incomplete: $SourcePath"
    }

    $sourceDirectory = Split-Path -Parent $SourcePath
    New-Item -ItemType Directory -Force -Path $DestinationDirectory | Out-Null

    $files = @(
        "codex.exe",
        "codex-command-runner.exe",
        "node.exe",
        "node_repl.exe",
        "rg.exe"
    )
    foreach ($file in $files) {
        $sourceFile = Join-Path $sourceDirectory $file
        if (-not (Test-Path -LiteralPath $sourceFile)) {
            continue
        }
        $destinationFile = Join-Path $DestinationDirectory $file
        if (-not (Test-SameFile -SourcePath $sourceFile -DestinationPath $destinationFile)) {
            Copy-Item -LiteralPath $sourceFile -Destination $destinationFile -Force
        }
    }

    $resolvedSandboxSetup = Resolve-CodexSandboxSetupPath -SourceDirectory $sourceDirectory -ExplicitSandboxSetupPath $SandboxSetupPath
    $sandboxSetupDestination = Join-Path $DestinationDirectory "codex-windows-sandbox-setup.exe"
    if (-not (Test-SameFile -SourcePath $resolvedSandboxSetup -DestinationPath $sandboxSetupDestination)) {
        Copy-Item -LiteralPath $resolvedSandboxSetup -Destination $sandboxSetupDestination -Force
    }

    return (Join-Path $DestinationDirectory "codex.exe")
}

function Write-MuxRealCodexPathFile {
    param(
        [Parameter(Mandatory = $true)][string]$MuxCommand,
        [Parameter(Mandatory = $true)][string]$RealCodexExe
    )

    if ([System.IO.Path]::GetExtension($MuxCommand).ToLowerInvariant() -ne ".exe") {
        return
    }

    $sidecar = Join-Path (Split-Path -Parent $MuxCommand) "codex-app-server-mux.real-codex-path"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $sidecar) | Out-Null
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($sidecar, $RealCodexExe, $utf8NoBom)
}

function Write-MuxProxyEnvironmentFile {
    param(
        [Parameter(Mandatory = $true)][string]$MuxCommand,
        [string]$ProxyUrl,
        [string]$NoProxy,
        [switch]$SetAllProxy
    )

    if ([System.IO.Path]::GetExtension($MuxCommand).ToLowerInvariant() -ne ".exe") {
        return
    }

    $sidecar = Join-Path (Split-Path -Parent $MuxCommand) "codex-app-server-mux.proxy-env"
    $entries = @()
    if (-not [string]::IsNullOrWhiteSpace($ProxyUrl)) {
        $entries += "HTTP_PROXY=$ProxyUrl"
        $entries += "HTTPS_PROXY=$ProxyUrl"
        if ($SetAllProxy) {
            $entries += "ALL_PROXY=$ProxyUrl"
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($NoProxy)) {
        $entries += "NO_PROXY=$NoProxy"
    }

    if ($entries.Count -eq 0) {
        Remove-Item -LiteralPath $sidecar -Force -ErrorAction SilentlyContinue
        return
    }

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $sidecar) | Out-Null
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllLines($sidecar, $entries, $utf8NoBom)
}

if ([string]::IsNullOrWhiteSpace($MuxScript)) {
    $MuxScript = Join-Path $scriptRoot "codex-app-server-mux.js"
}

if (-not (Test-Path -LiteralPath $MuxScript)) {
    throw "Mux script not found: $MuxScript"
}

if ([string]::IsNullOrWhiteSpace($MuxCommand)) {
    $MuxCommand = Join-Path $scriptRoot "codex-app-server-mux-win.exe"
}

$muxExtension = [System.IO.Path]::GetExtension($MuxCommand).ToLowerInvariant()
if ($muxExtension -eq ".cmd" -or $muxExtension -eq ".bat") {
    throw "Codex Desktop requires CODEX_CLI_PATH to be a real .exe; use codex-app-server-mux.exe instead of $muxExtension."
}

$muxRuntimeDir = Join-Path $selectedCodexHome "app-server-mux"
$endpointFile = Join-Path $selectedCodexHome "app-server-mux\endpoint.json"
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

if ($muxExtension -eq ".exe") {
    Ensure-MuxShim -SourcePath (Join-Path $scriptRoot "codex-app-server-mux-shim.cs") -OutputPath $MuxCommand
}

if (-not (Test-Path -LiteralPath $MuxCommand)) {
    throw "Mux command not found: $MuxCommand"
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

if ((-not $realCodexExeRequested) -and -not [string]::IsNullOrWhiteSpace($CodexBundledCliExe) -and (Test-Path -LiteralPath $CodexBundledCliExe)) {
    $RealCodexExe = Sync-CodexCliRuntime -SourcePath $CodexBundledCliExe -DestinationDirectory $runtimeCodexBin -SandboxSetupPath $CodexSandboxSetupExe
}
elseif ([string]::IsNullOrWhiteSpace($RealCodexExe)) {
    if ([string]::IsNullOrWhiteSpace($CodexBundledCliExe) -or -not (Test-Path -LiteralPath $CodexBundledCliExe)) {
        throw "Codex CLI runtime not found. Pass -RealCodexExe explicitly, or install/start the Codex Desktop app once."
    }
    $RealCodexExe = Sync-CodexCliRuntime -SourcePath $CodexBundledCliExe -DestinationDirectory $runtimeCodexBin -SandboxSetupPath $CodexSandboxSetupExe
}

if (($RealCodexExe -match '[\\/]') -and -not (Test-Path -LiteralPath $RealCodexExe)) {
    throw "Real Codex executable not found: $RealCodexExe"
}

Write-MuxRealCodexPathFile -MuxCommand $MuxCommand -RealCodexExe $RealCodexExe
Write-MuxProxyEnvironmentFile -MuxCommand $MuxCommand -ProxyUrl $MuxProxyUrl -NoProxy $MuxNoProxy -SetAllProxy:$MuxSetAllProxy
$env:CODEX_CLI_PATH = $MuxCommand
$env:CODEX_MUX_SCRIPT_PATH = $MuxScript
$env:CODEX_MUX_CODEX_EXE = $RealCodexExe
$env:CODEX_HOME = $selectedCodexHome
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
Write-Host "  CODEX_HOME=$env:CODEX_HOME"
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
