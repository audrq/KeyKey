#!/usr/bin/env bash
# play-dagitim.sh'in track dönüşümü için testler (ağ yok).
# Kullanım: bash resources/scripts/play-dagitim-test.sh
set -euo pipefail

betik="$(dirname "$0")/play-dagitim.sh"
hata=0

tam='{"track":"production","releases":[
  {"name":"1.1.0","versionCodes":["40"],"status":"inProgress","userFraction":0.2,"releaseNotes":[{"language":"tr-TR","text":"yeni"}]},
  {"name":"1.0.0","versionCodes":["30"],"status":"completed"}]}'
durdurulmus='{"track":"production","releases":[
  {"name":"1.1.0","versionCodes":["40"],"status":"halted","userFraction":0.2},
  {"name":"1.0.0","versionCodes":["30"],"status":"completed"}]}'
yalniz_tam='{"track":"production","releases":[{"name":"1.0.0","versionCodes":["30"],"status":"completed"}]}'

# sorgu <json> <jq ifadesi> <beklenen> <ad> <betik argümanları...>
sinan() {
  local girdi="$1" ifade="$2" beklenen="$3" ad="$4" cikti
  shift 4
  if ! cikti="$(bash "$betik" donustur "$@" <<< "$girdi" 2>/dev/null)"; then echo "FAIL: ${ad} (hata verdi)"; hata=1; return; fi
  [[ "$(jq -c "$ifade" <<< "$cikti" | tr -d '\r')" == "$beklenen" ]] || { echo "FAIL: ${ad} ($(jq -c "$ifade" <<< "$cikti"))"; hata=1; }
}
hatali() {
  local girdi="$1" ad="$2" kod=0
  shift 2
  bash "$betik" donustur "$@" <<< "$girdi" > /dev/null 2> "${TMPDIR:-/tmp}/play-dagitim-test.$$" || kod=$?
  if (( kod == 0 )); then echo "FAIL: ${ad} (hata beklenirdi)"; hata=1
  elif ! grep -q '^HATA: ' "${TMPDIR:-/tmp}/play-dagitim-test.$$"; then echo "FAIL: ${ad} (HATA: iletisi yok)"; hata=1; fi
  rm -f "${TMPDIR:-/tmp}/play-dagitim-test.$$"
}
S='[.releases[] | [.name, .status, .userFraction]]'

# oran 1: yalnızca o sürüm, completed, userFraction yok.
sinan "$tam" '.releases' '[{"name":"1.1.0","versionCodes":["40"],"status":"completed","releaseNotes":[{"language":"tr-TR","text":"yeni"}]}]' "oran 1" oran 1
sinan "$durdurulmus" '.releases | length' 1 "halted + oran 1" oran 1
sinan "$durdurulmus" '.releases[0].status' '"completed"' "halted + oran 1 durumu" oran 1
taslakli='{"track":"production","releases":[
  {"name":"1.2.0","versionCodes":["50"],"status":"draft"},
  {"name":"1.1.0","versionCodes":["40"],"status":"inProgress","userFraction":0.2},
  {"name":"1.0.0","versionCodes":["30"],"status":"completed"}]}'
sinan "$taslakli" "$S" '[["1.1.0","completed",null],["1.2.0","draft",null]]' "oran 1 taslağı korur" oran 1
sinan "$taslakli" "$S" '[["1.2.0","draft",null],["1.1.0","halted",0.2],["1.0.0","completed",null]]' "durdur taslağı korur" durdur
# oran <1: eski completed korunur.
sinan "$tam" "$S" '[["1.1.0","inProgress",0.5],["1.0.0","completed",null]]' "oran 0.5" oran 0.5
sinan "$tam" '.releases[0].releaseNotes[0].text' '"yeni"' "oran notları korur" oran 0.5
# halted yeniden başlar.
sinan "$durdurulmus" "$S" '[["1.1.0","inProgress",0.3],["1.0.0","completed",null]]' "halted + oran 0.3" oran 0.3
# durdur: inProgress -> halted, eskisi korunur, oran kalır.
sinan "$tam" "$S" '[["1.1.0","halted",0.2],["1.0.0","completed",null]]' "durdur" durdur
sinan "$tam" '.track' '"production"' "track alanı korunur" durdur
# hatalar
hatali "$yalniz_tam" "kademeli sürüm yok (oran)" oran 0.5
hatali "$yalniz_tam" "kademeli sürüm yok (oran 1)" oran 1
hatali "$yalniz_tam" "kademeli sürüm yok (durdur)" durdur
hatali '{"track":"production"}' "sürümsüz track" oran 0.5
hatali "$durdurulmus" "zaten durdurulmuş" durdur
hatali "$tam" "oran 0" oran 0
hatali "$tam" "oran 1.5" oran 1.5
hatali "$tam" "oran abc" oran abc
hatali "$tam" "oran yok" oran

