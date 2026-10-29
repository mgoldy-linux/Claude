-- READ-ONLY. Run in SSMS against the environment you want to check (Prod = P21).
-- Finds alert Filter rows that the Alert Maintenance client cannot resolve (error 7064
-- "of_getalertimplementationwhereclause"): the client only knows tokens with the filter bit (32)
-- set in token.available_areas, i.e. ((available_areas / 32) % 2) > 0, registered to the alert's type.
-- Found 2026-10-29: token 126 (job_name) had available_areas 27 (no bit 32) in P21Play.
-- Nothing here changes data. The fix (separate, needs approval) is shown at the bottom, commented out.

-- Q1  Token 126 itself. Expect available_areas 59 / has_filter_bit = 1 once fixed (27 = broken).
SELECT t.token_uid, t.name, t.description, t.available_areas,
       has_filter_bit = (t.available_areas / 32) % 2,
       on_alert_type_12 = CASE WHEN EXISTS (SELECT 1 FROM dbo.alert_type_x_token x
                                            WHERE x.token_uid = t.token_uid AND x.alert_type_uid = 12) THEN 'Y' ELSE 'N' END
FROM   dbo.token t
WHERE  t.token_uid = 126;

-- Q2  Every ACTIVE-row filter entry on any alert whose token the client cannot resolve.
--     0 rows = no alert has this problem. Any row = that alert will throw 7064 when opened/saved.
SELECT ai.alert_implementation_uid, ai.alert_implementation_name, ai.row_status_flag AS alert_status,
       q.column_id, t.name AS token_name, t.available_areas, q.column_value
FROM   dbo.Alert_implementation_query q
JOIN   dbo.alert_implementation ai ON ai.alert_implementation_uid = q.alert_implementation_uid
LEFT JOIN dbo.token t ON t.token_uid = q.column_id
WHERE  q.row_status_flag = 704
  AND  NOT EXISTS (SELECT 1
                   FROM   dbo.alert_type_x_token x
                   JOIN   dbo.token tk ON tk.token_uid = x.token_uid
                   WHERE  x.alert_type_uid = ai.alert_type_uid
                     AND  x.token_uid      = q.column_id
                     AND  ((tk.available_areas / 32) % 2) > 0)
ORDER  BY ai.alert_implementation_uid, q.column_id;

-- Q3  Which Low Margin alerts carry a job_name (126) filter row (expect 104-108 on Prod).
SELECT ai.alert_implementation_uid, ai.alert_implementation_name, ai.row_status_flag, q.column_value
FROM   dbo.Alert_implementation_query q
JOIN   dbo.alert_implementation ai ON ai.alert_implementation_uid = q.alert_implementation_uid
WHERE  q.column_id = 126 AND q.row_status_flag = 704
ORDER  BY ai.alert_implementation_uid;

/* ---- FIX (do NOT run without Mark's approval; Play was fixed this way on 2026-10-29) ----
UPDATE dbo.token
SET    available_areas = available_areas | 32, date_last_modified = GETDATE(), last_maintained_by = 'MGOLDYN'
WHERE  token_uid = 126 AND ((available_areas / 32) % 2) = 0;
-- then re-run Q1 and Q2; reopen Alert Maintenance (the client reads the token list when the window opens).
*/
