-- =============================================================================
-- dbo.asi_proc_sales_rep_export
-- SA 55980 -- P21 Customer Sales Manager Username Export
--
-- Called daily by Export-SalesRepSftp.ps1 (scheduled task on ASWEB1). Read-only.
-- Returns TWO result sets:
--   1. Snapshot: one row per P21 Customer ID that has an 'Oro User' contact,
--      distinct P21 usernames (lowercase) in 'Assigned Sales Representatives 1..N Username' columns.
--      N = the MOST users any customer has in this run (ORO_INT09 requirement, Matt v1.0 10/6:
--      "enough columns to accommodate the maximum"), minimum 1. No cap unless @MaxSlots is given.
--      Customers with no eligible rep are included with blank rep columns.
--   2. Exceptions (customer_id, issue, detail):
--        OVER_MAX_USERS    ONLY when @MaxSlots is given: customer has more eligible users than @MaxSlots
--                          (extras NOT in file). Never raised in production (no cap).
--        NO_USERS_UD       active salesrep_id has no users_ud row (house / placeholder accounts are
--                          ignored per Matt 10/2 - see the pattern in the exceptions query)
--        NO_ELIGIBLE_USER  salesrep_id maps to users_ud row(s), but none are
--                          active + not deleted in dbo.users
--
-- ASSUMPTIONS TO VERIFY FIRST -- run Sql-Scripts\SalesReps\Verify-SA55980-Schema.sql
--   * Customers: ONLY addresses that exist in dbo.customer with delete_flag = 'N' (added 10/5; excludes locations,
--     vendors, non-customers and deleted customers that carry an Oro User contact)
--   * Oro role: VERIFIED 10/1 - dbo.contact_role.contact_role_id = 'Oro User' (uid 9),
--     joined from dbo.contacts.contact_role_uid; customer key = contacts.address_id (decimal)
--   * asi_table_customer_comclass_salesrep.row_status_flag = 704 (VERIFIED: only value present)
--   * users_ud.salesrep_id (varchar) -> users_ud.id = users.id (login id)
--   * Eligible user = dbo.users.delete_flag = 'N' only. users.active is 'N' for all current
--     employees (checked 10/1) so it cannot mean 'enabled'; requester's 'Active = Y' must be clarified
--   * Slot order = MIN(salesrep_id) then user id (deterministic; CONFIRM with requester)
--
-- Test:  EXEC dbo.asi_proc_sales_rep_export          (both result sets)
--        EXEC dbo.asi_proc_sales_rep_export @ResultSet = 1   (snapshot only)
--        EXEC dbo.asi_proc_sales_rep_export @MaxSlots = 5    (EXACTLY 5 columns, extras logged - used by the cross-check,
--                                                              whose INSERT...EXEC table needs a fixed width)
--        EXEC dbo.asi_proc_sales_rep_export @IgnoreDeleteFlag = 1   (TEST ONLY - lower envs)
-- =============================================================================
CREATE OR ALTER PROCEDURE dbo.asi_proc_sales_rep_export
    @IgnoreDeleteFlag BIT = 0,   -- TEST ONLY: 1 = treat deleted logins as eligible (lower envs with stale delete flags). NEVER 1 in Prod.
    @ResultSet TINYINT = 0,  -- 0 = both (production), 1 = snapshot only, 2 = exceptions only (lets INSERT...EXEC capture one set for testing)
    @MaxSlots INT = NULL     -- NULL = no cap, columns grow to the biggest customer (production). A number caps the columns and logs the rest.
