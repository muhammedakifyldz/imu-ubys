# İMÜ ÜBYS (ders projesi) — yerel PostgreSQL kurulumu
#
# Kullanım (proje klasöründen):  UBYS_Veritabani_Kur.bat
#   -Baslat   : yalnızca PostgreSQL çalışmıyorsa başlatır (kurulu değilse kurar)
#   -Sifirla  : tabloları sıfırdan kurup örnek verileri yeniden yükler
#
# Yaptıkları (yönetici izni gerekmez, her şey C:\pgsql altında):
#   1. PostgreSQL 18 (taşınabilir sürüm) yoksa indirir, imzasını ve SHA-256
#      özetini doğrular, C:\pgsql klasörüne açar.
#   2. Veri klasörünü (C:\pgsql\data) oluşturur: UTF-8, Türkçe sıralama,
#      yalnızca bu bilgisayardan bağlantı (localhost), scram-sha-256 şifre.
#   3. PostgreSQL'i başlatır (port 5432).
#   4. "ubys" veritabanını ve "ubys_app" kullanıcısını oluşturur; bağlantı
#      bilgisini server\veri\veritabani.json dosyasına yazar (git'e girmez).
#   5. database\schema.sql ve database\seed.sql dosyalarını yükler.
param([switch]$Baslat, [switch]$Sifirla)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$root = Split-Path -Parent $PSScriptRoot
$pg = 'C:\pgsql'
$bin = Join-Path $pg 'bin'
$data = Join-Path $pg 'data'
$port = 5432
$superFile = Join-Path $pg 'postgres_sifresi.txt'
$configDir = Join-Path $root 'server\veri'
$configFile = Join-Path $configDir 'veritabani.json'

$zipUrl = 'https://get.enterprisedb.com/postgresql/postgresql-18.7-4-windows-x64-binaries.zip'
$zipSha256 = 'c9bf7cec5fc3943bd89a3212db22d23394b1b14fa021432395bd1cbd05e77347'

function Write-Step($text) { Write-Host "`n==> $text" -ForegroundColor Cyan }

