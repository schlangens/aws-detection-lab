#!/usr/bin/env python3
"""Render the attack-vs-detection terminal animation (docs/demo.gif and .mp4).
No secrets. Frames are drawn with PIL, then assembled with ffmpeg.
Usage: python3 scripts/make-demo.py && see docs/demo.gif
"""
import os, subprocess, shutil, tempfile
from PIL import Image, ImageDraw, ImageFont

W, H = 1040, 600
BG, BAR, FG = (13, 17, 23), (22, 27, 34), (230, 237, 243)
GREEN, GREY, RED, YEL, CYAN = (126, 231, 135), (139, 148, 158), (255, 123, 114), (210, 153, 34), (121, 192, 255)
MONO = "/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Regular.ttf"
MONOB = "/usr/share/fonts/truetype/jetbrains-mono/JetBrainsMono-Bold.ttf"
f = ImageFont.truetype(MONO, 16)
fb = ImageFont.truetype(MONOB, 16)
LH, X0, Y0 = 26, 24, 64

# (kind, text). kind sets colour and whether it "types".
SCRIPT = [
    ("cmd",  "$ stratus detonate aws.persistence.iam-create-admin-user"),
    ("out",  "  [attack] create IAM user, attach admin, mint access key"),
    ("out",  "  [aws]    malicious-iam-user now has AdministratorAccess"),
    ("alert","  WAZUH  AWS privilege escalation AttachUserPolicy  T1098      lvl 12"),
    ("alert","  WAZUH  AWS IAM user created                       T1136.003  lvl 8"),
    ("alert","  WAZUH  AWS IAM access key created                 T1098.001  lvl 8"),
    ("gap",  ""),
    ("cmd",  "$ stratus detonate aws.defense-evasion.cloudtrail-stop"),
    ("out",  "  [attack] stop CloudTrail logging to go dark"),
    ("alert","  WAZUH  AWS CloudTrail logging stopped             T1562.008  lvl 12"),
    ("gap",  ""),
    ("cmd",  "$ aws sts assume-role --role-arn ...role/denied"),
    ("out",  "  [attack] probe a role the key cannot assume"),
    ("alert","  WAZUH  AWS API call denied AssumeRole             T1078      lvl 6"),
    ("gap",  ""),
    ("sum",  "  3 techniques   5 detections   0 missed   source = CloudTrail only"),
]
COLOR = {"cmd": FG, "out": GREY, "alert": RED, "sum": GREEN, "gap": FG}

def draw(revealed, typ_idx, typ_n, cursor):
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 40], fill=BAR)
    for i, c in enumerate((RED, YEL, GREEN)):
        d.ellipse([18 + i * 22, 14, 30 + i * 22, 26], fill=c)
    d.text((96, 12), "aws-detection-lab   attack vs detection from CloudTrail", font=fb, fill=FG)
    y = Y0
    for i in range(revealed):
        kind, text = SCRIPT[i]
        if i == typ_idx:
            text = text[:typ_n]
        font = fb if kind in ("cmd", "sum") else f
        col = COLOR[kind]
        if kind == "alert":
            d.rectangle([X0 - 6, y - 2, W - 12, y + 20], fill=(40, 20, 20))
            d.text((X0, y), "  WAZUH", font=fb, fill=RED)
            d.text((X0 + 70, y), text.split("WAZUH", 1)[1], font=f, fill=(255, 170, 165))
        elif kind == "cmd":
            d.text((X0, y), "$", font=fb, fill=GREEN)
            d.text((X0 + 14, y), text[1:], font=fb, fill=FG)
        else:
            d.text((X0, y), text, font=font, fill=col)
        if i == typ_idx and cursor:
            w = d.textlength(text, font=font)
            d.rectangle([X0 + w + 2, y, X0 + w + 11, y + 18], fill=GREEN)
        y += LH
    return img

frames = []
def hold(img, n):
    for _ in range(n):
        frames.append(img.copy())

blink = 0
for idx in range(len(SCRIPT)):
    kind, text = SCRIPT[idx]
    if kind == "cmd":  # type it out
        for n in range(len(text) + 1):
            blink += 1
            frames.append(draw(idx + 1, idx, n, (blink // 3) % 2))
        hold(draw(idx + 1, idx, len(text), 1), 3)
    else:  # reveal instantly, short pause (alerts linger)
        img = draw(idx + 1, -1, 0, 0)
        hold(img, 7 if kind == "alert" else 4 if kind != "gap" else 1)
hold(frames[-1], 28)  # hold the final summary

tmp = tempfile.mkdtemp()
for i, fr in enumerate(frames):
    fr.save(f"{tmp}/f{i:04d}.png")
os.makedirs("docs", exist_ok=True)
subprocess.run(["ffmpeg", "-y", "-framerate", "12", "-i", f"{tmp}/f%04d.png",
                "-c:v", "libx264", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                "docs/demo.mp4"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
pal = f"{tmp}/pal.png"
subprocess.run(["ffmpeg", "-y", "-i", f"{tmp}/f%04d.png", "-vf", "palettegen", pal],
               check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
subprocess.run(["ffmpeg", "-y", "-framerate", "12", "-i", f"{tmp}/f%04d.png", "-i", pal,
                "-lavfi", "paletteuse", "docs/demo.gif"],
               check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
shutil.rmtree(tmp)
print(f"frames={len(frames)} -> docs/demo.mp4, docs/demo.gif")
