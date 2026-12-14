"""Uygulama simgelerini üretir (Android, web, Windows).

Kullanım (proje klasöründe):  python tools/simge_uret.py . <önizleme_klasörü>
Gerekli: Pillow (pip install pillow) ve Flutter SDK içindeki Material ikon yazı tipi.
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

ROOT = sys.argv[1]
FONT = 'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf'
GLYPH = chr(0xE040)  # Icons.account_balance
NAVY = (0, 59, 92)
TEAL = (0, 144, 168)


def gradient(size):
    img = Image.new('RGBA', (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            px[x, y] = tuple(int(NAVY[i] + (TEAL[i] - NAVY[i]) * t) for i in range(3)) + (255,)
    return img


def glyph_layer(size, scale, color=(255, 255, 255, 255)):
    layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    font = ImageFont.truetype(FONT, int(size * scale))
    d = ImageDraw.Draw(layer)
    bbox = d.textbbox((0, 0), GLYPH, font=font)
    w, h = bbox[2] - bbox[0], bbox[3] - bbox[1]
    d.text(((size - w) / 2 - bbox[0], (size - h) / 2 - bbox[1]), GLYPH, font=font, fill=color)
    return layer


def rounded_mask(size, radius):
    m = Image.new('L', (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
    return m


BIG = 1024
base = gradient(BIG)
full = Image.alpha_composite(base, glyph_layer(BIG, 0.56))          # tam dolu kare
safe = Image.alpha_composite(base, glyph_layer(BIG, 0.42))          # maskable (güvenli alan)
rounded = Image.new('RGBA', (BIG, BIG), (0, 0, 0, 0))
rounded.paste(full, (0, 0), rounded_mask(BIG, int(BIG * 0.22)))     # köşeleri yuvarlak
foreground = glyph_layer(BIG, 0.36)                                 # Android adaptive ön katman


def save(img, rel, size):
    path = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)
    print('yazıldı', rel, size)


# Web / PWA
save(rounded, 'web/icons/Icon-192.png', 192)
save(rounded, 'web/icons/Icon-512.png', 512)
save(safe, 'web/icons/Icon-maskable-192.png', 192)
save(safe, 'web/icons/Icon-maskable-512.png', 512)
save(rounded, 'web/favicon.png', 64)

# Android (eski tip + uyarlanabilir simge ön katmanı)
res = 'android/app/src/main/res'
for name, legacy, fg in [('mdpi', 48, 108), ('hdpi', 72, 162), ('xhdpi', 96, 216),
                         ('xxhdpi', 144, 324), ('xxxhdpi', 192, 432)]:
    save(rounded, f'{res}/mipmap-{name}/ic_launcher.png', legacy)
    save(foreground, f'{res}/mipmap-{name}/ic_launcher_foreground.png', fg)
# Açılış ekranında ortadaki logo
save(rounded, f'{res}/drawable-nodpi/splash_logo.png', 288)

# Windows
ico_path = os.path.join(ROOT, 'windows/runner/resources/app_icon.ico')
rounded.save(ico_path, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print('yazıldı windows ico')

# Önizleme
rounded.resize((256, 256), Image.LANCZOS).save(os.path.join(sys.argv[2], 'icon_preview.png'))
