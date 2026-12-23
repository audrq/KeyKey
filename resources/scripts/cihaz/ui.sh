#!/usr/bin/env bash
# Emülatörde/telefonda uiautomator ağacını okumak, düğüme dokunmak ve metin
# yazmak için küçük yardımcı.
#
# Kullanım:
#   resources/scripts/cihaz/ui.sh <seri> nodes
#   resources/scripts/cihaz/ui.sh <seri> tap '<ERE>'
#   resources/scripts/cihaz/ui.sh <seri> wait '<ERE>' [saniye]
#   resources/scripts/cihaz/ui.sh <seri> type '<metin>'
#   resources/scripts/cihaz/ui.sh <seri> shot <dosya>
#
# nodes her düğümü tek satırda şu alanlarla yazar:
#   text|content-desc|resource-id|class|bounds
# Sınıf adının paketi atılır (android.widget.Button -> Button). Böylece
# düğme seçicileri '^\|Add\|\|Button' gibi başından sabitlenebilir.
# tap ilk eşleşen satırın bounds ortasına dokunur; eşleşme yoksa hata verir.
# wait en çok verilen saniye (varsayılan 30) bekler. type boşlukları %s yapar
# ve metni uzak kabuk için tek tırnaklar. shot ekran görüntüsünü dosyaya yazar.
#
# Her dökümden önce /sdcard/u.xml silinir; döküm başarısızsa eski bir ekran
# gösterilmez, komut hata verir.
set -euo pipefail
export MSYS_NO_PATHCONV=1

serial=""
dump_timeout=25

fail() { echo "HATA: $*" >&2; }

