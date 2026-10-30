/* ============================================================================================
   Verify-Ribbon-OE-Old-vs-New.sql
   Proves the inline SQL in asi_ribbon_oe.cs returns exactly what the kb_ functions it replaces return.
   READ-ONLY. Run on the data warehouse (asdwdb01.ahi.local / P21) or any env that still has the kb_ functions.
   Pass = every "mismatches" row is 0 (EXCEPT both ways).

   A) Cut Off Time  : kb_fnt_carrier_cutoff_color  -> inline query in asi_ribbon_oe_CUTOFF
   B) Pays Surcharge: kb_fnt_br_oe_rm_paysibfs     -> inline query in asi_ribbon_oe_PAYIBFS
   C) Credit Status : kb_fnt_br_credit_status      -> lookup + switch in asi_ribbon_oe_CREDIT
   ============================================================================================ */
SET NOCOUNT ON;

/* ---------------------------------------------------------------- A) Cut Off Time */
DECLARE @names TABLE (name VARCHAR(255));
-- carriers whose address_ud.cutoff is not a valid time (e.g. '1300', '1700' with no colon) make the OLD function throw
-- "out-of-range datetime" - the tile showed n/a + an error. They are excluded from the comparison and listed at the end.
INSERT @names
SELECT DISTINCT a.name FROM address a LEFT JOIN address_ud u ON u.id = a.id
WHERE a.carrier_flag = 'Y' AND a.name IS NOT NULL                                      -- active + inactive carriers
  AND (ISNULL(u.cutoff,'') = '' OR TRY_CONVERT(DATETIME, u.cutoff) IS NOT NULL)
UNION SELECT 'zzz-not-a-carrier'
UNION SELECT name FROM address WHERE id = 3000354                                     -- the hard-coded Chicagoland LTL
UNION SELECT TOP (25) name FROM address WHERE ISNULL(carrier_flag,'N') <> 'Y' AND name IS NOT NULL;   -- non-carriers

;WITH old AS (
    SELECT n.name, CASE WHEN f.cutoff_time IN ('n/a','missing') THEN 'NONE' ELSE f.cutoff_time END AS cutoff_time, f.cutoff_color   -- new rule shows NONE (user request 10/30) where the old text was n/a / missing
    FROM @names n CROSS APPLY dbo.kb_fnt_carrier_cutoff_color(n.name) f
),
new AS (
    SELECT n.name,
           CASE WHEN x.is_chi = 1      THEN ''
                WHEN x.cnt IS NULL     THEN 'NONE'
                WHEN x.cnt > 1         THEN 'twins'
                ELSE x.ct END                                   AS cutoff_time,
           CASE WHEN x.is_chi = 1      THEN 'BEBBBB'
                WHEN x.cnt IS NULL     THEN 'BEBBBB'
                WHEN x.cnt > 1         THEN 'FF00FF'
                ELSE x.color END                                AS cutoff_color
    FROM @names n
    CROSS APPLY (
        SELECT CASE WHEN n.name = (SELECT name FROM address WHERE id = 3000354) THEN 1 ELSE 0 END AS is_chi,
               c.cnt, c.ct, c.color
        FROM (SELECT 1 AS one) o
        LEFT JOIN (
            SELECT COUNT(*) OVER () AS cnt,
                   CASE WHEN ISNULL(u.cutoff, '') = '' OR TRY_CONVERT(DATETIME, u.cutoff) IS NULL THEN 'NONE' ELSE LOWER(REPLACE(CONVERT(VARCHAR(15), TRY_CAST(u.cutoff AS TIME), 100), ':00', '')) END AS ct,
                   CASE WHEN ISNULL(u.cutoff, '') = '' OR TRY_CONVERT(DATETIME, u.cutoff) IS NULL THEN 'BEBBBB'
                        ELSE CASE
                               WHEN FLOOR(CAST(GETDATE() AS FLOAT)) + CAST(TRY_CONVERT(DATETIME, u.cutoff) AS FLOAT) - CAST(GETDATE() AS FLOAT) < 0            THEN '3c3b3b'
                               WHEN FLOOR(CAST(GETDATE() AS FLOAT)) + CAST(TRY_CONVERT(DATETIME, u.cutoff) AS FLOAT) - CAST(GETDATE() AS FLOAT) < 0.0416666667 THEN 'BC8F8F'
                               ELSE 'D2B48C' END
                   END AS color
            FROM address a LEFT JOIN address_ud u ON u.id = a.id
            WHERE a.carrier_flag = 'Y' AND a.delete_flag = 'N' AND a.name = n.name
        ) c ON 1 = 1
    ) x
)
SELECT 'A cutoff names tested' AS check_name, (SELECT COUNT(*) FROM @names) AS n,
       (SELECT COUNT(*) FROM (SELECT * FROM old EXCEPT SELECT * FROM new) d1)
     + (SELECT COUNT(*) FROM (SELECT * FROM new EXCEPT SELECT * FROM old) d2) AS mismatches;

-- the carriers excluded above: what the NEW query shows for them (gray n/a), where the old function errored
SELECT a.name AS carrier_with_bad_cutoff, u.cutoff AS bad_cutoff_value, a.delete_flag
FROM address a JOIN address_ud u ON u.id = a.id
WHERE a.carrier_flag = 'Y' AND u.cutoff <> '' AND TRY_CONVERT(DATETIME, u.cutoff) IS NULL;

