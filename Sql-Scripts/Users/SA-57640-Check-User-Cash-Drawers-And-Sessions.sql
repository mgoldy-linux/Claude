/* SA 57640 - Jaime Bilicki offboarding: read-only pre-check before removing a user from a cash drawer.
   Run in SSMS against the target database (P21 = Prod; works the same on Dev/Play).
   Set @user_id, run, read the three result sets:
     1. Drawers the user is assigned to (+ whether each is open, who opened it, since when)
     2. Everyone else assigned to those drawers (who is affected by the close/reopen)
     3. Who is logged in RIGHT NOW (live SQL sessions from P21 clients, mapped to user names)
   Close/reopen the drawer when result set 3 is empty (or only you).
   Read-only: no writes. Needs VIEW SERVER STATE for result set 3. */
SET NOCOUNT ON;
DECLARE @user_id varchar(30) = 'JBILICKI';

-- 1. Drawers this user is on
SELECT  ud.user_id, d.cash_drawer_id, d.cash_drawer_description, d.drawer_open
      , h.user_id AS last_opened_by, h.date_opened, h.date_closed
      , d.current_balance
FROM    dbo.users_x_cash_drawer ud
JOIN    dbo.cash_drawer d ON d.cash_drawer_id = ud.cash_drawer_id AND d.company_id = ud.company_id
OUTER APPLY (SELECT TOP 1 x.user_id, x.date_opened, x.date_closed
             FROM   dbo.cash_drawer_history x
             WHERE  x.cash_drawer_id = d.cash_drawer_id AND x.company_id = d.company_id
             ORDER BY x.sequence_number DESC) h
WHERE   ud.user_id = @user_id
  AND   d.delete_flag = 'N'
ORDER BY d.cash_drawer_id;

-- 2. Other users on those drawers
SELECT  ud.cash_drawer_id, ud.user_id
FROM    dbo.users_x_cash_drawer ud
WHERE   ud.cash_drawer_id IN (SELECT cash_drawer_id FROM dbo.users_x_cash_drawer WHERE user_id = @user_id)
  AND   ud.user_id <> @user_id
ORDER BY ud.cash_drawer_id, ud.user_id;

-- 3. Who is connected now: live SQL sessions opened by P21 clients (desktop + web UI server),
--    named by matching SPID + login time to the login row P21 writes to audit_trail (source_area_cd 1418).
--    A session = a logged-in client; an idle tab still counts (conservative).
--    Login rows are read ONCE (since the oldest live session), not once per session.
SELECT  s.session_id, s.host_name, s.login_time, s.last_request_end_time, s.status
INTO    #sess
FROM    sys.dm_exec_sessions s
WHERE   s.is_user_process = 1 AND s.database_id = DB_ID() AND s.program_name LIKE 'PXXI/SQLCA%';

DECLARE @since datetime = DATEADD(MINUTE, -5, (SELECT MIN(login_time) FROM #sess));

SELECT  RIGHT(at.created_by, LEN(at.created_by) - CHARINDEX(CHAR(92), at.created_by)) AS user_id   -- strip the AHI\ domain prefix (CHAR(92) = backslash)
      , at.date_created
      , TRY_CAST(SUBSTRING(at.auxiliary_value, CHARINDEX('[SPID:', at.auxiliary_value) + 6,
                           CHARINDEX(']', at.auxiliary_value, CHARINDEX('[SPID:', at.auxiliary_value)) - CHARINDEX('[SPID:', at.auxiliary_value) - 6) AS int) AS spid
INTO    #logins
FROM    dbo.audit_trail at WITH (NOLOCK)
WHERE   at.source_area_cd = 1418 AND at.key1_cd = 'login_name' AND at.column_changed = 'user_login'
  AND   at.date_created >= @since
  AND   at.auxiliary_value LIKE '%[[]SPID:%';

SELECT  s.session_id AS spid
      , l.user_id
      , s.host_name
      , CASE WHEN s.host_name LIKE 'AHI-API%' THEN 'web (UI server)' ELSE 'desktop' END AS client
      , s.login_time
      , s.last_request_end_time AS last_activity
      , s.status
FROM    #sess s
OUTER APPLY (SELECT TOP 1 x.user_id FROM #logins x
             WHERE  x.spid = s.session_id
               AND  x.date_created BETWEEN DATEADD(MINUTE, -5, s.login_time) AND DATEADD(MINUTE, 5, s.login_time)
             ORDER BY x.date_created DESC) l
ORDER BY l.user_id, s.login_time;

DROP TABLE #sess, #logins;
