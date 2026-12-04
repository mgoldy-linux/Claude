-- =============================================================================
-- Create-XE-Price-Library-Create-Trace-Play.sql
-- Server: P21Dev.allsurfaces.com (run in master)  --  Database: P21Play
--
-- PURPOSE
--   Record the SQL P21 runs while a NEW SALES PRICE LIBRARY is created in P21Play
--   (Todo #35 / Price Library process doc practice run). Shows which tables
--   (price_library, price_library_x_*, etc.) get touched on create/save.
--
-- DESIGN (same lessons as the other traces in this folder)
--   * event_file target, NOT ring_buffer.   * NO text predicate - database scope only.
--   * sql_statement_completed included (P21 runs dynamic SQL).  * error_reported included.
--
-- USAGE: 1) run section 1  2) create the library in Play, Save, stop  3) READ  4) TEARDOWN
-- =============================================================================
USE master;
GO
IF EXISTS (SELECT 1 FROM sys.server_event_sessions WHERE name = N'PriceLibraryCreate_Trace_Play')
    DROP EVENT SESSION [PriceLibraryCreate_Trace_Play] ON SERVER;
GO
CREATE EVENT SESSION [PriceLibraryCreate_Trace_Play] ON SERVER
ADD EVENT sqlserver.rpc_completed
(   ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play') ),
ADD EVENT sqlserver.sql_batch_completed
(   ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play') ),
ADD EVENT sqlserver.sql_statement_completed
(   ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play') ),
ADD EVENT sqlserver.error_reported
(   ACTION (sqlserver.client_app_name, sqlserver.database_name, sqlserver.nt_username)
    WHERE ([sqlserver].[database_name] = N'P21Play') )
ADD TARGET package0.event_file
(   SET filename = N'\\AHI-FILESRVR.AHI.LOCAL\Shared\mgoldyn\Portal-Tracking\PriceLibraryCreate_Trace_Play.xel',
        max_file_size = 100, max_rollover_files = 3 )
WITH ( MAX_MEMORY = 4096 KB, EVENT_RETENTION_MODE = ALLOW_SINGLE_EVENT_LOSS,
       MAX_DISPATCH_LATENCY = 5 SECONDS, MAX_EVENT_SIZE = 0 KB,
       MEMORY_PARTITION_MODE = NONE, TRACK_CAUSALITY = OFF, STARTUP_STATE = OFF );
GO
ALTER EVENT SESSION [PriceLibraryCreate_Trace_Play] ON SERVER STATE = START;
GO
SELECT s.name, s.startup_state, r.create_time
FROM sys.server_event_sessions s
LEFT JOIN sys.dm_xe_sessions r ON r.name = s.name
WHERE s.name = N'PriceLibraryCreate_Trace_Play';
GO
/* ---- 2) READ (filter on XML @timestamp, not f.timestamp_utc) ----
;WITH x AS (
  SELECT n.c.value('@name','nvarchar(128)') AS event_name,
         n.c.value('@timestamp','datetime2') AS captured_utc,
         n.c.value('(action[@name="nt_username"]/value)[1]','nvarchar(256)') AS nt_user,
         n.c.value('(action[@name="client_app_name"]/value)[1]','nvarchar(256)') AS app,
         COALESCE(n.c.value('(data[@name="statement"]/value)[1]','nvarchar(max)'),
                  n.c.value('(data[@name="batch_text"]/value)[1]','nvarchar(max)')) AS sql_text,
         n.c.value('(data[@name="message"]/value)[1]','nvarchar(max)') AS error_message
  FROM sys.fn_xe_file_target_read_file(
       '\\AHI-FILESRVR.AHI.LOCAL\Shared\mgoldyn\Portal-Tracking\PriceLibraryCreate_Trace_Play*.xel',NULL,NULL,NULL) f
  CROSS APPLY (SELECT CAST(f.event_data AS XML)) d(x) CROSS APPLY d.x.nodes('event') n(c))
SELECT * FROM x WHERE sql_text LIKE '%price_lib%' OR error_message IS NOT NULL ORDER BY captured_utc;
*/
/* ---- 3) TEARDOWN ----
ALTER EVENT SESSION [PriceLibraryCreate_Trace_Play] ON SERVER STATE = STOP;
DROP  EVENT SESSION [PriceLibraryCreate_Trace_Play] ON SERVER;
*/
