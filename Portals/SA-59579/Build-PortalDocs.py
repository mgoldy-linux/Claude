"""SA 59579 - builds the two portal documentation .docx files (same shape as the 11/19 sample).
Run:  python -I Build-PortalDocs.py   (python-docx required)
Access tables are placeholders until the Prod access script (Sql-Scripts/Portals/
Portal-Access-SA59579-CSR-Open-Order-Portals.sql) results are pasted into ACCESS below."""
import docx
from docx.shared import Pt

OUT = r"C:\Claude\Docs"
TBD = "[none]"

# ACCESS[portal] = (roles list, [(user, their role), ...]) -- fill from RESULT A (Prod)
ACCESS = {
 "mine": (["Customer Service (7 active users, includes integration accounts ECOMM and SHAGTOOLS)", "Customer Service Manager (8)", "Purchasing (15)"],
          [("JBUTLER", "Management"), ("JKLITZMAN", "Management")]),
 "csr": (["ALL (18 active users)"],
         [("BGARCIA", "Management")]),
 "bo":  (["ALL (18 active users)", "Purchasing (15)", "Warehouse Manager (30)", "Warehouse Office (13)"],
         [("BWEISS", "Management"), ("JBUTLER", "Management"), ("JKLITZMAN", "Management"),
          ("JWELCH", "Vendor Maintenance"), ("RVANDERMYDE", "Vendor Maintenance"),
          ("LBAKER", "Customer Service Manager")]),
}

def table(d, rows, header=None):
    t = d.add_table(rows=0, cols=len(rows[0]) if rows else len(header))
    t.style = "Table Grid"
    if header:
        cells = t.add_row().cells
        for c, h in zip(cells, header):
            c.text = ""; c.paragraphs[0].add_run(h).bold = True
    for r in rows:
        for c, v in zip(t.add_row().cells, r): c.text = v
    return t

def access_section(d, key):
    roles, users = ACCESS[key]
    d.add_heading("2. Who has access", 1)
    d.add_paragraph("Access in P21 is given to a portal (not to an individual tab), either through a role or directly to a user.")
    d.add_paragraph("Roles with access:")
    table(d, [[r] for r in roles] or [[TBD]], header=["Role"])
    d.add_paragraph("Individual users with access in addition to their role (active users only):")
    table(d, [[u, r] for u, r in users] or [[TBD, ""]], header=["User", "Their role"])
    d.add_paragraph("Users whose own role is already on the list above get access through the role and are not listed again. Deleted users are not listed.")

def bullets(d, items):
    for i in items: d.add_paragraph(i, style="List Bullet")

def build(path, title, sub, glance, purpose, key, shows, left_out, filters, questions, appendix):
    d = docx.Document()
    d.add_heading("Portal Documentation", 0)
    d.add_paragraph(title); d.add_paragraph(sub)
    d.add_heading("At a glance", 1)
    table(d, glance)
    d.add_heading("1. Purpose", 1)
    for p in purpose: d.add_paragraph(p)
    access_section(d, key)
    d.add_heading("3. What the portal shows", 1)
    d.add_paragraph("Each row is one open order line. Columns:")
    bullets(d, shows)
    d.add_heading("What is left out", 2); bullets(d, left_out)
    d.add_heading("4. Filters when the portal loads", 1)
    for p in filters: d.add_paragraph(p)
    d.add_heading("5. Planned change (SA 59579)", 1)
    d.add_paragraph("A new Transfer # column will be added between Disp. and Sales Location. It shows the transfer number when the line has Disposition T and a transfer has been created for it, is blank otherwise, and is clickable to open the transfer. Status: in design; the order-line-to-transfer link is still being confirmed.")
    d.add_heading("6. Questions for review", 1); bullets(d, questions)
    d.add_heading("Appendix - Technical reference", 1)
    d.add_paragraph("For IT reference only.")
    table(d, appendix, header=["Item", "Detail"])
    d.save(path); print("wrote", path)

