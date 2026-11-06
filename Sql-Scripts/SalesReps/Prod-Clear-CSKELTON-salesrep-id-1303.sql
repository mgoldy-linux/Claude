-- =============================================================================
-- PROD - clear users_ud.salesrep_id on login CSKELTON (Chad) so his login is not exported to Oro.  SA 55980 / ORO_INT09
-- Why: CSKELTON carries rep id 1303 (~160 customers). He is not a rep; with the id on his login the Prod file would list
-- his username on those customers. Matt approved clearing it on 2026-10-05.
-- Runs ONE update in ONE transaction; it rolls back if more or fewer than one row would change.
-- Safe to re-run: 0 rows = already cleared. Not for the data warehouse (restored nightly) - it refuses to run there.
-- If users_ud.salesrep_id is NOT NULL the UPDATE fails (Msg 515) and rolls back - tell Claude.
-- UNDO (only if needed - the old value is known): see the commented UPDATE at the bottom.
-- =============================================================================
SET NOCOUNT ON
SET XACT_ABORT ON

IF DB_NAME() <> 'P21' OR @@SERVERNAME LIKE 'asdw%'
BEGIN
    ;THROW 50001, 'Wrong server/database - this script is for PRODUCTION P21 only (not the data warehouse).', 1
END

PRINT 'Server: ' + @@SERVERNAME + '   Database: ' + DB_NAME()

PRINT '--- BEFORE: CSKELTON and every login carrying rep id 1303 ---'
SELECT ud.id AS login_id, ud.salesrep_id, u.delete_flag
FROM dbo.users_ud AS ud JOIN dbo.users AS u ON u.id = ud.id
WHERE ud.id = 'CSKELTON' OR ud.salesrep_id = '1303'

PRINT '--- The rep contact for 1303, and how many customers have it assigned (active) ---'
SELECT id, first_name, last_name, delete_flag FROM dbo.contacts WHERE id = '1303'
SELECT customers_with_1303 = COUNT(DISTINCT customer_id)
FROM dbo.asi_table_customer_comclass_salesrep WHERE salesrep_id = '1303' AND row_status_flag = 704

BEGIN TRAN
    UPDATE dbo.users_ud SET salesrep_id = NULL WHERE id = 'CSKELTON' AND salesrep_id = '1303'
    DECLARE @n INT = @@ROWCOUNT
    IF @n > 1
    BEGIN
        ROLLBACK TRAN;
        THROW 50002, 'More than one row would change - rolled back.', 1
    END
COMMIT TRAN
PRINT 'Rows changed: ' + CONVERT(VARCHAR(12), @n) + '   (1 = cleared, 0 = nothing to do / already cleared)'

PRINT '--- AFTER ---'
SELECT ud.id AS login_id, ud.salesrep_id, u.delete_flag
FROM dbo.users_ud AS ud JOIN dbo.users AS u ON u.id = ud.id
WHERE ud.id = 'CSKELTON' OR ud.salesrep_id = '1303'

/* UNDO (only if needed):
UPDATE dbo.users_ud SET salesrep_id = '1303' WHERE id = 'CSKELTON' AND salesrep_id IS NULL
*/
