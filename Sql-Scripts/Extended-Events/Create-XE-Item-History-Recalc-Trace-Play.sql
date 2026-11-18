-- =============================================================================
-- Create-XE-Item-History-Recalc-Trace-Play.sql
-- Server: P21Dev.allsurfaces.com (run in master)  --  Database: P21Play
--
-- PURPOSE
--   Item History (Comp 1, Loc 100, item CBLAP107AC): capture the SQL P21 runs when the
--   RECALC checkbox is checked on a history row (2026 period 11 / 10).
--
-- DESIGN (same lessons as the other traces in this folder)
--   * event_file target, NOT ring_buffer.
--   * NO text predicate - scope by database only, filter when reading.
--   * sql_statement_completed included (P21 generic engines run dynamic SQL).
--   * error_reported included.
--
-- USAGE
--   1. Run section 1 (create + start).
--   2. In P21Play Item History: check ONE Recalc box. Nothing else running in Play.
--   3. Run section 2 (READ). 4. Run section 3 (TEARDOWN).
-- =============================================================================

USE master;
GO

IF EXISTS (SELECT 1 FROM sys.server_event_sessions WHERE name = N'ItemHistoryRecalc_Trace_Play')
    DROP EVENT SESSION [ItemHistoryRecalc_Trace_Play] ON SERVER;
GO

CREATE EVENT SESSION [ItemHistoryRecalc_Trace_Play] ON SERVER
ADD EVENT sqlserver.rpc_completed
(
    ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play')
),
ADD EVENT sqlserver.sql_batch_completed
(
    ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play')
),
ADD EVENT sqlserver.sql_statement_completed
(
    ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play')
),
ADD EVENT sqlserver.error_reported
(
    ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play')
)
ADD TARGET package0.event_file
(
    SET filename            = N'\\AHI-FILESRVR.AHI.LOCAL\Shared\mgoldyn\Portal-Tracking\ItemHistoryRecalc_Trace_Play.xel',
        max_file_size       = 100,   -- MB
        max_rollover_files  = 3
)
WITH
(
    MAX_MEMORY              = 4096 KB,
    EVENT_RETENTION_MODE    = ALLOW_SINGLE_EVENT_LOSS,
    MAX_DISPATCH_LATENCY    = 5 SECONDS,
    MAX_EVENT_SIZE          = 0 KB,
    MEMORY_PARTITION_MODE   = NONE,
    TRACK_CAUSALITY         = OFF,
    STARTUP_STATE           = OFF
);
GO

ALTER EVENT SESSION [ItemHistoryRecalc_Trace_Play] ON SERVER STATE = START;
GO

SELECT s.name, s.startup_state, r.create_time
FROM sys.server_event_sessions s
LEFT JOIN sys.dm_xe_sessions r ON r.name = s.name
WHERE s.name = N'ItemHistoryRecalc_Trace_Play';
GO

-- =============================================================================
-- 2) READ (after checking the Recalc box). If empty, widen/remove the app filter.
-- =============================================================================
/*
;WITH x AS (
    SELECT
        n.c.value('@name','nvarchar(128)')                                       AS event_name,
        n.c.value('@timestamp','datetime2')                                      AS captured_utc,
        n.c.value('(action[@name="nt_username"]/value)[1]','nvarchar(256)')      AS nt_user,
        n.c.value('(action[@name="client_app_name"]/value)[1]','nvarchar(256)')  AS app,
        n.c.value('(data[@name="statement"]/value)[1]','nvarchar(max)')          AS statement_text,
        n.c.value('(data[@name="batch_text"]/value)[1]','nvarchar(max)')         AS batch_text,
        n.c.value('(data[@name="message"]/value)[1]','nvarchar(max)')            AS error_message
    FROM sys.fn_xe_file_target_read_file(
        '\\AHI-FILESRVR.AHI.LOCAL\Shared\mgoldyn\Portal-Tracking\ItemHistoryRecalc_Trace_Play*.xel',
        NULL, NULL, NULL) AS f
    CROSS APPLY (SELECT CAST(f.event_data AS XML)) AS d(xml_data)
    CROSS APPLY d.xml_data.nodes('event') AS n(c)
)
SELECT *
FROM x
WHERE app LIKE 'PXXI%'
ORDER BY captured_utc;
*/

-- =============================================================================
-- 3) TEARDOWN
-- =============================================================================
/*
ALTER EVENT SESSION [ItemHistoryRecalc_Trace_Play] ON SERVER STATE = STOP;
DROP  EVENT SESSION [ItemHistoryRecalc_Trace_Play] ON SERVER;
*/


