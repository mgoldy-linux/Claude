# Customer tab SALESREP DETAIL IIS (Customer Maintenance + CM Inquiry) - remove kb_ dependencies

**Status:** 🔵 Prepared 2026-11-30, **NOT deployed anywhere.** `new.srd` is untested in P21 and its retrieve has not been run. No ticket number.

## What it is
Portal element `CUSTOMER TAB SALESREP DETAIL IIS` -> `customer_tab_salesrep_detail_iis.srd`, in `\\asp21fs1.ahi.local\Play\Portals\`
(Play copy dated 11/21/2024). Shows Products | Salesrep | Sales Manager on the Customer tab. Assumed to serve both CM and CMI - **confirm**.

## Files
- `Portals\customer_tab_salesrep_detail_iis\original.srd` - Play file as found (rollback).
- `Portals\customer_tab_salesrep_detail_iis\new.srd` - retrieve rewritten, UTF-16LE + BOM, columns/types/arguments unchanged.
- `Sql-Scripts\Customers\Customer-Maint-Salesrep-Detail-Grid.sql` - same logic as a standalone query for SSMS testing.

## Change
| Was | Now |
|---|---|
| `dbo.kb_fn_get_contact_name(...)` (rep and manager names) | `asi_view_salesrep_division_manager` (`salesrep_name`) |
| `kb_view_salesrep.sales_manager_id_varchar` (manager) | `asi_view_salesrep_division_manager` (manager by rep x division, fallback `contacts.sales_manager_id`) |
| no status filter on `asi_table_customer_comclass_salesrep` | `row_status_flag = 704` |

Still `kb_` (data only, inside the asi_ view): `kb_table_sales_manager_values_all`.

## Before deploying - verify
1. **Manager equivalence (open):** the old file took the manager from `kb_view_salesrep` (definition not seen, not division-aware as far as known). Run old vs new retrieve for several customers incl. the one on the screenshot (Donny Ashley 1069 on every rep) and `EXCEPT` both directions. If managers differ, change the manager join to match `kb_view_salesrep`.
2. Logical reads from plan-cache DMVs, old vs new (not wall-clock).
3. `asi_view_salesrep_division_manager` must exist in the target DB (`SQL-Schema\CREATE-OR-ALTER-VIEW-asi_view_salesrep_division_manager.sql`) - **it deploys first**.

## Deploy order
1. View `asi_view_salesrep_division_manager` (check it exists in the target DB).
2. Copy `new.srd` over `customer_tab_salesrep_detail_iis.srd` in the Portals folder (Play first; look at a customer in CM and in CMI; then Prod).

## Rollback
Copy `original.srd` back over `customer_tab_salesrep_detail_iis.srd`. Nothing else changes.

## Not in scope
The older `customer_tab_salesrep_detail` element (non-IIS) still uses 4 kb_ objects incl. `kb_view_salesrep_assignments` and has an extra "Issue" column; separate retirement job.
