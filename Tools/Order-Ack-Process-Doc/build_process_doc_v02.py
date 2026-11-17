# Builds Docs\Order-Acknowledgement-Process-Document-v0.2.docx from the ASI design-document template.
# Rules (memory: feedback_docx_from_template_packaging_traps): copy every entry straight from the template zip,
# replace only word/document.xml (+ docProps/core.xml, + the new images/rels), assert _rels/.rels is present.
# Usage: python -I build_process_doc.py <figs_dir> <out_docx>
import sys, os, re, zipfile
from xml.sax.saxutils import escape
from PIL import Image

FIGS, OUT = sys.argv[1], sys.argv[2]
TEMPLATE = r'C:\Claude\Docs\ASI-Design-Document-Template-v1.0.docx'
TODAY = 'November 17, 2026'
CREATED = 'November 11, 2026'

# ----------------------------------------------------------------- XML helpers
def runs(text, base=''):
    """**bold** markup -> runs. base = extra rPr children for every run."""
    out = []
    for i, part in enumerate(text.split('**')):
        if part == '':
            continue
        rpr = base + ('<w:b/>' if i % 2 else '')
        rpr = f'<w:rPr>{rpr}</w:rPr>' if rpr else ''
        out.append(f'<w:r>{rpr}<w:t xml:space="preserve">{escape(part)}</w:t></w:r>')
    return ''.join(out)

def para(style, text='', ppr_extra='', base=''):
    return f'<w:p><w:pPr><w:pStyle w:val="{style}"/>{ppr_extra}</w:pPr>{runs(text, base)}</w:p>'

def body(text):            return para('BodyText', text)
def note(text):            return para('BodyText', text, base='<w:i/><w:color w:val="595959"/>')
def blank():               return '<w:p><w:pPr><w:pStyle w:val="BodyText"/></w:pPr></w:p>'
def h2(text):              return '<w:p><w:r><w:br w:type="page"/></w:r></w:p>' + para('Heading2', text)
def h3(text, first=False): return para('HeadingBar' if first else 'Heading3Bar') + para('Heading3', text)
def h4(text):              return para('Heading4', text)
def h5(text):              return para('Heading5', text)
def bullet(text):
    return para('BodyText', text, '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="23"/></w:numPr><w:ind w:left="2880" w:hanging="360"/>')

SZ18 = '<w:sz w:val="18"/>'
def cell(w, content, header=False, keep=False):
    items = content if isinstance(content, list) else [content]
    style = 'TableHeading' if header else 'TableText'
    ps = ''
    for t in items:
        kn = '<w:keepNext/>' if keep else ''
        ps += (f'<w:p><w:pPr><w:pStyle w:val="{style}"/>{kn}<w:rPr><w:sz w:val="18"/></w:rPr></w:pPr>'
               + runs(t, SZ18) + '</w:p>')
    return f'<w:tc><w:tcPr><w:tcW w:w="{w}" w:type="dxa"/></w:tcPr>{ps}</w:tc>'

def table(widths, header, rows):
    keep_rows = len(rows) <= 8                     # short tables stay together; long ones may break between rows
    tw = sum(widths)
    x = ('<w:tbl><w:tblPr>'
         f'<w:tblW w:w="{tw}" w:type="dxa"/><w:tblBorders>'
         '<w:top w:val="single" w:sz="6" w:space="0" w:color="auto"/><w:left w:val="single" w:sz="6" w:space="0" w:color="auto"/>'
         '<w:bottom w:val="single" w:sz="6" w:space="0" w:color="auto"/><w:right w:val="single" w:sz="6" w:space="0" w:color="auto"/>'
         '<w:insideH w:val="single" w:sz="4" w:space="0" w:color="auto"/><w:insideV w:val="single" w:sz="4" w:space="0" w:color="auto"/>'
         '</w:tblBorders><w:tblLayout w:type="fixed"/><w:tblCellMar><w:left w:w="96" w:type="dxa"/><w:right w:w="96" w:type="dxa"/></w:tblCellMar>'
         '<w:tblLook w:val="04A0" w:firstRow="1" w:lastRow="0" w:firstColumn="1" w:lastColumn="0" w:noHBand="0" w:noVBand="1"/></w:tblPr>'
         '<w:tblGrid>' + ''.join(f'<w:gridCol w:w="{w}"/>' for w in widths) + '</w:tblGrid>')
    x += '<w:tr><w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>' + ''.join(cell(w, h, True, True) for w, h in zip(widths, header)) + '</w:tr>'
    for i, r in enumerate(rows):
        keep = keep_rows and i < len(rows) - 1
        assert len(r) == len(widths), r
        x += '<w:tr><w:trPr><w:cantSplit/></w:trPr>' + ''.join(cell(w, c, False, keep) for w, c in zip(widths, r)) + '</w:tr>'
    return x + '</w:tbl>' + blank()                # a table must be followed by a paragraph

_img_n = [0]
IMAGES = []                                         # (rid, zip_name, local_path)
def figure(path, descr, caption, cx=5029200):
    _img_n[0] += 1
    n = _img_n[0]; rid = f'rId{100 + n}'; zname = f'word/media/image{100 + n}.png'
    IMAGES.append((rid, zname, path))
    w, h = Image.open(path).size
    cy = int(cx * h / w)                            # default 5.5in wide = the Body Text column
    pic = (f'<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="{cx}" cy="{cy}"/>'
           f'<wp:effectExtent l="0" t="0" r="0" b="0"/><wp:docPr id="{9000 + n}" name="Picture {n}" descr="{escape(descr)}"/>'
           '<wp:cNvGraphicFramePr><a:graphicFrameLocks xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" noChangeAspect="1"/></wp:cNvGraphicFramePr>'
           '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
           f'<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:nvPicPr><pic:cNvPr id="{9000 + n}" name="Picture {n}"/><pic:cNvPicPr/></pic:nvPicPr>'
           f'<pic:blipFill><a:blip r:embed="{rid}"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
           f'<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="{cx}" cy="{cy}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
           '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r>')
    return ('<w:p><w:pPr><w:pStyle w:val="BodyText"/><w:keepNext/></w:pPr>' + pic + '</w:p>'
            + para('BodyText', caption, base='<w:i/><w:sz w:val="18"/>'))

def meta(label, value):
    return ('<w:p><w:pPr><w:pStyle w:val="StyleBodyTextAfter0pt"/></w:pPr><w:r><w:rPr><w:b/></w:rPr>'
            f'<w:t xml:space="preserve">{escape(label)} </w:t></w:r>{runs(value)}</w:p>')

