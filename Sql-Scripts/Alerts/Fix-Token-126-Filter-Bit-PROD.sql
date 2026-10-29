-- PROD. Run in SSMS against P21 (Prod) only after Mark approves. NOT yet run.
-- Sets the filter bit (32) on stock token 126 (job_name): available_areas 27 -> 59.
-- Why: confirmed 2026-10-29 (Check-Alert-Filter-Tokens-Bit32-ReadOnly.sql on Prod) that the Alert Maintenance
-- client cannot open or save Low Margin alerts 104-108 (error 7064 "of_getalertimplementationwhereclause")
-- because their CLOSEOUT / E&O filter rows use token 126, which lacked the filter bit. Same fix proven in P21Play 10/29.
-- Effect: job_name becomes selectable as a filter column in Alert Maintenance; no alert's where clause changes,
-- nothing re-fires, no recipient changes. Alerts keep firing as they do today.
-- Not a P21 counter table (UPDATE only, no INSERT).
-- Rollback: UPDATE dbo.token SET available_areas = 27 WHERE token_uid = 126;

USE [P21];
GO
SET NOCOUNT ON;
SELECT srv = @@SERVERNAME, db = DB_NAME(), who = SUSER_SNAME();   -- confirm this is Prod before going on
SELECT 'BEFORE' AS phase, token_uid, name, available_areas, has_filter_bit = (available_areas / 32) % 2
FROM   dbo.token WHERE token_uid = 126;

BEGIN TRAN;
    UPDATE dbo.token
    SET    available_areas    = available_areas | 32,
           date_last_modified = GETDATE(),
           last_maintained_by = 'MGOLDYN'
    WHERE  token_uid = 126
      AND  ((available_areas / 32) % 2) = 0;

    IF @@ROWCOUNT <> 1
    BEGIN
        ROLLBACK TRAN;
        PRINT 'Expected exactly 1 row (token 126 without the filter bit) - rolled back, nothing changed.';
    END
    ELSE
    BEGIN
        COMMIT TRAN;
        PRINT 'Committed: token 126 available_areas 27 -> 59.';
    END

SELECT 'AFTER' AS phase, token_uid, name, available_areas, has_filter_bit = (available_areas / 32) % 2
FROM   dbo.token WHERE token_uid = 126;
GO
-- Then: re-run Check-Alert-Filter-Tokens-Bit32-ReadOnly.sql (Q1 = 59 / 1, Q2 = 0 rows) and reopen Alert Maintenance.
