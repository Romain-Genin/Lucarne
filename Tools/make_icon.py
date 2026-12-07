# Génère l’icône de l’app (AppIcon.icns + aperçus PNG) dans le dossier donné.
# Usage : pip install pillow && python3 Tools/make_icon.py /chemin/du/dossier
import sys
from PIL import Image, ImageDraw, ImageFilter

S = 2048
k = S / 1024
def B(x0, y0, x1, y1): return [int(x0 * k), int(y0 * k), int(x1 * k), int(y1 * k)]
def mask(rect, r):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle(rect, radius=int(r * k), fill=255)
    return m

icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
body = B(100, 100, 924, 924)

shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(shadow).rounded_rectangle(B(100, 116, 924, 940), radius=int(185 * k), fill=(40, 10, 10, 110))
icon.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(28 * k)))

# Dégradé corail → rouge profond
top, bottom = (255, 128, 92), (214, 44, 72)
grad = Image.new("RGBA", (S, S))
gd = ImageDraw.Draw(grad)
for y in range(S):
    t = min(max((y - body[1]) / (body[3] - body[1]), 0), 1)
    gd.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
icon.paste(grad, (0, 0), mask(body, 185))

layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)

# Écran ultra-large (32:9)
sx0, sx1 = 140, 884
sw = sx1 - sx0
sh = sw * 9 / 32
sy0 = 455 - sh / 2
sy1 = sy0 + sh
d.rounded_rectangle(B(sx0, sy0, sx1, sy1), radius=int(26 * k), fill=(120, 10, 30, 70),
                    outline=(255, 255, 255, 235), width=int(14 * k))
# Pied de l'écran
d.rounded_rectangle(B(477, sy1 + 22, 547, sy1 + 112), radius=int(10 * k), fill=(255, 255, 255, 190))
d.rounded_rectangle(B(372, sy1 + 104, 652, sy1 + 134), radius=int(15 * k), fill=(255, 255, 255, 225))

# Zone 16:9 au centre de l'écran
zh = sh - 56
zw = zh * 16 / 9
zx0 = (sx0 + sx1) / 2 - zw / 2
zy0 = sy0 + 28
zone = (zx0, zy0, zx0 + zw, zy0 + zh)

glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(glow).rounded_rectangle(B(*zone), radius=int(16 * k), fill=(255, 255, 255, 170))
icon.alpha_composite(layer)
icon.alpha_composite(glow.filter(ImageFilter.GaussianBlur(22 * k)))
layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)
d.rounded_rectangle(B(*zone), radius=int(16 * k), fill=(255, 255, 255, 255))
# Contenu stylisé dans la zone
cx0 = zone[0] + 30
d.rounded_rectangle(B(cx0, zone[1] + 30, cx0 + zw * 0.45, zone[1] + 52), radius=int(11 * k), fill=(226, 70, 84, 150))
d.rounded_rectangle(B(cx0, zone[1] + 72, cx0 + zw * 0.3, zone[1] + 92), radius=int(10 * k), fill=(226, 70, 84, 90))

icon.alpha_composite(layer)

# Point « en direct » dans le coin de la zone
pd = ImageDraw.Draw(icon)
lx, ly, lr = zone[2] - 40, zone[1] + 40, 17
pd.ellipse(B(lx - lr - 7, ly - lr - 7, lx + lr + 7, ly + lr + 7), fill=(255, 210, 214, 255))
pd.ellipse(B(lx - lr, ly - lr, lx + lr, ly + lr), fill=(232, 36, 58, 255))

final = icon.resize((1024, 1024), Image.LANCZOS)
out = sys.argv[1]
final.save(out + "/AppIcon-1024.png")
final.save(out + "/AppIcon.icns", sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
final.resize((256, 256), Image.LANCZOS).save(out + "/AppIcon-256.png")
print("ok")
