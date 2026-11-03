// ============================================================
// asi_oe_order_ack_email_subject.cs
// ============================================================
// Description : SA 54321 -- inserts the customer PO number (oe_hdr.po_no)
//               into the SUBJECT line of Order Acknowledgment emails, so
//               customers and territory managers can find an ack by a
//               number they recognise.
//               Result looks like:
//                 ** ... ** - Acknowledgement# 5977563 | PO JS001561 <rep's text>
//               The PO is inserted right after the order-number digits,
//               ahead of whatever the rep typed.
//               PO-ONLY as of 2026-09-14 -- Sidemark (oe_hdr.job_name) was
//               dropped from scope by business decision (2026-09-11,
//               confirmed 2026-09-14). See CHANGE LOG.
//
// Event       : On-Demand rule attached to window w_email_response
//               ("Email Order Acknowledgment"), trigger control cb_ok --
//               the SAME attach point as asi_oe_email_close_diag. Not tied
//               to a published event (business_rule_event_uid = NULL).
//
// Registration: On-Demand rule, window w_email_response, trigger cb_ok.
//               Multi-Row = YES at creation (required for Data.Set; NOT
//               editable in place -- BRR uid 167 was recreated once to get
//               this). Field Selector:
//                 - Window Controls > Buttons > cb_ok : Selected + Triggers Rule
//                 - d_dw_email_info > subject         : Selected  (read + write)
//                 - d_dw_email_info > company_id      : Selected  (lookup scope)
//               Do NOT also select memo -- asi_oe_email_close_diag owns it.
//               Enable for all users. Before every test confirm exactly ONE
//               active registration and that BOTH rules' element lists are
//               intact -- delete+recreate cycles leave orphans, and saving in
//               Rule Manager REPLACES the element list. On 2026-09-06
//               asi_oe_email_close_diag was left holding this rule's
//               `subject` element instead of its own `memo` and failed every
//               fire. Audit with
//               Sql-Scripts\Business-Rules\Audit-OrderAck-Email-Rule-Registrations.sql.
//
// Structure   : Data.Set only (multi-row). Table "d_dw_email_info", 1 row.
//               Columns confirmed present at this attach point (Field
//               Selector, 2026-09-06): subject, company_id, memo,
//               from_company, from_email_address, from_name,
//               to_email_address, cc_*/bc_*, attachment*, b_add_attachments,
//               b_default_subject, use_branch_name_in_subject_flag,
//               include_recipient_info_in_body.
//
//               CRITICAL -- what `subject` actually is here (proved
//               2026-09-06, see change log): it is NOT the delivered subject
//               line. It is the rep's free-text portion: empty when the
//               window opens, char(60), readOnly=N. P21 builds
//               "All Surfaces - Acknowledgement# <order>" itself at send time
//               and appends this field. So this rule PREPENDS its segment to
//               whatever the rep typed, and the customer sees:
//                 All Surfaces - Acknowledgement# 5977563 | PO JS001561 <rep's text>
//
//               There is NO form_type / document_nos / order_no column here,
//               so both facts come from asi_email_context_flag (written by
//               the FormPreEmail rule asi_email_context_flag, the same gate
//               asi_oe_email_close_diag reads):
//                 * is_order_ack -> is this an Order Ack?
//                 * document_nos -> the order number for the oe_hdr lookup
//
// Relationship to SA 53475 : INDEPENDENT rule. Shares the attach point and
//               the asi_email_context_flag gate table with
//               asi_oe_email_close_diag, but no shared code. This one only
//               ever touches "subject"; that one only ever touches "memo".
//               Deploy / roll back separately.
//
// Safety      : Writes ONE field (subject), plain text. Reversible by
//               deregistration. RuleResult.Success is always true -- a
//               failure here never blocks the email window from closing or
//               the email from sending. No content filtering on po_no as of
//               2026-09-14 (business decision -- PO#-only scope, whatever is
//               in the field ships as-is); only whitespace is collapsed
//               (CR/LF/TAB -> single space, defuses subject-header
//               injection) and the SubjectCap length guard still applies.
//               Per the 2026-07-28 incident
//               (feedback_p21_test_env_live_email) test only against an
//               order whose recipient address you control -- BRR / Play
//               have real customer data and a live SMTP path.
//
// OPEN ITEMS BEFORE GOING LIVE:
//   1. RESOLVED 2026-09-06 -- "subject" reports ReadOnly=False here and the
//      Return XML shows readOnly="N" (unlike the attachment fields, which
//      were "Y" and threw an uncatchable client error). Still worth one
//      ReadOnlyProbe=false run watched for a PowerBuilder error before
//      trusting it in Play/Prod.
//   2. RESOLVED 2026-09-06 -- the DataColumn reports MaxLength=-1 (.NET is
//      not enforcing) but the Return XML gives the real DataWindow width:
//      char(60). SubjectCap is 60, NOT the 255 originally assumed. The
//      runtime clamp below still applies if MaxLength ever reports sane.
//   3. RESOLVED 2026-09-14 -- no SegmentPolicy / content filtering. Business
//      call: PO#-only scope needs no scrubbing, po_no goes through verbatim.
//      The SA 54321 content-scan concern (internal notes in free-text
//      fields) is accepted as out of scope, not mitigated in code.
//   4. Requires asi_email_context_flag v1.0.0.2+ (writes document_nos) and
//      the document_nos column on the flag table. Against an older flag
//      writer this rule logs "no order number" and changes nothing -- safe,
//      but a no-op.
// ============================================================
// CHANGE LOG
// ------------------------------------------------------------
// 2026-09-06  Bus App Team
//   - Initial draft (SA 54321). Targeted the FormPreEmail event /
//     EmailDataMisc dataset. ReadOnlyProbe = true.
// 2026-09-06  Bus App Team
//   - RE-TARGETED to the cb_ok / w_email_response attach point (dataset
//     d_dw_email_info). Reason: it was registered on that attach point in
//     BRR (uid 167), where Data.Set has no EmailDataMisc table (that table
//     only exists on the FormPreEmail event) -- every run logged
//     "EmailDataMisc table not found". The cb_ok point also has the edge
//     that a memo write there is already proven to reach the delivered
//     email (asi_oe_email_close_diag), whereas a FormPreEmail subject write
//     was never proven. Consequences of the move:
//       * dataset table is d_dw_email_info, 1 row
//       * no form_type    -> gate on asi_email_context_flag + the subject
//                            "Acknowledgement#" marker
//       * no document_nos -> parse the order number out of the subject
//       * company_id IS present in d_dw_email_info -> used for the lookup
//       * the rep's typed comment is already in the subject by the time
//         cb_ok fires -> the PO/Sidemark segment is INSERTED just after the
//         order-number digits, not appended to the end.
//     Still ReadOnlyProbe = true -- OPEN ITEM 1 (subject writability here)
//     is unresolved.
// 2026-09-06  Bus App Team
//   - FIRST BRR RUN, and it disproved the core assumption. Log evidence:
//       * "subject column: MaxLength=-1 ReadOnly=False DataType=String"
//         and readOnly="N" / dataType="char(60)" in the Return XML
//         -> subject IS writable here; the real cap is 60, not 255.
//       * "Context flag says Order Ack, but subject has no
//         'Acknowledgement# <digits>' marker -- subject='Test 4'"
//       * the sibling rule's Return XML 48s earlier, with the window
//         already open, shows d_dw_email_info.subject EMPTY.
//     Conclusion: d_dw_email_info.subject is the rep's free-text portion,
//     not the delivered subject line. P21 generates
//     "All Surfaces - Acknowledgement# <order>" and appends this field at
//     send time (consistent with char(60) and with b_default_subject /
//     use_branch_name_in_subject_flag being separate columns). There is no
//     order number in this field to parse, and never will be.
//     Reworked accordingly:
//       * ExtractOrderNoFromSubject / AckMarker / AckMarkerAlt DELETED.
//       * the order number now comes from asi_email_context_flag.document_nos,
//         written by asi_email_context_flag v1.0.0.2 at FormPreEmail (that
//         event does expose document_nos). One extra column on a table this
//         rule already reads for its gate -- no new query, no new round trip.
//       * the segment is PREPENDED to the rep's text rather than spliced
//         after order-number digits, which lands in exactly the requested
//         position once P21 adds its prefix.
//       * SubjectCap 255 -> 60. Drop-order (Sidemark first, then PO, never
//         truncate a value mid-string) is unchanged and now matters: at 60
//         chars a PO+Sidemark segment can genuinely crowd out the rep.
//     ReadOnlyProbe stays TRUE for one more run to see a real
//     "would set subject" line with a real order number before writing.
//
//   - v1.0.0.3 -- ReadOnlyProbe flipped to FALSE. The rule now actually
//     writes row["subject"].
//     Cleared by the 2026-09-06 rework's probe run in BRR on 2026-09-08
//     (uid 171, v1.0.0.2, order 6108923, log rows 8808006-8808010):
//       Context flag check: is_order_ack=True form_type='Order Acknowledgement'
//                           document_nos='6108923' order_no='6108923'
//       PROBE (no write) order 6108923 Policy=IdentifierOnly
//                        -- would set subject 'After Table rebuild'
//                        -> '| PO 57354 After Table rebuild'
//     That is the "prose dropped" test case: po_no=57354 rendered,
//     job_name='Serena Residence' correctly suppressed by IdentifierOnly.
//     Prerequisite confirmed in the same run: dbo.asi_email_context_flag
//     has document_nos (its absence was error 207 in the 10:09 run).
//
// 2026-09-14  Bus App Team
//   - v1.0.0.4 -- SCOPE NARROWED to PO# only. Business decision 2026-09-11,
//     confirmed 2026-09-14: Sidemark dropped entirely, no reason given.
//     Reworked accordingly:
//       * SidemarkLabel, the job_name lookup, the PO/Sidemark dedup, and
//         Join() all DELETED -- there is only one segment now.
//       * TryGetOrderRefs -> TryGetOrderPoNo, selects po_no only.
//       * BuildSegment no longer takes a dedupAgainst parameter.
//       * Drop-order logic collapsed: PO is the only segment, so "cap
//         exceeded" now means give up, not fall back to a shorter segment.
//     Same day, same version (still 1.0.0.4 -- both changes shipped together
//     before any BRR run): dropped all content filtering. SegmentPolicy
//     enum, IdentifierOnly/ScrubAndCap, MaxSegmentLen, BlockedTerms,
//     LooksLikeIdentifier(), ContainsBlockedTerm() all DELETED -- business
//     call is PO#-only needs no scrubbing, po_no ships verbatim.
//     CollapseWhitespace() is the only thing still applied (CR/LF/TAB
//     hygiene, not content filtering) and the SubjectCap length guard is
//     unchanged.
//     uid 171 (the BRR registration that proved v1.0.0.3 end to end) was
//     wiped by the 2026-09-11 BRR refresh-from-Prod (BRR-only row, not
//     preserved on purpose) -- this version needs a fresh registration,
//     not an edit-in-place.
//
// 2026-09-15 (b)  Bus App Team
//   - GetDescription() shortened -- the apostrophe in "rep's" was confirmed
//     (against asi_email_context_flag.cs's identical symptom, fixed the same
//     day) to trigger "does not pass the validation test" on Rule Manager's
//     DLL-share IMPORT scan. Cosmetic (GetDescription is import-time
//     metadata only, never read at execute time), but shortened to plain
//     text with no apostrophe so it stops reappearing in every environment
//     this DLL lands in next (Play, then Prod).
//
// 2026-11-02  v1.1.0.0 -- BUILT TO MATCH THE REQUIREMENTS DOCUMENT
//   Docs\SA-54321-Order-Ack-Subject-Requirements-v1.0.docx (v1.1, 2026-10-13).
//   Mark: "I want the business rule to match the design document."
//   Scope goes from PO-only (v1.0.0.4) back to PO + Sidemark, this time with
//   the document's safeguards. Mapping, in the document's own decision order:
//
//     Rule 5  -> ExcludedLocationId. Checked FIRST, before the sender-typed
//                check, exactly as the document states ("This check is made
//                before any of the other rules").
//     Rule 1  -> any text in the subject box and the rule stands back. This
//                subsumes the old idempotency check: a subject already
//                carrying a stamp is non-empty, so Rule 1 catches it.
//     Rule 2  -> po_no verbatim ("not altered in any way"), apart from the
//                CR/LF/TAB collapse kept as header-injection hygiene.
//     Rule 3  -> job_name plus three safeguards: MinSidemarkLen,
//                UnsuitableWording, and word-break truncation.
//     Rule 4  -> unchanged: every path returns without writing, the catch in
//                Execute() swallows everything, RuleResult.Success stays true.
//
//   Mark's addition, 2026-11-02, NOT in the document: a PO under 3 characters
//   is treated as no PO, and because the document's design never stamps a
//   Sidemark without a PO, nothing at all is added. Kills the real BRR result
//   "| PO ." (order 6143339, 2026-09-15). Document needs a matching rule.
//
//   JUDGEMENTS made here that the document does not settle -- all visible in
//   business_rule_log, all cheap to change:
//     * Whitespace-only subject counts as empty for Rule 1. A sender who
//       typed a space did not write a subject.
//     * UnsuitableWording matching: a term containing a space or any
//       non-alphanumeric character matches as a substring; a plain word
//       matches whole-word only. So "rush" does not fire on "Brushton" and
//       "per" does not fire on "Hyper Store", while "n/a" and "???" still
//       match anywhere. Open Issue 2 in the document is the list itself,
//       which is still a SAMPLE and still not agreed.
//     * A Sidemark whose FIRST WORD will not fit is dropped entirely rather
//       than cut mid-word, and anything truncated below MinSidemarkLen is
//       dropped too.
//
//   NOT changed, deliberately: no content filter on po_no (the document says
//   the PO is the customer reference and is never altered), and no PO
//   truncation (po_no is varchar(50), "| PO " + 50 = 55 < 60, so it cannot
//   overrun on its own -- proven over all 216,912 2026 acks).
//
//   CONFIRM BEFORE GO-LIVE: ExcludedLocationId reads oe_hdr.location_id. The
//   document says "the order's source location" and never names the field.
//   The value read is logged on every fire, so the first BRR test shows it.
//
//   LABEL = "| Job ", not "| Sidemark " (Mark, 2026-11-02). Measured by
//   replaying this exact logic over all 216,912 acknowledgments emailed in
//   2026, counting how often the Job value has to be shortened or dropped
//   because it will not fit the 60-character field:
//
//     | Sidemark   (11 chars)   1,604 shortened + 131 dropped   1.29%
//     | Job Name   (11 chars)   1,604 shortened + 131 dropped   1.29%
//     | Job         (6 chars)     745 shortened +  48 dropped   0.59%
//     | SM          (5 chars)     706 shortened +  44 dropped   0.56%
//     | (no label)  (2 chars)     437 shortened +  30 dropped   0.35%
//
//   "| Job " halves it. "| SM " buys only 44 more orders a year and costs a
//   customer the ability to tell what the value is; no label at all makes a
//   numeric job name indistinguishable from a second PO, which defeats the
//   searchability the feature exists for. Median Job value is 9 chars
//   (mean 10.7, p90 20, max 40 = the oe_hdr.job_name limit), so the label
//   only matters in the tail -- the stronger argument is plain language.
//
//   Same run, for the record: of the orders where the rule would otherwise
//   act, 5,520 have NO PO and 2,138 have a PO of 1-2 characters (the
//   population Mark's minimum removes -- these used to ship "| PO ."), and
//   ZERO orders had a PO too long for the field, re-confirming that
//   truncating the PO at 50 would be a no-op.
// ============================================================

