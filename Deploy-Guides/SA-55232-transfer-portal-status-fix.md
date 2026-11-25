# Deployment Guide — SA 55232 Transfer Portal "Shipped Partial" Stuck Status Fix

> Produced during development. Update as the artifact changes; commit with the code.

## Artifact(s)
- `v_transfer_portal_status` — view, backs the "Open Transfers" portal's Ship side (`br_shp_open_xfer_ship_retrieval_v10a.srd`)
- `ds_view_transfers` — view, legacy near-duplicate, backs the "Open Transfers" portal's Rec side (`br_shp_open_xfer_rec_retrieval_v7.srd`) plus 8 more confirmed-live portals (see `project_ds_view_transfers_retirement.md`)
- Ticket: SA-55232

## Target environments
- Play (P21Play) → Prod (P21) — built/tested Play first, per usual
- Also deployed to Training, Dev, BusinessRules (full environment parity, same day)

## Dependencies & deploy order
1. No ordering dependency between the two views — they're independent objects, deploy either first.
2. Both are pure `CREATE OR ALTER VIEW` — no downstream `.srd`/report changes needed. The portals that consume them (`br_shp_open_xfer_ship_retrieval_v10a.srd`, `br_shp_open_xfer_rec_retrieval_v7.srd`, plus `my_open_xfers.srd`, `open_xfer_search.srd`, etc. for `ds_view_transfers`) reference the views by name and pick up the fix automatically on next query — no portal re-registration required.

## Backward-compatibility notes
- The new CASE branch is additive and tolerance-gated (`ABS(diff) < 0.0001`) — only fires for the specific rounding-residue pattern (UOM-conversion transfers where shipped/received are numerically ~equal to the target qty but not exactly, due to a P21-native floating-point artifact). Genuine partial shipments (real shortages, `qty_not_shipped >= ~0.01`) fall through untouched to the original branches — verified via regression test (transfer 8365784, short 1 of 4 units, unchanged).
- Reused existing `status_no 9` ("Shipped Complete / Received Partial") rather than adding a new lookup row — no `transfer_status_lookup` changes needed.

## Deploy steps
1. Run `CREATE-OR-ALTER-VIEW -dbo.v_transfer_portal_status-v2.sql` against target `USE [<db>]` (toggle the `USE` line at top of the script)
2. Run `CREATE-OR-ALTER-VIEW -dbo.ds_view_transfers.sql` against the same target
3. Both scripts live in the user's own SSMS `Views\` folder: `C:\Users\mgoldyn\OneDrive - All Surfaces Inc\Documents\SQL Server Management Studio\Views\`

## Verification
Run against each target after deploy:
```sql
SELECT transfer_no, item_id, qty_to_transfer, qty_shipped, qty_recvd, status_no, status
FROM v_transfer_portal_status   -- and again against ds_view_transfers
WHERE transfer_no IN (8358948, 8359328, 8363346, 8363347, 8365520, 8369253, 8371670, 8389996)
ORDER BY transfer_no;
```
Expected: all rows show `status_no = 9` / "Shipped Complete / Received Partial" (previously stuck at `status_no = 5` / "Shipped Partial / Received").

Regression check (must stay unchanged):
```sql
SELECT transfer_no, item_id, qty_to_transfer, qty_shipped, qty_not_shipped, status_no, status
FROM v_transfer_portal_status WHERE transfer_no = 8365784;
```
Expected: `status_no = 5` (genuine partial, 1 of 4 units short) — unaffected by the fix.

**Confirmed 2026-09-22:** Play (both views), Prod (both views), Training, Dev, BusinessRules (view files run, not independently re-verified with the query above in each of the last three — user confirmed "ran both, confirmed").

## Rollback
- Prior definitions are the same script minus the new CASE branch (4 lines) — remove the branch block marked `-- SA 55232 2026-09-22` in each view (two locations per view: the main CASE and its duplicate in the lookup join) and re-run `CREATE OR ALTER VIEW`.
- No data was modified — both views are read-only reporting objects, so rollback is purely a view-definition revert, no data cleanup needed.

## Follow-on (separate, not part of this guide)
`ds_view_transfers` is slated for full retirement in favor of `v_transfer_portal_status` — see `project_ds_view_transfers_retirement.md`. Not started; today's fix on `ds_view_transfers` is a stopgap for the active bug, not the retirement itself.

---

## v3 follow-on (2026-11-13) - rounding residue on shipped-unreceived and fully-received-but-open transfers

