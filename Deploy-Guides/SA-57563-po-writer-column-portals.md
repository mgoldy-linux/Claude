# Deployment Guide — SA 57563 PO Writer column on purchasing portals

> Status 10/29: CLOSED. Pamela confirmed it works (phone call); ticket closed. Live in Prod since 10/27. 7 portals installed by Mark in Portal Maintenance (checked with test user Island2; Pamela: no additional portals). Old elements kept for rollback; cleanup in 1-2 weeks.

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


## Prod rollout plan (drafted 10/26, after Pamela approved Play)
**Method:** copy the Play-tested `.srd` files byte-for-byte to the Prod share (no InfoMaker paste in Prod, so labels/column order stay as tested and the double-paste error cannot happen), register each as a NEW element, swap it into the existing portal, keep the old element as `... OLD` for rollback. Roles are assigned on the **portal** (`portal_assignment.portal_uid`), so swapping the element inside the portal needs no role work. Same pattern Mark used in Play.

| # | Prod portal (`portal`) | New element = old name; old element renamed `<name> OLD` | Old `.srd` (Prod, stays) | New `.srd` (copy from Play share) |
|---|---|---|---|---|
| 1 | BR OPEN PO | BR OPEN PO V1 (uid 285) | `br_open_po_v1` | `br_open_po_v3` |
| 2 | PURCH OPEN PO MGMT | PURCH OPEN PO MGMT (uid 78) | `purchasing_open_po_management` | `purchasing_open_po_management_v2` |
| 3 | PURCH OPEN PO MGMT SAMPLES | PURCH OPEN PO MGMT SAMPLES ONLY (uid 81) | `purchasing_open_po_management_samples` | `purchasing_open_po_management_samples_v1` |
| 4 | PURCH OPEN BACKORDERS | PURCH OPEN BO NONSAMPLE (uid 45) | `purchasing_open_backorders_nonsamples` | `purchasing_open_backorders_nonsamples_v1` |
| 5 | PURCH OPEN BACKORDERS MINE NONSAMPLES | PURCHASING OPEN BACKORDERS NONSAMPLES MINE V4 (uid 328) | `..._nonsamples_mine_v4` | `purchasing_open_backorders_nonsamples_mine_v5` |
| 6 | PURCH EDI EXECPTIONS | PURCH OPEN PO EDI ACK EXCEPTIONS V4 (uid 323) | `purch_open_po_edi_ack_exceptions_v4` | `purch_open_po_edi_ack_exceptions_v5` |
| 7 | BR OPEN PO WO DIRECTS ALL | BR OPEN PO WO DIRECTS ALL (uid 242) | `br_open_po_wo_directs_all` | `br_open_po_wo_directs_all_v1` |
| 8 (after Play + Pamela) | PURCH OPEN PO EDI ACK MINE | uid 217 | `purchasing_open_po_edi_ack_mine` | not built in Play yet |

Do NOT copy `purchasing_open_po_management_v1` (abandoned Play test, uid 333). Prod element uids differ from Play: match on `portal_element_name`, never uid. None of the 7 new file names exist on the Prod share (checked 10/26).

