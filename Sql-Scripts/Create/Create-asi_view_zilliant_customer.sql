/*
  asi_view_zilliant_customer  (name is a placeholder - confirm with Jossy / SoftServe)
  Source: ZilliantCustomerViewDesign_20261104-mg.docx ; draft qry customer-view-4-zilliant-qry.sql
  Purpose: one row per active customer in an active SR* territory, with RSM / ROM so Zilliant
           does not need its own lookups to route customer price-assignment approvals.
  Target:  Dev, then BRR (Zilliant testing). NOT deployed anywhere yet. Run in SSMS against P21Dev / P21BusinessRules - never the DW.
           (Old line: Dev first. NOT deployed anywhere yet. No kb_/js_/ds_ objects.

  Rules (from the design doc):
   - territory_id LIKE 'SR%', territory + territory_x_customer row_status_flag = 704, customer delete_flag = 'N'
   - Account type: 'Other' if SR11, SR14-SR17 (stored as 'SR-14'..'SR-17' - both spellings handled)
                   or customer_ud.employee = 'Y' (spec item 4: employees are kept, typed 'Other'); else 'House' if SR09; else 'Sales'
   - Home branch = ship_to.default_branch of the primary ship-to (ship_to_id = customer_id)
   - RSM: live user whose users_ud.rsm_terr = territory_id (11/9 decision: replaces sales_region + 'Regional'
          job-title tiebreak). >1 user -> 'MORE THAN ONE' in every RSM field, none -> NULL. rsm_terr is filled
          once by Populate-users_ud-rsm_terr.sql and then maintained on the User Maintenance screen.
          SR06 = Ben Cartwright. SR11 (Shag/Amazon) is 'Other' anyway.
   - "Live" user = users.delete_flag 'N', OR (lower envs: stale 'Y') no '** LEFT' in the name AND the user's
          users_ud.salesrep_id is in asi_table_customer_comclass_salesrep (704). Same rule for RSM and ROM.
   - ROM: branch_ud.ops_region (of home branch) = users_ud.ops_region, same rules
   - NULL or 'MORE THAN ONE' => approval goes to the Pricing Manager (consumer-side decision)
   - users has no row_status_flag; delete_flag = 'N' is the only live "active" test (users.active is
     all 'N' in the DW restore, so it is not used).
   - ops_region is matched by EXACT equality. Users holding comma-separated lists (Michelle May, Island 2,
     Luiz Moreno - set up for the open orders/quotes portal) are never matched, so they are harmless (Matt, 11/6).
   - Wood Dale: OPS-WOODDALE has 4 users; Jossy removes Jones, Hansen, Rovello from ops_region -> Randy Wayman
     (Node Operations Manager) only. DATA cleanup, no query change. Until then Wood Dale = MORE THAN ONE.
   - AbeLinc territories 'SR-14'..'SR-17' (hyphen): Jossy asks Matt whether to rename; both spellings handled.
   - PRODUCT (Jossy 12/7): one column per commission class, holding the salesrep NAME (first + last, dbo.contacts; Jossy 12/8) from
          asi_table_customer_comclass_salesrep (row_status_flag 704) or NULL. Still ONE row per customer. No email.
          Columns are named after the class description (Jossy's layout): board, flooring_bag_1, flooring_bag_2_ceramic_tile,
          flooring_bag_3_commercial, padding, supplies_bag_1, surfacing_laminate = the 7 classes with active rows (Dev, 12/7). Sentinel reps 1090 (unassigned) and 38888 (conflict) and blank are returned as NULL.
          If a mapped rep has no usable name on contacts, the rep id is returned instead (never silently NULL).
          A new class needs a new column here - see CHECK 2 at the bottom for classes in the table that have no column.
*/
CREATE OR ALTER VIEW dbo.asi_view_zilliant_customer
AS
WITH live_users AS (
    -- "live" user: delete_flag 'N', OR (lower envs, where a refresh leaves delete_flag stale at 'Y')
    -- no '** LEFT' marker in the name AND the user's salesrep has comclass rows
    SELECT u.id, u.name, u.email_address, ud.rsm_terr, ud.ops_region
    FROM dbo.users u
    JOIN dbo.users_ud ud ON ud.id = u.id
    WHERE u.delete_flag = 'N'
       OR (u.name NOT LIKE '%LEFT%'
           AND EXISTS (SELECT 1 FROM dbo.asi_table_customer_comclass_salesrep s
                       WHERE s.salesrep_id = ud.salesrep_id AND s.row_status_flag = 704))
), rsm AS (
    -- RSM = the live user whose users_ud.rsm_terr equals the territory id (no job title, no tiebreak)
    SELECT rsm_terr,
           COUNT(*)           AS user_cnt,
           MIN(id)            AS user_id,
           MIN(name)          AS user_name,
           MIN(email_address) AS user_email
    FROM live_users
    WHERE rsm_terr IS NOT NULL
    GROUP BY rsm_terr
), prod AS (
    -- one row per customer; one column per commission class, holding the rep NAME. No duplicate active customer+class rows (DW check 10/28),
    -- so MAX() just picks the single rep id. 1090 = unassigned, 38888 = conflict, blank -> NULL.
    SELECT cc.customer_id,
           MAX(CASE WHEN cc.commission_class_id = 'BAG1'     THEN r.rep_id END) AS flooring_bag_1,
           MAX(CASE WHEN cc.commission_class_id = 'BAG2'     THEN r.rep_id END) AS flooring_bag_2_ceramic_tile,
           MAX(CASE WHEN cc.commission_class_id = 'BAG3'     THEN r.rep_id END) AS flooring_bag_3_commercial,
           MAX(CASE WHEN cc.commission_class_id = 'BOARD'    THEN r.rep_id END) AS board,
           MAX(CASE WHEN cc.commission_class_id = 'LAMINATE' THEN r.rep_id END) AS surfacing_laminate,
           MAX(CASE WHEN cc.commission_class_id = 'PADDING'  THEN r.rep_id END) AS padding,
           MAX(CASE WHEN cc.commission_class_id = 'SUPPLIES' THEN r.rep_id END) AS supplies_bag_1
    FROM dbo.asi_table_customer_comclass_salesrep cc
    CROSS APPLY (SELECT NULLIF(LTRIM(RTRIM(cc.salesrep_id)), '') AS rep_id) x
    CROSS APPLY (SELECT CASE WHEN x.rep_id IN ('1090', '38888') THEN NULL ELSE x.rep_id END AS rep_id) rid
    LEFT JOIN dbo.contacts sr ON sr.id = rid.rep_id
    -- rep NAME (first + last); fall back to the rep id when contacts has no name, so a mapped rep is never lost
    CROSS APPLY (SELECT COALESCE(NULLIF(LTRIM(RTRIM(ISNULL(sr.first_name, '') + ' ' + ISNULL(sr.last_name, ''))), ''), rid.rep_id) AS rep_id) r
    WHERE cc.row_status_flag = 704
    GROUP BY cc.customer_id
), rom AS (
    SELECT ops_region,
           COUNT(*)           AS user_cnt,
           MIN(id)            AS user_id,
           MIN(name)          AS user_name,
           MIN(email_address) AS user_email
    FROM live_users
    WHERE ops_region IS NOT NULL
    GROUP BY ops_region
)
SELECT ad.corp_address_id                             AS corporate_id,
       c.customer_id,
       c.customer_name,
       c.class_1id, c.class_2id, c.class_3id, c.class_4id, c.class_5id,
       st.default_branch                              AS home_branch,
       t.territory_id                                 AS sales_region_id,
       t.territory_desc                               AS sales_region_desc,
       CASE WHEN rsm.user_cnt > 1 THEN 'MORE THAN ONE' ELSE rsm.user_name  END AS rsm_name,
       CASE WHEN rsm.user_cnt > 1 THEN 'MORE THAN ONE' ELSE rsm.user_id    END AS rsm_user_id,
       CASE WHEN rsm.user_cnt > 1 THEN 'MORE THAN ONE' ELSE rsm.user_email END AS rsm_email,
       CASE WHEN rom.user_cnt > 1 THEN 'MORE THAN ONE' ELSE rom.user_name  END AS rom_name,
       CASE WHEN rom.user_cnt > 1 THEN 'MORE THAN ONE' ELSE rom.user_id    END AS rom_user_id,
       CASE WHEN rom.user_cnt > 1 THEN 'MORE THAN ONE' ELSE rom.user_email END AS rom_email,
       bu.ops_region                                  AS ops_region,
       CASE WHEN t.territory_id IN ('SR11','SR14','SR15','SR16','SR17','SR-14','SR-15','SR-16','SR-17')
                 OR cu.employee = 'Y'                 THEN 'Other'
            WHEN t.territory_id = 'SR09'              THEN 'House'
            ELSE 'Sales' END                          AS account_type,
       CASE WHEN c.delete_flag = 'N' THEN 704 ELSE 700 END AS customer_status,  -- 704 Active / 700 Inactive
       prod.board, prod.flooring_bag_1, prod.flooring_bag_2_ceramic_tile, prod.flooring_bag_3_commercial,
       prod.padding, prod.supplies_bag_1, prod.surfacing_laminate
