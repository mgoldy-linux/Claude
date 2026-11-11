-- =============================================================================
-- AD HOC run of the SA 55980 / ORO_INT09 sales-rep export logic - creates NO object, read-only.
-- Generated from SQL-Schema\CREATE-OR-ALTER-PROC-asi_proc_sales_rep_export.sql (same body, parameters turned into
-- variables). Use it to see what PRODUCTION would send, without creating the proc in Prod:
--   run it in SSMS against the data warehouse  asdwdb01.ahi.local / P21  (last night's Prod restore, ~2:05 AM),
--   keep @IgnoreDeleteFlag = 0 (that is what Prod sends), then Results > Save Results As... CSV.
-- That CSV is for REVIEW only - the file actually sent comes from Export-SalesRepSftp.ps1.
-- Result 1 = the snapshot (width = most users any customer has), result 2 = exceptions.
-- =============================================================================
SET NOCOUNT ON
DECLARE @IgnoreDeleteFlag BIT = 0,        -- 0 = Prod behaviour (deleted logins left out). 1 = lower-env TEST only.
        @ResultSet TINYINT = 0,           -- 0 = both result sets, 1 = snapshot only, 2 = exceptions only
        @MaxSlots INT = NULL              -- NULL = no cap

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
