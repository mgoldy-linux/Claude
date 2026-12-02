# Deployment Guide — asi_Notepad_Class (replaces kb_Notepad_Class + kb_fnt_br_notepad_class_defaults)

> Produced during development 2026-12-01. Update as the artifact changes; commit with the code.
> Status: **BUILT LOCALLY (v1.0.0.0, .NET 4.8). Equivalence proven against the old SQL function (52/52). NOT copied to a share, NOT registered, NOT tested inside P21.**
> Origin: spun out of SA 60000 (the RMA note validator reads the template text this rule fills in). Retiring `kb_` objects is a 2026 goal.

## What it replaces
| Old | Notes |
|---|---|
| Rule `kb_Notepad_Class` (BRR/Prod uid 57), DLL `kb_Notepad_Entry.dll` (v4.5.2) | Notepad Entry window pre-fill |
| Function `dbo.kb_fnt_br_notepad_class_defaults` | the nine default notes; **no SQL object depends on it** (checked in the DW, 12/1) |
| `kb_SQLHelper` (connection string, error logging) | used only for that lookup + error log |

## What it does (unchanged for users)
In the Notepad Entry window (`w_notepad_response_lite`, DataWindow `d_dw_oe_hdr_new_note`), choosing a Notepad Class fills in the topic and
note text and sets Mandatory = Y. Classes with no default are left alone. Defaults exist for 10 of the 17 classes: Signature Required
(Non-Stock, Large Order, Tariff), Pricing Confirmed: Verbal w Customer, Pricing Adjusted for 10pct / 25pct Tariff, RMA, RMA Credit Only,
Sale Day Pricing: Ship Deadline Extended, COVID-19.

## Changes vs the old rule (all intentional)
1. **No SQL.** The defaults live in `CSharp\asi_Notepad_Class.cs`. The old rule opened a connection on every class change and ran the lookup
   **twice** (`ExecuteNonQuery` then `ExecuteReader`). That cost is gone, along with the `kb_` function and `kb_SQLHelper`.
2. `printIOA` SendKeys branch removed. No class uses it (`printIOA` is `N` for all rows). It typed keystrokes into whatever had focus.
3. Matching behaves like the SQL did: case-insensitive, trailing spaces ignored, 40-character limit (old `@class_desc` was `VARCHAR(40)`).
   It matches the class **description** (`RMA Credit Only`), not the short id (`RMA-C`).
4. Error handling: on an internal error it **no longer blocks** the window (old: `Success=false`); it asks the user to type the note.
   The old message named the wrong rule (`kb_Notepad_OE_Nonstock`) and told users to contact Karen.
5. Note text uses real CRLF. The old function stored a literal `\r\n` and the rule `Regex.Unescape`d it; the result is identical.

## Equivalence proof (read-only, BRR, 12/1)
Harness: every input run through `dbo.kb_fnt_br_notepad_class_defaults(@c)` (VARCHAR(40) parameter) and through the new `Lookup`, old text passed
through `Regex.Unescape` exactly as the old rule did, compared case-sensitively on topic, text, mandatory.
Inputs (52): all 17 real `notepad_class` descriptions; each of the 10 default keys in UPPER, lower, and with trailing spaces; `RMA-C`
(the id, not the description), `rma`, blank, spaces, a nonexistent class, a truncated name, and a 59-character string that only matches after
truncation to 40. **Result: 40 returned a default and matched exactly, 12 returned no row and the new lookup also returned none. 0 differences.**
Not covered by this proof: the `Execute()` method inside P21 (needs the client). That is what the Play/BRR test below is for.

