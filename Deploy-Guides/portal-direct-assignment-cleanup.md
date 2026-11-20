# Deployment Guide - Portal direct-assignment cleanup (Prod)

> Produced during development. Update as the artifact changes; commit with the code.
> No ticket. Goal 1 "Dynachange and Portals - Analyze, Document, Clean Up". Session 2026-11-19.

## Artifact(s)
All in `Sql-Scripts\Portals Queries\` (read-only finders marked R, changing scripts marked W):
- R `Find-Redundant-Direct-Portal-Assignments-Prod.sql` - active users whose direct portal row is also given by their role
- R `Find-Direct-Portal-Assignments-For-Usage-Compare-Prod.sql` - direct rows with `nt_user_key` / `xe_statement` for matching to `XE-Portal-Usage-Detail.xlsx`
- W `Unassign-Portals-DeletedUsers-Prod-20261119.sql` - Prod version of the 9/30 Play script
- W `Unassign-Redundant-Direct-Portals-Prod.sql` - inactivates redundant direct rows (`@only_user` = one user or NULL for all)
- R `Sql-Scripts\Portals\Portal-Doc-Access-Roles-Users.sql` - roles + direct users for one portal element (documentation)

## Target environments
- **Play:** redundant-direct script ran for ALL users 11/19 (Mark), committed, counts matched, no issue. Deleted-user script: Play done 9/30 (`...Play-20260930.sql`).
- **Training:** `Unassign-Redundant-Direct-Portals-Prod.sql` was edited 11/19 to `USE P21Training` with `@only_user = NULL` - whether Mark ran it there is NOT confirmed.
- **Prod (P21):** NOTHING run yet. Mark runs after hours: deleted-user script first, then the redundant script.

## Dependencies & deploy order
1. Deleted-user script (Prod) - 4 deleted users were found still active on BR SHP OPEN TRANSFERS; whole-Prod count unknown until its section 0 is run.
2. Redundant-direct script (Prod) - skips deleted users itself, so order is for tidiness only.
3. (Not written yet) removal of unused direct rows - needs Mark's review of the 275-row list first.

## Backward-compatibility notes
- Soft delete only (`row_status_flag` 704 -> 705). Never a hard DELETE: FK `fk_portal_param_value_portal_assignment` blocks it and Inactive already removes access.
- Direct rows can carry saved filter values in `portal_param_value`; the redundant script's section 0 shows `saved_param_rows`. Those filters stop applying once inactive.
- A direct row is only redundant while the user stays in that role.

## Deploy steps (Prod)
1. Set `USE P21;` (the committed redundant script currently reads `USE P21Training; --P21Play; --P21;` - it must be switched to P21 for Prod; the deleted-user Prod script is already `USE P21`).
2. Run sections 0-2 together; read counts. `Backed up rows` must equal `Inactivated rows` (no `*** MISMATCH ***`).
3. Run `COMMIT TRAN;` on its own right away (the open transaction locks `portal_assignment`, read on every portal load). Check `SELECT @@TRANCOUNT;` = 0.
4. Redundant script: `@only_user = NULL` runs everyone (Mark's working copy already has NULL; the original test default was 'ADIERKS'). If a test run already left `asi_portal_assignment_redundant_bak_20261119`, `sp_rename` it first or the script aborts by design.
5. Spot-check a couple of users in the P21 client: portal still visible through the role.

## Rollback
Each script ends with a rollback block that restores `row_status_flag`, `date_last_modified`, `last_maintained_by` from its backup table (`asi_portal_assignment_deluser_bak_20261119` / `asi_portal_assignment_redundant_bak_20261119`). Backup tables are created in the target DB (Prod P21 gets two small `asi_` tables; not wiped by the next refresh only in Prod).

## Status
🔵 Play done (redundant script, all users). Prod not run. Removal script for unused rows not written. A portal refresh from Prod wipes Play-only fixes, so Prod is the one that counts ([[feedback_p21_portal_assignment_delete_vs_inactive]]).
