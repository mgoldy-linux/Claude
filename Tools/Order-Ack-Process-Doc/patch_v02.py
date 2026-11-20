# Turns build_process_doc.py (v0.1) into build_process_doc_v02.py by exact-string replacement (each anchor must match once).
src = open('build_process_doc.py', encoding='utf-8').read()
def rep(old, new, n=1):
    global src
    assert src.count(old) == n, (src.count(old), old[:70])
    src = src.replace(old, new)

rep("Builds Docs\\Order-Acknowledgement-Process-Document-v0.1.docx", "Builds Docs\\Order-Acknowledgement-Process-Document-v0.2.docx")
rep("TODAY = 'November 11, 2026'", "TODAY = 'November 17, 2026'\nCREATED = 'November 11, 2026'")
rep("add(meta('Creation Date:', TODAY))", "add(meta('Creation Date:', CREATED))")
rep("add(meta('Version:', '0.1'))", "add(meta('Version:', '0.2'))")
rep("add(meta('Status:', 'Draft for review. The steps, the email and the report as it prints today are documented. The line-by-line comparison of the report against the unmodified P21 report is only partly done; see Open Issues 1 and 2.'))",
    "add(meta('Status:', 'Draft for review. **Describes the email process and the report as they are in P21Dev, a testing environment. The changes marked \"testing\" are not in Production.** The baseline is a print of the standard P21 form; the comparison is of printed output, not of the Crystal formulas (see Open Issue 2).'))")
rep("add(meta('Ticket:', 'None. Work-Log item added November 4, 2026. Related tickets: SA 53334, SA 53475, SA 54321'))",
    "add(meta('Ticket:', 'SA 54321 (Jossy Vadakkel\\u2019s mapping request). Related tickets: SA 53334, SA 53475, SA 58047'))")

# change record
rep("""    ['2026-11-11', 'M. Goldyn', '0.1', 'First draft, requested by Jossy Vadakkel: the steps in P21, what is in the email, the differences between the baseline form and our customized report, and the new subject line business rule (SA 54321).'],
]))""", """    ['2026-11-11', 'M. Goldyn', '0.1', 'First draft, requested by Jossy Vadakkel: the steps in P21, what is in the email, the differences between the baseline form and our customized report, and the new subject line business rule (SA 54321).'],
    ['2026-11-17', 'M. Goldyn', '0.2', 'Rebuilt around P21Dev (testing). Baseline is now a print of the standard P21 form, compared side by side with the P21Dev form (order 6134990). Added the Non-Stock label (SA 58047, testing only), the Production-versus-testing status, and the corrected status of the email rules after the November 16 verification in P21BusinessRules.'],
]))""")

# overview: status paragraph
rep("add(body('**Scale.**", """add(body('**Production and testing.** Everything this document calls the current form or the current rules was seen in a test environment, P21Dev or P21BusinessRules. The report in Production is a different file from the one in P21Dev (the P21Dev copy was saved November 17, 2026). Anything marked "testing" below, including the Non-Stock label requested in SA 58047, has not been released to Production and has not been through user acceptance testing.'))
add(body('**Scale.**""")

# glance table rows
rep("""    ['**Report (PDF)**', 'The ACKNOWLEDGEMENTS report that ships with P21.', 'A customized copy, ACKNOWLEDGEMENTS_user, with extra data fields, surcharge handling, a customer notice and the ASAP banner. See The Report.', 'SA 53334 (banner). Others not recorded.', 'The same file is in Production, P21Play and P21BusinessRules, banner included.'],""",
"""    ['**Report (PDF)**', 'The ACKNOWLEDGEMENTS report that ships with P21.', 'A customized copy, ACKNOWLEDGEMENTS_user, with extra data fields, surcharge handling, a customer notice and the ASAP banner. The P21Dev copy also prints a Non-Stock label (testing). See The Report.', 'SA 53334 (banner), SA 58047 (Non-Stock label). Others not recorded.', 'Production, P21Play and P21BusinessRules hold the same file (banner, Rev 5). P21Dev holds a newer testing copy (Rev 6, Non-Stock label).'],""")
rep("'Adds the PO number and Job name when the sender typed nothing.', 'SA 54321', 'Built and exercised in P21BusinessRules. Not in Production.'",
    "'Adds the PO number and Job name when the sender typed nothing.', 'SA 54321', 'Verified by a real send in P21BusinessRules on November 16. Testing only; not in Production.'")