# ----------------------------------------------------------------- content
B = []                                              # body parts
add = B.append

# ---- title block
add(para('TitleBar'))
add(para('Title', 'Process Document')); add(para('Title'))
add(para('Title', 'Order Acknowledgement')); add(para('Title'))
add(para('Title', 'Steps, Email and Report - Baseline vs. Customized')); add(para('Title'))
add(para('BodyText'))
add(meta('Ticket:', 'SA 54321 (Jossy Vadakkel\u2019s mapping request). Related tickets: SA 53334, SA 53475, SA 58047'))
add(meta('Author(s):', 'Mark Goldyn, Business Applications'))
add(meta('Creation Date:', CREATED))
add(meta('Last Updated:', TODAY))
add(meta('Version:', '0.2'))
add(meta('Status:', 'Draft for review. **Describes the email process and the report as they are in P21Dev, a testing environment. The changes marked "testing" are not in Production.** The baseline is a print of the standard P21 form; the comparison is of printed output, not of the Crystal formulas (see Open Issue 2).'))
add(para('BodyText'))
add(para('TOCHeading1', 'Contents'))
add('<w:p><w:pPr><w:pStyle w:val="TOC2"/></w:pPr><w:r><w:fldChar w:fldCharType="begin"/></w:r>'
    '<w:r><w:instrText xml:space="preserve"> TOC \\o "2-3" \\h \\z \\u </w:instrText></w:r><w:r><w:fldChar w:fldCharType="separate"/></w:r>'
    '<w:r><w:t>Right-click here and choose Update Field to build the table of contents.</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>')

# ---- Document Control
add(h2('Document Control'))
add(para('HeadingBar')); add(para('Heading3', 'Change Record'))
add(table([1300, 1700, 900, 5900], ['Date', 'Author', 'Version', 'Change Reference'], [
    ['2026-11-11', 'M. Goldyn', '0.1', 'First draft, requested by Jossy Vadakkel: the steps in P21, what is in the email, the differences between the baseline form and our customized report, and the new subject line business rule (SA 54321).'],
    ['2026-11-17', 'M. Goldyn', '0.2', 'Rebuilt around P21Dev (testing). Baseline is now a print of the standard P21 form, compared side by side with the P21Dev form (order 6134990). Added the Non-Stock label (SA 58047, testing only), the Production-versus-testing status, and the corrected status of the email rules after the November 16 verification in P21BusinessRules.'],
]))
add(h3('Reviewers'))
add(table([4900, 4900], ['Name', 'Position'], [
    ['Jossy Vadakkel', 'Director, IT Business Applications (requested this document)'],
]))

# ---- Overview
add(h2('Overview'))
add(body('An Order Acknowledgement is the confirmation we email to a customer after their order has been entered in Prophet 21 (P21). It is a PDF that shows what we have recorded: who the order is for, what was ordered, when we expect to deliver it, and what it will cost. This document puts three things in one place: the steps a person follows in P21 to create and send one, what is in the email that carries it, and what is on the report itself.'))
add(body('Throughout, it marks every place where what we do differs from standard P21. Those are the places that have to be re-checked whenever P21 is upgraded or a test environment is refreshed, and they are the starting point for the running list of Crystal report changes that Jossy Vadakkel asked for on November 2.'))
add(body('We have changed three things. The report itself has been customized several times since at least December 2024. Marketing\u2019s ASAP sign-up message is added to the body of the email (SA 53475) and is also printed as a banner on the last page of the report (SA 53334). A new business rule fills in the subject line with the customer\u2019s PO number and Job name (SA 54321). The steps a person follows have not changed.'))
add(body('**Production and testing.** Everything this document calls the current form or the current rules was seen in a test environment, P21Dev or P21BusinessRules. The report in Production is a different file from the one in P21Dev (the P21Dev copy was saved November 17, 2026). Anything marked "testing" below, including the Non-Stock label requested in SA 58047, has not been released to Production and has not been through user acceptance testing.'))
add(body('**Scale.** Business Applications counted 216,912 Order Acknowledgements emailed in 2026, through mid-September. A check run on November 2 found none faxed and none printed: all of them are emailed.'))
add(h3('At a glance: what is standard and what is ours'))
add(table([1500, 2250, 3000, 1150, 1900], ['Piece', 'Standard P21', 'What we changed', 'Ticket', 'Where it stands'], [
    ['**Steps in P21**', 'Enter the order, choose Order Acknowledgement, complete the email window, click OK.', 'Nothing. No step was added or removed.', '-', '-'],
    ['**Report (PDF)**', 'The ACKNOWLEDGEMENTS report that ships with P21.', 'A customized copy, ACKNOWLEDGEMENTS_user, with extra data fields, surcharge handling, a customer notice and the ASAP banner. The P21Dev copy also prints a Non-Stock label (testing). See The Report.', 'SA 53334 (banner), SA 58047 (Non-Stock label). Others not recorded.', 'Production, P21Play and P21BusinessRules hold the same file (banner, Rev 5). P21Dev holds a newer testing copy (Rev 6, Non-Stock label).'],
    ['**Email body**', 'Recipient line, the sender\u2019s memo, the sender\u2019s signature.', 'The ASAP sign-up message is added after the sender\u2019s memo. Order Acknowledgements only.', 'SA 53475', 'Verified in P21Play on August 26. Production registration not confirmed.'],
    ['**Email subject**', '"All Surfaces - Acknowledgement# 6109021" plus anything the sender types.', 'Adds the PO number and Job name when the sender typed nothing.', 'SA 54321', 'Verified by a real send in P21BusinessRules on November 16. Testing only; not in Production.'],
]))
add(h3('Objectives'))
add(bullet('Show, in one document, how an Order Acknowledgement goes from an entered order to the customer\u2019s inbox.'))
add(bullet('Show exactly what differs from standard P21, so it can be re-tested after an upgrade or a refresh.'))
add(bullet('Record the history of the report changes with dates and ticket numbers, as the seed for the running Crystal change list.'))
add(bullet('Say plainly what has been proven and what has not.'))
add(h3('Definitions'))
add(h5('ORDER ACKNOWLEDGEMENT'))
add(body('The confirmation we email to a customer once their order has been entered. It always covers one order.'))
add(h5('BASELINE (STANDARD) FORM'))
add(body('The Order Acknowledgement report as P21 supplies it, before anyone at All Surfaces changed it. In P21, a report whose file name ends in _user is a customized copy and is used in place of the standard one.'))
add(h5('CRYSTAL REPORT'))
add(body('The file that draws the acknowledgement. P21 runs it for the order and produces the PDF that is attached to the email.'))
add(h5('BUSINESS RULE'))
add(body('A small program that P21 runs at a set moment, for example when the OK button on the email window is clicked. Business rules are how we change the email without changing P21 itself.'))
add(h3('Assumptions'))
add(bullet('Every acknowledgement is emailed. The Print and Fax choices exist in P21 but the November 2 check found no use of them.'))
add(bullet('**The baseline is a print of the standard P21 form** (order 6134990, saved November 17, 2026). Its version stamp, 19.1.3681 - 09/23/19, comes from P21. The standard report file itself is not on the file server (the only copy without the _user suffix is a 2015 file), so the comparison is of the two printed forms, not of the Crystal files; see Open Issue 2.'))
add(bullet('The saved sample PDFs were printed from test orders. A feature that is missing from one sample may simply have had no data on that order (the Job Name on order 6134990 is blank, for example), so the history table says "first seen", not "first built".'))
add(bullet('Steps 1 to 3 of the process come from the 2016 Order Entry Navigation procedure and need current screenshots (Open Issue 3). Steps 4 to 8 were observed during the SA 53475 and SA 54321 testing.'))

