"""Prepare the supplied art for WoW's power-of-two texture sizes.

Usage: python tools/New-SszorakArt.py <clean arena capture> <user's plan screenshot>
The capture is Blizzard's Sszorak arena as credited by Sidestreet Sloots/Raidstrats.
The transform registers its tiles to the framing in the 755x540 supplied reference.
No guide text, logos or names are included in the arena texture.
"""
from pathlib import Path
import sys
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "Autosplit"
arena = Image.open(sys.argv[1]).convert("RGB")
ref = Image.open(sys.argv[2]).convert("RGB")
assert arena.size == (2560,1440) and ref.size == (755,540), "Expected the registered sources"
# Crop at the visible circle bounds, using the top circle margin on all sides.
# Original logical map space is 668 × 478. Current crop is x 66..516 and y 0..503.
sx, sy = 1.1067 * 755 / 668, 1.1058 * 540 / 478
crop = arena.transform((675, 755), Image.Transform.AFFINE,
                       (sx * 450 / 675, 0, 911.1 + 66 * sx,
                        0, sy * 503 / 755, 683.1),
                       resample=Image.Resampling.BICUBIC)
crop.resize((1024,1024),Image.Resampling.LANCZOS).save(OUT/"SszorakArena.tga")

boss = ref.crop((292,350,372,445)).convert("RGBA")
mask = Image.new("L",boss.size)
d = ImageDraw.Draw(mask)
d.ellipse((2,3,77,77),fill=255)
d.polygon([(19,72),(40,93),(61,72)],fill=255)
boss.putalpha(mask)
boss.resize((64,128),Image.Resampling.LANCZOS).save(OUT/"SszorakBoss.tga")

flame = ref.crop((346,12,377,44)).convert("RGBA")
mask = Image.new("L",flame.size)
ImageDraw.Draw(mask).ellipse((1,1,30,31),fill=255)
flame.putalpha(mask)
flame.resize((32,32),Image.Resampling.LANCZOS).save(OUT/"SszorakFlame.tga")

# Token fill receives the actual roster member's class color in the client.
token = Image.new("RGBA",(64,64))
ImageDraw.Draw(token).ellipse((3,3,60,60),fill=(255,255,255,255))
token.save(OUT/"SszorakToken.tga")
rim = Image.new("RGBA",(64,64))
d=ImageDraw.Draw(rim)
d.ellipse((2,2,61,61),outline=(1,5,5,255),width=6)
for start in range(0,360,34):
    d.arc((4,4,59,59),start,start+23,fill=(228,231,227,255),width=2)
rim.save(OUT/"SszorakRim.tga")
