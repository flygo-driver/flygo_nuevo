# Sincroniza java truststore del proyecto (android/gradle-trust/cacerts) con:
# - cacerts de JAVA_HOME (Temurin/ JDK activo)
# - cadenas TLS de repos Gradle/Android/Maven
# - certificados raíz de Windows (antivirus / proxy / VPN)
# Uso: powershell -ExecutionPolicy Bypass -File scripts\sync_gradle_java_truststore.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$android = Join-Path $root 'android'
$trustDir = Join-Path $android 'gradle-trust'
$ks = Join-Path $trustDir 'cacerts'
New-Item -ItemType Directory -Force -Path $trustDir | Out-Null

if (-not $env:JAVA_HOME) {
    throw 'Define JAVA_HOME (JDK 17 usado por Flutter/Android).'
}
$src = Join-Path $env:JAVA_HOME 'lib\security\cacerts'
if (-not (Test-Path $src)) {
    throw "No se encontró cacerts en: $src"
}
Copy-Item -Force $src $ks
$keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe'

$hosts = @(
    'services.gradle.org',
    'plugins.gradle.org',
    'dl.google.com',
    'repo.maven.apache.org',
    'maven.google.com'
)

foreach ($h in $hosts) {
    try {
        $tcp = New-Object Net.Sockets.TcpClient($h, 443)
        $chainCerts = @()
        $cb = [Net.Security.RemoteCertificateValidationCallback]{
            param($s, $c, $ch, $e)
            $script:chainCerts = @($ch.ChainElements | ForEach-Object { $_.Certificate })
            return $true
        }
        $ssl = New-Object Net.Security.SslStream($tcp.GetStream(), $false, $cb)
        $ssl.AuthenticateAsClient($h)
        $i = 0
        foreach ($cert in $chainCerts) {
            $cer = Join-Path $trustDir "chain_${h}_$i.cer"
            [IO.File]::WriteAllBytes(
                $cer,
                $cert.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert)
            )
            & $keytool -importcert -trustcacerts -noprompt `
                -alias "${h}_$i" -file $cer -keystore $ks -storepass changeit 2>$null | Out-Null
            $i++
        }
        $ssl.Close()
        $tcp.Close()
        Write-Host "OK cadena: $h"
    } catch {
        Write-Warning "Saltando $h : $($_.Exception.Message)"
    }
}

$store = New-Object Security.Cryptography.X509Certificates.X509Store('Root', 'LocalMachine')
$store.Open('ReadOnly')
$added = 0
foreach ($cert in $store.Certificates) {
    if (-not $cert.Thumbprint) { continue }
    $cer = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllBytes(
            $cer,
            $cert.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert)
        )
        & $keytool -importcert -trustcacerts -noprompt `
            -alias "winroot$($cert.Thumbprint)" -file $cer -keystore $ks -storepass changeit 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { $added++ }
    } finally {
        Remove-Item $cer -Force -ErrorAction SilentlyContinue
    }
}
$store.Close()

Get-ChildItem $trustDir -Filter 'chain_*.cer' -ErrorAction SilentlyContinue |
    Remove-Item -Force -ErrorAction SilentlyContinue

Write-Host "Listo: $ks (raíces Windows nuevas: $added)"
Write-Host 'Prueba: cd android; .\gradlew.bat --version'