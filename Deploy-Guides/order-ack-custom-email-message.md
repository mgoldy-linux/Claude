# Deployment Guide — Order Acknowledgment Custom Email Message (SA 53475)

> **Status (2026-09-04): verified in P21Play; Prod deployment underway — table + DLLs done, registrations remain.** `dbo.asi_email_context_flag` now exists in Prod with the correct grants, both DLLs are staged, and neither rule is registered yet. See `## 2026-09-04 — Prod deployment (in progress)` below for exactly where to pick up. Sections written before 2026-08-26 (Artifact(s), Target environments, Deploy steps) still describe the pre-deployment "blocked on Matt / nothing in Play" state and need a fuller reconciliation pass — trust the dated sections.

> Produced during development. Update as the artifact changes; commit with the code.

## 2026-11-20 — the ASAP message printed twice in Dev: duplicate registration (fixed)

Mark sent a test Order Acknowledgement from **P21Dev** and the ASAP sign-up text
came through **twice**.

**Cause: `asi_oe_email_close_diag` was registered twice**, both rows active and
identical in everything that matters:

| uid | created | status | run type | window / trigger | elements |
|---|---|---|---|---|---|
| **164** | 9/4/2026 5:44 PM | 704 | 3424 Sync | `w_email_response` / `cb_ok` | `memo`, `cb_ok` |
| **165** | 11/16/2026 5:30 PM | 704 | 3424 Sync | `w_email_response` / `cb_ok` | `memo`, `cb_ok` |

The 11/16 re-registration did not replace the 9/4 one, so the rule executed twice
per Send. **Proved from `business_rule_log`, not inferred** — two "Context flag
check" lines and two appends per click, and the second append's *input* already
contained the first message:

```
8830703  Original memo='test from order'                New memo='test from order + ASAP text'
8830705  Original memo='test from order + ASAP text'    New memo='test from order + ASAP text + ASAP text'
```

**Fix:** Mark deleted uid 164 in Rule Manager. **Verified read-only afterwards:**
one row left (uid 165), and the 12:46 PM re-test logged a single context check and
a single append (log_uid 8830712 / 8830713).

**Only Dev was affected.** P21Play, P21BusinessRules and P21Upgrade each hold
exactly one `asi_oe_email_close_diag` (uid 164); P21Training holds none of these
rules.

### The rule has no defence against a second execution — recommended, not built

`asi_oe_email_close_diag.cs` appends unconditionally:

```csharp
string newMemo = originalMemo + CustomMessage;   // no check for text already present
```

Any double fire therefore doubles the text. The guard:

```csharp
if (originalMemo.IndexOf("allsurfaces.com/asap", StringComparison.OrdinalIgnoreCase) >= 0)
    LogRuleInfo("ASAP message already present -- skipping append.");
else
    row["memo"] = originalMemo + CustomMessage;
```

Needs an `AssemblyVersion` bump, a rebuild and a DLL copy to the shares, plus a
client restart (AppDomain caching). **Mark has not decided — it is a
recommendation, nothing is built.**

### Post-registration check to run every time

A leftover registration is silent; it only shows as doubled output. After
registering or re-registering any rule:

```sql
SELECT business_rule_uid, row_status_flag, date_created, last_maintained_by
FROM   dbo.business_rule
WHERE  rule_name = 'asi_oe_email_close_diag';     -- want exactly ONE active (704) row
```

### Measured the same day, NOT fixed

- **P21Play has no `asi_oe_order_ack_email_subject` registration at all**, and its
  `asi_email_context_flag` (uid 163) carries only `form_type`, not `document_nos`.
  This guide and the env tracker both claimed Play was "deployed and confirmed";
  Play's actual rows are 163 + 164.
- **Play and Upgrade still run the context flag Asynchronous (3423)** against a
  Synchronous `close_diag` — the race flagged on 11/02. Dev and BRR are both
  Synchronous.
- **P21Dev's subject rule (uid 166) is missing the `company_id` element**, so it
  logged `(no company filter)`. BRR's (uid 165) was fixed on 11/16 and now has
  `cb_ok` + `company_id` + `subject`.