## Artifact / build
- Source: `CSharp\asi_Notepad_Class.cs` (one copy; the project links to it). Project: `C:\Business_Rules\Projects\asi_Notepad_Class\`.
- Build: `MSBuild asi_Notepad_Class.csproj -p:Configuration=Release -p:ReferencePath="C:\Business_Rules\References"` -> `bin\Release\asi_Notepad_Class.dll`
  v1.0.0.0, .NET Framework 4.8 (like the other `asi_` rules). **Bump AssemblyVersion every rebuild** (a rebuilt DLL keeps running the old binary until the pool recycles).

## Registration — Rule Manager UI, copy `kb_Notepad_Class` (BRR uid 57)
| Setting | Value |
|---|---|
| Rule name | `asi_Notepad_Class` |
| Rule Type | Validator |
| Bound DataWindow / field | `d_dw_oe_hdr_new_note` / `notepad_class_id` |
| Apply Rule On | **Field Edit** (`apply_during_save_flag` N) |
| Run Type | Synchronous (3424) |
| Multi-Row | **unchecked** (the old rule is single-row and only uses `Data.Fields`) |
| Global Rule | unchecked | 
| Enabled For Version | Both |
| Trigger Rule in OE Windows | none checked (old rule has all three off; window is `w_notepad_response_lite`, "Notepad Entry Window") |
| Run for all | Y (as the old rule, `run_for_all_flag`) |
| Data elements (4) | `d_dw_oe_hdr_new_note`: `notepad_class_id`, `topic`, `note`, `mandatory` |

> Field Selector (confirmed from the live kb_Notepad_Class screenshots, 12/1): under `d_dw_oe_hdr_new_note` check **Selected** on `mandatory`, `note`,
> `notepad_class_id`, `topic`; check **Triggers Rule** on `notepad_class_id` ONLY. Leave "Pass to Rule As" blank. The OE-window trigger boxes are greyed out.
> `notepad_class_id` carries the class description (e.g. `Signature Required: Non-Stock`), which is what the rule matches.
> Multi-Row is the opposite of the SA 60000 validator (that rule needs Data.Set; this one only uses Data.Fields). Unchecked here.
> Rule Manager drops/unchecks data elements on reload or save: re-read `business_rule_data_element` in SQL after every save (expect exactly 4 rows).

## Deploy / cutover (BRR first, then Training, then Prod)
1. Copy `asi_Notepad_Class.dll` to the environment's `BusinessRulesDLL` folder (new file). Stop/recycle the pool if the copy is blocked.
2. Register `asi_Notepad_Class` **inactive**. Verify the 4 elements and one row in SQL.
3. Cut over in one step: set `kb_Notepad_Class` **inactive** and `asi_Notepad_Class` **active**; recycle the middleware pools. (If both were active
   they would both fill the same fields with the same values — harmless, but pointless; keep one active.)
4. Test (below). Leave `kb_Notepad_Class.dll` and `kb_fnt_br_notepad_class_defaults` in place until Prod has run clean for a few weeks.
5. Retire: delete the rule row in Rule Manager, then drop the function, then retire `kb_Notepad_Entry.dll` (check nothing else loads it first).

## Test cases (BRR, Order Entry > Order Notes > Add Note)
| Case | Expect |
|---|---|
| Pick class **RMA** | Topic `RMA`, note `Original Order #: / Restock Fee: / Return Status:` on three lines, Mandatory checked |
| Pick **RMA Credit Only** | Topic `RMA Credit Only`, three lines (Original Order #, Reason for Credit Only, Replacement Order #) |
| Pick **Signature Required: Non-Stock** | Topic `Signature Required`; acknowledgement paragraph + non-cancellable note + signature/date lines |
| Pick Large Order / Tariff / Pricing Confirmed / 10pct / 25pct / Sale Day / COVID-19 | Matching topic and text from the old rule (compare with a screenshot of the old rule's output taken first) |
| Pick **Credit Card Hold**, **Call Hold**, **B2B** (no default) | Window left alone, no message |
| Switch class RMA -> RMA Credit Only | Topic and note replace |
| Open the window with no class chosen | No error |
| Then, with the SA 60000 rule active: RMA, CDN, Add Note class RMA, leave template | still BLOCKED (template labels unchanged) |

**Before the cutover, take screenshots of the old rule's output for each class** so the comparison is visual as well as in SQL.

## Verification SQL
```sql
SELECT business_rule_uid, rule_name, class_name, field_name, apply_during_save_flag, run_type_cd, multirow_flag, row_status_flag
FROM business_rule WHERE rule_name IN ('kb_Notepad_Class','asi_Notepad_Class');
SELECT class_name, field_name FROM business_rule_data_element e JOIN business_rule r ON r.business_rule_uid=e.business_rule_uid
WHERE r.rule_name='asi_Notepad_Class' ORDER BY 1,2;   -- expect 4 rows
```

## Rollback
Rule Manager: set `asi_Notepad_Class` inactive and `kb_Notepad_Class` active; recycle pools. Nothing was dropped, so this reverts completely.

## Dependencies / notes
- `asi_RMA_Reason_Note_Validator.TemplateLabels` repeats the RMA / RMA Credit Only wording. If a default note's labels change here, change them there.
- To change a default note later: edit the table in `asi_Notepad_Class.cs`, bump the version, rebuild, copy, recycle. (Before: edit a SQL function.)
- Prod has the same registration as BRR (uid 57, checked in the nightly DW restore 12/1). Re-check the Prod row before cutover (uids and flags differ per environment).
- Flagged and left alone: `CSharp\kb_Order_Validator_v2.cs` (`kb_` retirement candidate).

## Change 12/1 (Jessica Martin, SA 60000): RMA template gets a Reason line
- Class **RMA** now fills four lines: `Original Order #:` / `Restock Fee:` / `Return Status:` / `Reason:`. RMA Credit Only is unchanged.
- Version **1.0.1.0** (12,288 bytes). This is an intentional difference from the old SQL function, so the 52/52 equivalence proof no longer applies to the RMA row (all other rows unchanged).
- Deploy order: the SA 60000 validator (1.0.4.0, below) FIRST, then this DLL. If this DLL went first, a template-only note would contain the `Reason:` label, which the old validator counts as real text.
- Test: pick class RMA, expect four lines with Topic `RMA`; save a CDN RMA with the template untouched, expect the block popup.


## Prod go-live 12/2 (actual)
- Prod uids: `asi_Notepad_Class` 165, `asi_RMA_Reason_Note_Validator` 166 (BRR 168/167, Play 166/165). Registered inactive, then activated by Mark 12/2 ~3:45 PM; `kb_Notepad_Class` (uid 57) set inactive in the same step.
- Pre-activation check caught two element errors (notepad rule missing `topic`; validator had `d_dw_oe_hdr_notepad_dataentry.topic` where `.order_no` belongs). Mark fixed; re-read in SQL = 4 and 7 elements, settings identical to BRR. Always re-read after saving.
- DLLs on the Prod share (`\\asp21fs1.ahi.local\Prod\BusinessRulesDLL`): validator 1.0.4.0 (172F435474A4), notepad 1.0.1.0 (21B0CBE68B59), copied 12/1 5:27 PM. These Reason-line builds had only an offline test (7/7); Play still had 1.0.2.0 / 1.0.0.0.
- Open: existing-notes backfill (blank `Reason:` line) waits on Jessica. Script pattern: `Sql-Scripts\SA60000-Play-Add-Reason-Line-5-Notes-TEST.sql` (pinned note_ids, backup table, count-checked transaction). Prod needs IT approval, small batches, tell Tony first.
