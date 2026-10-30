# Deployment Guide - Order Entry ribbon in one DLL (`asi_ribbon_oe.dll`, kb_ retirement)

**Status: 🔵 2026-10-29 - built and verified against the data warehouse. NOT deployed to any environment. No `ribbon_metric` row changed.**

## Request
Combine all Order Entry ribbon tiles in one DLL and remove every `kb_` / `ds_` / `js_` reference.

## What it replaces (`dbo.ribbon_metric`, `window_name = w_order_entry_sheet`)
| Row | Tile | Old rule (DLL) | New rule (class in `asi_ribbon_oe.dll`) | kb_ removed |
|---|---|---|---|---|
| 3 | Default Branch | `ribbon_oe_default_branch` (ribbon_oe_default_branch.dll) | `asi_ribbon_oe_DEFBRANCH` | - |
| 5 | Credit Status | `kb_OrderRM_CreditStatus` (kb_RibbonMetrics_r1.dll) | `asi_ribbon_oe_CREDIT` | `kb_fnt_br_credit_status`, `kb_SQLHelper`, `kb_table_br_error_log` |
| 6 | Cut Off Time | `kb_OrderRM_CutOffTime` (kb_RibbonMetrics_r1.dll) | `asi_ribbon_oe_CUTOFF` | `kb_fnt_carrier_cutoff_color`, helpers |
| 8 | Subtotal | `kb_OrderRM_TotalValue` (kb_RibbonMetrics_r1.dll) | `asi_ribbon_oe_TOTAL` | `kb_fn_number_shorten`, helpers |
| 17 | Pays Srchg | `kb_OrderRM_PayIBFS` (kb_RibbonMetrics_r1.dll) | `asi_ribbon_oe_PAYIBFS` | `kb_fnt_br_oe_rm_paysibfs`, helpers |
| 19 | Pro Perks | `_ribbon_pro_perks` (asi_ribbon_pro_perks_tile.dll) | `asi_ribbon_oe_PROPERKS` | - |

