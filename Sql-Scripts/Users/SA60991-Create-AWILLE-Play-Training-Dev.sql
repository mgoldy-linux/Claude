-- SA 60991 - Create Anna Wille (AWILLE) in P21Play, P21Training and P21Dev
-- Requested by Efrain Reyes (her manager). She exists in Prod only; she is in NONE of the three lower DBs.
--
-- Prod record (DW, 12/7): AWILLE | Anna Wille | awille@allsurfaces.com | role ALL (role_uid 1) | branch 100
--                         job title "Master Data Specialist" | power_bi_user Y | no sales rep id
-- Source (copy-from) user: DNGUYEN (Product Data Specialist, same team). Exists in all 3 DBs.
--   Checked against Prod: every users flag identical to AWILLE except users_uid; 38 app-security rows
--   and 7 portals each. power_bi_user is passed as 'Y' so Anna matches her Prod value (DNGUYEN is N).
--
-- HOW TO RUN: connect to P21Dev.allsurfaces.com and run one section at a time (each starts with USE).
--   Each section: (1) BEFORE check + counter check, (2) EXEC, (3) AFTER check + counter check.
--   asi_proc_copy_p21_user runs its own transaction. It returns -11 and changes nothing if AWILLE already exists.
-- Counter rule: seq_USER must be >= MAX(pc_user_def.user_skey) before AND after (after = before + 1).
--   Read-only check, never NEXT VALUE FOR. If it is behind, STOP and fix with p21_set_counter (expert mode, USER).
--
-- The new user has no password. Anna signs in with her normal credentials (same as Prod); nothing to set here.

----------------------------------------------------------------------------------------------------
-- 1) P21Play
----------------------------------------------------------------------------------------------------
USE P21Play;
GO
-- BEFORE: AWILLE should be 0 rows, DNGUYEN 1 row
SELECT DB_NAME() AS db, id, name, role_uid, default_branch, delete_flag FROM users WHERE id IN ('AWILLE','DNGUYEN');
SELECT DB_NAME() AS db, s.name AS seq, CAST(s.current_value AS bigint) AS seq_current,
       (SELECT MAX(user_skey) FROM pc_user_def) AS max_user_skey
FROM sys.sequences s WHERE s.name = 'seq_USER';
GO
EXEC asi_proc_copy_p21_user 'DNGUYEN','AWILLE','Anna','Wille','awille@allsurfaces.com',100,'100','','SA 60991 Reports To: Efrain Reyes','Master Data Specialist','N','Y','N';
GO
-- AFTER: AWILLE 1 row; seq_current = max_user_skey (up by 1)
SELECT DB_NAME() AS db, u.id, u.name, u.email_address, u.role_uid, u.default_branch, u.default_location_id, u.delete_flag,
       ud.job_title, ud.power_bi_user,
       (SELECT COUNT(*) FROM users_x_application_security WHERE users_id = u.id) AS app_sec_rows,
       (SELECT COUNT(*) FROM portal_assignment WHERE [user_id] = u.id AND row_status_flag = 704) AS portals,
       (SELECT COUNT(*) FROM users_x_company WHERE [user_id] = u.id) AS company_rows
FROM users u LEFT JOIN users_ud ud ON ud.id = u.id WHERE u.id = 'AWILLE';
SELECT DB_NAME() AS db, s.name AS seq, CAST(s.current_value AS bigint) AS seq_current,
       (SELECT MAX(user_skey) FROM pc_user_def) AS max_user_skey
FROM sys.sequences s WHERE s.name = 'seq_USER';
GO

----------------------------------------------------------------------------------------------------
-- 2) P21Training
----------------------------------------------------------------------------------------------------
USE P21Training;
GO
SELECT DB_NAME() AS db, id, name, role_uid, default_branch, delete_flag FROM users WHERE id IN ('AWILLE','DNGUYEN');
SELECT DB_NAME() AS db, s.name AS seq, CAST(s.current_value AS bigint) AS seq_current,
       (SELECT MAX(user_skey) FROM pc_user_def) AS max_user_skey
FROM sys.sequences s WHERE s.name = 'seq_USER';
GO
EXEC asi_proc_copy_p21_user 'DNGUYEN','AWILLE','Anna','Wille','awille@allsurfaces.com',100,'100','','SA 60991 Reports To: Efrain Reyes','Master Data Specialist','N','Y','N';
GO
SELECT DB_NAME() AS db, u.id, u.name, u.email_address, u.role_uid, u.default_branch, u.default_location_id, u.delete_flag,
       ud.job_title, ud.power_bi_user,
       (SELECT COUNT(*) FROM users_x_application_security WHERE users_id = u.id) AS app_sec_rows,
       (SELECT COUNT(*) FROM portal_assignment WHERE [user_id] = u.id AND row_status_flag = 704) AS portals,
       (SELECT COUNT(*) FROM users_x_company WHERE [user_id] = u.id) AS company_rows
FROM users u LEFT JOIN users_ud ud ON ud.id = u.id WHERE u.id = 'AWILLE';
SELECT DB_NAME() AS db, s.name AS seq, CAST(s.current_value AS bigint) AS seq_current,
       (SELECT MAX(user_skey) FROM pc_user_def) AS max_user_skey
FROM sys.sequences s WHERE s.name = 'seq_USER';
GO

----------------------------------------------------------------------------------------------------
-- 3) P21Dev
----------------------------------------------------------------------------------------------------
USE P21Dev;
GO
SELECT DB_NAME() AS db, id, name, role_uid, default_branch, delete_flag FROM users WHERE id IN ('AWILLE','DNGUYEN');
SELECT DB_NAME() AS db, s.name AS seq, CAST(s.current_value AS bigint) AS seq_current,
       (SELECT MAX(user_skey) FROM pc_user_def) AS max_user_skey
FROM sys.sequences s WHERE s.name = 'seq_USER';
GO
EXEC asi_proc_copy_p21_user 'DNGUYEN','AWILLE','Anna','Wille','awille@allsurfaces.com',100,'100','','SA 60991 Reports To: Efrain Reyes','Master Data Specialist','N','Y','N';
GO
SELECT DB_NAME() AS db, u.id, u.name, u.email_address, u.role_uid, u.default_branch, u.default_location_id, u.delete_flag,
       ud.job_title, ud.power_bi_user,
       (SELECT COUNT(*) FROM users_x_application_security WHERE users_id = u.id) AS app_sec_rows,
       (SELECT COUNT(*) FROM portal_assignment WHERE [user_id] = u.id AND row_status_flag = 704) AS portals,
       (SELECT COUNT(*) FROM users_x_company WHERE [user_id] = u.id) AS company_rows
FROM users u LEFT JOIN users_ud ud ON ud.id = u.id WHERE u.id = 'AWILLE';
SELECT DB_NAME() AS db, s.name AS seq, CAST(s.current_value AS bigint) AS seq_current,
       (SELECT MAX(user_skey) FROM pc_user_def) AS max_user_skey
FROM sys.sequences s WHERE s.name = 'seq_USER';
GO
