/*==============================================================================
  Compare-Ribbon-YTD-Sales-Old-vs-New.sql
  Connect to: P21Dev.allsurfaces.com, database P21BusinessRules (read-only; also fine on Play/Prod)

  Checks the Customer Maintenance "Sales YTD" ribbon tile: for a sample of customers it runs the
  OLD rule's query (kb_CustRM_getYTDSalesAbbr, over kb_sales_history_report_view) and the NEW rule's
  query (asi_ribbon_cm_SYTD, over p21_sales_history_view) and shows the difference.

  Sample = 12 biggest customers by YTD + 12 mid-size + 6 small (so the large-customer cost is covered).
  The OLD query on a big customer can read millions of pages -- fine on a lower env, think twice on Prod.

  Known/accepted variance (3/27 sign-off): < 1% of revenue per customer, from swap/exchange lines
  (extended_price_home = 0) and other_charge_item = 'Y' product lines the p21 view does not expose.
  Anything bigger than ~1% is worth looking at.
==============================================================================*/
SET NOCOUNT ON;

CREATE TABLE #cust (customer_id VARCHAR(50) PRIMARY KEY, grp VARCHAR(10));

;WITH ytd AS (
    SELECT customer_id, SUM(extended_price_home) AS s
    FROM (SELECT DISTINCT invoice_line_uid, customer_id, extended_price_home
          FROM dbo.p21_sales_history_view
          WHERE year_for_period = YEAR(GETDATE())) d
    GROUP BY customer_id
), ranked AS (
    SELECT customer_id, ROW_NUMBER() OVER (ORDER BY s DESC) AS rn, COUNT(*) OVER () AS total
    FROM ytd WHERE s > 0
)
INSERT #cust
SELECT customer_id, CASE WHEN rn <= 12 THEN 'big' WHEN rn <= total/2 + 6 AND rn > total/2 - 6 THEN 'mid' ELSE 'small' END
FROM ranked
WHERE rn <= 12
   OR (rn > total/2 - 6 AND rn <= total/2 + 6)
   OR rn > total - 6;

CREATE TABLE #res (customer_id VARCHAR(50), grp VARCHAR(10), old_val DECIMAL(19,4), new_val DECIMAL(19,4));

DECLARE @c VARCHAR(50), @g VARCHAR(10), @old DECIMAL(19,4), @new DECIMAL(19,4);
DECLARE cur CURSOR LOCAL FAST_FORWARD FOR SELECT customer_id, grp FROM #cust;
OPEN cur; FETCH NEXT FROM cur INTO @c, @g;
WHILE @@FETCH_STATUS = 0
BEGIN
    -- OLD: exactly what kb_CustRM_getYTDSalesAbbr ran (minus the kb_fn_number_shorten formatting)
    SELECT @old = ISNULL(SUM(ISNULL(sales_price_home, 0)), 0)
    FROM kb_sales_history_report_view
    WHERE year_for_period = Year(GetDate()) AND customer_id = @c;

    -- NEW: exactly what asi_ribbon_cm_SYTD runs
    SELECT @new = ISNULL(SUM(ISNULL(s.extended_price_home, 0) - ISNULL(r.total_rewards, 0)), 0)
    FROM (
        SELECT DISTINCT invoice_line_uid, extended_price_home
        FROM p21_sales_history_view
        WHERE year_for_period = YEAR(GETDATE())
        AND customer_id = @c
        AND item_id NOT IN ('CREDITMISC', 'DOWNPAYMENT', 'PREPAYMENT')
        AND other_charge_item = 'N'
        AND inv_mast_uid <> 0
    ) s
    LEFT JOIN (
        SELECT invoice_line_uid, SUM(accumulated_incentive_points) AS total_rewards
        FROM p21_view_rewards_program_values
        WHERE row_status_flag = 704
        GROUP BY invoice_line_uid
    ) r ON s.invoice_line_uid = r.invoice_line_uid;

    INSERT #res VALUES (@c, @g, @old, @new);
    FETCH NEXT FROM cur INTO @c, @g;
END
CLOSE cur; DEALLOCATE cur;

SELECT grp, customer_id, old_val, new_val,
       diff = new_val - old_val,
       diff_pct = CASE WHEN old_val = 0 THEN NULL ELSE CAST(100.0 * (new_val - old_val) / old_val AS DECIMAL(9,3)) END,
       flag = CASE WHEN old_val = new_val THEN 'exact'
                   WHEN old_val <> 0 AND ABS(new_val - old_val) / ABS(old_val) <= 0.01 THEN 'within 1%'
                   ELSE 'CHECK' END
FROM #res
ORDER BY CASE grp WHEN 'big' THEN 1 WHEN 'mid' THEN 2 ELSE 3 END, old_val DESC;

SELECT flag, COUNT(*) AS customers
FROM (SELECT CASE WHEN old_val = new_val THEN 'exact'
                  WHEN old_val <> 0 AND ABS(new_val - old_val) / ABS(old_val) <= 0.01 THEN 'within 1%'
                  ELSE 'CHECK' END AS flag FROM #res) x
GROUP BY flag;

DROP TABLE #res; DROP TABLE #cust;
