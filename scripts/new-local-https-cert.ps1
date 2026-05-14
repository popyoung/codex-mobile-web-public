param(
    [string]$RuntimeDir = "",
    [string[]]$DnsName = @(),
    [string[]]$IpAddress = @(),
    [int]$ValidYears = 3,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $scriptDir
if ([string]::IsNullOrWhiteSpace($RuntimeDir)) {
    $RuntimeDir = Join-Path $repoRoot ".runtime"
}

$httpsDir = Join-Path $RuntimeDir "https"
$pfxPath = Join-Path $httpsDir "codex-mobile-web.pfx"
$passphrasePath = Join-Path $httpsDir "codex-mobile-web.pfx.pass"
$caCerPath = Join-Path $httpsDir "codex-mobile-local-ca.cer"
$rootPfxPath = Join-Path $httpsDir "codex-mobile-local-ca.pfx"
$configPath = Join-Path $httpsDir "https-config.json"

New-Item -ItemType Directory -Force -Path $httpsDir | Out-Null

if (-not $Force -and
    (Test-Path -LiteralPath $pfxPath) -and
    (Test-Path -LiteralPath $passphrasePath) -and
    (Test-Path -LiteralPath $caCerPath)) {
    [ordered]@{
        reused = $true
        httpsDir = $httpsDir
        pfxFile = $pfxPath
        passphraseFile = $passphrasePath
        caCertificate = $caCerPath
    } | ConvertTo-Json -Depth 4
    return
}

function Add-UniqueText {
    param(
        [System.Collections.Generic.List[string]]$List,
        [string]$Value
    )
    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text)) {
        return
    }
    $text = $text.Trim()
    if (-not $List.Contains($text)) {
        $List.Add($text)
    }
}

function New-RandomBase64Text {
    param([int]$Bytes = 32)
    $buffer = New-Object byte[] $Bytes
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $rng.GetBytes($buffer)
    } finally {
        $rng.Dispose()
    }
    [Convert]::ToBase64String($buffer).TrimEnd("=")
}

function Get-LocalIPv4Addresses {
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($adapter in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($adapter.OperationalStatus -ne [System.Net.NetworkInformation.OperationalStatus]::Up) {
            continue
        }
        foreach ($addr in $adapter.GetIPProperties().UnicastAddresses) {
            if ($addr.Address.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
                continue
            }
            $text = $addr.Address.ToString()
            if ($text.StartsWith("169.254.")) {
                continue
            }
            Add-UniqueText -List $out -Value $text
        }
    }
    $out.ToArray()
}

$dnsNames = New-Object System.Collections.Generic.List[string]
Add-UniqueText -List $dnsNames -Value "localhost"
Add-UniqueText -List $dnsNames -Value $env:COMPUTERNAME
if (-not [string]::IsNullOrWhiteSpace($env:COMPUTERNAME)) {
    Add-UniqueText -List $dnsNames -Value "$($env:COMPUTERNAME).local"
}
foreach ($name in $DnsName) {
    Add-UniqueText -List $dnsNames -Value $name
}

$ipAddresses = New-Object System.Collections.Generic.List[string]
Add-UniqueText -List $ipAddresses -Value "127.0.0.1"
foreach ($addr in (Get-LocalIPv4Addresses)) {
    Add-UniqueText -List $ipAddresses -Value $addr
}
foreach ($addr in $IpAddress) {
    Add-UniqueText -List $ipAddresses -Value $addr
}

$notBefore = [DateTimeOffset]::UtcNow.AddDays(-1)
$notAfter = [DateTimeOffset]::UtcNow.AddYears([Math]::Max(1, $ValidYears))
$hashName = [System.Security.Cryptography.HashAlgorithmName]::SHA256
$padding = [System.Security.Cryptography.RSASignaturePadding]::Pkcs1

$rootKey = [System.Security.Cryptography.RSA]::Create(3072)
$serverKey = [System.Security.Cryptography.RSA]::Create(2048)
try {
    $rootRequest = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
        "CN=Codex Mobile Local HTTPS Root",
        $rootKey,
        $hashName,
        $padding
    )
    $rootRequest.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($true, $false, 0, $true)
    )
    $rootRequest.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new(
            [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::KeyCertSign -bor
            [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::CrlSign -bor
            [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::DigitalSignature,
            $true
        )
    )
    $rootRequest.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509SubjectKeyIdentifierExtension]::new($rootRequest.PublicKey, $false)
    )
    $rootCert = $rootRequest.CreateSelfSigned($notBefore, $notAfter)

    $serverRequest = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
        "CN=Codex Mobile Web",
        $serverKey,
        $hashName,
        $padding
    )
    $sanBuilder = [System.Security.Cryptography.X509Certificates.SubjectAlternativeNameBuilder]::new()
    foreach ($name in $dnsNames) {
        $sanBuilder.AddDnsName($name)
    }
    foreach ($addr in $ipAddresses) {
        $sanBuilder.AddIpAddress([System.Net.IPAddress]::Parse($addr))
    }
    $serverRequest.CertificateExtensions.Add($sanBuilder.Build())
    $serverRequest.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($false, $false, 0, $true)
    )
    $serverRequest.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new(
            [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::DigitalSignature -bor
            [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::KeyEncipherment,
            $true
        )
    )
    $eku = [System.Security.Cryptography.OidCollection]::new()
    [void]$eku.Add([System.Security.Cryptography.Oid]::new("1.3.6.1.5.5.7.3.1"))
    $serverRequest.CertificateExtensions.Add(
        [System.Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]::new($eku, $false)
    )

    $serial = New-Object byte[] 16
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $rng.GetBytes($serial)
    } finally {
        $rng.Dispose()
    }
    $serial[0] = $serial[0] -band 0x7F

    $serverPublicCert = $serverRequest.Create($rootCert, $notBefore, $notAfter, $serial)
    $serverCert = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::CopyWithPrivateKey(
        $serverPublicCert,
        $serverKey
    )
    $passphrase = New-RandomBase64Text -Bytes 32

    [System.IO.File]::WriteAllBytes($caCerPath, $rootCert.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Cert))
    [System.IO.File]::WriteAllBytes($rootPfxPath, $rootCert.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $passphrase))
    [System.IO.File]::WriteAllBytes($pfxPath, $serverCert.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $passphrase))
    Set-Content -LiteralPath $passphrasePath -Value $passphrase -Encoding ASCII

    [ordered]@{
        generatedAt = (Get-Date).ToString("o")
        httpsDir = $httpsDir
        pfxFile = $pfxPath
        passphraseFile = $passphrasePath
        caCertificate = $caCerPath
        rootPfxFile = $rootPfxPath
        dnsNames = $dnsNames.ToArray()
        ipAddresses = $ipAddresses.ToArray()
        validUntil = $notAfter.ToString("o")
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $configPath -Encoding UTF8

    Get-Content -LiteralPath $configPath -Raw
} finally {
    if ($rootKey) {
        $rootKey.Dispose()
    }
    if ($serverKey) {
        $serverKey.Dispose()
    }
}
