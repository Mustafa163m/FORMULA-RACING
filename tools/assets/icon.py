"""Composes the app icon and the launch image from the rendered car."""
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

assets = sys.argv[1]
S = 1024
base = Image.new('RGB', (S, S))
draw = ImageDraw.Draw(base)
for y in range(S):
    k = y / S
    draw.line([(0, y), (S, y)], fill=(int(8 + 6 * k), int(18 + 8 * (1 - k)), int(52 - 34 * k)))
glow = Image.new('L', (S, S), 0)
ImageDraw.Draw(glow).ellipse([80, 260, 944, 900], fill=150)
base = Image.composite(Image.new('RGB', (S, S), (0, 120, 190)), base, glow.filter(ImageFilter.GaussianBlur(130)))
draw = ImageDraw.Draw(base, 'RGBA')
for y, x, w, color in ((150, 0, 620, (0, 215, 255, 230)), (205, 0, 430, (255, 255, 255, 200)),
                       (260, 0, 300, (235, 30, 45, 230)), (842, 500, 524, (235, 30, 45, 230)),
                       (897, 640, 384, (255, 255, 255, 190))):
    draw.polygon([(x, y), (x + w, y), (x + w - 42, y + 30), (x - 42, y + 30)], fill=color)
car = Image.open(assets + '/icon_car.png').convert('RGBA')
car = car.crop(car.getbbox())
scale = 960 / car.width
car = car.resize((960, int(car.height * scale)), Image.LANCZOS)
at = ((S - car.width) // 2, (S - car.height) // 2 + 40)
shadow = Image.new('L', (S, S), 0)
shadow.paste(car.split()[3].point(lambda a: a * 3 // 4), (at[0], at[1] + 36))
base = Image.composite(Image.new('RGB', (S, S), (0, 0, 8)), base, shadow.filter(ImageFilter.GaussianBlur(24)))
base.paste(car, at, car)
base.save(assets + '/icon.png')

splash = Image.new('RGB', (1280, 590), (5, 8, 18))
wide = car.resize((760, int(car.height * 760 / car.width)), Image.LANCZOS)
splash.paste(wide, (260, (590 - wide.height) // 2), wide)
splash.save(assets + '/splash.png')
print('icon and splash written')