Rows 4 (Location) and 15 (Sale Day) use no rule. Row 15 and the old row 4 are inactive (705). Source: `CSharp\asi_ribbon_oe.cs`; staged build `C:\Business_Rules\asi_ribbon_oe.dll` (20,480 bytes, built 10/29, VS2022 Roslyn csc, C# 7.3; target framework not pinned - match the other asi_ DLLs if the share requires 4.7.2/4.8). ds_ and js_: none found anywhere in the six tiles' dependency chains.

## Proof (read-only, DW = last night's Prod)
`Sql-Scripts\Business-Rules\Verify-Ribbon-OE-Old-vs-New.sql` - EXCEPT both directions, old function vs new SQL:
- Cut Off Time: 150 carrier names, **0 mismatches**
- Pays Srchg: 3,503 ids (customers, ship-tos, non-ship-to ids), **0 mismatches**
- Credit Status: 3,012 rows (random customers + every defined status + an invalid one), **0 mismatches**
- Subtotal formatter (C# port of `kb_fn_number_shorten`): 52 edge values (cents under $100, every threshold, negatives), **0 differences**

## Deliberate behavior differences (everything else identical)
1. **Cut Off Time, bad cutoff data:** carriers Nashville (`1300`) and Reliable (`1700`) have `address_ud.cutoff` without a colon. Old function threw "out-of-range datetime" -> tile blank (the rule failed). New shows a gray `NONE`, no error (10/30, Mark's request: show `NONE` whenever there is no usable cutoff - blank, unreadable, or no active carrier by that name). Chicagoland LTL (3000354) stays blank. **Data fix recommended:** `13:00` / `17:00` (also Walcro Cedar Rapids `1500`, inactive).
2. **Errors:** no more `kb_table_br_error_log` inserts; failures go to P21 `business_rule_log` (needs Alt-T at login to appear - same as the customer ribbon).
3. **Null-safe fields:** a blank field no longer throws NullReferenceException.
4. **Message text:** "contact Karen" -> "contact the Bus App Team".
5. **Not changed on purpose:** Credit Status keeps the old colors (magenta/red/gray) - the unreleased `ribbon_oe_credit_status.cs` green-to-red palette was NOT adopted; Subtotal keeps `mln`/`k` text; Pays Srchg still looks up the order's *customer* id in `ship_to.ship_to_id` exactly as `kb_OrderRM_PayIBFS` did (works because a customer's default ship-to carries the customer id; candidate for a later fix); Pro Perks still hard-codes rewards program 29; blank ship-to still returns Success=false on Default Branch / Pro Perks.

## Performance
- Pays Srchg and Default Branch looked up `ship_to` by `ship_to_id` alone; `pk_ship_to` leads with `company_id`, so that is a **302-read scan** (old function did it twice). New SQL adds `company_id IN (SELECT company_id FROM company)` -> **2-read seek** (measured on DW, `SET STATISTICS IO`; `company` has 1 row).
- Cut Off Time: old = multi-statement TVF touching the address view up to 4 times; new = one statement (6 reads `address`, 2 `address_ud`, measured).
- Every rule uses `P21SqlConnection` - the old ones opened a brand-new SQL connection (with `application name` string build) on every tile refresh; Subtotal no longer calls SQL at all.
- **Not yet measured:** old-vs-new logical reads/CPU from the **Prod plan cache** (`STATISTICS IO` hides reads inside multi-statement TVFs, and the DW cache is fresh). Do this after a day on Prod, per the standing rule.

## Per-environment steps (same as the customer ribbon)
1. Make sure no other `asi_ribbon_oe*.dll` is in `\ASP21FS1.ahi.local\{Env}\BusinessRulesDLL`; copy `asi_ribbon_oe.dll` there. Leave the old DLLs for now (class names differ, no collision).
2. In the ribbon metric editor, per row: set the rule name and **re-pick the Field Selector**:
   - 3 DEFBRANCH: `d_oe_header.ship_to_id`
   - 5 CREDIT: `d_oe_hdr_credit.credit_status`, `d_oe_hdr_customer.customer_id`
   - 6 CUTOFF: `d_oe_header.oe_hdr_carrier_id`, `ship_to_id`
   - 8 TOTAL: `d_dw_oe_line_dataentry.extended_price_total`
   - 17 PAYIBFS: `d_oe_header.customer_id` (+ `ship_to_id`)
   - 19 PROPERKS: `d_oe_header.ship_to_id`
   Do it in the editor, not by SQL: Rule Manager / field-detail XML hazards (see memory `feedback_p21_rule_manager_destroys_data_elements`) - and note the old rows carry aliases (`cust_id`, `carrier_id`) the new rules do not use.
3. Log in again. Expected on a test order: Credit Status label/color, Cut Off Time text, Subtotal `$x`, Pays Srchg Yes/No, Pro Perks Yes/No, Default Branch.
4. Proof of execution: plan cache (new statements against `p21_view_credit_status`, `address_ud`, `ship_to ... company_id`), old `kb_fnt_*` statements stop.

## Rollback
Point the rows back at the old rule names (old DLLs stay in the share >= 1 week).

## After >= 1 week clean on Prod (retirement list - do NOT drop before then)
`kb_RibbonMetrics.dll`, `kb_RibbonMetrics_r1.dll` (BUT: they also still hold `kb_RepRM_getDefaultProducts` and the old customer rules - check `ribbon_metric` has no remaining reference first), `asi_ribbon_pro_perks_tile.dll`, `ribbon_oe_default_branch.dll`; SQL: `kb_fnt_br_credit_status`, `kb_fnt_carrier_cutoff_color`, `kb_fnt_br_oe_rm_paysibfs`, `kb_fn_number_shorten` (still used by other kb_ objects - check dependencies; `kb_Order_Validator` family was already ported), `kb_table_br_error_log` (only if nothing else writes it).

## Open
- [ ] Mark: pick env order (BRR -> Play -> Dev/Training -> Prod) and deploy
- [ ] Fix the three carrier cutoff values (Nashville, Reliable, Walcro Cedar Rapids)
- [ ] Prod plan-cache reads/CPU after a day
- [ ] Decide: adopt the green-to-red Credit Status palette from `ribbon_oe_credit_status.cs`? (not adopted)