using P21.Extensions.BusinessRule;
using System;
using System.Data;
using System.Data.SqlClient;
using System.Text;

namespace asi_OeOrderAckEmailSubject
{
    public class asi_oe_order_ack_email_subject : P21.Extensions.BusinessRule.Rule
    {
        // ---- Configuration ------------------------------------------------

        // TRUE  = compute and log the new subject but DO NOT write it.
        // FALSE = actually set row["subject"]. Flip only after OPEN ITEMS 1-2.
        private const bool ReadOnlyProbe = false;

        // Assembled as  label + value  ->  "| PO 12345 | Job Serena
        // Residence", matching the document's Examples table exactly.
        //
        // The customer-facing label is "Job", not "Sidemark" (Mark,
        // 2026-11-02). Sidemark is flooring-trade jargon and the field has
        // never been shown to customers, so there is no familiarity to
        // preserve; "Job" is plain English and matches oe_hdr.job_name.
        // It is also 5 characters shorter, which measurably matters -- see
        // the label comparison in the change log. The document still calls
        // the FIELD the Sidemark (Job Name); only the label changed.
        private const string PoLabel = "| PO ";
        private const string SidemarkLabel = "| Job ";

        // Rule 3, safeguard 1 -- "A Sidemark of one or two characters is left
        // out." Also applied to the PO per Mark 2026-11-02, where it means the
        // rule adds nothing at all.
        private const int MinSidemarkLen = 3;
        private const int MinPoLen = 3;

