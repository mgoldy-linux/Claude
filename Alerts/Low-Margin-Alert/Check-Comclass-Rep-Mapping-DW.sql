/*==============================================================================
  Check-Comclass-Rep-Mapping-DW.sql     READ-ONLY. Run in SSMS vs the DATA WAREHOUSE.

  Server : asdwdb01.ahi.local   Database: P21   (nightly ~2:05 AM restore of Prod)
  Do NOT create anything in this database (wiped nightly).

  Purpose: the four facts that decide HOW the Low Margin alert view can safely be
  re-pointed at asi_table_customer_comclass_salesrep (Step 4 of
  Docs\Salesrep-Alert-Routing-Plan-2026-10-26.md) before a line of view code is written.

  Q1  More than one ACTIVE row per (customer_id, commission_class_id)?
      -> if yes, a plain JOIN fans out and DUPLICATES alert lines (split-commission
         trap). The view must then use OUTER APPLY TOP 1, with a stated tie-break.
  Q2  Sentinel reps (1090 unassigned, 38888 conflicting) among active rows
      -> these must fall back to the primary rep, never be emailed.
  Q3  Mapped reps with no usable email on contacts
      -> these must fall back too, or the recipient token resolves blank.
  Q4  Jay Henges (1020310) -- the worked example: expect BAG1 -> 1033 Jeff Haupt,
      BAG3 / PADDING / SUPPLIES -> 1065 Andrew Thuston.
==============================================================================*/
USE P21;
GO
SET NOCOUNT ON;

PRINT '=== Q1: active duplicates per customer + commission class ===';
SELECT  dup_keys   = COUNT(*)
      , max_reps   = MAX(n_rows)
      , max_distinct_reps = MAX(n_reps)
FROM  ( SELECT cc.customer_id, cc.commission_class_id
             , n_rows = COUNT(*), n_reps = COUNT(DISTINCT cc.salesrep_id)
        FROM   dbo.asi_table_customer_comclass_salesrep cc
        WHERE  cc.row_status_flag = 704
        GROUP BY cc.customer_id, cc.commission_class_id
        HAVING COUNT(*) > 1 ) d;

SELECT TOP (15) cc.customer_id, cc.commission_class_id
      , n_rows = COUNT(*), n_reps = COUNT(DISTINCT cc.salesrep_id)
FROM   dbo.asi_table_customer_comclass_salesrep cc
WHERE  cc.row_status_flag = 704
GROUP BY cc.customer_id, cc.commission_class_id
HAVING COUNT(*) > 1
ORDER BY COUNT(*) DESC;
GO

PRINT '=== Q2: sentinel reps among active rows ===';
SELECT  cc.salesrep_id, rows_active = COUNT(*)
FROM    dbo.asi_table_customer_comclass_salesrep cc
WHERE   cc.row_status_flag = 704
  AND   cc.salesrep_id IN (1090, 38888)
GROUP BY cc.salesrep_id;
GO

PRINT '=== Q3: mapped reps with no usable email ===';
SELECT  cc.salesrep_id
      , contact_found = MAX(CASE WHEN c.id IS NULL THEN 0 ELSE 1 END)
      , email         = MAX(c.email_address)
      , active_rows   = COUNT(*)
FROM    dbo.asi_table_customer_comclass_salesrep cc
LEFT JOIN dbo.contacts c ON c.id = cc.salesrep_id
WHERE   cc.row_status_flag = 704
GROUP BY cc.salesrep_id
HAVING  MAX(c.email_address) IS NULL
     OR MAX(c.email_address) NOT LIKE '%_@_%._%'
ORDER BY COUNT(*) DESC;
GO

PRINT '=== Q4: Jay Henges 1020310 ===';
SELECT  cc.commission_class_id, cc.salesrep_id
      , rep   = c.first_name + ' ' + c.last_name
      , c.email_address
FROM    dbo.asi_table_customer_comclass_salesrep cc
LEFT JOIN dbo.contacts c ON c.id = cc.salesrep_id
WHERE   cc.customer_id = 1020310
  AND   cc.row_status_flag = 704
ORDER BY cc.commission_class_id;
GO
