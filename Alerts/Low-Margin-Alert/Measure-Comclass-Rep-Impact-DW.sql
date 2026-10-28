/*==============================================================================
  Measure-Comclass-Rep-Impact-DW.sql     READ-ONLY. Run in SSMS vs the DATA WAREHOUSE.

  Server : asdwdb01.ahi.local   Database: P21   (nightly restore of Prod; creates nothing)

  Purpose: how many alerting ORDERS change recipient under the proposed rule, and
  how many only *look* different because the mapped rep is a house account with no
  mailbox (Check-Comclass-Rep-Mapping-DW.sql: 7913 House Supplies = 88,570 mapping rows).

  PROPOSED RULE: use the commission-class rep ONLY when it has a usable email;
  otherwise keep the primary rep (today's behaviour).

  WHY TWO SCOPES (v2). The funnel (Funnel-Comclass-Rep-Impact-DW.sql) showed the
  first version fell from 14,531 orders to 526 at the low-margin test -- far below
  the earlier ~7,207 -- so the earlier figure was probably measured WITHOUT the
  dollar floors. Both are reported so the split can be judged either way:
     strict = 1  alert's dollar floors on: order total > 1000 and line extended std cost > 500
                (extended std cost uses the VIEW's formula:
                 std / pricing_unit_size * unit_quantity * unit_size)
     strict = 0  floors off: every real order with a low-margin line, other
                exclusions kept
  Either way the margin test is current inv_loc cost vs unit_price, same as the view.
==============================================================================*/
USE P21;
GO
SET NOCOUNT ON;

;WITH m AS (SELECT strict FROM (VALUES (0),(1)) v(strict)),
ord AS (
  SELECT  ol.order_no, m.strict
  FROM    dbo.oe_line ol
  CROSS JOIN m
  WHERE   ol.date_created >= DATEADD(DAY, -120, GETDATE())
  GROUP BY ol.order_no, m.strict
  HAVING  m.strict = 0 OR SUM(ISNULL(ol.extended_price, 0)) > 1000
),
ln AS (
  SELECT  ol.order_no, ord.strict, ol.inv_mast_uid, oh.customer_id
        , prim_rep = osr.salesrep_id
  FROM    dbo.oe_line ol
  JOIN    ord                   ON ord.order_no = ol.order_no
  JOIN    dbo.oe_hdr oh         ON oh.order_no  = ol.order_no
  JOIN    dbo.address cu        ON cu.id = oh.customer_id   -- corp_address_id lives on address, as in the view
  JOIN    dbo.inv_mast im       ON im.inv_mast_uid = ol.inv_mast_uid AND im.product_type <> 'B'
  JOIN    dbo.inv_loc il        ON il.inv_mast_uid = ol.inv_mast_uid AND il.location_id = ol.source_loc_id
  JOIN    dbo.oe_hdr_salesrep osr ON osr.order_number = oh.order_no AND osr.primary_salesrep = 'Y'
  WHERE   ISNULL(ol.unit_price, 0) <> 0
    AND   ISNULL(oh.rma_flag, 'N') <> 'Y'
    AND   oh.customer_id NOT IN (3021352, 3023035, 3023036)
    AND   ISNULL(cu.corp_address_id, 0) <> 1046538
    AND   ISNULL(oh.taker, '') NOT LIKE '%ESTORE%'
    AND   ISNULL(ol.product_group_id, '') NOT IN ('OCHARGE','SAMPLES','PAD','SURFACE')
    AND ( ord.strict = 0
          OR COALESCE(il.standard_cost / NULLIF(ol.pricing_unit_size, 0) * ol.unit_quantity * ol.unit_size, 0) > 500 )
    AND ( (ol.unit_price - ISNULL(il.moving_average_cost * ol.pricing_unit_size, 0)) / ol.unit_price * 100 < 5
       OR (ol.unit_price - ISNULL(il.standard_cost       * ol.pricing_unit_size, 0)) / ol.unit_price * 100 < 5 )
),
j AS (
  SELECT  ln.order_no, ln.strict, ln.prim_rep
        , map_rep   = cc.salesrep_id
        , map_ok    = CASE WHEN mc.email_address LIKE '%_@_%._%' THEN 1 ELSE 0 END
        , map_dead  = CASE WHEN mc.email_address LIKE '%@alltileccs.com' THEN 1 ELSE 0 END
  FROM    ln
  JOIN    dbo.inv_mast im ON im.inv_mast_uid = ln.inv_mast_uid
  LEFT JOIN dbo.asi_table_customer_comclass_salesrep cc
         ON cc.customer_id = ln.customer_id
        AND cc.commission_class_id = im.commission_class_id
        AND cc.row_status_flag = 704
  LEFT JOIN dbo.contacts mc ON mc.id = cc.salesrep_id
),
o AS (
  SELECT  order_no, strict
        , outcome =
          CASE WHEN MIN(CASE WHEN map_rep IS NULL THEN 1 ELSE 0 END) = 1                                  THEN '1 no mapping / blank rep -> primary (no change)'
               WHEN MAX(CASE WHEN map_ok = 1 AND map_rep <> prim_rep THEN 1 ELSE 0 END) = 1               THEN '3 CHANGES: usable mapped rep differs from primary'
               WHEN MAX(CASE WHEN map_ok = 0 AND map_rep IS NOT NULL AND map_rep <> prim_rep THEN 1 ELSE 0 END) = 1
                                                                                                          THEN '4 mapped rep has no email (house) -> primary (no change)'
               ELSE '2 mapping agrees with primary (no change)' END
        , any_dead_domain = MAX(map_dead)
  FROM j
  GROUP BY order_no, strict
)
SELECT  scope = CASE strict WHEN 1 THEN 'strict (dollar floors ON)' ELSE 'loose (floors OFF)' END
      , outcome, orders = COUNT(*), dead_domain_orders = SUM(any_dead_domain)
FROM    o
GROUP BY strict, outcome
UNION ALL
SELECT  CASE strict WHEN 1 THEN 'strict (dollar floors ON)' ELSE 'loose (floors OFF)' END
      , 'TOTAL orders (earlier figure 7,207)', COUNT(*), SUM(any_dead_domain)
FROM    o
GROUP BY strict
ORDER BY 1, 2;
GO
