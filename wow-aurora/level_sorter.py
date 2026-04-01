import os
import json
import random
import shutil
import re
from pathlib import Path


def find_last_level_number(levels_folder):
    """Находит номер последнего уровня в папке levels"""
    if not os.path.exists(levels_folder):
        print(f"Папка {levels_folder} не существует!")
        return 0

    max_number = 0
    pattern = re.compile(r"^(\d+)_.*\.json$")

    for filename in os.listdir(levels_folder):
        match = pattern.match(filename)
        if match:
            number = int(match.group(1))
            max_number = max(max_number, number)

    print(f"Последний номер уровня в папке levels: {max_number}")
    return max_number


def extract_level_name(filename):
    """Извлекает название уровня, убирая номер в начале если он есть"""
    # Убираем расширение .json
    name_without_ext = os.path.splitext(filename)[0]

    # Проверяем, начинается ли имя с числа и нижнего подчеркивания
    pattern = re.compile(r"^\d+_(.+)$")
    match = pattern.match(name_without_ext)

    if match:
        # Если есть номер в начале, возвращаем только название без номера
        level_name = match.group(1)
        print(f"  Обработка: {filename} -> {level_name}")
        return level_name
    else:
        # Если номера нет, возвращаем имя как есть
        return name_without_ext


def collect_level_files(source_folders):
    """Собирает все JSON файлы из указанных папок"""
    level_files = []

    for folder in source_folders:
        if not os.path.exists(folder):
            print(f"Папка {folder} не существует, пропускаем...")
            continue

        print(f"Сканируем папку: {folder}")
        for filename in os.listdir(folder):
            if filename.endswith(".json"):
                file_path = os.path.join(folder, filename)
                level_files.append(file_path)
                print(f"  Найден файл: {filename}")

    return level_files


def reformat_json_file(source_path, target_path):
    """Читает JSON файл и переписывает его в человекочитаемом формате"""
    try:
        # Читаем исходный JSON
        with open(source_path, "r", encoding="utf-8") as f:
            data = json.load(f)

        # Записываем в новый файл с компактным форматированием массивов
        with open(target_path, "w", encoding="utf-8") as f:
            f.write("{\n")

            # Обрабатываем crossword
            if "crossword" in data:
                f.write('  "crossword": [\n')
                for i, row in enumerate(data["crossword"]):
                    # Форматируем каждую строку массива в одну линию
                    row_str = json.dumps(row, ensure_ascii=False)
                    if i < len(data["crossword"]) - 1:
                        f.write(f"    {row_str},\n")
                    else:
                        f.write(f"    {row_str}\n")
                f.write("  ],\n")

            # Обрабатываем letters
            if "letters" in data:
                letters_str = json.dumps(data["letters"], ensure_ascii=False)
                f.write(f'  "letters": {letters_str}\n')

            f.write("}\n")

        return True
    except Exception as e:
        print(f"Ошибка при переформатировании файла: {e}")
        return False


def copy_and_rename_files(level_files, target_folder, start_number):
    """Копирует и переименовывает файлы с новой нумерацией"""
    if not os.path.exists(target_folder):
        os.makedirs(target_folder)
        print(f"Создана папка: {target_folder}")

    # Случайно перемешиваем список файлов
    random.shuffle(level_files)
    print("Файлы перемешаны случайным образом")

    copied_files = []
    current_number = start_number + 1

    for file_path in level_files:
        # Получаем оригинальное имя файла без пути
        original_name = os.path.basename(file_path)

        # Извлекаем название уровня (убираем старый номер если есть и .json)
        level_name = extract_level_name(original_name)

        # Создаем новое имя с номером (форматируем с ведущими нулями для 3 цифр)
        new_filename = f"{current_number:03d}_{level_name}.json"
        new_file_path = os.path.join(target_folder, new_filename)

        try:
            # Копируем файл с переформатированием
            if reformat_json_file(file_path, new_file_path):
                copied_files.append(new_filename)
                print(f"Скопирован: {original_name} -> {new_filename}")
                current_number += 1
            else:
                print(f"Не удалось переформатировать файл: {original_name}")

        except Exception as e:
            print(f"Ошибка при копировании {original_name}: {e}")

    return copied_files


def main():
    # Настройки путей
    levels_folder = "levels"
    source_folders = ["new_levels", "new_levels2"]

    print("=== Скрипт сортировки и нумерации уровней ===")
    print()

    # Находим последний номер уровня
    last_level_number = find_last_level_number(levels_folder)

    # Собираем файлы из исходных папок
    level_files = collect_level_files(source_folders)

    if not level_files:
        print("Не найдено ни одного JSON файла в исходных папках!")
        return

    print(f"\nВсего найдено файлов: {len(level_files)}")
    print(f"Нумерация начнется с номера: {last_level_number + 1:03d}")
    print()

    # Копируем и переименовываем файлы
    copied_files = copy_and_rename_files(level_files, levels_folder, last_level_number)

    print(f"\n=== Отчет о выполнении ===")
    print(f"Успешно обработано файлов: {len(copied_files)}")
    print(f"Новые уровни добавлены в папку: {levels_folder}")
    print(
        f"Диапазон номеров: {last_level_number + 1:03d} - {last_level_number + len(copied_files):03d}"
    )

    if copied_files:
        print("\nСписок созданных файлов:")
        for filename in copied_files:
            print(f"  {filename}")


if __name__ == "__main__":
    main()
