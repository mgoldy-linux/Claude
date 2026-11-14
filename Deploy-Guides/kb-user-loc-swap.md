# Deployment Guide — kb_ retirement: `kb_fnt_get_user_loc` -> `asi_fnt_get_user_loc` (portals)

> Produced during development. Update as the artifact changes; commit with the code.
> **STATUS 2026-11-14: dry run only. NOTHING deployed anywhere.** Staged files exist; Play test not started.

## Artifact(s)
- `C:\PowerShell-Scripts\Portals\Swap-UserLoc-DryRun.ps1` — read-only script; writes only to the stage folder.
- Stage folder `C:\Claude\Portals\kb-user-loc-swap\20261113-Prod\` — `original\` (byte-for-byte backups of the Prod files), `new\` (proposed files, 30), `hits.csv`, `summary.csv`.
- Ticket: none (2026 kb_/js_/ds_ retirement goal, rank 1). Memory: `project_2026_10_27_kbjs_inventory_and_user_loc_swap`.
- Scope of the 33 live portals: 27 files hold a live call (28 hits), 3 have only commented-out code (swapped, no behaviour change), 3 have only a prose comment (not staged, left alone: `br_open_po_v3`, `br_sal_sales_invoiced_yesterday_v2`, `br_will_call_orders`).
- **Not covered here:** 16 inactive-portal files, 25 archived in `Previous-Portals` (never edit), the SSRS `.rdl` (deployed copy not yet found), Power BI view `bi_view_permissions_location`.

## Target environments
Play (`P21Play` @ `P21Dev.allsurfaces.com`, share `\\asp21fs1.ahi.local\Play\Portals`) -> Prod (`\\asp21fs1.ahi.local\Prod\Portals`).
Checked 11/13: `asi_fnt_get_user_loc` exists in all five lower DBs; all 30 staged files are in Play and Dev and are byte-identical to Prod, so copying over loses no env-specific edits. Training, BRR and Upgrade are each missing 2 of the 30.

## Dependencies & deploy order
1. `dbo.asi_fnt_get_user_loc` must exist in the target DB (it does in Prod since 4/22/2026 and in every lower env).
2. Then copy the `.srd` files. No view or other object deploys with them.
- Portal files are UTF-16LE with a BOM. Copy the staged files as-is; never re-save them in an editor that changes the encoding.

## Backward-compatibility notes
- Output proven identical: EXCEPT both ways = 0 over 394 active Prod users (691 rows each). Only logic difference: the kb_ version excludes `TBASIC` in the location-100 branch.
- `br_sal_open_orders_v2` and `sr_customers_missing_class1` each have 2 hits; both are swapped in the staged file.

## Deploy steps (when Mark approves)
1. Play first: copy 4-5 staged files from `new\` to `\\asp21fs1.ahi.local\Play\Portals` (suggested: `br_shp_open_xfer_ship_v10`, `br_sal_open_orders_v2`, `sr_customers_missing_class1`, `csr_orders_edit_limbo`, one plain INNER JOIN portal).
2. `C:\PowerShell-Scripts\Portals\Unblock-PortalFiles.ps1 -Environment Play` (copying sets the Mark-of-the-Web flag).
3. Test as a one-location user and a multi-location user; row counts must equal the same portal unswapped.
4. Prod: same copy + unblock, after Mark's go. Mark prefers new element versions for the risky Ship/Rec transfer and order-entry portals.
5. Drop the kb_ function only after a post-month-end last-used check shows no readers.

## Verification
- Re-run `Swap-UserLoc-DryRun.ps1 -Scope All` after deploy -> expect 0 ACTIVE hits among deployed portals.
- Logical reads before/after on one Ship portal from the plan-cache DMVs (not wall-clock). **Not measured yet.**

## Rollback
- Copy the matching file from `original\` back over the share, then unblock. The originals are byte-identical to what was on Prod on 11/13.
