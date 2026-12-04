# Deployment Guide — SA 60000: RMA note required for reason OTHER / CDN

> Produced during development 2026-12-01. Update as the artifact changes; commit with the code.
> Status: **BUILT LOCALLY, helper logic unit-tested. NOT copied to any share, NOT registered, NOT tested in P21.**

## Ask
Jessica Martin (Customer Experience, ticket SA 60000): when a user creates an RMA in RMA Entry and the
reason code is **Other** or **CDN**, require a note. The reason field is already required by P21; the
note is not. Confirmed with Jessica by Mark 12/1: "a note whenever the reason code is Other or CDN".

## Artifact
- Source: `CSharp\asi_RMA_Reason_Note_Validator.cs` (single copy; the project links to it).
- Project: `C:\Business_Rules\Projects\asi_RMA_Reason_Note_Validator\` (C# 7.3, .NET Framework 4.8,
  like the other `asi_` rules; `asi_Order_Validator_t2` is 4.7.2 only because of its Atlas dependency). Output `bin\Release\asi_RMA_Reason_Note_Validator.dll`, **v1.0.0.0**.
- Build: `MSBuild asi_RMA_Reason_Note_Validator.csproj -p:Configuration=Release -p:ReferencePath="C:\Business_Rules\References"`
  (VS2022 MSBuild). **Bump AssemblyVersion on every rebuild** — a rebuilt DLL keeps running the old binary
  until the middleware pool recycles, and the version is the only way to tell which binary ran.
- No SQL objects, no DLL dependencies beyond `P21.Extensions`. Does not touch `asi_Order_Validator_t2`
  (which deliberately skips RMAs).

## Behaviour
On Order Entry save, if `d_oe_header.rma_flag = 'Y'` (and not cancelling), reason code
(`reasoncodeshdr.lost_sales_id`) is `OTHER` or `CDN`, and no undeleted header note in
`d_dw_oe_hdr_notepad_dataentry` has real text -> **block the save** with a message pointing at Order
Notes > Add Note. Any other reason, any normal order or quote: no effect.
- "Real text" = note text left after removing the template labels the Notepad Class rule pre-fills
  (RMA: `Original Order #:`, `Restock Fee:`, `Return Status:`; RMA Credit Only: `Original Order #:`,
  `Reason for Credit Only:`, `Replacement Order #:`). An untouched template does not count. Set
  `RejectUntouchedTemplate = false` to accept any non-empty note.
- Any notepad class counts (RMA, RMA Credit Only, anything else). Not filtered on class.
- **Fails open**: missing table, missing column, or any exception -> save is allowed, message explains.
- Template labels come from `dbo.kb_fnt_br_notepad_class_defaults`. If that function is replaced
  (kb_Notepad_Class cleanup), keep `TemplateLabels` in the rule in step.

## Dependencies & deploy order
1. Data warehouse facts (read-only, 12/1): reason lives in `lost_sales_transaction` (`transaction_code_no`
   2145, `transaction_no` = RMA no); IDs `OTHER` and `CDN` active (704). Notes in `oe_hdr_notepad`.
2. **Reason and notes are NOT in the database at validation time** — they are written after save passes.
   The rule reads the in-memory DataSet, so the two DataWindows below MUST be registered as data elements.
3. Order: Play -> Training -> Prod. Per environment: copy DLL, register INACTIVE, verify elements, activate.

## Registration (per environment) — Rule Manager UI, never raw SQL (counter-managed table)
| Setting | Value |
|---|---|
| rule_name | `asi_RMA_Reason_Note_Validator` |
| class_name (bound DataWindow) | `d_oe_header` (same as `asi_Order_Validator`; NOT the window name) |
| apply_during_save_flag | `Y` |
| run_type_cd | `3424` (synchronous) |
| internal_rule_flag | `N` |
| row_status_flag | **705 (inactive) first**, 704 only after the checks below |

