/*
  Populate users_ud.rsm_terr (Regional Sales Manager Territory) for the Zilliant customer view.
  Source of the values: territory.territory_desc, which ends in the manager surname
  (e.g. 'Mountain - Cartwright' -> the one live user named Cartwright). Used ONCE to fill the field;
  after that rsm_terr is maintained on the User Maintenance screen.

  Steps:  1) PREVIEW (read-only, safe anywhere)  2) UPDATE (Dev first, never the DW - it is wiped nightly)
          3) CHECK (read-only, rerun any time)
  Match = last word of the user name (so 'Ashley' does not hit Ashley Campbell); AbeLinc SR-14..17 excluded.
  Territories with no name in the description (SR09 House, SR11 ShagTools, SR12 National, SR-14..17) are skipped.
  LIVE USER: delete_flag = 'N', OR (lower envs, where a refresh leaves delete_flag stale at 'Y') the user has no
  '** LEFT' marker in the name AND their users_ud.salesrep_id is in asi_table_customer_comclass_salesrep (704).
  Caveat: ~51 departed users still own comclass rows - the LEFT-marker test is what keeps them out.
  Rollback: UPDATE dbo.users_ud SET rsm_terr = NULL WHERE rsm_terr IS NOT NULL;
*/

-- 1) PREVIEW: what each territory would map to. Expect exactly one user (match_cnt = 1) per row.
;WITH terr AS (
    SELECT t.territory_id, t.territory_desc,
           LTRIM(RTRIM(SUBSTRING(t.territory_desc, CHARINDEX(' - ', t.territory_desc) + 3, 100))) AS surname
    FROM dbo.territory t
    WHERE t.row_status_flag = 704 AND t.territory_id LIKE 'SR[0-9]%'
      AND CHARINDEX(' - ', t.territory_desc) > 0
)
SELECT te.territory_id, te.territory_desc, te.surname,
       COUNT(u.id) OVER (PARTITION BY te.territory_id) AS match_cnt,
       u.id AS user_id, u.name AS user_name, ud.rsm_terr AS current_rsm_terr
FROM terr te
LEFT JOIN dbo.users u ON (u.delete_flag = 'N'
           OR (u.name NOT LIKE '%LEFT%'
               AND EXISTS (SELECT 1 FROM dbo.users_ud x JOIN dbo.asi_table_customer_comclass_salesrep s
                           ON s.salesrep_id = x.salesrep_id AND s.row_status_flag = 704 WHERE x.id = u.id))) AND u.name LIKE '% ' + te.surname
LEFT JOIN dbo.users_ud ud ON ud.id = u.id
ORDER BY te.territory_id;

/*
-- 2) UPDATE (Dev only; run the preview first and confirm match_cnt = 1 everywhere). Not executed.
;WITH terr AS (
    SELECT t.territory_id,
           LTRIM(RTRIM(SUBSTRING(t.territory_desc, CHARINDEX(' - ', t.territory_desc) + 3, 100))) AS surname
    FROM dbo.territory t
    WHERE t.row_status_flag = 704 AND t.territory_id LIKE 'SR[0-9]%' AND CHARINDEX(' - ', t.territory_desc) > 0
), pick AS (
    SELECT te.territory_id, u.id
    FROM terr te
    JOIN dbo.users u ON (u.delete_flag = 'N'
           OR (u.name NOT LIKE '%LEFT%'
               AND EXISTS (SELECT 1 FROM dbo.users_ud x JOIN dbo.asi_table_customer_comclass_salesrep s
                           ON s.salesrep_id = x.salesrep_id AND s.row_status_flag = 704 WHERE x.id = u.id))) AND u.name LIKE '% ' + te.surname
    WHERE (SELECT COUNT(*) FROM dbo.users u2 WHERE (u2.delete_flag = 'N' OR (u2.name NOT LIKE '%LEFT%' AND EXISTS (SELECT 1 FROM dbo.users_ud x JOIN dbo.asi_table_customer_comclass_salesrep s ON s.salesrep_id = x.salesrep_id AND s.row_status_flag = 704 WHERE x.id = u2.id))) AND u2.name LIKE '% ' + te.surname) = 1
)
UPDATE ud SET rsm_terr = p.territory_id
FROM dbo.users_ud ud JOIN pick p ON p.id = ud.id;
*/

-- 2b) LOWER ENVS ONLY (Dev, BRR, ...): Jeff Eichler has no comclass rows and delete_flag is stale there, so
--     step 2 skips SR13. Run this after step 2 - and again after EVERY refresh (listed in
--     Docs\P21-Lower-Env-Post-Refresh-Rebuild-List.txt, section A.11). Not needed on Prod.
--UPDATE dbo.users_ud SET rsm_terr = 'SR13' WHERE id = 'JEICHLER';

-- 3) CHECK: after the fill (and any time later), every regional territory should show OK.
--    Flags: no rsm_terr user, more than one, the user's name does not match the territory description,
--    or the rsm_terr holder is not a LIVE user (delete_flag 'Y' and no comclass rows / LEFT marker) - the
--    view would skip them. NOT LIVE is expected for Eichler (SR13) on lower envs only.
SELECT t.territory_id, t.territory_desc,
       COUNT(h.id) AS rsm_cnt, MIN(h.name) AS rsm_name,
       CASE WHEN COUNT(h.id) = 0 THEN 'NO RSM'
            WHEN COUNT(h.id) > 1 THEN 'MORE THAN ONE'
            WHEN t.territory_desc LIKE '% - %'
             AND t.territory_desc NOT LIKE '%' + SUBSTRING(MIN(h.name), CHARINDEX(' ', MIN(h.name)) + 1, 100) + '%' THEN 'NAME MISMATCH'
            WHEN MAX(h.is_live) = 0 THEN 'NOT LIVE'
            ELSE 'OK' END AS status
FROM dbo.territory t
LEFT JOIN (
    SELECT ud.rsm_terr, u.id, u.name,
           CASE WHEN u.delete_flag = 'N'
                  OR (u.name NOT LIKE '%LEFT%'
                      AND EXISTS (SELECT 1 FROM dbo.asi_table_customer_comclass_salesrep s
                                  WHERE s.salesrep_id = ud.salesrep_id AND s.row_status_flag = 704))
                THEN 1 ELSE 0 END AS is_live
    FROM dbo.users_ud ud
    JOIN dbo.users u ON u.id = ud.id
    WHERE ud.rsm_terr IS NOT NULL
) h ON h.rsm_terr = t.territory_id
WHERE t.row_status_flag = 704 AND t.territory_id LIKE 'SR[0-9]%'
GROUP BY t.territory_id, t.territory_desc
ORDER BY t.territory_id;
