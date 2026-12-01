"""Generate original schematic art and a transparent token for the raid planner."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "Autosplit"
W, H = 1024, 724
im = Image.new("RGB", (W, H))
im.putdata([
    (int(11 + 13 * v + t), int(24 + 23 * v + t), int(24 + 19 * v + t))
    for y in range(H) for x in range(W)
    for v in [max(0, 1 - ((x - W * .44) / (W * .72)) ** 2 - ((y - H * .42) / (H * .8)) ** 2)]
    for t in [((x * 59 ^ y * 31) % 7 - 3) * .37]
])
d = ImageDraw.Draw(im)
def line(points, fill, width=2):
    pts = [(round(x * W), round(y * H)) for x, y in points]
    d.line(pts, fill=fill, width=width, joint="curve")
def poly(points, fill, edge, width):
    d.polygon([(round(x * W), round(y * H)) for x, y in points], fill=fill, outline=edge, width=width)

outer = [(.14,.05),(.74,.05),(.88,.27),(.88,.78),(.77,.97),(.11,.97),(.05,.80),(.05,.25)]
poly(outer, "#1b3431", "#598073", 3)
inner = [(.17,.09),(.71,.09),(.83,.30),(.83,.76),(.74,.94),(.14,.94),(.09,.78),(.09,.29)]
poly(inner, "#24403a", "#3c645c", 3)
for x in range(11, 84, 4):
    line([(x/100, .13), (x/100, .90)], "#2c4942", 1)
for y in range(13, 91, 5):
    line([(.10, y/100), (.82, y/100)], "#2c4942", 1)
for a,b in [((.10,.33),(.25,.43)),((.10,.67),(.25,.57)),((.82,.33),(.64,.43)),((.82,.67),(.64,.57))]:
    line([a,b], "#517269", 3)
    line([(a[0], 1-a[1]),(b[0],1-b[1])], "#45665e", 1)
rings = [(.32,.40),(.56,.40),(.64,.50),(.56,.64),(.32,.64),(.24,.50)]
line(rings + rings[:1], "#53786c", 3)
line([(.44,.09),(.44,.37)], "#4a6f62", 3)
line([(.44,.65),(.44,.94)], "#4a6f62", 3)
for i,(x,y) in enumerate([(.44,.20),(.23,.50),(.65,.50),(.44,.73)]):
    rx,ry=(.087,.098) if i==3 else (.054,.069)
    d.ellipse(((x-rx)*W,(y-ry)*H,(x+rx)*W,(y+ry)*H),outline="#587c70",width=3)
    d.ellipse(((x-rx+.008)*W,(y-ry+.010)*H,(x+rx-.008)*W,(y+ry-.010)*H),outline="#3e6056",width=2)
line([(.90,.10),(.96,.10),(.96,.90),(.90,.90)], "#3f5e55", 2)
d.rounded_rectangle((1,1,W-2,H-2),radius=12,outline="#4f7265",width=4)
# TGA dimensions are powers of two for older texture engines.
im.resize((1024,512),Image.Resampling.LANCZOS).save(OUT/"SszorakArena.tga")
token = Image.new("RGBA",(64,64))
d = ImageDraw.Draw(token)
d.ellipse((3,3,60,60), fill=(255,255,255,255))
token.save(OUT/"SszorakToken.tga")
