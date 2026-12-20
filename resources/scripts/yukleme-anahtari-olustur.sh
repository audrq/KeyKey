#!/usr/bin/env bash
# KeyKey'in Google Play yükleme anahtarını oluşturur, şifreli arşive koyar,
# arşivi D: diskine (USB bellek E: takılıysa oraya da) kopyalar, anahtarı
# GitHub'daki "yayin" ortamına yükler ve şifresiz dosyaları siler.
#
# Yükleme anahtarı yalnızca Play'e gönderilen AAB'yi imzalar. Uygulamanın
# asıl imza anahtarı Google'dadır (Play App Signing). Yükleme anahtarı
# kaybolursa Play Console'dan yenisi istenebilir; bkz. resources/docs/yayin.md.
#
# Parolalar ekrana yazılmaz ve hiçbir yere kaydedilmez. Senin bilmen gereken
# tek parola, şimdi seçeceğin ARŞİV PAROLASI. Anahtarın kendi parolası rastgele
# üretilir ve arşivin içindeki bilgi dosyasında durur.
#
# Kullanım: bash resources/scripts/yukleme-anahtari-olustur.sh [--deneme]
#   --deneme  Geçici bir klasöre yazar, GitHub'a hiçbir şey göndermez.
set -euo pipefail

# Git Bash "/" ile başlayan değerleri Windows programlarına yol sanıp çevirir;
# parola keytool'a çevrilmeden gitmeli. Bu yüzden geçici klasör de aşağıda
# Windows yolu (C:/...) olarak verilir.
export MSYS2_ENV_CONV_EXCL='*' MSYS2_ARG_CONV_EXCL='*'

KEYTOOL="${KEYTOOL:-/c/Program Files/Android/Android Studio/jbr/bin/keytool.exe}"
SEVENZIP="${SEVENZIP:-/c/Program Files/7-Zip/7z.exe}"
REPO="audrq/KeyKey"
NAME="keykey-yukleme-anahtari"
ALIAS="keykey-upload"

trial=0
if [[ "${1:-}" == "--deneme" ]]; then
  trial=1
