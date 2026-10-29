/*==============================================================================
  20 — Filter-grid rows for the new Pricing Review alert — PROD
  Target : P21 (Production).  Play twin: 20-populate-filter-grids-PLAY.sql
  Author : Mark Goldyn / Claude          Date: 2026-10-28

  *** THIS FILE RUNS AS-IS. DO NOT UNCOMMENT ANYTHING. ***
  DEPENDS ON: 17 (tokens) and 19 (the alert) already run on Prod.

  WHY THIS EXISTS (trap 10): Alert Maintenance regenerates the whole where_clause
  from the Filter grid (dbo.Alert_implementation_query) on every client save.
  An alert created by SQL with no grid rows shows "No items to display" and a
  save would wipe its where_clause. So the grid must mirror the clause.

  DIFFERENCE FROM THE PLAY SCRIPT — on purpose: this file only touches the NEW
  alert. Play's script also added route_pricing_only = 'N' to alert 104's grid;
  on Prod that row belongs with the exclusion itself in 21-go-live, so 104's
  grid never disagrees with 104's live where_clause.

  WHAT IT DOES
    - clones alert 104's ACTIVE grid rows onto the new alert (looked up by name)
    - adds route_pricing_only = 'Y' to the new alert's grid
  Row shape mirrored from 104: column_id = token_uid, operator 1050 "equals",
  column_value and column_value_description both hold the literal.
  The token uid is looked up by name (Play = 749; Prod expected 749 as well).

  Known and NOT fixed here (same as Play): rma_flag has no registered token, so
  `rma_flag <> 'Y'` has no grid row on any of the family. A client save of any of
  these alerts would drop the RMA exclusion. Needs its own go-ahead.

  ROLLBACK at the bottom, commented on purpose.
==============================================================================*/
USE P21;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @name varchar(255) = 'Low Margin Alert - Pricing Review (Std > Supplier)';
DECLARE @new  int = (SELECT alert_implementation_uid FROM dbo.alert_implementation WHERE alert_implementation_name = @name);
DECLARE @type int = (SELECT alert_type_uid FROM dbo.alert_implementation WHERE alert_implementation_uid = 104);
DECLARE @tok  int = (SELECT TOP 1 t.token_uid FROM dbo.token t
                     JOIN dbo.alert_type_x_token x ON x.token_uid = t.token_uid AND x.alert_type_uid = @type
                     WHERE t.name = 'route_pricing_only');

PRINT '=============== BEFORE (read only) ===============';
SELECT new_alert_uid = @new, route_token_uid = @tok,
       grid_rows_104 = (SELECT COUNT(*) FROM dbo.Alert_implementation_query WHERE alert_implementation_uid = 104 AND row_status_flag = 704),
       grid_rows_new = (SELECT COUNT(*) FROM dbo.Alert_implementation_query WHERE alert_implementation_uid = @new),
       seq_now       = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_implementation_query'),
       grid_max      = (SELECT MAX(alert_implementation_query_uid) FROM dbo.Alert_implementation_query);