# ---- Steps in P21
add(h2('The Steps in P21'))
add(body('This is the whole path from an entered order to an email in the customer\u2019s inbox. Our business rules act at steps 4 and 6. Everything else is standard P21, and nobody has to do anything different.'))
add(para('HeadingBar')); add(para('Heading3', 'Step by step'))
add(note('Steps 1 to 3 are taken from the 2016 Order Entry Navigation procedure and still need current screenshots, desktop and web. The email is reported to work from both the desktop and web clients; that was not tested for this document.'))
add(h4('Step 1 - Open Order Entry'))
add(body('In the Order Processing module, open the Transaction menu and choose Orders. Enter the customer and ship-to, the customer\u2019s PO number, the Job name (the Sidemark), and the items. The PO number is required for some customers and not others; it is a setting on the customer record in Customer Maintenance. The Job name is optional free text.'))
add(h4('Step 2 - Save the order'))
add(body('P21 assigns the order number when the order is saved. The acknowledgement is produced for that saved order and always covers one order.'))
add(h4('Step 3 - Choose Order Acknowledgement'))
add(body('In Order Entry, the Print Options include Order Acknowledgement, with the choice to print, fax or email it. Choose email.'))
add(h4('Step 3a - Alternative: run it from the menu'))
add(body('The acknowledgement can also be run from the menu, in the Order Acknowledgement Report window (Figure 1, shown in P21Dev). The Criteria tab selects the orders: Company ID, Customer ID, Ship To ID, Order Numbers (from and to), Shipping Routes, Zip Code, Required Date and Order Date. The window opens with every range wide open, so enter the order number or numbers to be printed. Sorting By (Ship To Route in the example), Type (Order), Print Quantity and the Transmit Document Links check box follow. The Print Option at the bottom is set to Order Acknowledgement. The Home ribbon has Clear, Close and Schedule.'))
add(note('Not tested for this document: whether this route opens the Email Order Acknowledgment window, and so whether the subject rule and the ASAP message act on it. Both rules act on the email window (Step 4), not on the report window. Test it with a real send to our own address, and add the menu path (Open Issue 3).'))
add(figure(os.path.join(FIGS, 'fig0.png'), 'Order Acknowledgement Report window in P21Dev', 'Figure 1. The Order Acknowledgement Report window in P21Dev (testing).', cx=4114800))
add(h4('Step 4 - The Email Order Acknowledgment window opens'))
add(body('The window shows who the email is From, and boxes for To, Cc, Bcc, Subject and Memo, plus an Attach Files button and a check box that adds the recipient\u2019s name and company to the body. The same window is used for other documents such as packing lists and RMA acknowledgements, and only the title bar changes.'))
add(body('Just before the window appears, our first business rule notes that this window is for an Order Acknowledgement and which order it is. The later rules need that note because the window itself does not say what it is for.'))
add(figure(os.path.join(FIGS, 'fig1.png'), 'Email Order Acknowledgment window',
           'Figure 2. The Email Order Acknowledgment window. The sender and company names are test values.', cx=3200400))
add(h4('Step 5 - The sender completes the window'))
add(body('The sender enters the recipient in To, adds Cc or Bcc if wanted, and may type a Subject and a Memo. About one sender in three types a subject (33.2 per cent of 2026 acknowledgements, from the SA 54321 analysis). The other two in three leave it empty.'))
add(h4('Step 6 - The sender clicks OK'))
add(body('This is the last moment at which anything can be changed, so both email business rules act here:'))
add(bullet('**Subject rule (SA 54321).** If the subject is empty, it adds the PO number and Job name. If the sender typed anything, it does nothing.'))
add(bullet('**ASAP message (SA 53475).** It adds the sign-up message to the end of the memo, for Order Acknowledgements only.'))
add(h4('Step 7 - P21 produces the PDF'))
add(body('P21 runs the customized Crystal report for the order and names the file OrdAck followed by the order number, for example OrdAck6062410.pdf. This is done by a P21 scheduled job. While testing the banner (SA 53334) a report that did not fit its page made the job retry 40 times and stop, and no email was sent, so a report change can stop emails and must be tested with a real send.'))
add(h4('Step 8 - P21 sends the email'))
add(body('P21 builds the message and sends it through the mail server. The customer receives the subject, the body and the PDF described in The Email.'))