        // Rule 5 -- orders from this source location are left completely
        // alone. Read from oe_hdr.location_id; see the CONFIRM note in the
        // change log. "281" is held as a string because location_id is
        // varchar in P21 and the comparison is on the value, not a number.
        private const string ExcludedLocationId = "281";

        // Rule 3, safeguard 2 -- the Appendix list. THIS IS THE DOCUMENT'S
        // SAMPLE, NOT AN AGREED LIST (Open Issue 2). Reviewers are to add,
        // remove and change entries; everything here is cheap to edit.
        //
        // Matching, per the change-log judgement: a term with a space or any
        // non-alphanumeric character matches as a substring; a plain word
        // matches whole-word only. The document itself flags "rush", "credit"
        // and "test" as appearing in genuine job names -- whole-word matching
        // narrows that but does not remove it. "Credit Union" still matches.
        private static readonly string[] UnsuitableWording = new string[]
        {
            // Bad language. The document's appendix deliberately does not
            // reproduce explicit terms and says the real list is kept by
            // Business Applications -- this is that list, so they go here.
            // All four below were found in real 2026 job_name values.
            "damn", "crap", "stupid", "idiot", "jerk",
            "shit", "fuck", "fucked", "ass",

            // Internal notes about the order.
            "replacement for", "remake", "redo", "reship",
            "call before shipping", "do not ship", "dont ship",
            "see notes", "see note", "per", "rush",

            // Wording that admits a mistake.
            "wrong account", "wrong material", "wrong item", "wrong address",
            "entered in error", "our mistake", "duplicate order",
            "shipping error", "delivery mistake",

            // Credit, returns and payment.
            "credit", "credit hold", "past due", "collections",
            "cod only", "return", "rma",

            // Placeholders and testing.
            "test", "testing", "tbd", "n/a", "none", "unknown", "xxx", "???",
        };

