-- =============================================================================
-- Create-XE-SA57068-Portal-Load-Trace.sql
-- Server: P21.allsurfaces.com (Prod)  -  run in master, in SSMS
--
-- PURPOSE (SA 57068, Cindy Polak, 11/10: "portal is taking 7 minutes to load")
--   Answer ONE question: how much of her load time is SQL?
--     - If the SQL time she causes adds up to minutes  -> a portal query is slow again.
--     - If it adds up to seconds                       -> SQL is NOT the problem; look at the
--                                                         web server / browser / network.
--   In October her portal queries were 70 ms to ~1 s each (PO Mgmt Mine 70 ms, NonSamples
--   0.6 s CPU), which never explained 3-4 minutes, so expect the second outcome.
--
-- HOW THE USER IS IDENTIFIED (read this - it is the catch)
--   P21 Web connects as the MIDDLEWARE account, not as CPOLAK, so nt_username/login cannot
--   pick her out. The STATEMENT TEXT does: portal queries start with "--DW udp_<datawindow>"
--   and carry the P21 user id ( DECLARE @user_id = 'CPOLAK' / WHERE id = 'ISLAND2' ). Confirmed
--   live 11/11 on Prod while testing with ISLAND2. The reader (section 3) flags rows that contain
--   her user id or contact_id (29813). Also agree a time window; other users' queries in the
--   same window are captured too and the reader separates them.
--
-- LOAD ON PROD
--   Light: only batches/RPCs of 250 ms or longer in database P21 are kept, 4 MB buffer,
--   events may be dropped under pressure (ALLOW_SINGLE_EVENT_LOSS), writes to a file share.
--   Run it for ~15 minutes, then stop and drop it (section 4). STARTUP_STATE = OFF, so it
--   will not come back after a SQL restart.
--
-- RUN ORDER
--   0. Agree a time with Cindy. Ask her to CLOSE all P21 tabs, then open P21 and wait until
--      the portal/dashboard has fully loaded. Use a stopwatch; note the clock time at start and end.
--   1. Section 1 (create + start) just before she opens P21.
--   2. She loads. Write down start / end times and her stopwatch total.
--   3. Section 4 (stop) after she says it has finished.
--   4. Section 3 (read) with @win_start / @win_end set to those times (your local time).
--
-- OUTPUT FOLDER (same share as Portal_Tab_Tracking; different file prefix, no collision)
--   \\AHI-FILESRVR.AHI.LOCAL\Shared\mgoldyn\Portal-Tracking\SA57068_Load_Trace*.xel
-- =============================================================================

-- =============================================================================
-- 1. CREATE + START
-- =============================================================================
USE master;
GO

IF EXISTS (SELECT 1 FROM sys.server_event_sessions WHERE name = N'SA57068_Load_Trace')
    DROP EVENT SESSION [SA57068_Load_Trace] ON SERVER;
GO

