#!/usr/bin/env python3
"""
mass_recolor.py

Заменяет цвет всех непустых пикселей (alpha > 0) на заданный HEX-цвет,
сохраняет результаты как {color}_bomb.png для файлов:
  red.png, yellow.png, blue.png, green.png, orange.png, purple.png
"""

from PIL import Image
import sys
import os
import re

# --- Настройки ---
hex_color = "ffad1f"  # желаемый цвет (можно с # или без)
names = [
    # "red",
    # "yellow",
    # "blue",
    # "green",
    # "orange",
    # "purple",
    "white",
]  # имена входных файлов (без .png)
input_ext = ".png"
# -----------------


def normalize_hex(h: str) -> str:
    """Убирает # и проверяет hex-строку на корректность (3 или 6 символов)."""
    if h.startswith("#"):
        h = h[1:]
    if re.fullmatch(r"[0-9a-fA-F]{3}", h):
        # расширяем короткий формат, e.g. 'abc' -> 'aabbcc'
        h = "".join(ch * 2 for ch in h)
    if not re.fullmatch(r"[0-9a-fA-F]{6}", h):
        raise ValueError(f"Неверный HEX-цвет: '{h}'")
    return h.lower()


def hex_to_rgb(h: str):
    h = normalize_hex(h)
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))


def process_file(in_path: str, out_path: str, new_rgb: tuple):
    try:
        img = Image.open(in_path).convert("RGBA")
    except FileNotFoundError:
        print(f"✖ Файл не найден: {in_path}")
        return False
    except Exception as e:
        print(f"✖ Ошибка открытия {in_path}: {e}")
        return False

    pixels = list(img.getdata())  # получаем список RGBA кортежей
    # заменяем RGB на новый где alpha > 0, иначе оставляем как есть
    new_data = [
        (new_rgb[0], new_rgb[1], new_rgb[2], a) if a > 0 else (r, g, b, a)
        for (r, g, b, a) in pixels
    ]
    img.putdata(new_data)
    try:
        img.save(out_path)
    except Exception as e:
        print(f"✖ Ошибка сохранения {out_path}: {e}")
        return False

    return True


def main():
    try:
        new_rgb = hex_to_rgb(hex_color)
    except ValueError as e:
        print("Ошибка с цветом:", e)
        sys.exit(1)

    curr_dir = os.getcwd()
    print(f"Рабочая папка: {curr_dir}")
    print(f"Заменяем цвет на #{normalize_hex(hex_color)} -> RGB{new_rgb}")
    print()

    for name in names:
        in_file = f"{name}{input_ext}"
        out_file = f"{name}_bomb{input_ext}"
        print(f"-> Обрабатываю {in_file} -> {out_file} ... ", end="")
        ok = process_file(in_file, out_file, new_rgb)
        if ok:
            print("OK")
        else:
            print("FAILED")
    print("\nГотово.")


if __name__ == "__main__":
    main()
