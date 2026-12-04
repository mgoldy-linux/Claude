# Deployment Guide — SA 60567 Supplier Buyer Updates (mass update)

> Status: DONE in Prod 2026-12-04, verified read-only afterwards. Closing update prepared; closure in SysAid not confirmed by Claude.

## Artifact(s)
- `Supplier Maintenance - SA 60567 Mass Update (Play).xlsx` / `(Prod).xlsx` — P21 Supplier Maintenance mass-update template filled from the ticket (SysAid folder, OneDrive Documents\SysAid). Sheets: Supplier (ID, Supplier ID, Save Changes) and Purchase (ID, Main ID, Supplier ID, Buyer ID, Buyer Name, Save Changes). 246 rows each.
- `Sql-Scripts\SA60567-Prod-Clear-Buyer-Deleted-Supplier-2000769.sql` — guarded one-row UPDATE for the one deleted supplier.
- `SA 60567 - Prod buyer rollback snapshot 20261204.csv` (SysAid folder) — Prod supplier_id / buyer_id / buyer name before the run.
- Ticket: SA 60567

## Target environments
- Play (P21Play @ P21Dev.allsurfaces.com) → Prod (P21 @ p21.allsurfaces.com). Same contact ids in both (Amy Dierks 30754, Jenny Tiehen 29998).

## Dependencies & deploy order
1. Play file first (done), spot check read-only.
2. Prod: snapshot CSV first, then the Prod file through Supplier Maintenance > Mass Update.
3. Deleted suppliers (`delete_flag = Y`) are skipped by Mass Update - clear by SQL if needed.

## Backward-compatibility notes
- Blank Buyer ID + Buyer Name clears `supplier.buyer_id` (proven in Play and Prod). The template's sample row (a real buyer on the first supplier) must be cleared or it assigns that buyer.
- The ticket's "Old Buyer" column is shifted one buyer at group boundaries; do not use it to validate. Buyer spelled "Teihen" on the ticket is "Tiehen" in P21.

## Deploy steps
1. Take the snapshot: `SELECT supplier_id, buyer_id FROM supplier WHERE supplier_id IN (...)` joined to contacts.
2. Supplier Maintenance > Mass Update > the Prod file.
3. Run the 2000769 script (before/after SELECTs, rolls back unless exactly 1 row changes).

## Verification
- Read-only on Prod: only 3000776 (30754) and 2000704 (29998) have a buyer; all others NULL. 2026-12-04 result: 229 cleared, 14 already blank, 2 reassigned, 2000769 cleared by script.
- Error seen on opening Mass Update: 15408 "Impersonate Session Security Context... simultaneous batch" (`GetFastEditStructure`) — transient screen-build collision, nothing written; close other P21 windows and retry.

## Rollback
- Re-import buyers from the snapshot CSV (buyer_id per supplier), or for 2000769: `UPDATE supplier SET buyer_id = 1045 WHERE supplier_id = 2000769`.
