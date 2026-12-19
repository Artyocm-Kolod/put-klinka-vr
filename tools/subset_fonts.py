#!/usr/bin/env python3
"""Готовит подмножества шрифтов Noto Sans и Noto Sans JP (OFL) для проекта.

Использование:
  python3 tools/subset_fonts.py <папка_с_исходными_шрифтами>

В папке должны лежать NotoSans-VF.ttf и NotoSansJP-VF.ttf (вариативные шрифты
из github.com/google/fonts). Скрипт фиксирует начертание (вес 500), оставляет
латиницу, кириллицу, знаки препинания, кану и только те иероглифы, которые
встречаются в файлах проекта (данные техник, скрипты, сцены). Тест
tests/unit/test_fonts.gd проверяет, что все символы из данных покрыты шрифтом.
"""
import os
import sys
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "fonts")
SCAN_EXT = (".json", ".gd", ".tscn", ".tres", ".cfg", ".md", ".txt")
SKIP_DIRS = {".git", ".godot", "addons", "android", "build", ".addon_cache"}

BASE_RANGES = [
    (0x0020, 0x007E),  # ASCII
    (0x00A0, 0x00FF),  # Latin-1
    (0x0100, 0x017F),  # Latin Extended-A (немецкие/итальянские имена в источниках)
    (0x0400, 0x045F),  # Кириллица
    (0x2010, 0x2027),  # тире, кавычки, многоточие
    (0x2030, 0x203A),
    (0x20AC, 0x20AC),
    (0x2116, 0x2116),  # №
    (0x2190, 0x21FF),  # стрелки
    (0x2212, 0x2212),
    (0x2264, 0x2265),
    (0x25A0, 0x25FF),  # геометрические фигуры (▶ ◀ ● ○)
    (0x2713, 0x2717),  # ✓ ✗
]
JP_RANGES = [
    (0x3000, 0x303F),  # знаки препинания CJK
    (0x3040, 0x309F),  # хирагана
    (0x30A0, 0x30FF),  # катакана
    (0xFF01, 0xFF5E),  # полноширинные формы
]


def is_cjk_ideograph(cp: int) -> bool:
    return 0x4E00 <= cp <= 0x9FFF or 0x3400 <= cp <= 0x4DBF or 0xF900 <= cp <= 0xFAFF


def collect_project_chars() -> set:
    chars = set()
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for name in filenames:
            if not name.endswith(SCAN_EXT):
                continue
            try:
                with open(os.path.join(dirpath, name), encoding="utf-8") as f:
                    chars.update(f.read())
            except (UnicodeDecodeError, OSError):
                pass
    return chars


def ranges_to_set(ranges) -> set:
    out = set()
    for a, b in ranges:
        out.update(range(a, b + 1))
    return out


def build(src_path: str, out_path: str, codepoints: set, axes: dict) -> None:
    font = TTFont(src_path)
    if "fvar" in font:
        font = instancer.instantiateVariableFont(font, axes)
    options = subset.Options()
    options.layout_features = ["kern", "liga", "calt", "ccmp", "locl", "mark", "mkmk", "palt", "vert"]
    options.name_IDs = ["*"]
    options.name_legacy = True
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.hinting = False
    sub = subset.Subsetter(options)
    sub.populate(unicodes=sorted(codepoints))
    sub.subset(font)
    font.save(out_path)
    print(f"{os.path.relpath(out_path, ROOT)}: {len(codepoints)} кодов, {os.path.getsize(out_path) // 1024} КБ")


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    src = sys.argv[1]
    os.makedirs(OUT_DIR, exist_ok=True)
    project_chars = collect_project_chars()
    base = ranges_to_set(BASE_RANGES)
    latin_cyr = base | {ord(c) for c in project_chars if ord(c) < 0x2E80 and not is_cjk_ideograph(ord(c))}
    jp = ranges_to_set(JP_RANGES) | {ord(c) for c in project_chars if is_cjk_ideograph(ord(c))}
    # символы, которых нет в основном шрифте (например, ≡), берём из японского
    main_cmap = TTFont(os.path.join(src, "NotoSans-VF.ttf"), lazy=True).getBestCmap()
    jp |= {ord(c) for c in project_chars if ord(c) >= 0x80 and ord(c) not in main_cmap and ord(c) < 0x1F000}
    build(os.path.join(src, "NotoSans-VF.ttf"), os.path.join(OUT_DIR, "NotoSans-UI.ttf"), latin_cyr, {"wght": 500, "wdth": 100})
    build(os.path.join(src, "NotoSansJP-VF.ttf"), os.path.join(OUT_DIR, "NotoSansJP-UI.ttf"), jp | base, {"wght": 500})
    kanji = sorted(chr(c) for c in jp if is_cjk_ideograph(c))
    print("Иероглифов:", len(kanji))
    return 0


if __name__ == "__main__":
    sys.exit(main())
