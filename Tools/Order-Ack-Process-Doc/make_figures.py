# Builds the three figures for the Order Acknowledgement process document.
#   fig1 = Email Order Acknowledgment window (taken from the SA 54321 requirements doc; already redacted)
#   fig2/fig3 = pages 1 and 2 of a Play test print (order 6062410), customer address block blurred,
#               numbered callouts matching the section table in the document.
# Usage: python -I make_figures.py <out_dir>
import sys, os, zipfile, io
import fitz                                  # PyMuPDF
from PIL import Image, ImageDraw, ImageFilter, ImageFont

out = sys.argv[1]; os.makedirs(out, exist_ok=True)
DOCS = r'C:\Claude\Docs\SA-54321-Order-Ack-Subject-Requirements-v1.0.docx'
PDF  = os.path.expandvars(r'%USERPROFILE%\OneDrive - All Surfaces Inc\Documents\Crystal\Order-Ack\OrdAck6062410.pdf')

z = zipfile.ZipFile(DOCS)
open(os.path.join(out, 'fig1.png'), 'wb').write(z.read('word/media/image1.png'))

DPI = 130; S = DPI / 72.0
doc = fitz.open(PDF)
font = ImageFont.truetype(r'C:\Windows\Fonts\arialbd.ttf', 20)

def callouts(img, items):
    d = ImageDraw.Draw(img)
    for n, ypt in items:
        cx, cy, r = 14 * S, ypt * S, 11
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(200, 30, 30))
        w = d.textlength(str(n), font=font)
        d.text((cx - w / 2, cy - 12), str(n), fill='white', font=font)

for pg, name, items, blur in (
        (0, 'fig2.png', [(1, 70), (2, 172), (3, 256), (4, 312), (8, 716)], (110, 135, 480, 245)),
        (1, 'fig3.png', [(1, 70), (5, 186), (6, 297), (7, 445), (8, 716)], None)):
    pix = doc[pg].get_pixmap(dpi=DPI)
    img = Image.frombytes('RGB', (pix.width, pix.height), pix.samples)
    if blur:                                  # Bill To / Ship To names, addresses, phone (pt coordinates)
        box = tuple(int(v * S) for v in blur)
        img.paste(img.crop(box).filter(ImageFilter.GaussianBlur(9)), box)
    callouts(img, items)
    img.save(os.path.join(out, name), optimize=True)
    print(name, img.size)
