// ============================================================
// asi_ribbon_cm.cs  -- compiled as asi_ribbon_cm.dll
// ============================================================
// Description : Customer ribbon tiles for Customer Maintenance and Customer Master Inquiry, in ONE assembly.
//   Rule 1: asi_ribbon_cm_SYTD     -- "Sales YTD"   tile (replaces kb_CustRM_getYTDSalesAbbr)
//   Rule 2: asi_ribbon_cm_OPENORD  -- "Open Orders" tile (replaces kb_CustRM_OpenOrdersAbbr)
// Namespace   : asi_RibbonMetrics
// Rule names (GetName) are unchanged from the two stand-alone builds, so ribbon_metric rows only need the
// business rule re-picked if they still point at a retired DLL's class.
// Shared code : RibbonFormat.Abbr() -- the one number formatter, used by both rules (not a Rule, so P21 does not register it).
// DEPLOY RULE : only ONE build of this DLL in the BusinessRulesDLL share at a time. A second copy (e.g. _T1 beside _T2),
//               or the old asi_ribbon_cm_SYTD / asi_ribbon_cm_OPENORD stand-alone DLLs, declare the same classes and cause
//               "An item with the same key has already been added" in business_rule_log. Archive the old build first.
// 2026-10-27  Combined asi_ribbon_cm_SYTD.cs + asi_ribbon_cm_OPENORD.cs; FormatSalesAbbr() de-duplicated into RibbonFormat.Abbr().
//             No logic changes in either rule.
// ============================================================
// ---- Change log carried over from asi_ribbon_cm_SYTD.cs ----
// CHANGE LOG
// ------------------------------------------------------------
// 2026-03-27  Bus App Team
//   - RENAMED from kb_CustRM_getYTDSalesAbbr
//   - RENAMED namespace from kb_RibbonMetrics_r1 to asi_RibbonMetrics
//   - REMOVED #nullable disable (not required by project)
//   - REMOVED using System.Reflection, using System.Linq (no longer needed after LINQ expression removed)
//   - CHANGED GetFieldByAlias("cust_id") x7 to this.Data.Fields["customer_id"] direct access
//   - CHANGED GetFieldByAlias("cust_type") to this.Data.Fields["customer_type_cd"] direct access
//   - CHANGED class name LINQ expression x5 to nameof() declared once as: string ruleName = nameof(...)
//   - CHANGED private string outputNumber (instance field) to local variable inside else block
//   - CHANGED SQL year filter Year(GetDate()) [INT] to CAST(YEAR(GETDATE()) AS CHAR(4)) [CHAR] -- ROOT CAUSE FIX: year_for_period is VARCHAR, implicit conversion was returning zero rows
//   - REMOVED redundant connection.Close() inside using block
//   - CHANGED GetName() LINQ expression to nameof()
//   - CHANGED error messages from "contact Karen" to "contact the Bus App Team"
//   - REMOVED kb_SQLHelper and all LogError calls -- P21 built-in business rule logging used instead
//   - REMOVED ruleName -- only used for LogError calls
//   - REMOVED connectionString -- replaced with P21SqlConnection -- P21 Rule base class provides connection directly
//   - CHANGED namespace syntax to block-scoped (C# 7.3)
//   - RENAMED field cust_id to customer_id
//   - CHANGED SQL source from kb_sales_history_report_view to p21_sales_history_view (P21 native view)
//   - CHANGED year_for_period filter from CAST(YEAR(GETDATE()) AS CHAR(4)) to YEAR(GETDATE()) -- year_for_period is DECIMAL in p21 view
//   - CHANGED @CustNo parameter from SqlDbType.Int to SqlDbType.VarChar -- customer_id is VARCHAR in p21_sales_history_view
//   - CHANGED SELECT to raw SUM only -- kb_fn_number_shorten removed
//   - ADDED net sales filters: item_id <> 'CREDITMISC' (excludes credit memos), rma_flag <> 'Y' (excludes return lines)
//   - ADDED DISTINCT invoice_line_uid subquery to deduplicate rows caused by multiple salesreps per invoice line
//   - ADDED FormatSalesAbbr() -- inline C# number abbreviation replaces kb_fn_number_shorten entirely
// 2026-10-27  Bus App Team
//   - CHANGED FormatSalesAbbr() suffix "mln" -> "M" and one decimal only under 10 of the unit ($1.0M, $12M, $412k, $2.4k)
//     -- the old "$1.0mln" was clipped to "$1.0..." on the Customer Maintenance Large Font Metric tile

