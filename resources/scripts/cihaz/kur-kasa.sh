#!/usr/bin/env bash
# İlk kurulum ekranlarını (tanıtım, koşullar, kasa oluşturma, kurtarma
# anahtarı doğrulama) geçerek cihazda geçici bir kasa oluşturur.
#
# Kullanım: resources/scripts/cihaz/kur-kasa.sh <seri> [parola]
#
# Parola verilmezse resources/scripts/deneme-degerleri.txt'teki ana
# parolalardan ASCII olan deneme değeri kullanılır; asla gerçek bir parola
# kullanılmaz. Cihazda kasa zaten varsa betik çalışmayı reddeder ve uygulama
# verisini kendiliğinden temizlemez. Ekranlar Türkçe ya da İngilizce olabilir.
set -euo pipefail
export MSYS_NO_PATHCONV=1

if (( $# < 1 )) || [[ -z "$1" ]]; then
  echo "Kullanım: resources/scripts/cihaz/kur-kasa.sh <seri> [parola]" >&2
  exit 2
fi

serial="$1"
package=io.github.aaudraa.keykey
# deneme-degerleri.txt "Ana parolalar" bölümünden; adb input text ASCII
# dışı karakterleri yazamadığı için ASCII bir deneme değeri seçilir.
password="${2:-dogru-Ana-Parola-47}"

if (( ${#password} < 10 )); then
  echo "HATA: ana parola en az 10 karakter olmalı." >&2
  exit 2
fi

here="$(cd "$(dirname "$0")" && pwd)"
ui_script="$here/ui.sh"
if [[ ! -f "$ui_script" ]]; then
  echo "HATA: $ui_script bulunamadı." >&2
  exit 2
fi

ui() { bash "$ui_script" "$serial" "$@"; }
device() { timeout 15 adb -s "$serial" "$@"; }

if ! device shell pm path "$package" >/dev/null 2>&1; then
  echo "HATA: $package kurulu değil." >&2
  exit 2
fi

# Kasa dosyası varsa hiç başlamadan reddet. run-as yoksa (salt okunur ya da
# başka bir imza) durum bilinmez; o zaman ilk ekrandan anlaşılır.
vault_state() {
  local out
  out=$(timeout 15 adb -s "$serial" shell \
    "run-as $package sh -c 'test -e files/keykey.db && echo VAR || echo YOK'" \
    2>/dev/null | tr -d '\r\n') || out=""
  case "$out" in
    *VAR*) echo var ;;
    *YOK*) echo yok ;;
    *) echo bilinmiyor ;;
  esac
}

state=$(vault_state)
if [[ "$state" == "var" ]]; then
  echo "HATA: cihazda kasa zaten var; kur-kasa veriyi temizlemez." >&2
  exit 2
elif [[ "$state" == "bilinmiyor" ]]; then
  echo "Bilgi: kasa dosyası run-as ile okunamadı; ilk ekran denetlenecek." >&2
fi

# Kilit ekranı animasyonu uiautomator dökümünü kilitleyebilir. Ölçekleri
# çalışma boyunca sıfırla, çıkışta eski değerlerine döndür.
anim_keys=(window_animation_scale transition_animation_scale animator_duration_scale)
declare -A anim_old=()
cleanup() {
  local k val
  for k in "${anim_keys[@]}"; do
    val="${anim_old[$k]:-}"
    if [[ -z "$val" || "$val" == "null" ]]; then
      timeout 10 adb -s "$serial" shell settings delete global "$k" >/dev/null 2>&1 || true
    else
      timeout 10 adb -s "$serial" shell settings put global "$k" "$val" >/dev/null 2>&1 || true
    fi
  done
}
trap cleanup EXIT
for k in "${anim_keys[@]}"; do
  anim_old[$k]=$(device shell settings get global "$k" | tr -d '\r') || anim_old[$k]=null
  device shell settings put global "$k" 0 >/dev/null 2>&1 || true
done

screen_has() {
  local lines
  lines=$(ui nodes 2>/dev/null) || return 1
  grep -qE -- "$1" <<<"$lines"
}

wait_for_screen() {
  local pattern="$1" limit="${2:-60}" start=$SECONDS
  while (( SECONDS - start < limit )); do
    if screen_has "$pattern"; then
      return 0
    fi
    sleep 1
  done
  return 1
}

device shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
device shell wm dismiss-keyguard >/dev/null 2>&1 || true
device shell am force-stop "$package" >/dev/null 2>&1 || true
if ! device shell monkey -p "$package" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; then
  echo "HATA: uygulama başlatılamadı." >&2
  exit 1
fi

first=""
deadline=$((SECONDS + 60))
while (( SECONDS < deadline )); do
  if ! lines=$(ui nodes 2>/dev/null); then
    sleep 1
    continue
  fi
  if grep -qE 'Kasayı aç|Open vault' <<<"$lines"; then
    echo "HATA: cihazda kasa var (kilit ekranı); kur-kasa veriyi temizlemez." >&2
    exit 2
  fi
  if grep -qE 'Atla|Skip|Kasamı oluştur|Create my vault' <<<"$lines"; then
    first=intro
    break
  fi
  if grep -qE 'Kabul et ve devam et|Accept and continue' <<<"$lines"; then
    first=terms
    break
  fi
  if grep -qE 'Kasayı oluştur|Create vault' <<<"$lines"; then
    first=setup
    break
  fi
  sleep 1
done
if [[ -z "$first" ]]; then
  echo "HATA: ilk kurulum ekranı bulunamadı; cihazda kasa olabilir." >&2
  exit 2
fi

if [[ "$first" == "intro" ]]; then
  ui wait 'Atla|Skip' 15
  ui tap 'Atla|Skip'
  if ! wait_for_screen 'Kabul et ve devam et|Accept and continue|Kasayı oluştur|Create vault|Kasayı aç|Open vault' 30; then
    echo "HATA: tanıtımdan sonra kurulum ekranı gelmedi." >&2
    exit 1
  fi
  if screen_has 'Kasayı aç|Open vault'; then
    echo "HATA: cihazda kasa var (kilit ekranı); kur-kasa veriyi temizlemez." >&2
    exit 2
  fi
fi

if screen_has 'Kabul et ve devam et|Accept and continue'; then
  ui tap 'Okudum, anladım|I have read and understood'
  sleep 1
  ui tap 'Kabul et ve devam et|Accept and continue'
  if ! wait_for_screen 'Kasayı oluştur|Create vault|Kasayı aç|Open vault' 30; then
    echo "HATA: koşullardan sonra kurulum ekranı gelmedi." >&2
    exit 1
  fi
  if screen_has 'Kasayı aç|Open vault'; then
    echo "HATA: cihazda kasa var (kilit ekranı); kur-kasa veriyi temizlemez." >&2
    exit 2
  fi
fi

if ! wait_for_screen 'Kasayı oluştur|Create vault' 30; then
  echo "HATA: kasa oluşturma ekranı gelmedi." >&2
  exit 1
fi

# İlk alan odakta gelir. Etiketi dökümde varsa dokunulur; Android 11'de
# EditText etiketi boş gelebilir, o zaman odak zaten alandadır.
sleep 1
if screen_has 'Ana parola|Master password'; then
  ui tap 'Ana parola|Master password'
  sleep 1
fi
ui type "$password"
sleep 1
# Onay alanı odaklanana kadar dökümde görünmez: Göster düğmesi ve alan.
device shell input keyevent 61
sleep 0.5
device shell input keyevent 61
sleep 1
ui type "$password"
sleep 1
# İngilizcede başlık ve düğme aynı ("Create vault"); sınıfı Button olanı seç.
ui tap '(Kasayı oluştur|Create vault).*\|Button\|'

ui wait 'Kaydettim|I saved it' 180
lines=$(ui nodes)
key_re='[0-9A-HJKMNP-TV-Z]{5}(-[0-9A-HJKMNP-TV-Z]{5}){10}'
rec_key=$(grep -m 1 -oE "$key_re" <<<"$lines") || rec_key=""
if [[ -z "$rec_key" ]]; then
  echo "HATA: kurtarma anahtarı ekrandan okunamadı." >&2
  exit 1
fi
rec_key=${rec_key//-/}

ui tap 'Kaydettim|I saved it'
ui wait 'Doğrula ve kasayı aç|Confirm and open the vault' 30
sleep 1
if screen_has 'Kurtarma anahtarı|Recovery key'; then
  ui tap 'Kurtarma anahtarı|Recovery key'
  sleep 1
fi
ui type "$rec_key"
sleep 1
ui tap 'Doğrula ve kasayı aç|Confirm and open the vault'

if ! wait_for_screen 'Ana sayfa|Home' 180; then
  echo "HATA: kasa açılmadı (ana sayfa görünmedi)." >&2
  exit 1
fi
echo "Kasa oluşturuldu: $serial"
