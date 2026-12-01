[CmdletBinding()]
param(
  [ValidateSet('Phone','Emulator','Web')]
  [string]$Target = 'Phone',
  [string]$DeviceId,
  [switch]$PrepareOnly,
  [switch]$NoResident,
  [switch]$KeepReady
)

$ErrorActionPreference = 'Stop'
$projectPath = Split-Path -Parent $PSScriptRoot
$project = 'demo-absensi-u1'

if ($KeepReady) {
  $adbCommand = Get-Command adb.exe -ErrorAction SilentlyContinue
  $adb = if ($adbCommand) { $adbCommand.Source } else { Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe' }
  $ports = 9099,8080,5001,9199
  while ($true) {
    try {
      $health = Invoke-RestMethod 'http://127.0.0.1:9099/' -TimeoutSec 6
      $hub = Invoke-RestMethod 'http://127.0.0.1:4400/emulators' -TimeoutSec 6
      if (!$health.authEmulator.ready -or !$hub.functions -or !$hub.firestore -or !$hub.storage) {
        throw 'Backend demo belum siap.'
      }
    } catch {
      try { & $PSCommandPath -Target Web -PrepareOnly } catch { Write-Warning $_.Exception.Message }
    }
    if ($DeviceId -and (Test-Path -LiteralPath $adb)) {
      $attached = @(& $adb devices) -match ('^' + [regex]::Escape($DeviceId) + '\s+device\s*$')
      if ($attached) {
        $routes = (& $adb -s $DeviceId reverse --list) -join "`n"
        foreach ($port in $ports) {
          if ($routes -notmatch "tcp:$port\s+tcp:$port(?:\s|$)") {
            & $adb -s $DeviceId reverse "tcp:$port" "tcp:$port" | Out-Null
          }
        }
      }
    }
    Start-Sleep -Seconds 5
  }
}
if ($Target -eq 'Web') {
  $DeviceId = 'chrome'
} else {
  $adbCommand = Get-Command adb.exe -ErrorAction SilentlyContinue
  $adb = if ($adbCommand) { $adbCommand.Source } else { Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe' }
  if (!(Test-Path -LiteralPath $adb)) { throw 'ADB belum ditemukan. Pasang Android SDK Platform-Tools.' }

  $devices = @(& $adb devices | ForEach-Object {
    if ($_ -match '^(\S+)\s+device\s*$') { $Matches[1] }
  })
  if (!$DeviceId) {
    $candidates = @(if ($Target -eq 'Emulator') {
      $devices | Where-Object { $_ -match '^emulator-' }
    } else {
      $devices | Where-Object { $_ -notmatch '^emulator-|^adb-.*\._adb-tls|:' }
    })
    if ($candidates.Count -ne 1) {
      if ($Target -eq 'Emulator') { throw 'Buka satu Android Emulator atau tentukan -DeviceId dari adb devices.' }
      throw 'Sambungkan satu HP dengan USB debugging aktif, atau tentukan -DeviceId dari adb devices.'
    }
    $DeviceId = $candidates[0]
  }
  if ($DeviceId -notin $devices) {
    throw "Perangkat $DeviceId belum siap. Nyalakan emulator atau sambungkan HP dan setujui USB debugging."
  }
}

function Test-Backend {
  try {
    $hub = Invoke-RestMethod 'http://127.0.0.1:4400/emulators' -TimeoutSec 6
    $health = Invoke-RestMethod 'http://127.0.0.1:9099/' -TimeoutSec 6
    return ($health.authEmulator.ready -and $null -ne $hub.auth -and $null -ne $hub.firestore -and
      $null -ne $hub.functions -and $null -ne $hub.storage)
  } catch {
    return $false
  }
}

Push-Location -LiteralPath $projectPath
$startup = [Threading.Mutex]::new($false, 'Local\SiaNurulFalahFirebaseDemo')
$startupHeld = $false
try {
  try { $startupHeld = $startup.WaitOne([TimeSpan]::FromMinutes(3)) }
  catch [Threading.AbandonedMutexException] { $startupHeld = $true }
  if (!$startupHeld) { throw 'Persiapan backend demo masih berjalan. Coba lagi sebentar.' }
  if (!(Test-Backend) -and (Get-NetTCPConnection -LocalPort 4400 -State Listen -ErrorAction SilentlyContinue)) {
    $waitUntil = (Get-Date).AddSeconds(30)
    do {
      Start-Sleep -Seconds 2
      $existingReady = Test-Backend
    } until ($existingReady -or (Get-Date) -ge $waitUntil)
    if (!$existingReady) { throw 'Firebase Emulator sedang berjalan, tetapi layanannya belum merespons.' }
  }
  if (!(Test-Backend)) {
    $firebase = (Get-Command firebase.cmd).Source
    $state = Join-Path $projectPath '.firebase-demo'
    New-Item -ItemType Directory -Path $state -Force | Out-Null
    $dataPath = Join-Path $state 'data'
    if (!(Test-Path -LiteralPath 'functions/node_modules/firebase-functions')) {
      & npm.cmd ci --prefix functions
      if ($LASTEXITCODE -ne 0) { throw 'Instalasi dependensi Firebase Functions gagal.' }
    }
    & npm.cmd run build --prefix functions
    if ($LASTEXITCODE -ne 0) { throw 'Build Firebase Functions gagal.' }

    $out = Join-Path $state 'emulator.out.log'
    $err = Join-Path $state 'emulator.err.log'
    $argsLine = 'emulators:start --only auth,firestore,functions,storage --project ' + $project +
      ' --export-on-exit "' + $dataPath + '"'
    if (Test-Path -LiteralPath (Join-Path $dataPath 'firebase-export-metadata.json')) {
      $argsLine += ' --import "' + $dataPath + '"'
    }
    Write-Host 'Menyalakan Firebase Emulator demo...'
    $oldTimeout = $env:FUNCTIONS_DISCOVERY_TIMEOUT
    try {
      $env:FUNCTIONS_DISCOVERY_TIMEOUT = '60'
      $process = Start-Process -FilePath $env:ComSpec -ArgumentList ('/d /s /c ""' + $firebase + '" ' + $argsLine + '"') -WorkingDirectory $projectPath -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
    } finally {
      $env:FUNCTIONS_DISCOVERY_TIMEOUT = $oldTimeout
    }
    $deadline = (Get-Date).AddSeconds(125)
    do {
      Start-Sleep -Milliseconds 900
      $process.Refresh()
      $ready = Select-String -LiteralPath $out -SimpleMatch 'All emulators ready!' -Quiet
    } until ($ready -or $process.HasExited -or (Get-Date) -ge $deadline)
    if (!$ready -or !(Test-Backend)) { throw "Firebase Emulator gagal siap. Lihat $out dan $err." }
  }

  $lookup = Invoke-RestMethod -Method Post -TimeoutSec 5 -ContentType 'application/json' -Headers @{Authorization = 'Bearer owner'} -Uri "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/projects/$project/accounts:lookup" -Body '{"email":["siswa@absensi.local"]}'
  if (!$lookup.users) {
    & node test/firebase/seed.mjs --demo
    if ($LASTEXITCODE -ne 0) { throw 'Pengisian data demo gagal.' }
    $dataPath = Join-Path $projectPath '.firebase-demo/data'
    & firebase.cmd emulators:export $dataPath --project $project --force
    if ($LASTEXITCODE -ne 0) { Write-Warning 'Data demo berjalan, tetapi ekspor cadangan lokal gagal.' }
  }
  $startup.ReleaseMutex()
  $startupHeld = $false

  if ($Target -eq 'Phone') {
    foreach ($port in 9099,8080,5001,9199) {
      & $adb -s $DeviceId reverse "tcp:$port" "tcp:$port"
      if ($LASTEXITCODE -ne 0) { throw "Gagal menyambungkan port $port ke HP." }
    }
  }
  if (!$PrepareOnly) {
    $flutterArgs = @('run', '-d', $DeviceId)
    if ($Target -eq 'Phone') { $flutterArgs += '--dart-define=FIREBASE_TEST_HOST=127.0.0.1' }
    if ($NoResident) { $flutterArgs += '--no-resident' }
    & flutter @flutterArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }
} finally {
  if ($startupHeld) { $startup.ReleaseMutex() }
  $startup.Dispose()
  Pop-Location
}