# assumptions: baseline
rep("add(bullet('**The baseline is a stand-in.** The only copy of the report without the _user suffix on the file server is dated 2015 and sits in a folder named FROM-RDS1. It is the best baseline available, but it may not match the standard report in the P21 version running today. Open Issue 1 asks for the current standard report.'))",
    "add(bullet('**The baseline is a print of the standard P21 form** (order 6134990, saved November 17, 2026). Its version stamp, 19.1.3681 - 09/23/19, comes from P21. The standard report file itself is not on the file server (the only copy without the _user suffix is a 2015 file), so the comparison is of the two printed forms, not of the Crystal files; see Open Issue 2.'))")
rep("add(bullet('The saved sample PDFs were printed from test orders. A feature that is missing from one sample may simply have had no data on that order, so the history table says \"first seen\", not \"first built\".'))",
    "add(bullet('The saved sample PDFs were printed from test orders. A feature that is missing from one sample may simply have had no data on that order (the Job Name on order 6134990 is blank, for example), so the history table says \"first seen\", not \"first built\".'))")

# subject rule status paragraph
i = src.index("add(body('**Where it stands (last verified November 9, 2026")
j = src.index("\n", i)
src = src[:i] + """add(body('**Where it stands (November 17, 2026).** Verified in P21BusinessRules on November 16 by a real send of order 6210186: the subject was empty, the rule added "| PO 16145 | Job Stock" (22 of 60 characters), and the ASAP message was added to the memo in the same send. P21Dev: the context rule and the ASAP rule are registered; the subject rule\\u2019s registration there was being completed and has not been re-checked for this document. P21Play still holds the earlier PO-only version. None of this is in Production. The open decisions are the unsuitable-wording list, whether to show a placeholder PO number, and whether to shorten "Acknowledgement#" to "ACK#".'))""" + src[j:]

# Report intro + location table
rep("add(body('The PDF is drawn by a Crystal report. P21 ships a standard one. We use a customized copy, ACKNOWLEDGEMENTS_user.rpt, in place of it.'))",
    "add(body('The PDF is drawn by a Crystal report. P21 ships a standard one. We use a customized copy, ACKNOWLEDGEMENTS_user.rpt, in place of it. This chapter describes the copy in P21Dev, which is a testing copy, and compares its printout with the standard form.'))")
rep("""    ['P21BusinessRules', 'ACKNOWLEDGEMENTS_user.rpt', '4,274,688 bytes', 'August 26, 2026, 12:42 PM'],
]))""", """    ['P21BusinessRules', 'ACKNOWLEDGEMENTS_user.rpt', '4,274,688 bytes', 'August 26, 2026, 12:42 PM'],
    ['**P21Dev (testing)**', 'ACKNOWLEDGEMENTS_user.rpt', '4,275,712 bytes', 'November 17, 2026, 12:36 PM'],
]))""")
rep("add(body('The three files are byte-for-byte identical (checked November 11, 2026), so the banner version is in every environment, Production included. The environment status list still shows SA 53334 as Play only; Open Issue 6 asks that this be confirmed. Earlier versions are kept in the ProdCrystalBackup folder beside the live file.'))",
    "add(body('The Production, P21Play and P21BusinessRules files are byte-for-byte identical (re-checked November 17, 2026), so the banner version is in each of them, Production included. The environment status list still shows SA 53334 as Play only; Open Issue 6 asks that this be confirmed. The P21Dev file is a different file, saved November 17, and is the testing copy this chapter describes. Earlier versions are kept in the ProdCrystalBackup folder beside the live file.'))")

