-- READ-ONLY. Checks the P21 USER counter (seq_USER, feeds pc_user_def) against the real MAX(user_skey).
-- Run in the database you just refreshed/inserted into (change the USE line). Safe on any env.
-- Never use NEXT VALUE FOR to peek -- it consumes a value. sys.sequences.current_value does not.
-- If DRIFT: EXEC p21_set_counter @counter_id = 'USER', @counter_num = <real_max>, @expert_mode = 1
--   (expert mode needed because the counter row for 'USER' has blank table_name/column_name).
-- Alert tables: use Sql-Scripts\Alerts\Check-Alert-Table-Counters-Prod-ReadOnly.sql (read-only) --
--   NOT the Check-Fix-...-Play.sql script, which also changes counters.

USE [P21Play];
GO

SELECT DB_NAME()                          AS database_name,
       s.name                             AS sequence_name,
       CAST(s.current_value AS BIGINT)    AS seq_current_value,
       m.real_max_user_skey,
       CASE WHEN CAST(s.current_value AS BIGINT) < m.real_max_user_skey
            THEN 'DRIFT - sequence is behind the data'
            ELSE 'OK' END                 AS result
FROM sys.sequences s
CROSS JOIN (SELECT MAX(user_skey) AS real_max_user_skey FROM dbo.pc_user_def) m
WHERE s.name = 'seq_USER';
GO