# ---- The Email
add(h2('The Email'))
add(body('The table shows each part of the email, what P21 does on its own, and what we have changed. Where the two differ, our change is in the right-hand column.'))
add(para('HeadingBar')); add(para('Heading3', 'What is in the email'))
add(table([1300, 4000, 4500], ['Part', 'Standard P21 behavior (as observed)', 'What we changed'], [
    ['**From**', 'The sender\u2019s name and P21 email address, as shown in the window.', 'Nothing.'],
    ['**To, Cc, Bcc**', 'Entered by the sender. Cc and Bcc can also copy the user or the order taker.', 'Nothing.'],
    ['**Subject**', ['P21 starts with the company name and "Acknowledgement#" and the order number, for example "All Surfaces - Acknowledgement# 6109021", then adds whatever the sender typed.', 'The sender\u2019s part holds at most 60 characters. P21\u2019s own prefix does not count against them.'], ['**SA 54321.** When the sender typed nothing, adds the PO number and Job name:', '"All Surfaces - Acknowledgement# 6109021 | PO 57354 | Job Serena Residence"', 'See The Subject Line Business Rule below.']],
    ['**Body**', ['In this order: the recipient\u2019s name and company (when the check box is ticked), the sender\u2019s memo, then the sender\u2019s signature with name, company and email address.', 'The memo is plain text. HTML does not render, and attaching an image through the memo crashed the P21 client during testing.'], ['**SA 53475.** Adds Marketing\u2019s message after the memo, before the signature:', '"Sign up for ASAP (All Surfaces, All Products) where you can view pricing, see live inventory, and place orders! Register today at www.allsurfaces.com/asap."', 'Matt Munson approved this text on August 26. Order Acknowledgements only: a test RMA Acknowledgement sent right after received nothing.']],
    ['**Attachment**', 'One PDF named OrdAck plus the order number.', 'The PDF is our customized report. See The Report.'],
]))
add(h3('Example'))
add(body('A test Order Acknowledgement sent from P21Play on August 26, 2026, as it arrived (names replaced):'))
add(note('Subject: ** Play 20260803 ** - Acknowledgement# 6062152'))
add(note('Body: [recipient name and company]  /  [the sender\u2019s memo]  /  Sign up for ASAP (All Surfaces, All Products) where you can view pricing, see live inventory, and place orders! Register today at www.allsurfaces.com/asap.  /  [sender signature]'))
add(note('Attachment: OrdAck6062152.pdf'))
add(body('In the test environments P21 puts a stamp such as "** Play 20260803 **" in front of the company name. It does not appear in Production, where the subject begins "All Surfaces -".'))
add(h3('The Subject Line Business Rule (SA 54321)'))
add(body('The business rule adds the customer\u2019s PO number and Job name to the subject so a customer or territory manager can search a mailbox for a number they recognize. It was reviewed with Jossy Vadakkel and Chad Skelton on November 2, 2026. The complete design, the examples, the test cases and the open decisions are in the requirements document, SA-54321-Order-Ack-Subject-Requirements-v1.0.docx (version 1.4). In summary, it applies five rules in order and the first that applies decides what happens.'))
add(table([1100, 8700], ['Rule', 'What happens'], [
    ['**Rule 5**', 'If the order\u2019s source location is 281 (Shag Tools), do nothing. This is checked before every other rule and was requested by Tina Thousand.'],
    ['**Rule 1**', 'If the sender typed anything in the subject, do nothing. What was typed is what the customer receives.'],
    ['**Rule 2**', 'Add the PO number exactly as entered. A PO number of one or two characters is treated as a placeholder, and then nothing at all is added.'],
    ['**Rule 3**', 'Add the Job name with three safeguards: leave it out when it is one or two characters, leave it out when it contains wording from an agreed unsuitable-wording list, and cut it back to the last whole word that fits within the 60 characters. The PO number is never shortened.'],
    ['**Rule 4**', 'If anything goes wrong, change nothing. The email sends exactly as it would have without the business rule.'],
]))
add(table([2300, 1100, 1900, 4500], ['Situation', 'PO No', 'Job name', 'What the customer sees'], [
    ['Both on the order, nothing typed', '57354', 'Serena Residence', 'All Surfaces - Acknowledgement# 6109021 | PO 57354 | Job Serena Residence  (33 of 60)'],
    ['Sender typed a subject', '57354', 'Serena Residence', 'All Surfaces - Acknowledgement# 6109021 Revised pricing  (nothing added)'],
    ['Job name not suitable for a customer', '57354', 'wrong account', 'All Surfaces - Acknowledgement# 6109021 | PO 57354  (10 of 60)'],
    ['PO number is a placeholder', '**', 'Serena Residence', 'All Surfaces - Acknowledgement# 6109021  (nothing added)'],
    ['Source location 281 (Shag Tools)', '57354', 'Serena Residence', 'All Surfaces - Acknowledgement# 6109021  (nothing added)'],
]))
add(body('**Where it stands (November 17, 2026).** Verified in P21BusinessRules on November 16 by a real send of order 6210186: the subject was empty, the rule added "| PO 16145 | Job Stock" (22 of 60 characters), and the ASAP message was added to the memo in the same send. P21Dev: the context rule and the ASAP rule are registered; the subject rule\u2019s registration there was being completed and has not been re-checked for this document. P21Play still holds the earlier PO-only version. None of this is in Production. The open decisions are the unsuitable-wording list, whether to show a placeholder PO number, and whether to shorten "Acknowledgement#" to "ACK#".'))