BEGIN TRY
  BEGIN TRAN;

  IF @new IS NULL BEGIN RAISERROR('Pricing Review alert not found - run script 19 first.',16,1); END
  IF @tok IS NULL BEGIN RAISERROR('route_pricing_only token not registered for this alert type - run script 17 first.',16,1); END
  IF EXISTS (SELECT 1 FROM dbo.Alert_implementation_query WHERE alert_implementation_uid = @new)
    BEGIN RAISERROR('The new alert already has grid rows - nothing done.',16,1); END
  IF EXISTS (SELECT 1 FROM dbo.Alert_implementation_query WHERE alert_implementation_uid = 104 AND column_id = @tok)
    BEGIN RAISERROR('Alert 104 already has a route_pricing_only grid row - 21-go-live may already have run.',16,1); END
  IF (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_implementation_query')
       < (SELECT MAX(alert_implementation_query_uid) FROM dbo.Alert_implementation_query)
    BEGIN RAISERROR('seq_alert_implementation_query is behind its table - fix the counter first.',16,1); END

  DECLARE @expect int = (SELECT COUNT(*) FROM dbo.Alert_implementation_query
                         WHERE alert_implementation_uid = 104 AND row_status_flag = 704);
  IF @expect = 0 BEGIN RAISERROR('Alert 104 has no active grid rows to clone.',16,1); END

  INSERT INTO dbo.Alert_implementation_query
        (alert_implementation_query_uid, alert_implementation_uid, column_id, operator_cd,
         column_value, date_created, date_last_modified, last_maintained_by,
         row_status_flag, column_value_description)
  SELECT NEXT VALUE FOR dbo.seq_alert_implementation_query OVER (ORDER BY q.alert_implementation_query_uid),
         @new, q.column_id, q.operator_cd,
         q.column_value, GETDATE(), GETDATE(), 'MGOLDYN', 704, q.column_value_description
  FROM   dbo.Alert_implementation_query q
  WHERE  q.alert_implementation_uid = 104 AND q.row_status_flag = 704;
  DECLARE @a int = @@ROWCOUNT;

  INSERT INTO dbo.Alert_implementation_query
        (alert_implementation_query_uid, alert_implementation_uid, column_id, operator_cd,
         column_value, date_created, date_last_modified, last_maintained_by,
         row_status_flag, column_value_description)
  VALUES(NEXT VALUE FOR dbo.seq_alert_implementation_query, @new, @tok, 1050,
         'Y', GETDATE(), GETDATE(), 'MGOLDYN', 704, 'Y');
  DECLARE @b int = @@ROWCOUNT;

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

  IF @a = @expect AND @b = 1
    BEGIN COMMIT; PRINT 'COMMITTED - ' + CAST(@a AS varchar(5)) + ' cloned + route(Y) on the new alert.'; END
  ELSE
    BEGIN ROLLBACK;
          PRINT 'ROLLED BACK - got ' + CAST(@a AS varchar(5)) + '/' + CAST(@b AS varchar(5))
              + ', expected ' + CAST(@expect AS varchar(5)) + '/1.'; END
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK;
  PRINT 'ROLLED BACK ON ERROR - ' + ERROR_MESSAGE();
END CATCH;
GO

/*------------------------------ VERIFY ------------------------------------
  The new alert should show (104's active row count + 1) rows; the extra one is
  route_pricing_only = Y. Grid rows are not yet in step with 104 for that token
  until 21-go-live adds the N row — expected.
---------------------------------------------------------------------------*/
SELECT alert_uid = q.alert_implementation_uid, tok = t.name,
       op = (SELECT TOP 1 code_description FROM dbo.code_p21 WHERE code_no = q.operator_cd),
       q.column_value
FROM   dbo.Alert_implementation_query q
LEFT JOIN dbo.token t ON t.token_uid = q.column_id
WHERE  q.alert_implementation_uid = 104
   OR  q.alert_implementation_uid = (SELECT alert_implementation_uid FROM dbo.alert_implementation
                                     WHERE alert_implementation_name = 'Low Margin Alert - Pricing Review (Std > Supplier)')
ORDER BY q.alert_implementation_uid, q.alert_implementation_query_uid;

SELECT seq_now  = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_implementation_query'),
       grid_max = (SELECT MAX(alert_implementation_query_uid) FROM dbo.Alert_implementation_query);
GO

/*=============================== ROLLBACK ===================================
  COMMENTED ON PURPOSE. Removes the new alert's grid rows only.
=============================================================================
USE P21;
GO
DELETE q FROM dbo.Alert_implementation_query q
WHERE q.alert_implementation_uid = (SELECT alert_implementation_uid FROM dbo.alert_implementation
                                    WHERE alert_implementation_name = 'Low Margin Alert - Pricing Review (Std > Supplier)');
PRINT 'new alert grid rows removed.';
GO
=============================================================================*/