# What it looks like -> Dev print
rep("add(h3('What it looks like today'))", "add(h3('What it looks like in P21Dev (testing)'))")
i = src.index("add(body('The table lists what is on each part of the page.")
j = src.index(chr(10), i)
src = src[:i] + "add(body('The table lists what is on each part of the page, from the top of page 1 to the bottom of page 2. Figures 2 and 3, which follow it, are the P21Dev print of order 6134990 (a branch cash-sales account), saved November 17, 2026. Sections 5 to 7 print on the last page.'))" + src[j:]
rep("'Names, addresses and phone number, and the Customer ID.'", "'Names, addresses and phone number, and the Customer ID. No Attn or Ordered By line (the standard form prints both).'")
rep("'PO Number, Carrier, Ship Route, Job Name and Order Taker.'", "'PO Number, Carrier, Ship Route, Job Name and Order Taker. Carrier and Job Name are not on the standard form.'")
rep("'Ordered, Allocated, Remaining, unit of measure, disposition, Item ID and description, unit price and extended price. Delivery Instructions, item notes, unit conversion and lot lines print when the order has them.'",
    "'Ordered, Allocated, Remaining, unit of measure, disposition, Item ID and the full description, unit price and extended price. **A bold-italic \"Non-Stock\" label prints under the Extended Price of a non-stock item (SA 58047, testing only).** Delivery Instructions, item notes, unit conversion and lot lines print when the order has them.'")
rep("'Total Lines, Total Weight, Sub-total, Tax, Freight, Logistics Surcharge (not for exempt customers), Amount Tendered and Amount Due.'",
    "'Total Lines, Total Weight, Sub-total, Tax, Freight, Logistics Surcharge (not for exempt customers), Amount Tendered and Amount Due, then \"Subject to logistics surcharge at time of shipment\".'")
rep("a revision label (Rev 5 today, Rev 1 on every earlier print we have) and the Crystal version stamp.'",
    "a revision label (Rev 6 on the P21Dev copy, Rev 5 on the Production file, Rev 1 on every earlier print we have) and the Crystal version stamp.'")
rep("add(figure(os.path.join(FIGS, 'fig2.png'), 'Order Acknowledgement page 1', 'Figure 2. Page 1 of a two-page acknowledgement.'))",
    "add(figure(os.path.join(FIGS, 'fig2.png'), 'P21Dev Order Acknowledgement page 1', 'Figure 2. P21Dev (testing), page 1. The first line carries the Non-Stock label.'))")
rep("add(figure(os.path.join(FIGS, 'fig3.png'), 'Order Acknowledgement page 2', 'Figure 3. Page 2: totals, customer notice and the ASAP banner.'))",
    "add(figure(os.path.join(FIGS, 'fig3.png'), 'P21Dev Order Acknowledgement page 2', 'Figure 3. P21Dev (testing), page 2: totals, customer notice and the ASAP banner.'))")

