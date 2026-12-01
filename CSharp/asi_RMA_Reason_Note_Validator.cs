// asi_RMA_Reason_Note_Validator -- SA 60000 (Jessica Martin, Customer Experience).
// DRAFT 2026-12-01. NOT compiled, NOT registered, NOT tested. References the P21 SDK, so it
// cannot be compiled standalone (same as asi_Order_Validator_t2.cs).
//
// ASK: when an RMA is entered in RMA Entry with reason code OTHER or CDN, the user must
// enter an order note. The reason field is already required by P21; the note is not.
//
// WHERE IT RUNS: Validator rule on the Order Entry window's save (w_order_entry_sheet, the
// window RMA Entry uses). The same window saves normal orders, so the first thing the rule
// does is return Success for anything that is not an RMA. Kept as its own rule rather than a
// branch inside asi_Order_Validator_t2, which deliberately skips RMAs (rma_flag) and has a
// large, already-validated registration.
//
// DATASET (read from the in-memory save data, NOT the database -- the reason row in
// lost_sales_transaction and the notepad rows are only written after the save passes):
//   d_oe_header                    rma_flag, cancel_flag, order_no
//   d_dw_lost_sales_transaction_oe_hdr  lost_sales_id   (Field Selector name; client calls it reasoncodeshdr)
//   d_dw_oe_hdr_notepad_dataentry  topic, note, delete_flag   (same table the Order Validator reads)
//
// BINDING (copy the live asi_Order_Validator row, per Deploy-Guides\asi-order-validator.md):
//   class_name d_oe_header (NOT w_order_entry_sheet) | apply_during_save_flag Y |
//   run_type_cd 3424 (synchronous) | internal_rule_flag N | register INACTIVE (705) first.
// BUILD: C# 7.3, .NET Framework 4.8, project C:\Business_Rules\Projects\asi_RMA_Reason_Note_Validator.
//
// REGISTRATION: d_dw_lost_sales_transaction_oe_hdr and d_dw_oe_hdr_notepad_dataentry must be in this rule's
// business_rule_data_element list, or the tables arrive missing. A missing table FAILS OPEN
// with a loud message (never blocks a real order over a binding problem). Verify the list in
// SQL after registering; Rule Manager has truncated it before.

using P21.Extensions.BusinessRule;
using System;
using System.Data;
using System.Text.RegularExpressions;

namespace asi_RMA_Reason_Note_Validator_ns
{
    public class asi_RMA_Reason_Note_Validator : P21.Extensions.BusinessRule.Rule
    {
        private const string RuleNameConst = nameof(asi_RMA_Reason_Note_Validator);

        // Reason codes (lost_sales.lost_sales_id) that require a note.
        private static readonly string[] NoteRequiredReasons = { "OTHER", "CDN" };

        // The "Add Note" window pre-fills this RMA template. A note that is only the template
        // labels is blank in practice, so it must not satisfy the rule. Set false to accept
        // any non-deleted header note regardless of content.
        private static readonly bool RejectUntouchedTemplate = true;
        // Source: dbo.kb_fnt_br_notepad_class_defaults ('RMA' and 'RMA Credit Only' rows, checked 12/1).
        // If that function is ever replaced, keep these labels in step with it.
        private static readonly string[] TemplateLabels =
        {
            "Original Order #:", "Restock Fee:", "Return Status:", "Reason:",   // class RMA (Reason: added 12/1 per Jessica)
            "Reason for Credit Only:", "Replacement Order #:"                      // class RMA Credit Only
        };

        public override string GetName() { return RuleNameConst; }

        public override string GetDescription()
        {
            return "SA 60000: an RMA with reason code OTHER or CDN must have an order note.";
        }

