-- Portal documentation: who has access to a portal element (READ-ONLY).
-- Run on Prod (P21). Set @dw to the portal element's DataWindow name.
-- Chain: portal_user_defined -> portal_element -> portal_x_portal_element -> portal -> portal_assignment (role or direct user)
--
-- One row per assignment:
--   Role rows : assigned_to = role name, live_users_in_role = users currently in that role (not deleted)
--   User rows : assigned_to = user id, user_role = that user's own role, user_deleted = Y/N,
--               covered_by_role = Y when the user's role is ALSO assigned to this portal (direct row is redundant)
DECLARE @dw varchar(100) = 'br_shp_open_xfer_ship_v10';

SELECT  p.portal_name,
        pe.portal_element_name,
        CASE WHEN pa.role_uid IS NOT NULL THEN 'Role' ELSE 'User' END AS assigned_level,
        COALESCE(r.[role], pa.user_id)                                AS assigned_to,
        pa.row_status_flag,                                           -- 704 active / 705 inactive
        -- role rows
        CASE WHEN pa.role_uid IS NOT NULL
             THEN (SELECT COUNT(*) FROM users ux
                   WHERE ux.role_uid = pa.role_uid AND ux.delete_flag = 'N') END AS live_users_in_role,
        -- direct user rows
        ur.[role]                                                     AS user_role,
        u.delete_flag                                                 AS user_deleted,
        CASE WHEN pa.role_uid IS NULL AND u.role_uid IS NOT NULL
             THEN CASE WHEN EXISTS (SELECT 1 FROM portal_assignment pa2
                                    WHERE pa2.portal_uid = pa.portal_uid
                                      AND pa2.role_uid   = u.role_uid
                                      AND pa2.row_status_flag = 704) THEN 'Y' ELSE 'N' END
        END                                                           AS covered_by_role
FROM    portal_user_defined pud
JOIN    portal_element pe            ON pe.portal_element_uid = pud.portal_element_uid
JOIN    portal_x_portal_element x    ON x.portal_element_uid  = pe.portal_element_uid
JOIN    portal p                     ON p.portal_uid          = x.portal_uid
LEFT JOIN portal_assignment pa       ON pa.portal_uid         = p.portal_uid
LEFT JOIN roles r                    ON r.role_uid            = pa.role_uid
LEFT JOIN users u                    ON u.id                  = pa.user_id AND pa.role_uid IS NULL
LEFT JOIN roles ur                   ON ur.role_uid           = u.role_uid
WHERE   pud.datawindow_name = @dw
ORDER BY p.portal_name, assigned_level, assigned_to;