# baseline vs P21Dev comparison (new subsection) inserted before the evidence section
rep("add(h3('Baseline versus customized: what can be shown today'))", """add(h3('Baseline versus P21Dev: the two printed forms'))
add(body('Both prints are order 6134990, so the order data is the same and every difference is the form. The baseline is the standard P21 form (stamp 19.1.3681 - 09/23/19). The P21Dev print carries stamp 21.1.4559 - 10/31/21 and Rev 6. Figures 4 and 5 show the baseline.'))
add(table([1700, 3700, 4400], ['Area', 'Baseline (standard P21)', 'P21Dev (testing)'], [
    ['**Header**', 'An environment tag at top left and a branch address block; logo in the middle. Order box: Order Number, then Order Date and Page side by side.', 'Tag and left address block gone; logo at left with the address beside it. Order box stacked: Order Number, Order Date, **Exp Delivery Date**, Page.'],
    ['**Bill To / Ship To**', 'Bill To includes an Attn line; Ship To includes Ordered By.', 'Both lines are not printed. Names and addresses are the same.'],
    ['**Order details bar**', 'PO Number, Ship Route, Taker.', 'PO Number, **Carrier**, Ship Route, **Job Name**, **Order** Taker.'],
    ['**Line columns**', 'Has Unit Size columns (the "1.0" values). Pricing UOM comes before Unit Price.', 'Unit Size columns removed. Unit Price comes before the pricing UOM.'],
    ['**Item description**', 'A short, cut-off description line, then the full extended description.', 'Only the full description, on one wider line.'],
    ['**Unit Conversion**', 'Two rows per line (CT quantity 0.000, then EA).', 'EA row only; the zero CT row is not printed.'],
    ['**Non-Stock**', 'Not printed.', '**Bold-italic "Non-Stock" under Extended Price on the first line (SA 58047).**'],
    ['**Pages**', 'A line\\u2019s unit-conversion rows split across the page break.', 'All five lines fit on page 1.'],
    ['**Totals**', 'Total Lines, Sub-total, Tax, Logistics Surcharge, Amount Tendered, Amount Due.', 'Same amounts, plus **Total Weight** (3.80). The surcharge note is added.'],
    ['**Last page text**', 'Nothing below the totals.', 'Customer notice (accuracy; Special Order and Non-Stock items cannot be canceled or returned; production dates; Will Call 30-day rule) and the **ASAP banner**.'],
    ['**Footer**', 'One bar code. Stamp 19.1.3681 - 09/23/19.', 'Two bar codes. Stamp 21.1.4559 - 10/31/21 and Rev 6.'],
]))
add(body('What a printed form cannot show: formulas, conditional objects that did not trigger on this order, and the query behind the report. For example, the surcharge note is probably controlled by the customer\\u2019s surcharge-exemption flag, but this print cannot prove it. The Net Weight field also does not show on this order. The size of the two PDFs of the same order is a clean measure of what the banner costs: 114,120 bytes for the baseline against 233,253 bytes for the P21Dev print.'))
add(figure(os.path.join(FIGS, 'fig4.png'), 'Baseline Order Acknowledgement page 1', 'Figure 4. Baseline (standard P21), page 1.', cx=4114800))
add(figure(os.path.join(FIGS, 'fig5.png'), 'Baseline Order Acknowledgement page 2', 'Figure 5. Baseline (standard P21), page 2.', cx=4114800))
add(h3('Evidence from the report files, against the 2015 copy'))""")
rep("add(body('The Crystal layout cannot be opened on the work laptop, which has no Crystal Designer, so this comparison rests on the report\\u2019s data definition, the file history and the saved prints. What those prove is listed here. What they cannot prove is listed in the next part.'))",
    "add(body('The Crystal layout cannot be opened on the work laptop, which has no Crystal Designer. These rows come from the report\\u2019s data definition and file history, compared with the 2015 stand-in file on the file server. They confirm and explain some of the differences above.'))")

# performance paragraph
i = src.index("add(body('The banner is stored in the report at full size.")
j = src.index("\n", i)
src = src[:i] + """add(body('The banner is stored in the report at full size. The report file grew from about 191 KB to 4.27 MB (22 times). On the same order, 6134990, the baseline PDF is 114,120 bytes and the P21Dev PDF is 233,253 bytes: about 119 KB more per email, a clean measurement because the order is the same. At roughly 217,000 acknowledgements a year that is on the order of 25 GB of added mail traffic and storage; the yearly figure is an estimate.'))""" + src[j:]

# verifying
rep("""    ['Print for a customer marked surcharge-exempt', 'No Logistics Surcharge line and no surcharge note.'],""",
    """    ['Print for a customer marked surcharge-exempt', 'No Logistics Surcharge line and no surcharge note.'],
    ['Print an order with a non-stock line and stock lines (testing)', 'The Non-Stock label prints under Extended Price on the non-stock line only. What counts as non-stock is still to be confirmed (Open Issue 9).'],""")
rep("add(body('To see what a customer receives, send a test Order Acknowledgement from P21Play or P21BusinessRules. Both hold real customer data and both send real email.'))",
    "add(body('To see what a customer receives, send a test Order Acknowledgement from P21Dev, P21Play or P21BusinessRules. They hold real customer data and send real email.'))")