CREATE EVENT SESSION [SA57068_Load_Trace] ON SERVER
ADD EVENT sqlserver.sql_batch_completed
(
    ACTION
    (
        sqlserver.client_app_name,
        sqlserver.client_hostname,
        sqlserver.database_name,
        sqlserver.nt_username,
        sqlserver.session_id
    )
    WHERE
    (
        [sqlserver].[database_name] = N'P21'
        AND [duration] >= 250000                    -- microseconds = 250 ms
    )
),
ADD EVENT sqlserver.rpc_completed
(
    ACTION
    (
        sqlserver.client_app_name,
        sqlserver.client_hostname,
        sqlserver.database_name,
        sqlserver.nt_username,
        sqlserver.session_id
    )
    WHERE
    (
        [sqlserver].[database_name] = N'P21'
        AND [duration] >= 250000
    )
)
ADD TARGET package0.event_file
(
    SET filename            = N'\\AHI-FILESRVR.AHI.LOCAL\Shared\mgoldyn\Portal-Tracking\SA57068_Load_Trace.xel',
        max_file_size       = 100,   -- MB per file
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

ALTER EVENT SESSION [SA57068_Load_Trace] ON SERVER STATE = START;
GO

-- Confirm it is running (create_time should be just now)
SELECT s.name, s.startup_state, r.create_time
FROM sys.server_event_sessions s
LEFT JOIN sys.dm_xe_sessions r ON r.name = s.name
WHERE s.name = N'SA57068_Load_Trace';
GO

-- =============================================================================
-- 4. STOP + DROP  (run right after Cindy's load finishes; the .xel files stay on the share)
-- =============================================================================
/*
ALTER EVENT SESSION [SA57068_Load_Trace] ON SERVER STATE = STOP;
DROP  EVENT SESSION [SA57068_Load_Trace] ON SERVER;
*/

-- =============================================================================
-- 3. READ THE DATA  (works while the session runs or after it is dropped)
--    Set the window to the clock times you wrote down (server local time).
-- =============================================================================
/*
DECLARE @win_start datetime = '2026-11-11 09:00:00';   -- <<< edit: when she opened P21
DECLARE @win_end   datetime = '2026-11-11 09:10:00';   -- <<< edit: when it finished loading
DECLARE @her_text  nvarchar(100) = N'%29813%';         -- her contact_id; also matched: CPOLAK below
DECLARE @utc_offset int = DATEDIFF(MINUTE, GETUTCDATE(), GETDATE());

;WITH x AS (
    SELECT
        DATEADD(MINUTE, @utc_offset, n.c.value('@timestamp','datetime2'))              AS captured_local,
        n.c.value('@name','varchar(40)')                                               AS event_name,
        n.c.value('(data[@name="duration"]/value)[1]','bigint') / 1000                 AS duration_ms,
        n.c.value('(data[@name="cpu_time"]/value)[1]','bigint') / 1000                 AS cpu_ms,
        n.c.value('(data[@name="logical_reads"]/value)[1]','bigint')                   AS logical_reads,
        n.c.value('(action[@name="session_id"]/value)[1]','int')                       AS session_id,
        n.c.value('(action[@name="client_hostname"]/value)[1]','nvarchar(128)')        AS client_host,
        n.c.value('(action[@name="nt_username"]/value)[1]','nvarchar(128)')            AS nt_user,
        COALESCE(n.c.value('(data[@name="batch_text"]/value)[1]','nvarchar(max)'),
                 n.c.value('(data[@name="statement"]/value)[1]','nvarchar(max)'))      AS sql_text
    FROM sys.fn_xe_file_target_read_file(
            '\\AHI-FILESRVR.AHI.LOCAL\Shared\mgoldyn\Portal-Tracking\SA57068_Load_Trace*.xel',
            NULL, NULL, NULL) AS f
    CROSS APPLY (SELECT CAST(f.event_data AS XML)) AS d(xml_data)
    CROSS APPLY d.xml_data.nodes('event') AS n(c)
),
w AS (
    SELECT x.*,
           CASE WHEN sql_text LIKE @her_text OR sql_text LIKE N'%CPOLAK%' THEN 'HER' ELSE '' END AS is_hers,
           -- P21 tags DataWindow SQL with a "--DS <name>" or "--DW udp_<name>" comment: shows which portal/element it is
           CASE WHEN PATINDEX('%--D[SW] %', sql_text) > 0
                THEN LEFT(SUBSTRING(sql_text, PATINDEX('%--D[SW] %', sql_text) + 5, 60),
                          CHARINDEX(CHAR(10), SUBSTRING(sql_text, PATINDEX('%--D[SW] %', sql_text) + 5, 60) + CHAR(10)) - 1)
                ELSE NULL END AS datawindow
    FROM x
    WHERE captured_local BETWEEN @win_start AND @win_end
)
SELECT * INTO #w FROM w;          -- a CTE lasts one statement only; keep the rows for (a) and (b)

-- (a) THE ANSWER: total SQL time in the window vs. how long she waited
SELECT COUNT(*)                                          AS slow_statements,
       SUM(duration_ms) / 1000.0                         AS total_sql_seconds_all_users,
       SUM(CASE WHEN is_hers = 'HER' THEN duration_ms END) / 1000.0 AS total_sql_seconds_hers,
       MAX(duration_ms) / 1000.0                         AS longest_single_statement_seconds,
       DATEDIFF(SECOND, @win_start, @win_end)            AS window_seconds
FROM #w;

-- (b) The statements, slowest first. HER = carries her contact_id / user id.
SELECT TOP 50 captured_local, is_hers, duration_ms, cpu_ms, logical_reads, datawindow,
       session_id, client_host, event_name, LEFT(sql_text, 300) AS sql_start
FROM #w
ORDER BY duration_ms DESC;

DROP TABLE #w;
*/

-- HOW TO READ THE RESULT
--   (a) total_sql_seconds_hers of a few seconds against a 7-minute wait  => SQL is not the cause;
--       next: browser Network tab (F12) on her PC or IIS time-taken on ASP21WEB01.
--   (a) minutes of SQL, or one statement with a huge duration_ms          => (b) names the
--       datawindow (e.g. purchasing_open_po_mgmt_mine): fix that portal, as in the BO Age rewrite.
--   Zero rows tagged HER but many other rows => use the window and datawindow names instead.
--       For the ISLAND2 test, set @her_text to N'%ISLAND2%' (Island2 has no contact_id).
--   Caveat: the 250 ms floor hides thousands of tiny statements. If the total looks small
--       but she still waited minutes, lower the floor (e.g. 50000) and rerun - or the delay is not SQL.
