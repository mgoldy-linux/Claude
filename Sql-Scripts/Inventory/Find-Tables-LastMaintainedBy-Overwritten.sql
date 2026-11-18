-- =============================================================================
-- Find-Tables-LastMaintainedBy-Overwritten.sql        READ-ONLY (catalog queries only)
--
-- Question: on which tables does a value you UPDATE into last_maintained_by stick,
-- and on which does a trigger overwrite it with the login?
-- (Example: inv_mast_ud's trigger sets last_maintained_by = SYSTEM_USER on every
--  insert/update; inv_mast has no such trigger, so the value sticks.)
--
-- HOW IT DECIDES (heuristic - it reads trigger text, it does not run anything):
--   OVERWRITTEN  = an enabled INSERT/UPDATE trigger on the table mentions last_maintained_by
--                  AND stamps it from the login (SYSTEM_USER / SUSER_SNAME / SUSER_NAME /
--                  ORIGINAL_LOGIN / USER_NAME / CURRENT_USER).
--   REVIEW       = an enabled trigger mentions last_maintained_by but no login function is
--                  seen (could copy it from another column, or only read it for auditing).
--   EDITABLE     = no enabled trigger touches the column (and it is not a computed column).
--   Computed columns are listed as COMPUTED (not editable at all).
-- Confirm any table you care about with a BEGIN TRAN / UPDATE 'ZZTEST' / SELECT / ROLLBACK test.
--
-- Run it in the database you care about; trigger sets can differ between Prod and lower envs.
-- =============================================================================
SET NOCOUNT ON;

;WITH cols AS (
    SELECT t.object_id, SCHEMA_NAME(t.schema_id) AS schema_name, t.name AS table_name,
           c.is_computed
    FROM sys.tables t
    JOIN sys.columns c ON c.object_id = t.object_id AND c.name = 'last_maintained_by'
),
trg AS (
    SELECT tr.parent_id AS object_id, tr.name AS trigger_name, tr.is_disabled,
           CASE WHEN m.definition LIKE '%last_maintained_by%' THEN 1 ELSE 0 END AS mentions_col,
           -- assignment form only: "last_maintained_by = SYSTEM_USER" (whitespace stripped), so a
           -- trigger that merely mentions the column in a comment or a history INSERT is not flagged
           CASE WHEN n.def LIKE '%last_maintained_by=SYSTEM_USER%'    OR n.def LIKE '%last_maintained_by=SUSER_SNAME(%'
                  OR n.def LIKE '%last_maintained_by=SUSER_NAME(%'    OR n.def LIKE '%last_maintained_by=ORIGINAL_LOGIN(%'
                  OR n.def LIKE '%last_maintained_by=USER_NAME(%'     OR n.def LIKE '%last_maintained_by=CURRENT_USER%'
                  OR n.def LIKE '%last_maintained_by=CONVERT(%SUSER_%' OR n.def LIKE '%last_maintained_by=CAST(%SUSER_%'
                THEN 1 ELSE 0 END AS uses_login_fn
    FROM sys.triggers tr
    JOIN sys.sql_modules m ON m.object_id = tr.object_id
    CROSS APPLY (SELECT REPLACE(REPLACE(REPLACE(REPLACE(m.definition, ' ', ''), CHAR(9), ''), CHAR(13), ''), CHAR(10), '') AS def) n
    WHERE tr.parent_class = 1
      AND tr.is_instead_of_trigger IN (0, 1)
      AND (EXISTS (SELECT 1 FROM sys.trigger_events te WHERE te.object_id = tr.object_id
                   AND te.type_desc IN ('INSERT', 'UPDATE')))
)
SELECT c.schema_name, c.table_name,
       CASE WHEN c.is_computed = 1 THEN 'COMPUTED'
            WHEN SUM(CASE WHEN g.is_disabled = 0 AND g.mentions_col = 1 AND g.uses_login_fn = 1 THEN 1 ELSE 0 END) > 0 THEN 'OVERWRITTEN'
            WHEN SUM(CASE WHEN g.is_disabled = 0 AND g.mentions_col = 1 THEN 1 ELSE 0 END) > 0 THEN 'REVIEW'
            ELSE 'EDITABLE' END AS last_maintained_by_status,
       STUFF((SELECT ', ' + g2.trigger_name
              FROM trg g2
              WHERE g2.object_id = c.object_id AND g2.is_disabled = 0 AND g2.mentions_col = 1
              FOR XML PATH('')), 1, 2, '') AS triggers_touching_column
FROM cols c
LEFT JOIN trg g ON g.object_id = c.object_id
GROUP BY c.object_id, c.schema_name, c.table_name, c.is_computed
ORDER BY last_maintained_by_status DESC, c.table_name;