### Schema traps hit while querying

`business_rule` has **no `assembly_name`** column (use `class_name`), and
`business_rule_log` has **no `business_rule_uid` and no `log_message`** — join it
on `rule_name` and read `return_message`. Also: the **Dev SQL host clock runs an
hour behind the laptop** (server 12:35 PM = Outlook 1:35 PM), which is why the
1:36 PM email matches a 12:35 log row.

## Artifact(s)
- `CSharp\asi_oe_email_close_diag.cs` — **confirmed-working design, fully proven, plain text only**: an On-Demand rule attached directly to the OK button (`cb_ok`) on window `w_email_response`, appending to `memo` via `Data.Set` (multi-row) *after* the user's own comments. Both open diagnostic questions are now closed (2026-07-30): `memo` does not render HTML (tag came through literal), and image attachment/embedding is a confirmed dead end that can crash the P21 client (see Backward-compatibility notes). **The real (non-diagnostic) production rule based on this design has not been built yet** — blocked on Matt Munson for (1) which database to use for UAT and (2) the exact Marketing text — this file still writes a test marker, not the intended message.
- `CSharp\asi_oe_order_ack_custom_message_t3.cs` — On-Event rule on `FormPreEmail`, pre-fills blank lines + message before the window opens. Built, never registered/tested. Now a documented **fallback only**, not the primary plan.
- Superseded: `asi_oe_order_ack_custom_message_t1.cs` (caused a live-customer incident — see below, do not reuse), `asi_oe_order_ack_custom_message_t2.cs` (confirmed working, still the only `_tN`-family version actually registered)
- Ticket: SA 53475 (assigned 2026-08-26; the 2026-07/08 development work predates it)

