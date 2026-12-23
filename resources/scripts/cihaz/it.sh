#!/usr/bin/env bash
# Entegrasyon testi dosyalarını açık bir cihazda tek tek çalıştırır.
#
# Kullanım: resources/scripts/cihaz/it.sh <seri> f "<dosyalar>"
#
# Belgelenmiş tek kip f'dir: dosyalar boşlukla ayrılmış liste olarak verilir
# (ör. "integration_test/a_test.dart integration_test/b_test.dart"; yalnız
# dosya adı verilirse integration_test/ eklenir). Her dosya ayrı ayrı, kendi
# süre sınırıyla çalışır ve tek satır sonuç yazdırılır; biri düşerse betik
# sıfırdan farklı çıkış koduyla biter.
#
# IT_TIMEOUT: dosya başına en fazla saniye (varsayılan 180). İlk dosya
# derlemeyi de kapsadığı için gerekirse IT_TIMEOUT=560 verilir.
set -euo pipefail
export MSYS_NO_PATHCONV=1

if (( $# < 2 )); then
  echo "Kullanım: resources/scripts/cihaz/it.sh <seri> f \"<dosyalar>\"" >&2
  exit 2
fi

serial="$1"
mode="$2"
shift 2
files="$*"

if [[ "$mode" != "f" ]]; then
  echo "HATA: bilinmeyen kip: $mode (belgelenmiş tek kip: f)" >&2
  exit 2
fi
if [[ -z "$files" ]]; then
  echo "HATA: dosya listesi boş." >&2
  exit 2
fi

limit="${IT_TIMEOUT:-180}"
if [[ ! "$limit" =~ ^[1-9][0-9]*$ ]]; then
  echo "HATA: IT_TIMEOUT pozitif bir tamsayı olmalı: $limit" >&2
  exit 2
fi

root="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$root"

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

failed=0
for file in $files; do
  if [[ "$file" != */* ]]; then
    file="integration_test/$file"
  fi
  if [[ ! -f "$file" ]]; then
    echo "KALDI: $file (dosya yok)"
    failed=1
    continue
  fi
  start=$SECONDS
  status=0
  timeout -k 10 "$limit" flutter test "$file" -d "$serial" --reporter expanded \
    >"$log" 2>&1 || status=$?
  elapsed=$((SECONDS - start))
  if (( status == 0 )); then
    echo "GEÇTİ: $file (${elapsed}s)"
  elif (( status == 124 || status == 137 )); then
    echo "ZAMAN AŞIMI: $file (${elapsed}s, sınır ${limit}s)"
    failed=1
  else
    echo "KALDI: $file (çıkış=$status, ${elapsed}s)"
    tr '\r' '\n' <"$log" \
      | grep -E 'Expected:|Actual:|\[E\]|All tests passed|Some tests failed|^[+][0-9]+' \
      | cut -c1-200 | tail -5 >&2 || true
    failed=1
  fi
done

exit "$failed"
