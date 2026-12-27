#!/usr/bin/env bash
# play-ayarlari.sh için testler.
# Kullanım: bash resources/scripts/play-ayarlari-test.sh
set -euo pipefail

betik="$(dirname "$0")/play-ayarlari.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

hata=0
# calistir <kanallar> <oran>: stdout'u $cikti'ya, stderr'i $uyari'ya yazar; çıkış kodunu döndürür.
calistir() {
  local kod=0
  PLAY_KANALLARI="$1" PLAY_ORANI="$2" bash "$betik" > "$work/cikti" 2> "$work/uyari" || kod=$?
  return "$kod"
}
# bekle <ad> <kanallar> <oran> <tracks> <status> <user_fraction>
bekle() {
  local ad="$1" beklenen
  beklenen="$(printf 'tracks=%s\nstatus=%s\nuser_fraction=%s' "$4" "$5" "$6")"
  if ! calistir "$2" "$3"; then echo "FAIL: ${ad} (hata verdi)"; hata=1; return; fi
  [[ "$(cat "$work/cikti")" == "$beklenen" ]] || { echo "FAIL: ${ad} ($(tr '\n' ' ' < "$work/cikti"))"; hata=1; }
}
# hatali <ad> <kanallar> <oran>
hatali() {
  if calistir "$2" "$3" 2>/dev/null; then echo "FAIL: ${1} (hata beklenirdi)"; hata=1; return; fi
  grep -q '^HATA: ' "$work/uyari" || { echo "FAIL: ${1} (HATA: iletisi yok)"; hata=1; }
}

bekle "varsayılan internal" "" "" internal completed ""
bekle "boşluklu kanal" "  internal " "" internal completed ""
bekle "internal" internal "" internal completed ""
bekle "özel kanal" "kapali-test_2" "" kapali-test_2 completed ""
# production her zaman kademeli.
bekle "production boş oran" production "" production inProgress 0.2
bekle "production 0.2" production 0.2 production inProgress 0.2
bekle "production 0.3" production 0.3 production inProgress 0.3
bekle "production 0.5" production 0.5 production inProgress 0.5
bekle "production 0.05" production 0.05 production inProgress 0.05
bekle "production 1 -> 0.5" production 1 production inProgress 0.5
grep -q '^::warning::' "$work/uyari" || { echo "FAIL: production 1 uyarı vermedi"; hata=1; }
bekle "production 0.8 -> 0.5" production 0.8 production inProgress 0.5
bekle "production 1.0 -> 0.5" production 1.0 production inProgress 0.5
hatali "production 0" production 0
hatali "production 0.0" production 0.0
hatali "production 1.5" production 1.5
hatali "production abc" production abc
hatali "production -0.2" production -0.2
hatali "production .2" production .2
hatali "kanal adında boşluk" "a b" ""
hatali "kanal adında ;" ";rm" ""

# Çoklu test kanalı listesi.
bekle "internal,alpha" "internal,alpha" "" internal,alpha completed ""
bekle "listede boşluk" " internal , alpha " "" internal,alpha completed ""
bekle "alpha + internal + oran yok sayılır" "alpha,internal" 0.2 alpha,internal completed ""
hatali "tekrar" "alpha,alpha" ""
hatali "boş öğe" "alpha,,internal" ""
hatali "sonda virgül" "alpha," ""
hatali "baştaki virgül" ",alpha" ""
hatali "listede geçersiz ad" "alpha,a b" ""
hatali "production + alpha" "production,alpha" ""
hatali "alpha + production + 0.2" "alpha,production" 0.2

# production dışında oran: uyarı, completed.
bekle "alpha + oran" alpha 0.2 alpha completed ""
grep -q '^::warning::' "$work/uyari" || { echo "FAIL: alpha + oran uyarı vermedi"; hata=1; }
bekle "boş kanal + oran" "" 0.2 internal completed ""
bekle "internal + geçersiz oran yok sayılır" internal abc internal completed ""

# --cikti dosyaya ekler, stdout'a yazmaz.
printf 'onceki=1\n' > "$work/gh"
out="$(PLAY_KANALLARI=production PLAY_ORANI=0.2 bash "$betik" --cikti "$work/gh")"
[[ -z "$out" ]] || { echo "FAIL: --cikti stdout'a yazdı"; hata=1; }
[[ "$(cat "$work/gh")" == "$(printf 'onceki=1\ntracks=production\nstatus=inProgress\nuser_fraction=0.2')" ]] \
  || { echo "FAIL: --cikti içeriği"; hata=1; }

# Yenilikler: derleme numarası pubspec.yaml'dan, metinler fastlane klasöründen.
mkdir -p "$work/fl/en-US/changelogs" "$work/fl/tr-TR/changelogs"
printf 'name: x\nversion: 1.23.1+35\n' > "$work/pubspec.yaml"
printf 'English notes\n' > "$work/fl/en-US/changelogs/35.txt"
printf 'Türkçe notlar\n' > "$work/fl/tr-TR/changelogs/35.txt"
printf 'eski\n' > "$work/fl/en-US/changelogs/34.txt"
export PLAY_PUBSPEC="$work/pubspec.yaml" PLAY_FASTLANE="$work/fl"
bash "$betik" --yenilikler "$work/yeni/dizin" > /dev/null
[[ "$(cat "$work/yeni/dizin/whatsnew-en-US")" == "English notes" ]] || { echo "FAIL: whatsnew-en-US"; hata=1; }
[[ "$(cat "$work/yeni/dizin/whatsnew-tr-TR")" == "Türkçe notlar" ]] || { echo "FAIL: whatsnew-tr-TR"; hata=1; }
rm "$work/fl/tr-TR/changelogs/35.txt"
if bash "$betik" --yenilikler "$work/yeni2" > /dev/null 2>&1; then echo "FAIL: eksik tr-TR metni"; hata=1; fi
printf 'name: x\n' > "$work/pubspec.yaml"
if bash "$betik" --yenilikler "$work/yeni3" > /dev/null 2>&1; then echo "FAIL: sürümsüz pubspec"; hata=1; fi

(( hata == 0 )) && echo "play-ayarlari: bütün testler geçti"
exit "$hata"