# issues
rep("""    ['1', 'The baseline is the 2015 copy from the RDS1 folder. It may not match the standard report in today\\u2019s P21 version.', 'Obtain the current standard report from Epicor or the P21 installation.'],
    ['2', 'No Crystal Designer on this laptop, so the layout and the report\\u2019s query text were not compared. The kb_, js_ and ds_ check covers the data definition only.', 'Compare in Designer and complete the Baseline versus customized tables.'],""",
"""    ['1', 'The standard report file is not on the file server; the baseline is a print of it.', 'Optional: obtain the standard ACKNOWLEDGEMENTS.rpt from Epicor so the formulas can be compared too.'],
    ['2', 'No Crystal Designer on this laptop, so formulas and the report\\u2019s query text were not compared. The kb_, js_ and ds_ check covers the data definition only.', 'Compare in Designer, or accept the print comparison.'],""")
rep("""    ['8', 'The banner image makes every report and PDF about twice the size.', 'Jossy to decide whether to resize it.'],
]))""", """    ['8', 'The banner image makes every report and PDF about twice the size.', 'Jossy to decide whether to resize it.'],
    ['9', 'SA 58047 (Non-Stock label) is in P21Dev only. The rule for what counts as non-stock (the "source location" and the item-location Stockable flag) is not confirmed, and the exact changes in the P21Dev file against the Production file have not been listed.', 'Confirm the rule with Matt and Jossy, list the changes, then test with customer service and release in order: P21BusinessRules, Production.'],
    ['10', 'P21Dev: the registration of the subject rule and the table column were being completed on November 16 and 17 and are not re-checked here.', 'Re-run the registration audit on P21Dev and record the result.'],
]))""")
rep("""    ['1', 'Is the report the same in all three environments?', 'Yes. Byte-identical, checked November 11, 2026 (file hash begins A937E9D0).'],""",
    """    ['1', 'Is the report the same in Production, P21Play and P21BusinessRules?', 'Yes. Byte-identical, re-checked November 17, 2026 (file hash begins A937E9D0). P21Dev differs (FA1BEFD9).'],
    ['3', 'Is there a baseline to compare with?', 'Yes, as a print of the standard form, order 6134990, saved November 17, 2026.'],""")

# appendix
rep("add(body('Production and P21Play hold byte-identical copies of the first two. A DLL on the share is not proof of registration; registration is in the business rule table of each database.'))",
    "add(body('Production and P21Play hold byte-identical copies of the first two. A DLL on the share is not proof of registration; registration is in the business rule table of each database. P21Dev was not re-checked: on November 16 its share was behind P21BusinessRules.'))")
rep("""    ['CrystalReports\\\\ACKNOWLEDGEMENTS_user.rpt (current, all environments)', '4,274,688', 'Aug 26, 2026, 12:42 PM'],""",
    """    ['CrystalReports\\\\ACKNOWLEDGEMENTS_user.rpt (Production, P21Play, P21BusinessRules)', '4,274,688', 'Aug 26, 2026, 12:42 PM'],
    ['Dev\\\\CrystalReports\\\\ACKNOWLEDGEMENTS_user.rpt (testing)', '4,275,712', 'Nov 17, 2026, 12:36 PM'],""")
rep("add(bullet('Saving a rule in Rule Manager replaces", "add(bullet('The context rule (asi_email_context_flag) must be Synchronous, and its field list must hold both Form Type and Document Nos. With Document Nos missing, the subject rule found the flag but no order number and changed nothing (P21BusinessRules, November 16).'))\nadd(bullet('Saving a rule in Rule Manager replaces")
rep("'Prints: saved PDFs in Documents\\\\Crystal\\\\Order-Ack, rendered and read. The email example is a saved test message read through Outlook.'",
    "'Prints: the two PDFs of order 6134990 saved in the Docs folder (baseline and P21Dev), rendered and read; the earlier Play prints in Documents\\\\Crystal\\\\Order-Ack. The email example is a saved test message read through Outlook.'")
rep("2026-11-11T21:00:00Z", "2026-11-17T21:00:00Z")
# --- menu route (Order Acknowledgement Report window), added 11/17 from Mark's P21Dev screenshot
import re
def _bump(m):
    t = m.group(0)
    return re.sub(r'\d', lambda d: str(int(d.group(0)) + 1), t)
