-- SA 59579 - who has access to the two CSR open-order portals (READ-ONLY).
-- Run on Prod (P21) in SSMS; repeat on P21Play to compare. Nothing is changed.
--
-- Portals (as named in the ticket):
--   1. CSR Open Orders Team                                  (element csr_open_order_team, SA-48732)
--   2. CSR Open Back Order Required Due Dates - Non Sample   (element name/datawindow NOT in the repo - step 1 finds it)
--
-- Chain: portal_element -> portal_x_portal_element -> portal -> portal_assignment (role_uid or user_id)
-- Access is on the PORTAL, not the tab: anyone assigned the portal gets every tab on it.
-- row_status_flag: 704 = active, 705 = inactive (only 704 counts as access).

------------------------------------------------------------------------------------------------
-- STEP 1: find the elements + portals (send me this result; it gives the datawindow names/uids
--         I need to pull the .srd for portal 2 and to document both)
------------------------------------------------------------------------------------------------
SELECT  pe.portal_element_uid,
        pe.portal_element_name,
        pud.datawindow_name,
        p.portal_uid,
        p.portal_name
FROM    portal_element pe
LEFT JOIN portal_user_defined pud       ON pud.portal_element_uid = pe.portal_element_uid
LEFT JOIN portal_x_portal_element x     ON x.portal_element_uid   = pe.portal_element_uid
LEFT JOIN portal p                      ON p.portal_uid           = x.portal_uid
WHERE   pe.portal_element_name LIKE '%CSR%OPEN%'
   OR   p.portal_name          LIKE '%CSR%OPEN%'
   OR   pe.portal_element_name LIKE '%BACK%ORDER%REQ%'
   OR   p.portal_name          LIKE '%BACK%ORDER%REQ%'
   OR   pud.datawindow_name    LIKE '%csr%open%'
ORDER BY p.portal_name, pe.portal_element_name;

------------------------------------------------------------------------------------------------
-- STEP 2: set the two portal names exactly as STEP 1 shows them, then run the rest.
------------------------------------------------------------------------------------------------
DECLARE @portal1 varchar(100) = 'CSR OPEN ORDER TEAM';                  -- element 324, portal 220
DECLARE @portal3 varchar(100) = 'CSR OPEN BO REQ DUE DATES MINE';        -- element 17, portal 14 (Customer Service + CS Manager roles get THIS one)
DECLARE @portal2 varchar(100) = 'CSR OPEN BO REQ DUE DATES ALL';        -- element 16, portal 13 (non-sample; confirm this is the one in the ticket)

IF OBJECT_ID('tempdb..#ports') IS NOT NULL DROP TABLE #ports;
SELECT p.portal_uid, p.portal_name
INTO   #ports
FROM   portal p
WHERE  p.portal_name IN (@portal1, @portal2, @portal3);

IF (SELECT COUNT(*) FROM #ports) < 3
    PRINT 'WARNING: fewer than 3 portals matched - check @portal1 / @portal2 against STEP 1.';

-- RESULT A: every assignment, one row each (roles and direct users)
SELECT  pt.portal_name,
        CASE WHEN pa.role_uid IS NOT NULL THEN 'Role' ELSE 'User' END AS assigned_level,
        COALESCE(r.[role], pa.user_id)                                AS assigned_to,
        pa.row_status_flag,                                           -- 704 active / 705 inactive
        CASE WHEN pa.role_uid IS NOT NULL
             THEN (SELECT COUNT(*) FROM users ux
                   WHERE ux.role_uid = pa.role_uid AND ux.delete_flag = 'N') END AS live_users_in_role,
        ur.[role]                                                     AS user_role,
        u.delete_flag                                                 AS user_deleted,
        CASE WHEN pa.role_uid IS NULL AND u.role_uid IS NOT NULL
             THEN CASE WHEN EXISTS (SELECT 1 FROM portal_assignment pa2
                                    WHERE pa2.portal_uid = pa.portal_uid
                                      AND pa2.role_uid   = u.role_uid
                                      AND pa2.row_status_flag = 704) THEN 'Y' ELSE 'N' END
        END                                                           AS covered_by_role
FROM    #ports pt
JOIN    portal_assignment pa  ON pa.portal_uid = pt.portal_uid
LEFT JOIN roles r             ON r.role_uid    = pa.role_uid
LEFT JOIN users u             ON u.id          = pa.user_id AND pa.role_uid IS NULL
LEFT JOIN roles ur            ON ur.role_uid   = u.role_uid
ORDER BY pt.portal_name, assigned_level, assigned_to;

-- RESULT B: effective access - every ACTIVE user who can open each portal, and how they get it.
-- (use this as the UAT / "who do we tell" list; 'Role' = via their role, 'Direct' = own assignment)
SELECT  pt.portal_name,
        u.id            AS user_id,
        u.name          AS user_name,
        ur.[role]       AS user_role,
        MAX(CASE WHEN pa.role_uid IS NOT NULL THEN 1 ELSE 0 END) AS via_role,
        MAX(CASE WHEN pa.role_uid IS NULL     THEN 1 ELSE 0 END) AS via_direct
FROM    #ports pt
JOIN    portal_assignment pa  ON pa.portal_uid = pt.portal_uid AND pa.row_status_flag = 704
JOIN    users u               ON u.delete_flag = 'N'
                             AND ( (pa.role_uid IS NOT NULL AND u.role_uid = pa.role_uid)
                                OR (pa.role_uid IS NULL     AND u.id       = pa.user_id) )
LEFT JOIN roles ur            ON ur.role_uid   = u.role_uid
GROUP BY pt.portal_name, u.id, u.name, ur.[role]
ORDER BY pt.portal_name, ur.[role], u.id;

-- RESULT C: head-count per portal
SELECT  pt.portal_name,
        COUNT(DISTINCT CASE WHEN pa.role_uid IS NOT NULL THEN pa.role_uid END) AS roles_assigned,
        COUNT(DISTINCT CASE WHEN pa.role_uid IS NULL     THEN pa.user_id END)  AS direct_users_assigned
FROM    #ports pt
LEFT JOIN portal_assignment pa ON pa.portal_uid = pt.portal_uid AND pa.row_status_flag = 704
GROUP BY pt.portal_name;

DROP TABLE #ports;