# ---- The Report
add(h2('The Report'))
add(body('The PDF is drawn by a Crystal report. P21 ships a standard one. We use a customized copy, ACKNOWLEDGEMENTS_user.rpt, in place of it. This chapter describes the copy in P21Dev, which is a testing copy, and compares its printout with the standard form.'))
add(para('HeadingBar')); add(para('Heading3', 'Where it lives'))
add(table([2300, 3200, 1500, 2800], ['Environment', 'File', 'Size', 'Last saved'], [
    ['Production', 'ACKNOWLEDGEMENTS_user.rpt', '4,274,688 bytes', 'August 26, 2026, 12:42 PM'],
    ['P21Play', 'ACKNOWLEDGEMENTS_user.rpt', '4,274,688 bytes', 'August 26, 2026, 12:42 PM'],
    ['P21BusinessRules', 'ACKNOWLEDGEMENTS_user.rpt', '4,274,688 bytes', 'August 26, 2026, 12:42 PM'],
    ['**P21Dev (testing)**', 'ACKNOWLEDGEMENTS_user.rpt', '4,275,712 bytes', 'November 17, 2026, 12:36 PM'],
]))
add(body('The Production, P21Play and P21BusinessRules files are byte-for-byte identical (re-checked November 17, 2026), so the banner version is in each of them, Production included. The environment status list still shows SA 53334 as Play only; Open Issue 6 asks that this be confirmed. The P21Dev file is a different file, saved November 17, and is the testing copy this chapter describes. Earlier versions are kept in the ProdCrystalBackup folder beside the live file.'))
add(h3('What it looks like in P21Dev (testing)'))
add(body('The table lists what is on each part of the page, from the top of page 1 to the bottom of page 2. Figures 3 and 4, which follow it, are the P21Dev print of order 6134990 (a branch cash-sales account), saved November 17, 2026. Sections 5 to 7 print on the last page.'))
add(table([450, 1900, 7450], ['#', 'Section', 'What it shows'], [
    ['1', 'Page header', 'All Surfaces logo with the branch address and phone numbers, the title, and a box with Order Number, Order Date, Expected Delivery Date and Page x of y. The branch block changes with the selling branch (Wood Dale, Sioux Falls, Denver and Naperville appear in our samples). It repeats on every page.'],
    ['2', 'Bill To / Ship To', 'Names, addresses and phone number, and the Customer ID. No Attn or Ordered By line (the standard form prints both).'],
    ['3', 'Order details bar', 'PO Number, Carrier, Ship Route, Job Name and Order Taker. Carrier and Job Name are not on the standard form.'],
    ['4', 'Line detail', 'Ordered, Allocated, Remaining, unit of measure, disposition, Item ID and the full description, unit price and extended price. **A bold-italic "Non-Stock" label prints under the Extended Price of a non-stock item (SA 58047, testing only).** Delivery Instructions, item notes, unit conversion and lot lines print when the order has them.'],
    ['5', 'Totals', 'Total Lines, Total Weight, Sub-total, Tax, Freight, Logistics Surcharge (not for exempt customers), Amount Tendered and Amount Due, then "Subject to logistics surcharge at time of shipment".'],
    ['6', 'Customer notice', 'Three short paragraphs: check the acknowledgement for accuracy; Special Order and Non-Stock items cannot be canceled or returned; Will Call orders not picked up within 30 days are canceled and a 10 per cent restocking fee applies.'],
    ['7', 'ASAP banner', 'Marketing\u2019s "Sign Up Today - allsurfaces.com/asap" image, once, on the last page, directly below the customer notice (SA 53334).'],
    ['8', 'Footer', 'Bar codes, the Document ID (the order number), a revision label (Rev 6 on the P21Dev copy, Rev 5 on the Production file, Rev 1 on every earlier print we have) and the Crystal version stamp.'],
]))
add(figure(os.path.join(FIGS, 'fig2.png'), 'P21Dev Order Acknowledgement page 1', 'Figure 3. P21Dev (testing), page 1. The first line carries the Non-Stock label.'))
add(figure(os.path.join(FIGS, 'fig3.png'), 'P21Dev Order Acknowledgement page 2', 'Figure 4. P21Dev (testing), page 2: totals, customer notice and the ASAP banner.'))
add(h3('Baseline versus P21Dev: the two printed forms'))
add(body('Both prints are order 6134990, so the order data is the same and every difference is the form. The baseline is the standard P21 form (stamp 19.1.3681 - 09/23/19). The P21Dev print carries stamp 21.1.4559 - 10/31/21 and Rev 6. Figures 5 and 6 show the baseline.'))
add(table([1700, 3700, 4400], ['Area', 'Baseline (standard P21)', 'P21Dev (testing)'], [
    ['**Header**', 'An environment tag at top left and a branch address block; logo in the middle. Order box: Order Number, then Order Date and Page side by side.', 'Tag and left address block gone; logo at left with the address beside it. Order box stacked: Order Number, Order Date, **Exp Delivery Date**, Page.'],
    ['**Bill To / Ship To**', 'Bill To includes an Attn line; Ship To includes Ordered By.', 'Both lines are not printed. Names and addresses are the same.'],
    ['**Order details bar**', 'PO Number, Ship Route, Taker.', 'PO Number, **Carrier**, Ship Route, **Job Name**, **Order** Taker.'],
    ['**Line columns**', 'Has Unit Size columns (the "1.0" values). Pricing UOM comes before Unit Price.', 'Unit Size columns removed. Unit Price comes before the pricing UOM.'],
    ['**Item description**', 'A short, cut-off description line, then the full extended description.', 'Only the full description, on one wider line.'],
    ['**Unit Conversion**', 'Two rows per line (CT quantity 0.000, then EA).', 'EA row only; the zero CT row is not printed.'],
    ['**Non-Stock**', 'Not printed.', '**Bold-italic "Non-Stock" under Extended Price on the first line (SA 58047).**'],
    ['**Pages**', 'A line\u2019s unit-conversion rows split across the page break.', 'All five lines fit on page 1.'],
    ['**Totals**', 'Total Lines, Sub-total, Tax, Logistics Surcharge, Amount Tendered, Amount Due.', 'Same amounts, plus **Total Weight** (3.80). The surcharge note is added.'],
    ['**Last page text**', 'Nothing below the totals.', 'Customer notice (accuracy; Special Order and Non-Stock items cannot be canceled or returned; production dates; Will Call 30-day rule) and the **ASAP banner**.'],
    ['**Footer**', 'One bar code. Stamp 19.1.3681 - 09/23/19.', 'Two bar codes. Stamp 21.1.4559 - 10/31/21 and Rev 6.'],
]))
add(body('What a printed form cannot show: formulas, conditional objects that did not trigger on this order, and the query behind the report. For example, the surcharge note is probably controlled by the customer\u2019s surcharge-exemption flag, but this print cannot prove it. The Net Weight field also does not show on this order. The size of the two PDFs of the same order is a clean measure of what the banner costs: 114,120 bytes for the baseline against 233,253 bytes for the P21Dev print.'))
add(figure(os.path.join(FIGS, 'fig4.png'), 'Baseline Order Acknowledgement page 1', 'Figure 5. Baseline (standard P21), page 1.', cx=4114800))
add(figure(os.path.join(FIGS, 'fig5.png'), 'Baseline Order Acknowledgement page 2', 'Figure 6. Baseline (standard P21), page 2.', cx=4114800))
add(h3('Evidence from the report files, against the 2015 copy'))
add(body('The Crystal layout cannot be opened on the work laptop, which has no Crystal Designer. These rows come from the report\u2019s data definition and file history, compared with the 2015 stand-in file on the file server. They confirm and explain some of the differences above.'))
add(table([2300, 3300, 4200], ['Difference from the 2015 baseline copy', 'Evidence', 'What it appears to do'], [
    ['**Customer "surcharges exempt" field added to the report\u2019s data**', 'Present in the current data definition, absent in the baseline. First present in the December 23, 2024 version of the file.', ['Hides the Logistics Surcharge line and the note "Subject to logistics surcharge at time of shipment" for exempt customers.', 'Checked: Empire Today Procurement (order 6062410) is marked exempt in the data warehouse and its print shows neither. Four non-exempt customers\u2019 prints show the line or the note.']],
    ['**Line "extended description" field added**', 'Present in the current data definition, absent in the baseline.', 'Appears to supply the second description line under each Item ID.'],
    ['**Item net weight and order Total Weight added**', 'Both present in the current data definition, absent in the baseline.', 'Appears to supply Total Weight in the totals. On order 6062410, 60 units give 636.00.'],
    ['**ASAP banner (SA 53334)**', 'Documented in the SA 53334 deployment guide. The file grew from 190,976 to 4,274,688 bytes when it was added.', 'Prints the banner once, on the last page, in the same band as the customer notice.'],
]))
add(body('That makes four extra data fields across three data groups. None of the report\u2019s data names starts with kb_, js_ or ds_. The report\u2019s own query text could not be inspected, so that part of the check is open (Open Issue 2).'))
add(h3('History of changes seen in the file and the saved prints'))
add(body('Dates are from file dates on the file server and from the saved test prints. "First seen" means the earliest saved print that shows it.'))
add(table([1500, 3300, 3300, 1700], ['Date', 'Evidence', 'What changed, as seen', 'Ticket'], [
    ['Dec 23, 2024', 'Prod backup of the report (189,952 bytes). The data definition gained the surcharge-exempt field four minutes later.', 'Surcharge-exempt data field added.', 'Not recorded'],
    ['Mar 24, 2025', 'Version staged in the OnDeck folder (190,464 bytes).', 'Staged copy. The April 1 print of order 4916770 shows "Required Date", lot and "Ordered As" lines, Logistics Surcharge and Total Weight.', 'Not recorded'],
    ['Jun - Jul 2025', 'Print of order 5147433.', 'First seen: Total Freight In and Out, a Total Freight line, and the note "Subject to logistics surcharge at time of shipment".', 'Not recorded'],
    ['Oct 2025', 'Versions saved October 9 and 14 (190,464 bytes). Print of order 5388272, October 13.', 'First seen: the date label reads "Promise Date" (it was "Required Date"), Delivery Instructions and an Item Note.', 'Not recorded'],
    ['Dec 8, 2025', 'Version saved (190,976 bytes). Print of order 5509785.', 'First seen: the date label reads "Exp Delivery Date", and the three-paragraph customer notice.', 'Not recorded'],
    ['Aug 24 - 26, 2026', 'Current file saved August 26 (4,274,688 bytes).', 'ASAP banner added to the last page.', 'SA 53334'],
]))
add(h3('Still to compare in Crystal Designer'))
add(body('Whether each of these is standard or ours cannot be settled without opening the unmodified report next to ours. Each one appears on our prints:'))
add(bullet('The logo and branch address block in the header.'))
add(bullet('The layout of Bill To and Ship To, and the order details bar with Job Name.'))
add(bullet('Delivery Instructions, item notes, unit conversion and lot lines.'))
add(bullet('Total Freight In and Out and the Total Freight line.'))
add(bullet('The customer notice, and the "Exp Delivery Date" and "Promise Date" labels.'))
add(bullet('The query or command text behind the report, and any kb_, js_ or ds_ source in it.'))
add(h3('A performance recommendation'))
add(body('The banner is stored in the report at full size. The report file grew from about 191 KB to 4.27 MB (22 times). On the same order, 6134990, the baseline PDF is 114,120 bytes and the P21Dev PDF is 233,253 bytes: about 119 KB more per email, a clean measurement because the order is the same. At roughly 217,000 acknowledgements a year that is on the order of 25 GB of added mail traffic and storage; the yearly figure is an estimate.'))
add(body('Resizing the image to its printed size (about 6.5 by 1.6 inches at 150 to 200 dpi) should bring both back near their earlier sizes. File size is measured; report run time has not been measured and should be before and after the change.'))

