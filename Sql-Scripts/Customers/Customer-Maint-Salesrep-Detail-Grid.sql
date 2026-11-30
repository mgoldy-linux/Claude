/*
=====================================================================================================
 Customer Maintenance > Salesrep detail grid (Products | Salesrep | Sales Manager)
 Reproduces what P21 shows for one customer. READ-ONLY. Not yet run/verified against P21Play.

 Sources
   Products       p21_view_item_commission_class (every non-deleted, non-sample class, assigned or not)
   Salesrep       asi_table_customer_comclass_salesrep (customer + commission class -> salesrep_id,
                  row_status_flag 704 = active); name from asi_view_salesrep_division_manager
   Sales Manager  asi_view_salesrep_division_manager: rep x division -> manager id
                  (contacts_ud.sales_manager_value_<division> -> kb_table_sales_manager_values_all,
                  fallback contacts.sales_manager_id); division from item_commission_class_ud

 Replaces the portal's kb_ objects: kb_view_salesrep_assignments, kb_fn_get_contact_name,
   kb_fn_get_sales_manager_names_portals, kb_dqc_view_commission_duplicates.
 kb_ flag: manager lookup still reads kb_table_sales_manager_values_all (data only) via the asi_ view.

 Before relying on it: EXCEPT against the portal query for several customers, both directions;
 compare logical reads from the plan-cache DMVs (not wall-clock). Confirm A-Z order matches P21.
=====================================================================================================
*/
DECLARE @cust DECIMAL(19,0) = 0;   -- <-- customer_id from the Customer Maintenance screen

SELECT
     cc.commission_class_desc                                              AS [Products]
    ,CASE WHEN rep.salesrep_id IS NULL THEN '(unassigned)'
          ELSE sm.salesrep_name + ' (' + rep.salesrep_id + ')' END         AS [Salesrep]
    ,ISNULL(mg.salesrep_name + ' (' + sm.sales_manager_id + ')', '(unassigned)') AS [Sales Manager]
FROM dbo.p21_view_item_commission_class AS cc
LEFT JOIN dbo.item_commission_class_ud  AS iccu ON iccu.commission_class_id = cc.commission_class_id
LEFT JOIN (SELECT commission_class_id, NULLIF(salesrep_id, '') AS salesrep_id
           FROM   dbo.asi_table_customer_comclass_salesrep
           WHERE  customer_id = @cust AND row_status_flag = 704) AS rep
       ON rep.commission_class_id = cc.commission_class_id
LEFT JOIN dbo.asi_view_salesrep_division_manager AS sm
       ON sm.salesrep_id = TRY_CONVERT(int, rep.salesrep_id)
      AND sm.division    = COALESCE(iccu.division, '')
LEFT JOIN dbo.asi_view_salesrep_division_manager AS mg
       ON mg.salesrep_id = TRY_CONVERT(int, sm.sales_manager_id)
      AND mg.division    = ''
WHERE cc.delete_flag = 'N'
  AND ISNULL(iccu.sample_flag, 'N') = 'N'
ORDER BY cc.commission_class_desc;
