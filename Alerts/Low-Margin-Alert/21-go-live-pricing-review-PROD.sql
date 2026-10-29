/*==============================================================================
  21 — GO-LIVE of the Pricing Review split — PROD   *** THIS CHANGES WHO GETS EMAIL ***
  Target : P21 (Production).  No Play twin: in Play these three changes were made
           one at a time (scripts 19 + 20 + the client).
  Author : Mark Goldyn / Claude          Date: 2026-10-28

  *** THIS FILE RUNS AS-IS. DO NOT UNCOMMENT ANYTHING. ***
  RUN ONLY AFTER: 16-18, 17, 19, 20 on Prod, Evan has been told, and a Play test
  of the split has passed (Play: order 6062581 fired the Pricing Review alert).

  WHAT IT DOES — ONE TRANSACTION, all or nothing:
    1. appends  AND route_pricing_only = 'N'  to alert 104's where_clause
       (about 26% of 104's orders — Std > supplier cost, margin OK vs MAC —
       stop going to the Team)
    2. adds the matching route_pricing_only = 'N' row to 104's Filter grid
       (so a future client save regenerates the same clause — trap 10)
    3. activates the new Pricing Review alert (705 -> 704) and moves its
       next_execution_start_point to 104's current value, so it does NOT
       replay orders entered between its creation and now

  WHY TOGETHER: step 1 without step 3 sends those orders to nobody; step 3
  without step 1 sends them to both lists. Do not split this file.

  KNOWN LIMITATION TO TELL EVAN (measured 120 days, Prod): the alert is evaluated
  PER LINE. About 186 orders (3.6%) have some lines that route to Pricing and
  some that do not, so they will send TWO emails (one to the Team, one to Pricing).

  PRECONDITIONS ARE CHECKED — it aborts, changing nothing, unless:
    the new alert exists and is inactive; it has grid rows incl. route_pricing_only Y;
    alert 104 is active, its clause lacks route_pricing_only, and its grid lacks the row.

  ROLLBACK at the bottom, commented on purpose — it exactly reverses the three steps.
==============================================================================*/
USE P21;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @name varchar(255) = 'Low Margin Alert - Pricing Review (Std > Supplier)';
DECLARE @excl varchar(100) = ' AND route_pricing_only = ''N''';
DECLARE @new  int = (SELECT alert_implementation_uid FROM dbo.alert_implementation WHERE alert_implementation_name = @name);
DECLARE @type int = (SELECT alert_type_uid FROM dbo.alert_implementation WHERE alert_implementation_uid = 104);
DECLARE @tok  int = (SELECT TOP 1 t.token_uid FROM dbo.token t
                     JOIN dbo.alert_type_x_token x ON x.token_uid = t.token_uid AND x.alert_type_uid = @type
                     WHERE t.name = 'route_pricing_only');

PRINT '=============== BEFORE (read only) ===============';
SELECT ai.alert_implementation_uid, ai.alert_implementation_name, ai.row_status_flag,
       ai.next_execution_start_point, wc = CAST(ai.where_clause AS varchar(max))
FROM   dbo.alert_implementation ai
WHERE  ai.alert_implementation_uid IN (104, @new);

