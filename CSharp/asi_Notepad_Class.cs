// asi_Notepad_Class -- replaces kb_Notepad_Class (kb_Notepad_Entry.dll) and
// dbo.kb_fnt_br_notepad_class_defaults. DRAFT 2026-12-01. NOT registered, NOT tested in P21.
//
// WHAT IT DOES (unchanged behaviour): in the Notepad Entry window (w_notepad_response_lite,
// DataWindow d_dw_oe_hdr_new_note), when the user picks a Notepad Class, fill in the default
// topic and note text for that class and set Mandatory. Classes with no default are left alone.
//
// REGISTRATION (copy kb_Notepad_Class, BRR uid 57): Rule Type Validator | class_name
// d_dw_oe_hdr_new_note | field notepad_class_id | Apply Rule On Field Edit (apply_during_save_flag N) |
// Run Type Synchronous | Multi-Row unchecked | Enabled For Version Both | no OE-window triggers.
// Data elements (4): d_dw_oe_hdr_new_note { notepad_class_id, topic, note, mandatory }.
// Rule Manager drops elements on reload/save -- re-read them in SQL after any save.
//
// WHAT CHANGED vs kb_Notepad_Class:
//  * No SQL at all. The old rule opened a connection per class change, called a table-valued
//    function, and executed the query TWICE (ExecuteNonQuery + ExecuteReader). The nine defaults
//    now live in this file, so there is no kb_ function, no kb_SQLHelper, nothing to deploy in SQL.
//  * The printIOA SendKeys branch is gone. No class has printIOA = 'Y' (checked 12/1); it typed
//    keystrokes into whatever had focus.
//  * Lookup matches the way SQL did: case-insensitive, trailing spaces ignored, input truncated to 40
//    characters (the old @class_desc was VARCHAR(40)). Matching is on the class DESCRIPTION
//    ("RMA Credit Only"), not the short id ("RMA-C"): that is what the field carries.
//  * On an internal error it no longer blocks the window (old: Success=false); it tells the user to
//    type the note by hand.
//  * Note text uses real CRLF. The old function stored a literal backslash-r-backslash-n and the rule
//    ran Regex.Unescape on it; the result is identical.
//
// TO CHANGE A DEFAULT NOTE: edit the table below, bump AssemblyVersion, rebuild, copy, recycle pools.
// asi_RMA_Reason_Note_Validator.TemplateLabels must stay in step with the RMA / RMA Credit Only text.

using P21.Extensions.BusinessRule;
using System;
using System.Collections.Generic;

namespace asi_Notepad_Class_ns
{
    public class asi_Notepad_Class : P21.Extensions.BusinessRule.Rule
    {
        private const string RuleNameConst = nameof(asi_Notepad_Class);

        internal sealed class ClassDefault
        {
            public string Topic;
            public string Text;
            public string Mandatory;   // "Y" / "N"
        }

        private const string Pg1 =
            "Please check this acknowledgement for accuracy.  Look for item, quantity, color, size, price, bill to address and ship to address.  Notify All Surfaces if there are any discrepancies.  Sign and return this form as verification of acceptance.\r\n\r\n";

        private const string SigLine =
            "Thank you for your business.\r\n\r\nSignature: ______________________________________________\r\n\r\nDate: _______________________";

        // Keyed by Notepad Class DESCRIPTION (notepad_class.notepad_class_desc).
        private static readonly Dictionary<string, ClassDefault> Defaults =
            new Dictionary<string, ClassDefault>(StringComparer.OrdinalIgnoreCase)
        {
            { "Signature Required: Non-Stock", new ClassDefault { Topic = "Signature Required", Mandatory = "Y",
                Text = Pg1 + "Note: Material is non-cancellable, non-returnable -- special order goods.  Production dates are not guaranteed and are subject to change.\r\n\r\n" + SigLine } },
            { "Signature Required: Large Order", new ClassDefault { Topic = "Signature Required", Mandatory = "Y",
                Text = Pg1 + SigLine } },
            { "Signature Required: Tariff", new ClassDefault { Topic = "Signature Required", Mandatory = "Y",
                Text = "Please check this acknowledgement for accuracy.  Sign and return this form as verification of acceptance of the price adjustment as of June 21, 2019 due to the imposed Chinese tariffs. Notify All Surfaces if there are any discrepancies.\r\n\r\n" + SigLine } },
            { "Pricing Confirmed: Verbal w Customer", new ClassDefault { Topic = "Price Confirmation", Mandatory = "Y",
                Text = "Pricing has been confirmed verbally with " } },
            { "Pricing Adjusted for 10pct Tariff", new ClassDefault { Topic = "Price Adjusted", Mandatory = "Y",
                Text = "Pricing has been adjusted to include the 10 percent tariff on products from China." } },
            { "Pricing Adjusted for 25pct Tariff", new ClassDefault { Topic = "Price Adjusted", Mandatory = "Y",
                Text = "Pricing has been adjusted to include the 25 percent tariff on products from China." } },
            { "RMA", new ClassDefault { Topic = "RMA", Mandatory = "Y",
                Text = "Original Order #: \r\nRestock Fee: \r\nReturn Status: \r\nReason: " } },
            { "RMA Credit Only", new ClassDefault { Topic = "RMA Credit Only", Mandatory = "Y",
                Text = "Original Order #: \r\nReason for Credit Only: \r\nReplacement Order #: " } },
            { "Sale Day Pricing: Ship Deadline Extended", new ClassDefault { Topic = "Sale Day Ship Extension", Mandatory = "Y",
                Text = "Sale Day pricing ship deadline extended to: " } },
            { "COVID-19", new ClassDefault { Topic = "COVID-19 Essential Business", Mandatory = "Y",
                Text = "Customer has confirmed order falls within their state's COVID-19 essential business regulations. " } },
        };

        // Same matching the SQL function got: VARCHAR(40) parameter, case-insensitive,
        // trailing spaces ignored. Returns null when the class has no default.
        internal static ClassDefault Lookup(string classDesc)
        {
            if (classDesc == null) return null;
            if (classDesc.Length > 40) classDesc = classDesc.Substring(0, 40);
            classDesc = classDesc.TrimEnd(' ');
            ClassDefault d;
            return Defaults.TryGetValue(classDesc, out d) ? d : null;
        }

        public override string GetName() { return RuleNameConst; }

        public override string GetDescription()
        {
            return "Populate the Notepad Entry Window with the default topic and text based on the Notepad Class.";
        }

        public override RuleResult Execute()
        {
            var result = new RuleResult();
            result.Success = true;

            try
            {
                object raw = Data.Fields["notepad_class_id"].FieldValue;
                ClassDefault d = Lookup(raw == null ? null : Convert.ToString(raw));
                if (d == null) return result;            // class has no defaults: leave the window alone

                if (!string.IsNullOrEmpty(d.Mandatory))
                    Data.Fields["mandatory"].FieldValue = d.Mandatory;
                if (!string.IsNullOrEmpty(d.Text))
                    Data.Fields["note"].FieldValue = d.Text;
                if (!string.IsNullOrEmpty(d.Topic))
                    Data.Fields["topic"].FieldValue = d.Topic;
                return result;
            }
            catch (Exception ex)
            {
                // Never trap the user in the notepad window over a convenience pre-fill.
                result.Success = true;
                result.Message = RuleNameConst + " could not fill in the default note. Please type the Topic and Note " +
                                 "yourself. (" + ex.Message + ")";
                return result;
            }
        }
    }
}
