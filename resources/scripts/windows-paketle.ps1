# Windows PowerShell 5.1 Türkçe harfleri doğru okusun diye dosya BOM'lu UTF-8.
# Windows yayın dosyaları: `flutter build windows --release` çıktısından
# Store'a gidecek MSIX (imzasız; Store imzalar) ve KeyKey'in sitesindeki kurucu
# (Inno Setup), ikisinin SHA-256 özetleri. Sonunda yayın denetimi koşar.
#
# Kullanım (depo kökünden):
#   powershell -ExecutionPolicy Bypass -File resources/scripts/windows-paketle.ps1
#   powershell -ExecutionPolicy Bypass -File resources/scripts/windows-paketle.ps1 -IdentityName <Store kimliği> -Publisher "CN=..."
#
# Kimlik ve yayıncı Partner Center'ın verdiği değerlerdir, gizli değildir.
# Verilmezse yerel deneme değerleri kullanılır (Store kabul etmez).
# Tasarım: resources/docs/windows.md, "Paketleme ve yayın".
param(
  [string]$Version,
  [string]$IdentityName = 'aaudraa.KeyKey',
  [string]$Publisher = 'CN=aaudraa',
  [string]$PublisherDisplayName = 'aaudraa',
  [string]$ReleaseDir = 'build\windows\x64\runner\Release',
  [string]$OutDir = 'build\windows\paket'
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $repo

if (-not $Version) {
  $line = Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)' | Select-Object -First 1
  if (-not $line) { throw 'pubspec.yaml sürümü okunamadı.' }
  $Version = $line.Matches[0].Groups[1].Value
}
if ($Version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw "Sürüm x.y.z olmalı: $Version" }
if (-not (Test-Path (Join-Path $ReleaseDir 'keykey.exe'))) {
  throw "$ReleaseDir\keykey.exe yok; önce: flutter build windows --release"
}

function Find-Tool([string]$name, [string[]]$candidates) {
  foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { return $c } }
  $cmd = Get-Command $name -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  throw "$name bulunamadı."
}
$kits = 'C:\Program Files (x86)\Windows Kits\10\bin'
$sdkTools = @(Get-ChildItem $kits -Directory -Filter '10.*' -ErrorAction SilentlyContinue |
  Sort-Object { [version]$_.Name } -Descending | ForEach-Object { Join-Path $_.FullName 'x64\makeappx.exe' })
$makeAppx = Find-Tool 'makeappx.exe' $sdkTools
$iscc = Find-Tool 'ISCC.exe' @(
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe")

New-Item -ItemType Directory -Force $OutDir | Out-Null
$out = (Resolve-Path $OutDir).Path
$msix = Join-Path $out "KeyKey-$Version-windows-x64.msix"
$setup = Join-Path $out "KeyKey-$Version-windows-x64-kurulum.exe"

# MSIX içeriği: Release çıktısı (derleme artıkları hariç), logolar, manifest.
$stage = Join-Path $out 'msix-icerik'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory $stage | Out-Null
Copy-Item (Join-Path $ReleaseDir '*') $stage -Recurse -Exclude '*.exp', '*.lib', '*.pdb'
Copy-Item 'windows\packaging\Assets' (Join-Path $stage 'Assets') -Recurse
$manifest = (Get-Content 'windows\packaging\AppxManifest.xml.in' -Raw -Encoding UTF8).
  Replace('@IDENTITY_NAME@', [System.Security.SecurityElement]::Escape($IdentityName)).
  Replace('@PUBLISHER_DISPLAY_NAME@', [System.Security.SecurityElement]::Escape($PublisherDisplayName)).
  Replace('@PUBLISHER@', [System.Security.SecurityElement]::Escape($Publisher)).
  Replace('@VERSION@', "$Version.0")
if ($manifest -match '@[A-Z_]+@') { throw "manifestte doldurulmamış yer tutucu: $($Matches[0])" }
[System.IO.File]::WriteAllText((Join-Path $stage 'AppxManifest.xml'), $manifest, (New-Object System.Text.UTF8Encoding $false))

$log = & $makeAppx pack /o /h SHA256 /d $stage /p $msix 2>&1
if ($LASTEXITCODE -ne 0) { $log | Out-Host; throw "MakeAppx başarısız ($LASTEXITCODE)." }
Remove-Item $stage -Recurse -Force

& $iscc /Q "/DAppVersion=$Version" "/DSourceDir=$((Resolve-Path $ReleaseDir).Path)" "/DOutputDir=$out" 'windows\packaging\keykey.iss' | Out-Host
if ($LASTEXITCODE -ne 0) { throw "Inno Setup başarısız ($LASTEXITCODE)." }

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'check-windows-release.ps1') $msix
if ($LASTEXITCODE -ne 0) { throw 'MSIX yayın denetiminden geçmedi.' }
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'check-windows-release.ps1') $ReleaseDir
if ($LASTEXITCODE -ne 0) { throw 'Kurucunun dosyaları yayın denetiminden geçmedi.' }

# Yayın notuna girecek özetler (sha256sum biçimi).
$sums = foreach ($f in @($msix, $setup)) {
  "$((Get-FileHash $f -Algorithm SHA256).Hash.ToLowerInvariant())  $(Split-Path $f -Leaf)"
}
[System.IO.File]::WriteAllLines((Join-Path $out 'SHA256SUMS-windows.txt'), [string[]]$sums)
$sums | Out-Host
