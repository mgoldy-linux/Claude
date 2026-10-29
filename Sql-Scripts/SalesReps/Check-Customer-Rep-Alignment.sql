-- =============================================================================
-- Why does customer <X> show the "wrong" sales rep in Oro?   (read-only, one customer)
-- Matt reported 2026-10-29: improper salesrep aligned to customer 1006570.
--
-- The Oro file (SA 55980 / ORO_INT09) is built ONLY from:
--   dbo.asi_table_customer_comclass_salesrep  (customer + commission class -> salesrep_id, active = 704)
--     -> dbo.users_ud.salesrep_id -> dbo.users (delete_flag = 'N')  -> usernames in the file
-- Every rep on every commission class of the customer is exported (column order means nothing).
-- So a "wrong" rep is one of: (a) a bad row in the table, (b) a rep id mapped to the wrong / extra login,
-- (c) a deleted login exported because the file was a lower-env TEST run (-IgnoreDeleteFlag),
-- (d) not wrong, just a rep on a commission class Matt did not expect.
--
-- RUN IT WHERE THE ORO ENVIRONMENT GETS ITS DATA, and compare with Prod:
--   Oro Dev / Sandbox  <- P21Play (P21Dev server)     Oro Stage <- P21Training     Oro Prod <- Prod P21
--   Prod truth: use the data warehouse (asdwdb01 / P21 = last night's Prod restore) - read-only.
-- =============================================================================
SET NOCOUNT ON
DECLARE @cust DECIMAL(19,0) = 1000735 --1006570

PRINT '--- 1. The customer ---'
SELECT customer_id, customer_name, delete_flag FROM dbo.customer WHERE customer_id = @cust

PRINT '--- 2. Oro User contacts (a customer is in the file only if it has at least one live one) ---'
SELECT c.id AS contact_id, c.first_name, c.last_name, c.email_address, c.delete_flag, r.contact_role_id
FROM dbo.contacts AS c
JOIN dbo.contact_role AS r ON r.contact_role_uid = c.contact_role_uid
WHERE c.address_id = @cust AND r.contact_role_id = 'Oro User'

PRINT '--- 3. ALL rows in the commission-class table for this customer (active = 704; a.* shows who/when last changed it) ---'
SELECT a.*, rep_name = c.first_name + ' ' + c.last_name, rep_email = c.email_address
FROM dbo.asi_table_customer_comclass_salesrep AS a
LEFT JOIN dbo.contacts AS c ON c.id = a.salesrep_id
WHERE a.customer_id = @cust
ORDER BY a.row_status_flag DESC, a.commission_class_id

PRINT '--- 4. Each ACTIVE rep id -> which logins carry that id (more than one login on an id = both are exported; none = rep left out) ---'
SELECT r.salesrep_id,
       rep_name  = c.first_name + ' ' + c.last_name,
       login_id  = ud.id,
       login_delete_flag = u.delete_flag          -- Y = deleted: left out in Prod, INCLUDED in a lower-env test file
FROM (SELECT DISTINCT salesrep_id
      FROM dbo.asi_table_customer_comclass_salesrep
      WHERE customer_id = @cust AND row_status_flag = 704 AND salesrep_id <> '') AS r
LEFT JOIN dbo.contacts AS c  ON c.id = r.salesrep_id
LEFT JOIN dbo.users_ud AS ud ON ud.salesrep_id = r.salesrep_id
LEFT JOIN dbo.users    AS u  ON u.id = ud.id
ORDER BY r.salesrep_id, ud.id

PRINT '--- 5. P21 Customer Maintenance > Salesrep tab (what users see in P21; NOT what feeds Oro) ---'
SELECT cs.*, rep_name = c.first_name + ' ' + c.last_name
FROM dbo.customer_salesrep AS cs
LEFT JOIN dbo.contacts AS c ON c.id = cs.salesrep_id
WHERE cs.customer_id = @cust

PRINT '--- 6. What the export proc returns for this customer (fixed 12 columns; needs the proc in this database) ---'
IF OBJECT_ID('dbo.asi_proc_sales_rep_export') IS NULL
    PRINT 'asi_proc_sales_rep_export does not exist in this database - skipped.'
ELSE
BEGIN
    CREATE TABLE #p ([P21 Customer ID] VARCHAR(20), u1 VARCHAR(30), u2 VARCHAR(30), u3 VARCHAR(30), u4 VARCHAR(30), u5 VARCHAR(30),
                     u6 VARCHAR(30), u7 VARCHAR(30), u8 VARCHAR(30), u9 VARCHAR(30), u10 VARCHAR(30), u11 VARCHAR(30), u12 VARCHAR(30))
    -- @IgnoreDeleteFlag = 0 = what PRODUCTION would send. In Play most logins are deleted, so expect few names there.
    INSERT #p EXEC dbo.asi_proc_sales_rep_export @IgnoreDeleteFlag = 0, @ResultSet = 1, @MaxSlots = 12
    SELECT * FROM #p WHERE [P21 Customer ID] = CONVERT(VARCHAR(20), @cust)
    DROP TABLE #p
END
