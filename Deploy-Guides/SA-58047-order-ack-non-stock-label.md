# Deployment Guide - SA 58047 Non-Stock label on the Order Acknowledgement

> Status 2026-12-04: LIVE in Prod since 12/3 (per Mark, who did the Prod steps; Claude did not touch Prod). Ticket CLOSED 12/4 - confirmed working.

## Artifact(s)
- Order Ack **line datastream** (`LINEXXXDEF`): adds `LEFT JOIN inv_loc` on the line's ship-from location and returns `inv_loc.stockable` (Crystal sees it as `LINEXXXDEF.INV_LOC_STOCKABLE`). Reference scripts: `Sql-Scripts\Crystal\OrderAck-Line-Datastream-Test.sql` (v1 = current datastream made runnable in SSMS) and `OrderAck-Line-Datastream-Test-v2-inv_loc.sql` (v2 = v1 + the join). Neither has been run or compiled by Claude.
- `ACKNOWLEDGEMENTS_user.xsd` - schema updated by Mark to carry the new field (not reviewed by Claude).
- `ACKNOWLEDGEMENTS_user.rpt` - new formula field `@NonStockLabel` (`If IsNull(INV_LOC_STOCKABLE) Then "" Else If ... = "N" Then "Non-Stock" Else ""`), bold italic, right-aligned in the Extended Price column of the description row. Edited by Mark in Crystal Designer (no Designer on Claude's laptop).
- Ticket: SA 58047 (requester Tyler Priewe, assignee Jossy Vadakkel)

## Target environments
- P21Dev (SQL `P21Dev.allsurfaces.com`, database `P21Dev`) -> UAT -> Prod (12/3). Play and BusinessRules were not touched and still carry the old report.

## Dependencies & deploy order
1. Datastream change (join + column) first.
2. `.xsd` regenerated / updated to include the field.
3. `.rpt` with `@NonStockLabel` last. A report that references a field the datastream does not return fails with a Crystal "field unknown" error (seen on the Dev Order Ack send on 11/16 for another field).
- Notes: the same `ACKNOWLEDGEMENTS_user.rpt` is byte-identical in Prod, P21Play and P21BusinessRules (hash checked 11/11) - after this change they differ; record which envs carry the new version.
- Layout rows: Da = line, Db/Dd/De = description rows (three variants). Only the first (Db) was shown in the sample PDFs. The Dc/Dd variant has no price columns - whether it prints is unknown.

## Backward-compatibility notes
- `LEFT JOIN`, so lines with no `inv_loc` row (comments, other charges) return NULL and print no label.
- `stockable` holds only 'Y' / 'N' (Dev: 364,058 Y, 4,708,361 N). The ticket text says "not T"; the data uses 'N'.
- Kit header rows do not print on the Order Ack (only components), so the printed line count is one less than the ack view for orders with a kit.

## Deploy steps
Dev (Mark, 11/17): datastream edited, xsd updated, report saved, sample PDFs printed.

Prod (Mark, 12/3, in this order):
1. Pre-check: Prod object `d_script_order_acknowledgement_line_4305` exists; save its current `columns` / `join` / `script_col_syntax` text for rollback (match by object name, not uid).
2. Back up the two Prod files with a dated name (`ACKNOWLEDGEMENTS_user-20261203-pre58047.rpt` / `.xsd`) - location not recorded.
3. Datastream: add `inv_loc.stockable`, the `LEFT JOIN inv_loc` and the `inv_loc_stockable` script-column line to the Prod custom datastream (done by Mark, not verified by Claude).
4. Copy ONLY `ACKNOWLEDGEMENTS_user.xsd` then `ACKNOWLEDGEMENTS_user.rpt` from `\\asp21fs1.ahi.local\Dev\CrystalReports` to the Prod `CrystalReports` folder. Do NOT drag the whole folder (Windows "Folder In Use" is the warning sign - a whole-folder paste would replace every Prod report).
5. Check hashes: rpt `FA1BEFD9`, xsd `59E8DB83` (pre-copy Prod: rpt `A937E9D0`, xsd `1AB51EF6`).

## Verification
- Preview order 6134959 (every line non-stock) -> expected: label on every printed line (7 lines, confirmed in the saved PDF).
- Preview order 6134990 (mixed) -> expected: label on the first line only (confirmed in the saved PDF).
- Long-description non-stock line: previewed by Mark 11/17 - fine (order numbers not recorded).
- Prod (12/3, Mark): previewed a mixed and an all-non-stock order - looked good. DW-derived test orders (entered 12/2): mixed 6301277 / 6301255 / 6301249, all non-stock 6301273 / 6301261.
- NOT yet checked: the Dc/Dd layout, the email path (test emails go to Mark himself, not the customer).
- Sample PDFs: `Documents\Crystal\Order-Ack\AllNoneStock-OrderAck.pdf`, `OneNoneStock-OrderAck.pdf`.

## Rollback
- Restore the previous `ACKNOWLEDGEMENTS_user.rpt`/`.xsd` from `ProdCrystalBackup` and remove the `inv_loc` join + column from the datastream.

## Follow-up fix - SA 60861 (12/7): stockable looked up at the wrong location
- **Defect:** the `inv_loc` join used `p21_view_ord_ack_line.location_id` (sales/header location). Orders placed out of one location and shipped from another were labeled Non-Stock when the item was not stockable at the sales location (order 6305135: sales 200, ships 160).
- **Change (datastream `d_script_order_acknowledgement_line_4305`, no form/xsd change):** `AND inv_loc.location_id = oe_line.ship_loc_id`. `oe_line` is already joined.
- **Status:** applied in Dev and Prod per Mark 12/7 ("look good"; not seen by Claude). Play + BRR datastream not confirmed.
- **Verify:** reprint order 6305135 in Prod (or Dev 6135040 / Play 6238598 before and after): no Non-Stock label on lines stockable at the ship-from location. Test scripts: `Sql-Scripts\Crystal\OrderAck-Line-Datastream-Test-v3-inv_loc-ship-loc.sql`, `SA60861-OrderAck-NonStock-Old-vs-New-Join-30d.sql`.
- **Expected side effect:** 63 of ~131,000 lines in the last 30 days GAIN the label (not stockable at the ship-from location).
- **Rollback:** put the join back to `p21_view_ord_ack_line.location_id`.
