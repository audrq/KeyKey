#!/usr/bin/env bash
# Kaynak olarak yüklenir: source resources/scripts/yeniden-dene.sh
#
# yeniden_dene_indirme <deneme> <bekleme-saniye> <komut> [argümanlar...]
#   Komutu çalıştırır; düşer ve çıktısında geçici Gradle indirme hatası
#   ("status code 429", "Too Many Requests" veya "could not resolve plugin
#   artifact") varsa bekleyip en çok <deneme> kez çalıştırır. Başka bir
#   hatada hemen komutun çıkış koduyla döner. Çıktı gizlenmez.
#
# Neden: Maven Central ve Gradle Plugin Portal GitHub'ın makinelerine zaman
# zaman 429 veriyor ya da eklenti indirirken geçici ağ hatası oluşuyor;
# Gradle eklenti çözümlemesinde asıl ağ nedenini yazmadan yalnızca
# "could not resolve plugin artifact" diyerek düşebiliyor. Yeniden derleme
# aynı kaynaktan aynı çıktıyı verir.
#
# Bedel: Gerçekten var olmayan bir eklenti sürümünde de bütün denemeler
# tükenene kadar beklenir, sonra komut yine özgün çıkış koduyla düşer.
# Test: yeniden-dene-test.sh

yeniden_dene_indirme() {
  local deneme="$1" bekleme="$2" sira=1 kod gunluk
  shift 2
  gunluk="$(mktemp)"
  while true; do
    # Komutun kendi kodu, çağıranın pipefail ve -e ayarından bağımsız okunur.
    kod=0
    { "$@" 2>&1 | tee "$gunluk"; kod=${PIPESTATUS[0]}; } || true
    if (( kod == 0 )); then
      rm -f "$gunluk"
      return 0
    fi
    if (( sira >= deneme )) || ! grep -qE "status code 429|Too Many Requests|could not resolve plugin artifact" "$gunluk"; then
      rm -f "$gunluk"
      return "$kod"
    fi
    echo "UYARI: geçici indirme hatası; ${bekleme} saniye sonra yeniden deneniyor ($sira/$deneme)" >&2
    sleep "$bekleme"
    sira=$((sira + 1))
  done
}
