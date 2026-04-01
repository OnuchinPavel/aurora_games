import glob
import os
import json

def generate_levels_json(levels_folder='levels', output_file='levels.json'):
    # Ищем все json-файлы в папке levels
    json_files = glob.glob(os.path.join(levels_folder, '*.json'))
    
    # Извлекаем имена файлов без пути и расширения
    level_names = [os.path.splitext(os.path.basename(f))[0] for f in json_files]
    
    # Формируем словарь
    data = {"levels": sorted(level_names)}
    
    # Сохраняем в levels.json
    with open(output_file, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

if __name__ == '__main__':
    generate_levels_json()
