/* =============================================================================
   Unassign portals from ALL deleted users (delete_flag='Y')
   Instance : P21 PROD  (p21.allsurfaces.com)  -- run AFTER HOURS
   Author   : mgoldyn
   Date     : 2026-11-19
   Context  : Prod version of Unassign-Portals-DeletedUsers-Play-20260930.sql.
              Play was fixed 2026-09-30 but the Prod run was never applied --
              the portal documentation query (2026-11-19) found deleted users
              still active on BR SHP OPEN TRANSFERS in Prod (DMUSICK, JPLZAK,
              RGERLACH, SNOLAN). A fix that lives only in Play is wiped by the
              next refresh, so this must run in Prod.
   Action   : Soft-delete (row_status_flag 704 -> 705) every DIRECT portal
              assignment (role_uid IS NULL) whose user_id is a deleted P21 user
              (users.delete_flag = 'Y'). Reversible from the backup table.
              Inactive, NOT a hard DELETE: portal_assignment has FK
              fk_portal_param_value_portal_assignment, and Inactive already
              removes access.
   Scope note: DIRECT assignments only. Role-based access (role_uid NOT NULL)
              is not touched.
   HOW TO RUN: run sections 0-2 together, read the PRINT/result output, then
              run COMMIT or ROLLBACK on its own right away. Do not leave the
              transaction open -- it holds locks on portal_assignment.
   ============================================================================= */
USE P21;
SET NOCOUNT ON;
SET XACT_ABORT ON;

/* ---- 0. How big is this today? (read-only) -------------------------------- */
SELECT COUNT(DISTINCT u.id) AS deleted_users_with_active_portals,
       COUNT(*)             AS rows_in_scope
FROM portal_assignment pa
JOIN users u ON u.id = pa.user_id
WHERE pa.role_uid IS NULL
  AND u.delete_flag = 'Y'
  AND pa.row_status_flag = 704;

-- Which users (review before continuing)
SELECT u.id AS user_id, r.[role] AS user_role, COUNT(*) AS active_direct_portal_rows
FROM portal_assignment pa
JOIN users u      ON u.id = pa.user_id
LEFT JOIN roles r ON r.role_uid = u.role_uid
WHERE pa.role_uid IS NULL
  AND u.delete_flag = 'Y'
  AND pa.row_status_flag = 704
GROUP BY u.id, r.[role]
ORDER BY u.id;

/* ---- 1. Back up the exact rows to be changed ------------------------------ */
-- Aborts if the backup table already exists (never drops a Prod backup).
IF OBJECT_ID('dbo.asi_portal_assignment_deluser_bak_20261119') IS NOT NULL
BEGIN
    THROW 50001, 'Backup table dbo.asi_portal_assignment_deluser_bak_20261119 already exists - review it, then rename/drop it deliberately before re-running.', 1;
END;

SELECT pa.*
INTO dbo.asi_portal_assignment_deluser_bak_20261119
FROM portal_assignment pa
JOIN users u ON u.id = pa.user_id
WHERE pa.role_uid IS NULL
  AND u.delete_flag = 'Y'
  AND pa.row_status_flag = 704;

DECLARE @bak int = @@ROWCOUNT;
PRINT 'Backed up rows: ' + CAST(@bak AS varchar(10));

/* ---- 2. Soft-delete (unassign) -------------------------------------------- */
BEGIN TRAN;

UPDATE pa
SET pa.row_status_flag    = 705,
    pa.date_last_modified = GETDATE(),
    pa.last_maintained_by = 'mgoldyn'
FROM portal_assignment pa
JOIN dbo.asi_portal_assignment_deluser_bak_20261119 b
     ON b.portal_assignment_uid = pa.portal_assignment_uid
WHERE pa.row_status_flag = 704;          -- only rows still active

DECLARE @upd int = @@ROWCOUNT;
PRINT 'Unassigned (704->705) rows: ' + CAST(@upd AS varchar(10));

IF @upd <> @bak
    PRINT '*** MISMATCH: updated ' + CAST(@upd AS varchar(10)) + ' vs backed up ' + CAST(@bak AS varchar(10)) + ' - ROLLBACK and investigate ***';

-- Verify: should be 0 deleted users still active
SELECT COUNT(*) AS deleted_user_rows_still_active
FROM portal_assignment pa
JOIN users u ON u.id = pa.user_id
WHERE pa.role_uid IS NULL AND u.delete_flag = 'Y' AND pa.row_status_flag = 704;

-- Review the output above, then run ONE of these on its own:
-- COMMIT TRAN;
-- ROLLBACK TRAN;

/* =============================================================================
   ROLLBACK AFTER COMMIT (run later if needed) -- restores from the bak table:

   USE P21;
   UPDATE pa
   SET pa.row_status_flag    = b.row_status_flag,
       pa.date_last_modified = b.date_last_modified,
       pa.last_maintained_by = b.last_maintained_by
   FROM portal_assignment pa
   JOIN dbo.asi_portal_assignment_deluser_bak_20261119 b
        ON b.portal_assignment_uid = pa.portal_assignment_uid;
   ============================================================================= */
