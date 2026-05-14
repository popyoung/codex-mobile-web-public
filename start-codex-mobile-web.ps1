param(
    [string]$HostAddress = "0.0.0.0",
    [int]$Port = 8787,
    [string]$CodexExe = "",
    [string]$NodeExe = "",
    [switch]$Https,
    [string]$HttpsPfxFile = "",
    [string]$HttpsPassphraseFile = "",
    [string]$HttpsCertFile = "",
    [string]$HttpsKeyFile = "",
    [switch]$RequireSharedAppServer,
    [switch]$NoAuth
)

$ErrorActionPreference = "Stop"

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$runtimeRoot = if ($env:CODEX_MOBILE_RUNTIME_DIR) { $env:CODEX_MOBILE_RUNTIME_DIR } else { Join-Path $scriptRoot ".runtime" }
$runtimeCodexExe = Join-Path $runtimeRoot "codex.exe"
New-Item -ItemType Directory -Force -Path $runtimeRoot | Out-Null

if ([string]::IsNullOrWhiteSpace($CodexExe)) {
    if (Test-Path -LiteralPath $runtimeCodexExe) {
        $CodexExe = $runtimeCodexExe
    } else {
        $CodexExe = "codex"
    }
}

if (($CodexExe -match '[\\/]') -and -not (Test-Path -LiteralPath $CodexExe)) {
    throw "Codex executable not found: $CodexExe"
}

if ([string]::IsNullOrWhiteSpace($NodeExe)) {
    if (-not [string]::IsNullOrWhiteSpace($env:CODEX_MOBILE_NODE_EXE)) {
        $NodeExe = $env:CODEX_MOBILE_NODE_EXE
    } else {
        $NodeExe = "node"
    }
}

if (($NodeExe -match '[\\/]') -and -not (Test-Path -LiteralPath $NodeExe)) {
    throw "Node executable not found: $NodeExe"
}

$nodeVersion = (& $NodeExe --version 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($nodeVersion)) {
    throw "Failed to run Node executable: $NodeExe"
}
if ($nodeVersion -notmatch '^v?(\d+)') {
    throw "Failed to parse Node version from: $nodeVersion"
}
if ([int]$Matches[1] -lt 22) {
    throw "Node.js >= 22 is required; $NodeExe reports $nodeVersion"
}

$env:CODEX_MOBILE_HOST = $HostAddress
$env:CODEX_MOBILE_PORT = [string]$Port
$env:CODEX_MOBILE_CODEX_EXE = $CodexExe
$env:CODEX_MOBILE_NODE_EXE = $NodeExe
if ($Https) {
    $defaultHttpsPfxFile = Join-Path (Join-Path $runtimeRoot "https") "codex-mobile-web.pfx"
    $hasCustomHttpsMaterial = -not [string]::IsNullOrWhiteSpace($HttpsPfxFile) -or (
        -not [string]::IsNullOrWhiteSpace($HttpsCertFile) -and -not [string]::IsNullOrWhiteSpace($HttpsKeyFile)
    )
    if (-not $hasCustomHttpsMaterial -and -not (Test-Path -LiteralPath $defaultHttpsPfxFile)) {
        $certScript = Join-Path (Join-Path $scriptRoot "scripts") "new-local-https-cert.ps1"
        if (-not (Test-Path -LiteralPath $certScript)) {
            throw "HTTPS certificate generator not found: $certScript"
        }
        & $certScript -RuntimeDir $runtimeRoot
        if (-not $?) {
            throw "HTTPS certificate generation failed."
        }
    }
    $env:CODEX_MOBILE_HTTPS = "1"
    if (-not [string]::IsNullOrWhiteSpace($HttpsPfxFile)) {
        $env:CODEX_MOBILE_HTTPS_PFX_FILE = $HttpsPfxFile
    }
    if (-not [string]::IsNullOrWhiteSpace($HttpsPassphraseFile)) {
        $env:CODEX_MOBILE_HTTPS_PASSPHRASE_FILE = $HttpsPassphraseFile
    }
    if (-not [string]::IsNullOrWhiteSpace($HttpsCertFile)) {
        $env:CODEX_MOBILE_HTTPS_CERT_FILE = $HttpsCertFile
    }
    if (-not [string]::IsNullOrWhiteSpace($HttpsKeyFile)) {
        $env:CODEX_MOBILE_HTTPS_KEY_FILE = $HttpsKeyFile
    }
}
if ($RequireSharedAppServer) {
    $env:CODEX_MOBILE_REQUIRE_SHARED_APP_SERVER = "1"
}
if ($NoAuth) {
    $env:CODEX_MOBILE_DISABLE_AUTH = "1"
}

$scheme = if ($Https) { "https" } else { "http" }
Write-Host "Starting Codex Mobile Web on ${scheme}://$HostAddress`:$Port"
Write-Host "Codex exe: $CodexExe"
Write-Host "Node exe: $NodeExe ($nodeVersion)"
if ($Https) {
    Write-Host "HTTPS runtime directory: $(Join-Path $runtimeRoot "https")"
}
if ($RequireSharedAppServer) {
    Write-Host "Shared app-server is required; managed fallback is disabled."
}
$oldErrorActionPreference = $ErrorActionPreference
try {
    $ErrorActionPreference = "Continue"
    & $NodeExe (Join-Path $scriptRoot "server.js")
} finally {
    $ErrorActionPreference = $oldErrorActionPreference
}
