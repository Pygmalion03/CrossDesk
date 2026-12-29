<#
.SYNOPSIS
    Creates and manages pinned mutual-TLS 1.2 certificates for CrossDesk on Windows.

.DESCRIPTION
    1. Generates a self-signed RSA-2048 server certificate in Cert:\CurrentUser\My
       (CN=CrossDesk Windows Server, Server Authentication EKU) and exports its
       public DER certificate to %LOCALAPPDATA%\CrossDesk\Pairing\CrossDeskServer.cer.
    2. Optionally validates and imports CrossDeskClient.cer generated on macOS.
    3. Prints SHA-256 fingerprints and pairing readiness status.

.EXAMPLE
    .\windows\scripts\pair-windows.ps1
    .\windows\scripts\pair-windows.ps1 -ClientCertPath C:\Transfer\CrossDeskClient.cer
    .\windows\scripts\pair-windows.ps1 -Status
    .\windows\scripts\pair-windows.ps1 -ForceRegenerate
#>

[CmdletBinding()]
param(
    [string]$ClientCertPath = "",

    [string]$PairingDir = "",

    [int]$ValidDays = 1825,

    [switch]$ForceRegenerate,

    [switch]$Status
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($PairingDir)) {
    $PairingDir = Join-Path $env:LOCALAPPDATA "CrossDesk\Pairing"
}

$serverCerPath = Join-Path $PairingDir "CrossDeskServer.cer"
$clientCerPath = Join-Path $PairingDir "CrossDeskClient.cer"

function Get-CertSha256([System.Security.Cryptography.X509Certificates.X509Certificate2]$cert) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = $sha.ComputeHash($cert.RawData)
        return (($hash | ForEach-Object { $_.ToString("X2") }) -join ":")
    } finally {
        $sha.Dispose()
    }
}

function Find-MatchingStoreCert([byte[]]$derBytes) {
    $certs = Get-ChildItem -Path "Cert:\CurrentUser\My" -ErrorAction SilentlyContinue
    foreach ($c in $certs) {
        if ($c.HasPrivateKey -and $c.RawData.Length -eq $derBytes.Length) {
            $match = $true
            for ($i = 0; $i -lt $derBytes.Length; $i++) {
                if ($c.RawData[$i] -ne $derBytes[$i]) {
                    $match = $false
                    break
                }
            }
            if ($match) {
                return $c
            }
        }
    }
    return $null
}

function Show-PairingStatus {
    Write-Host ""
    Write-Host "CrossDesk Windows Pairing Status" -ForegroundColor Cyan
    Write-Host "  Pairing Directory : $PairingDir"

    if (Test-Path $serverCerPath) {
        $sDer = [System.IO.File]::ReadAllBytes($serverCerPath)
        $sCert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(,$sDer)
        $storeMatch = Find-MatchingStoreCert $sDer
        $sFp = Get-CertSha256 $sCert
        $keyState = if ($storeMatch) { "Private key present in CurrentUser\My" } else { "MISSING private key in CurrentUser\My" }
        Write-Host "  Server Cert       : OK ($keyState)" -ForegroundColor $(if ($storeMatch) { "Green" } else { "Yellow" })
        Write-Host "    File            : $serverCerPath"
        Write-Host "    Expires         : $($sCert.NotAfter.ToString('yyyy-MM-dd'))"
        Write-Host "    SHA-256         : $sFp"
        $sCert.Dispose()
    } else {
        Write-Host "  Server Cert       : MISSING ($serverCerPath)" -ForegroundColor Yellow
    }

    if (Test-Path $clientCerPath) {
        $cDer = [System.IO.File]::ReadAllBytes($clientCerPath)
        $cCert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(,$cDer)
        $cFp = Get-CertSha256 $cCert
        $now = Get-Date
        $valid = ($now -ge $cCert.NotBefore) -and ($now -lt $cCert.NotAfter)
        Write-Host "  Mac Client Cert   : $(if ($valid) { 'OK' } else { 'EXPIRED' })" -ForegroundColor $(if ($valid) { "Green" } else { "Yellow" })
        Write-Host "    File            : $clientCerPath"
        Write-Host "    Expires         : $($cCert.NotAfter.ToString('yyyy-MM-dd'))"
        Write-Host "    SHA-256         : $cFp"
        $cCert.Dispose()
    } else {
        Write-Host "  Mac Client Cert   : MISSING ($clientCerPath)" -ForegroundColor Yellow
    }
    Write-Host ""
}

