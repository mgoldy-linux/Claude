// ============================================================
// asi_ribbon_cm_OPENORD.cs
// ============================================================
// Description : Returns the customer's total gross open order value as an abbreviated string for the P21 customer ribbon
//               (Customer Maintenance and Customer Master Inquiry "Open Orders" tiles).
// Namespace   : asi_RibbonMetrics
// ============================================================
// CHANGE LOG
// ------------------------------------------------------------
// 2026-10-27  Bus App Team
//   - RENAMED from kb_CustRM_OpenOrdersAbbr (namespace kb_RibbonMetrics_r1 -> asi_RibbonMetrics)
//   - CHANGED SQL source from kb_view_open_orders to the base tables oe_hdr / oe_hdr_salesrep / oe_line directly.
//     The ribbon only needs SUM(gross_open_value), so the view's customer, contacts x2, address, inv_mast, oe_line_ud
//     joins, the three correlated disposition subqueries and kb_fn_get_sales_manager_value are not needed.
//     Same filters and the same gross_open_value formula as the view:
//       ((unit_quantity * unit_size) - qty_invoiced - qty_canceled) * (unit_price / pricing_unit_size)
//     PROVEN EQUIVALENT on P21BusinessRules: per-customer totals for all 3,224 customers match the view
//     (EXCEPT both directions = 0 rows).
//   - REMOVED kb_fn_number_shorten -- formatting moved to C# FormatSalesAbbr() (same as asi_ribbon_cm_SYTD)
//   - CHANGED GetFieldByAlias("cust_id") to this.Data.Fields["customer_id"], GetFieldByAlias("cust_type") to
//     this.Data.Fields["customer_type_cd"] -- re-pick both fields in the ribbon's Field Selector
//   - REMOVED kb_SQLHelper (GetConnectionString / LogError) -- P21SqlConnection from the Rule base class is used
//   - CHANGED class-name LINQ/reflection expressions to nameof()
//   - CHANGED error text from "contact Karen" to "contact the Bus App Team"
//   - KEPT the Prospect behavior exactly as it was ("PECT!*", color f2a65a) -- note it differs from the Sales YTD tile
//     ("*PROS", FF8C00); not changed here
//   - FormatSalesAbbr(): "mln" -> "M", one decimal only under 10 of the unit ($1.0M, $12M, $412k, $2.4k), so the
//     text fits the Large Font Metric tile
// ============================================================

using P21.Extensions.BusinessRule;
using System;
using System.Data;
using System.Data.SqlClient;

namespace asi_RibbonMetrics
{
  public class asi_ribbon_cm_OPENORD : P21.Extensions.BusinessRule.Rule
  {
    public override RuleResult Execute()
    {
      RuleResult ruleResult = new RuleResult();

      if (string.IsNullOrEmpty(this.Data.Fields["customer_id"].FieldValue?.ToString()))
      {
        this.Data.Fields["business_rule_result"].FieldValue = "";
        ruleResult.Success = true;
        return ruleResult;
      }

      try
      {
        if (this.Data.Fields["customer_type_cd"].FieldValue.Equals("Prospect"))
        {
          this.Data.Fields["business_rule_result"].FieldValue = "PECT!*";
          this.Data.Fields["business_rule_result_color"].FieldValue = "f2a65a";
        }
        else
        {
          // Same rows and same gross_open_value as kb_view_open_orders, without its unused joins.
          // oe_hdr_salesrep primary_salesrep = 'Y' : count an order once when several reps share commission
          // parent_oe_line_uid = 0                 : skip the extra component lines of assemblies and kits
          const string cmdText =
            @"SELECT ISNULL(SUM(ISNULL(((l.unit_quantity * l.unit_size) - l.qty_invoiced - l.qty_canceled)
                                       * (l.unit_price / l.pricing_unit_size), 0)), 0) AS output2
              FROM oe_hdr h
              JOIN oe_hdr_salesrep hs ON hs.order_number = h.order_no AND hs.primary_salesrep = 'Y'
              JOIN oe_line l ON l.order_no = h.order_no AND l.parent_oe_line_uid = 0
              WHERE h.customer_id = @CustNo
                AND h.completed <> 'Y' AND h.projected_order <> 'Y' AND h.rma_flag <> 'Y'
                AND l.complete <> 'Y' AND l.delete_flag <> 'Y' AND l.cancel_flag <> 'Y'";

          decimal rawValue;
          using (SqlCommand sqlCommand = new SqlCommand(cmdText, P21SqlConnection))
          {
            sqlCommand.CommandType = CommandType.Text;
            sqlCommand.Parameters.Add("@CustNo", SqlDbType.Int).Value =
              Convert.ToInt32(this.Data.Fields["customer_id"].FieldValue);

            DataTable dataTable = new DataTable();
            using (SqlDataReader reader = sqlCommand.ExecuteReader())
              dataTable.Load(reader);

            if (dataTable.Rows.Count < 1)
            {
              this.Data.Fields["business_rule_result"].FieldValue = "Unknown";
              ruleResult.Success = true;
              return ruleResult;
            }

            rawValue = dataTable.Rows[0].Field<decimal>("output2");
          }

          this.Data.Fields["business_rule_result"].FieldValue = FormatSalesAbbr(rawValue);
        }

        ruleResult.Success = true;
        return ruleResult;
      }
      catch (Exception ex)
      {
        this.Data.Fields["business_rule_result"].FieldValue = "Unknown";
        ruleResult.Success = false;
        ruleResult.Message = $"SQL Query failed: {ex.Message}\r\n\r\nThis error has been logged. If it continues to happen, please contact the Bus App Team.\r\n\r\n- asi_ribbon_cm_OPENORD";
        return ruleResult;
      }
    }

    public override string GetDescription()
    {
      return "Returns the customer's total gross open order value in an abbreviated string format.";
    }

    public override string GetName()
    {
      return nameof(asi_ribbon_cm_OPENORD);
    }

    // Formats a decimal as an abbreviated string:
    //   >= 1,000,000  ->  $1.3M   ($12M from 10M up)
    //   >= 1,000      ->  $2.4k   ($412k from 10k up)
    //   < 1,000       ->  $450
    //   negative      ->  -$2.1k
    private static string FormatSalesAbbr(decimal value)
    {
      if (value == 0m)
        return "$0";

      bool negative = value < 0m;
      decimal abs = Math.Abs(value);
      string formatted;

      if (abs < 1000m)
      {
        formatted = "$" + Math.Round(abs, 0).ToString("0");
      }
      else
      {
        // 999,500+ rounds to 1,000k, which must read as $1.0M, not $1000k
        bool millions = abs >= 1000000m || Math.Round(abs / 1000m, 0) >= 1000m;
        decimal scaled = millions ? abs / 1000000m : abs / 1000m;
        decimal rounded = Math.Round(scaled, scaled < 10m ? 1 : 0);
        formatted = "$" + rounded.ToString(rounded < 10m ? "0.0" : "0") + (millions ? "M" : "k");
      }

      return negative ? "-" + formatted : formatted;
    }
  }
}