FROM dbo.customer c
JOIN dbo.territory_x_customer txc ON txc.customer_id = c.customer_id AND txc.row_status_flag = 704
JOIN dbo.territory t              ON t.territory_uid = txc.territory_uid AND t.row_status_flag = 704
                                 AND t.territory_id LIKE 'SR%'
LEFT JOIN dbo.address ad          ON ad.id = c.customer_id   -- corp_address_id lives on address
LEFT JOIN dbo.customer_ud cu      ON cu.customer_id = c.customer_id
LEFT JOIN dbo.ship_to st          ON st.ship_to_id = c.customer_id AND st.company_id = c.company_id
                                 AND st.delete_flag = 'N'
LEFT JOIN dbo.branch b            ON b.branch_id = st.default_branch AND b.delete_flag = 'N'
LEFT JOIN dbo.branch_ud bu        ON bu.branch_id = b.branch_id
LEFT JOIN rsm                     ON rsm.rsm_terr = t.territory_id
LEFT JOIN rom                     ON rom.ops_region = bu.ops_region
LEFT JOIN prod                    ON prod.customer_id = c.customer_id
WHERE c.delete_flag = 'N';
GO
-- Same grants as the other asi_ views (asi_view_inv_mast / asi_view_invoice_line on Prod restore)
GRANT SELECT ON dbo.asi_view_zilliant_customer TO p21_application_role;
GRANT SELECT ON dbo.asi_view_zilliant_customer TO PxxiUser;
GO
-- Smoke test after deploy: RSM per territory (Dev/BRR: expect names for SR01-08, SR10, SR13; NULL for SR09/11/12)
-- SELECT sales_region_id, rsm_name, COUNT(*) n FROM dbo.asi_view_zilliant_customer GROUP BY sales_region_id, rsm_name ORDER BY 1;

