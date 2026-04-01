import json
import random
from pathlib import Path

# Список пар color и background
COLOR_BACKGROUND_PAIRS = [
    {"color": "#C83917", "background": "desert"},
    {"color": "#003642", "background": "polar"},
    {"color": "#3498db", "background": "default"},
    {"color": "#311C5F", "background": "mount"},
    {"color": "#003642", "background": "cave"},
]


def process_json_files(folder_path):
    """
    Обрабатывает все JSON файлы в указанной папке.
    - Добавляет случайные color и background, если хотя бы одного из них нет.
    - Перемешивает массив letters, если он присутствует и является списком.
    """
    folder = Path(folder_path)

    if not folder.exists():
        print(f"Ошибка: папка {folder_path} не найдена")
        return

    json_files = list(folder.glob("*.json"))

    if not json_files:
        print(f"В папке {folder_path} не найдено JSON файлов")
        return

    print(f"Найдено {len(json_files)} JSON файлов")

    for json_file in json_files:
        try:
            # Читаем JSON файл
            with open(json_file, "r", encoding="utf-8") as f:
                data = json.load(f)

            added_color_bg = False
            shuffled_letters = False

            # Добавляем color/background, если хотя бы один отсутствует
            if "color" not in data or "background" not in data:
                pair = random.choice(COLOR_BACKGROUND_PAIRS)
                data["color"] = pair["color"]
                data["background"] = pair["background"]
                added_color_bg = True

            # Перемешиваем letters, если это список
            if "letters" in data:
                if isinstance(data["letters"], list):
                    original = list(data["letters"])
                    if len(original) > 1:
                        # Несколько попыток, чтобы порядок действительно изменился
                        for _ in range(5):
                            random.shuffle(data["letters"])
                            if data["letters"] != original:
                                break
                        shuffled_letters = True
                else:
                    print(
                        f"⚠ {json_file.name} - поле 'letters' есть, но оно не список; перемешивание пропущено"
                    )

            # Если изменений нет — просто сообщение и дальше
            if not added_color_bg and not shuffled_letters:
                print(f"✓ {json_file.name} - изменений не требуется")
                continue

            # Записываем обратно в файл
            with open(json_file, "w", encoding="utf-8") as f:
                json.dump(data, f, ensure_ascii=False, indent=2)

            actions = []
            if added_color_bg:
                actions.append(
                    f"добавлено color: {data['color']}, background: {data['background']}"
                )
            if shuffled_letters:
                actions.append("перемешан массив 'letters'")
            print(f"✓ {json_file.name} - " + "; ".join(actions))

        except json.JSONDecodeError:
            print(f"✗ {json_file.name} - ошибка чтения JSON")
        except Exception as e:
            print(f"✗ {json_file.name} - ошибка: {e}")


if __name__ == "__main__":
    # Укажите путь к папке с JSON файлами
    folder_path = "./levels"

    process_json_files(folder_path)
    print("\nГотово!")
