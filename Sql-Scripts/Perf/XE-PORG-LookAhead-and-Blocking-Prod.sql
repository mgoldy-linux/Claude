/* SA 58399 - PORG freeze. Extended Events session for Prod (ASP21DB1 / P21.allsurfaces.com).
   NOT RUN YET - needs Tony's OK first. Ring buffer = no disk use. Low overhead (filtered).
   Captures: (1) slow PORG look-ahead INSERT (>= 10 s): user, host, app, duration, CPU, reads
             (2) blocked_process_report (server 'blocked process threshold' is already 5 s)  */

CREATE EVENT SESSION [SA58399_PORG_LookAhead_Blocking] ON SERVER
ADD EVENT sqlserver.sql_statement_completed (
    ACTION (sqlserver.session_id, sqlserver.server_principal_name, sqlserver.client_hostname,
            sqlserver.client_app_name, sqlserver.database_name)
    WHERE ([duration] >= 10000000                       -- microseconds = 10 s
       AND [sqlserver].[like_i_sql_unicode_string]([statement], N'%gpor_dynamic_look_ahead%'))),
ADD EVENT sqlserver.sp_statement_completed (          -- the INSERT runs as dynamic SQL inside a P21 proc: THIS event catches it (proven in Training 11/12)
    ACTION (sqlserver.session_id, sqlserver.server_principal_name, sqlserver.client_hostname,
            sqlserver.client_app_name, sqlserver.database_name)
    WHERE ([duration] >= 10000000
       AND [sqlserver].[like_i_sql_unicode_string]([statement], N'%gpor_dynamic_look_ahead%'))),
ADD EVENT sqlserver.blocked_process_report
ADD TARGET package0.ring_buffer (SET max_memory = 8192)  -- KB
WITH (MAX_MEMORY = 4096 KB, EVENT_RETENTION_MODE = ALLOW_SINGLE_EVENT_LOSS,
      MAX_DISPATCH_LATENCY = 30 SECONDS, STARTUP_STATE = OFF);
GO
ALTER EVENT SESSION [SA58399_PORG_LookAhead_Blocking] ON SERVER STATE = START;
GO

/* READ (run any time):
SELECT CAST(t.target_data AS xml) FROM sys.dm_xe_session_targets t
JOIN sys.dm_xe_sessions s ON s.address = t.event_session_address
WHERE s.name = 'SA58399_PORG_LookAhead_Blocking' AND t.target_name = 'ring_buffer';
*/

/* REMOVE (one command each):
ALTER EVENT SESSION [SA58399_PORG_LookAhead_Blocking] ON SERVER STATE = STOP;
DROP EVENT SESSION [SA58399_PORG_LookAhead_Blocking] ON SERVER;
*/