Binding source in BRR (checked 12/1): `asi_Order_Validator` is NOT registered there; the live save-time validator is `kb_Order_Validator_v2` uid 133 (d_oe_header, save Y, 3424, 704). Copy its binding. Re-verify before creating:
`SELECT rule_name, class_name, apply_during_save_flag, run_type_cd, internal_rule_flag, row_status_flag FROM business_rule WHERE rule_name IN ('kb_Order_Validator_v2','asi_Order_Validator');`

Data elements to register (only registered fields reach the rule):
| DataWindow | fields |
|---|---|
| `d_oe_header` | `rma_flag`, `cancel_flag`, `order_no` |
| `d_dw_lost_sales_transaction_oe_hdr` (client calls it reasoncodeshdr) | `lost_sales_id` |
| `d_dw_oe_hdr_notepad_dataentry` | `note`, `delete_flag` (`topic` optional) |

> **Saving a rule in Rule Manager replaces its ENTIRE data element list** (damaged `asi_Order_Validator`
> uid 133 on 9/1). Snapshot `business_rule_data_element` for this rule before AND after every registration
> or edit, and re-check it is complete. Do not re-save from the UI after it is verified.
> **Exactly one 704 row** per rule name afterward (re-registering does not replace the old row).

## Deploy steps
1. Build (above). Confirm DLL v1.0.0.0, TFM v4.8.
2. Copy `asi_RMA_Reason_Note_Validator.dll` to the environment's `BusinessRulesDLL` folder (Play/Dev
   first). New file; nothing to save aside.
3. Register INACTIVE with the binding + data elements above. Verify elements in SQL.
4. Activate (704). **Recycle the middleware app pools** (`API-P21BusinessRules - P21 SOA*` on AHI-API1;
   elevated `appcmd recycle apppool`, see `asi-order-validator.md` step 8). Copy alone does nothing.
5. Test (Play, **never an RMA in Prod** — it is a real record and emails POI via the SA 59311 alert):
   | Case | Expect |
   |---|---|
   | RMA, reason OTHER, no note | BLOCKED, message shown |
   | RMA, reason CDN, no note | BLOCKED |
   | RMA, CDN, class RMA note left as untouched template | BLOCKED |
   | RMA, CDN, class RMA Credit Only note untouched | BLOCKED |
   | RMA, CDN, note with real text | saves |
   | RMA, OTHER, real text | saves |
   | RMA, SHIPPING / DAMAGED / any other, no note | saves (no effect) |
   | Normal order, no note | saves (no effect) |
   | Cancel an RMA | saves (no effect) |
   First run: **confirm `reasoncodeshdr.lost_sales_id` carries the ID (`OTHER`/`CDN`) and not the
   description** — header fields on the Order Validator sometimes return the description. If the CDN case
   is not blocked, check `business_rule_log` for the rule and compare the logged value.
6. Training, then Prod (inactive first, same checks, pools recycled).

## Verification SQL
```sql
SELECT TOP 20 date_created, log_action, return_value, LEFT(return_message,200) msg, user_id
FROM business_rule_log WHERE rule_name = 'asi_RMA_Reason_Note_Validator' ORDER BY date_created DESC;
-- one row, 704:
SELECT rule_name, class_name, apply_during_save_flag, run_type_cd, row_status_flag
FROM business_rule WHERE rule_name = 'asi_RMA_Reason_Note_Validator';
```

## Rollback
Rule Manager: set `asi_RMA_Reason_Note_Validator` inactive (705); recycle the pools. No DB objects were
created, nothing else changes. Delete the DLL later once confirmed unused.

## Heads-up for the requester
- Since 9/1 (data warehouse, through last night): 3,091 CDN RMAs, 144 with any note (~5%); 786 OTHER RMAs,
  120 with any note (~15%). CDN users will notice the new rule the most.
- The note must be added on **Order Notes > Add Note** before saving; the pre-filled template alone does
  not satisfy it.
- Applies to every RMA entered in RMA Entry, all users.

## Related
- `Deploy-Guides\asi-order-validator.md` (registration + CAS lessons), `SA-59311-rma-reason-code-alert-to-poi.md`
  (same RMA reasons; alert is separate and unaffected).
- Follow-up: retire `kb_Notepad_Class` (supplies the template text) — tracked separately.

