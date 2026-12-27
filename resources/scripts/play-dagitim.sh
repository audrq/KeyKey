#!/usr/bin/env bash
# Play'deki production kanalını Google Play Developer API ile değiştirir:
# kademeli dağıtımın oranı, durdurma ve dahili testten yükseltme. Kısa ömürlü erişim belirteci PLAY_ACCESS_TOKEN ortam
# değişkeninden okunur (iş akışında google-github-actions/auth üretir; kalıcı
# anahtar yoktur). Belirteç komut satırına verilmez: umask 077'li geçici bir
# dizindeki başlık dosyasına yazılır, curl'e -H @dosya ile geçer ve çıkışta
# silinir.
#
# Kullanım:
#   play-dagitim.sh oran <x>   0 < x <= 1. 1: herkese (completed, userFraction
#                              silinir). 1'den küçük: inProgress + userFraction;
#                              durdurulmuş (halted) sürüm de böyle yeniden başlar.
#   play-dagitim.sh durdur     inProgress sürümü durdurur (halted).
#   play-dagitim.sh yukselt <sürüm kodu> <oran>
#                              Dahili testteki completed sürümü üretime taşır.
#   play-dagitim.sh donustur <komut> [argümanlar...]
#                              Ağsız dönüşüm için stdin'den track JSON'u okur.
#                              Yükseltmede {"internal": <track>, "production": <track>} bekler.
# Hata: "HATA: ..." stderr'e, çıkış 1. Edit hata durumunda silinir.
set -euo pipefail

PAKET="io.github.aaudraa.keykey"
API="https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PAKET}"

hata() {
  echo "HATA: $1" >&2
  exit 1
}

# Oranı doğrular, 0 < x <= 1 ise sade sayı olarak yazar.
oran_dogrula() {
  [[ "${1:-}" =~ ^[0-9]+(\.[0-9]+)?$ ]] || hata "oran '${1:-}' sayı değil; 0 ile 1 arasında bir sayı yaz (ör. 0.2, tam yayın için 1)."
  # Yuvarlama, 1'e yakın bir oranı yanlışlıkla tam yayına çevirmesin.
  if [[ "$1" =~ ^0*1(\.0+)?$ ]]; then
    printf '1'
  elif awk -v x="$1" 'BEGIN { exit !(x > 0 && x < 1) }'; then
    printf '0.%s' "${1#*.}"
  else
    hata "oran '$1' aralık dışı; 0'dan büyük, en çok 1 olmalı."
  fi
}

# Sürüm kodunu doğrular (pozitif tam sayı), sayı olarak yazar.
kod_dogrula() {
  [[ "${1:-}" =~ ^[1-9][0-9]*$ ]] || hata "sürüm kodu '${1:-}' pozitif tam sayı değil."
  printf '%s' "$1"
}

