-- SA 56312: source query of DocumentsExcelSA 56312 -Supplier Data Query sample.xlsx (Power Query, DW asdwdb01 / P21).
-- Rows where either target is set (625 on 2026-10-30). Change OR to AND for "both set" (5 rows).
SELECT ls.supplier_id, s.supplier_name, ls.location_id, l.location_name, ls.review_cycle, ls.average_lead_time,
       ls.control_value, ls.target_value, ls.freight_control_value, ls.freight_target_value
FROM dbo.location_supplier ls
JOIN dbo.supplier s ON s.supplier_id = ls.supplier_id
JOIN dbo.location l ON l.location_id = ls.location_id AND l.company_id = ls.company_id
WHERE ls.target_value > 0 OR ls.freight_target_value > 0
ORDER BY s.supplier_name, ls.location_id