        // Ceiling for THIS field, which is the rep's free-text portion of the
        // subject, not the whole line -- P21 prefixes its own
        // "All Surfaces - Acknowledgement# <order>" at send time and that
        // prefix does not count against this. Confirmed char(60) from the
        // 2026-09-06 Return XML; the DataColumn itself reports MaxLength=-1,
        // so .NET will not catch an overrun and a too-long write risks the
        // client-side PowerBuilder error. The clamp below is the only guard.
        private const int SubjectCap = 60;

        // ---- Entry point ------------------------------------------------

        public override RuleResult Execute()
        {
            RuleResult ruleResult = new RuleResult();

            try
            {
                DataSet ds = this.Data.Set;

                if (ds == null || !ds.Tables.Contains("d_dw_email_info"))
                {
                    LogRuleError("d_dw_email_info table not found in Data.Set. "
                        + "Check the rule's Field Selector / attach point (expected: On-Demand, w_email_response, cb_ok).");
                }
                else
                {
                    ProcessEmailInfo(ds.Tables["d_dw_email_info"]);
                }
            }
            catch (Exception ex)
            {
                LogRuleError("Execute failed: " + ex);
            }

            // Never block the window close / email send, whatever happened above.
            ruleResult.Success = true;
            return ruleResult;
        }