elif [[ $# -gt 0 ]]; then
  echo "Kullanım: $0 [--deneme]" >&2
  exit 2
fi

for tool in "$KEYTOOL" "$SEVENZIP"; do
  [[ -x "$tool" ]] || { echo "HATA: bulunamadı: $tool" >&2; exit 1; }
done

if (( trial )); then
  TARGETS=("$(cygpath -m "$(mktemp -d)")/hedef")
  echo "Deneme: arşiv $TARGETS klasörüne yazılacak, GitHub'a bir şey gönderilmeyecek."
else
  command -v gh >/dev/null || { echo "HATA: gh yok." >&2; exit 1; }
  gh auth status >/dev/null 2>&1 || { echo "HATA: gh oturumu açık değil (gh auth login)." >&2; exit 1; }
  # Arşiv yazıldıktan sonra GitHub adımı düşerse betik ikinci kez çalışmaz
  # (var olan arşivin üstüne yazmaz); bu yüzden GitHub tarafı önce denenir.
  gh api "repos/$REPO/environments/yayin" >/dev/null 2>&1 \
    || { echo "HATA: $REPO deposunda \"yayin\" ortamı yok ya da erişilemiyor." >&2; exit 1; }
  gh secret list --env yayin --repo "$REPO" >/dev/null 2>&1 \
    || { echo "HATA: \"yayin\" ortamının gizli değerlerine erişim yok (gh auth refresh -s repo)." >&2; exit 1; }
  TARGETS=("/d/KeyKey-yukleme-anahtari")
  [[ -d /e ]] && TARGETS+=("/e/KeyKey-yukleme-anahtari")
fi
for target in "${TARGETS[@]}"; do
  if [[ -e "$target/$NAME.7z" ]]; then
    echo "HATA: $target/$NAME.7z zaten var. Var olan bir anahtarın üstüne yazılmaz." >&2
    exit 1
  fi
done

echo "Arşiv parolasını seç. En az 16 karakter; bir cümle olabilir."
echo "Bu parolayı KÂĞIDA YAZ. Kaybolursa arşiv açılamaz."
while true; do
  read -r -s -p "Arşiv parolası: " ARCHIVE_PW; echo
  read -r -s -p "Tekrar: " ARCHIVE_PW2; echo
  if [[ "$ARCHIVE_PW" != "$ARCHIVE_PW2" ]]; then
    echo "Parolalar aynı değil, yeniden dene."
  elif (( ${#ARCHIVE_PW} < 16 )); then
    echo "En az 16 karakter olmalı, yeniden dene."
  else
    break
  fi
done
unset ARCHIVE_PW2

work="$(cygpath -m "$(mktemp -d)")"
cleanup() { rm -rf "$work"; }
trap cleanup EXIT

# Anahtarın parolası: rastgele, ekrana yazılmaz. PKCS12'de depo ve anahtar
# parolası aynıdır. Git Bash'teki openssl satırı CR LF ile bitirebilir; ikisi
# de silinir.
KEYKEY_STORE_PW="$(openssl rand -base64 33 | tr -d '\r\n')"
export KEYKEY_STORE_PW

echo "Anahtar oluşturuluyor (RSA 4096, 30 yıl)..."
"$KEYTOOL" -genkeypair -keystore "$work/$NAME.jks" -storetype PKCS12 \
  -alias "$ALIAS" -keyalg RSA -keysize 4096 -validity 10950 \
  -dname "CN=KeyKey Upload" \
  -storepass:env KEYKEY_STORE_PW -keypass:env KEYKEY_STORE_PW

cert="$("$KEYTOOL" -list -v -keystore "$work/$NAME.jks" -storepass:env KEYKEY_STORE_PW \
  | tr -d '\r' | sed -n 's/^[[:space:]]*SHA256: //p' | head -n 1 | tr -d ':' | tr 'A-F' 'a-f')"
[[ ${#cert} == 64 ]] || { echo "HATA: sertifika özeti okunamadı." >&2; exit 1; }

cat > "$work/bilgi.txt" <<EOF
KeyKey Google Play yükleme anahtarı
Oluşturma: $(date -u +%Y-%m-%dT%H:%MZ)
Dosya: $NAME.jks (PKCS12)
Takma ad (alias): $ALIAS
Depo ve anahtar parolası: $KEYKEY_STORE_PW
Sertifika SHA-256: $cert
Geçerlilik: 30 yıl, RSA 4096, CN=KeyKey Upload

GitHub'a geri yüklemek (repo $REPO, ortam yayin):
  KEYKEY_UPLOAD_KEYSTORE_BASE64   = base64 -w0 $NAME.jks
  KEYKEY_UPLOAD_KEYSTORE_PASSWORD = yukarıdaki parola
  KEYKEY_UPLOAD_KEY_PASSWORD      = yukarıdaki parola
  KEYKEY_UPLOAD_KEY_ALIAS         = $ALIAS
  değişken KEYKEY_UPLOAD_CERT_SHA256 = yukarıdaki özet
Ayrıntılar: resources/docs/yayin.md
EOF

echo "Şifreli arşiv hazırlanıyor (7z, AES-256, dosya adları da gizli)..."
(cd "$work" && "$SEVENZIP" a -t7z -mhe=on -mx=9 -p"$ARCHIVE_PW" "$NAME.7z" "$NAME.jks" bilgi.txt >/dev/null)
"$SEVENZIP" t -p"$ARCHIVE_PW" "$work/$NAME.7z" >/dev/null
echo "Arşiv parolayla açılabiliyor."
archive_sha="$(sha256sum "$work/$NAME.7z" | cut -d' ' -f1)"

for target in "${TARGETS[@]}"; do
  mkdir -p "$target"
  cp "$work/$NAME.7z" "$target/"
  copy_sha="$(sha256sum "$target/$NAME.7z" | cut -d' ' -f1)"
  [[ "$copy_sha" == "$archive_sha" ]] || { echo "HATA: $target kopyası bozuk." >&2; exit 1; }
  echo "Kopyalandı ve doğrulandı: $target/$NAME.7z"
done

if (( trial )); then
  echo "Deneme: GitHub adımı atlandı."
else
  echo "GitHub'daki yayin ortamına yükleniyor..."
  base64 -w0 "$work/$NAME.jks" | gh secret set KEYKEY_UPLOAD_KEYSTORE_BASE64 --env yayin --repo "$REPO"
  printf '%s' "$KEYKEY_STORE_PW" | gh secret set KEYKEY_UPLOAD_KEYSTORE_PASSWORD --env yayin --repo "$REPO"
  printf '%s' "$KEYKEY_STORE_PW" | gh secret set KEYKEY_UPLOAD_KEY_PASSWORD --env yayin --repo "$REPO"
  printf '%s' "$ALIAS" | gh secret set KEYKEY_UPLOAD_KEY_ALIAS --env yayin --repo "$REPO"
  gh variable set KEYKEY_UPLOAD_CERT_SHA256 --body "$cert" --repo "$REPO"
fi
unset KEYKEY_STORE_PW ARCHIVE_PW

echo
echo "Bitti. Şifresiz anahtar silindi; yalnızca şifreli arşivler kaldı."
echo "Sertifika SHA-256: $cert"
echo "Arşiv SHA-256:     $archive_sha"
(( trial )) || echo "Kalan adımlar: arşivi Google Drive'a yükle, parolayı kâğıda yaz."
