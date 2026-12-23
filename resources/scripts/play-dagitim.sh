#!/usr/bin/env bash
# Play'deki production kanalını Google Play Developer API ile değiştirir:
# kademeli dağıtımın oranı, durdurma ve ilk herkese açık yayın. Kısa ömürlü erişim belirteci PLAY_ACCESS_TOKEN ortam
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
#   play-dagitim.sh ilk-yayin <sürüm kodu>
#                              Production'da hiç sürüm yokken (ilk herkese açık
#                              yayın) alpha kanalındaki aynı sürüm kodlu
#                              completed sürümü üretime herkese açık (completed)
#                              yükseltir. İlk yayında kademeli dağıtım yoktur;
#                              ülkeler Play Console'da seçilidir. Production'da
#                              completed, inProgress ya da halted sürüm varsa
#                              hiçbir şey değiştirmeden durur.
#   play-dagitim.sh donustur oran <x> | donustur durdur | donustur ilk-yayin <sürüm kodu>
#                              Ağsız: stdin'deki track JSON'unu dönüştürüp yazar
#                              (test için). ilk-yayin girdisi iki kanalı taşıyan
#                              bir nesnedir: {"alpha": <track>, "production": <track>}.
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
  awk -v x="$1" 'BEGIN { exit !(x > 0 && x <= 1) }' || hata "oran '$1' aralık dışı; 0'dan büyük, en çok 1 olmalı."
  awk -v x="$1" 'BEGIN { printf "%.10g", x }'
}

# Sürüm kodunu doğrular (pozitif tam sayı), sayı olarak yazar.
kod_dogrula() {
  [[ "${1:-}" =~ ^[1-9][0-9]*$ ]] || hata "sürüm kodu '${1:-}' pozitif tam sayı değil."
  printf '%s' "$1"
}

# Saf dönüşüm: stdin'de track JSON'u, stdout'ta yeni track JSON'u.
# komut: oran | durdur | ilk-yayin; x: oran için doğrulanmış sayı, ilk-yayin
# için doğrulanmış sürüm kodu.
# oran 1: eski completed sürüm düşer, Play Console'daki taslaklar (draft) kalır.
# ilk-yayin: stdin'de {"alpha": ..., "production": ...}; alpha'da sürüm kodunu
# içeren completed sürümden yalnız name, versionCodes, releaseNotes alınır
# (ülke hedefleme ve oran taşınmaz), production'daki taslaklar korunur;
# production'da taslak dışında sürüm varsa hata.
donustur() {
  local komut="$1" x="${2:-0}" cikti
  if ! cikti="$(jq --arg komut "$komut" --argjson x "$x" --arg kod "$x" '
    if $komut == "ilk-yayin" then
      . as $girdi
      | (($girdi.alpha.releases // [])
         | map(select(.status == "completed"
                      and ((.versionCodes // []) | map(tostring) | index($kod) != null)))
         | .[0]) as $kaynak
      | if $kaynak == null then error("alpha kanalında completed durumlu, \($kod) sürüm kodlu sürüm yok")
        else
          ($girdi.production // {}) as $uretim
          | (($uretim.releases // []) | map(select(.status != "draft"))) as $diger
          | if ($diger | length) > 0 then error("ilk yayın değil; yayin.yml kanallar=production ve play-oran.yml kullan")
            else
              $uretim
              | .releases = [
                  ($kaynak | {name, versionCodes, releaseNotes} | with_entries(select(.value != null)))
                  + {status: "completed"}
                ] + [($uretim.releases // [])[] | select(.status == "draft")]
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
  local komut="$1" x="${2:-0}"
  umask 077
  gecici="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/play-dagitim.XXXXXX")"
  trap temizle EXIT
  basliklari_yaz
  printf '{}' > "$gecici/bos"
  istek POST "${API}/edits" "$gecici/bos"
  edit="$(jq -er '.id' "$gecici/yanit")" || hata "Play edit oluşturmadı."
  if [[ "$komut" == "ilk-yayin" ]]; then
    istek GET "${API}/edits/${edit}/tracks/alpha"
    mv "$gecici/yanit" "$gecici/alpha"
    istek GET "${API}/edits/${edit}/tracks/production"
    jq -n --slurpfile alpha "$gecici/alpha" --slurpfile production "$gecici/yanit" \
      '{alpha: $alpha[0], production: $production[0]}' > "$gecici/girdi"
  else
    istek GET "${API}/edits/${edit}/tracks/production"
    mv "$gecici/yanit" "$gecici/girdi"
  fi
  donustur "$komut" "$x" < "$gecici/girdi" > "$gecici/yeni"
  istek PUT "${API}/edits/${edit}/tracks/production" "$gecici/yeni"
  istek POST "${API}/edits/${edit}:commit"
  edit=""
  case "$komut" in
    durdur) echo "Production dağıtımı durduruldu." ;;
    ilk-yayin) echo "İlk yayın gönderildi: ${x} sürüm kodu production'da herkese açık (completed). Google incelemesi bitince seçili ülkelerde görünür." ;;
    *) if [[ "$x" == "1" ]]; then echo "Production herkese açıldı (%100)."; else echo "Production dağıtım oranı: ${x}."; fi ;;
  esac
}

ana() {
  local x
  case "${1:-}" in
    oran)
      [[ $# -eq 2 ]] || hata "Kullanım: play-dagitim.sh oran <x>"
      x="$(oran_dogrula "$2")"
      uygula oran "$x" ;;
    durdur)
      [[ $# -eq 1 ]] || hata "Kullanım: play-dagitim.sh durdur"
      uygula durdur ;;
    ilk-yayin)
      [[ $# -eq 2 ]] || hata "Kullanım: play-dagitim.sh ilk-yayin <sürüm kodu>"
      x="$(kod_dogrula "$2")"
      uygula ilk-yayin "$x" ;;
    donustur)
      case "${2:-}" in
        oran) x="$(oran_dogrula "${3:-}")"; donustur oran "$x" ;;
        durdur) donustur durdur ;;
        ilk-yayin) x="$(kod_dogrula "${3:-}")"; donustur ilk-yayin "$x" ;;
        *) hata "Kullanım: play-dagitim.sh donustur oran <x> | donustur durdur | donustur ilk-yayin <sürüm kodu>" ;;
      esac ;;
    *) echo "Kullanım: $0 oran <x> | durdur | ilk-yayin <sürüm kodu>" >&2; exit 2 ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  ana "$@"
fi