src = re.sub(r'Figures? \d(?: and \d)?', _bump, src)
anchor = "add(h4('Step 4 - The Email Order Acknowledgment window opens'))"
assert src.count(anchor) == 1
NL = chr(10)
menu = ("add(h4('Step 3a - Alternative: run it from the menu'))" + NL
 + "add(body('The acknowledgement can also be run from the menu, in the Order Acknowledgement Report window (Figure 1, shown in P21Dev). The Criteria tab selects the orders: Company ID, Customer ID, Ship To ID, Order Numbers (from and to), Shipping Routes, Zip Code, Required Date and Order Date. The window opens with every range wide open, so enter the order number or numbers to be printed. Sorting By (Ship To Route in the example), Type (Order), Print Quantity and the Transmit Document Links check box follow. The Print Option at the bottom is set to Order Acknowledgement. The Home ribbon has Clear, Close and Schedule.'))" + NL
 + "add(note('Not tested for this document: whether this route opens the Email Order Acknowledgment window, and so whether the subject rule and the ASAP message act on it. Both rules act on the email window (Step 4), not on the report window. Test it with a real send to our own address.'))" + NL
 + "add(figure(os.path.join(FIGS, 'fig0.png'), 'Order Acknowledgement Report window in P21Dev', 'Figure 1. The Order Acknowledgement Report window in P21Dev (testing).', cx=4114800))" + NL)
src = src.replace(anchor, menu + anchor)
# --- Overview trim (11/17): no people names, no Production-and-testing or Scale paragraphs
lines = src.split(chr(10))
lines = [l for l in lines if not l.startswith("add(body('**Production and testing.**") and not l.startswith("add(body('**Scale.**")]
src = chr(10).join(lines)
old = "and they are the starting point for the running list of Crystal report changes that Jossy Vadakkel asked for on November 2.'))"
assert src.count(old) == 1
src = src.replace(old, "and they are the starting point for the running list of Crystal report changes.'))")
old = "add(bullet('Steps 1 to 3 of the process come from"
assert src.count(old) == 1
src = src.replace(old, "add(bullet('**Production and testing.** The current form and rules described here were seen in a test environment (P21Dev or P21BusinessRules). The report file in Production is not the one in P21Dev. Anything marked testing, including the Non-Stock label (SA 58047), has not been released to Production or through user acceptance testing.'))" + chr(10) + old)
# --- Overview for a new employee; change list moves to Appendix A (11/17)
NL = chr(10)
L = src.split(NL)
a = next(i for i,l in enumerate(L) if l.startswith("add(h3('At a glance"))
b = next(i for i,l in enumerate(L) if l.startswith("add(h3('Objectives'))"))
table_block = L[a+1:b]
del L[a:b]
# rewrite the three Overview paragraphs
o = next(i for i,l in enumerate(L) if l.startswith("add(h2('Overview'))"))
e = next(i for i,l in enumerate(L) if l.startswith("add(h3('Objectives'))"))
new_over = [
 "add(body('An Order Acknowledgement is the confirmation we email to a customer after their order has been entered in Prophet 21 (P21). It is a PDF that shows what we have recorded: who the order is for, what was ordered, when we expect to deliver it, and what it will cost.'))",
 "add(body('This document is for anyone who wants to understand how it works. It follows one acknowledgement from start to finish: the steps a person follows in P21, what is in the email that carries it, and what is printed on the report. Each part says what is standard P21 and what All Surfaces has added.'))",
 "add(body('We have added three things to the standard P21 process: a customized report layout, a short sign-up message in the email, and a subject line that is filled in with the customer\u2019s PO number and job name when the sender leaves it empty. The steps a person follows are the same as standard. The complete list of changes is in Appendix A.'))",
]
L[o+1:e] = new_over
src = NL.join(L)
ap = "# ---- Appendix" + NL + "add(h2('Appendix - Technical Reference'))"
assert src.count(ap) == 1
appA = ("add(h2('Appendix A - List of Changes'))" + NL
        + "add(body('What is standard P21 and what is ours, one row for each piece of the process.'))" + NL
        + NL.join(table_block) + NL)
