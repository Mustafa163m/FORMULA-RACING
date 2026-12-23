"""Composes the app icon and the launch image from the rendered car."""
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps

assets = sys.argv[1]
S = 1024
car = Image.open(assets + '/icon_car.png').convert('RGBA')
car = car.crop(car.getbbox())


def backdrop(w, h, horizon):
    """A night circuit: deep sky, a pool of light and streaks of speed."""
    base = Image.new('RGB', (w, h))
    draw = ImageDraw.Draw(base)
    for y in range(h):
        k = y / h
        sky = max(0.0, 1.0 - abs(k - horizon) * 2.6)
        floor = max(0.0, k - horizon)
        draw.line([(0, y), (w, y)], fill=(int(4 + 22 * sky), int(6 + 10 * sky + 4 * floor), int(14 + 34 * sky + 6 * floor)))
    rng = random.Random(7)
    streaks = Image.new('RGB', (w, h))
    draw = ImageDraw.Draw(streaks)
    for _ in range(90):
        y = int(rng.gauss(horizon - 0.08, 0.17) * h)
        x = rng.randrange(-w // 3, w)
        length = rng.randrange(w // 8, w // 2)
        colour = rng.choice([(255, 40, 45), (255, 40, 45), (0, 170, 255), (255, 190, 60), (210, 230, 255)])
        draw.line([(x, y + length // 9), (x + length, y)], fill=colour, width=rng.choice([2, 3, 4, 7]))
    glow = streaks.filter(ImageFilter.GaussianBlur(9))
    base = ImageChops.screen(base, glow)
    base = ImageChops.screen(base, streaks.filter(ImageFilter.GaussianBlur(1.2)).point(lambda v: v // 2))
    lamp = Image.new('L', (w, h), 0)
    ImageDraw.Draw(lamp).ellipse([w * 0.05, h * (horizon - 0.34), w * 0.95, h * (horizon + 0.2)], fill=110)
    lamp = lamp.filter(ImageFilter.GaussianBlur(min(w, h) // 9))
    return ImageChops.screen(base, Image.composite(Image.new('RGB', (w, h), (120, 30, 40)), Image.new('RGB', (w, h)), lamp))


def place(base, width, centre_x, bottom):
    """Stands the car on a glossy floor with its shadow and mirror image."""
    sized = car.resize((width, int(car.height * width / car.width)), Image.LANCZOS)
    x, y = centre_x - sized.width // 2, bottom - sized.height
    mirror = ImageOps.flip(sized)
    fade = Image.linear_gradient('L').resize(mirror.size)
    alpha = ImageChops.multiply(mirror.split()[3], fade.point(lambda v: max(0, 90 - v // 2)))
    base.paste(mirror.filter(ImageFilter.GaussianBlur(3)), (x, bottom - sized.height // 9), alpha)
    shadow = Image.new('L', base.size, 0)
    ImageDraw.Draw(shadow).ellipse([x + width * 0.04, bottom - sized.height * 0.3, x + width * 0.96, bottom + sized.height * 0.06], fill=225)
    base.paste((0, 0, 4), (0, 0), shadow.filter(ImageFilter.GaussianBlur(width // 30)))
    base.paste(sized, (x, y), sized)


def vignette(base):
    mask = Image.new('L', base.size, 0)
    w, h = base.size
    ImageDraw.Draw(mask).ellipse([-w * 0.18, -h * 0.18, w * 1.18, h * 1.18], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(min(w, h) // 7))
    return Image.composite(base, Image.new('RGB', base.size, (1, 2, 6)), mask)


icon = backdrop(S, S, 0.6)
place(icon, 990, S // 2, 800)
draw = ImageDraw.Draw(icon)
# a single racing slash along the bottom edge
for offset, colour in ((0, (222, 28, 40)), (58, (232, 190, 80))):
    draw.polygon([(-20, 922 + offset), (S + 20, 872 + offset), (S + 20, 906 + offset), (-20, 956 + offset)], fill=colour)
vignette(icon).save(assets + '/icon.png')

splash = backdrop(1280, 590, 0.62)
place(splash, 720, 640, 480)
vignette(splash).save(assets + '/splash.png')
print('icon and splash written')
