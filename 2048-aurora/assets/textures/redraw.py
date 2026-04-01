from PIL import Image
import os

def convert_(input_path):
    # Открываем изображение и конвертируем в RGBA
    image = Image.open(input_path).convert("RGBA")
    pixels = image.load()
    width, height = image.size

    # Заменяем черный на белый с тем же альфа-каналом
    for y in range(height):
        for x in range(width):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue  # прозрачные пиксели не трогаем
            if r == 0 and g == 0 and b == 0:
                pixels[x, y] = (255, 255, 255, a)

    # Рассчитываем отступы по 20% с каждой стороны
    pad_x = int(width * 0.2)
    pad_y = int(height * 0.2)
    new_width = width + pad_x * 2
    new_height = height + pad_y * 2

    # Создаём новое изображение с полной прозрачностью
    new_image = Image.new("RGBA", (new_width, new_height), (0, 0, 0, 0))
    new_image.paste(image, (pad_x, pad_y))

    # Ресайз до 256x256
    resized_image = new_image.resize((256, 256), Image.LANCZOS)

    # Сохраняем с новым именем
    base, ext = os.path.splitext(input_path)
    output_path = f"{base}_white.png"
    resized_image.save(output_path)
    print(f"Сохранено: {output_path}")

# Пример использования
convert_("volume-up.png")
convert_("volume-down.png")