**Pre-flight (morning of deploy)**
1. Re-run the V1-vs-V2 EXCEPT proof on Prod for all 7 (scripts in the session scratchpad; `prove-generic.ps1`); expect 0/0 (live data can move a row or two between statements: re-run before calling it a failure).
2. Confirm the 7 Play `.srd` retrieve SQL matches the repo SQL (checked 10/26: identical except the SA 34054 note wording in PO Mgmt - Mark's Play text "change disapproved"; sync the repo copy to that wording).
3. Tell Pamela/Cindy the date; users restart P21 to see the swap (definitions cache at login). Usage runs to ~7:30 PM, so deploy before 8 AM or after 7:30 PM.

**Steps (per portal, 1 to 7 in any order; do #1 BR OPEN PO first - 77 users)**
1. Copy the new `.srd` from `\\asp21fs1.ahi.local\Play\Portals` to `\\asp21fs1.ahi.local\Prod\Portals`. (File first is safe: nothing references it yet.)
2. Prod: rename the old element `<NAME> OLD`; create the new element with the clean name pointing at the new datawindow (Portal Maintenance, or an idempotent transactional SQL script per `C:\Claude\Portals\SA-48732\Register-CsrOpenOrderTeam-Play.sql`: explicit `MAX(portal_element_uid)+1`, `classname n_cst_pe_user_def`, `row_status_flag 704`, `element_type 1054`, `portal_cd 932`).
3. In the portal, replace the old element with the new one at the same `sequence_no` (`portal_x_portal_element`).
4. Verify as a real user (Cindy Polak): portal opens, Manufacturer / Supplier Buyer / PO Writer labels as in Play, row count equals the old element, PO Writer differs from Supplier Buyer on a known PO.

**Rollback (per portal, under a minute):** swap the OLD element back into the portal and rename it back. Nothing in the database schema changed; old `.srd` files stay on the share.

**After deploy:** update `Docs/P21-Env-Status-Customizations.txt` (Prod line), Work-Log, SysAid to Pamela (short, no @mentions).

**Cleanup (NOT part of the deploy; wait 1 to 2 weeks):** inactivate the `... OLD` elements first, check no other env's `portal_user_defined.datawindow_name` still uses the file (Dev and Training read the PROD share), then move the old `.srd` to Prod `Previous-Portals` (rule: DB first, file second - `feedback_portal_cleanup_order`).

**Open decisions for Mark**
- Wave 2: `purchasing_open_po_edi_ack_mine` (built 10/26, uses the asi_ view: one row per PO line, ack from the latest header that has the line - 11 duplicate rows gone, 6 lines differ vs the kb_ view), `csr_direct_orders_all_pad_only` (needs supplier buyer), `purchasing_open_backorders_samples` and `pm_open_po_wo_directs` (low use): ask Pamela whether they are in scope.
- PO Writer format (first + last) vs first name only on NonSamples/Mine.
- NonSamples (#4) and the EDI ack portals use more CPU than before (reads are lower); not a blocker, perf follow-up optional.

### Prod install status (10/26 evening)
- DONE 10/26: the 7 new `.srd` files copied Play -> Prod share (SHA-256 matched); old Prod files untouched. Pre-flight EXCEPT proof re-run on Prod: all 7 = 0/0.
- SCRIPTS (not run in Prod): `Portals/SA-57563/Deploy-PoWriter-Portals-Prod.sql` (dry run by default, `@apply = 1` commits; stops without changes if anything is not as expected; new uids drawn from `dbo.seq_portal_element`, which was in sync 329 = MAX 329) and `Portals/SA-57563/Rollback-PoWriter-Portals-Prod.sql`. Tested: parse + pre-checks read-only on Prod; full deploy + rollback cycle inside one rolled-back transaction on P21Training (state returned to the original).
- Install = open the deploy script in SSMS on P21.allsurfaces.com, run once as is (dry run, check the result grid), set `@apply = 1`, run again, restart P21, check as Cindy.

### Prod install - what actually happened (10/26-10/27)
- Mark installed by hand in Portal Maintenance (not with `Deploy-PoWriter-Portals-Prod.sql`; it would now stop at its first pre-check, and the rollback script's element names no longer match - both kept only as reference). Result checked in Prod 10/27: all 7 portals on the expected datawindow, each new file in exactly one portal, no orphan new elements, old elements (uids 45, 78, 81, 241, 242, 285, 323, 328) renamed and out of every portal, `seq_portal_element` = MAX(uid) = 336.
- To roll back one portal now: put its old element back in the portal (old element names: `... V0`, `BR OPEN PO V1`, `... V4`) and remove the new one.
- Users: log out and back in to see the column; a widget with a portal selected must be deleted and recreated.
- Cleanup (not done): inactivate the old elements, then move the old `.srd` to `Previous-Portals` (DB first, file second).
- Wave 2 portals (`purchasing_open_po_edi_ack_mine`, `csr_direct_orders_all_pad_only`, `purchasing_open_backorders_samples`, `pm_open_po_wo_directs`): Pamela said no additional portals, so NOT deployed. The edi_ack_mine SQL is built and kept in the repo.