# ilk-yayin: alpha'daki completed sürüm production'a completed olarak geçer.
alpha='{"track":"alpha","releases":[
  {"name":"1.27.0","versionCodes":["45"],"status":"draft"},
  {"name":"1.26.0","versionCodes":["44"],"status":"completed","releaseNotes":[{"language":"tr-TR","text":"yeni"}],
   "countryTargeting":{"countries":["TR"],"includeRestOfWorld":false},"userFraction":0.5,"inAppUpdatePriority":3}]}'
notsuz='{"track":"alpha","releases":[{"name":"1.26.0","versionCodes":["44"],"status":"completed"}]}'
bos='{"track":"production"}'
# ikili <alpha JSON> <production JSON>: donustur ilk-yayin'in girdisi.
ikili() { printf '{"alpha":%s,"production":%s}' "$1" "$2"; }
yayinda='[{"name":"1.26.0","versionCodes":["44"],"releaseNotes":[{"language":"tr-TR","text":"yeni"}],"status":"completed"}]'
sinan "$(ikili "$alpha" "$bos")" '.releases' "$yayinda" "ilk yayın" ilk-yayin 44
sinan "$(ikili "$alpha" "$bos")" '.track' '"production"' "ilk yayın production kanalına yazar" ilk-yayin 44
sinan "$(ikili "$alpha" "$bos")" '.releases[0] | [has("countryTargeting"), has("userFraction"), has("inAppUpdatePriority")]' \
  '[false,false,false]' "ilk yayın ülke hedefleme ve oran taşımaz" ilk-yayin 44
sinan "$(ikili "$alpha" '{"track":"production","releases":[]}')" '.releases' "$yayinda" "ilk yayın, boş releases" ilk-yayin 44
sinan "$(ikili "$notsuz" "$bos")" '.releases' '[{"name":"1.26.0","versionCodes":["44"],"status":"completed"}]' "ilk yayın, notsuz sürüm" ilk-yayin 44
taslak='{"track":"production","releases":[{"name":"taslak","versionCodes":["50"],"status":"draft"}]}'
sinan "$(ikili "$alpha" "$taslak")" "$S" '[["1.26.0","completed",null],["taslak","draft",null]]' "ilk yayın taslağı korur" ilk-yayin 44
hatali "$(ikili "$alpha" "$bos")" "alpha'da kod yok" ilk-yayin 43
hatali "$(ikili "$alpha" "$bos")" "alpha'daki sürüm taslak" ilk-yayin 45
hatali "$(ikili '{"track":"alpha"}' "$bos")" "alpha'da sürüm yok" ilk-yayin 44
for durum in completed inProgress halted; do
  uretim="{\"track\":\"production\",\"releases\":[{\"name\":\"1.0.0\",\"versionCodes\":[\"30\"],\"status\":\"${durum}\"}]}"
  hatali "$(ikili "$alpha" "$uretim")" "ilk yayın değil (${durum})" ilk-yayin 44
done
hatali "$(ikili "$alpha" '{"track":"production","releases":[{"status":"draft"},{"versionCodes":["30"],"status":"completed"}]}')" \
  "ilk yayın değil (taslak + completed)" ilk-yayin 44
for kod in abc 0 -1 4.5 ""; do
  hatali "$(ikili "$alpha" "$bos")" "geçersiz kod '${kod}'" ilk-yayin "$kod"
