from PIL import Image

# === Настройки ===
input_path = "red.png"  # путь к исходному изображению
output_path = f"{input_path.split(".")[0]}_line.png"  # путь для сохранения результата
new_color = (0x98, 0xFE, 0xFF, 255)  # цвет 98feff в RGBA

# === Открываем изображение ===
img = Image.open(input_path).convert("RGBA")
pixels = img.load()

width, height = img.size

# === Проходим по всем пикселям ===
for y in range(height):
    for x in range(width):
        r, g, b, a = pixels[x, y]
        if a > 0:  # если пиксель не прозрачный
            pixels[x, y] = new_color  # заменяем цвет

# === Сохраняем результат ===
img.save(output_path)

print("✅ Готово! Изображение сохранено как", output_path)