/* ===== CHECKS (Dev, read-only) ==========================================================================
-- 1) Still one row per customer (expect 0 rows), and the row count is unchanged (Dev 50,146):
SELECT customer_id, COUNT(*) n FROM dbo.asi_view_zilliant_customer GROUP BY customer_id HAVING COUNT(*) > 1;
SELECT COUNT(*) FROM dbo.asi_view_zilliant_customer;
-- 2) Active classes in the table that have NO column in the view (expect 0 rows; any row = add a column):
SELECT commission_class_id, COUNT(*) n FROM dbo.asi_table_customer_comclass_salesrep
WHERE row_status_flag = 704
  AND commission_class_id NOT IN ('BAG1','BAG2','BAG3','BOARD','LAMINATE','PADDING','SUPPLIES')
GROUP BY commission_class_id ORDER BY n DESC;
-- 3) Sample (Jay Henges: flooring_bag_1 = Jeff Haupt (was 1033); bag_3 / padding / supplies_bag_1 = Andrew Thuston (was 1065); others NULL):
SELECT customer_id, board, flooring_bag_1, flooring_bag_2_ceramic_tile, flooring_bag_3_commercial, padding, supplies_bag_1, surfacing_laminate
FROM dbo.asi_view_zilliant_customer WHERE customer_id = 1020310;
=========================================================================================================== */
/* 4) Reps shown as an id because contacts has no name (should be few; each one is a data gap to fix in contacts):
SELECT DISTINCT v.board AS value FROM dbo.asi_view_zilliant_customer v WHERE v.board NOT LIKE '%[A-Za-z]%'
UNION SELECT flooring_bag_1 FROM dbo.asi_view_zilliant_customer WHERE flooring_bag_1 NOT LIKE '%[A-Za-z]%'
UNION SELECT flooring_bag_3_commercial FROM dbo.asi_view_zilliant_customer WHERE flooring_bag_3_commercial NOT LIKE '%[A-Za-z]%'
UNION SELECT padding FROM dbo.asi_view_zilliant_customer WHERE padding NOT LIKE '%[A-Za-z]%'
UNION SELECT supplies_bag_1 FROM dbo.asi_view_zilliant_customer WHERE supplies_bag_1 NOT LIKE '%[A-Za-z]%'
UNION SELECT surfacing_laminate FROM dbo.asi_view_zilliant_customer WHERE surfacing_laminate NOT LIKE '%[A-Za-z]%'; */