src = src.replace(ap, "# ---- Appendix A" + NL + appA + "# ---- Appendix B" + NL + "add(h2('Appendix B - Technical Reference'))")
# --- Mark's 11/20 review: process starts AFTER the order is created; remove highlighted bullets and "November 2"
NL = chr(10)
L = src.split(NL)
def drop_startswith(prefix, count=1):
    global L
    n0 = len(L)
    L = [l for l in L if not l.startswith(prefix)]
    assert n0 - len(L) == count, (prefix, n0 - len(L))
drop_startswith("add(bullet('The saved sample PDFs were printed from test orders.")
drop_startswith("add(bullet('**Production and testing.**")
drop_startswith("add(bullet('Steps 1 to 3 of the process come from")
drop_startswith("add(note('Steps 1 to 3 are taken from the 2016")
# drop old Step 1 and Step 2 (heading + one body paragraph each)
for k in range(len(L)):
    if L[k].startswith("add(h4('Step 1 - Open Order Entry'))"):
        assert L[k+2].startswith("add(h4('Step 2 - Save the order'))") and L[k+4].startswith("add(h4('Step 3 - Choose Order Acknowledgement'))")
        del L[k:k+4]
        break
else:
    raise SystemExit('step 1 not found')
src = NL.join(L)
def r(old, new):
    global src
    assert src.count(old) == 1, old[:60]
    src = src.replace(old, new)
r("add(h4('Step 3 - Choose Order Acknowledgement'))", "add(h4('Step 1 - Choose Order Acknowledgement'))")
r("add(h4('Step 3a - Alternative: run it from the menu'))", "add(h4('Step 1a - Alternative: run it from the menu'))")
r("add(h4('Step 4 - The Email", "add(h4('Step 2 - The Email")
r("add(h4('Step 5 - The sender", "add(h4('Step 3 - The sender")
r("add(h4('Step 6 - The sender", "add(h4('Step 4 - The sender")
r("add(h4('Step 7 - P21 produces", "add(h4('Step 5 - P21 produces")
r("add(h4('Step 8 - P21 sends", "add(h4('Step 6 - P21 sends")
r("on the email window (Step 4), not on the report window", "on the email window (Step 2), not on the report window")
r("Our business rules act at steps 4 and 6.", "Our business rules act at steps 2 and 4.")
r("This is the whole path from an entered order to an email in the customer", "The process starts once the order has been entered and saved, and the user wants to send the acknowledgement; entering the order is not covered here. This is the whole path from that point to an email in the customer")
r("Enter the order, choose Order Acknowledgement, complete the email window, click OK.", "Choose Order Acknowledgement, complete the email window, click OK.")
r("Business rules are how we change the email without changing P21 itself.", "Business rules are how we change email without changing P21 itself.")  # Mark's own wording edit 11/20
r("but the November 2 check found no use of them.", "but the check found no use of them.")
r("(check of November 2, 2026)", "(checked)")
r(" It was reviewed with Jossy Vadakkel and Chad Skelton on November 2, 2026.", " It was reviewed with Jossy Vadakkel and Chad Skelton.")
r("['3', 'Steps 1 to 3 come from a 2016 procedure.', 'Replace with current desktop and web screenshots of Order Entry and Print Options.']",
  "['3', 'Step 1 (choosing Order Acknowledgement in Order Entry) has no current screenshot.', 'Add a screenshot of the Print Options in Order Entry.']")