done
hatali "$(ikili "$alpha" "$bos")" "kod yok" ilk-yayin

# Ağ yolu: sahte curl ile istek sırası, gönderilen gövde ve commit reddi.
sahte="$(mktemp -d "${TMPDIR:-/tmp}/play-dagitim-sahte.XXXXXX")"
trap 'rm -rf "$sahte"' EXIT
cat > "$sahte/curl" <<'SAHTE_CURL'
#!/usr/bin/env bash
yontem="" cikti="" url="" govde=""
while (( $# )); do
  case "$1" in
    -X) yontem="$2"; shift 2 ;;
    -o) cikti="$2"; shift 2 ;;
    -H) shift 2 ;;
    --data-binary) govde="$2"; shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
echo "${yontem} ${url#*/applications/*/}" >> "$SAHTE/istekler"
case "${yontem} ${url}" in
  "POST "*/edits) printf '{"id":"e1"}' > "$cikti" ;;
  "GET "*/tracks/alpha) cp "$SAHTE/alpha" "$cikti" ;;
  "GET "*/tracks/production) cp "$SAHTE/production" "$cikti" ;;
  "PUT "*/tracks/production) cp "${govde#@}" "$SAHTE/gonderilen"; printf '{}' > "$cikti" ;;
  "POST "*:commit)
    if [[ -f "$SAHTE/red" ]]; then cp "$SAHTE/red" "$cikti"; echo "curl: (22) 400" >&2; exit 22; fi
    printf '{}' > "$cikti" ;;
esac
SAHTE_CURL
chmod +x "$sahte/curl"
printf '%s' "$alpha" > "$sahte/alpha"
printf '%s' "$bos" > "$sahte/production"

# calistir: ilk-yayin 44'ü sahte curl ile çalıştırır; çıkış kodu $kod'da.
calistir() {
  rm -f "$sahte/istekler" "$sahte/gonderilen"
  kod=0
  SAHTE="$sahte" PATH="$sahte:$PATH" PLAY_ACCESS_TOKEN=deneme GITHUB_ACTIONS="" \
    bash "$betik" ilk-yayin 44 > "$sahte/stdout" 2> "$sahte/stderr" || kod=$?
}
beklenen_istekler='POST edits
GET edits/e1/tracks/alpha
GET edits/e1/tracks/production
PUT edits/e1/tracks/production
POST edits/e1:commit'

calistir
(( kod == 0 )) || { echo "FAIL: ağ yolu ($(cat "$sahte/stderr"))"; hata=1; }
[[ "$(cat "$sahte/istekler" 2>/dev/null)" == "$beklenen_istekler" ]] \
  || { echo "FAIL: ağ yolu istek sırası ($(cat "$sahte/istekler" 2>/dev/null))"; hata=1; }
[[ "$(jq -c '.releases' "$sahte/gonderilen" 2>/dev/null | tr -d '\r')" == "$yayinda" ]] \
  || { echo "FAIL: ağ yolu gönderilen gövde"; hata=1; }

# Commit reddi: Google'ın iletisi aynen görünür, yeniden deneme yok, edit silinir.
ileti="Only releases with status draft may be created on draft app."
printf '{"error":{"code":400,"message":"%s"}}' "$ileti" > "$sahte/red"
calistir
(( kod == 1 )) || { echo "FAIL: commit reddinde çıkış kodu ${kod}"; hata=1; }
grep -qF "$ileti" "$sahte/stderr" || { echo "FAIL: Google'ın hata iletisi görünmüyor ($(cat "$sahte/stderr"))"; hata=1; }
[[ "$(cat "$sahte/istekler" 2>/dev/null)" == "${beklenen_istekler}
DELETE edits/e1" ]] || { echo "FAIL: commit reddinde istek sırası ($(cat "$sahte/istekler" 2>/dev/null))"; hata=1; }
[[ ! -s "$sahte/stdout" ]] || { echo "FAIL: commit reddinde başarı iletisi yazıldı"; hata=1; }

(( hata == 0 )) && echo "play-dagitim: bütün testler geçti"
exit "$hata"
