/*
  Chris Partlow (CPARTLOW) - back in Warehouse Manager but working the counter.
  Q: which portals does Branch Manager have that Warehouse Manager does not?
  Chain: portal_assignment (role_uid | user_id) -> portal.  See memory reference_p21_portal_assignment_role_chain.
  Run on PROD (read-only steps 1-3).  Step 4 is the INSERT - leave commented until reviewed.
*/
USE P21;
SET NOCOUNT ON;

/* 0. Confirm the role names/uids and Chris's current role (adjust LIKE if the names differ) */
SELECT r.role_uid, r.role, r.*
FROM   dbo.roles r
WHERE  r.role LIKE '%Branch Manager%' OR r.role LIKE '%Warehouse Manager%';

SELECT u.id, u.role_uid, u.delete_flag
FROM   dbo.users u
WHERE  u.id = 'CPARTLOW';

/* 1. THE ANSWER: portals on Branch Manager (active) that Warehouse Manager lacks.
      Also flags the ones Chris already has directly so they are not doubled up. */
DECLARE @bm int = (SELECT role_uid FROM dbo.roles WHERE role LIKE '%Branch Manager%'    AND delete_flag = 'N');
DECLARE @wm int = (SELECT role_uid FROM dbo.roles WHERE role LIKE '%Warehouse Manager%' AND delete_flag = 'N');

SELECT p.portal_uid,
       p.portal_name,
       already_direct_to_chris =
           CASE WHEN EXISTS (SELECT 1 FROM dbo.portal_assignment x
                             WHERE x.portal_uid = p.portal_uid AND x.user_id = 'CPARTLOW'
                               AND x.role_uid IS NULL AND x.row_status_flag = 704)
                THEN 'Y' ELSE 'N' END
FROM   dbo.portal_assignment bm
JOIN   dbo.portal p ON p.portal_uid = bm.portal_uid
WHERE  bm.role_uid = @bm
  AND  bm.row_status_flag = 704
  AND  NOT EXISTS (SELECT 1 FROM dbo.portal_assignment wm
                   WHERE wm.portal_uid = p.portal_uid
                     AND wm.role_uid   = @wm
                     AND wm.row_status_flag = 704)
ORDER BY p.portal_name;

/* 1b. SHOULD Chris get them?  For each candidate portal from step 1:
       - tabs_on_portal        what it contains (portal_element = the tab)
       - tabs_already_via_wm   tabs that ALSO sit on a portal Warehouse Manager already has
                               -> same function under a different portal name (likely duplicate)
       - roles_assigned / users_direct   how widely it is assigned (0-1 = candidate for unused)
       - tab_list              the tab names, to eyeball overlap and kb_/js_/ds_ names          */
;WITH cand AS (
    SELECT DISTINCT bm.portal_uid
    FROM   dbo.portal_assignment bm
    WHERE  bm.role_uid = @bm AND bm.row_status_flag = 704
      AND  NOT EXISTS (SELECT 1 FROM dbo.portal_assignment wm
                       WHERE wm.portal_uid = bm.portal_uid AND wm.role_uid = @wm AND wm.row_status_flag = 704)
), wm_elems AS (
    SELECT DISTINCT px.portal_element_uid
    FROM   dbo.portal_assignment wm
    JOIN   dbo.portal_x_portal_element px ON px.portal_uid = wm.portal_uid
    WHERE  wm.role_uid = @wm AND wm.row_status_flag = 704
)
SELECT p.portal_name,
       tabs_on_portal      = COUNT(DISTINCT px.portal_element_uid),
       tabs_already_via_wm = COUNT(DISTINCT CASE WHEN we.portal_element_uid IS NOT NULL THEN px.portal_element_uid END),
       roles_assigned      = (SELECT COUNT(*) FROM dbo.portal_assignment a
                              WHERE a.portal_uid = p.portal_uid AND a.role_uid IS NOT NULL AND a.row_status_flag = 704),
       users_direct        = (SELECT COUNT(*) FROM dbo.portal_assignment a
                              WHERE a.portal_uid = p.portal_uid AND a.role_uid IS NULL AND a.row_status_flag = 704),
       tab_list            = STRING_AGG(CONVERT(nvarchar(max), pe.portal_element_name), ', ')  -- confirm column name on first run
FROM   cand c
JOIN   dbo.portal p                    ON p.portal_uid = c.portal_uid
LEFT JOIN dbo.portal_x_portal_element px ON px.portal_uid = p.portal_uid
LEFT JOIN dbo.portal_element pe        ON pe.portal_element_uid = px.portal_element_uid
LEFT JOIN wm_elems we                  ON we.portal_element_uid = px.portal_element_uid
GROUP BY p.portal_uid, p.portal_name
ORDER BY tabs_already_via_wm DESC, roles_assigned, p.portal_name;

/* 2. Reverse check (informational): Warehouse Manager has, Branch Manager doesn't.
      These stay with Chris by role - nothing to do. */
SELECT p.portal_name
FROM   dbo.portal_assignment wm
JOIN   dbo.portal p ON p.portal_uid = wm.portal_uid
WHERE  wm.role_uid = @wm AND wm.row_status_flag = 704
  AND  NOT EXISTS (SELECT 1 FROM dbo.portal_assignment bm
                   WHERE bm.portal_uid = p.portal_uid AND bm.role_uid = @bm AND bm.row_status_flag = 704)
ORDER BY p.portal_name;

/* 3. Counter check BEFORE insert (read-only; never NEXT VALUE FOR to peek) */
SELECT seq_current = (SELECT CONVERT(bigint, current_value) FROM sys.sequences WHERE name = 'seq_portal_assignment'),
       max_uid     = (SELECT MAX(portal_assignment_uid) FROM dbo.portal_assignment);

/* 4. ADD to Chris as DIRECT user assignments (role stays Warehouse Manager).
      Uncomment after reviewing step 1.  Counter drawn inside the INSERT. */
/*
BEGIN TRAN;
INSERT dbo.portal_assignment
       (portal_assignment_uid, portal_uid, role_uid, user_id, row_status_flag, enabled_for_version_cd, refresh_timer)
SELECT NEXT VALUE FOR dbo.seq_portal_assignment, p.portal_uid, NULL, 'CPARTLOW', 704, 1423, 0
FROM   dbo.portal_assignment bm
JOIN   dbo.portal p ON p.portal_uid = bm.portal_uid
WHERE  bm.role_uid = @bm AND bm.row_status_flag = 704
  AND  NOT EXISTS (SELECT 1 FROM dbo.portal_assignment wm
                   WHERE wm.portal_uid = p.portal_uid AND wm.role_uid = @wm AND wm.row_status_flag = 704)
  AND  NOT EXISTS (SELECT 1 FROM dbo.portal_assignment x
                   WHERE x.portal_uid = p.portal_uid AND x.user_id = 'CPARTLOW' AND x.role_uid IS NULL);
PRINT CONCAT('Inserted: ', @@ROWCOUNT);
-- re-run step 3 here: current_value must be >= MAX(portal_assignment_uid)
-- COMMIT;   -- or ROLLBACK;
*/
