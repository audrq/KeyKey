#!/usr/bin/env bash
# Play'e otomatik yükleme ayarlarını doğrular ve yükleme adımının
# girdilerini üretir. Yayın zincirinin derleme işinde (onaydan önce, anahtarsız)
# çalışır; hatalı ayar böylece yayın onaylanmadan fark edilir.
#
# Girdi (ortam değişkenleri):
#   PLAY_KANALLARI virgülle ayrılmış Play kanalları (ör. internal,alpha):
#                  internal, alpha, production ya da özel bir kapalı test
#                  kanalının adı. Boşsa internal (dahili test).
#                  production listede yalnızca tek başına olabilir: yükleme
#                  adımı tek bir durumu bütün kanallara uygular.
#   PLAY_ORANI     Yalnızca production'da anlamlı. Production her zaman
#                  kademeli başlar (inProgress): boşsa 0.2; 0 < x <= 0.5 ise x;
#                  0.5'ten büyükse (1 dahil) 0.5'e indirilir ve uyarılır.
#                  Tam yayın play-dagitim.sh ile sonradan yapılır. Test
#                  kanallarında (status: completed) oran yok sayılır.
#   PLAY_PUBSPEC   (isteğe bağlı) pubspec.yaml yolu; varsayılan pubspec.yaml.
#   PLAY_FASTLANE  (isteğe bağlı) fastlane/metadata/android yolu.
#
# Çıktı: tracks=, status=, user_fraction= satırları (stdout ya da --cikti
# dosyası; dosyaya eklenir, GITHUB_OUTPUT için uygundur). Uyarılar stderr'e
# "::warning::" olarak yazılır. Hata: "HATA: ..." stderr'e, çıkış 1.
#
# Kullanım: play-ayarlari.sh [--cikti <dosya>] [--yenilikler <klasör>]
#   --yenilikler: pubspec.yaml'daki derleme numarasının "Yenilikler" metinlerini
#   <klasör>/whatsnew-en-US ve <klasör>/whatsnew-tr-TR olarak yazar.
set -euo pipefail

hata() {
  echo "HATA: $1" >&2
  exit 1
}

cikti=""
yenilikler=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --cikti) [[ $# -ge 2 ]] || hata "--cikti bir dosya ister."; cikti="$2"; shift 2 ;;
    --yenilikler) [[ $# -ge 2 ]] || hata "--yenilikler bir klasör ister."; yenilikler="$2"; shift 2 ;;
    *) echo "Kullanım: $0 [--cikti <dosya>] [--yenilikler <klasör>]" >&2; exit 2 ;;
  esac
done

kes() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  printf '%s' "${s%"${s##*[![:space:]]}"}"
}

liste="$(kes "${PLAY_KANALLARI:-}")"
oran="$(kes "${PLAY_ORANI:-}")"
[[ -n "$liste" ]] || liste="internal"

kanallar=()
uretim=0
kalan="${liste},"
while [[ -n "$kalan" ]]; do
  kanal="$(kes "${kalan%%,*}")"
  kalan="${kalan#*,}"
  [[ -n "$kanal" ]] || hata "kanal listesi '${liste}' boş bir öğe içeriyor."
  if [[ ! "$kanal" =~ ^[A-Za-z0-9_-]+$ ]]; then
    hata "kanal adı '${kanal}' geçersiz; yalnızca harf, rakam, '-' ve '_' olabilir."
  fi
  for onceki in ${kanallar[@]+"${kanallar[@]}"}; do
    [[ "$onceki" != "$kanal" ]] || hata "kanal '${kanal}' listede birden çok kez var."
  done
  kanallar+=("$kanal")
  [[ "$kanal" != "production" ]] || uretim=1
done
kanal_listesi="$(IFS=','; printf '%s' "${kanallar[*]}")"

durum="completed"
kesir=""
if (( uretim == 1 )); then
  if (( ${#kanallar[@]} > 1 )); then
    hata "production yalnızca tek başına yüklenir (kademeli dağıtım); kanallar '${kanal_listesi}'."
  fi
  durum="inProgress"
  if [[ -z "$oran" ]]; then
    kesir="0.2"
  else
    if [[ ! "$oran" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
      hata "oran '${oran}' sayı değil; 0 ile 0.5 arasında bir sayı yaz (ör. 0.2)."
    fi
    if awk -v x="$oran" 'BEGIN { exit !(x > 0 && x <= 0.5) }'; then
      kesir="$oran"
    elif awk -v x="$oran" 'BEGIN { exit !(x > 0.5 && x <= 1) }'; then
      kesir="0.5"
      echo "::warning::Oran '${oran}' 0.5'e indirildi: production her zaman en çok %50 ile başlar. Tam yayın için play-oran.yml'yi çalıştır." >&2
    else
      hata "oran '${oran}' aralık dışı; 0'dan büyük, en çok 1 olmalı."
    fi
  fi
elif [[ -n "$oran" ]]; then
  echo "::warning::Kademeli dağıtım oranı yalnızca production kanalında geçerli; '${kanal_listesi}' için yok sayıldı." >&2
fi

if [[ -n "$yenilikler" ]]; then
  pubspec="${PLAY_PUBSPEC:-pubspec.yaml}"
  fastlane="${PLAY_FASTLANE:-fastlane/metadata/android}"
  [[ -f "$pubspec" ]] || hata "${pubspec} yok."
  numara="$(sed -n 's/^version: *[^+ ]*+\([0-9][0-9]*\).*$/\1/p' "$pubspec" | head -n 1)"
  [[ -n "$numara" ]] || hata "${pubspec} içinde 'version: <ad>+<derleme numarası>' satırı yok."
  mkdir -p "$yenilikler"
  for dil in en-US tr-TR; do
    kaynak="${fastlane}/${dil}/changelogs/${numara}.txt"
    [[ -f "$kaynak" ]] || hata "${kaynak} yok."
    cp "$kaynak" "${yenilikler}/whatsnew-${dil}"
  done
fi

yaz() {
  printf 'tracks=%s\nstatus=%s\nuser_fraction=%s\n' "$kanal_listesi" "$durum" "$kesir"
}
if [[ -n "$cikti" ]]; then
  yaz >> "$cikti"
else
  yaz
fi