build(OUT + r"\Portal-Doc-CSR-Open-Orders-Team-v1.docx",
  "CSR Open Orders Team",
  "DRAFT for review. Portal element: csr_open_order_team (SA-48732). Built from the repo copy of the query; Prod not yet compared. Access list pulled from Prod 2026-11-20.",
  [["Portal element", "CSR OPEN ORDER TEAM (DataWindow csr_open_order_team)"],
   ["What it is for", "Lets Customer Service see every open order line taken by the CSR team"],
   ["Who uses it", "See section 2"],
   ["Last changed", "SA-48732, July 2026 (retrieval view replaced, kb_ objects removed)"]],
  ["This is the Customer Service team's list of open orders. It shows one row per order line that is not yet fully shipped, invoiced or cancelled, for orders taken by anyone in the Customer Service or Customer Service Manager roles, so a CSR or manager can see what the team still has open and what each line's disposition is.",
   "It started as a copy of the personal 'Open Orders mine' portal, changed from 'my orders' to 'my team's orders' and given a Taker column."],
  "csr",
  ["The order: taker, order number, line number, order date, customer PO, validation status, approved",
   "The customer: customer ID and name, sales rep (line-level rep, falling back to the order rep)",
   "The item: item ID, description, base unit",
   "Quantities and value: open quantity, open value",
   "Dates and handling: required date, pick ticket print date, disposition, location"],
  ["Completed orders, projected orders, RMAs, and lines that are complete, deleted, cancelled or child lines.",
   "Orders taken by anyone outside the Customer Service / Customer Service Manager roles; the integration accounts ECOMM, ESTORE and SHAGTOOLS are excluded even if in those roles; deleted users are excluded.",
   "Only the primary sales rep is used per order, so split commissions do not repeat a line."],
  ["This portal takes no filters when it loads; it lists everything that matches. Sort and filter in the grid as usual. The CSR roster is looked up when the portal opens, so role changes need no portal change."],
  ["Does anyone outside Customer Service need this portal (the access list will show)?",
   "Is the Prod copy identical to the repo copy? (compare before documenting as final)"],
  [["DataWindow file", "csr_open_order_team.srd (Portals share); element uid 324 in Prod"],
   ["Data source", "SQL: SELECT of 19 columns from view asi_view_csr_open_orders (columns bind by position, not name)"],
   ["Main tables", "oe_hdr, oe_line, oe_line_ud, oe_hdr_salesrep (primary_salesrep = 'Y'), customer, inv_mast, contacts, contacts_ud, oe_pick_ticket(+detail), users, roles"],
   ["Team filter", "oe_hdr.taker IN (users in roles Customer Service / Customer Service Manager, active, not ECOMM/ESTORE/SHAGTOOLS)"],
   ["Legacy objects", "None - no kb_, js_ or ds_ objects (retired in SA-48732)"],
   ["Source of truth", "Portals/SA-48732/csr_open_order_team.retrieve.sql and asi_view_csr_open_orders.sql"]])

build(OUT + r"\Portal-Doc-CSR-Open-BO-Required-Due-Dates-Non-Sample-v1.docx",
  "CSR Open Back Order Required Due Dates - Non Sample",
  "DRAFT for review. Portal element: csr_open_bo_req_due_dates (element 16, portal CSR OPEN BO REQ DUE DATES ALL). Read from the Prod Portals share 2026-11-20; file dated 2025-01-08. Access list pulled from Prod 2026-11-20. Assumed to be the portal named in SA 59579 - to be confirmed.",
  [["Portal element", "CSR OPEN BO REQ DUE DATES ALL (DataWindow csr_open_bo_req_due_dates)"],
   ["What it is for", "Shows Customer Service every open back-order style line, with the supplier PO and its due date next to the date the customer needs it"],
   ["Who uses it", "See section 2"],
   ["Last changed", "File dated 2025-01-08; original by the former KB developer, 2016 (price-family restriction and non-stock due-date fallback added 2019)"]],
  ["This is the Customer Service back-order management list. It shows one row per open order line whose disposition is Back Order, Make, Special, Hold or Transfer, together with the purchase order (or vessel PO) it is waiting on, the PO's due date, and how many days apart the due date and the customer's required date are. Lines are sorted so the ones where the goods arrive latest compared with when the customer needs them come first.",
   "For non-stock items with no PO, the item's next-due-in date is used. Sample orders and board are left out; a sibling portal (CSR OPEN BO REQ DUE DATES ALL SAMPLES) covers samples. MINE, CPL and CONFL versions of the same list also exist."],
  "bo",
  ["The customer: customer ID and name, ship-to phone, order contact, customer PO",
   "The order: order number, line number, order date, order taker, sales rep, validation status, packing basis",
   "The item: item ID, description, unit",
   "Quantities: open quantity, allocated, canceled",
   "Dates: required date, PO due date, days from due date to required date, days from today to required date",
   "The supplier PO: supplier name, PO number, PO line quantity (one row per linked PO)",
   "Where and how: disposition, sales location"],
  ["Deleted, canceled, completed and child lines; RMAs and projected orders.",
   "Dispositions other than Back Order (B), Make (M), Special (S), Hold (H) and Transfer (T).",
   "Sample and board items (item class 2 = SAMPLES or BOARD).",
   "Orders taken by Warehouse and Purchasing role users (roles 6 and 5) and by TBASIC.",
   "Lines that do not match the viewing user's price family (CCS or DEFAULT); users with no price family see both."],
  ["The portal takes no filters when it loads. It reads the viewing user's price family and narrows the list to it."],
  ["Is this the portal the ticket means, or also the MINE / CPL / CONFL versions?",
   "Is the Prod file's embedded preview data (see appendix) known/intentional?"],
  [["DataWindow file", "csr_open_bo_req_due_dates.srd on \\\\asp21fs1\\Prod\\Portals; 27 columns bound by position (disposition is 27th, sales_location 26th)"],
   ["Data source", "SQL inline in the DataWindow (long, with CASE, DATEDIFF and a user-id substitution <user_id>)"],
   ["Main tables / views", "oe_hdr, p21_view_oe_line, inv_mast, customer, users, ship_to, location, po_hdr, po_line, supplier, oe_line_promise_date, oe_line_ud, oe_hdr_ud, p21_view_inv_loc, p21_view_contacts, p21_view_location, users_ud"],
   ["Legacy objects (flag)", "kb_view_oe_line_po (links order lines to POs) - retirement candidate; check its own dependency chain"],
   ["File condition (flag)", "3.3 MB vs about 120 KB for its siblings: the file has preview rows saved into it (customer names, phone numbers, orders from 2024). This is the InfoMaker preview-rows problem; strip before any re-save."]])