# ---- Verifying safely
add(h2('Verifying It Safely'))
add(body('To see what a customer receives, send a test Order Acknowledgement from P21Dev, P21Play or P21BusinessRules. They hold real customer data and send real email.'))
add(para('HeadingBar')); add(para('Heading3', 'Precautions'))
add(bullet('Change the To address to your own before clicking OK, on every test, without exception.'))
add(bullet('Type "This is a test email - take no action" in the Memo.'))
add(bullet('Check what actually arrives, not only what P21 shows.'))
add(bullet('P21BusinessRules is refreshed from Production now and then, and a refresh removes business rule registrations. Re-register them and re-check afterwards.'))
add(h3('Checks'))
add(table([3200, 6600], ['Check', 'Expected result'], [
    ['Send with an empty subject, order has a PO and a Job name', 'Subject reads "... Acknowledgement# n | PO ... | Job ...", within 60 characters after P21\u2019s own prefix.'],
    ['Send with a typed subject', 'Exactly what was typed, nothing added.'],
    ['Order from source location 281 (Shag Tools)', 'No PO or Job added, whether or not a subject was typed.'],
    ['Look at the email body', 'Memo first, then the ASAP message, once, then the signature.'],
    ['Send an RMA Acknowledgement', 'No ASAP message. It uses the same window.'],
    ['Open the PDF on a one-page order and a two-page order', 'The banner and the customer notice print once, on the last page only. No blank or orphan page.'],
    ['Print for a customer marked surcharge-exempt', 'No Logistics Surcharge line and no surcharge note.'],
    ['Print an order with a non-stock line and stock lines (testing)', 'The Non-Stock label prints under Extended Price on the non-stock line only. What counts as non-stock is still to be confirmed (Open Issue 9).'],
    ['Wait for the scheduled send to finish', 'No "Page Header plus Page Footer is too large" error in the job log.'],
]))

# ---- Recommendations
add(h2('Recommendations'))
add(body('Things deliberately not done in this draft. Recording them keeps them from being lost.'))
add(bullet('Get the current standard ACKNOWLEDGEMENTS report from Epicor or the P21 installation, so the comparison uses the right baseline.'))
add(bullet('Have someone with Crystal Designer open the baseline and ours side by side and complete the list under Still to compare in Crystal Designer.'))
add(bullet('Shrink the banner image (see A performance recommendation).'))
add(bullet('Decide whether the same ASAP message is needed in both the email body and the PDF. It reaches the customer twice on every acknowledgement.'))
add(bullet('Use the history table as the first rows of the running Crystal change list, and fill in the ticket numbers from SysAid.'))
add(bullet('The email rules\u2019 source files mention kb_table_br_error_log and kb_Order_Validator_v2, in comments only. Nothing calls them, so no change is needed now. Tidy the comments the next time those files are open.'))