## Pre-registration checks, BRR (P21BusinessRules @ ASP21DB1-DEV, read-only, 12/1)
- No existing `asi_RMA_Reason_Note_Validator` row (clean). Last uids: `business_rule` 165, `business_rule_data_element` 2903.
- Both rule tables use **IDENTITY** (not `dbo.counter` sequences): `IDENT_CURRENT` = max uid on both, no drift. The P21-counter check does not apply to these tables.
- `reasoncodeshdr` / `lost_sales_id` is **not registered on any rule** yet, so this is the first use. If the Rule Manager field picker does not offer it, stop and tell Claude (do not guess another name).
- Elements already in use by other BRR rules, so known-good names: `d_oe_header` {order_no, rma_flag, cancel_flag}; `d_dw_oe_hdr_notepad_dataentry` {note, delete_flag, topic}.
- Other rules on `d_oe_header` that touch RMAs: `kb_RMA_IBFSurcharge_Add` (uid 90) — confirms RMA Entry saves through `d_oe_header`.

## Rule Manager screen settings (New Business Rule, verified against live BRR rows 12/1)
Values taken from how `kb_Order_Validator_v2` (uid 133) and `kb_RMA_IBFSurcharge_Add` (uid 90) are stored.
| Tab / field | Set to | Why |
|---|---|---|
| Configuration Options > Rule Type | **Validator** (code 2877) | Same as kb_Order_Validator_v2. The other options (Workflow, On Demand) are wrong. Until a type is chosen, Apply Rule On / Run Type / Trigger boxes are greyed out. |
| Global Rule | unchecked | `apply_globally_flag = N` on every existing rule |
| Apply Rule On | **Save** | `apply_during_save_flag = Y`. Field Edit would fire on a field change, not at save, so it could not see the notes. |
| Multi-Row | **CHECKED** | REQUIRED. Without it P21 throws "Data.Set cannot be accessed in a non-multi-row rule" and the rule skips its check. kb_Order_Validator_v2 (uid 133) is also multirow_flag = Y. (First version of this guide wrongly said unchecked; found in BRR 12/1.) |
| Run Type | **Synchronous** (3424) | a validator must be synchronous to block a save |
| Enabled For Version | Both | same as every existing rule |
| Trigger Rule in OE Windows | **RMA Entry only** (`rma_entry_flag`) | RMA Entry is the window users create RMAs in. Order Entry and Front Counter stay unchecked, so the rule never runs on normal orders. (`kb_Order_Validator_v2` has RMA Entry unchecked, which is why the order validator never sees RMAs.) |
| Field Selector | bind to `d_oe_header`, field `rma_flag` (BRR 12/1 shows it bound to `d_dw_lost_sales_transaction_oe_hdr` / `lost_sales_id`, which also works); add the data elements table above | |
| Active/status | leave **inactive (705)** until the elements are verified | |

## BRR registration check 12/1 (uid 166) — two problems found, v1.0.1.0 built (superseded by 1.0.2.0, see below)
- Registered **active (704)**, not inactive. Fine in Dev; still register inactive first in Training/Prod.
- Reason DataWindow is named **`d_dw_lost_sales_transaction_oe_hdr`** in the picker, not `reasoncodeshdr`. Code now reads that name (falls back to `reasoncodeshdr`).
- `note`, `topic`, `delete_flag` were registered under **`d_oe_header`**, not `d_dw_oe_hdr_notepad_dataentry`. The notes table would arrive missing. Fix in the Field Selector (pick the fields under the notepad DataWindow), then verify in SQL.
- v1.0.0.0 -> **v1.0.1.0**: reads the new reason table name and lists the tables it received in its fail-open message. A rebuilt DLL needs a pool recycle before it runs.

## IMPORTANT: `d_dw_oe_hdr_notepad_dataentry` only exists when an active note exists (Mark, 12/1)
P21 does not pass the notes DataWindow to the rule unless the order has at least one **active note**. With
no note, the table is simply **absent** from `Data.Set`.
- **Design consequence (v1.0.2.0):** an absent notes table is treated as "no notes" -> the rule BLOCKS
  (reason OTHER/CDN). v1.0.0.0/1.0.1.0 treated it as a binding problem and skipped the check, which would
  have let every note-less RMA save. **Do not deploy 1.0.0.0 or 1.0.1.0.**
