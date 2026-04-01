from PIL import Image

sizes = [512, 256, 172, 128, 108, 86]

def main():
    img = Image.open("icon.png").convert("RGBA")  # конвертим, чтобы не потерять прозрачность

    for size in sizes:
        resized = img.resize((size, size), Image.Resampling.NEAREST)
        resized.save(f"{size}.png")

if __name__ == "__main__":
    main()
