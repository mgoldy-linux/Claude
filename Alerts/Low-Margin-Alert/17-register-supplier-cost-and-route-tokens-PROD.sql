/*==============================================================================
  17 — Register the three Evan-item-#3 tokens — PROD
  Target : P21 (Production).  Play twins: 17-register-supplier-cost-tokens-PLAY.sql
           (747, 748) and the token batch inside 18-add-route-pricing-only-PLAY.sql (749).
  Author : Mark Goldyn / Claude          Date: 2026-10-28

  *** THIS FILE RUNS AS-IS. DO NOT UNCOMMENT ANYTHING. ***
  Commits only if it inserts exactly 3 token rows and 3 link rows, and only if
  both sequences are already aligned with their tables (it aborts otherwise).

  DEPENDS ON 16-18-add-supplier-cost-and-route-pricing-PROD.sql (columns first).

  TOKENS (values mirrored from Play, which mirrored the closest existing tokens)
    unit_supplier_cost              data_type_cd 853 decimal, available_areas  4  (body)
    std_cost_exceeds_supplier_cost  data_type_cd 851 char,    available_areas 32  (filter)
    route_pricing_only              data_type_cd 851 char,    available_areas 32  (filter)
  Registering matters: Alert Maintenance regenerates the where_clause from the
  Filter grid on save (trap 10) and the grid only knows REGISTERED tokens.

  ALERT TYPE: read from Prod alert 104, not assumed (Play = 12).

  UID ALLOCATION (sequence-backed; drawn with NEXT VALUE FOR inside the INSERT,
  so no realignment needed). Prod, exported 2026-10-28: seq_token = 746 = MAX(token_uid)
  -> new tokens get 747, 748, 749 (same as Play). seq_alert_type_x_token = 1644.
  token.name is NOT unique in this schema, so the guard checks "not already
  registered AND linked to the alert type", not the bare name.

  ROLLBACK at the bottom, commented on purpose.
==============================================================================*/
USE P21;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

PRINT '=============== BEFORE (counter check - read only) ===============';
SELECT seq_token_now = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_token'),
       token_max     = (SELECT MAX(token_uid) FROM dbo.token),
       seq_axt_now   = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_type_x_token'),
       axt_max       = (SELECT MAX(alert_type_x_token_uid) FROM dbo.alert_type_x_token);

SELECT t.token_uid, t.name, t.data_type_cd, t.available_areas
FROM   dbo.token t
WHERE  t.name IN ('unit_supplier_cost','std_cost_exceeds_supplier_cost','route_pricing_only');
GO

/*------------------------------- APPLY ------------------------------------*/
BEGIN TRY
  BEGIN TRAN;

  -- counter guard: abort unless each sequence has already reached its table's max
  IF (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_token')
       < (SELECT MAX(token_uid) FROM dbo.token)
     OR (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_type_x_token')
       < (SELECT MAX(alert_type_x_token_uid) FROM dbo.alert_type_x_token)
    BEGIN RAISERROR('A sequence is behind its table - fix the counter (p21_set_counter) first.',16,1); END

  DECLARE @type_uid int = (SELECT alert_type_uid FROM dbo.alert_implementation
                           WHERE alert_implementation_uid = 104);
  IF @type_uid IS NULL
    BEGIN RAISERROR('Could not resolve alert_type_uid from alert 104.',16,1); END

  DECLARE @new TABLE (token_uid int, name varchar(128));

  -- 1. the three token rows, in a fixed order so the uids come out 747, 748, 749
  INSERT INTO dbo.token
        (token_uid, name, description, date_created, date_last_modified,
         last_maintained_by, data_type_cd, available_areas)
  OUTPUT inserted.token_uid, inserted.name INTO @new
  SELECT NEXT VALUE FOR dbo.seq_token OVER (ORDER BY v.ord), v.name, v.descr,
         GETDATE(), GETDATE(), 'MGOLDYN', v.dtype, v.areas
  FROM  (VALUES
           (1, 'unit_supplier_cost',             'Supplier Cost',                  853,  4),
           (2, 'std_cost_exceeds_supplier_cost', 'Std Cost Exceeds Supplier Cost', 851, 32),
           (3, 'route_pricing_only',             'Route To Pricing Only',          851, 32)
        ) AS v(ord, name, descr, dtype, areas)
  WHERE NOT EXISTS (
          SELECT 1 FROM dbo.token t
          JOIN dbo.alert_type_x_token x ON x.token_uid = t.token_uid AND x.alert_type_uid = @type_uid
          WHERE t.name = v.name);

  DECLARE @a int = @@ROWCOUNT;

  -- 2. link each to the OE alert type
  INSERT INTO dbo.alert_type_x_token
        (alert_type_x_token_uid, alert_type_uid, token_uid,
         date_created, date_last_modified, last_maintained_by)
  SELECT NEXT VALUE FOR dbo.seq_alert_type_x_token OVER (ORDER BY n.token_uid), @type_uid, n.token_uid,
         GETDATE(), GETDATE(), 'MGOLDYN'
  FROM   @new n;

  DECLARE @b int = @@ROWCOUNT;
  PRINT 'tokens inserted: ' + CAST(@a AS varchar(10)) + ' / links inserted: ' + CAST(@b AS varchar(10));

  IF @a = 3 AND @b = 3
    BEGIN COMMIT; PRINT 'COMMITTED - 3 tokens + 3 type links.'; END
  ELSE
    BEGIN ROLLBACK;
          PRINT 'ROLLED BACK - expected 3 and 3. If 0/0, already registered.'; END
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK;
  PRINT 'ROLLED BACK ON ERROR - ' + ERROR_MESSAGE();
END CATCH;
GO

/*------------------------------ VERIFY ------------------------------------*/
PRINT '=============== AFTER ===============';
SELECT t.token_uid, t.name, t.description, t.data_type_cd, t.available_areas,
       linked_to_alert_type = CASE WHEN EXISTS (SELECT 1 FROM dbo.alert_type_x_token x
                                                WHERE x.token_uid = t.token_uid
                                                  AND x.alert_type_uid = (SELECT alert_type_uid FROM dbo.alert_implementation
                                                                          WHERE alert_implementation_uid = 104))
                                   THEN 'YES' ELSE 'no' END
FROM   dbo.token t
WHERE  t.name IN ('unit_supplier_cost','std_cost_exceeds_supplier_cost','route_pricing_only')
ORDER BY t.token_uid;

SELECT seq_token_now = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_token'),
       token_max     = (SELECT MAX(token_uid) FROM dbo.token),
       seq_axt_now   = (SELECT CAST(current_value AS bigint) FROM sys.sequences WHERE name = 'seq_alert_type_x_token'),
       axt_max       = (SELECT MAX(alert_type_x_token_uid) FROM dbo.alert_type_x_token);
GO
PRINT 'Expected: 3 tokens (747-749), all linked = YES, each sequence = its table max.';
GO

/*=============================== ROLLBACK ===================================
  COMMENTED ON PURPOSE. Only if NO alert where_clause or grid row uses them yet.
=============================================================================
USE P21;
GO
DELETE x FROM dbo.alert_type_x_token x
JOIN dbo.token t ON t.token_uid = x.token_uid
WHERE t.name IN ('unit_supplier_cost','std_cost_exceeds_supplier_cost','route_pricing_only');
DELETE FROM dbo.token
WHERE name IN ('unit_supplier_cost','std_cost_exceeds_supplier_cost','route_pricing_only');
PRINT 'tokens and links removed.';
GO
=============================================================================*/
