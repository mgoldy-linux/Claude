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
          >1 user -> 'MORE THAN ONE' in every RSM field, none -> NULL
   - ROM: branch_ud.ops_region (of home branch) = users_ud.ops_region, same rules
   - NULL or 'MORE THAN ONE' => approval goes to the Pricing Manager (consumer-side decision)
   - users has no row_status_flag; delete_flag = 'N' is the only live "active" test (users.active is
     all 'N' in the DW restore, so it is not used).
   - ops_region is matched by EXACT equality. A few users hold comma-separated lists
     (e.g. 'OPS-CO_NE_SE, OPS-MN_ND, OPS-IA_MO_TN'); they are NOT matched. Open question for Jossy.
*/
CREATE OR ALTER VIEW dbo.asi_view_zilliant_customer
AS
WITH rsm AS (
    SELECT ud.sales_region,
           COUNT(*)           AS user_cnt,
           MIN(u.id)          AS user_id,
           MIN(u.name)        AS user_name,
           MIN(u.email_address) AS user_email
    FROM dbo.users_ud ud
    JOIN dbo.users u ON u.id = ud.id AND u.delete_flag = 'N'
    WHERE ud.sales_region IS NOT NULL
    GROUP BY ud.sales_region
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
