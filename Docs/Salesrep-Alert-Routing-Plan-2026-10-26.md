# Salesrep alert routing — plan
**2026-10-26, MG.** Sequenced after the Play salesrep-assignment test. Nothing here touches Prod without a go-ahead.

## Where we are

- **Blank sales rep email on the Low Margin alerts is two separate problems**, neither fixed by the To→CC change that threw the client error.
  - `<primary_salesrep_email>` comes from `contacts.email_address` (`p21_view_alert_oe_OrderEntry` line 118, via `oe_hdr_salesrep.primary_salesrep='Y'` → `contacts.id`).
  - **House accounts** (All Surfaces House Supplies 7913 = 24,407 orders/60d, Shag Tools House 281, House Flooring/Surfacing, Walcro House ###, Vendor Rep, `( Unassigned )`) have no mailbox **by design**. They are the real source of `Sales Rep <>` and are correct as-is.
  - **17 real reps were on `@alltileccs.com`** — a dead domain. Not blank; looks deliverable, goes nowhere. Candidate cause of the send failures (`reason_cd 1060` "Email system down").
- **Play test passed 10/26:** 13 reps swapped to `@allsurfaces.com`, all resolving through `p21_fn_validate_email_address`. Prod untouched.
- **Not yet proven:** end-to-end token rendering. `p21_view_alert_oe_OrderEntry` is gated on `pending_alerts.marked_for_processing_flag='Y'`, so it is empty except while an alert is queued — it can only be verified by a live fire.

---

## Step 1 — Prove it in Play, with no email leaving

1. Stub `dbo.p21_sp_send_mail` in Play to log its parameters to a table and `RETURN 0`. Single choke point for both SMTP and MAPI.
   - Restore script already captured: `Sql-Scripts\Alerts\RESTORE-p21_sp_send_mail-Play-ORIGINAL.sql`
   - **While stubbed, no Play email of any kind sends** — order acks, invoices, anyone else's testing. Keep the window short and tell anyone testing.
   - Rejected alternatives: `enable_email_functionality` is referenced by zero SQL modules (client-side only); changing `email_type` off `SMTP` blanks the sender and reroutes to MAPI rather than nowhere; `alert_queued_mail` has no CC/BCC columns.
2. Fire the validated Play case from 9/29: customer **3015065** Guy's Floor Service Denver, item **`TRAORX-6683`**, loc **380**, qty **60**, price typed **20.00**. Expect exactly one email from 110, none from 104.
3. Read the log table: confirm the To line carries `@allsurfaces.com`, no `<email_not_found/>`, and CC/BCC are as configured.
4. Restore `p21_sp_send_mail`. **Verify the restore** before walking away.

Play is otherwise safe for this: every active recipient on 104/105/106/107/110 is `mgoldyn` only, `<rsm_email>` inactive, no `<primary_salesrep_email>` recipient at all.

## Step 2 — Prod: the 13 domain swaps

**DONE 2026-10-28 (Prod, ASP21DB1/P21, run by MGOLDYN):** preview showed 13 rows, every local part identical, all logins `delete_flag='N'`; update returned `rows_changed = 13`, `leftover = 0`. Rollback statements were in the section 3 output. Not yet re-read through the alert view (section 5) - do that on the next session. Unblocks Step 4: 108 low-margin orders (120d, DW) would otherwise have been routed to a mapped rep on `@alltileccs.com`.

Script: `Sql-Scripts\Alerts\Fix-Salesrep-Email-Domain-Swap.sql` (section 4 commented out — running it is a deliberate act).

- Scope is **only a domain swap**: identical local part required, so even a wrong fuzzy name match cannot change the address to a different person. Only the text after `@` can ever change.
- Capture the rollback output (section 3) before running.
- **Blast radius to state out loud:** `contacts.email_address` is read by anything that emails that contact, not just the alert — order acknowledgements included. For these 13 that is the point, but it is wider than "fix the alert."
- **4 excluded reps need a human answer, not a script:** Craig Schrupp, Craig Toth, Nicole Collins, Peter Breunig have the correct address on a `delete_flag='Y'` login yet are primary rep on live Prod orders. Either the login is stale or they have left.
- The **66 NULL** contacts are out of scope here — that is the 9/23 script (`Fix-Blank-Salesrep-Emails-From-Login.sql`), never run on Prod, and most of that population is house accounts or reps with no login.

## Step 3 — kb_ comclass table: review, decide, then email Matt

Draft email is written and sitting unsent in Drafts ("kb_table_customer_comclass_salesrep - retire it and re-point its readers at asi_?"). **Review the objects first, then send it with findings rather than a bare question.**

Definitions dumped to `Sql-Scripts\KB-Usage\comclass-readers\`.

**Settled already (10/8 — do not re-derive):** `asi_` is the real hand-maintained source. `kb_` is a derived snapshot, TRUNCATE+INSERT rebuilt nightly by `kb_proc_evaluate_salesrep_assignments`, step 3 of Agent job `_asi_Nightly_Procedures(about_3am)` — **enabled, ran today**. `kb_fn_get_salesrep` was re-pointed to `asi_` on 2025-01-01. The kb_→asi_ copy proc was dropped 10/8.

**Still actively read** (`dm_db_index_usage_stats`, since the 9/20 restart): 1,415 seeks + 117 scans, last read **today 10:12 AM**. So it cannot just be dropped.

| object | what to decide |
|---|---|
| `kb_view_customer` (5 refs) | heaviest consumer; re-point to `asi_` + `sales_manager_value` logic |
| `ds_view_customer` (4 refs) | also a `ds_` retirement target — see `project_ds_view_transfers_retirement` |
| `bi_view_perm_customer_user` (5 refs) | Power BI permissions; confirm DW impact before touching |
| `kb_view_customer_sales_managers` (1) | small, likely trivial re-point |
| `kb_view_customer_mailing_list_flooring` (2), `kb_view_customer_x_displays` (1) | read-only consumers, lowest risk |
| `kb_fn_get_salesrep_from_table` (1) | distinct from `kb_fn_get_salesrep`, which already uses `asi_` |
| `kb_proc_ssrs_sales_dsr` (2) | SSRS — find the report before changing |
| `kb_proc_commission_report_individual` (1) | 68 KB / 1,573 lines; **commission — handle last, highest blast radius** |
| `kb_proc_customer_listing_salesrep_assignments` (7) | most references of any reader |
| `kb_proc_sched_oe_line_ud_oe_salesrep_id` (1) | scheduled variant; check whether anything calls it |
| `kb_proc_evaluate_salesrep_assignments` (3) | **the writer.** Keep running — its real job is stamping commission reps on order/invoice lines |
| `kb_proc_evaluate_salesrep_assignment` (9, singular, 2020) | has DELETE/INSERT but **no job calls it** — likely dead, candidate to drop |
| `kb_trigger_oe_line_oe_salesrep_id` | already **disabled**; dead path |

**Differences to preserve if re-pointing:** `kb_` omits sample commission classes and unassigned house reps and carries `sales_manager_value`; `asi_` adds `company_id` and `row_status_flag`.

**Flag in the same pass:** four surviving `asi_proc_customer_comclass_salesrep_*` procs (`_custsearch`, `_p21_custrep_alignment`, `_replace_all`, `_set_assignment`) all write `asi_` and none has executed since the 9/20 restart, while users wrote 16,884 rows in that window — so the IIS tool writes the table directly and these may be orphaned. `_p21_custrep_alignment` and `_replace_all` could overwrite assignments wholesale if run by hand. None has been read yet.

## Step 4 — The product-aware rep question (keep separate)

Do **not** bundle this with Step 3. From 10/8: `oe_hdr_salesrep.primary_salesrep='Y'` is not product-aware, so the alert emails the wrong person on accounts split by product line (order 6197885, Jay Henges — PAD alert went to Jeff Haupt instead of Andy Thuston). Measured over 120 days / 7,207 alerting orders: mapping agrees on 3,953, **names a different rep on 1,848**, no mapping on 1,402.

The fix would read `asi_table_customer_comclass_salesrep` keyed on `inv_mast.commission_class_id` (**not** `oe_line.item_commission_class_id`, which is blank). Before building: check `asi_` for the 1090 (unassigned) and 38888 (conflicting) sentinels that `kb_fn_get_salesrep` returns.

## Step 5 — Still open from earlier, unrelated to the above

- **`Check-Stuck-Alert-Emails.ps1` is not scheduled.** Only one log exists (9/25 hand-run), which is why neither the 10/12 nor the 10/26 failures were captured. Wiring it into the profile is the cheap fix.
- **The IT mail-relay log ask is still unsent** — five weeks, five incidents. Three of four diagnosed failures point at the relay, not P21. Relay logs for the exact `alert_queued_mail.date_created` timestamps would settle whether the alltileccs addresses were being rejected.
- **The failed queue rows were never read.** Capture `alert_queued_mail` before dismissing P21's login warning — clearing the warning deletes the row.

## Decisions needed from you

1. Go-ahead to stub `p21_sp_send_mail` in Play (Step 1).
2. Go-ahead for the 13 Prod domain swaps (Step 2) — and a call on the 4 delete-flagged reps.
3. Whether the Matt email goes as-is or waits for your review of Step 3's objects.
