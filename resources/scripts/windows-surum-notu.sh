#!/usr/bin/env bash
# Yayın notunun Windows bölümü: dosyalar, SmartScreen açıklaması ve SHA-256
# özetleri. Girdi windows-paketle.ps1'in yazdığı SHA256SUMS-windows.txt.
#
# Kullanım: windows-surum-notu.sh <SHA256SUMS-windows.txt>
set -euo pipefail

if [[ $# -ne 1 || ! -f "$1" ]]; then
  echo "Kullanım: $0 <SHA256SUMS-windows.txt>" >&2
  exit 2
fi
# İki satır beklenir: .msix ve -kurulum.exe, ikisi de 64 haneli özetle.
sums="$(mktemp)"
trap 'rm -f "$sums"' EXIT
tr -d '\r' < "$1" > "$sums"
if [[ "$(wc -l < "$sums")" -ne 2 ]] \
  || ! grep -Eq '^[0-9a-f]{64}  KeyKey-[0-9.]+-windows-x64\.msix$' "$sums" \
  || ! grep -Eq '^[0-9a-f]{64}  KeyKey-[0-9.]+-windows-x64-kurulum\.exe$' "$sums"; then
  echo "HATA: $1 beklenen biçimde değil." >&2
  exit 1
fi
setup="$(sed -n 's/^[0-9a-f]\{64\}  \(.*-kurulum\.exe\)$/\1/p' "$sums")"

cat <<NOT

## Windows

- **İki yol:** [Microsoft Store](https://apps.microsoft.com/detail/9N6RL9152D21) Microsoft'un imzasıyla gelir ve kendini günceller; yeni sürüm Store'a Microsoft'un incelemesinden sonra, birkaç gün geç ulaşır. Bu sayfadaki kurucu tarayıcı eklentisi desteğini (Zen ve Firefox), Windows açılınca başlatmayı ve uygulama içi güncellemeyi de içerir: 1.19.0 ve sonrası yeni sürümü kendisi bulur ve ana sayfadaki şeritten kurar (Ayarlar → Hakkında → Güncellemeleri denetle). Daha eski bir sürümden geçerken yeni kurucuyu bir kez indirip çalıştır: eski sürümün üstüne kurar, kasan ve ayarların yerinde kalır.
- **Kurucu (\`${setup}\`):** yönetici izni istemez, kullanıcının kendi klasörüne kurar. İmzasız olduğu için Windows SmartScreen uyarı verir: "Ek bilgi" → "Yine de çalıştır". Dosyanın bu sürümden geldiğini aşağıdaki SHA-256 özetiyle denetleyebilirsin (PowerShell: \`Get-FileHash <dosya>\`).
- **MSIX:** Store'a yüklenen paket; imzasız olduğu için doğrudan kurulmaz.

\`\`\`text
$(cat "$sums")
\`\`\`
NOT