# --- Step 1a directions for the email route (Mark's 11/20 screenshot with the E-Mail button)
L = src.split(chr(10))
i = next(k for k,l in enumerate(L) if l.startswith("add(body('The acknowledgement can also be run from the menu"))
j = next(k for k,l in enumerate(L) if l.startswith("add(note('Not tested for this document: whether this route"))
assert j == i + 1
new = [
 "add(body('The acknowledgement can also be sent from the menu: Orders > Orders Processing > Reports > Order Acknowledgements. This opens the Order Acknowledgement Report window (Figure 1, shown in P21Dev). To email it:'))",
 "add(bullet('**Order Numbers.** Enter the order number in both From and To. The window opens with every range wide open, so a range left as it is would select far more than one order.'))",
 "add(bullet('**Order Date.** Both boxes open on today\u2019s date. Move the From date back to before the order was entered, or the order is not selected.'))",
 "add(bullet('**Leave the rest as it opens:** Sorting By (Ship To Route), Type (Order), Print Quantity (1) and Transmit Document Links (unchecked). The Print Option at the bottom is Order Acknowledgement.'))",
 "add(bullet('**Click E-Mail** in the Services group on the right of the Home ribbon (next to Export Excel, Fax and Print). The Fax and Print buttons are the other ways to send it; the usage check found them unused.'))",
 "add(note('Not tested for this document: that the Email Order Acknowledgment window then opens, and so that the subject rule and the ASAP message act on it. Both rules act on the email window (Step 2), not on the report window. Test it with a real send to our own address.'))",
]
L[i:j+1] = new
src = chr(10).join(L)
# --- Mark's 11/20 (2nd) review: rules in numeric order, Chad as reviewer, bigger labelled custom-form figures, highlighted text removed
NL = chr(10)
L = src.split(NL)
def drop(prefix):
    global L
    n0 = len(L); L = [l for l in L if not l.startswith(prefix)]; assert n0 - len(L) == 1, prefix
drop("add(body('What a printed form cannot show:")
drop("add(bullet('Decide whether the same ASAP message is needed in both the email body and the PDF.")
drop("add(bullet('The email rules")
k5 = next(k for k,l in enumerate(L) if l.startswith("    ['**Rule 5**'"))
k4 = next(k for k,l in enumerate(L) if l.startswith("    ['**Rule 4**'"))
assert k5 + 4 == k4
L.insert(k4, L.pop(k5))
src = NL.join(L)
def r(a, b):
    global src
    assert src.count(a) == 1, a[:70]
    src = src.replace(a, b)
r("it applies five rules in order and the first that applies decides what happens.", "it applies five rules and the first that applies decides what happens. They are listed by number; Rule 5 is checked before the others.")
r("    ['Jossy Vadakkel', 'Director, IT Business Applications (requested this document)'],", "    ['Jossy Vadakkel', 'Director, IT Business Applications (requested this document)'],\n    ['Chad Skelton', 'IT Product Manager, ERP'],")
r("'Figure 3. P21Dev (testing), page 1. The first line carries the Non-Stock label.'))", "'Figure 3. The custom form (ACKNOWLEDGEMENTS_user) in P21Dev (testing), page 1. The first line carries the Non-Stock label.', cx=5852160))")
r("'Figure 4. P21Dev (testing), page 2: totals, customer notice and the ASAP banner.'))", "'Figure 4. The custom form (ACKNOWLEDGEMENTS_user) in P21Dev (testing), page 2: totals, customer notice and the ASAP banner.', cx=5852160))")
r("'Figure 5. Baseline (standard P21), page 1.'", "'Figure 5. The standard P21 form (baseline), page 1.'")
r("'Figure 6. Baseline (standard P21), page 2.'", "'Figure 6. The standard P21 form (baseline), page 2.'")
# --- wider custom-form figures: pull them left of the Body Text indent so they stay inside the page
r("def figure(path, descr, caption, cx=5029200):", "def figure(path, descr, caption, cx=5029200, ind=0):")
r("    return ('<w:p><w:pPr><w:pStyle w:val=\"BodyText\"/><w:keepNext/></w:pPr>' + pic + '</w:p>'", "    return ('<w:p><w:pPr><w:pStyle w:val=\"BodyText\"/><w:keepNext/>' + (f'<w:ind w:left=\"{ind}\"/>' if ind else '') + '</w:pPr>' + pic + '</w:p>'")
src = src.replace("cx=5852160))", "cx=5852160, ind=720))")
open('build_process_doc_v02.py', 'w', encoding='utf-8').write(src)
print('patched ok')
