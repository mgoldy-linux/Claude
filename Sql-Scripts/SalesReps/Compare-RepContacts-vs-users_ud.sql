-- =============================================================================
-- Compare sales-rep CONTACTS (contacts.id = rep id) with LOGINS (users_ud.salesrep_id)   -- READ ONLY
-- SA 55980 / ORO_INT09. Run in P21Play (the Oro Dev/Sandbox source), then again in the data warehouse
-- (asdwdb01 / P21 = last night's Prod) and compare what differs. Changes nothing.
--
-- The Oro file is: rep ids in asi_table_customer_comclass_salesrep (active = 704) -> every login with that id in
-- users_ud.salesrep_id. So the file is only as good as users_ud.salesrep_id. This lists where that field looks wrong.
-- Play delete flags are STALE (mass-set after each refresh) - read delete_flag as information, not truth.
-- Section 4 is a HEURISTIC (login = first initial + last name, from the contact); a mismatch is a lead, not proof.
-- =============================================================================
SET NOCOUNT ON
PRINT 'Database: ' + DB_NAME()

IF OBJECT_ID('tempdb..#ud') IS NOT NULL DROP TABLE #ud
SELECT ud.id AS login_id, ud.salesrep_id, u.delete_flag,
       c.first_name AS rep_first, c.last_name AS rep_last,
       no_contact = CASE WHEN c.id IS NULL THEN 1 ELSE 0 END,
       is_house   = CASE WHEN c.last_name LIKE 'House%' OR c.last_name = 'Rep' OR c.first_name LIKE '( Unassigned%' THEN 1 ELSE 0 END,
       in_active_assignments = CASE WHEN EXISTS (SELECT 1 FROM dbo.asi_table_customer_comclass_salesrep a
                                                 WHERE a.salesrep_id = ud.salesrep_id AND a.row_status_flag = 704) THEN 1 ELSE 0 END,
       expected_login = LOWER(LEFT(c.first_name, 1) + REPLACE(c.last_name, ' ', ''))
INTO #ud
FROM dbo.users_ud AS ud
JOIN dbo.users    AS u ON u.id = ud.id
LEFT JOIN dbo.contacts AS c ON c.id = ud.salesrep_id
WHERE ISNULL(ud.salesrep_id, '') <> ''

PRINT '--- 0. Summary ---'
SELECT logins_with_a_rep_id    = COUNT(*),
       distinct_rep_ids        = COUNT(DISTINCT salesrep_id),
       rep_ids_on_2plus_logins = (SELECT COUNT(*) FROM (SELECT salesrep_id FROM #ud GROUP BY salesrep_id HAVING COUNT(*) > 1) x),
       logins_on_house_ids     = SUM(is_house),
       logins_rep_id_no_contact = SUM(no_contact)
FROM #ud

PRINT '--- 1. Rep ids carried by MORE THAN ONE login (both are exported; look for misspelled duplicates and ex-employees) ---'
SELECT s.salesrep_id,
       rep_name = ISNULL(s.rep_first, '') + ' ' + ISNULL(s.rep_last, ''),
       s.login_id, s.delete_flag, s.expected_login,
       login_matches_name = CASE WHEN LOWER(s.login_id) = s.expected_login THEN 'yes' ELSE 'NO' END,
       s.in_active_assignments
FROM #ud AS s
WHERE s.salesrep_id IN (SELECT salesrep_id FROM #ud GROUP BY salesrep_id HAVING COUNT(*) > 1)
ORDER BY s.salesrep_id, s.login_id

PRINT '--- 2. Logins whose rep id is a HOUSE / placeholder contact (they should have no rep id; the proc now ignores these ids) ---'
SELECT login_id, salesrep_id, rep_name = ISNULL(rep_first, '') + ' ' + ISNULL(rep_last, ''), delete_flag, in_active_assignments
FROM #ud WHERE is_house = 1
ORDER BY salesrep_id, login_id

PRINT '--- 3. Logins whose rep id has NO contact row at all ---'
SELECT login_id, salesrep_id, delete_flag, in_active_assignments
FROM #ud WHERE no_contact = 1
ORDER BY salesrep_id, login_id

PRINT '--- 4. Login name does not look like the rep contact (heuristic; only rep ids that are in active assignments) ---'
SELECT login_id, salesrep_id, rep_name = rep_first + ' ' + rep_last, expected_login, delete_flag
FROM #ud
WHERE no_contact = 0 AND is_house = 0 AND in_active_assignments = 1
  AND LOWER(login_id) <> expected_login
ORDER BY salesrep_id, login_id

PRINT '--- 5. Rep ids in active assignments with NO login at all (customers keep the rep in P21 but Oro gets nothing; house ids left out) ---'
SELECT a.salesrep_id,
       rep_name  = ISNULL(c.first_name, '') + ' ' + ISNULL(c.last_name, ''),
       customers = COUNT(DISTINCT a.customer_id)
FROM dbo.asi_table_customer_comclass_salesrep AS a
LEFT JOIN dbo.contacts AS c ON c.id = a.salesrep_id
WHERE a.row_status_flag = 704 AND a.salesrep_id <> ''
  AND NOT EXISTS (SELECT 1 FROM #ud AS d WHERE d.salesrep_id = a.salesrep_id)
  AND NOT (c.last_name LIKE 'House%' OR c.last_name = 'Rep' OR c.first_name LIKE '( Unassigned%')
GROUP BY a.salesrep_id, c.first_name, c.last_name
ORDER BY customers DESC

DROP TABLE #ud
