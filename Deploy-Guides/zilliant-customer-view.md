# Deployment Guide — Zilliant customer view (asi_view_zilliant_customer)

> No ticket. Jossy's ask for the SoftServe/Zilliant team. Name approved by Jossy 2026-11-10.

## Artifact(s)
- `Sql-Scripts\Create\Create-asi_view_zilliant_customer.sql` — view `dbo.asi_view_zilliant_customer` + `GRANT SELECT` to `p21_application_role` and `PxxiUser` (same grants as `asi_view_inv_mast` / `asi_view_invoice_line`).
- `Sql-Scripts\Create\Test-Zilliant-Customer-Query.sql` — same SELECT without the CREATE, for read-only testing on the DW.
- `Sql-Scripts\Create\Populate-users_ud-rsm_terr.sql` — one-time fill of `users_ud.rsm_terr` (preview / UPDATE / 2b SR13 / CHECK).
- Purpose: one row per active customer in an SR territory, with the RSM / ROM, so price-assignment approvals route to the RSM (Sales), the ROM (House, SR09) or the Pricing Manager (NULL or "MORE THAN ONE" - a consumer-side decision).

## Target environments
- P21Dev and P21BusinessRules: **DEPLOYED and verified 2026-11-10** (Dev ~50,146 rows, BRR ~50,209).
- Prod (P21): **NOT deployed. HOLD** - needs Matt's OK on the `rsm_terr` proposal, the fill, and a heads-up to Tony. The DW is a nightly Prod restore: never create objects there.

## Dependencies & deploy order
1. **Data first:** `users_ud.rsm_terr` filled (Populate script step 2; SR13 Eichler via 2b if his flag/comclass rows keep him out). The view only READS it. With it empty the RSM is NULL everywhere.
2. Then the view (CREATE OR ALTER + grants), then tell SoftServe.
- RSM = live user whose `users_ud.rsm_terr` = territory id (no job-title tiebreak). ROM = live user whose `users_ud.ops_region` = the home branch's `branch_ud.ops_region` (exact match; comma-list users never match). More than one user -> 'MORE THAN ONE' in every RSM/ROM field.
- "Live" = `users.delete_flag = 'N'`, OR (no '** LEFT' in the name AND `users_ud.salesrep_id` in `asi_table_customer_comclass_salesrep` 704). The second branch exists because lower envs carry stale 'Y' flags; on Prod the first branch decides.
- No kb_/js_/ds_ objects used.

- `corporate_id` = the customer's corporate parent, `address.corp_address_id` (join `address.id = customer_id`). Fixed 2026-11-10 after Jossy found it returned `company_id` (always 1). DW check: 50,222 active customers, 0 without an address row, 0 null corp id, 1,165 child accounts (corp id differs from customer id). **Re-deployed and verified 2026-11-10: Dev 50,146 rows (Other 295 / Sales 9,960 / House 39,891), BRR 50,209 (Other 310 / Sales 9,946 / House 39,953); no row has corporate_id = 1.**

- Employee accounts (`customer_ud.employee = 'Y'`) stay in the view with `account_type = 'Other'` (spec item 4). An exclusion was tried 11/10 and reverted. All Tile, Inc. (1000260) carries the flag - looks wrong, confirm with Jossy.