if ($Status) {
    Show-PairingStatus
    return
}

New-Item -ItemType Directory -Path $PairingDir -Force | Out-Null

# 1. Ensure Windows Server certificate exists in CurrentUser\My and is exported as DER
$needServerCert = $ForceRegenerate.IsPresent -or (-not (Test-Path $serverCerPath))
if (-not $needServerCert) {
    $existingDer = [System.IO.File]::ReadAllBytes($serverCerPath)
    $existingStore = Find-MatchingStoreCert $existingDer
    if (-not $existingStore -or ($existingStore.NotAfter -le (Get-Date).AddDays(7))) {
        $needServerCert = $true
    }
}

if ($needServerCert) {
    Write-Host "==> Generating new CrossDesk Windows Server RSA-2048 certificate..." -ForegroundColor Cyan
    $notAfter = (Get-Date).AddDays($ValidDays)
    $newCert = New-SelfSignedCertificate `
        -Type Custom `
        -Subject "CN=CrossDesk Windows Server" `
        -FriendlyName "CrossDesk Windows Server" `
        -KeyAlgorithm RSA `
        -KeyLength 2048 `
        -HashAlgorithm SHA256 `
        -KeyExportPolicy NonExportable `
        -KeyUsage DigitalSignature, KeyEncipherment `
        -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.1") `
        -CertStoreLocation "Cert:\CurrentUser\My" `
        -NotAfter $notAfter

    Export-Certificate -Cert $newCert -FilePath $serverCerPath -Type CERT -Force | Out-Null
    Write-Host "==> Exported server certificate to $serverCerPath" -ForegroundColor Green
} else {
    Write-Host "==> Existing CrossDesk Windows Server certificate is valid." -ForegroundColor Green
}

# 2. Import Mac client public certificate if provided
if (-not [string]::IsNullOrWhiteSpace($ClientCertPath)) {
    if (-not (Test-Path $ClientCertPath)) {
        throw "Client certificate file not found: $ClientCertPath"
    }
    $clientDer = [System.IO.File]::ReadAllBytes((Resolve-Path $ClientCertPath).Path)
    $parsedClient = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2(,$clientDer)
    try {
        $now = Get-Date
        if ($now -lt $parsedClient.NotBefore -or $now -ge $parsedClient.NotAfter) {
            throw "Provided CrossDeskClient.cer is outside its validity period ($($parsedClient.NotBefore) .. $($parsedClient.NotAfter))."
        }
        [System.IO.File]::WriteAllBytes($clientCerPath, $parsedClient.RawData)
        Write-Host "==> Imported Mac client certificate to $clientCerPath" -ForegroundColor Green
    } finally {
        $parsedClient.Dispose()
    }
}

Show-PairingStatus

Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "  1. Copy CrossDeskServer.cer from '$serverCerPath' to your Mac and run:"
Write-Host "       python3 tools/crossdesk-pair.py import-server CrossDeskServer.cer"
if (-not (Test-Path $clientCerPath)) {
    Write-Host "  2. On your Mac, run 'python3 tools/crossdesk-pair.py init-mac', copy CrossDeskClient.cer to Windows, and run:"
    Write-Host "       .\windows\scripts\pair-windows.ps1 -ClientCertPath <path-to-CrossDeskClient.cer>"
} else {
    Write-Host "  2. Both certificates are installed! Launch CrossDesk.exe (or click 'Re-scan Displays & Audio' in the tray menu)."
}
