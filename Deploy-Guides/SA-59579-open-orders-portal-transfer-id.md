# Deployment Guide — SA 59579 Open Orders Portal Transfer ID

> Produced during development. Status 12/8/2026: **LIVE in Prod** (views, drill rows 152-154, 3 .srd under original names; Mark verified the column + data on all 3 portals). MINE click row 155 added on Prod 12/8 (script PROD-02; click not yet confirmed); stray `_v1` copies in the Prod Portals folder to delete.

## Artifact(s)
- `asi_view_oe_line_transfer` — NEW view, one row per TRANSFER on an order line (`order_no`, `line_no`, `transfer_no`; every live T/X link, DISTINCT) - changed 12/3 from one row per line / MAX. Used by the two Back Order portals. Script: `Sql-Scripts\Portals\SA59579-Play-01-Create-asi_view_oe_line_transfer.sql` (Play wording; change `USE` for Prod).
- `asi_view_csr_open_orders` — Team portal view, `transfer_no` added as the LAST column via an OUTER APPLY (SELECT DISTINCT transfer_no = one row per transfer since 12/3). File: `Portals\SA-59579\asi_view_csr_open_orders.SA59579.sql` (rollback = `Portals\SA-48732\asi_view_csr_open_orders.sql`).
- `dc_nav_drill` rows (click-through Transfer # -> Transfer Entry): `Sql-Scripts\Portals\SA59579-Play-03-Transfer-Drill-Rows.sql` (original window names). Play-only extras: 03c (`_v1` test windows), 03d (MINE column `asi_view_oe_line_transfer_transfer_no`), 03b (my_open_orders_v2, out of scope), 04 (ISLAND2 test orders).
- Portal DataWindows (`.srd`, UTF-16LE + BOM): `csr_open_order_team.srd`, `csr_open_bo_req_due_dates.srd` (ALL), `csr_open_bo_req_due_dates_mine.srd`. Queries: `Portals\SA-59579\*.retrieve.TRANSFER.sql` and the `.PERF.sql` variants (performance-tested alternatives; pick ONE per portal).
- Ticket: SA 59579 (requester Justine Daugherty). Portal docs: `Docs\Portal-Doc-CSR-Open-*.docx` (Custom Objects section lists the new view).

## Target environments
- Play (P21Play @ P21Dev.allsurfaces.com) — DONE for testing, test elements point at `*_v1` windows → Prod (P21 @ P21.allsurfaces.com), after UAT.

## Dependencies & deploy order
1. **Prod hash check first:** compare `OBJECT_DEFINITION` of `asi_view_csr_open_orders` in Prod to the Play ORIGINAL (SHA-256 A1E0049F…EF1, length 4682). If different, stop and diff — the Team change was built on the Play copy.
2. Views: `asi_view_oe_line_transfer` (Back Order portals), then `asi_view_csr_open_orders` (Team). Grants to `p21_application_role` and `PxxiUser`.
3. `dc_nav_drill` rows — AFTER the views, BEFORE the `.srd` (rows are inert until the column exists). Insert with the identity column (no hardcoded uid); check `IDENT_CURRENT` = MAX before and after.
4. `.srd` files — dated backup of the Prod file first, then copy. **File names must stay the ORIGINAL names** (`csr_open_order_team`, `csr_open_bo_req_due_dates`, `csr_open_bo_req_due_dates_mine`); a drill row is keyed to `udp_<datawindow name>`.
- Notes: the column in each DataWindow must be named exactly what the drill row says (`transfer_no`, or `asi_view_oe_line_transfer_transfer_no` on MINE if InfoMaker auto-named it — pick one and add the matching row). New column is LAST in the SELECT (DataWindow binds by position); layout moves it between Disp. and Sales Location. Never Preview in InfoMaker; build in a scratch PBL (portals are served from the share file). Prod SQL is run by Mark in SSMS.

## Backward-compatibility notes
- Existing columns, order and filters unchanged; row counts identical (EXCEPT 0/0 on Play). Back Order queries now inline the old `kb_view_oe_line_po` logic and no longer exclude TBASIC (left the company). `kb_view_oe_line_po` is left in place for other consumers.

## Deploy steps
1. Run the Prod hash check (above); paste result to Claude.
2. Create `asi_view_oe_line_transfer` on Prod; run the Team view script.
3. Run the drill-row script (03) on Prod; confirm rows for the three original window names.
4. Copy the three `.srd` (with dated `.bak` of each) to `\\asp21fs1\Prod\Portals`; Unblock-PortalFiles if used; users reopen the portals (drill rows cache until reopen).

## Verification
- Team / ALL / MINE show **Transfer #** between Disp. and Sales Location; click opens Transfer Entry for that transfer; Disp T lines with no transfer are blank; row counts match the pre-change portal for the same user.
- Spot check a few blank Disp T lines in Order Entry (no transfer created yet) and the multiple-transfer examples (Play: orders 6230847, 6226259, 6237661).

## Rollback
- Portals: copy the dated backup `.srd` back. Team view: re-run `Portals\SA-48732\asi_view_csr_open_orders.sql`. Drill rows: `DELETE FROM dbo.dc_nav_drill WHERE source_window='w_portal' AND dest_window='w_transfer_entry_sheet' AND source_datawindow IN ('udp_csr_open_order_team','udp_csr_open_bo_req_due_dates_mine','udp_csr_open_bo_req_due_dates');` `DROP VIEW dbo.asi_view_oe_line_transfer;` only after the `.srd` files are reverted.

## Decision 12/3 - show every transfer (Justine)
- Justine wants ALL transfers on a line, clickable. Built as one portal row per transfer (like the Back Order portals already do for several POs). Play script: `Sql-Scripts\Portals\SA59579-Play-06-Show-All-Transfers-Per-Line.sql` (both views, CREATE OR ALTER); Prod gets the same two view definitions (scripts 01 + 02 now hold them). On Prod data (DW 12/3): 17 of 3,167 open Disp T lines have several transfers, +22 rows. Qty/value on those lines count once per transfer. Measured on Play: Team reads +5% / CPU 0.32 -> 0.57 s warm; Back Order ALL reads -10%; MINE -1%; EXCEPT 0 both ways ignoring transfer_no. No `.srd`, drill-row or column change.

## Open decisions
- With Justine: completed transfers (shown today), which tabs. Optional: MY OPEN ORDERS V2 (still on kb_view_salesrep / kb_fn_get_*).

## Play test notes 12/4
- Team in Play hides the 12/3 example orders (takers LBAKER/LROSS/SBANTNER have users.delete_flag='Y' in Play, stale vs Prod; Prod users are active). Use order 6212848 (ELOPEZ, lines 9/34/45 = 3 transfers each) and 5611032 line 10; all of the examples show on ALL.
- ISLAND2 is role 2 Branch Manager in Play (not Purchasing); it showed on ALL, not Team, and needs a MINE portal assignment. Script 07 moves order 6212848 to ISLAND2 for the MINE test (Play only, not for Prod).
- Prod: MINE .srd query must keep `<user_id>` (a local PERF copy had the taker hard-coded); the MINE drill-row column name must match the DataWindow column.

## Prod install 12/7-12/8
- Hash check OK; script 06 run on P21 (USE P21): helper view + Team view; Prod check B = 11 lines with several transfers, +16 rows; dup keys 0. Drill rows: ident 151->154, rows 136->139 (uid 152 Team, 153 MINE, 154 ALL). .srd: the three `_v1` files copied and renamed to the original names (Prod folder already held identical stray `_v1` copies, source unknown).
- Prod test examples: 6212848 (lines 9/34/45 x3), 6293572, 6296306, 6303640. The 12/3 Play examples had closed.
- MINE .srd column = `asi_view_oe_line_transfer_transfer_no`: add the 03d row for the ORIGINAL window name only (USE P21), or rename the column.
- 12/8 PM: `SA59579-PROD-02-Transfer-Drill-MINE-Long-Column-Name.sql` run on Prod - row 155 (`udp_csr_open_bo_req_due_dates_mine` / `asi_view_oe_line_transfer_transfer_no`), ident 154->155, rows 139->140.
