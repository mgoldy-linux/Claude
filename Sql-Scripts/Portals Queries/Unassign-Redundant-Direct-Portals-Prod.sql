/* =============================================================================
   Inactivate DIRECT portal assignments that the user's ROLE already covers
   Instance : P21 PROD -- run AFTER HOURS (or one user at a time, see @only_user)
   Author   : mgoldyn
   Date     : 2026-11-19
   Context  : Companion to Find-Redundant-Direct-Portal-Assignments-Prod.sql.
              Same rule: user active (delete_flag='N'), direct row active (704),
              and the user's own role is ALSO actively assigned to that portal.
   Action   : Soft-delete only (704 -> 705). NOT a hard DELETE: portal_assignment
              has FK fk_portal_param_value_portal_assignment, and Inactive already
              removes the redundancy. Reversible from the backup table.
   Caveats  : - Saved parameters: rows in portal_param_value hang off the direct
                assignment. Section 0 lists how many; those saved filters stop
                applying once the direct row is inactive.
              - Redundant only while the user stays in that role.
   @only_user: set to one user id (e.g. 'ADIERKS') to test; NULL = everyone.
   HOW TO RUN: sections 0-2 together, read output, then COMMIT or ROLLBACK on its
              own right away (open transaction locks portal_assignment).
   ============================================================================= */
USE P21Training; --  --P21Play; --P21;
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @only_user varchar(30) = NULL --'ADIERKS';     -- NULL = all users

/* ---- 0. Scope (read-only) ------------------------------------------------- */
SELECT u.id AS user_id, r.[role] AS user_role, p.portal_name,
       pa.portal_assignment_uid AS direct_uid, pr.portal_assignment_uid AS role_uid_row,
       (SELECT COUNT(*) FROM portal_param_value v
         WHERE v.portal_assignment_uid = pa.portal_assignment_uid) AS saved_param_rows
FROM portal_assignment pa
JOIN users u              ON u.id = pa.user_id
JOIN roles r              ON r.role_uid = u.role_uid
JOIN portal p             ON p.portal_uid = pa.portal_uid
JOIN portal_assignment pr ON pr.portal_uid = pa.portal_uid
                         AND pr.role_uid = u.role_uid AND pr.row_status_flag = 704
WHERE pa.role_uid IS NULL AND pa.row_status_flag = 704 AND u.delete_flag = 'N'
  AND (@only_user IS NULL OR u.id = @only_user)
ORDER BY u.id, p.portal_name;

/* ---- 1. Back up the rows to be changed ------------------------------------ */
-- One backup table per run date; aborts rather than overwrite an existing backup.
IF OBJECT_ID('dbo.asi_portal_assignment_redundant_bak_20261119') IS NOT NULL
    THROW 50001, 'Backup table dbo.asi_portal_assignment_redundant_bak_20261119 already exists - review it, then rename/drop it deliberately before re-running (or change the date suffix).', 1;

SELECT pa.*
INTO dbo.asi_portal_assignment_redundant_bak_20261119
FROM portal_assignment pa
JOIN users u ON u.id = pa.user_id
WHERE pa.role_uid IS NULL AND pa.row_status_flag = 704 AND u.delete_flag = 'N'
  AND (@only_user IS NULL OR u.id = @only_user)
  AND EXISTS (SELECT 1 FROM portal_assignment pr
              WHERE pr.portal_uid = pa.portal_uid AND pr.role_uid = u.role_uid
                AND pr.row_status_flag = 704);

DECLARE @bak int = @@ROWCOUNT;
PRINT 'Backed up rows: ' + CAST(@bak AS varchar(10));

/* ---- 2. Soft-delete (unassign) -------------------------------------------- */
BEGIN TRAN;

UPDATE pa
SET pa.row_status_flag    = 705,
    pa.date_last_modified = GETDATE(),
    pa.last_maintained_by = 'mgoldyn'
FROM portal_assignment pa
JOIN dbo.asi_portal_assignment_redundant_bak_20261119 b
     ON b.portal_assignment_uid = pa.portal_assignment_uid
WHERE pa.row_status_flag = 704;

DECLARE @upd int = @@ROWCOUNT;
PRINT 'Inactivated (704->705) rows: ' + CAST(@upd AS varchar(10));
IF @upd <> @bak
    PRINT '*** MISMATCH: updated ' + CAST(@upd AS varchar(10)) + ' vs backed up ' + CAST(@bak AS varchar(10)) + ' - ROLLBACK and investigate ***';

-- Verify: user still has the portal through the role; the direct row is now inactive
SELECT b.user_id, b.portal_uid, pa.row_status_flag AS direct_row_status_now
FROM dbo.asi_portal_assignment_redundant_bak_20261119 b
JOIN portal_assignment pa ON pa.portal_assignment_uid = b.portal_assignment_uid;

-- Review, then run ONE of these on its own:
-- COMMIT TRAN;
-- ROLLBACK TRAN;

/* =============================================================================
   ROLLBACK AFTER COMMIT (restores from the bak table):

   USE P21;
   UPDATE pa
   SET pa.row_status_flag    = b.row_status_flag,
       pa.date_last_modified = b.date_last_modified,
       pa.last_maintained_by = b.last_maintained_by
   FROM portal_assignment pa
   JOIN dbo.asi_portal_assignment_redundant_bak_20261119 b
        ON b.portal_assignment_uid = pa.portal_assignment_uid;
   ============================================================================= */

SELECT @@TRANCOUNT;