build(OUT + r"\Portal-Doc-CSR-Open-BO-Required-Due-Dates-MINE-Non-Sample-v1.docx",
  "CSR Open Back Order Required Due Dates - MINE (Non Sample)",
  "DRAFT for review. Portal element: csr_open_bo_req_due_dates_mine (element 17, portal CSR OPEN BO REQ DUE DATES MINE). Read from the Prod Portals share 2026-11-20; file dated 2025-01-08. Access list pulled from Prod 2026-11-20. This is the version the Customer Service roles are assigned.",
  [["Portal element", "CSR OPEN BO REQ DUE DATES MINE (DataWindow csr_open_bo_req_due_dates_mine)"],
   ["What it is for", "A Customer Service user's own back-order lines, each with the supplier PO and its due date next to the date the customer needs it"],
   ["Who uses it", "See section 2"],
   ["Last changed", "File dated 2025-01-08; original 2016 by the former KB developer"]],
  ["This is the personal version of the Customer Service back-order list. It shows one row per open order line, for orders the signed-in user took, whose disposition is Back Order, Make, Special, Hold or Transfer, with the PO (or vessel PO) it is waiting on, the PO due date, and the gap between that due date and the customer's required date. It is sorted so the lines furthest behind come first.",
   "The ALL version shows every user's orders and adds a Sales Location column; this one does not have that column. Sample orders are covered by the MINE SAMPLES sibling."],
  "mine",
  ["The customer: customer ID and name, ship-to phone, order contact, customer PO",
   "The order: order number, line number, order date, order taker, sales rep, validation status, packing basis",
   "The item: item ID, description, unit",
   "Quantities: open quantity, allocated, canceled",
   "Dates: required date, PO due date, days from due date to required date, days from today to required date",
   "The supplier PO: supplier name, PO number, PO line quantity (one row per linked PO)",
   "Handling: disposition (last column; there is no Sales Location column)"],
  ["Orders taken by anyone other than the signed-in user.",
   "Deleted, canceled, completed and child lines; RMAs and projected orders.",
   "Dispositions other than B, M, S, H and T.",
   "Sample and board items (item class 2 = SAMPLES or BOARD).",
   "Unlike the ALL version it does not exclude Warehouse/Purchasing takers or apply a price-family filter and has no fallback to the item's next-due date for non-stock items."],
  ["The portal takes no filters when it loads. It returns the signed-in user's own orders."],
  ["Two accounts in the Customer Service role (ECOMM and SHAGTOOLS) are integration accounts; do they need this portal?",
   "The query's header comment says 'samples only' but the filter is non-samples; the comment is left over from the copy. Leave it?"],
  [["DataWindow file", "csr_open_bo_req_due_dates_mine.srd on \\\\asp21fs1\\Prod\\Portals; 26 columns bound by position (disposition is 26th and last)"],
   ["Data source", "SQL inline in the DataWindow, with a <user_id> substitution for 'mine'"],
   ["Main tables / views", "oe_hdr, p21_view_oe_line, inv_mast, customer, users, ship_to, location, po_hdr, po_line, supplier, oe_line_promise_date, oe_line_ud, oe_hdr_ud, p21_view_contacts"],
   ["Legacy objects (flag)", "kb_view_oe_line_po - retirement candidate"],
   ["Direct assignment note", "JBARAN (deleted user) still has an active direct row on this portal; the ALL role row is inactive (705)"]])
