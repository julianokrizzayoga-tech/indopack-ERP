<#
.SYNOPSIS
  Membuka SSH reverse tunnel dari port 9Router lokal Windows (127.0.0.1:20128)
  ke loopback VPS (124.156.207.199:20128) agar backend gudang-api bisa mengakses 9Router.
#>

$ErrorActionPreference = 'Stop'
$Port = 20128
$VpsHost = 'ubuntu@124.156.207.199'

$listener = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $listener) {
  Write-Error "9Router tidak terdeteksi listening di 127.0.0.1:$Port. Jalankan 9Router lokal terlebih dahulu sebelum membuka tunnel."
  exit 1
}

Write-Host "[9Router Tunnel] Port lokal 127.0.0.1:$Port aktif (PID $($listener.OwningProcess))." -ForegroundColor Green
Write-Host "[9Router Tunnel] Menghubungkan reverse tunnel ke $VpsHost -> 127.0.0.1:$Port..." -ForegroundColor Cyan
Write-Host "Tekan Ctrl+C untuk menutup tunnel." -ForegroundColor DarkGray

& ssh -N `
  -o ServerAliveInterval=30 `
  -o ServerAliveCountMax=3 `
  -o ExitOnForwardFailure=yes `
  -R "127.0.0.1:${Port}:127.0.0.1:${Port}" `
  $VpsHost