        private void ProcessEmailInfo(DataTable t)
        {
            if (t.Rows.Count < 1 || !t.Columns.Contains("subject"))
            {
                LogRuleError("d_dw_email_info has no rows or no 'subject' column. Check the Field Selector.");
                return;
            }

            DataRow row = t.Rows[0];
            DataColumn subjectCol = t.Columns["subject"];

            // Always logged -- the answer to OPEN ITEMS 1 & 2.
            LogRuleInfo("subject column: MaxLength=" + subjectCol.MaxLength
                + " ReadOnly=" + subjectCol.ReadOnly
                + " DataType=" + subjectCol.DataType.Name);

            string originalSubject = row["subject"] as string ?? string.Empty;

            // Gate: the shared Order-Ack flag (same row asi_oe_email_close_diag
            // reads) -- w_email_response is shared by Packing List Transfer,
            // RMA Ack, etc. The same read also hands back the order number,
            // which this attach point cannot see any other way.
            bool isOrderAck = IsOrderAckEmail(out string orderNo, out string flagDetails);
            LogRuleInfo("Context flag check: " + flagDetails);
            if (!isOrderAck)
            {
                LogRuleInfo("asi_email_context_flag says this is not an Order Acknowledgment email -- subject left unchanged.");
                return;
            }

            if (string.IsNullOrEmpty(orderNo))
            {
                LogRuleError("Context flag says Order Ack but carries no usable order number in document_nos -- "
                    + "not modifying. Check that asi_email_context_flag is v1.0.0.2+ AND has document_nos in its "
                    + "Field Selector. subject='" + originalSubject + "'");
                return;
            }

            string companyId = t.Columns.Contains("company_id") ? (row["company_id"] as string ?? string.Empty) : string.Empty;

            // One seek, three values. The location has to come back BEFORE any
            // other decision because Rule 5 outranks all of them.
            if (!TryGetOrderRefs(orderNo, companyId,
                    out string poNo, out string sidemark, out string locationId,
                    out string lookupDetails))
            {
                LogRuleInfo(lookupDetails + " -- subject left unchanged.");
                return;
            }

            LogRuleInfo("order " + orderNo + " " + lookupDetails);

            // ---- Rule 5 -- orders from location 281, first and unconditional.
            if (string.Equals(locationId.Trim(), ExcludedLocationId, StringComparison.OrdinalIgnoreCase))
            {
                LogRuleInfo("Rule 5: order " + orderNo + " source location is "
                    + ExcludedLocationId + " -- subject left unchanged, whether or not the sender typed one.");
                return;
            }

            // ---- Rule 1 -- the sender's own text always wins.
            //      Also covers re-sends: a subject already carrying a stamp is
            //      not empty, so there is no separate idempotency check.
            if (!string.IsNullOrWhiteSpace(originalSubject))
            {
                LogRuleInfo("Rule 1: sender typed a subject -- left completely unchanged. subject='"
                    + originalSubject + "'");
                return;
            }

            // ---- Rule 2 -- the customer PO, verbatim.
            string poClean = CollapseWhitespace(poNo);

            if (poClean.Length < MinPoLen)
            {
                LogRuleInfo("order " + orderNo + ": po_no is '" + poClean + "' ("
                    + poClean.Length + " chars, minimum " + MinPoLen
                    + ") -- nothing added. Subject left unchanged.");
                return;
            }

            string newSubject = PoLabel + poClean;

            int effectiveCap = SubjectCap;
            if (subjectCol.MaxLength > 0 && subjectCol.MaxLength < effectiveCap)
                effectiveCap = subjectCol.MaxLength;

            if (newSubject.Length > effectiveCap)
            {
                // Cannot happen with po_no at varchar(50) -- guard, not a path.
                LogRuleInfo("order " + orderNo + ": the PO alone exceeds the " + effectiveCap
                    + "-char cap. Subject left unchanged.");
                return;
            }

            // ---- Rule 3 -- the Sidemark, with its three safeguards.
            string smClean = CollapseWhitespace(sidemark);
            string smDecision;

            if (smClean.Length == 0)
            {
                smDecision = "no job_name on the order";
            }
            else if (smClean.Length < MinSidemarkLen)
            {
                smDecision = "too short ('" + smClean + "', " + smClean.Length
                    + " chars, minimum " + MinSidemarkLen + ")";
            }
            else if (IsUnsuitable(smClean, out string matchedTerm))
            {
                smDecision = "unsuitable wording (matched '" + matchedTerm + "')";
            }
            else
            {
                // Budget for the VALUE: what is left after the PO segment, the
                // joining space and the Sidemark label.
                int budget = effectiveCap - newSubject.Length - 1 - SidemarkLabel.Length;
                string smFitted = TruncateAtWordBreak(smClean, budget);

                if (smFitted.Length < MinSidemarkLen)
                {
                    smDecision = smClean.Length > budget
                        ? "will not fit without cutting a word (budget " + budget + " chars)"
                        : "too short after shortening";
                }
                else
                {
                    newSubject = newSubject + " " + SidemarkLabel + smFitted;
                    smDecision = smFitted.Length < smClean.Length
                        ? "shortened at a word break to '" + smFitted + "'"
                        : "added in full";
                }
            }

            LogRuleInfo("order " + orderNo + " Rule 3 Sidemark: " + smDecision);

            if (ReadOnlyProbe)
            {
                LogRuleInfo("PROBE (no write) order " + orderNo
                    + " -- would set subject '" + originalSubject + "' -> '" + newSubject + "'");
            }
            else
            {
                row["subject"] = newSubject;
                LogRuleInfo("order " + orderNo
                    + " -- subject '" + originalSubject + "' -> '" + newSubject
                    + "' (" + newSubject.Length + "/" + effectiveCap + " chars)");
            }
        }