# ---- Issues
add(h2('Open / Closed Issues'))
add(para('HeadingBar')); add(para('Heading3', 'Open Issues'))
add(table([400, 5200, 4200], ['#', 'Issue', 'What is needed'], [
    ['1', 'The standard report file is not on the file server; the baseline is a print of it.', 'Optional: obtain the standard ACKNOWLEDGEMENTS.rpt from Epicor so the formulas can be compared too.'],
    ['2', 'No Crystal Designer on this laptop, so formulas and the report\u2019s query text were not compared. The kb_, js_ and ds_ check covers the data definition only.', 'Compare in Designer, or accept the print comparison.'],
    ['3', 'Steps 1 to 3 come from a 2016 procedure.', 'Replace with current desktop and web screenshots of Order Entry and Print Options.'],
    ['4', 'Ticket numbers for the report changes of 2024 and 2025 are not recorded in the Work-Log or the deployment guides.', 'Business Applications or Jossy to supply them from SysAid.'],
    ['5', 'SA 53475 (ASAP message): both DLLs are in Production, identical to P21Play, but whether the rules are registered and enabled there was not checked. The Production database was not read for this document.', 'Confirm the registration in Production before this document says it is live.'],
    ['6', 'SA 53334 (banner): the environment status list says P21Play only, but the file in Production is identical to the P21Play file.', 'Confirm Matt Munson\u2019s approval and when it went to Production; correct the status list and the Work-Log.'],
    ['7', 'SA 54321 (subject rule) is not in Production and has open decisions.', 'See its requirements document.'],
    ['8', 'The banner image makes every report and PDF about twice the size.', 'Jossy to decide whether to resize it.'],
    ['9', 'SA 58047 (Non-Stock label) is in P21Dev only. The rule for what counts as non-stock (the "source location" and the item-location Stockable flag) is not confirmed, and the exact changes in the P21Dev file against the Production file have not been listed.', 'Confirm the rule with Matt and Jossy, list the changes, then test with customer service and release in order: P21BusinessRules, Production.'],
    ['10', 'P21Dev: the registration of the subject rule and the table column were being completed on November 16 and 17 and are not re-checked here.', 'Re-run the registration audit on P21Dev and record the result.'],
]))
add(h3('Closed Issues'))
add(table([400, 4600, 4800], ['#', 'Question', 'Answer'], [
    ['1', 'Is the report the same in Production, P21Play and P21BusinessRules?', 'Yes. Byte-identical, re-checked November 17, 2026 (file hash begins A937E9D0). P21Dev differs (FA1BEFD9).'],
    ['3', 'Is there a baseline to compare with?', 'Yes, as a print of the standard form, order 6134990, saved November 17, 2026.'],
    ['2', 'Are acknowledgements printed or faxed?', 'No. All are emailed (check of November 2, 2026).'],
]))