## Target environments
- **P21 Business Rules** (mgoldyn's own testing) → **Play** (user-facing testing) → Prod
- **Currently registered (as of 2026-08-10, post-refresh recovery):** `asi_email_context_flag` (uid 163, On-Event/FormPreEmail, Synchronous) and `asi_oe_email_close_diag` (uid 164, On-Demand/`cb_ok` on `w_email_response`, Synchronous — see 2026-08-10 note below). `t2` is **NOT currently registered** — see below, open decision. Nothing registered in Play or Prod.

## 2026-08-10 — refresh wiped all 3 rules, 2 of 3 manually recovered
The P21BusinessRules refresh-from-Prod deleted `asi_email_context_flag`, `asi_oe_email_close_diag`, and `t2` outright — `business_rule` is not part of either refresh script's capture/restore (a known, still-unfixed gap; see `project_p21businessrules_refresh.md`).
- **Recovered:** `asi_email_context_flag` table (`Create-asi-email-context-flag.sql`, re-run clean) and both rule registrations, verified via direct SQL (single row each, `row_status_flag=704`), then proven with a real controlled test send — the delivered email contained the marker.
- **Open, unexplained:** `asi_oe_email_close_diag` came back registered as **Synchronous** (`run_type_cd=3424`). Every prior confirmed-working test of this exact rule (2026-07-29/30) was **Asynchronous** (3423), and this guide's own "Dependencies" section below states the dropdown always reverts to Asynchronous for this attach path regardless of selection. It didn't revert this time, and the rule still worked in the live test. Not proven safe long-term, just proven to work once — re-verify on the next registration cycle rather than assuming this is now the expected value.
- **NOT recovered, decision pending:** `t2` (the FormPreEmail pre-fill fallback) was also deleted and was **not** re-registered as part of this recovery. Its `CustomMessage` constant is still test placeholder text ("Life is basically just opening 40 tabs..."), so its absence isn't actively harmful — with it gone, that placeholder can no longer land in a real customer's Order Ack email through this environment's live SMTP. Decide whether to restore it (resumes the same latent placeholder-text risk) or leave it out until the real message/design is finalized with Matt.
- `t1` was never live at this point (already superseded before the refresh) — not affected.

## 2026-08-26 — SA 53475: Matt approved the text, deployed to P21Play

Supersedes the "blocked on Matt / nothing registered in Play" state described in **Artifact(s)**, **Target environments**, and **Deploy steps** above.

- **Approved message text** (Matt Munson): *"Sign up for ASAP (All Surfaces, All Products) where you can view pricing, see live inventory, and place orders! Register today at www.allsurfaces.com/asap."*
- `asi_oe_email_close_diag.cs` — swapped `TestMarker` for the approved text, de-diagnosticked the description/comments, rebuilt to **`1.0.0.8`**. `asi_email_context_flag.cs` unchanged.
- **Deployed to P21Play:** `asi_email_context_flag` table already existed there (structure verified, 0 rows). Registered both rules fresh — **uid 165** (`asi_email_context_flag`, On-Event/FormPreEmail) and **uid 166** (`asi_oe_email_close_diag`, On-Demand/`cb_ok` on `w_email_response`), both `multirow_flag=Y`, both `run_type_cd=3424` (Synchronous). Confirmed exactly one live registration of each via SQL.
- **Verified via the delivered email (read back through Outlook COM):** Order Ack send (order 6062152) got the ASAP text appended once, after the user's own note; an RMA Ack sent right after got nothing — the `asi_email_context_flag` scoping holds in Play.
- **Still open:** Prod deployment (per **Deploy steps**, adjusted: the DB question is answered — Play was UAT, Prod is next); deregister `t2`; the deferred two-windows-open concurrency edge case.

## 2026-08-31 — P21BusinessRules may still hold the pre-SA-53475 diagnostic rule

While adding the web Rule Manager screenshots below, the web set (captured in **P21BusinessRules**, `uiserver` client) showed `asi_oe_email_close_diag` as **v1.0.0.7** with the **DIAGNOSTIC** description and a `DIAG-MARKER-7A29` test value — i.e. the pre-SA-53475 rule. If that reflects the current BRR registration, that environment is appending `TestMarker` to real order-ack emails through its live SMTP. **Action:** redeploy `1.0.0.8` to P21BusinessRules or deregister the rule there.

## 2026-09-04 — Prod deployment (IN PROGRESS — resume here)

Matt approved the Prod rollout. Started 2026-09-03, paused 2026-09-04 partway through.

**Pre-flight against `P21` on `P21.allsurfaces.com` (read-only):**

| Check | Result |
|---|---|
| `dbo.asi_email_context_flag` | **missing** → **created 2026-09-04 08:21** (see below) |
| `business_rule` rows for either rule | **none** — clean slate, no duplicate-registration risk |
| `\\ASP21FS1.ahi.local\Prod\BusinessRulesDLL\asi_email_context_flag.dll` | present, 1.0.0.0, SHA-256 `7535F9AE…` |
| `\\ASP21FS1.ahi.local\Prod\BusinessRulesDLL\asi_oe_email_close_diag.dll` | present, **1.0.0.8**, SHA-256 `C39127CF…` |

**Both Prod DLLs are byte-identical to the Play copies that passed UAT** — the DLL step is already done. Do not rebuild or re-copy; doing so would forfeit that guarantee.

### ⚠️ Schema trap — the table must be created as `dbo.`, explicitly

The first Prod attempt created **`[AHI\mgoldyn].asi_email_context_flag`** and then appeared to fail on permissions. It was not a permissions failure:

- In **Play / BusinessRules** the login maps to `dbo` and is `db_owner`, so an unqualified `CREATE TABLE asi_email_context_flag` had always landed in `dbo` by accident.
- In **Prod** the login is `AHI\mgoldyn` with default schema `AHI\mgoldyn` and no `db_owner`, so the same statement created the table in the personal schema.
- `GRANT … ON dbo.asi_email_context_flag` then failed because that object didn't exist — SQL Server reports a missing object as *"does not exist or you do not have permission,"* which reads as a rights problem.

Rights are sufficient and no DBA escalation is needed: `HAS_PERMS_BY_NAME('dbo','SCHEMA','ALTER') = 1` (can create in dbo) and `IS_MEMBER('db_securityadmin') = 1` (grants will work). Not db_owner / db_ddladmin / sysadmin, and no `CONTROL` on dbo — none of which are required.

**`Create-asi-email-context-flag.sql` was rewritten 2026-09-04** to make this impossible to repeat: everything `dbo.`-qualified; the existence guard is now schema-aware `OBJECT_ID('dbo.asi_email_context_flag','U')` instead of `INFORMATION_SCHEMA.TABLES WHERE TABLE_NAME = …` (which matched *any* schema — with the stray copy present, a re-run would have printed "already exists — skipped" and left dbo empty, producing a deploy that looks clean and fails at runtime); a non-destructive warning listing any copy outside dbo with its row count; and a closing `SELECT` showing which schema the table actually landed in.

**The table must live in `dbo`** — both rules query it unqualified (`FROM asi_email_context_flag`, `MERGE asi_email_context_flag`). The C# was deliberately *not* changed to qualify it: that forces a rebuild of both DLLs and loses the byte-identical-to-UAT property. Fix the schema, not the code.

### Remaining Prod steps

1. ~~`DROP TABLE [AHI\mgoldyn].asi_email_context_flag;`~~ — **done 2026-09-04**, stray copy gone.
2. ~~Re-run `Sql-Scripts\Business-Rules\Create-asi-email-context-flag.sql` against `P21`.~~ — **done 2026-09-04 08:21** (run in SSMS). Verified after the fact: schema `dbo`; columns `user_id varchar(30) NOT NULL`, `is_order_ack bit NOT NULL`, `form_type varchar(255) NULL`, `updated_at datetime NOT NULL`; clustered `PK_asi_email_context_flag`; SELECT/INSERT/UPDATE granted to both `PxxiUser` and `p21_application_role`; 0 rows.
3. Register `asi_email_context_flag` — On Event → Form Printing Pre-Email Response Window; Field Selector `EmailDataMisc` → `form_type` (Selected only); **Multi-Row checked at creation**; enable for all users.
4. Register `asi_oe_email_close_diag` — On Demand, window `w_email_response`; Field Selector `d_dw_email_info` → `memo` (Selected) and Window Controls → Buttons → `cb_ok` (Selected **+ Triggers Rule**); **Multi-Row checked at creation** (not editable in place — changing it needs delete+recreate, which is how the 7/30 duplicate bug happens); enable for all users.
5. **Verify exactly one live registration each** before any test send:
   `SELECT business_rule_uid, rule_name, row_status_flag, multirow_flag, run_type_cd FROM business_rule WHERE rule_name IN ('asi_email_context_flag','asi_oe_email_close_diag')` — expect two rows, both `row_status_flag = 704`, both `multirow_flag = Y`.
6. Controlled test: a real Prod Order Ack with the To: address changed to yourself **before** clicking OK, then an RMA Ack immediately after as the negative test. Verify the delivered message body, not just `business_rule_log`.

### Side findings (not Prod blockers)

- **P21BusinessRules has two live `asi_oe_email_close_diag` registrations** — uid 164 (`multirow_flag=N`, silently fails its `Data.Set`) and uid 165 (`multirow_flag=Y`, appends). The 7/30 duplicate-registration bug has recurred. Combined with BRR's DLL still being **1.0.0.7**, that environment is appending `DIAG-MARKER-7A29` to real Order Ack emails over its live SMTP. Deregister the duplicate and either push 1.0.0.8 or deregister both.
- **`t2` is registered in no environment** (BRR, Play, Prod all checked) — the "deregister t2 after Prod" step is already satisfied.

## Reference screenshots — rule registration

From `asi_email_context_flag` (Google Drive doc, `repairgroup.gmi@gmail.com`). Rule Manager setup for the two rules — the context-flag gate rule and the OK-button diagnostic that consumes it. Image files in `order-ack-custom-email-message-img/` (`d##` = desktop client, `w##` = web/`uiserver` client).

**The two sets are from different environments and different rule versions — do not read them as one config:**

| | Desktop set (`d##`) | Web set (`w##`) |
|---|---|---|
| Env (`global_database`) | `P21Play` | `P21BusinessRules` |
| Client / version | desktop, 21.1.4559 | `uiserver` (web), 21.1.5813 |
| `asi_oe_email_close_diag` | v1.0.0.8 — "appends the ASAP sign-up message to memo" (SA 53475), memo test value `Sign up for ASAP (All Surfaces, All Products)...` | v1.0.0.**7** — "**DIAGNOSTIC** — appends TestMarker to memo", memo test value `DIAG-MARKER-7A29` |

The web set predates the SA-53475 rewrite. Treat the desktop set as the current-intent reference; the web set is a UI reference for what the browser Rule Manager exposes, not a second source of truth for the rule body.

### Desktop Rule Manager (P21Play)

**`asi_email_context_flag` (uid 163 — On-Event / FormPreEmail, the gate):**

![Rules tab — asi_email_context_flag selected, "Records whether the about-to-open email window is an Order..." description, assembly Version=1.0.0.0](order-ack-custom-email-message-img/d01-ctxflag-rules.png)

![Field Selector — Form Printing Pre-Email Response event, EmailDataMisc group, only form_type checked as Selected](order-ack-custom-email-message-img/d02-ctxflag-field-selector.png)

![Manage Permissions — "Enable business rule for all users" checked](order-ack-custom-email-message-img/d03-ctxflag-permissions.png)

![Configuration Options — Rule Type On Event, Multi-Row checked, Run Type Synchronous, Enabled For Version Both, Web Visual Rule URL blank, Trigger Rule in OE Windows all unchecked/greyed](order-ack-custom-email-message-img/d04-ctxflag-config-options.png)

![Test Business Rule — Results PASSED, form_type = "Order Acknowledgement", globals show P21Play / mgoldyn / p21dev.allsurfaces.com / 21.1.4559, multirow = Y](order-ack-custom-email-message-img/d05-ctxflag-test-passed.png)

**`asi_oe_email_close_diag` (uid 164 — On-Demand / `cb_ok` on `w_email_response`):**

![Rules tab — asi_oe_email_close_diag selected, "SA 53475 -- appends the ASAP sign-up message to memo on w_email_response window close (cb_ok), gated on asi_email_context_flag so it only..." description, assembly Version=1.0.0.8](order-ack-custom-email-message-img/d06-closediag-rules.png)

![Field Selector — d_dw_email_info group, memo checked as Selected; read-context fields visible (from_company "** Play 20260803 **", subject "SA 53475")](order-ack-custom-email-message-img/d07-closediag-field-selector-memo.png)

![Field Selector — Window Controls > Buttons, cb_ok (OK) checked as both Selected and Triggers Rule; cb_cancel and cb_print unchecked](order-ack-custom-email-message-img/d08-closediag-field-selector-cbok.png)

![Manage Permissions — "Enable business rule for all users" checked](order-ack-custom-email-message-img/d09-closediag-permissions.png)

![Configuration Options — Rule Type On Demand, Apply Rule On Field Edit, Multi-Row checked, Run Type Synchronous, Enabled For Version Both](order-ack-custom-email-message-img/d10-closediag-config-options.png)

![Test Business Rule — Results PASSED, memo field value "Sign up for ASAP (All Surfaces, All Products) where you can view pricing, see live in...", Modified = Y, Read Only unchecked, Row ID 1, char(4099)](order-ack-custom-email-message-img/d11-closediag-test-passed.png)

> Note the **Run Type = Synchronous** in d04 and d10 — this matches the unexplained post-refresh state flagged in the 2026-08-10 section above (every prior confirmed-working test was Asynchronous). Re-verify on the next registration cycle.

### Web Rule Manager (P21BusinessRules — older diagnostic version)

**`asi_email_context_flag`:**

![Rules grid — asi_email_context_flag, Selected checked, fuller description "Records whether the about-to-open email window is an Order Acknowledgment (via form_type) into asi_email_context_flag, for asi_oe_email_close_diag to read.", assembly Version=1.0.0.0](order-ack-custom-email-message-img/w01-ctxflag-select-rule.png)

![Field Selector grid — Form Printing Pre-Email Response Window tabpage, EmailDataMisc data window, form_type row checked in the SELECTED column (1-22 of 22 items)](order-ack-custom-email-message-img/w02-ctxflag-field-selector.png)

![Manage Permissions — "Enable business rule for all users" checked](order-ack-custom-email-message-img/w03-ctxflag-permissions.png)

![Configuration Options — Rule Type On Event, Multi-Row checked, Run Type Synchronous, Enabled For Version Both, Web Visual Rule URL blank](order-ack-custom-email-message-img/w04-ctxflag-config-options.png)

![Test Business Rule grid — Results PASSED, form_type = "Order Acknowledgement" (char(40)), client_platform = web, application_display_mode = uiserver, global_database = P21BusinessRules, version 21.1.5813, rf_location_id 221, run_type Synchronous, event "Form Printing Pre-Email Response Window", rule uid 0](order-ack-custom-email-message-img/w05-ctxflag-test-passed.png)

**`asi_oe_email_close_diag`:**

![Rules grid — asi_oe_email_close_diag selected (1-4 of 4 items), description "DIAGNOSTIC -- appends TestMarker to memo on w_email_response window close (cb_ok), gated on asi_email_context_flag so it only fires for Order Acknowledgment emails (that window is shared by Packing Li..."](order-ack-custom-email-message-img/w06-closediag-rules.png)

![Field Selector grid, SELECTED column filtered — only the 2 checked rows show (1-2 of 2 items): Memo (d_dw_email_info) Selected with Pass to Rule As note "Not the final message, see P21 Play", and OK / cb_ok (Window Controls > Buttons) Selected + Triggers Rule](order-ack-custom-email-message-img/w07-closediag-field-selector.png)

![Manage Permissions — "Enable business rule for all users" checked](order-ack-custom-email-message-img/w08-closediag-permissions.png)

![Configuration Options — Rule Type On Demand, Global Rule unchecked, Apply Rule On Field Edit, Multi-Row checked, Run Type Synchronous (greyed), Enabled For Version Both; assembly Version=1.0.0.7, DIAGNOSTIC description](order-ack-custom-email-message-img/w09-closediag-config-options.png)

![Test Business Rule grid — Results PASSED, memo field value "look for test message [DIAG-MARKER-7A29 --" (char(4099)), Modified = Y, Row ID 1; globals client_platform = web, global_database = P21BusinessRules, apply_on = Field Edit, type = On Demand, run_type Synchronous](order-ack-custom-email-message-img/w10-closediag-test-passed.png)

## Dependencies & deploy order
**Preferred design (OK-button, once built for real):**
1. Register as an On-Demand rule attached to window `w_email_response`, trigger control `cb_ok` (Field Selector: Window Controls > Buttons > OK — Selected + Triggers Rule checked).
2. Field Selector: also select `memo` (under `d_dw_email_info`) as Selected (not a trigger).
3. **Must register as Multi-Row = Yes** — required for `Data.Set` access; not editable in place after creation, requires delete+recreate to change.
4. Run Type/Rule Type dropdowns will show/revert to Asynchronous/On Demand regardless of selection for this attach path — expected, not a misconfiguration (the Async label does not mean fire-and-forget here, confirmed via a real delivered-email test).
5. **Before every test, confirm exactly one registration exists.** Delete+recreate cycles (needed whenever Multi-Row changes) leave old registrations behind if not explicitly deleted — two or three live copies attached to the same `cb_ok` button will all fire on one click, producing duplicated text in the email. Hit and fixed 2026-07-30.

**Fallback design (t3, FormPreEmail pre-fill):**
1. Register as an On-Event rule on **Form Printing Pre-Email Response Window** (`FormPreEmail`, `business_rule_event_uid = 24`).
2. Field Selector: under `EmailDataMisc`, select `form_type`, `memo`, `document_nos` (document_nos is log-context only).

No other artifact depends on this or must deploy first — it's a standalone rule either way.

## Backward-compatibility notes
- None — new rule, no prior version in production use.
- **Do not re-register `t1`.** It suppresses the Email Order Acknowledgment window (`display_response_window = "N"`) so the email sends automatically with no human review — this is what caused the 2026-07-28 incident (see below).
- **Do not attempt to attach or embed a file via `attachment`/`attachment_fullname`/`b_add_attachments`.** Confirmed `readOnly="Y"` on all three (2026-07-29); writing to them throws a client-side PowerBuilder error (`Invalid DataWindow row/column specified`) uncatchable from the rule's own code — not a file-path issue, retested with a UNC path with the same result. **Worse, confirmed 2026-07-30:** setting `b_add_attachments = True` specifically triggers a broken `Modify()` retry loop in P21's own `w_email_response` window script (unrelated to our rule) that **crashes the P21 client entirely** — found via a full `business_rule_log` dump showing 4 failed `Modify Expression: attachment_fullname.Visible/.Protect` attempts right before the crash. This is not just a dead end, it's a stability risk — the code has been removed from `asi_oe_email_close_diag.cs` for good. Do not re-add it without a fundamentally different approach (e.g. baking an image into the Crystal Report template instead).
- **`memo` does not render HTML.** Confirmed 2026-07-30 — an `<b>` tag test came through as literal text in the delivered email, not bold. Any future formatting must be plain text.

## ⚠️ Known incident — read before testing again
Testing `t1` in **P21 Business Rules** (`P21BusinessRules` DB) sent the placeholder test message to **4 real customers on real live orders** (Carpet One Inc, JSN Enterprises/My House of Carpets, Turner Ceramic Tile Inc, Carpet Weavers Inc of East Peoria — orders 6032097/6032117/6032208/6032267). Root cause: that database is refreshed from Prod with real customer data and **still has a working outbound SMTP path** — it is not a safe sandbox for email-sending rules by default. Apology emails were sent to all 4 recipients 2026-07-28 — incident response closed.

**Before testing t3 (or any future version):** pick an order where you personally control the recipient email address (edit the To: field in the window before clicking OK), not a live/ecommerce customer order. See `feedback_p21_test_env_live_email.md`.

## Deploy steps
**Not deployed yet — blocked on Matt Munson's answers to two questions (asked 2026-07-30, Outlook draft, awaiting reply): which database to use for UAT, and the exact Marketing text.** Once he answers:
1. Build the real (non-diagnostic) rule from `asi_oe_email_close_diag.cs`'s confirmed-working design: rename off the `_diag` naming, drop the test-marker logic, append Marketing's actual text to `memo` (after the user's existing content, plain text only — HTML is not supported).
2. Register as On-Demand, attached to `cb_ok` on `w_email_response`, Multi-Row = Yes, Field Selector fields per above. Confirm exactly one registration exists before testing.
3. In the database Matt specifies, deregister `t2` (the current active fallback) once the new rule is confirmed working.
4. Build/rebuild the DLL and deploy per the normal Business Rules DLL process for that environment.
5. Before promoting past the UAT database: retest with a controlled recipient, then proceed toward Play.

## Verification
- Print/email an Order Acknowledgment for a controlled test order (recipient set to yourself, never a live/ecommerce order) → confirm:
  - The Email Order Acknowledgment window **displays normally** (not suppressed).
  - The custom message appears in the delivered email's body, after whatever the user typed.
  - `business_rule_log WHERE rule_name = '<real rule name>'` shows the write, and the actual delivered `.msg`/email (check via Outlook, not just the log) contains it — the log alone is not sufficient proof, confirmed 2026-07-29 that a field can show `modifiedFlag=Y` in the log without necessarily being safe to assume delivered (verify the real message every time).
- If using the `t3` fallback instead: confirm `form_type` still matches the literal string `'Order Acknowledgement'` and the memo box opens with blank lines then the message.

## Rollback
- Deregister the rule entirely in P21 Rule Manager (On-Event and On-Demand rules are both additive — removing the registration removes the behavior; no other artifact depends on it).
- Prior file versions (`t1`, `t2`, `t3`) are kept in `CSharp\` for reference/diff only — do not re-register `t1`. Do not attempt to extend the design to attach files via `attachment`/`attachment_fullname`/`b_add_attachments` (confirmed read-only, see above).