**Why:** third occurrence of the same UOM-conversion residue (SA 55232, SA 58661, then Angela Porth BR240 transfer 8405380). The 9/22 branch only relabeled fully-received residue rows as status 9, and Rec portal V9P (`status_no NOT IN (1,2,5,6)`) still lists status 9; shipped-but-unreceived residue fell to `ELSE 13` ("Research").

**Artifacts** (`Sql-Scripts\Shipping\`): `CREATE-OR-ALTER-VIEW-v_transfer_portal_status-v3-rounding-residue.sql` (deploy), `VERIFY-v_transfer_portal_status-v3-readonly.sql` (read-only, #temp tables only).

**Change:** (a) status 7 uses `ABS(qty_to_transfer - shipped) < 0.0001` in BOTH `CASE` copies; (b) `WHERE` removes lines that are printed, shipment 701, received, shipped and received within 0.0001 of `qty_to_transfer`, and not exactly equal. Exact-equal rows untouched.

**Deploy order:** the view only; no portal files change. Consumers proven by plan cache + `sys.sql_modules`: `udp_br_shp_open_xfer_ship_v10`, `_rec_v9p`, `_ship_retrieval_v10a`, nothing else.

**Verification (Prod, before deploy):** run the VERIFY script. Expect 1a/1b = 0 rows (live == v2), section 2 = residue rows only (11/13: 8405380), section 3 = 0 rows. Result 11/13: exactly that, 3,005 -> 3,004 rows. After deploy: `SELECT * FROM dbo.v_transfer_portal_status WHERE transfer_no = 8405380` = 0 rows (confirmed 11/13), then Island2 @ loc 240 Open Transfers (bottom half) - Angela confirmed it clear 11/13.

**Rollback:** run `CREATE-OR-ALTER-VIEW -dbo.v_transfer_portal_status-v2.sql` with `USE` changed to the target DB (v2 proven equal to live Prod 11/13).

**Status:** Prod 11/13 deployed and confirmed by Angela; Mark then updated all other databases with v3 the same day (reported by Mark, not independently checked here). Status-7 tolerance not exercised on live data. Not changed (recommendations only): unused `ShippedQuantities` CTE + `LEFT JOIN sc` (unmeasured perf cost), duplicated `CASE`, `kb_fnt_get_user_loc` still live in Ship V10 (Rec V9P already uses `asi_fnt_get_user_loc`).



## v4 (11/24, DRAFT - not run, not deployed) - shipped-unreceived residue with header shipped_flag 'n' (transfer 8413055)
**Why:** v3's tolerant status 7 required header `shipped_flag = 'y'`; P21 leaves it `'n'` when the shipment is a hair short (1.999999992 of 2), so the row hit status 3 "Shipped Partial" on the Ship half.
**Change:** one new first branch, ahead of status 3, in BOTH CASE copies: printed y, header shipped_flag n, shipment row_status_flag 974, nothing received, shipped > 0 and within 0.0001 of qty_to_transfer -> status 7 (Ship V10 hides 7-12; Rec V9P hides 1,2,5,6 so the destination can still receive).
**Order:** run `VERIFY-v_transfer_portal_status-v4-readonly.sql` on Prod BEFORE the CREATE (baseline = live v3; section 0 checks it) -> `CREATE-OR-ALTER-VIEW-v_transfer_portal_status-v4-shipped-residue.sql` on Play, then Prod (`USE [P21]`), then the other DBs. No portal files change.
**Rollback:** rerun the v3 script (`...-v3-rounding-residue.sql`) on the same database.
**Status:** first draft (108c699) would have changed 62 rows in the Prod verify (61 exact-equal lines on 125->121 transfers 8412405/07/750); fixed to residue-only (f27a502: shipped <> qty_to_transfer). Corrected verify on Prod 11/25 10:01: only 8413055 3->7, equal row counts, Ship half hides it / Rec half still lists it. Ran clean on Play (Mark). **Deployed to Prod 11/25 ~10:10 by Mark; post-deploy check: 8413055 = status 7, v4 marker live, 2,864 rows.** Mark then updated all other databases 11/25 (reported, not independently checked) and saw 8413055 gone from the Ship (outbound) half and still on the Rec (inbound) half of Open Transfers. Not verified: the portal screens themselves (Ship vs Rec view per user), and what happens after Cedar Rapids receives shipment 382898. Open question: why 8412405/07/750 (exact quantities) sit at status 3 - header shipped_flag N; may be in-flight shipments; not touched.
