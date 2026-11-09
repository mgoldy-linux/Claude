/*
  asi_view_zilliant_customer  (name is a placeholder - confirm with Jossy / SoftServe)
  Source: ZilliantCustomerViewDesign_20261104-mg.docx ; draft qry customer-view-4-zilliant-qry.sql
  Purpose: one row per active customer in an active SR* territory, with RSM / ROM so Zilliant
           does not need its own lookups to route customer price-assignment approvals.
  Target:  Dev first. NOT deployed anywhere yet. No kb_/js_/ds_ objects.

  Rules (from the design doc):
   - territory_id LIKE 'SR%', territory + territory_x_customer row_status_flag = 704, customer delete_flag = 'N'
   - Account type: 'Other' if SR11, SR14-SR17 (stored as 'SR-14'..'SR-17' - both spellings handled)
                   or customer_ud.employee = 'Y'; else 'House' if SR09; else 'Sales'
   - Home branch = ship_to.default_branch of the primary ship-to (ship_to_id = customer_id)
   - RSM: users_ud.sales_region = territory_id, users.delete_flag = 'N'
          >1 user -> keep only users whose users_ud.job_title begins with 'Regional' (Matt's tiebreak, 11/6 meeting;
          SR06 = Ben Cartwright). Still >1 -> 'MORE THAN ONE' in every RSM field, none -> NULL.
          Evan: SR06 approvals go to Ben. SR04 = Jeff Lindmark once Chris Kundert's sales_region is cleared (done).
          SR11 (Shag/Amazon) is 'Other' anyway; SR13 Jeff Eichler left as is.
   - ROM: branch_ud.ops_region (of home branch) = users_ud.ops_region, same rules
   - NULL or 'MORE THAN ONE' => approval goes to the Pricing Manager (consumer-side decision)
   - users has no row_status_flag; delete_flag = 'N' is the only live "active" test (users.active is
     all 'N' in the DW restore, so it is not used).
   - ops_region is matched by EXACT equality. Users holding comma-separated lists (Michelle May, Island 2,
     Luiz Moreno - set up for the open orders/quotes portal) are never matched, so they are harmless (Matt, 11/6).
   - Wood Dale: OPS-WOODDALE has 4 users; Jossy removes Jones, Hansen, Rovello from ops_region -> Randy Wayman
     (Node Operations Manager) only. DATA cleanup, no query change. Until then Wood Dale = MORE THAN ONE.
   - AbeLinc territories 'SR-14'..'SR-17' (hyphen): Jossy asks Matt whether to rename; both spellings handled.
*/
--CREATE OR ALTER VIEW dbo.asi_view_zilliant_customer
--AS
WITH rsm_pick AS (
    -- live users per sales region; flag the ones whose job title begins with 'Regional'
    SELECT ud.sales_region,
           u.id, u.name, u.email_address,
           CASE WHEN ud.job_title LIKE 'Regional%' THEN 1 ELSE 0 END AS is_regional,
           SUM(CASE WHEN ud.job_title LIKE 'Regional%' THEN 1 ELSE 0 END)
               OVER (PARTITION BY ud.sales_region) AS regional_cnt
    FROM dbo.users_ud ud
    JOIN dbo.users u ON u.id = ud.id AND u.delete_flag = 'N'
    WHERE ud.sales_region IS NOT NULL
), rsm AS (
    -- Tiebreak (11/6 meeting): when a region has several users, keep only those titled 'Regional...'
    -- (SR06 team -> Ben Cartwright). A region with no 'Regional' title keeps all its users.
    SELECT sales_region,
           COUNT(*)           AS user_cnt,
           MIN(id)            AS user_id,
           MIN(name)          AS user_name,
           MIN(email_address) AS user_email
    FROM rsm_pick
    WHERE is_regional = 1 OR regional_cnt = 0
    GROUP BY sales_region
), rom AS (
    SELECT ud.ops_region,
           COUNT(*)           AS user_cnt,
           MIN(u.id)          AS user_id,
           MIN(u.name)        AS user_name,
           MIN(u.email_address) AS user_email
    FROM dbo.users_ud ud
    JOIN dbo.users u ON u.id = ud.id AND u.delete_flag = 'N'
    WHERE ud.ops_region IS NOT NULL
    GROUP BY ud.ops_region
)
SELECT c.company_id                                   AS corporate_id,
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
       CASE WHEN c.delete_flag = 'N' THEN 704 ELSE 700 END AS customer_status   -- 704 Active / 700 Inactive
FROM dbo.customer c
JOIN dbo.territory_x_customer txc ON txc.customer_id = c.customer_id AND txc.row_status_flag = 704
JOIN dbo.territory t              ON t.territory_uid = txc.territory_uid AND t.row_status_flag = 704
                                 AND t.territory_id LIKE 'SR%'
LEFT JOIN dbo.customer_ud cu      ON cu.customer_id = c.customer_id
LEFT JOIN dbo.ship_to st          ON st.ship_to_id = c.customer_id AND st.company_id = c.company_id
                                 AND st.delete_flag = 'N'
LEFT JOIN dbo.branch b            ON b.branch_id = st.default_branch AND b.delete_flag = 'N'
LEFT JOIN dbo.branch_ud bu        ON bu.branch_id = b.branch_id
LEFT JOIN rsm                     ON rsm.sales_region = t.territory_id
LEFT JOIN rom                     ON rom.ops_region = bu.ops_region
WHERE c.delete_flag = 'N';
