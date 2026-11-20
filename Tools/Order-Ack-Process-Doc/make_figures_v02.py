# v0.2 figures: fig1 = email window (from the SA 54321 requirements doc); fig2/fig3 = pages of the P21Dev (testing) print;
# fig4/fig5 = pages of the baseline print. Both are order 6134990 (a branch cash-sales account), saved 2026-11-17.
# Usage: python -I make_figures_v02.py <out_dir>
import sys, os, zipfile
import pymupdf
from PIL import Image, ImageDraw, ImageFont
def labelled(img, text, fill):
    # a strip ABOVE the page (never over its content) naming which form it is
    f = ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', 26)
    h = 44
    out = Image.new('RGB', (img.width, img.height + h), 'white')
    out.paste(img, (0, h))
    d = ImageDraw.Draw(out); d.rectangle([0, 0, img.width, h - 4], fill=fill)
    w = d.textlength(text, font=f); d.text(((img.width - w) / 2, 6), text, font=f, fill='white')
    return out
out = sys.argv[1]; os.makedirs(out, exist_ok=True)
z = zipfile.ZipFile(r'C:\Claude\Docs\SA-54321-Order-Ack-Subject-Requirements-v1.0.docx')
open(os.path.join(out, 'fig1.png'), 'wb').write(z.read('word/media/image1.png'))
for pdf, names, lab, col in ((r'C:\Claude\Docs\OneNoneStock-OrderAck.pdf', ('fig2.png', 'fig3.png'), 'CUSTOM FORM - ACKNOWLEDGEMENTS_user (P21Dev, testing)', (0, 90, 140)),
                   (r'C:\Claude\Docs\Baseline-OrderAck.pdf', ('fig4.png', 'fig5.png'), 'STANDARD P21 FORM (baseline)', (90, 90, 90))):
    d = pymupdf.open(pdf)
    for pg, n in enumerate(names):
        pix = d[pg].get_pixmap(dpi=120)
        labelled(Image.frombytes('RGB', (pix.width, pix.height), pix.samples), lab, col).save(os.path.join(out, n), optimize=True)
        print(n, pix.width, pix.height)
