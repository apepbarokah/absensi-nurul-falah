# Membuat akun aktif untuk semua guru dan siswa dummy di Supabase online.
# Memakai Edge Function kelola-akun, sama seperti menu Akun di aplikasi.
# Kata sandi diketik sendiri dan tidak disimpan. Aman dijalankan ulang.
[CmdletBinding()]
param(
  [string]$Config,
  [string]$Admin,
  [SecureString]$SandiAdmin,
  [SecureString]$SandiAwal
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function Buka([SecureString]$rahasia) { (New-Object Net.NetworkCredential('', $rahasia)).Password }
function Kirim([string]$jalur, $isi, [string]$token) {
  $kepala = @{ apikey = $cfg.SUPABASE_PUBLISHABLE_KEY }
  if ($token) { $kepala.Authorization = "Bearer $token" }
  $byte = [Text.Encoding]::UTF8.GetBytes(($isi | ConvertTo-Json -Depth 6 -Compress))
  try {
    Invoke-RestMethod -Method Post -Uri ($cfg.SUPABASE_URL + $jalur) -Headers $kepala -ContentType 'application/json' -Body $byte -TimeoutSec 60
  } catch {
    $pesan = $_.Exception.Message
    if ($_.ErrorDetails.Message) {
      try {
        $j = $_.ErrorDetails.Message | ConvertFrom-Json
        foreach ($k in 'pesan', 'msg', 'message') { if ($j.$k) { $pesan = $j.$k; break } }
      } catch { }
    }
    throw $pesan
  }
}

# Windows PowerShell 5.1 belum mengisi $PSScriptRoot di blok param, jadi dihitung di sini.
if (!$Config) { $Config = Join-Path (Split-Path -Parent $PSScriptRoot) 'config/supabase.json' }
$cfg = Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json
Write-Host "Server: $($cfg.SUPABASE_URL)"
if (!$Admin) { $Admin = Read-Host 'Username admin (Enter = admin)'; if (!$Admin) { $Admin = 'admin' } }
if (!$SandiAdmin) { $SandiAdmin = Read-Host "Kata sandi $Admin" -AsSecureString }
$email = if ($Admin.Contains('@')) { $Admin } else { "$Admin@absensi.local" }
$token = (Kirim '/auth/v1/token?grant_type=password' @{ email = $email; password = (Buka $SandiAdmin) }).access_token

while (!$SandiAwal) {
  $a = Read-Host 'Kata sandi awal untuk semua akun dummy (8-72 karakter)' -AsSecureString
  $b = Read-Host 'Ulangi kata sandi awal' -AsSecureString
  if ((Buka $a) -cne (Buka $b)) { Write-Host 'Kata sandi tidak sama. Coba lagi.' }
  elseif ((Buka $a).Length -lt 8 -or (Buka $a).Length -gt 72) { Write-Host 'Gunakan 8 sampai 72 karakter.' }
  else { $SandiAwal = $a }
}

$baru = 0; $ada = 0; $gagal = 0
foreach ($peran in 'guru', 'siswa') {
  $hasil = Kirim '/rest/v1/rpc/dataMaster' @{ data = @{ jenis = $peran; ukuran = '500' } } $token
  foreach ($p in ($hasil.rows | Where-Object { $_.id -like 'dummy-*' } | Sort-Object id)) {
    $username = $p.id -replace '^dummy-(guru|siswa)-', '$1'
    $nama = $p."nama_$peran"
    if ($p.uid) { $ada++; continue }
    try {
      Kirim '/functions/v1/kelola-akun' @{ nama = 'buatAkun'; data = @{
        username = $username; nama = $nama; role = $peran; profil = $p.id; password = (Buka $SandiAwal) } } $token | Out-Null
      $baru++; Write-Host "  [OK] $username - $nama"
    } catch { $gagal++; Write-Host "  [GAGAL] $username - $($_.Exception.Message)" }
  }
}
Write-Host "Selesai: $baru akun baru, $ada sudah ada, $gagal gagal."
if ($gagal) { exit 1 }