- **Trade-off:** the rule can no longer tell "no notes" from "notepad fields not registered". If the
  notepad elements are ever missing from `business_rule_data_element`, valid RMAs would be blocked.
  The guard is the test below (CDN + real note must SAVE) plus the element check in SQL. Re-run the
  element check after any save of the rule in Rule Manager.
- **What counts as "active":** a note row that is not deleted (`delete_flag` not `Y`). A note the user
  deleted on the Order Notes tab still sits in the data with `delete_flag = Y` and does not count.
- Test impact: case 1 (CDN, no note) is the real proof the table-absent path works; case 5 (CDN with a
  real note) proves the notepad registration works. Both must pass.

## BRR test 12/1: block works; the note fields had silently UNCHECKED (root cause of "note added, still blocked")
- With v1.0.2.0 running: CDN + no note was **blocked** (correct). Adding a real note still blocked.
- Cause: when Mark reloaded the rule in Rule Manager, the three notepad fields (`note`, `topic`,
  `delete_flag` under `d_dw_oe_hdr_notepad_dataentry`) showed **unchecked**. With them unregistered the
  notes table never reaches the rule, and (by design, see above) "table absent" = "no notes" -> block.
  Re-checking them fixed it. Same Rule Manager behaviour as the 9/1 `asi_Order_Validator` damage.
- **Rule of thumb for this rule:** after ANY Rule Manager open/save, re-read the element list in SQL
  (7 rows: `d_oe_header` order_no, rma_flag, cancel_flag; `d_dw_lost_sales_transaction_oe_hdr`
  lost_sales_id; `d_dw_oe_hdr_notepad_dataentry` note, topic, delete_flag). Symptom of a dropped
  notepad element = every OTHER/CDN RMA blocked even with a note. Symptom of a dropped reason element
  = rule skips with a "reason code table was not passed" message.
- A temporary diagnostic build (1.0.3.0) was made and **not needed/not deployed**. Carry 1.0.2.0 forward.

## ACTUAL working registration (read from BRR uid 167, 12/1) — use this for Play / Training / Prod
This supersedes any binding line above that says `d_oe_header` / `rma_flag`. The rule that passed all BRR tests is bound to the REASON field:

| Setting | Value |
|---|---|
| Rule name / type | `asi_RMA_Reason_Note_Validator` / Validator (2877) |
| Bound DataWindow / field | `d_dw_lost_sales_transaction_oe_hdr` / `lost_sales_id` |
| Window | `w_order_entry_sheet` ("RMA Entry") |
| Apply Rule On | Save (`apply_during_save_flag` Y) |
| Run Type / Version | Synchronous (3424) / Both (1423) |
| Multi-Row | **Y** (needed for `Data.Set`) |
| Trigger Rule in OE Windows | **RMA Entry only** (`rma_entry_flag` Y; Order Entry N, Front Counter N) |
| Run for all | Y, internal_rule_flag N |
| Data elements (7) | `d_dw_lost_sales_transaction_oe_hdr.lost_sales_id`; `d_dw_oe_hdr_notepad_dataentry.delete_flag`, `.note`, `.order_no`; `d_oe_header.cancel_flag`, `.order_no`, `.rma_flag` |

Binary: the 1.0.2.0 DLL tested in BRR (9,216 bytes, SHA-256 starts 0BC6F9D9A2F3). Copy THAT file between environments; do not rebuild per environment.
Source on disk had the temporary 1.0.3.0 diagnostic removed 12/1 (code now equals 1.0.2.0; a rebuild is not byte-identical, which is normal).