function New-Secret {
    $bytes = New-Object byte[] 18
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    return (($bytes | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Invoke-Psql([string]$user, [string]$password, [string]$db, [string[]]$extra) {
    $env:PGPASSWORD = $password
    $env:PGCLIENTENCODING = 'UTF8'
    $env:PGOPTIONS = '-c client_min_messages=warning'
    try {
        $out = & (Join-Path $bin 'psql.exe') -X -q -v ON_ERROR_STOP=1 -h 127.0.0.1 -p $port -U $user -d $db @extra
        if ($LASTEXITCODE -ne 0) { throw "psql hata verdi (çıkış kodu $LASTEXITCODE)." }
        return $out
    } finally {
        Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
    }
}

function Test-Running {
    & (Join-Path $bin 'pg_isready.exe') -q -h 127.0.0.1 -p $port | Out-Null
    return ($LASTEXITCODE -eq 0)
}

# ---------------------------------------------------------------------
# 1) PostgreSQL programı
# ---------------------------------------------------------------------
if (-not (Test-Path (Join-Path $bin 'postgres.exe'))) {
    Write-Step 'PostgreSQL indiriliyor (yaklaşık 370 MB, internet gerekir)...'
    $dl = Join-Path $env:TEMP 'ubys_postgresql'
    New-Item -ItemType Directory -Force $dl | Out-Null
    $zip = Join-Path $dl 'postgresql.zip'
    if (-not (Test-Path $zip) -or (Get-FileHash $zip -Algorithm SHA256).Hash -ne $zipSha256) {
        & curl.exe -L --fail -o $zip $zipUrl
        if ($LASTEXITCODE -ne 0) { throw 'İndirme başarısız. İnternet bağlantısını kontrol edin.' }
    }
    $hash = (Get-FileHash $zip -Algorithm SHA256).Hash
    if ($hash -ne $zipSha256) { throw "İndirilen dosyanın özeti beklenenden farklı ($hash). Dosya bozuk olabilir." }

    Write-Step 'C:\pgsql klasörüne açılıyor...'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $base = [System.IO.Path]::GetFullPath('C:\pgsql\')
        foreach ($entry in $archive.Entries) {
            $name = $entry.FullName
            if ($name -match '^pgsql/(pgAdmin 4|symbols|StackBuilder|doc)/') { continue }
            $target = [System.IO.Path]::GetFullPath((Join-Path 'C:\' $name))
            if (-not $target.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { continue }
            if ($name.EndsWith('/')) { New-Item -ItemType Directory -Force $target | Out-Null; continue }
            New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
        }
    } finally { $archive.Dispose() }

    $sig = Get-AuthenticodeSignature (Join-Path $bin 'postgres.exe')
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'EnterpriseDB') {
        throw 'postgres.exe imzası doğrulanamadı; kurulum durduruldu.'
    }
    Write-Host 'PostgreSQL kuruldu ve imzası doğrulandı (EnterpriseDB).'
}

# ---------------------------------------------------------------------
# 2) Veri klasörü (ilk kurulum)
# ---------------------------------------------------------------------
if (-not (Test-Path (Join-Path $data 'PG_VERSION'))) {
    Write-Step 'Veritabanı kümesi oluşturuluyor (C:\pgsql\data)...'
    $superPassword = New-Secret
    $pwFile = Join-Path $pg 'initdb_pw.tmp'
    [System.IO.File]::WriteAllText($pwFile, $superPassword)
    try {
        & (Join-Path $bin 'initdb.exe') -D $data -U postgres "--pwfile=$pwFile" `
            -E UTF8 --locale=C --locale-provider=icu --icu-locale=tr-TR `
            --auth=scram-sha-256 | Out-Host
        if ($LASTEXITCODE -ne 0) { throw 'initdb başarısız oldu.' }
    } finally { Remove-Item $pwFile -ErrorAction SilentlyContinue }
    [System.IO.File]::WriteAllText($superFile,
        "PostgreSQL yönetici (postgres) şifresi - yalnızca bu bilgisayarda kalır:`r`n$superPassword`r`n")
    Add-Content -Encoding ASCII (Join-Path $data 'postgresql.conf') @"

# --- IMU UBYS ---
listen_addresses = 'localhost'
port = $port
timezone = 'Europe/Istanbul'
"@
}

# ---------------------------------------------------------------------
# 3) Başlat
# ---------------------------------------------------------------------
if (-not (Test-Running)) {
    $busy = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
    if ($busy) { throw "$port numaralı port başka bir program tarafından kullanılıyor." }
    Write-Step 'PostgreSQL başlatılıyor...'
    # pg_ctl, başlattığı sunucuya çıktı kanalını devreder; doğrudan
    # çalıştırılırsa bu pencere kapanana kadar bekler. Ayrı süreçte başlatılır.
    $ctl = Start-Process -FilePath (Join-Path $bin 'pg_ctl.exe') -PassThru -WindowStyle Hidden `
        -ArgumentList @('-D', "`"$data`"", '-l', "`"$(Join-Path $pg 'postgres.log')`"", '-w', 'start')
    $ctl.WaitForExit()
    if (-not (Test-Running)) { throw 'PostgreSQL başlatılamadı. Ayrıntı: C:\pgsql\postgres.log' }
}

$needDb = -not (Test-Path $configFile)
if ($Baslat -and -not $needDb -and -not $Sifirla) {
    Write-Host 'PostgreSQL çalışıyor.'
    exit 0
}

# ---------------------------------------------------------------------
# 4) Veritabanı ve uygulama kullanıcısı
# ---------------------------------------------------------------------
if (-not (Test-Path $superFile)) { throw "$superFile bulunamadı." }
$superPassword = (Get-Content $superFile)[1].Trim()

if ($needDb) {
    Write-Step '"ubys" veritabanı ve "ubys_app" kullanıcısı hazırlanıyor...'
    $appPassword = New-Secret
    $roleExists = Invoke-Psql 'postgres' $superPassword 'postgres' @('-tAc', "SELECT 1 FROM pg_roles WHERE rolname = 'ubys_app'")
    if ($roleExists -eq '1') {
        Invoke-Psql 'postgres' $superPassword 'postgres' @('-c', "ALTER ROLE ubys_app WITH LOGIN PASSWORD '$appPassword'") | Out-Null
    } else {
        Invoke-Psql 'postgres' $superPassword 'postgres' @('-c', "CREATE ROLE ubys_app LOGIN PASSWORD '$appPassword'") | Out-Null
    }
    $dbExists = Invoke-Psql 'postgres' $superPassword 'postgres' @('-tAc', "SELECT 1 FROM pg_database WHERE datname = 'ubys'")
    if ($dbExists -ne '1') {
        Invoke-Psql 'postgres' $superPassword 'postgres' @('-c', "CREATE DATABASE ubys OWNER ubys_app ENCODING 'UTF8'") | Out-Null
    }
    New-Item -ItemType Directory -Force $configDir | Out-Null
    $json = [ordered]@{ host = '127.0.0.1'; port = $port; database = 'ubys'; username = 'ubys_app'; password = $appPassword } |
        ConvertTo-Json
    [System.IO.File]::WriteAllText($configFile, $json)
    Write-Host "Bağlantı bilgisi yazıldı: $configFile"
}

# ---------------------------------------------------------------------
# 5) Tablolar ve örnek veriler
# ---------------------------------------------------------------------
$cfg = Get-Content -Raw $configFile | ConvertFrom-Json
$hasTables = Invoke-Psql $cfg.username $cfg.password $cfg.database @('-tAc', "SELECT to_regclass('ubys.users') IS NOT NULL")
if ($Sifirla -or $hasTables -ne 't') {
    Write-Step 'Tablolar (schema.sql) ve örnek veriler (seed.sql) yükleniyor...'
    # psql, Türkçe karakterli klasör yollarını okuyamayabildiği için
    # dosyalar önce C:\pgsql\tmp altına kopyalanır.
    $tmp = Join-Path $pg 'tmp'
    New-Item -ItemType Directory -Force $tmp | Out-Null
    foreach ($name in 'schema.sql', 'seed.sql') {
        Copy-Item (Join-Path $root "database\$name") (Join-Path $tmp $name) -Force
        Invoke-Psql $cfg.username $cfg.password $cfg.database @('-f', (Join-Path $tmp $name)) | Out-Null
    }
    $count = Invoke-Psql $cfg.username $cfg.password $cfg.database @('-tAc', 'SELECT count(*) FROM ubys.users')
    Write-Host "Yüklendi: $count kullanıcı."
}

Write-Host "`nPostgreSQL hazır: 127.0.0.1:$port, veritabanı 'ubys', kullanıcı 'ubys_app'." -ForegroundColor Green