# Girdiden (uiautomator XML) node satırlarını ayırıp tek satırlık biçime
# çevirir. Cihaz gerekmez; sınamak için doğrudan çağrılabilir.
parse_nodes() {
  local line text desc resource_id cls bounds re
  while IFS= read -r line; do
    [[ "$line" == *"<node"* ]] || continue
    text=""
    desc=""
    resource_id=""
    cls=""
    bounds=""
    re='(^|[[:space:]])text="([^"]*)"'
    if [[ "$line" =~ $re ]]; then text=${BASH_REMATCH[2]}; fi
    re='(^|[[:space:]])content-desc="([^"]*)"'
    if [[ "$line" =~ $re ]]; then desc=${BASH_REMATCH[2]}; fi
    re='(^|[[:space:]])resource-id="([^"]*)"'
    if [[ "$line" =~ $re ]]; then resource_id=${BASH_REMATCH[2]}; fi
    re='(^|[[:space:]])class="([^"]*)"'
    if [[ "$line" =~ $re ]]; then cls=${BASH_REMATCH[2]}; fi
    re='(^|[[:space:]])bounds="([^"]*)"'
    if [[ "$line" =~ $re ]]; then bounds=${BASH_REMATCH[2]}; fi
    cls=${cls##*.}
    printf '%s|%s|%s|%s|%s\n' "$text" "$desc" "$resource_id" "$cls" "$bounds"
  done < <(tr -d '\r' | tr '>' '\n')
}

# Ekrandaki ağacı döker. Önce eski dosya silinir; böylece başarısız bir
# dökümde (ör. "could not get idle state") önceki ekran okunamaz.
dump_xml() {
  local out status
  status=0
  out=$(timeout "$dump_timeout" adb -s "$serial" shell rm -f /sdcard/u.xml 2>&1) || status=$?
  if (( status != 0 )); then
    fail "eski döküm silinemedi (/sdcard/u.xml): ${out:-çıkış $status}"
    return 1
  fi
  status=0
  out=$(timeout "$dump_timeout" adb -s "$serial" shell uiautomator dump /sdcard/u.xml 2>&1) || status=$?
  if (( status != 0 )); then
    if (( status == 124 )); then
      fail "uiautomator dump ${dump_timeout} saniyede bitmedi."
    else
      fail "uiautomator dump başarısız (çıkış $status): ${out:-çıktı yok}"
    fi
    return 1
  fi
  status=0
  out=$(timeout "$dump_timeout" adb -s "$serial" exec-out cat /sdcard/u.xml 2>/dev/null) || status=$?
  if (( status != 0 )); then
    fail "döküm okunamadı (/sdcard/u.xml); dump başarısız olmuş olabilir."
    return 1
  fi
  if [[ "$out" != *"<hierarchy"* ]]; then
    fail "döküm boş ya da geçersiz (/sdcard/u.xml)."
    return 1
  fi
  printf '%s\n' "$out"
}

print_nodes() {
  local xml
  xml=$(dump_xml) || return 1
  printf '%s\n' "$xml" | parse_nodes
}

tap_pattern() {
  local pattern="$1" lines line bounds_re
  [[ -n "$pattern" ]] || { fail "tap için bir ERE gerekli."; return 1; }
  lines=$(print_nodes) || return 1
  if ! line=$(grep -E -m 1 -- "$pattern" <<<"$lines"); then
    fail "eşleşen düğüm yok: $pattern"
    return 1
  fi
  bounds_re='\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]$'
  if [[ ! "$line" =~ $bounds_re ]]; then
    fail "eşleşen düğümün bounds alanı yok: $line"
    return 1
  fi
  local x1=${BASH_REMATCH[1]} y1=${BASH_REMATCH[2]}
  local x2=${BASH_REMATCH[3]} y2=${BASH_REMATCH[4]}
  local cx=$(( (x1 + x2) / 2 )) cy=$(( (y1 + y2) / 2 ))
  if ! timeout 15 adb -s "$serial" shell input tap "$cx" "$cy" >/dev/null 2>&1; then
    fail "dokunulamadı ($cx, $cy)."
    return 1
  fi
}

wait_pattern() {
  local pattern="$1" limit="${2:-30}" lines last_err start
  [[ -n "$pattern" ]] || { fail "wait için bir ERE gerekli."; return 1; }
  if [[ ! "$limit" =~ ^[0-9]+$ ]]; then
    fail "wait süresi tamsayı olmalı: $limit"
    return 1
  fi
  start=$SECONDS
  last_err=""
  while :; do
    if lines=$(print_nodes 2>&1); then
      last_err=""
      if grep -qE -- "$pattern" <<<"$lines"; then
        return 0
      fi
    else
      last_err=$lines
    fi
    if (( SECONDS - start >= limit )); then
      if [[ -n "$last_err" ]]; then
        printf '%s\n' "$last_err" >&2
      fi
      fail "'$pattern' ${limit} saniye içinde görünmedi."
      return 1
    fi
    sleep 0.5
  done
}

type_text() {
  local raw="$1" encoded out char i quoted
  encoded=${raw// /%s}
  out=""
  for (( i=0; i<${#encoded}; i++ )); do
    char=${encoded:i:1}
    if [[ "$char" == "'" ]]; then
      out+="'\\''"
    else
      out+="$char"
    fi
  done
  quoted="'$out'"
  if ! timeout 15 adb -s "$serial" shell input text "$quoted" >/dev/null 2>&1; then
    fail "metin yazılamadı: $raw"
    return 1
  fi
}

shot_file() {
  local file="$1"
  [[ -n "$file" ]] || { fail "shot için dosya yolu gerekli."; return 1; }
  # Git Bash'te Windows biçimli yol verilirse yerel kabuğun anlayacağı yola çevir.
  if command -v cygpath >/dev/null 2>&1 && [[ "$file" =~ ^[A-Za-z]:[\\/] ]]; then
    file=$(cygpath -u "$file")
  fi
  if ! timeout 30 adb -s "$serial" exec-out screencap -p >"$file"; then
    rm -f "$file"
    fail "ekran görüntüsü alınamadı: $file"
    return 1
  fi
  if [[ ! -s "$file" ]]; then
    rm -f "$file"
    fail "ekran görüntüsü boş: $file"
    return 1
  fi
}

usage() {
  cat >&2 <<'EOF'
Kullanım: resources/scripts/cihaz/ui.sh <seri> <komut> ...
  nodes
  tap '<ERE>'
  wait '<ERE>' [saniye]
  type '<metin>'
  shot <dosya>
EOF
}

main() {
  if (( $# < 2 )) || [[ -z "$1" ]]; then
    usage
    exit 2
  fi
  serial="$1"
  shift
  local command="$1"
  shift
  case "$command" in
    nodes)
      (( $# == 0 )) || { usage; exit 2; }
      print_nodes
      ;;
    tap)
      (( $# == 1 )) || { usage; exit 2; }
      tap_pattern "$1"
      ;;
    wait)
      (( $# == 1 || $# == 2 )) || { usage; exit 2; }
      wait_pattern "$@"
      ;;
    type)
      (( $# == 1 )) || { usage; exit 2; }
      type_text "$1"
      ;;
    shot)
      (( $# == 1 )) || { usage; exit 2; }
      shot_file "$1"
      ;;
    *)
      echo "HATA: bilinmeyen komut: $command" >&2
      usage
      exit 2
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