# ---- Appendix
add(h2('Appendix - Technical Reference'))
add(body('For IT reference only. Nothing in this appendix is needed in order to review this document.'))
add(para('HeadingBar')); add(para('Heading3', 'Components'))
add(table([2800, 2600, 4400], ['Component', 'Type', 'Purpose'], [
    ['ACKNOWLEDGEMENTS_user.rpt', 'Crystal report', 'The customized report. Located in each environment\u2019s CrystalReports folder on \\\\asp21fs1.ahi.local.'],
    ['ACKNOWLEDGEMENTS_user.xsd', 'Data definition', 'The schema P21 generates for the report (74,908 bytes, March 25, 2025). Source of the field comparison in this document.'],
    ['asi_email_context_flag', 'On-Event rule, Form Printing Pre-Email Response Window', 'Fires for every emailed document. Writes the form type and document numbers for the current user. Shared by SA 53475 and SA 54321.'],
    ['dbo.asi_email_context_flag', 'SQL table', 'One row per user: is_order_ack, form_type, document_nos, updated_at.'],
    ['asi_oe_email_close_diag', 'On-Demand rule, multi-row, cb_ok on w_email_response', 'Appends the ASAP message to the memo (SA 53475). The name is left over from its diagnostic phase.'],
    ['asi_oe_order_ack_email_subject', 'On-Demand rule, multi-row, cb_ok on w_email_response', 'Composes the subject (SA 54321).'],
]))
add(h4('Business rule DLLs on the file server (November 11, 2026)'))
add(table([2700, 2300, 2400, 2400], ['DLL', 'Production', 'P21Play', 'P21BusinessRules'], [
    ['asi_email_context_flag', '1.0.0.0, Aug 4, 2026', '1.0.0.0, Aug 4, 2026', '1.0.0.3, Sep 15, 2026'],
    ['asi_oe_email_close_diag', '1.0.0.8, Aug 26, 2026', '1.0.0.8, Aug 26, 2026', '1.0.0.8, Aug 26, 2026'],
    ['asi_oe_order_ack_email_subject', 'Not present', '1.0.0.5, Sep 15, 2026', '1.1.0.1, Nov 2, 2026'],
]))
add(body('Production and P21Play hold byte-identical copies of the first two. A DLL on the share is not proof of registration; registration is in the business rule table of each database. P21Dev was not re-checked: on November 16 its share was behind P21BusinessRules.'))
add(h4('Data fields added to the report'))
add(table([2400, 4400, 3000], ['Data group', 'Field', 'Likely use'], [
    ['Datastream', 'CUSTOMER_UD_SURCHARGES_EXEMPT', 'Surcharge exemption'],
    ['LINEXXXDEF', 'P21_VIEW_OE_LINE_EXTENDED_DESC', 'Second description line'],
    ['LINEXXXDEF', 'P21_VIEW_INV_MAST_NET_WEIGHT', 'Item weight'],
    ['TOTALSXDEF', 'TOTAL_WEIGHT', 'Total Weight in the totals'],
]))
add(body('Compared with FROM-RDS1\\ACKNOWLEDGEMENTS1.xsd, 41 data groups in each, no group added or removed. Compared with the December 23, 2024 backup schema, only the surcharge-exempt field is new.'))
add(h4('File history'))
add(table([4300, 1500, 4000], ['File', 'Size (bytes)', 'Last saved'], [
    ['FROM-RDS1\\ACKNOWLEDGEMENTS.rpt (baseline stand-in)', '184,320', 'Sep 15, 2015'],
    ['ProdCrystalBackup\\ACKNOWLEDGEMENTS_user-20241223.rpt', '189,952', 'Dec 23, 2024, 9:53 AM'],
    ['ProdCrystalBackup\\ACKNOWLEDGEMENTS_user-20251013.rpt', '189,952', 'Dec 23, 2024, 10:07 AM'],
    ['OnDeck\\ACKNOWLEDGEMENTS_user.rpt', '190,464', 'Mar 24, 2025'],
    ['ProdCrystalBackup\\ACKNOWLEDGEMENTS_user-20251014.rpt', '190,464', 'Oct 9, 2025'],
    ['ProdCrystalBackup\\ACKNOWLEDGEMENTS_user - 20251209.rpt', '190,464', 'Oct 14, 2025'],
    ['ProdCrystalBackup\\ACKNOWLEDGEMENTS_user-20260904.rpt', '190,976', 'Dec 8, 2025'],
    ['CrystalReports\\ACKNOWLEDGEMENTS_user.rpt (Production, P21Play, P21BusinessRules)', '4,274,688', 'Aug 26, 2026, 12:42 PM'],
    ['Dev\\CrystalReports\\ACKNOWLEDGEMENTS_user.rpt (testing)', '4,275,712', 'Nov 17, 2026, 12:36 PM'],
]))
add(body('The version stamp on the prints reads 12.15.1590 - 08/27/14 for every print through December 2025 and 21.1.4559 - 10/31/21 on the current one, so the August 2026 edit was made in a newer Crystal Designer. The date on a backup\u2019s name is when it was taken; the last-saved date is when that version was saved.'))
add(h4('Field and data constraints'))
add(body('The subject field is char(60) and holds only the free-text part; P21 adds its own prefix at send time. The order\u2019s Job name is varchar(40) and its PO number is varchar(50), both unvalidated free text.'))
add(h3('Implementation constraints and known traps'))
add(bullet('Business rules on this platform are limited to C# 7.3.'))
add(bullet('The context rule (asi_email_context_flag) must be Synchronous, and its field list must hold both Form Type and Document Nos. With Document Nos missing, the subject rule found the flag but no order number and changed nothing (P21BusinessRules, November 16).'))
add(bullet('Saving a rule in Rule Manager replaces its registered field list instead of merging it, and a lost field looks the same at run time as an empty one. Check by query after every change.'))
add(bullet('Multi-row must be chosen when the registration is created. It cannot be changed afterwards.'))
add(bullet('The Rule Manager test pane cannot exercise a multi-row rule attached to a window control. Its error comes from its own result grid, not from the rule.'))
add(bullet('A rule description that contains an apostrophe fails Rule Manager import validation.'))
add(bullet('P21BusinessRules refreshes drop rule registrations. Create-asi-email-context-flag.sql has not been run against Production, so the document_nos column is lost on each refresh until it is.'))
add(bullet('Crystal: a Page Footer object with a Suppress formula still reserves its full height on every page, which can make the header plus footer too large for the page and stop the scheduled email job (SA 53334). A Report Footer can leave the banner alone on an extra page. The banner works inside Group Footer #1i, the band that already holds the customer notice.'))
add(h4('How the evidence for this document was gathered'))
add(bullet('Report files: compared by SHA-256 hash and size across the three environments\u2019 CrystalReports folders.'))
add(bullet('Data fields: the report\u2019s .xsd files compared with a script.'))
add(bullet('Surcharge exemption: read from the data warehouse (asdwdb01) for the five customers whose prints are cited. The Production database was not read.'))
add(bullet('Prints: the two PDFs of order 6134990 saved in the Docs folder (baseline and P21Dev), rendered and read; the earlier Play prints in Documents\\Crystal\\Order-Ack. The email example is a saved test message read through Outlook.'))
add(bullet('Generator: C:\\Claude\\Tools\\Order-Ack-Process-Doc.'))

for i in range(1, len(B)):
    if B[i].startswith('<w:tbl>') and B[i-1].startswith('<w:p><w:pPr><w:pStyle w:val="BodyText"/></w:pPr><w:r>'):
        B[i-1] = B[i-1].replace('<w:pStyle w:val="BodyText"/>', '<w:pStyle w:val="BodyText"/><w:keepNext/>', 1)

# ----------------------------------------------------------------- assemble
tz = zipfile.ZipFile(TEMPLATE)
doc = tz.read('word/document.xml').decode('utf8')
head = doc[:doc.index('<w:body>') + 8]
sect = re.search(r'<w:sectPr.*?</w:sectPr>', doc, flags=re.S).group(0)
new_doc = head + ''.join(B) + '<w:p><w:pPr><w:pStyle w:val="BodyText"/></w:pPr></w:p>' + sect + '</w:body></w:document>'

rels = tz.read('word/_rels/document.xml.rels').decode('utf8')
rels = rels.replace('</Relationships>', ''.join(
    f'<Relationship Id="{rid}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="{zn[5:]}"/>'
    for rid, zn, _ in IMAGES) + '</Relationships>')
core = tz.read('docProps/core.xml').decode('utf8')
core = re.sub(r'<dc:title>.*?</dc:title>', '<dc:title>Process Document - Order Acknowledgement</dc:title>', core)
core = re.sub(r'<dc:creator>.*?</dc:creator>', '<dc:creator>Mark Goldyn</dc:creator>', core)
core = re.sub(r'(<dcterms:modified[^>]*>).*?(</dcterms:modified>)', r'\g<1>2026-11-17T21:00:00Z\g<2>', core)

assert '_rels/.rels' in tz.namelist()
with zipfile.ZipFile(OUT, 'w', zipfile.ZIP_DEFLATED) as zo:
    for item in tz.infolist():
        data = tz.read(item.filename)
        if item.filename == 'word/document.xml':            data = new_doc.encode('utf8')
        elif item.filename == 'word/_rels/document.xml.rels': data = rels.encode('utf8')
        elif item.filename == 'docProps/core.xml':          data = core.encode('utf8')
        zo.writestr(item, data)
    for _, zn, path in IMAGES:
        zo.write(path, zn)
chk = zipfile.ZipFile(OUT); assert '_rels/.rels' in chk.namelist() and chk.testzip() is None
print('wrote', OUT, len(chk.namelist()), 'entries,', len(IMAGES), 'images')
