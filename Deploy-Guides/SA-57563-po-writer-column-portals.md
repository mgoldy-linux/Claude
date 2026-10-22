# Deployment Guide — SA 57563 PO Writer column on purchasing portals

> Status: BUILT + proven on Prod (read-only) for 5 portals; in Play testing. NOT deployed to Prod. Remaining: EDI PO Ack Exceptions v4, BR Open PO WO Directs All, verify Open PO Mgmt Mine.

## Artifact(s)
Portal `.srd` retrieve SQL (pasted into InfoMaker by Mark; every file has all notes between the two `-----` lines). All in `Sql-Scripts/Portals Queries/`:
- `SA-57563-br_open_po_v2-retrieve.sql` → portal datawindow `br_open_po_v1` (new version `br_open_po_v2`)
- `SA-57563-purchasing_open_po_management-v2-retrieve.sql`
- `SA-57563-purchasing_open_po_management_samples-v2-retrieve.sql`
- `SA-57563-purchasing_open_backorders_nonsamples-v2-retrieve.sql`
- `SA-57563-purchasing_open_backorders_nonsamples_mine_v4-v2-retrieve.sql`
- `SA-57563-packaging-convert-diff.sql` — diagnostic only (rounding difference, decimal vs float); not deployed.
- Ticket: SA 57563 (Cindy Polak / Pamela). Related: SA 57068 (the kb_-free `_mine_v4` base), SA 47715/49504 (EDI ack already shows PO buyer).

## Target environments
Play (P21Play @ P21Dev.allsurfaces.com) → Prod (P21 @ P21.allsurfaces.com). Dev/BRR/Training not requested.

## Dependencies & deploy order
1. No new SQL objects: nothing to create in the database (no view/function/grant). The queries read `p21_view_*` views and `inv_mast`/`class`/`product_group`/`p21_view_address`/`p21_view_vessel_receipts_line` directly, and the existing `dbo.asi_fnt_get_user_loc` (already in Prod; `br_open_po_v1` only).
2. Per portal: save the new `.srd` version (new file name, do not edit in place), copy to the target env's Portals share, add as a NEW portal element, assign the same roles, then inactivate the old element — same order as SA 57068 (P21 inactivate first, file move second; see `feedback_portal_cleanup_order`).
- The new column is LAST in each select list: DataWindow columns bind by position, so inserting mid-list would shift every column after it.

## Backward-compatibility notes
- Existing Buyer column (supplier buyer) is unchanged; relabel its header "Supplier Buyer" and add the new header "PO Writer" in the layout (Mark's call; layout is not in the SQL).
- PO Writer is first + last name; in NonSamples and NonSamples Mine the Buyer column is first name only.
- PO Writer is blank on backorder lines with no linked PO (NonSamples ~1,687 of 3,492 rows for all buyers).
- `kb_` objects removed: `kb_view_item_classifications_loc100`, `kb_fnt_get_user_loc`, `kb_fn_packaging_convert` (br_open_po_v1, po_management); `kb_view_oe_line_po` (rebuilt inline WITH the vessel-receipt 'V' mapping) + `kb_view_carrier` (NonSamples). `purchasing_open_po_management_samples` and `_mine_v4` had none.

## Deploy steps
1. Play: paste ONE copy of the SQL into the datawindow source (a second paste gives `'@buyer_id' has already been declared`), add `po_writer` to the layout after Buyer, save as new version, add element.
2. Pamela checks in Play (SysAid 10/22). Fix feedback.
3. Prod: repeat steps 1 and 2 of "Dependencies" per portal; keep the old version until the new one is verified.

## Verification
- Row count and values match the old version for the same user (proof done on Prod 10/22: br_open_po_v1 1,824 = 1,824; po_management 8,255; samples 209; nonsamples 3,492; mine_v4 CPOLAK 384 / RBONATO 1,168; EXCEPT both ways 0).
- PO Writer differs from supplier Buyer only where someone other than the supplier's default buyer wrote the PO (Prod: 126 of ~7,847 open lines). Compare a Cindy Polak PO on a Tasha Spencer supplier with the PO header's Buyer field.

## Rollback
- Re-point the role to the old element (`br_open_po_v1`, previous `.srd` files stay on the share until cleanup). Nothing in the database changed.