# Saf dönüşüm: stdin'de track JSON'u, stdout'ta yeni track JSON'u.
# x: doğrulanmış oran (durdur için 0). Kod yalnızca yükseltmede kullanılır.
donustur() {
  local komut="$1" x="${2:-0}" kod="${3:-}" cikti
  if ! cikti="$(jq --arg komut "$komut" --argjson x "$x" --arg kod "$kod" '
    if $komut == "yukselt" then
      (.internal.releases // [] | map(select(.status == "completed"
        and any(.versionCodes[]?; tostring == $kod))) | first) as $kaynak
      | .production
      | (.releases // []) as $r
      | ([$r[].versionCodes[]? | tonumber] | max // 0) as $en_buyuk
      | if $kaynak == null then error("internal kanalında \($kod) kodunu içeren completed sürüm yok")
        elif any($r[]; .status == "inProgress" or .status == "halted") then
          error("production kanalında inProgress veya halted sürüm var; önce mevcut dağıtımı tamamla")
        elif ($kod | tonumber) <= $en_buyuk then
          error("sürüm kodu \($kod), production kanalındaki en yüksek koddan (\($en_buyuk)) büyük olmalı")
        else
          ($kaynak | {name, versionCodes, releaseNotes} | with_entries(select(.value != null))) as $yeni
          | if $x == 1 then
              .releases = [($yeni + {status: "completed"})] + [$r[] | select(.status == "draft")]
            else
              .releases = [($yeni + {status: "inProgress", userFraction: $x})] + $r
            end
        end
    else
      (.releases // []) as $r
      | ($r | map(.status == "inProgress" or .status == "halted") | index(true)) as $i
      | if $i == null then error("kademeli dağıtımda sürüm yok")
        elif $komut == "durdur" then
          if $r[$i].status != "inProgress" then error("durdurulacak inProgress sürüm yok (sürüm zaten durdurulmuş)")
          else .releases = [$r | to_entries[] | if .key == $i then .value | .status = "halted" else .value end]
          end
        elif $x == 1 then
          .releases = [($r[$i] | .status = "completed" | del(.userFraction))] + [$r[] | select(.status == "draft")]
        else
          .releases = [$r | to_entries[] | if .key == $i then .value | .status = "inProgress" | .userFraction = $x else .value end]
        end
    end
  ' 2>&1)"; then
    cikti="${cikti%%$'\n'*}"
    hata "${cikti#jq: error (at *): }"
  fi
  printf '%s\n' "$cikti"
}

gecici=""
edit=""
temizle() {
  local kod=$?
  if [[ -n "$edit" && -n "$gecici" && -f "$gecici/basliklar" ]]; then
    curl -sS -X DELETE -H @"$gecici/basliklar" -o /dev/null "${API}/edits/${edit}" || true
  fi
  [[ -z "$gecici" ]] || rm -rf "$gecici"
  return "$kod"
}

# istek <yöntem> <url> [gövde dosyası]: yanıt $gecici/yanit'a yazılır.
istek() {
  local yontem="$1" url="$2" govde="${3:-}" ek=()
  if [[ -n "$govde" ]]; then
    ek=(-H 'Content-Type: application/json' --data-binary @"$govde")
  elif [[ "$yontem" == "POST" ]]; then
    # Google gövdesiz POST'u Content-Length olmadan 411 ile reddeder.
    ek=(--data-binary '')
  fi
  if ! curl --fail-with-body -sS -X "$yontem" -H @"$gecici/basliklar" ${ek[@]+"${ek[@]}"} \
      -o "$gecici/yanit" "$url" 2> "$gecici/curl-hata"; then
    local mesaj
    mesaj="$(jq -r '.error.message // .error_description // .error // empty' "$gecici/yanit" 2>/dev/null || true)"
    hata "Play API ${yontem} ${url##*/} başarısız: ${mesaj:-$(head -n 1 "$gecici/curl-hata")}"
  fi
}

# Erişim belirtecini $gecici/basliklar dosyasına başlık olarak yazar.
basliklari_yaz() {
  [[ -n "${PLAY_ACCESS_TOKEN:-}" ]] || hata "PLAY_ACCESS_TOKEN yok."
  [[ "${GITHUB_ACTIONS:-}" != "true" ]] || echo "::add-mask::${PLAY_ACCESS_TOKEN}"
  printf 'Authorization: Bearer %s\n' "$PLAY_ACCESS_TOKEN" > "$gecici/basliklar"
}

uygula() {
  local komut="$1" x="${2:-0}" kod="${3:-}"
  umask 077
  gecici="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/play-dagitim.XXXXXX")"
  trap temizle EXIT
  basliklari_yaz
  printf '{}' > "$gecici/bos"
  istek POST "${API}/edits" "$gecici/bos"
  edit="$(jq -er '.id' "$gecici/yanit")" || hata "Play edit oluşturmadı."
  if [[ "$komut" == "yukselt" ]]; then
    istek GET "${API}/edits/${edit}/tracks/internal"
    mv "$gecici/yanit" "$gecici/internal"
    istek GET "${API}/edits/${edit}/tracks/production"
    jq -n --slurpfile internal "$gecici/internal" --slurpfile production "$gecici/yanit" \
      '{internal: $internal[0], production: $production[0]}' > "$gecici/girdi"
  else
    istek GET "${API}/edits/${edit}/tracks/production"
    mv "$gecici/yanit" "$gecici/girdi"
  fi
  donustur "$komut" "$x" "$kod" < "$gecici/girdi" > "$gecici/yeni"
  istek PUT "${API}/edits/${edit}/tracks/production" "$gecici/yeni"
  istek POST "${API}/edits/${edit}:commit"
  edit=""
  case "$komut" in
    durdur) echo "Production dağıtımı durduruldu." ;;
    yukselt) echo "Yükseltme gönderildi. Sürüm kodu $kod, production oranı $x." ;;
    *) if [[ "$x" == "1" ]]; then echo "Production herkese açıldı (%100)."; else echo "Production dağıtım oranı: ${x}."; fi ;;
  esac
}

ana() {
  local islem=uygula x kod
  if [[ "${1:-}" == donustur ]]; then
    islem=donustur
    shift
  fi
  case "${1:-}" in
    oran)
      [[ $# -eq 2 ]] || hata "Kullanım: play-dagitim.sh oran <x>"
      x="$(oran_dogrula "$2")"
      "$islem" oran "$x" ;;
    durdur)
      [[ $# -eq 1 ]] || hata "Kullanım: play-dagitim.sh durdur"
      "$islem" durdur ;;
    yukselt)
      [[ $# -eq 3 ]] || hata "Kullanım: play-dagitim.sh yukselt <sürüm kodu> <oran>"
      kod="$(kod_dogrula "$2")"
      x="$(oran_dogrula "$3")"
      "$islem" yukselt "$x" "$kod" ;;
    *) echo "Kullanım: $0 [donustur] oran <x> | durdur | yukselt <sürüm kodu> <oran>" >&2; exit 2 ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  ana "$@"
fi
