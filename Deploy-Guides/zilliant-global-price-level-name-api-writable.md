# Deployment Guide — Zilliant: Global Price Level Name writable by the Transaction API

> Produced during development. Update as the artifact changes; commit with the code.

## Artifact(s)
- `Sql-Scripts\Dynachange\BRR-Enable-Global-Price-Level-Name-SystemAdmin-Only.sql` — data change to DynaChange `custom_objects_detail` (`protect` rows). Not a view/rule; no code deploy.
- Fields: `ufc_price_page_ud_global_price_level_name` (Sales Price Page, desc cites SA 51350) and `ufc_price_book_ud_global_price_level_name` (Sales Price Book, desc cites SA 53150). No ticket for the Zilliant asks.

## Target environments
- BRR / UAT (`P21BusinessRules` @ `P21Dev.allsurfaces.com`) — **DONE 2026-12-01**, proven in Postman.
- Dev (`P21Dev`) — works but over-open (W rows all 0); see the tracker, not final.
- Prod (`P21` @ `P21.allsurfaces.com`) — **DONE 2026-12-09** (DB change only) via `Sql-Scripts\Dynachange\Prod-Enable-Global-Price-Level-Name-SystemAdmin-Only.sql`: "COMMITTED: 2 rows updated" (uids 3056 Page + 2050 Book, role 18, protect 0; other 8 rows unchanged). **Still to do at go-live:** recycle the Prod `uiserver0` pool with Tony (name unconfirmed), get a new token, test with an UPDATE using a real key, run the role-ALL negative test. Re-check the two rows still read 0 if Prod is refreshed before then.

## Dependencies & deploy order
1. Make the change in SQL (script above) — System Admin R rows only.
2. Recycle the IIS pool for the environment's `uiserver0` app. BRR pool = `API-P21BusinessRules - P21 SOA-uiserver0` (NOT the `...-scheduler` pool). Prod pool name not confirmed.
3. Get a **new** API token, then test.
- Notes: the API follows the DynaChange row for the **caller's role** (Zilliant account = System Admin, role 18). BRR and Prod have R rows only (no W rows).

## Backward-compatibility notes
- Only System Admin is opened. Roles ALL / Management / Vendor Maintenance / Marketing stay protected. Web users in System Admin may now be able to edit the field in the UI.
- `ufc_price_page_ud_strategic_price_type` and `ufc_price_book_ud_price_level_group` have no `protect` row anywhere checked (Dev, BRR) and already write; nothing to do for them.

## Deploy steps
Prod (when approved): copy the script, change the header to Prod. Rows to flip are the Prod System Admin R rows — **re-read the uids in Prod first** (BRR/Dev uids 3056 and 2050 are expected but confirm; the script asserts exactly 2 rows and rolls back otherwise). `USE [P21]` against `P21.allsurfaces.com`; then recycle the Prod uiserver0 pool with Tony.

## Verification
- Before: POST `SalesPricePage` update (real key `price_page_uid`, edit `ufc_price_page_ud_global_price_level_name`) to `/uiserver0/api/v2/transaction/async` → `Column is disabled`. Same for `SalesPriceBook` (key `price_book_id`).
- After the change + recycle + new token: both return `Passed`; check `price_page_ud` / `price_book_ud` hold the value and no new page/book was created.
- Use updates with a real key. A body with empty `Keys` creates a new record every run.
- Poll `GET .../transaction/async?id=<literal id>`; a stale id returns NotFound.
- Negative test: a role-ALL account must still get `Column is disabled` (not run yet).

## Rollback
- Run the revert block at the bottom of the script (`protect` back to `1` on the same two rows), then recycle the pool.
