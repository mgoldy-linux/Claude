# v0.2 figures: fig1 = email window (from the SA 54321 requirements doc); fig2/fig3 = pages of the P21Dev (testing) print;
# fig4/fig5 = pages of the baseline print. Both are order 6134990 (a branch cash-sales account), saved 2026-11-17.
# Usage: python -I make_figures_v02.py <out_dir>
import sys, os, zipfile
import pymupdf
from PIL import Image
out = sys.argv[1]; os.makedirs(out, exist_ok=True)
z = zipfile.ZipFile(r'C:\Claude\Docs\SA-54321-Order-Ack-Subject-Requirements-v1.0.docx')
open(os.path.join(out, 'fig1.png'), 'wb').write(z.read('word/media/image1.png'))
for pdf, names in ((r'C:\Claude\Docs\OneNoneStock-OrderAck.pdf', ('fig2.png', 'fig3.png')),
                   (r'C:\Claude\Docs\Baseline-OrderAck.pdf', ('fig4.png', 'fig5.png'))):
    d = pymupdf.open(pdf)
    for pg, n in enumerate(names):
        pix = d[pg].get_pixmap(dpi=120)
        Image.frombytes('RGB', (pix.width, pix.height), pix.samples).save(os.path.join(out, n), optimize=True)
        print(n, pix.width, pix.height)