/* ---------------------------------------------------------------- B) Pays Surcharge */
-- the ribbon feeds the order's customer_id into the function's @ship_to_id parameter (kb_OrderRM_PayIBFS), so
-- test with customer ids (random sample) plus ids that are not ship-tos
DECLARE @ids TABLE (id DECIMAL(19,0));
INSERT @ids SELECT TOP (3000) customer_id FROM customer ORDER BY NEWID();
INSERT @ids SELECT 999999999 UNION SELECT 1 UNION SELECT 123456;                      -- not ship-to ids
INSERT @ids SELECT TOP (500) ship_to_id FROM ship_to ORDER BY NEWID();               -- real ship-to ids too

;WITH old AS (
    SELECT i.id, f.pays_ibfs, f.rm_color FROM @ids i CROSS APPLY dbo.kb_fnt_br_oe_rm_paysibfs(i.id) f
),
new AS (
    SELECT i.id,
           CASE WHEN s.ship_to_id IS NULL THEN 'N/A' WHEN u.surcharges_exempt = 'Y' THEN 'No' ELSE 'Yes' END AS pays_ibfs,
           CASE WHEN s.ship_to_id IS NULL THEN 'BEBBBB' WHEN u.surcharges_exempt = 'Y' THEN 'C8BAD3' ELSE 'AE7AD9' END AS rm_color
    FROM @ids i
    LEFT JOIN ship_to s     ON s.company_id IN (SELECT company_id FROM company) AND s.ship_to_id = i.id
    LEFT JOIN customer_ud u ON u.customer_id = s.customer_id
)
SELECT 'B paysibfs ids tested' AS check_name, (SELECT COUNT(*) FROM @ids) AS n,
       (SELECT COUNT(*) FROM (SELECT * FROM old EXCEPT SELECT * FROM new) d1)
     + (SELECT COUNT(*) FROM (SELECT * FROM new EXCEPT SELECT * FROM old) d2) AS mismatches;

/* ---------------------------------------------------------------- C) Credit Status */
-- 1) customer lookup path (credit status id blank), random customers
DECLARE @cust TABLE (customer_id VARCHAR(10), cred VARCHAR(40));
INSERT @cust SELECT TOP (3000) CONVERT(VARCHAR(10), customer_id), NULL FROM customer ORDER BY NEWID();
-- 2) explicit credit-status path, every defined status plus an invalid one, against one customer
INSERT @cust SELECT (SELECT TOP 1 CONVERT(VARCHAR(10), customer_id) FROM customer), credit_status_id FROM p21_view_credit_status;
INSERT @cust VALUES ((SELECT TOP 1 CONVERT(VARCHAR(10), customer_id) FROM customer), 'NOT-A-STATUS');

;WITH old AS (
    SELECT c.customer_id, c.cred, f.cred_short, f.cred_color FROM @cust c CROSS APPLY dbo.kb_fnt_br_credit_status(c.customer_id, c.cred) f
),
step1 AS (   -- the validation SELECT in asi_ribbon_oe_CREDIT
    SELECT c.customer_id, c.cred, v.credit_status_id AS valid_cred
    FROM @cust c LEFT JOIN p21_view_credit_status v ON v.credit_status_id = c.cred
),
step2 AS (   -- the customer lookup SELECT, used only when step 1 gave nothing
    SELECT s.customer_id, s.cred,
           CASE WHEN s.valid_cred IS NOT NULL THEN s.valid_cred ELSE
               (SELECT CASE WHEN a.corp_address_id <> a.id OR ISNULL(cu.credit_limit, 0.0) = 0.0 THEN corp.credit_status ELSE cu.credit_status END
                FROM p21_view_address a
                LEFT JOIN p21_view_customer cu   ON cu.customer_id   = a.id
                LEFT JOIN p21_view_customer corp ON corp.customer_id = a.corp_address_id
                WHERE a.id = CONVERT(DECIMAL(19,0), s.customer_id)) END AS final_status
    FROM step1 s
),
new AS (
    SELECT customer_id, cred,
           CASE WHEN final_status IS NULL THEN '' ELSE
                CASE UPPER(final_status) WHEN 'COD' THEN 'COD' WHEN 'CASH' THEN 'CASH' WHEN 'PREPAY' THEN 'PrePay'
                                         WHEN 'BLOCK' THEN 'BLOCK' WHEN 'NO CHECK' THEN 'no chk' ELSE LOWER(final_status) END END AS cred_short,
           CASE WHEN final_status IS NULL THEN 'BEBBBB' ELSE
                CASE UPPER(final_status) WHEN 'COD' THEN 'FF00FF' WHEN 'PREPAY' THEN 'FF00FF' WHEN 'CASH' THEN 'FF00FF'
                                         WHEN 'BLOCK' THEN 'FF0000' ELSE 'BEBBBB' END END AS cred_color
    FROM step2
)
SELECT 'C credit rows tested' AS check_name, (SELECT COUNT(*) FROM @cust) AS n,
       (SELECT COUNT(*) FROM (SELECT * FROM old EXCEPT SELECT * FROM new) d1)
     + (SELECT COUNT(*) FROM (SELECT * FROM new EXCEPT SELECT * FROM old) d2) AS mismatches;
