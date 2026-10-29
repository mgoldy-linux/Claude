-- =============================================================================
-- Create-XE-P21Play-Alert-Maint-Trace.sql
-- Server: P21Dev.allsurfaces.com  (run in master)  -- P21Play only. Temporary session.
--
-- PURPOSE
--   Alert Maintenance throws message 7064 "An error has occurred accessing alert
--   information. of_getalertimplementationwhereclause" when opening / saving the
--   SQL-built Low Margin alerts (e.g. 108 Pricing Review) in P21Play. Capture the
--   SQL the client runs (and any SQL error) in the moment it fails.
--
-- USAGE
--   1. Run section 1 (create + start).
--   2. In P21Play, open Alert Maintenance, open alert 108, try to save (e.g. status -> Active).
--   3. Run section 2 (read) - look for error_reported rows, and the last alert/token statements before the 7064.
--   4. Run section 3 (teardown) when done.
-- =============================================================================
USE master;
GO

-- ===== 1. CREATE + START ======================================================
IF EXISTS (SELECT 1 FROM sys.server_event_sessions WHERE name = N'P21Play_Alert_Maint_Trace')
    DROP EVENT SESSION [P21Play_Alert_Maint_Trace] ON SERVER;
GO
CREATE EVENT SESSION [P21Play_Alert_Maint_Trace] ON SERVER
ADD EVENT sqlserver.error_reported
(
    ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username, sqlserver.sql_text)
    WHERE ([sqlserver].[database_name] = N'P21Play' AND [severity] >= 11)
),
ADD EVENT sqlserver.rpc_completed
(
    ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play'
           AND ([sqlserver].[like_i_sql_unicode_string]([statement], N'%alert%')
             OR [sqlserver].[like_i_sql_unicode_string]([statement], N'%token%')))
),
ADD EVENT sqlserver.sql_batch_completed
(
    ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play'
           AND ([sqlserver].[like_i_sql_unicode_string]([batch_text], N'%alert%')
             OR [sqlserver].[like_i_sql_unicode_string]([batch_text], N'%token%')))
)
ADD TARGET package0.ring_buffer (SET max_memory = 8192)
WITH (MAX_DISPATCH_LATENCY = 5 SECONDS, STARTUP_STATE = OFF);
GO
ALTER EVENT SESSION [P21Play_Alert_Maint_Trace] ON SERVER STATE = START;
GO

-- ===== 2. READ (run after reproducing) ========================================
/*
;WITH x AS (
    SELECT CAST(t.target_data AS xml) AS d
    FROM sys.dm_xe_session_targets t
    JOIN sys.dm_xe_sessions s ON s.address = t.event_session_address
    WHERE s.name = N'P21Play_Alert_Maint_Trace' AND t.target_name = N'ring_buffer')
SELECT  e.value('(@timestamp)[1]','datetime2')                              AS ts_utc,
        e.value('(@name)[1]','varchar(40)')                                  AS evt,
        e.value('(action[@name="nt_username"]/value)[1]','nvarchar(80)')     AS nt_user,
        e.value('(data[@name="error_number"]/value)[1]','int')               AS err_no,
        e.value('(data[@name="message"]/value)[1]','nvarchar(400)')          AS err_msg,
        LEFT(COALESCE(e.value('(data[@name="statement"]/value)[1]','nvarchar(max)'),
                      e.value('(data[@name="batch_text"]/value)[1]','nvarchar(max)'),
                      e.value('(action[@name="sql_text"]/value)[1]','nvarchar(max)')), 600) AS sql_text
FROM x CROSS APPLY d.nodes('//event') AS n(e)
ORDER BY ts_utc;
*/

-- ===== 3. TEARDOWN ============================================================
/*
ALTER EVENT SESSION [P21Play_Alert_Maint_Trace] ON SERVER STATE = STOP;
DROP EVENT SESSION [P21Play_Alert_Maint_Trace] ON SERVER;
*/
