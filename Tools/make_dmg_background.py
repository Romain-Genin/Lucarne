# Génère le fond de la fenêtre du DMG (660 × 400, plus une version @2x).
# Usage : python3 Tools/make_dmg_background.py <dossier> <r,g,b haut> <r,g,b bas> <r,g,b flèche>
import sys
from PIL import Image, ImageDraw

out, top, bottom, accent = sys.argv[1], *[tuple(int(v) for v in a.split(",")) for a in sys.argv[2:5]]

def render(scale):
    W, H = 660 * scale, 400 * scale
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    for y in range(H):
        t = y / (H - 1)
        d.line([(0, y), (W, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))

    # Flèche entre l'icône de l'app (x = 165) et Applications (x = 495), à y = 200
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    y = 200 * scale
    x0, x1 = 262 * scale, 384 * scale
    color = accent + (210,)
    ld.line([(x0, y), (x1 - 8 * scale, y)], fill=color, width=10 * scale)
    r = 5 * scale
    ld.ellipse([x0 - r, y - r, x0 + r, y + r], fill=color)
    head = 22 * scale
    ld.polygon([(x1 + 10 * scale, y), (x1 - head + 6 * scale, y - head), (x1 - head + 6 * scale, y + head)], fill=color)
    img = Image.alpha_composite(img.convert("RGBA"), layer).convert("RGB")
    return img

render(1).save(f"{out}/background.png")
render(2).save(f"{out}/background@2x.png")
print("ok")
