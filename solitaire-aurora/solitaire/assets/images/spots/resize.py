from PIL import Image
import os
from pathlib import Path

def resize_with_center(image_path, target_width=152, target_height=230):
    """
    Увеличивает изображение до заданного размера, 
    размещая исходное содержимое по центру
    """
    # Открываем изображение
    img = Image.open(image_path)
    original_width, original_height = img.size
    original_mode = img.mode
    
    # Создаем новое изображение с прозрачным фоном в том же режиме
    if original_mode == 'RGBA':
        new_img = Image.new('RGBA', (target_width, target_height), (0, 0, 0, 0))
    elif original_mode == 'RGB':
        new_img = Image.new('RGB', (target_width, target_height), (255, 255, 255))
    elif original_mode == 'P':
        # Для режима палитры
        new_img = Image.new('RGBA', (target_width, target_height), (0, 0, 0, 0))
        if 'transparency' in img.info:
            img = img.convert('RGBA')
        else:
            img = img.convert('RGBA')
    else:
        # Для других режимов конвертируем в RGBA
        new_img = Image.new('RGBA', (target_width, target_height), (0, 0, 0, 0))
        img = img.convert('RGBA')
    
    # Вычисляем позицию для центрирования
    x = (target_width - original_width) // 2
    y = (target_height - original_height) // 2
    
    # Вставляем исходное изображение по центру
    if img.mode == 'RGBA':
        new_img.paste(img, (x, y), img)
    else:
        new_img.paste(img, (x, y))
    
    return new_img

def process_all_png():
    """
    Обрабатывает все PNG файлы в текущей директории
    """
    current_dir = Path.cwd()
    png_files = list(current_dir.glob('*.png'))
    
    if not png_files:
        print("PNG файлы не найдены в текущей директории")
        return
    
    print(f"Найдено {len(png_files)} PNG файлов")
    
    for png_file in png_files:
        try:
            print(f"Обработка: {png_file.name}")
            
            # Создаем новое изображение
            new_img = resize_with_center(png_file)
            
            # Сохраняем с тем же именем (перезаписываем)
            new_img.save(png_file, 'PNG')
            
            print(f"✓ Готово: {png_file.name}")
            
        except Exception as e:
            print(f"✗ Ошибка при обработке {png_file.name}: {e}")
    
    print("\nОбработка завершена!")

if __name__ == "__main__":
    process_all_png()