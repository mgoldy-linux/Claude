-- =============================================================================
-- PLAY / TRAINING ONLY - null out users_ud.salesrep_id for logins whose pc_user_def.first_name contains 'LEFT'
-- (the P21 departed-employee marker, e.g. '** LEFT 01/2025 ** Sarah').  SA 55980 / ORO_INT09.
-- Why: in Play the delete flags are stale, so the Oro Dev/Sandbox/Stage files include every login on a rep id,
-- departed employees too. Clearing the rep id on the people who left removes them from the file.
--
-- What it does, in order:
--   1. PREVIEW (read-only): every matching login with a rep id, flagged 'OTHER' when the text is not the usual '** LEFT' marker
--      (a first name like 'Leftwich' would also match '%LEFT%' - look at those rows before you commit anything)
--   2. one transaction: copies the old values into dbo.asi_bak_SA55980_users_ud_salesrep_id, runs the UPDATE,
--      rolls back if more than @MaxRows rows would change, otherwise commits
--   3. AFTER: what is left + how many rows are in the backup table
-- Undo = put the saved values back (query at the bottom, commented out).
-- Training added 11/9 (Stage reads P21Training; its delete flags are stale too: 2 N / 175 Y). Same preview, same backup table, same rollback.
-- NOTE: the next P21Play/P21Training refresh from Prod puts the Prod values back - re-run this afterwards.
-- If users_ud.salesrep_id is NOT NULL the UPDATE fails (Msg 515) and rolls back - tell Claude.
-- =============================================================================
SET NOCOUNT ON
SET XACT_ABORT ON

IF DB_NAME() NOT IN ('P21Play', 'P21Training')
BEGIN
    ;THROW 50001, 'Wrong database - this script is for P21Play or P21Training only (never Prod).', 1
END

DECLARE @MaxRows INT = 300      -- safety stop: more rows than this = rollback. Raise it only after reading the preview.
DECLARE @n INT

PRINT '--- 1. PREVIEW: logins with a rep id whose pc_user_def.first_name contains LEFT ---'
SELECT ud.id AS login_id, ud.salesrep_id, p.first_name, p.last_name, u.delete_flag,
       marker_style = CASE WHEN p.first_name LIKE '%** LEFT%' THEN 'standard (** LEFT ...)' ELSE 'OTHER - check by eye' END
FROM dbo.users_ud AS ud
JOIN dbo.pc_user_def AS p ON p.user_id = ud.id
JOIN dbo.users AS u ON u.id = ud.id
WHERE p.first_name LIKE '%LEFT%' AND ISNULL(ud.salesrep_id, '') <> ''
ORDER BY marker_style DESC, ud.id

SELECT rows_to_change = COUNT(*),
       standard_marker = SUM(CASE WHEN p.first_name LIKE '%** LEFT%' THEN 1 ELSE 0 END),
       other_matches   = SUM(CASE WHEN p.first_name LIKE '%** LEFT%' THEN 0 ELSE 1 END)
FROM dbo.users_ud AS ud
JOIN dbo.pc_user_def AS p ON p.user_id = ud.id
WHERE p.first_name LIKE '%LEFT%' AND ISNULL(ud.salesrep_id, '') <> ''

PRINT '--- 2. UPDATE (one transaction; rolls back above @MaxRows) ---'
BEGIN TRAN

    IF OBJECT_ID('dbo.asi_bak_SA55980_users_ud_salesrep_id') IS NULL
        CREATE TABLE dbo.asi_bak_SA55980_users_ud_salesrep_id (id VARCHAR(30) NOT NULL, salesrep_id VARCHAR(30) NULL, backup_dt DATETIME NOT NULL)

    INSERT dbo.asi_bak_SA55980_users_ud_salesrep_id (id, salesrep_id, backup_dt)
    SELECT ud.id, ud.salesrep_id, GETDATE()
    FROM dbo.users_ud AS ud
    JOIN dbo.pc_user_def AS p ON p.user_id = ud.id
    WHERE p.first_name LIKE '%LEFT%' AND ISNULL(ud.salesrep_id, '') <> ''

    UPDATE ud SET salesrep_id = NULL
    FROM dbo.users_ud AS ud
    JOIN dbo.pc_user_def AS p ON p.user_id = ud.id
    WHERE p.first_name LIKE '%LEFT%' AND ISNULL(ud.salesrep_id, '') <> ''
    SET @n = @@ROWCOUNT

    IF @n > @MaxRows
    BEGIN
        ROLLBACK TRAN;
        THROW 50002, 'More rows than @MaxRows would change - rolled back. Read the preview, then raise @MaxRows.', 1
    END

COMMIT TRAN
PRINT 'Rows changed: ' + CONVERT(VARCHAR(12), @n)

PRINT '--- 3. AFTER ---'
SELECT still_matching = COUNT(*)      -- expect 0
FROM dbo.users_ud AS ud JOIN dbo.pc_user_def AS p ON p.user_id = ud.id
WHERE p.first_name LIKE '%LEFT%' AND ISNULL(ud.salesrep_id, '') <> ''
SELECT backup_rows = COUNT(*) FROM dbo.asi_bak_SA55980_users_ud_salesrep_id

/* UNDO (only if needed): restores every saved value
UPDATE ud SET salesrep_id = b.salesrep_id
FROM dbo.users_ud AS ud JOIN dbo.asi_bak_SA55980_users_ud_salesrep_id AS b ON b.id = ud.id
WHERE ISNULL(ud.salesrep_id, '') = ''
*/
