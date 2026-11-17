# Deployment Guide - SA 58047 Non-Stock label on the Order Acknowledgement

> Produced during development. Status 2026-11-17: built and sampled in Dev, waiting for user feedback / UAT. NOT in Prod.

## Artifact(s)
- Order Ack **line datastream** (`LINEXXXDEF`): adds `LEFT JOIN inv_loc` on the line's ship-from location and returns `inv_loc.stockable` (Crystal sees it as `LINEXXXDEF.INV_LOC_STOCKABLE`). Reference scripts: `Sql-Scripts\Crystal\OrderAck-Line-Datastream-Test.sql` (v1 = current datastream made runnable in SSMS) and `OrderAck-Line-Datastream-Test-v2-inv_loc.sql` (v2 = v1 + the join). Neither has been run or compiled by Claude.
- `ACKNOWLEDGEMENTS_user.xsd` - schema updated by Mark to carry the new field (not reviewed by Claude).
- `ACKNOWLEDGEMENTS_user.rpt` - new formula field `@NonStockLabel` (`If IsNull(INV_LOC_STOCKABLE) Then "" Else If ... = "N" Then "Non-Stock" Else ""`), bold italic, right-aligned in the Extended Price column of the description row. Edited by Mark in Crystal Designer (no Designer on Claude's laptop).
- Ticket: SA 58047 (requester Tyler Priewe, assignee Jossy Vadakkel)

## Target environments
- P21Dev (SQL `P21Dev.allsurfaces.com`, database `P21Dev`) -> UAT -> Prod. Other lower envs not touched.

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
(Not written for Prod yet - pending UAT answers.) Dev steps as done by Mark: datastream edited, xsd updated, report saved, sample PDFs printed.

## Verification
- Preview order 6134959 (every line non-stock) -> expected: label on every printed line (7 lines, confirmed in the saved PDF).
- Preview order 6134990 (mixed) -> expected: label on the first line only (confirmed in the saved PDF).
- Long-description non-stock line: previewed by Mark 11/17 - fine (order numbers not recorded).
- NOT yet checked: the Dc/Dd layout, the email path (Dev sends live email - confirm a test address first).
- Sample PDFs: `Documents\Crystal\Order-Ack\AllNoneStock-OrderAck.pdf`, `OneNoneStock-OrderAck.pdf`.

## Rollback
- Restore the previous `ACKNOWLEDGEMENTS_user.rpt`/`.xsd` from `ProdCrystalBackup` and remove the `inv_loc` join + column from the datastream.
