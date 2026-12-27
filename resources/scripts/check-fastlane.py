#!/usr/bin/env python3
"""Google Play'in mağaza metinlerini (fastlane/metadata/android) denetler.

Denetlenenler: iki dilde zorunlu dosyalar ve Play'in uzunluk sınırları
(başlık 30, kısa açıklama 80, uzun açıklama 4000 karakter, "Bu sürümdeki
yenilikler" 500 karakter), simge, öne çıkan görsel ve ekran görüntülerinin
boyutları ve pubspec.yaml'daki sürümün yenilikler metni. Yalnızca standart kütüphane kullanır.

Kullanım: python3 resources/scripts/check-fastlane.py   (repo kökünden)
Hata yoksa çıkış 0; her hata için "HATA: <yer>: <neden>" ve çıkış 1.
Ayrıntılar: resources/docs/yayin.md
"""

import re
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FASTLANE = ROOT / "fastlane" / "metadata" / "android"
PUBSPEC = ROOT / "pubspec.yaml"

LOCALES = ("en-US", "tr-TR")
# (dosya, en az, en çok) karakter
TEXTS = (
    ("title.txt", 1, 30),
    ("short_description.txt", 1, 80),
    ("full_description.txt", 1, 4000),
)
CHANGELOG_MAX_CHARS = 500
GITHUB_LINK = re.compile(r"\bgithub\.(?:com|io)\b", re.I)
ICON_SIZE = (512, 512)
FEATURE_SIZE = (1024, 500)
MIN_SCREENSHOTS = 4

errors: list[str] = []


def err(where: Path | str, why: str) -> None:
    if isinstance(where, Path):
        where = where.relative_to(ROOT).as_posix()
    errors.append(f"HATA: {where}: {why}")


def png_size(path: Path) -> tuple[int, int] | None:
    data = path.read_bytes()[:24]
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    return struct.unpack(">II", data[16:24])


def version_code() -> str | None:
    m = re.search(r"^version:\s*[^+\s]+\+(\d+)\s*$", PUBSPEC.read_text(encoding="utf-8"), re.M)
    return m.group(1) if m else None


def check_locale(locale: str, code: str | None) -> None:
    base = FASTLANE / locale
    if not base.is_dir():
        err(base, "dil klasörü yok")
        return
    for name, lo, hi in TEXTS:
        f = base / name
        if not f.is_file():
            err(f, "yok")
            continue
        text = f.read_text(encoding="utf-8").strip()
        if GITHUB_LINK.search(text):
            err(f, "mağaza metninde KeyKey'in sitesini kullan")
        n = len(text)
        if not lo <= n <= hi:
            err(f, f"{n} karakter, {lo}-{hi} olmalı")
    icon = base / "images" / "icon.png"
    if not icon.is_file():
        err(icon, "yok")
    elif png_size(icon) != ICON_SIZE:
        err(icon, f"PNG ve {ICON_SIZE[0]}x{ICON_SIZE[1]} olmalı, {png_size(icon)}")
    shots_dir = base / "images" / "phoneScreenshots"
    shots = sorted(shots_dir.glob("*")) if shots_dir.is_dir() else []
    for s in shots:
        if s.suffix.lower() != ".png" or png_size(s) is None:
            err(s, "yalnızca PNG olabilir")
            continue
        w, h = png_size(s)
        if not (320 <= min(w, h) and max(w, h) <= 3840 and max(w, h) <= 2 * min(w, h)):
            err(s, f"{w}x{h}: kenarlar 320-3840 olmalı, uzun kenar kısanın en çok iki katı")
    graphic = base / "images" / "featureGraphic.png"
    if not graphic.is_file():
        err(graphic, "yok")
    elif png_size(graphic) != FEATURE_SIZE:
        err(graphic, f"PNG ve {FEATURE_SIZE[0]}x{FEATURE_SIZE[1]} olmalı, {png_size(graphic)}")
    if len(shots) < MIN_SCREENSHOTS:
        err(shots_dir, f"{len(shots)} ekran görüntüsü, en az {MIN_SCREENSHOTS}")
    changelogs = base / "changelogs"
    for c in sorted(changelogs.glob("*.txt")) if changelogs.is_dir() else []:
        if not re.fullmatch(r"\d+", c.stem):
            err(c, "adı versionCode olmalı (ör. 4.txt)")
        text = c.read_text(encoding="utf-8").strip()
        if c.stem == str(code) and GITHUB_LINK.search(text):
            err(c, "güncel sürüm notunda KeyKey'in sitesini kullan")
        size = len(text)
        if size > CHANGELOG_MAX_CHARS:
            err(c, f"{size} karakter, en çok {CHANGELOG_MAX_CHARS}")
        if not text:
            err(c, "boş")
    if code is not None and not (changelogs / f"{code}.txt").is_file():
        err(changelogs / f"{code}.txt", "pubspec.yaml'daki sürümün changelog'u yok")


def main() -> int:
    code = version_code()
    if code is None:
        err(PUBSPEC, "version: x.y.z+N satırı okunamadı")
    for locale in LOCALES:
        check_locale(locale, code)
    for e in errors:
        print(e)
    if not errors:
        print("Mağaza metinleri uygun.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