        // ---- Order-Ack gate (shared flag) ---------------------------

        // Reads asi_email_context_flag for the current user -- written by the
        // FormPreEmail rule asi_email_context_flag earlier in this same
        // window's lifecycle. Same gate asi_oe_email_close_diag uses, plus
        // document_nos, which is the ONLY way this attach point can learn the
        // order number (d_dw_email_info exposes no document/order column, and
        // the subject field here is the rep's comment, not the ack line).
        // One PK seek, on a row the gate has to read anyway.
        private bool IsOrderAckEmail(out string orderNo, out string details)
        {
            orderNo = string.Empty;

            const string selectSql =
                @"SELECT is_order_ack, form_type, document_nos, updated_at
                    FROM asi_email_context_flag
                   WHERE user_id = @User";

            using (SqlCommand cmd = new SqlCommand(selectSql, P21SqlConnection))
            {
                cmd.Parameters.Add("@User", SqlDbType.VarChar, 30).Value = GetUserId();

                using (SqlDataReader reader = cmd.ExecuteReader())
                {
                    if (reader.Read())
                    {
                        bool isOrderAck = (bool)reader["is_order_ack"];
                        string formType = reader["form_type"] as string ?? string.Empty;
                        string docNos = reader["document_nos"] as string ?? string.Empty;
                        DateTime updatedAt = (DateTime)reader["updated_at"];

                        orderNo = ParseFirstOrderNo(docNos);

                        details = "is_order_ack=" + isOrderAck + " form_type='" + formType
                            + "' document_nos='" + docNos + "' order_no='" + orderNo
                            + "' updated_at=" + updatedAt.ToString("O");
                        return isOrderAck;
                    }

                    details = "No asi_email_context_flag row for this user -- treating as not an Order Ack.";
                    return false;
                }
            }
        }