## Change 12/1 (Jessica Martin): `Reason:` added to the RMA template labels
- `TemplateLabels` now also strips `Reason:` (class RMA template gained a Reason line in `asi_Notepad_Class` 1.0.1.0). Validator version **1.0.4.0** (9,216 bytes).
- Retested offline against the built DLL (7 cases, all pass): the new 4-line template untouched = blank; old 3-line template and Credit Only template untouched = blank; `Reason: damaged on arrival`, an Original Order # filled in, and free text = real note; empty = blank.
- Deploy this DLL BEFORE `asi_Notepad_Class` 1.0.1.0 in every environment, then recycle the pool. Re-check the 7 data elements after any Rule Manager save (no registration change is needed, only a DLL replace).


## Prod go-live 12/2 (actual)
- Prod uids: `asi_Notepad_Class` 165, `asi_RMA_Reason_Note_Validator` 166 (BRR 168/167, Play 166/165). Registered inactive, then activated by Mark 12/2 ~3:45 PM; `kb_Notepad_Class` (uid 57) set inactive in the same step.
- Pre-activation check caught two element errors (notepad rule missing `topic`; validator had `d_dw_oe_hdr_notepad_dataentry.topic` where `.order_no` belongs). Mark fixed; re-read in SQL = 4 and 7 elements, settings identical to BRR. Always re-read after saving.
- DLLs on the Prod share (`\\asp21fs1.ahi.local\Prod\BusinessRulesDLL`): validator 1.0.4.0 (172F435474A4), notepad 1.0.1.0 (21B0CBE68B59), copied 12/1 5:27 PM. These Reason-line builds had only an offline test (7/7); Play still had 1.0.2.0 / 1.0.0.0.
- Open: existing-notes backfill (blank `Reason:` line) waits on Jessica. Script pattern: `Sql-Scripts\SA60000-Play-Add-Reason-Line-5-Notes-TEST.sql` (pinned note_ids, backup table, count-checked transaction). Prod needs IT approval, small batches, tell Tony first.
- Play backfill test #2 (12/2): `Sql-Scripts\SA60000-Play-Add-Reason-Line-2026-Open-RMA-TEST.sql` - class RMA, RMA order, order_date 2026+, not completed/cancelled; 137 notes in Play; rolls back unless the changed count equals the target count; backup table `zz_sa60000_notepad_backup_2026open` (drop after the test). Result not reported to me.


## Prod backfill of existing notes (12/3: approved by Jessica, planned for the night of 12/3)
- Script: `Sql-Scripts\SA60000-PROD-Add-Reason-Line-RMA-Notes.sql` (database P21, run in SSMS after hours). Only `oe_hdr_notepad` is updated; no order is saved, so no alert or email fires.
- Rows: class `RMA`, `delete_flag` N, note starts `Original Order #`, no `Reason:` yet, order is an RMA and not cancelled, order_date >= `@from_date` (default 2026-01-01), and (default) not completed. RMA-C and blank-class notes are NOT touched.
- Order of work: (1) run with `@dry_run = 1`, note the count (DW counts 12/2 for scope reference: 1,041 in 2026, 233 open, 2,981 total; Play 2026+open = 137); (2) set `@dry_run = 0` and `@max_expected` = that count; the script refuses if the live count is larger; (3) it backs up the rows to `zz_sa60000_prod_notepad_backup`, updates in batches of 250 with a 2 s pause, prints running totals, then verifies `still_without = 0`.
- Rollback: the restore UPDATE at the bottom of the script (from the backup table), then drop the table. Re-run is safe (notes with `Reason:` are skipped).
- Scope Jessica approved was not stated to the author of the script; the defaults mirror the Play test. Confirm before running.
- Before running: IT approval, tell Tony, off hours. Not verified by me: Play 137-note run result, the actual Prod count, the Prod run.
- **Prod backfill DONE 12/3 8:17 PM:** `Sql-Scripts\SA60000-PROD-Add-Reason-Line-2026-Open-RMA.sql` - 131 of 131 notes (open 2026 RMAs, standard 3-line template). Verified read-only: exact text match to backup + CRLF + `Reason: `, 0 still eligible, nothing completed/Credit Only touched, 3 hand-edited notes left alone. Backup `zz_sa60000_prod_notepad_backup_20261203` kept until Jessica signs off. The other script `...-RMA-Notes.sql` was not run; retire it.