// ---- Change log carried over from asi_ribbon_cm_OPENORD.cs ----
// Namespace   : asi_RibbonMetrics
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
  public class asi_ribbon_cm_SYTD : P21.Extensions.BusinessRule.Rule
  {
    public override RuleResult Execute()
    {
      RuleResult ruleResult = new RuleResult();

      // CHANGED: direct field access replaces GetFieldByAlias()
      // CHANGED: cust_id renamed to customer_id
      if (string.IsNullOrEmpty(this.Data.Fields["customer_id"].FieldValue?.ToString()))
      {
        this.Data.Fields["business_rule_result"].FieldValue = "";
        ruleResult.Success = true;
        return ruleResult;
      }

      try
      {
        // CHANGED: direct field access replaces GetFieldByAlias()
        if (this.Data.Fields["customer_type_cd"].FieldValue.Equals("Prospect"))
        {
          this.Data.Fields["business_rule_result"].FieldValue = "*PROS";
          this.Data.Fields["business_rule_result_color"].FieldValue = "FF8C00";
        }
        else
        {
          // CHANGED: local variable, was private instance field
          string outputNumber = string.Empty;

          // CHANGED: p21_sales_history_view replaces kb_sales_history_report_view
          // CHANGED: year_for_period = YEAR(GETDATE()) -- DECIMAL in p21 view, no CAST needed
          // CHANGED: DISTINCT invoice_line_uid deduplicates multiple salesrep rows per line
          // CHANGED: net sales filters exclude credit memos, other charge items,
          //          non-inventory items (payment/financial lines have inv_mast_uid = NULL or 0)
          //          rma_flag excluded -- product returns (rma_flag='Y') ARE included in net sales
          // CHANGED: raw SUM only -- formatting handled in C# by RibbonFormat.Abbr()
          // CHANGED: incentive rewards subtracted per line -- matches kb_ sales_price_home calculation
          //          LEFT JOIN p21_view_rewards_program_values SUM(accumulated_incentive_points)
          const string cmdText =
            @"SELECT ISNULL(SUM(ISNULL(s.extended_price_home, 0) - ISNULL(r.total_rewards, 0)), 0) AS output2
              FROM (
                SELECT DISTINCT invoice_line_uid, extended_price_home
                FROM p21_sales_history_view
                WHERE year_for_period = YEAR(GETDATE())
                AND customer_id = @CustNo
                AND item_id NOT IN ('CREDITMISC', 'DOWNPAYMENT', 'PREPAYMENT')
                AND other_charge_item = 'N'
                AND inv_mast_uid <> 0
              ) s
              LEFT JOIN (
                SELECT invoice_line_uid, SUM(accumulated_incentive_points) AS total_rewards
                FROM p21_view_rewards_program_values
                WHERE row_status_flag = 704
                GROUP BY invoice_line_uid
              ) r ON s.invoice_line_uid = r.invoice_line_uid";

          // CHANGED: P21SqlConnection replaces kb_SQLHelper.GetConnectionString
          //          + SqlConnection -- P21 Rule base class provides connection
          using (SqlCommand sqlCommand = new SqlCommand(cmdText, P21SqlConnection))
          {
            sqlCommand.CommandType = CommandType.Text;

            // CHANGED: direct field access replaces GetFieldByAlias()
            // CHANGED: cust_id renamed to customer_id
            // CHANGED: SqlDbType.VarChar -- customer_id is VARCHAR in p21_sales_history_view
            sqlCommand.Parameters.Add("@CustNo", SqlDbType.VarChar).Value =
              this.Data.Fields["customer_id"].FieldValue.ToString();

            DataTable dataTable = new DataTable();
            using (SqlDataReader reader = sqlCommand.ExecuteReader())
              dataTable.Load(reader);

            if (dataTable.Rows.Count < 1)
            {
              // REMOVED: kbSqlHelper.LogError -- P21 built-in logging used
              ruleResult.Message = "Customer ID failed to retrieve results. This error has been logged. If it continues to happen, please contact the Bus App Team.\r\n\r\n- asi_ribbon_cm_SYTD";
              ruleResult.Success = false;
              return ruleResult;
            }

            // CHANGED: raw decimal value -- formatted by RibbonFormat.Abbr()
            //          replaces kb_fn_number_shorten call in SQL
            decimal rawValue = dataTable.Rows[0].Field<decimal>("output2");
            outputNumber = RibbonFormat.Abbr(rawValue);
          }

          this.Data.Fields["business_rule_result"].FieldValue = outputNumber;
        }

        ruleResult.Success = true;
        return ruleResult;
      }
      catch (Exception ex)
      {
        // REMOVED: kbSqlHelper.LogError -- P21 built-in logging used
        ruleResult.Success = false;
        ruleResult.Message = $"Rule execution failed: {ex.Message}\r\n\r\nThis error has been logged. If it continues to happen, please contact the Bus App Team.\r\n\r\n- asi_ribbon_cm_SYTD";
        return ruleResult;
      }
    }

    public override string GetDescription()
    {
      return "Returns the customer's year to date sales in an abbreviated string format.";
    }

    public override string GetName()
    {
      // CHANGED: nameof() replaces LINQ expression
      return nameof(asi_ribbon_cm_SYTD);
    }
  }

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

          this.Data.Fields["business_rule_result"].FieldValue = RibbonFormat.Abbr(rawValue);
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
  }

  // Shared formatter. Plain static class -- not derived from Rule, so the RuleManager does not register it.
  // Formats a decimal as an abbreviated string:
  //   >= 1,000,000  ->  $1.3M   ($12M from 10M up)
  //   >= 1,000      ->  $2.4k   ($412k from 10k up)
  //   < 1,000       ->  $450
  //   negative      ->  -$2.1k
  internal static class RibbonFormat
  {
    public static string Abbr(decimal value)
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