        // document_nos is a free-form label ("5977563", "Order 5977563",
        // possibly a delimited list). An Order Ack is always a single order
        // (confirmed SA 54321), so the first digit run is the order number.
        // Returns "" when there is none -- the caller then changes nothing.
        private static string ParseFirstOrderNo(string documentNos)
        {
            if (string.IsNullOrEmpty(documentNos))
                return string.Empty;

            int i = 0;
            while (i < documentNos.Length && !char.IsDigit(documentNos[i]))
                i++;

            int start = i;
            while (i < documentNos.Length && char.IsDigit(documentNos[i]))
                i++;

            return i > start ? documentNos.Substring(start, i - start) : string.Empty;
        }

        // ---- oe_hdr lookup --------------------------------------------

        // Single row expected -- an Order Ack is always one order (confirmed
        // SA 54321). company_id from d_dw_email_info is used when present;
        // otherwise the newest oe_hdr row for that order_no is taken, which
        // is correct for a single-company install.
        // location_id is read for Rule 5 and is ALWAYS logged, so the first
        // BRR test confirms whether oe_hdr.location_id is the field the
        // document means by "source location".
        private bool TryGetOrderRefs(string orderNo, string companyId,
            out string poNo, out string sidemark, out string locationId,
            out string details)
        {
            poNo = string.Empty;
            sidemark = string.Empty;
            locationId = string.Empty;

            bool haveCompany = !string.IsNullOrEmpty(companyId);

            // oe_hdr.order_no is varchar in P21 -- pass a string param.
            string sql = haveCompany
                ? @"SELECT po_no, job_name, location_id
                      FROM oe_hdr
                     WHERE order_no = @OrderNo AND company_id = @CompanyId"
                : @"SELECT TOP (1) po_no, job_name, location_id
                      FROM oe_hdr
                     WHERE order_no = @OrderNo
                     ORDER BY date_created DESC";

            using (SqlCommand cmd = new SqlCommand(sql, P21SqlConnection))
            {
                cmd.Parameters.Add("@OrderNo", SqlDbType.VarChar, 40).Value = orderNo;
                if (haveCompany)
                    cmd.Parameters.Add("@CompanyId", SqlDbType.VarChar, 40).Value = companyId;

                using (SqlDataReader r = cmd.ExecuteReader())
                {
                    if (!r.Read())
                    {
                        details = "oe_hdr: no row for order_no='" + orderNo + "'"
                            + (haveCompany ? " company_id='" + companyId + "'" : " (no company filter)");
                        return false;
                    }

                    poNo = r["po_no"] as string ?? string.Empty;
                    sidemark = r["job_name"] as string ?? string.Empty;

                    // location_id is numeric in some P21 builds -- never cast.
                    object loc = r["location_id"];
                    locationId = loc == null || loc == DBNull.Value
                        ? string.Empty
                        : Convert.ToString(loc);

                    details = "oe_hdr: po_no='" + poNo + "' job_name='" + sidemark
                        + "' location_id='" + locationId + "'"
                        + (haveCompany ? string.Empty : " (no company filter)");
                    return true;
                }
            }
        }

        // ---- Rule 3 safeguard 2: unsuitable wording ------------------

        // Compared against the lower-cased Sidemark. A term containing a space
        // or any non-alphanumeric character is matched as a substring (so
        // "do not ship", "n/a" and "???" work); a plain word is matched
        // whole-word only, so "rush" does not fire on "Brushton" and "per"
        // does not fire on "Hyper Store". The term that fired is returned so
        // business_rule_log names it -- essential while the list is still a
        // sample being tuned (Open Issue 2).
        private static bool IsUnsuitable(string sidemark, out string matchedTerm)
        {
            matchedTerm = string.Empty;

            string haystack = sidemark.ToLowerInvariant();

            foreach (string term in UnsuitableWording)
            {
                if (string.IsNullOrEmpty(term))
                    continue;

                bool hit = IsPlainWord(term)
                    ? ContainsWholeWord(haystack, term)
                    : haystack.IndexOf(term, StringComparison.Ordinal) >= 0;

                if (hit)
                {
                    matchedTerm = term;
                    return true;
                }
            }

            return false;
        }

