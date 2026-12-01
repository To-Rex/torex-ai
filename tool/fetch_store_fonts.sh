#!/usr/bin/env bash
# Do'kon skrinshotlari uchun emoji shriftini yuklaydi (Noto Color Emoji, OFL).
# Fayl .dart_tool/ ichida turadi va commit qilinmaydi: u 25 MB, ilovaga
# kirmaydi, faqat test/store_screenshots_test.dart da emoji chizish uchun.
set -euo pipefail
cd "$(dirname "$0")/.."
dest=.dart_tool/store_fonts/NotoColorEmoji.ttf
if [[ -s "$dest" ]]; then echo "Bor: $dest"; exit 0; fi
mkdir -p "$(dirname "$dest")"
curl -fsSL -o "$dest" \
  https://raw.githubusercontent.com/google/fonts/main/ofl/notocoloremoji/NotoColorEmoji-Regular.ttf
echo "Yuklandi: $dest"
