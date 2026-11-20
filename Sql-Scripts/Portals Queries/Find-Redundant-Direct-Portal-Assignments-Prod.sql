/* =============================================================================
   Active users with a DIRECT portal assignment that their ROLE already covers
   Instance : P21 PROD  (read-only -- no changes)
   Author   : mgoldyn
   Date     : 2026-11-19
   Purpose  : Find redundant direct (user-level) portal assignments: the user is
              active (not deleted), the direct assignment is active (704), and the
              user's own role (users.role_uid) is ALSO actively assigned to the
              same portal. Removing/inactivating the direct row loses no access.
   Caveat   : A direct row is only "redundant" while the user stays in that role.
              If the user changes roles, the direct row would then matter. Review
              before inactivating; use Inactive (705), never a hard DELETE (FK
              fk_portal_param_value_portal_assignment).
   Related  : Unassign-Portals-DeletedUsers-Prod-20261119.sql (deleted users)
   ============================================================================= */
USE P21;
SET NOCOUNT ON;

/* ---- 1. Detail: one row per redundant direct assignment ------------------- */
SELECT  u.id                    AS user_id,
        r.[role]                AS user_role,
        p.portal_name,
        pa.portal_assignment_uid AS direct_assignment_uid,
        pr.portal_assignment_uid AS role_assignment_uid
FROM    portal_assignment pa                                   -- direct (user-level) row
JOIN    users u              ON u.id = pa.user_id
JOIN    roles r              ON r.role_uid = u.role_uid
JOIN    portal p             ON p.portal_uid = pa.portal_uid
JOIN    portal_assignment pr ON pr.portal_uid = pa.portal_uid  -- same portal, via the user's role
                            AND pr.role_uid   = u.role_uid
                            AND pr.row_status_flag = 704
WHERE   pa.role_uid IS NULL
  AND   pa.row_status_flag = 704
  AND   u.delete_flag = 'N'
ORDER BY u.id, p.portal_name;

/* ---- 2. Summary: how many per user ---------------------------------------- */
SELECT  u.id AS user_id,
        r.[role] AS user_role,
        COUNT(*) AS redundant_direct_rows,
        (SELECT COUNT(*) FROM portal_assignment x
          WHERE x.user_id = u.id AND x.role_uid IS NULL AND x.row_status_flag = 704) AS total_active_direct_rows
FROM    portal_assignment pa
JOIN    users u              ON u.id = pa.user_id
JOIN    roles r              ON r.role_uid = u.role_uid
JOIN    portal_assignment pr ON pr.portal_uid = pa.portal_uid
                            AND pr.role_uid   = u.role_uid
                            AND pr.row_status_flag = 704
WHERE   pa.role_uid IS NULL
  AND   pa.row_status_flag = 704
  AND   u.delete_flag = 'N'
GROUP BY u.id, r.[role]
ORDER BY redundant_direct_rows DESC, u.id;
