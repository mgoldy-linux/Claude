-- =============================================================================
-- PLAY ONLY - clear users_ud.salesrep_id on login 'snolan' (it carries rep id 1049 together with another login).
-- Customer 1006570 (Matt, 10/29): the export listed snolan next to the real 1049 rep. In Prod the question is
-- whether snolan is deleted there (then Prod's file already leaves him out) - check the data warehouse first:
--   SELECT ud.id, ud.salesrep_id, u.delete_flag FROM dbo.users_ud ud JOIN dbo.users u ON u.id = ud.id
--   WHERE ud.salesrep_id = '1049' OR ud.id = 'snolan'
-- NOTE: the next P21Play refresh from Prod puts the Prod value back - re-apply if still wanted.
-- Runs one UPDATE in one transaction; it rolls back if MORE than one row would change. Safe to re-run (0 rows = nothing to do).
-- If the column is NOT NULL the UPDATE fails (Msg 515) and rolls back: tell Claude, the value used elsewhere may be ''.
-- =============================================================================
SET NOCOUNT ON
SET XACT_ABORT ON

IF DB_NAME() <> 'P21Play'
BEGIN
    ;THROW 50001, 'Wrong database - this script is for P21Play only.', 1
END

PRINT '--- BEFORE: every login carrying rep id 1049, plus snolan ---'
SELECT ud.id AS login_id, ud.salesrep_id, u.delete_flag
FROM dbo.users_ud AS ud JOIN dbo.users AS u ON u.id = ud.id
WHERE ud.salesrep_id = '1049' OR ud.id = 'snolan'

PRINT '--- The rep contact for 1049 ---'
SELECT id, first_name, last_name, email_address, delete_flag FROM dbo.contacts WHERE id = '1049'

BEGIN TRAN
    UPDATE dbo.users_ud SET salesrep_id = NULL WHERE id = 'snolan' AND salesrep_id = '1049'
    IF @@ROWCOUNT > 1
    BEGIN
        ROLLBACK TRAN;
        THROW 50002, 'More than one row would change - rolled back.', 1
    END
COMMIT TRAN

PRINT '--- AFTER ---'
SELECT ud.id AS login_id, ud.salesrep_id, u.delete_flag
FROM dbo.users_ud AS ud JOIN dbo.users AS u ON u.id = ud.id
WHERE ud.salesrep_id = '1049' OR ud.id = 'snolan'