        public override RuleResult Execute()
        {
            var result = new RuleResult();
            result.Success = true;

            try
            {
                DataRow hdr = FirstRow("d_oe_header");
                if (hdr == null) return result;                       // nothing to judge

                if (!IsYes(hdr, "rma_flag")) return result;           // normal order / quote
                if (IsYes(hdr, "cancel_flag")) return result;         // cancelling needs no note

                // Rule Manager's Field Selector names this DataWindow d_dw_lost_sales_transaction_oe_hdr
                // (the client calls it reasoncodeshdr); accept either.
                DataRow reasonRow = FirstRow("d_dw_lost_sales_transaction_oe_hdr") ?? FirstRow("reasoncodeshdr");
                if (reasonRow == null || !HasColumn(reasonRow, "lost_sales_id"))
                {
                    // Binding problem, not an order problem: do not block the save.
                    result.Message = RuleNameConst + ": the reason code table was not passed to the rule, " +
                                     "so the RMA note check was skipped. Tell IT Business Applications. " +
                                     "Tables received: " + TableNames();
                    return result;
                }

                string reason = Str(reasonRow, "lost_sales_id");
                if (!RequiresNote(reason)) return result;

                // P21 only hands over d_dw_oe_hdr_notepad_dataentry when the order has at least one
                // active note (confirmed by Mark 12/1). An ABSENT table therefore means "no notes",
                // not "binding problem" -- treating it as a skip would let every note-less RMA through.
                // Consequence: if the notepad fields were ever mis-registered, this blocks a valid
                // RMA; test case 5 (CDN + real note must save) is the guard for that.
                DataTable notes = Table("d_dw_oe_hdr_notepad_dataentry");
                if (notes != null)
                {
                    foreach (DataRow row in notes.Rows)
                    {
                        if (row.RowState == DataRowState.Deleted) continue;
                        if (IsYes(row, "delete_flag")) continue;
                        if (HasRealText(Str(row, "note"))) return result;   // satisfied
                    }
                }

                result.Success = false;
                result.Message = "A note is required when the RMA reason code is " + reason.Trim() + ".\r\n\r\n" +
                                 "Open the Order Notes tab, click Add Note, and enter why the customer is " +
                                 "returning this order. Then save the RMA again.";
                return result;
            }
            catch (Exception ex)
            {
                // Fail open: a bug in this rule must never stop RMAs from being entered.
                result.Success = true;
                result.Message = RuleNameConst + " hit an error and skipped its check: " + ex.Message;
                return result;
            }
        }

        private static bool RequiresNote(string reason)
        {
            if (string.IsNullOrWhiteSpace(reason)) return false;      // P21 already requires a reason
            foreach (string r in NoteRequiredReasons)
                if (string.Equals(reason.Trim(), r, StringComparison.OrdinalIgnoreCase)) return true;
            return false;
        }

        private static bool HasRealText(string note)
        {
            if (string.IsNullOrWhiteSpace(note)) return false;
            if (!RejectUntouchedTemplate) return true;

            // Regex, not string.Replace(..., StringComparison): that overload does not exist in
            // .NET Framework at all, 4.8 included (it is .NET Core / .NET 5+ only).
            // kb_Notepad_Class Regex.Unescape()s the template, so the screen holds real line
            // breaks; also treat a literal backslash-r / backslash-n pair as whitespace in case
            // the template ever arrives un-unescaped.
            string rest = note.Replace("\\r", " ").Replace("\\n", " ");
            foreach (string label in TemplateLabels)
                rest = Regex.Replace(rest, Regex.Escape(label), string.Empty, RegexOptions.IgnoreCase);
            return !string.IsNullOrWhiteSpace(rest);
        }

        #region DataSet helpers (same shapes as asi_Order_Validator_t2)

        private DataTable Table(string name)
        {
            if (Data == null || Data.Set == null) return null;
            return Data.Set.Tables[name];
        }

        // Diagnostic for the fail-open messages: which tables did P21 actually hand over?
        private string TableNames()
        {
            if (Data == null || Data.Set == null) return "(none)";
            var names = new System.Collections.Generic.List<string>();
            foreach (DataTable t in Data.Set.Tables) names.Add(t.TableName);
            return string.Join(", ", names.ToArray());
        }

        private DataRow FirstRow(string name)
        {
            DataTable t = Table(name);
            return (t == null || t.Rows.Count == 0) ? null : t.Rows[0];
        }

        private static bool HasColumn(DataRow row, string column)
        {
            return row != null && row.Table.Columns.Contains(column);
        }

        private static string Str(DataRow row, string column)
        {
            if (!HasColumn(row, column) || row.IsNull(column)) return null;
            return Convert.ToString(row[column]);
        }

        private static bool IsYes(DataRow row, string column)
        {
            return string.Equals(Str(row, column), "Y", StringComparison.OrdinalIgnoreCase);
        }

        #endregion
    }
}