BEGIN TRY
  BEGIN TRAN;

  IF @new IS NULL OR @tok IS NULL
    BEGIN RAISERROR('New alert or route_pricing_only token missing - run 17 and 19 first.',16,1); END
  IF (SELECT row_status_flag FROM dbo.alert_implementation WHERE alert_implementation_uid = @new) <> 705
    BEGIN RAISERROR('The new alert is not inactive - already live?',16,1); END
  IF (SELECT row_status_flag FROM dbo.alert_implementation WHERE alert_implementation_uid = 104) <> 704
    BEGIN RAISERROR('Alert 104 is not active.',16,1); END
  IF NOT EXISTS (SELECT 1 FROM dbo.Alert_implementation_query WHERE alert_implementation_uid = @new
                 AND column_id = @tok AND column_value = 'Y' AND row_status_flag = 704)
    BEGIN RAISERROR('New alert has no route_pricing_only = Y grid row - run script 20 first.',16,1); END
  IF NOT EXISTS (SELECT 1 FROM dbo.alert_recipient r JOIN dbo.alert_message am ON am.alert_message_uid = r.alert_message_uid
                 WHERE am.alert_implementation_uid = @new AND r.row_status_flag = 704)
    BEGIN RAISERROR('New alert has no active recipients.',16,1); END
  IF CAST((SELECT where_clause FROM dbo.alert_implementation WHERE alert_implementation_uid = 104) AS varchar(max)) LIKE '%route_pricing_only%'
    BEGIN RAISERROR('Alert 104 already carries route_pricing_only.',16,1); END
  IF EXISTS (SELECT 1 FROM dbo.Alert_implementation_query WHERE alert_implementation_uid = 104 AND column_id = @tok)
    BEGIN RAISERROR('Alert 104 grid already has the route row.',16,1); END
  IF (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_implementation_query')
       < (SELECT MAX(alert_implementation_query_uid) FROM dbo.Alert_implementation_query)
    BEGIN RAISERROR('seq_alert_implementation_query is behind its table.',16,1); END

  /* 1. exclusion on 104 */
  UPDATE dbo.alert_implementation
  SET    where_clause = CAST(where_clause AS varchar(max)) + @excl,
         date_last_modified = GETDATE(), last_maintained_by = 'MGOLDYN'
  WHERE  alert_implementation_uid = 104;
  DECLARE @u1 int = @@ROWCOUNT;

  /* 2. its grid row */
  INSERT INTO dbo.Alert_implementation_query
        (alert_implementation_query_uid, alert_implementation_uid, column_id, operator_cd,
         column_value, date_created, date_last_modified, last_maintained_by,
         row_status_flag, column_value_description)
  VALUES(NEXT VALUE FOR dbo.seq_alert_implementation_query, 104, @tok, 1050,
         'N', GETDATE(), GETDATE(), 'MGOLDYN', 704, 'N');
  DECLARE @u2 int = @@ROWCOUNT;

  /* 3. activate the new alert, no replay of the gap */
  UPDATE n
  SET    n.row_status_flag = 704,
         n.next_execution_start_point = a.next_execution_start_point,
         n.date_last_modified = GETDATE(), n.last_maintained_by = 'MGOLDYN'
  FROM   dbo.alert_implementation n
  JOIN   dbo.alert_implementation a ON a.alert_implementation_uid = 104
  WHERE  n.alert_implementation_uid = @new;
  DECLARE @u3 int = @@ROWCOUNT;

  -- the two clauses must now differ only in Y vs N
  DECLARE @c104 varchar(max) = (SELECT CAST(where_clause AS varchar(max)) FROM dbo.alert_implementation WHERE alert_implementation_uid = 104);
  DECLARE @cnew varchar(max) = (SELECT CAST(where_clause AS varchar(max)) FROM dbo.alert_implementation WHERE alert_implementation_uid = @new);
  DECLARE @same bit = CASE WHEN REPLACE(@c104, @excl, '')
                              = REPLACE(@cnew, ' AND route_pricing_only = ''Y''', '') THEN 1 ELSE 0 END;

  -- GATE (added 2026-10-29): every Filter-grid token on the alert(s) touched here must carry the filter bit (32) in
  -- token.available_areas, or the Alert Maintenance client cannot open/save the alert (error 7064). Found with token 126
  -- (job_name = 27) on Play and Prod. See Sql-Scripts\Alerts\Check-Alert-Filter-Tokens-Bit32-ReadOnly.sql.
  DECLARE @bad32 int = (SELECT COUNT(*) FROM dbo.Alert_implementation_query q
        JOIN dbo.alert_implementation ai ON ai.alert_implementation_uid = q.alert_implementation_uid
        WHERE q.row_status_flag = 704 AND q.alert_implementation_uid IN (104, @new)
          AND NOT EXISTS (SELECT 1 FROM dbo.alert_type_x_token x
                          JOIN dbo.token tk ON tk.token_uid = x.token_uid
                          WHERE x.alert_type_uid = ai.alert_type_uid AND x.token_uid = q.column_id
                            AND ((tk.available_areas / 32) % 2) > 0));
  IF @bad32 > 0
    RAISERROR('Filter-grid token(s) without the filter bit (32): the client would throw 7064. Run Check-Alert-Filter-Tokens-Bit32-ReadOnly.sql and fix the token first (e.g. token 126 job_name).', 16, 1);

  IF @u1 = 1 AND @u2 = 1 AND @u3 = 1 AND @same = 1
    BEGIN COMMIT; PRINT 'COMMITTED - 104 excludes the Pricing subset, grid row added, Pricing Review ACTIVE.'; END
  ELSE
    BEGIN ROLLBACK;
          PRINT 'ROLLED BACK - rows ' + CAST(@u1 AS varchar(5)) + '/' + CAST(@u2 AS varchar(5)) + '/' + CAST(@u3 AS varchar(5))
              + ', clauses match = ' + CAST(@same AS varchar(5)) + '; expected 1/1/1 and 1.'; END
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK;
  PRINT 'ROLLED BACK ON ERROR - ' + ERROR_MESSAGE();
END CATCH;
GO

/*------------------------------ VERIFY ------------------------------------
  Expect: both ACTIVE, 104's clause ends  AND route_pricing_only = 'N',
  the new alert's clause has  = 'Y', same next_execution_start_point,
  and each alert's grid carries (non-route rows) + 1 route row.
---------------------------------------------------------------------------*/
SELECT ai.alert_implementation_uid, ai.alert_implementation_name,
       status_ = CASE ai.row_status_flag WHEN 704 THEN 'ACTIVE' WHEN 705 THEN 'INACTIVE' END,
       ai.next_execution_start_point, wc = CAST(ai.where_clause AS varchar(max)),
       grid_rows = (SELECT COUNT(*) FROM dbo.Alert_implementation_query q
                    WHERE q.alert_implementation_uid = ai.alert_implementation_uid AND q.row_status_flag = 704)
FROM   dbo.alert_implementation ai
WHERE  ai.alert_implementation_uid = 104
   OR  ai.alert_implementation_name = 'Low Margin Alert - Pricing Review (Std > Supplier)'
ORDER BY ai.alert_implementation_uid;
GO

/*=============================== ROLLBACK ===================================
  COMMENTED ON PURPOSE. Puts Prod back exactly as before this script: 104 back to
  the whole Team list, the new alert inactive. Run as one batch.
=============================================================================
USE P21;
GO
BEGIN TRAN;
DECLARE @new int = (SELECT alert_implementation_uid FROM dbo.alert_implementation
                    WHERE alert_implementation_name = 'Low Margin Alert - Pricing Review (Std > Supplier)');
DECLARE @tok int = (SELECT TOP 1 t.token_uid FROM dbo.token t WHERE t.name = 'route_pricing_only');
UPDATE dbo.alert_implementation SET row_status_flag = 705, date_last_modified = GETDATE() WHERE alert_implementation_uid = @new;
UPDATE dbo.alert_implementation
SET    where_clause = REPLACE(CAST(where_clause AS varchar(max)), ' AND route_pricing_only = ''N''', ''),
       date_last_modified = GETDATE()
WHERE  alert_implementation_uid = 104;
DELETE FROM dbo.Alert_implementation_query WHERE alert_implementation_uid = 104 AND column_id = @tok;
SELECT rows_left_with_route = (SELECT COUNT(*) FROM dbo.Alert_implementation_query WHERE alert_implementation_uid = 104 AND column_id = @tok);
COMMIT;
GO
=============================================================================*/
