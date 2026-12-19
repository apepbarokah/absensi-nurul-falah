# Menyalakan server demo Supabase lokal, lalu menjalankan aplikasi.
[CmdletBinding()]
param(
  [ValidateSet('Phone','Emulator','Web')]
  [string]$Target = 'Web',
  [string]$DeviceId,
  [switch]$PrepareOnly
)
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$address = 'http://127.0.0.1:54321/'

function Test-Demo {
  try { return (Invoke-RestMethod $address -TimeoutSec 3).demo -eq 'sia-nurul-falah' } catch { return $false }
}

Push-Location -LiteralPath $project
try {
  if (!(Test-Demo)) {
    if (!(Test-Path -LiteralPath 'test/supabase/node_modules')) {
      & npm.cmd ci --prefix test/supabase
      if ($LASTEXITCODE -ne 0) { throw 'Instalasi server demo gagal.' }
    }
    New-Item -ItemType Directory -Path '.supabase-demo' -Force | Out-Null
    Start-Process -FilePath 'node' -ArgumentList 'test/supabase/server.mjs','--simpan' -WorkingDirectory $project -WindowStyle Hidden `
      -RedirectStandardOutput '.supabase-demo/server.log' -RedirectStandardError '.supabase-demo/server-error.log'
    $limit = (Get-Date).AddSeconds(60)
    while (!(Test-Demo)) {
      if ((Get-Date) -ge $limit) { throw 'Server demo gagal siap. Lihat .supabase-demo/server-error.log.' }
      Start-Sleep -Milliseconds 500
    }
  }
  Write-Host "Server demo siap di $address"
  if ($Target -eq 'Phone') {
    $command = Get-Command adb.exe -ErrorAction SilentlyContinue
    $adb = if ($command) { $command.Source } else { Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe' }
    $choose = if ($DeviceId) { @('-s', $DeviceId) } else { @('-d') }
    & $adb @choose reverse tcp:54321 tcp:54321
    if ($LASTEXITCODE -ne 0) { throw 'Sambungkan satu HP dengan USB debugging aktif, atau isi -DeviceId.' }
  }
  if (!$PrepareOnly) {
    if (!$DeviceId) { $DeviceId = @{ Web = 'chrome'; Emulator = 'emulator-5554'; Phone = '' }[$Target] }
    if ($DeviceId) { & flutter run -d $DeviceId } else { & flutter run }
  }
} finally {
  Pop-Location
}