AS
BEGIN
    SET NOCOUNT ON

    -- 1. Active customers with at least one live 'Oro User' contact (deduped)
    CREATE TABLE #cust (customer_id DECIMAL(19,0) NOT NULL PRIMARY KEY)

    INSERT #cust (customer_id)
    SELECT DISTINCT c.address_id
    FROM dbo.contacts AS c
    JOIN dbo.contact_role AS r
      ON r.contact_role_uid = c.contact_role_uid
    WHERE r.contact_role_id = 'Oro User'        -- verified 10/1: uid 9; desc is 'Oro customer user'
      AND c.delete_flag = 'N'
      AND c.address_id IS NOT NULL
      -- Matt (10/5, "why is customer 100 in there?"): an Oro User contact can sit on an address that is
      -- NOT a customer (100 = Wood Dale location, 3002460 = vendor) or on a deleted customer. Only active customers.
      AND EXISTS (SELECT 1 FROM dbo.customer AS cu
                  WHERE cu.customer_id = c.address_id AND cu.delete_flag = 'N')

    -- 2. Active assignments for those customers (deduped on customer + salesrep)
    CREATE TABLE #asg (customer_id DECIMAL(19,0) NOT NULL, salesrep_id VARCHAR(16) NOT NULL,
                       PRIMARY KEY (customer_id, salesrep_id))

    INSERT #asg (customer_id, salesrep_id)
    SELECT DISTINCT cu.customer_id, a.salesrep_id
    FROM #cust AS cu
    JOIN dbo.asi_table_customer_comclass_salesrep AS a
      ON a.customer_id = cu.customer_id
    WHERE a.row_status_flag = 704
      AND a.salesrep_id <> ''
      -- Board and Surfacing commission classes (BOARD, LAMINATE) are not exported to Oro (Mark 11/6): by division, so a class added later is covered.
      AND NOT EXISTS (SELECT 1 FROM dbo.item_commission_class_ud AS ic
                      WHERE ic.commission_class_id = a.commission_class_id AND ic.division IN ('Board', 'Surfacing'))
      -- House / placeholder rep ids are NOT sales reps and never go to Oro (Matt 10/2, ORO_INT09 "House ... assignments are not
      -- included"). Dropped here, BEFORE the login lookup, so a login that happens to carry such an id in users_ud.salesrep_id
      -- (customer 1006570: rep 1042 = house account, login snolan - 10/29) is not exported either.
      AND NOT EXISTS (SELECT 1 FROM dbo.contacts AS hc
                      WHERE hc.id = a.salesrep_id
                        AND (hc.last_name LIKE 'House%'               -- All Surfaces House *, Walcro House ###
                          OR hc.last_name = 'Rep'                     -- IMC Rep, Vendor Rep
                          OR hc.first_name LIKE '( Unassigned%'))     -- ( Unassigned )

    -- 3. Resolve salesrep_id -> eligible user id (deduped per customer + user)
    CREATE TABLE #usr (customer_id DECIMAL(19,0) NOT NULL, user_id VARCHAR(30) NOT NULL,
                       sort_key VARCHAR(16) NOT NULL, rn INT NULL,
                       PRIMARY KEY (customer_id, user_id))

    INSERT #usr (customer_id, user_id, sort_key)
    SELECT a.customer_id, LOWER(u.id), MIN(a.salesrep_id)
    FROM #asg AS a
    JOIN dbo.users_ud AS ud ON ud.salesrep_id = a.salesrep_id
    JOIN dbo.users    AS u  ON u.id = ud.id
    WHERE (u.delete_flag = 'N' OR @IgnoreDeleteFlag = 1)   -- users.active NOT used: 'N' for every current employee (10/1)
      AND ISNULL(u.name, '') NOT LIKE '%**%'               -- Oro feedback 11/11: '** LEFT ... **' name = departed/bad login; never exported, even when @IgnoreDeleteFlag = 1
    GROUP BY a.customer_id, LOWER(u.id)

    UPDATE x SET rn = y.rn
    FROM #usr AS x
    JOIN (SELECT customer_id, user_id,
                 ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY sort_key, user_id) AS rn
          FROM #usr) AS y
      ON y.customer_id = x.customer_id AND y.user_id = x.user_id

    -- Result set 1: snapshot. Width is dynamic: one MAX(CASE) column per slot up to the largest rn (or @MaxSlots).
    -- sp_executesql sees the #cust / #usr temp tables of this procedure; only integers are concatenated into the text.
    IF @ResultSet IN (0, 1)
    BEGIN
        DECLARE @n INT = ISNULL((SELECT MAX(rn) FROM #usr), 0)
        IF @MaxSlots IS NOT NULL SET @n = @MaxSlots   -- fixed-width mode: exactly @MaxSlots columns (padded blank) so INSERT...EXEC always fits
        IF @n < 1 SET @n = 1

        DECLARE @cols NVARCHAR(MAX) =
            (SELECT N',' + CHAR(13) + CHAR(10) + N'           MAX(CASE WHEN x.rn = ' + CONVERT(NVARCHAR(10), s.i)
                    + N' THEN x.user_id END) AS [Assigned Sales Representatives ' + CONVERT(NVARCHAR(10), s.i) + N' Username]'
             FROM (SELECT ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_columns) AS s
             WHERE s.i <= @n
             ORDER BY s.i
             FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)')

        DECLARE @sql NVARCHAR(MAX) =
            N'SELECT CONVERT(VARCHAR(20), cu.customer_id) AS [P21 Customer ID]' + @cols + N'
    FROM #cust AS cu
    LEFT JOIN #usr AS x ON x.customer_id = cu.customer_id
    GROUP BY cu.customer_id
    ORDER BY cu.customer_id'
        EXEC sys.sp_executesql @sql
    END

    -- Result set 2: exceptions (nothing silently omitted)
    IF @ResultSet IN (0, 2)
    SELECT CONVERT(VARCHAR(20), customer_id) AS customer_id, issue, detail
    FROM (
        SELECT customer_id, 'OVER_MAX_USERS' AS issue,
               CONVERT(VARCHAR(10), COUNT(*)) + ' eligible users; omitted: ' +
               ISNULL(STUFF((SELECT ',' + z.user_id FROM #usr AS z
                             WHERE z.customer_id = x.customer_id AND z.rn > ISNULL(@MaxSlots, 2147483647)
                             ORDER BY z.rn FOR XML PATH('')), 1, 1, ''), '') AS detail
        FROM #usr AS x
        GROUP BY customer_id
        HAVING COUNT(*) > ISNULL(@MaxSlots, 2147483647)   -- no @MaxSlots = nothing is omitted, so nothing to report

        UNION ALL
        SELECT a.customer_id, 'NO_USERS_UD', a.salesrep_id
        FROM #asg AS a
        WHERE NOT EXISTS (SELECT 1 FROM dbo.users_ud AS ud WHERE ud.salesrep_id = a.salesrep_id)
          -- Matt (10/2): non-sales-rep accounts are ignored, not reported. They never get a username anyway
          -- (no login). Real reps who simply lack a login (e.g. Josh Weiss, Justin White) ARE still reported.
          AND NOT EXISTS (SELECT 1 FROM dbo.contacts AS nc
                          WHERE nc.id = a.salesrep_id
                            AND (nc.last_name LIKE 'House%'              -- All Surfaces House *, Walcro House ###
                              OR nc.last_name = 'Rep'                    -- IMC Rep, Vendor Rep
                              OR nc.first_name LIKE '( Unassigned%'))    -- ( Unassigned )

        UNION ALL
        SELECT a.customer_id, 'NO_ELIGIBLE_USER', a.salesrep_id
        FROM #asg AS a
        WHERE EXISTS (SELECT 1 FROM dbo.users_ud AS ud WHERE ud.salesrep_id = a.salesrep_id)
          AND NOT EXISTS (SELECT 1 FROM dbo.users_ud AS ud
                          JOIN dbo.users AS u ON u.id = ud.id
                          WHERE ud.salesrep_id = a.salesrep_id
                            AND (u.delete_flag = 'N' OR @IgnoreDeleteFlag = 1)
                            AND ISNULL(u.name, '') NOT LIKE '%**%')   -- same ** exclusion as #usr
    ) AS e
    ORDER BY issue, customer_id
END
GO

GRANT EXECUTE ON dbo.asi_proc_sales_rep_export TO p21_application_role, PxxiUser
GO
