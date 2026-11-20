/* =============================================================================
   Direct (user-level) portal assignments, with DataWindow names, for comparison
   against the XE usage capture (XE-Portal-Usage-Detail.xlsx)
   Instance : P21 PROD  (read-only -- no changes)
   Author   : mgoldyn
   Date     : 2026-11-19
   Purpose  : One row per ACTIVE user x portal x element where the portal is
              assigned directly to the user (role_uid IS NULL, status 704).
              Export to Excel, then compare to the usage capture:
                 usage key  = nt_user  'AHI\' + user_id   (case-insensitive)
                              statement 'udp_' + datawindow_name
              A user "used" a portal if ANY of its elements appears for them.
   Notes    : - xe_statement is built as 'udp_' + datawindow_name. Standard (non
                user-defined) elements have no datawindow here and show NULL --
                they log as d_dw_portal_* and cannot be matched by this key.
              - The XE capture covers 2026-05-12 onward only; "no usage" means
                none in that window, not never.
              - covered_by_role = Y means the user's role already gives this
                portal (see Find-Redundant-Direct-Portal-Assignments-Prod.sql).
              - Remove in User Maintenance > Portal View as Inactive (705), never
                Delete (FK fk_portal_param_value_portal_assignment).
   ============================================================================= */
USE P21;
SET NOCOUNT ON;

SELECT  u.id                                  AS user_id,
        'AHI\' + u.id                         AS nt_user_key,
        r.[role]                              AS user_role,
        p.portal_name,
        pe.portal_element_name,
        pud.datawindow_name,
        'udp_' + pud.datawindow_name          AS xe_statement,
        pa.portal_assignment_uid,
        CASE WHEN EXISTS (SELECT 1 FROM portal_assignment pr
                          WHERE pr.portal_uid = pa.portal_uid
                            AND pr.role_uid   = u.role_uid
                            AND pr.row_status_flag = 704) THEN 'Y' ELSE 'N' END AS covered_by_role
FROM    portal_assignment pa
JOIN    users u                    ON u.id = pa.user_id
LEFT JOIN roles r                  ON r.role_uid = u.role_uid
JOIN    portal p                   ON p.portal_uid = pa.portal_uid
JOIN    portal_x_portal_element x  ON x.portal_uid = p.portal_uid
JOIN    portal_element pe          ON pe.portal_element_uid = x.portal_element_uid
LEFT JOIN portal_user_defined pud  ON pud.portal_element_uid = pe.portal_element_uid
WHERE   pa.role_uid IS NULL
  AND   pa.row_status_flag = 704
  AND   u.delete_flag = 'N'
ORDER BY u.id, p.portal_name, pe.portal_element_name;