        private static bool IsPlainWord(string term)
        {
            foreach (char c in term)
            {
                if (!char.IsLetterOrDigit(c))
                    return false;
            }
            return true;
        }

        private static bool ContainsWholeWord(string haystack, string word)
        {
            int from = 0;

            while (from <= haystack.Length - word.Length)
            {
                int at = haystack.IndexOf(word, from, StringComparison.Ordinal);
                if (at < 0)
                    return false;

                bool leftOk = at == 0 || !char.IsLetterOrDigit(haystack[at - 1]);
                int after = at + word.Length;
                bool rightOk = after >= haystack.Length || !char.IsLetterOrDigit(haystack[after]);

                if (leftOk && rightOk)
                    return true;

                from = at + 1;
            }

            return false;
        }

        // ---- Rule 3 safeguard 3: shorten at a word break -------------

        // "shortened at a word break, never part way through a word". Returns
        // "" when even the first word will not fit, so the caller drops the
        // Sidemark rather than emitting a fragment.
        private static string TruncateAtWordBreak(string value, int budget)
        {
            if (budget <= 0)
                return string.Empty;

            if (value.Length <= budget)
                return value;

            // Last space at or before the budget; searching from budget is
            // safe because budget < value.Length here.
            int cut = value.LastIndexOf(' ', budget);

            if (cut <= 0)
                return string.Empty;   // one long word -- nothing to cut at

            return value.Substring(0, cut).TrimEnd();
        }

        private static string CollapseWhitespace(string s)
        {
            if (string.IsNullOrEmpty(s))
                return string.Empty;

            StringBuilder sb = new StringBuilder(s.Length);
            bool prevWs = false;
            foreach (char c in s)
            {
                bool ws = char.IsWhiteSpace(c);
                if (ws)
                {
                    if (!prevWs) sb.Append(' ');
                }
                else
                {
                    sb.Append(c);
                }
                prevWs = ws;
            }
            return sb.ToString().Trim();
        }

        // ---- Logging (P21 native business_rule_log) ----------------

        private string GetUserId()
        {
            return this.Session != null && !string.IsNullOrEmpty(this.Session.UserID)
                ? this.Session.UserID
                : "unknown";
        }

        private void LogRuleInfo(string details)
        {
            LogRule("Info", "Success", details);
        }

        private void LogRuleError(string details)
        {
            LogRule("Error", "Failure", details);
        }

        // Best-effort: a logging failure must never mask or block the email
        // window from closing / sending.
        private void LogRule(string logAction, string returnValue, string details)
        {
            try
            {
                const string logSql =
                    @"INSERT INTO business_rule_log
                        (user_id, log_action, rule_name, rule_assembly_name, run_type,
                         return_value, return_message,
                         date_created, created_by, date_last_modified, last_maintained_by)
                      VALUES
                        (@User, @Action, @Rule, @Asm, 'Synchronous (Internal)',
                         @Return, @Msg,
                         GETDATE(), @User, GETDATE(), @User)";

                using (SqlCommand logCmd = new SqlCommand(logSql, P21SqlConnection))
                {
                    string userId = GetUserId();

                    logCmd.Parameters.Add("@User", SqlDbType.VarChar, 255).Value = userId;
                    logCmd.Parameters.Add("@Action", SqlDbType.VarChar, 50).Value = logAction;
                    logCmd.Parameters.Add("@Rule", SqlDbType.VarChar, 255).Value = nameof(asi_oe_order_ack_email_subject);
                    logCmd.Parameters.Add("@Asm", SqlDbType.VarChar, 255).Value = GetType().Assembly.GetName().Name;
                    logCmd.Parameters.Add("@Return", SqlDbType.VarChar, 50).Value = returnValue;
                    logCmd.Parameters.Add("@Msg", SqlDbType.VarChar, 8000).Value =
                        details.Length > 8000 ? details.Substring(0, 8000) : details;
                    logCmd.ExecuteNonQuery();
                }
            }
            catch
            {
                // Swallow -- logging must never mask or block the real send.
            }
        }

        public override string GetDescription()
        {
            return "SA 54321: adds customer PO and Sidemark to the Order Ack email subject (cb_ok).";
        }

        public override string GetName()
        {
            return nameof(asi_oe_order_ack_email_subject);
        }
    }
}