## Product columns (12/8: migration script ready, NOT run on Dev or BRR)
- Jossy 12/8: layout approved, show the salesperson NAME; "migrate the change to the other view in both dev and business rules". `Create-asi_view_zilliant_customer.sql` = approved view + 7 columns APPENDED after `customer_status`: `board, flooring_bag_1, flooring_bag_2_ceramic_tile, flooring_bag_3_commercial, padding, supplies_bag_1, surfacing_laminate` (CTE `prod`: `asi_table_customer_comclass_salesrep` 704 + `contacts` first + last; 1090 / 38888 / blank -> NULL; a rep with no name on contacts shows the id). No existing column moved or renamed; one row per customer.
- **Rollback:** re-run `Create-asi_view_zilliant_customer_v1.sql` (= the approved view without product columns; the older ids+product version is in git 6752f8b). The standalone `asi_view_zilliant_customer_product_review` (Dev only, test) is dropped after the migration: `DROP VIEW dbo.asi_view_zilliant_customer_product_review;`.
- **Steps per env (Dev, then P21BusinessRules; never the DW):** one SSMS window: STEP 1 of `Check-asi_view_zilliant_customer-product-migration.sql` (snapshot + reads), run the Create script in another window, STEP 3 (EXCEPT both ways on the 20 old columns = 0 rows; rows Dev 50,146 / BRR 50,209; reads; sample 1020310 = Jeff Haupt / Andrew Thuston; no active class without a column; reps shown as an id).
- **Before BRR:** ask SoftServe whether the Zilliant feed reads the view by column name or by position (appended columns are safe either way, but tell them). Prod stays on hold.
- Open for the Jossy meeting: keep Bag 2 (no real rep on Dev: 8,779 blank + 1 sentinel); Board and Surfacing show the same rep in the sample (unproven); house rep 7913 shows as the name "All Surfaces House Supplies"; final name; Sales Manager column still left out (kb_table_sales_manager_values_all - kb_ dependency).

## Backward-compatibility notes
- New object only; nothing depends on it yet. SoftServe currently reads `p21_view_customer`.
- The design doc paragraph still says RSM = `users_ud.sales_region` with a `row_status_flag = 704` tiebreak - out of date (users has no row_status_flag; now `rsm_terr`). Jossy to update.

## Deploy steps (per env, SSMS, never the DW)
1. Confirm the lower-env flags (step 3) so the view finds managers; the Populate CHECK shows OK for SR01-08, SR10, SR13.
2. Run the whole `Create-asi_view_zilliant_customer.sql` (view + grants) on P21Dev, then P21BusinessRules.
3. Lower-env user flags set by hand 2026-11-10 (only because those envs read users as deleted): `delete_flag='N'` for JEICHLER, ABRACKETT, BGABBERT, NBARBEE, THARDY, WVEGA, PBRADLEY, RWAYMAN; `'Y'` for JHANSEN (Wood Dale - Jossy is clearing Jones/Hansen/Rovello from ops_region). Not needed on Prod.

## Verification
- RSM per territory: `SELECT sales_region_id, rsm_name, COUNT(*) FROM dbo.asi_view_zilliant_customer GROUP BY sales_region_id, rsm_name` -> names for SR01-SR08, SR10, SR13; NULL for SR09/SR11/SR12; no 'MORE THAN ONE'.
- ROM: group by `ops_region, rom_name, account_type` -> one named ROM for CO_NE_SE (Gabbert), IA_MO_TN (Brackett), MI (Bradley), MN_ND (Vega), OH_KY_IN (Hardy), WI_IL (Barbee), WOODDALE (Wayman after cleanup); NULL only for no-home-branch rows (~24) and Shag.
- Prod, after fill: Wood Dale shows 'MORE THAN ONE' until Jossy's ops_region cleanup.

## Known gaps / open
- SR12 National has no RSM -> Pricing Manager. SR-14..SR-17 stored with a hyphen (both spellings handled; Matt asked). CKUNDERT tagged SR09. Employee flag on 1000260. 21 House accounts have no primary ship-to default branch (no ROM).
- Reads: ~23k logical reads vs the draft's ~18k (measured 11/5 on the old logic; not re-measured with the live-user CTE).

## Rollback
- `DROP VIEW dbo.asi_view_zilliant_customer;` (nothing depends on it). `rsm_terr` rollback: `UPDATE dbo.users_ud SET rsm_terr = NULL WHERE rsm_terr IS NOT NULL;`
- A refresh from Prod wipes the view on Dev/BRR: re-run the Create script (Rebuild List A.11).
