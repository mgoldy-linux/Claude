# Deployment Guide — Order Ack email subject: add customer PO (SA 54321)

## 2026-12-09 — reassigned to Chad for user testing in P21Dev (nothing deployed)

**Decision (Mark, 12/09): the multi-order defect will NOT be fixed.** Nobody emails
several orders in one run today, so the 11/24 finding below stands as accepted
behaviour. It is written into the test instructions instead, so Chad does not log it
a second time. The reassignment itself came out of the 12/03 weekly review
("54321 and 59032 reassign to Chad; separate ticket for job-name/layout changes").

**Dev registration re-verified read-only, 12/09** — the 11/20 duplicate stayed
deleted and nothing new crept in:

| uid | rule | run_type | elements |
|---|---|---|---|
| 163 | `asi_email_context_flag` | 3424 Synchronous | `form_type`, `document_nos` |
| 165 | `asi_oe_email_close_diag` | 3424 Synchronous | `cb_ok`, `memo` |
| 166 | `asi_oe_order_ack_email_subject` | 3424 Synchronous | `cb_ok`, `subject` |

One active row (704) each. **uid 166 still has no `company_id` element**, so it logs
`(no company filter)` and runs the unscoped `oe_hdr` lookup. Correct in
single-company Dev; fix it before any Play or Prod registration, and remember Rule
Manager destroys data elements on edit — re-add all three and re-verify.

**Chad had already tested, 12/01.** `business_rule_log` shows `cskelton` sending
order 6135091 twice (10:49 and 11:10). Each run logged exactly one context check,
one `memo` append from an empty memo, and one subject write — no doubling, so the
duplicate-registration fix holds under a real user.

**Why his test looked broken, and the one thing he had to be told:** the order's job
name was `Testing O/A`, and `testing` is on the rule's `UnsuitableWording` list
(alongside `test`, `tbd`, `n/a`, `none`, `unknown`, `rma`, `return`, `credit`), so
Rule 3 suppressed the Sidemark and both sends produced the PO on its own. Placeholder
job names make the Job half look dead.

**Reference orders given to Chad** — all six confirmed present in P21Dev with these
values (read-only `oe_hdr` query, 12/09):

| Order | PO | Job | Expected |
|---|---|---|---|
| 6134981 | `1604` (4) | `Farmers Savings Bank` (20) | both in full — **observed**, delivered 11/20 |
| 6097361 | `261082-MY` (9) | `Regal Town Center` (17) | both in full |
| 5555124 | 32 chars | `Aquaproof Lighthouse` (20) | budget 16, Job shortened at a word break to `Aquaproof` |
| 5912446 | 50 chars | `JOHNSON, KIM -RK` (16) | budget negative, Job dropped, PO never shortened |
| 6126241 | 50 chars | none | PO only |
| 6134956 | none | none | subject untouched, nothing appended |

Only 6134981 has actually been sent. The other five are **replayed from the rule's
own constants** (`SubjectCap` 60, `PoLabel`, `SidemarkLabel`, `MinSidemarkLen` 3,
`budget = effectiveCap - newSubject.Length - 1 - SidemarkLabel.Length`), not observed
— say so if they are quoted anywhere. A background scan of 2026 Dev orders returned
about 24 more ordinary both-fit pairs (6135034, 6134992, 6134964 ...) but no better
edge cases.

**Assignment email drafted to the clipboard** and saved as
`scratchpad\SA54321-assign-chad-dev-testing-20261209.txt`. It carries the six orders,
the placeholder-job-name warning, "one order per Send", and the live-email precaution
(Dev customer records hold real addresses — the Recipients tab must show the tester's
own address). **Neither the send nor the SysAid reassignment can be verified from
here.** Character counts and the `company_id` gap were deliberately left out of it.

**Still not deployed anywhere.** Play has no registration for this rule; Prod is
untouched.

## 2026-11-20 — first end-to-end proof in P21Dev (nothing deployed)

Mark sent a test acknowledgement for **order 6134981** from P21Dev. The delivered
subject carried the Dev banner, `Acknowledgement# 6134981`, then `PO 1604` and
`Job Farmers Savings Bank`. The rule logged `Rule 3 Sidemark: added in full` and
**36 of 60 characters** — PO and Job both fit, cap logic behaved.

It also logged `oe_hdr: po_no='1604' job_name='Farmers Savings Bank'
location_id='240'`, which **answers the open question about the document's
"source location"**: the rule does read `oe_hdr.location_id`, and Rule 5 excludes
only 281.

**Two registration gaps measured the same day:**

- **P21Dev's registration (uid 166) is missing the `company_id` element** — it
  holds `cb_ok` + `subject` only, so the rule logged `(no company filter)` and fell
  back to an unscoped `oe_hdr` lookup. Harmless in Dev, but it makes the log read
  as something it is not.
- **P21BusinessRules (uid 165) now has `cb_ok` + `company_id` + `subject`** — the
  fault found in the 11/02 audit was fixed on 11/16.
- **P21Play has no registration for this rule at all**, although the env tracker
  claimed it was deployed and confirmed there on 2026-09-15. Corrected in the
  tracker.

The repeated ASAP marketing message in that same test email was a **separate**
problem — a duplicate registration of `asi_oe_email_close_diag`, now deleted. See
`order-ack-custom-email-message.md`, section 2026-11-20.

## 2026-11-12 — ticket scope widened: the whole email has to be mapped (nothing deployed)

No code, no registration, no environment touched. Ticket administration and a
finding.

Jossy asked for a **full mapping of the Order Acknowledgement email** - the P21
process that generates and sends it *and* the **Crystal Reports form** - with the
**changes from the baseline** called out. Mark added **one week to the due date**
and settled the baseline himself: **out-of-the-box P21 - no DynaChanges, no
business rules, Crystal report as it ships**. A short ticket update went to the
clipboard (SysAid has no API; a paste can never be confirmed from here).

**This is not new work.** The document already exists as a draft:
`Docs\Order-Acknowledgement-Process-Document-v0.1.docx` (20 pages, written
11/11, generator `Tools\Order-Ack-Process-Doc\`), tracked on its own Work-Log
row. It has **not** been sent to Jossy.

**The defined baseline cannot be evidenced for the Crystal layer yet.** There is
**no out-of-box `.rpt` on the share**; the only un-suffixed copy is
`Prod\CrystalReports\FROM-RDS1\ACKNOWLEDGEMENTS.rpt` from **2015**, a stand-in
rather than what P21 ships today. The `.xsd` diff against it gives exactly **four
added fields** - `CUSTOMER_UD_SURCHARGES_EXEMPT`,
`P21_VIEW_OE_LINE_EXTENDED_DESC`, `P21_VIEW_INV_MAST_NET_WEIGHT`, `TOTAL_WEIGHT`
- and that is the entire measurable difference so far: `.rpt` internals are
compressed, a strings diff is useless, and there is no Crystal Designer or
runtime on this laptop. Either the current stock `ACKNOWLEDGEMENTS.rpt` from
Epicor or Designer access is needed, or the Crystal section can describe fields
but not layout. The P21-process and business-rule layers are already inventoried,
so only the Crystal layer is blocked.

The subject-line rule is unchanged by all of this - see the 2026-11-09 and
2026-11-02 sections below, and the pre-demo checklist that still stands.

## 2026-11-09 — document v1.4: Status corrected, and five things from the review that were never written down

Nothing built, deployed or changed in any environment today. Document only.

Mark pointed at the meeting transcript again (it had been renamed to
`...Documentation Transcript .docx`; its `word/document.xml` is byte-identical to
the 11/2 copy, so it is the same 11/2 meeting, not a new one). Every comment from
that meeting was already in v1.3. Two things came out of this pass.

**1. The Status line.** It still said *"Not yet built, registered or tested"* —
Mark's 10/10 instruction, so the document would not presume approval. That was no
longer true: he told Jossy and Chad on 11/2 that he had tested every case, and
v1.1.0.1 has been on the BRR share since 11/2. Mark's decision: say it is built.

- **Status** is now *"Built and exercised in P21BusinessRules. Awaiting user
  acceptance testing in P21Play. Reviewed with Jossy Vadakkel and Chad Skelton on
  November 2, 2026 and updated with the changes they asked for."*
- **Open Issue 1** was rewritten from "nothing has been built or tested yet" to
  the risk that actually remains: the field list on uid 165 is incomplete, so the
  rule **has not been demonstrated end to end**, and P21Play and P21 still carry
  the earlier PO-only version. Next step is Business Applications correcting the
  registration and demonstrating every case before it moves to Play.

**2. A second pass over the transcript** turned up five pieces of business
content that were discussed in the meeting but never recorded:

- **A PO number is required per customer, not for everybody** (Mark, 7:14) — it
  is a setting on the customer record in Customer Maintenance, so an order with
  no PO number is correct and expected for some customers. Chad added that it was
  once required for *every* customer and was turned off because people entered
  placeholders to get past the prompt. New Assumptions bullet.
- **The PO number and the Sidemark are independent free-text fields and the same
  value is often typed into both** (Jossy 8:33, Mark 8:46 "these are free
  standing fields") — so a subject can legitimately read `| PO X | Job X`. New
  Assumptions bullet, and a Future Features bullet on whether both need entering
  at all.
- **Location 281 is excluded at Tina's request** (Mark, 19:13). The 10/13 note
  recorded the rule with no reason given; Rule 5 now says who asked for it.
- **Chad's objection has a scale and a reason** — he estimated **25 to 30 per
  cent of customers still require a PO number**, and they require it because the
  number has to match what they will be billed against, so a placeholder means we
  have not done what the customer asked. Added to Open Issue 5, which also now
  notes that suppressing the placeholder keeps it out of the customer's sight but
  equally keeps the practice out of sight.
- **The branch announcement should ask for readable PO numbers and job names**
  (Mark, 18:52) — added to Open Issue 5's next step, alongside Chad's training
  action and Jossy's SOP action.

Backup of v1.3 at
`Docs\SA-54321-Order-Ack-Subject-Requirements-v1.0.docx.bak-20261109-v13`.
Package verified: XML parses, 36 entries, `_rels/.rels` present, `testzip()`
clean. Layout unverified — no renderer on this laptop. **Open the document in
Word and press Ctrl+A then F9**; the Change Record and Open Issues tables both
grew.

### PO No and Sidemark columns, and two test cases that were wrong

Mark asked for the input values to be visible in both tables rather than buried
in prose. **Examples** is now `Situation | PO No | Sidemark | Sender typed | What
the customer sees` (10 x 5) and **Test Cases** is `# | Case | Example order |
PO No | Sidemark | Expected result` (12 x 6). New cells carry `w:cellIns`, so
they show as inserted columns in the redline.

The Test Case values were read from the data warehouse (`asdwdb01.ahi.local`,
`P21` - last night's restore), not invented, and every row was then replayed
through a port of the v1.1.0.0 logic. That found two things wrong with the test
cases as written:

- **Test case 4 did not demonstrate its case.** Order 3650573 has PO
  `ENIO PERSONAL USE` and Sidemark `PERSONAL USE`. "Personal use" is **not** on
  the unsuitable-wording list, so the rule adds both and the customer would
  receive `| PO ENIO PERSONAL USE | Job PERSONAL USE` (41 of 60) - the opposite
  of "Sidemark is left out". Replaced with **order 6180659**: PO
  `Jason Mc Keehan`, Sidemark `Replacement for LVT610EN`, which matches
  `replacement for` and gives `| PO Jason Mc Keehan` (20 of 60).
  **Worth a decision:** `personal use` is exactly the kind of internal note the
  filter exists to stop, and it is not in the Appendix list. It belongs in Open
  Issue 2.
- **Test case 5 does truncate after all.** On 11/2 I said order 5555124 probably
  could not demonstrate truncation. That was wrong - I had checked the *old*
  example (PO 4110747, 46 characters against a 60 budget), not this order. 5555124
  has PO `Aquaproof Lighthouse-replacement` (32) and Sidemark
  `Aquaproof Lighthouse` (20); the budget is 16, so the Sidemark is cut to
  `Aquaproof` and the addition is 53 characters. The expected result now says so.

Also filled in: **test case 11's example order is 6246706** (PO `SS`, Sidemark
`Cass Properties`) - it was "from 2026 history". And Examples row 9 ("Sidemark
will not fit even one whole word") now uses a realistic long PO,
`4500-NORTHWEST-TOWER-PHASE-2-REVISION-C` (39 chars, budget 6, so "Minnetonka"
cannot fit) giving 44 of 60, instead of a PO that left a 32-character budget and
therefore could not have dropped anything.

Verified in Word: **77 revisions (61 insertions, 12 deletions), all `MG`**;
Accept All leaves 0; both tables report the expected row x column counts; 15
pages with markup, 14 accepted. Redline backup before the columns went in:
`...docx.bak-20261109-v14-redline`.

### v1.4 ships as tracked changes

First pass applied the edits as final text, which is wrong for this document —
reviewers work in Word and expect markup. Rebuilt from the v1.3 baseline with
real revision marks instead, the same way the SA 55980 requirements document was
done on 10/2.

- **18 revisions, 12 insertions and 6 deletions, all authored `MG`** (confirmed
  by opening the file through Word COM, not by reading the XML).
- Open it and the markup is visible under **Review**; **Review → Accept All**
  leaves 0 revisions.
- Verified that accepting every change reproduces the approved v1.4 text
  **exactly** — 313 paragraphs, identical. The first build was one space short
  before "He estimated that 25 to 30 per cent", caught by that comparison and
  fixed.
- 15 pages with the markup shown, 14 once accepted.
- The v1.3 baseline is kept as
  `Docs\SA-54321-Order-Ack-Subject-Requirements-v1.0.docx.bak-20261109-v13`, and
  a `.docx`-named copy for Word's Compare dialog is at
  `C:\_P25\SA-54321-PREVIOUS-v1.3.docx`.
- Note: a stale Word lock file `Docs\~$-54321-Order-Ack-Subject-Requirements-v1.0.docx`
  has been sitting there since October 1. It did not block anything, but delete it.

**The pre-demo checklist in the 2026-11-02 section below has not been worked
through** — that is still what stands between this and a demo.

## 2026-11-02 — rule rewritten to v1.1.0.0 (PO + Job, five rules); document reviewed and revised to v1.3; BRR registration is WRONG

**State of play:** the source is now v1.1.0.0 and Mark built and copied
**`asi_oe_order_ack_email_subject.dll` v1.1.0.1 (11/2 10:16, 18 KB)** to
`\\ASP21FS1.ahi.local\BusinessRules\BusinessRulesDLL\`. Verified by its string
literals: it contains `| Job`, `Rule 5`, `unsuitable wording`, `word break`,
`job_name`, `location_id` and **not** `| Sidemark`. So the share holds the
current build. **It has not been correctly registered and has not been
demonstrated.** Prod and Play are untouched — both still hold the PO-only build.

### What the rule now does (v1.1.0.0)

The document's five rules, in the document's stated order, plus one rule the
document did not have. Constants at the top of the source:

| Constant | Value |
|---|---|
| `PoLabel` | `\| PO ` |
| `SidemarkLabel` | `\| Job ` (was `\| Sidemark `) |
| `MinPoLen` | 3 |
| `MinSidemarkLen` | 3 |
| `ExcludedLocationId` | `281` |
| `SubjectCap` | 60 |

Decision order in `ProcessEmailInfo`: validate the row and `subject` column →
`IsOrderAckEmail()` gate → order number present → one seek returning
`po_no, job_name, location_id` → **Rule 5** location 281 (beats a typed
subject) → **Rule 1** sender typed anything → **Rule 2** PO, collapsed
whitespace, dropped if under 3 characters (and then nothing at all is added) →
**Rule 3** Sidemark: empty / under 3 / unsuitable wording / truncate at a word
break inside `budget = cap - len(subject) - 1 - len(label)`, dropped if what
fits is under 3 characters → write `row["subject"]`, logging `(len/cap chars)`.

`location_id` is read with `Convert.ToString(obj)`, **never a cast**, and is
**always logged** — because whether `oe_hdr.location_id` is the document's
"source location" is still unconfirmed. The first BRR send answers it.

Deliberately **not** done: no content filter on the PO, and no PO truncation.
The measurement says PO truncation can never fire — zero of 216,912 acks in 2026
had a PO long enough.

### The `Job` label, measured not guessed

Mark asked for a shorter label than `Sidemark`. Replayed the v1.1.0.0 logic over
all 216,912 acks emailed in 2026:

| Label | Chars | Truncated | Dropped | Affected |
|---|---|---|---|---|
| `\| Sidemark ` | 11 | 1,604 | 131 | 1.29% |
| `\| Job Name ` | 11 | 1,604 | 131 | 1.29% |
| `\| Job ` | 6 | 745 | 48 | **0.59%** |
| `\| SM ` | 5 | 706 | 44 | 0.56% |
| no label | 2 | 437 | 30 | 0.35% |

`| Job ` chosen: halves the damage and stays a real word. Same run: 33.2% of
senders type their own subject (Rule 1 fires on a third of all sends); 5,520
orders have no PO; **2,138 have a PO of one or two characters** — the population
the new minimum removes; Sidemark reaches the fit test 134,209 times, median 9
chars, p90 20, max 40.

### BRR registration audit (11/2 08:51, read-only) — three things to fix

Run `Sql-Scripts\Business-Rules\Audit-OrderAck-Email-Rule-Registrations.sql`.
It was broken and is now fixed: it referenced `run_for_all_users_flag`, which
**does not exist** (the column is **`run_for_all_flag`**), and because the script
is **one batch** that returned *nothing at all* rather than an error — it read
as "no rules registered". It now prints `business_rule`'s real columns from
`sys.columns` first (section 0) and gives an explicit verdict (section 1b).

What it found:

- **No refresh since 9/15.** uid 163 (`asi_email_context_flag`, created 9/04)
  and uid 165 (`asi_oe_order_ack_email_subject`, 9/15) both survive, both
  `row_status_flag` 704, multirow `Y`, zero rows in `business_rule_x_users` /
  `business_rule_x_roles`. The three-layer post-refresh rebuild below is **not**
  needed this time.
- **`asi_oe_email_close_diag` has no `business_rule` row at all.** This is why
  Mark saw no marketing message in the test email. Its log shows it firing fine
  9/15 at 10:12/10:16 (v1.0.0.8) and absent from the 16:49 send — deleted after
  the morning tests, never rebuilt. The DLL on the share is still v1.0.0.8
  (8/26) and its string literals carry Matt's approved ASAP text verbatim and
  reference `memo` with no `subject`, so it only needs **re-registering**.
- **uid 165's Field Selector is wrong**: `cb_ok`, `subject`, **`from_company`**
  — `company_id` is missing. The code reads `company_id` to scope the order
  lookup, guarded by `Columns.Contains`, so it silently falls back to an
  unscoped lookup and logs "(no company filter)". Not visibly broken, which is
  how it survived.
- **uid 163 is Asynchronous (3423)** while the subject rule is Synchronous
  (3424). Play has 163 Synchronous. Latent race — a stale flag row presents as
  "the rule added nothing".

### Pre-demo checklist for BRR

1. **Fix uid 165's Field Selector**: deselect `from_company`, select
   `company_id`, keep `cb_ok` (Selected + Triggers Rule) and `subject`.
2. **Set uid 163 to Synchronous.**
3. **Register `asi_oe_email_close_diag`**: On-Demand, window `w_email_response`,
   trigger `cb_ok`, **Multi-Row = YES (not editable after creation — get it
   right first time)**, Synchronous, DLL v1.0.0.8. Field Selector exactly
   `Buttons > cb_ok` (Selected + Triggers Rule) and `d_dw_email_info > memo`.
   **Never `subject`** — that is the other rule's field.
4. **Re-run `Create-asi-email-context-flag.sql` against BRR** (idempotent
   `document_nos` check). **Still never run it against Prod** — until it is, the
   column is lost on every BRR refresh.
5. **Restart the P21 client.** AppDomain caching, proven again here: the share
   held `asi_email_context_flag.dll` 1.0.0.3 (9/15 11:56) but the 9/15 16:49
   fire logged **1.0.0.2**. Bump `AssemblyVersion` *and* restart.
6. **Pick demo orders** with `Sql-Scripts\Business-Rules\Find-SA54321-Demo-Orders.sql`
   — one per rule, with the predicted subject segment. It now requires an
   `ORDER ACKNOWLEDGEMENT` row in `email_log`, which excludes quotes
   (`QUOTATION`) and RMA acks by construction; order **6003925**, which Mark hit
   live in the meeting, is a **quote** and is now filtered out. Section 9b
   explains for any named order why it is in or out. `@RequireAckEmailed = 0` is
   the escape hatch if BRR's `email_log` is staler than its `oe_hdr`.
7. **Read the first send's log for the `location_id` value** and confirm whether
   it is the document's "source location" before Rule 5 is trusted.

`business_rule_log` only populates when the tester logs in with **Alt-T** — an
empty log is not evidence the rule did not run. Use the plan cache instead.

### Document now at v1.3 (reviewed 11/2, 6:30 PM — Jossy Vadakkel, Chad Skelton)

`Docs\SA-54321-Order-Ack-Subject-Requirements-v1.0.docx`, backups
`.bak-20261102` (v1.1) and `.bak-20261102-v12` (v1.2). The Teams transcript is
at `OneDrive\Documents\SysAid\Review Order Acknowledgment Email Subject Line
Documentation .docx`.

Applied: the **60-character limit** stated in three places, each noting that
P21's `All Surfaces - Acknowledgement#` prefix is added separately and does not
count against it; **character counts on the examples**; truncation explained as
last-whole-word with the Job dropped entirely if not even one word fits, and the
PO never shortened; **"business rule"** instead of bare "rule" (17 text runs);
**281 identified as Shag Tools**; the **enhanced-subject example removed from the
Overview** (which also closes the 10/13 Minnetonka-vs-Serena mismatch); the
**go-live checklist removed**; **example 5 replaced** with one that really
truncates (59 of 60) plus two new rows; the **3-character PO minimum documented**
as Rule 2's safeguard with test case 11; **Jossy's pre-populate idea** added to
Future Features; **Open Issue 5** recording **Chad's dissent** that a `**`
placeholder should be shown rather than suppressed (not decided — the rule was
**not** changed), with his training action and Jossy's SOP action; **Open Issue
6**, Chad's `ACK#` question for Tina, with the correction that shortening the
P21 prefix frees no space for the PO or Job.

**Still not true, and a reviewer can see it:** the Status line and Open Issue 1
still say "not yet built, registered or tested" — Mark's explicit 10/10
instruction — which now contradicts what he told the reviewers about having
tested every case. **Needs Mark's call.** Also still open: the unsuitable-wording
list is not agreed (`Credit Union` false-positives on `credit`); the Play tester
is unnamed; the web client is untested; test case 5's order 5555124 probably
cannot demonstrate truncation (the full string is 46 characters against a 60
budget), so pick a real one from the demo query.

Jossy will check with Tina before the document goes to her, and separately asked
Mark to start a **running document for Order Acknowledgment report (Crystal)
changes**, with the ticket numbers each change belongs to.

## 2026-10-13 - requirements document revised (v1.1); still nothing built

Mark reviewed the 10/10 document and it was revised the same day. Changes: **Rule 5** - orders whose source location is 281 are left alone, checked before the other rules; the results-modelling section was removed; the appendix is now a reviewer-facing **sample of unsuitable words and phrases** (technical reference moved verbatim to `Docs\SA-54321-Technical-Reference.md`); screenshot redacted ("P21 Taker") and resized to the template's 5.5" column; test emails go to internal users only, tester sets the To address to themselves, and the body reads "This is a test email - take no action"; **test case 9 (marketing-message regression) dropped**; **case 10** = test user Island2 with default location 281, email an internal user, verify nothing is added to the subject. Version 1.1, 13 pages.

Testing split: Mark in P21BusinessRules, a not-yet-named person in P21Play. The "does it fire in the web client" gap below is closed by Mark's statement that the email works from both versions - not independently tested.

**Not yet true:** Island2/281 case not run (no real order number yet); Overview example and Examples table disagree on the Sidemark for order 6109021; the wording list is a sample, not agreed. Deploy order and rollback are unchanged - the environments still hold the PO-only v1.0.0.4 build.

## 2026-10-10 — requirements document drafted; scope reversed to PO + Sidemark

Nothing built, nothing deployed, no environment touched. The deliverable is
`C:\Claude\Docs\SA-54321-Order-Ack-Subject-Requirements-v1.0.docx` (12 pages),
built from the SharePoint `Requirements Template v1.0.docx` using its own styles.

### The scope reversed, and why that is not a contradiction

The 2026-09-18 recommendation was PO-only: adding the Sidemark degraded 7.50% of
orders against 0.69%. The user then specified a different rule set — **if the
sender types their own subject, add nothing**, plus a 3-character minimum, a
content filter and truncation. The first of those removes the objection
entirely, because the whole 7.50% was the sender's own text competing with the
stamp for the same 60 characters. Stand aside on those orders and the conflict
cannot arise; when the rule does act it has the full field.

Re-modelled against all 216,912 2026 acknowledgments using each sender's real
typed text:

| Outcome | Share |
|---|---|
| Sender typed a subject — skipped | 33.3% of all |
| Eligible | 66.7% of all |
| → PO + Sidemark | 81.3% of eligible |
| → PO only | 14.8% of eligible |
| → nothing usable | 3.1% of eligible |
| Sidemark dropped, under 3 chars | 2.1% |
| Sidemark dropped by filter | 0.3% |
| Sidemark truncated | 1.2% |

No modelled subject exceeded 60 characters.

### Two ideas rejected, with the evidence

1. **Truncate the PO at 50** — a no-op. `po_no` is already `varchar(50)`, the
   longest value all year is exactly 50 (11 orders), `"| PO " + 50 = 55 < 60`,
   and **zero** of the 1,440 PO-only failures involve a PO over 50.
2. **Truncate the PO to fit** — rejected. A partial identifier looks valid,
   matches nothing, and defeats searchability, which is the feature's only
   purpose. Every failure is driven by the sender's own text (median 45 chars
   against a median PO of 19).

**Design judgement, flagged as such in the document:** truncate the Sidemark at
a **word boundary**, never mid-word. Hard truncation gives `Minnetonka High
Schoo`; word-boundary gives `Minnetonka High`. Affects 1,595 of 1,720
truncations and never drops below 3 characters. The 3-character minimum is also
a judgement, not a business requirement — both are Open Issues for the reviewers.

### Document structure

Non-technical by request. `w_email_response`, `d_dw_email_info.subject`,
`char(60)`, `FormPreEmail`, `cb_ok` and the implementation constraints were moved
out of the body into an **Appendix marked "For IT reference only"**, per
`feedback_br_summary_doc_format`. Verified: zero technical terms in the 167
elements before the appendix heading.

Testing section: development testing in **P21BusinessRules**, user acceptance
testing in **P21Play**, live only on written sign-off. Ten test cases with real
2026 order numbers (3790264, 4160361, 5576477, 3650573, 5555124, 4041048,
4725486, plus an RMA negative test, the SA 53475 regression and a length ceiling).

Reviewers: Tina Thousand (CIO), Jossy Vadakkel (Director, IT Business
Applications), Matt Munson (Director, IT Customer Applications), Chad Skelton
(IT Product Manager, ERP).

### OPEN DESIGN GAP — raised late, not resolved

The rule hooks the OK button on the **desktop** PowerBuilder email window. Its
Configuration Options show *Enabled For Version: Both*, but that setting existing
is not evidence the web client exposes the same window and button for a rule to
hook, and **every test so far has been the desktop client**. If reps send
acknowledgments from the web client and the rule does not fire there,
acknowledgments go out without the PO **silently** — no error, nothing logged.

Question put to the user, unanswered: do reps use the web client for this in
practice? Desktop-only means a scope line in the document; both means a web test
case plus an open issue.

### Waiting on

- The desktop-vs-web answer above.
- Four screenshots: Order Entry and the email window **with the subject box
  empty**, desktop and web. Ideally order **6108923** (`PO 57354`, Sidemark
  `Serena Residence`) so they match the Examples table. Pillow is available
  locally, so they can be cropped, scaled, annotated and blurred before embedding.
  A dashed placeholder box sits in the document where the first one goes.
- Agreement on the content filter word list (a draft exists; `test` and `credit`
  will false-positive on genuine job names).

### Build traps worth not repeating

- **`unzip` silently dropped `_rels/.rels`**, the root relationship Word uses to
  find the document part. Word **repaired it invisibly on the first open**, which
  masked the bug until the file grew, then reported "file appears to be
  corrupted" twice. Packaging now copies entries straight from the template zip
  and asserts the part is present. A .docx that opens once is not proof the
  package is sound.
- Word requires a paragraph after the final table before `sectPr`, and
  `<w:spacing>` must precede `<w:ind>` inside `pPr`.
- The 216,912-row export has **no `transaction_type` filter** — only 189,893
  rows carry a real `Acknowledgement#` marker, so the first attempt at choosing
  test orders returned non-acknowledgments.

## 2026-09-18 — evidence pack for the Tina call (analysis only, nothing deployed)

No code shipped and no environment touched. A `ExcludedTakers` change was
written and then **reverted** — the ask turned out to be a manager's
feasibility question, and leaving an unapproved behaviour change in the source
while Play UAT is live risks it being picked up by a rebuild. Saved only as a
scratchpad patch, which is not durable.

**Source data.** 216,912 Order Acks from 2026 (`email_log` joined to `oe_hdr`),
exported as SSMS fixed-width text — 1.77 GB, because `subject` is
`varchar(8000)` and every row pads to full width. Parsed by deriving column
offsets from the dashes ruler line. Because the export carries the *delivered*
subject, each rep's typed portion is recoverable, so the length modelling below
is measured rather than estimated.

### Job Name is a notes field, not a label

187,889 orders (86.6%) carry a value; 110,501 distinct. Of those:

| Signal | Job Name | PO (for contrast) |
|---|---|---|
| Appears on exactly one order | **47.5%** | 61.8% (expected — POs are per-order) |
| Contains a space | **47.8%** | 11.5% |
| Four or more words | **10.4%** | 1.8% |
| Placeholder junk (`.`, `x`, `NA`, `None`) | 2,970 | 1,294 |
| Typed past the column limit | 224 (at 40) | 11 (at 50) |

A genuine job label would repeat across that job's orders. These do not. 224
values sit truncated mid-word in the database itself
(`Return - Order should have been cancelle`). This is not staff misusing the
field — nothing ever told them it was customer-facing.

### What customers would receive

`fucked job job I lose money on` (5890394) · `pool shit` (5691146) ·
`didnt ship  !!!!!!` · `new knee pads!!! :)` · `??`

~45 orders carry a written admission of our own error: `Shipping Error`
(11 orders), `Entry Error. Roppe UOM Change at fault`,
`Delivery Mistake - 6098817`, `Driver Return - Wrong Material Sent`,
`WHAT SHOULD HAVE BEEN CHARGED`, `Material Refused by Customer`. Plus internal
fulfillment notes naming employees (`Cesar picked up`, `Mike Dipalo picked up`).

**Method limit — state it before someone else finds it.** 89,282 values are
used on exactly one order. This was pattern-matching against a fixed
vocabulary, not a read of all 110,501 distinct values, so the true count is
**higher than the above, not lower**. Conversely most automated flags were
false positives on real business names and were individually reviewed out
(`Goddard School`, `Pita Way`, `LAZY BOY`, `Dirt Cheap`, `JERKE`,
`PsychoTherapy`) — the whole "insult" category had zero true positives.

### The mechanical cost

The writable subject is `char(60)`, shared with whatever the rep types.

| Scope | Orders degraded per year | Rate |
|---|---|---|
| PO only (current) | 1,440 | 0.69% |
| PO + Job Name | 16,193 | **7.50%** |

~11× worse, and ~14,750 of those lose the Job Name **silently** — the rule
drops whole segments, it never truncates.

### Two ideas rejected, with the evidence

1. **Truncate the PO at 50** — a no-op. `po_no` is `varchar(50)`, the longest
   value all year is exactly 50 (11 orders), and `"| PO " + 50 = 55` can never
   overflow 60. **Zero** of the 1,440 failures involve a PO longer than 50.
2. **Truncate the PO to whatever room remains** — rejected. A partial
   identifier looks valid, matches nothing, and defeats the feature's only
   purpose. Median cut would be 7 characters; 215 orders would have no room at
   all, another 208 would keep 1–4 characters.

Every failure is driven by the **rep's own text** (median 45 chars in the
failing set, against a median PO of 19) — never by the PO alone. Current
give-up behaviour is the right one; it fails honestly and visibly.

### The PO field's own flaws (do not oversell it)

96.8% of orders have a PO and only 1.8% read as prose, and it is the customer's
own reference by definition. But 3,831 orders use it as a notes field too
(`8263 S Saginaw Street, Suite 5, Grand Blanc, MI 48`,
`CG615562 Cance Jolly and send rest of items Monday`), 1,294 are placeholders,
and one marketplace account (SHAGTOOLS, 48 orders) carries Amazon order IDs
(`114-3566541-4487415`). None of this changes the recommendation; it is in the
talking points on purpose so nobody produces a bad PO mid-meeting.

### Trap — SSMS renders a database NULL as the literal word `NULL`

The first pass counted 28,716 orders as having the *typed string* "NULL" and
framed it as a data-quality problem. They are simply 29,023 orders (13.4%) with
**no** Job Name, which the rule already skips correctly. Caught before the
deliverable went out; every published figure treats NULL as absent. Applies to
any SSMS Results-to-Text export.

### Open question this raised — NOT resolved

The 2026-09-17 note records that ShagTools acknowledgments are never emailed,
but **48 SHAGTOOLS orders appear in this `email_log` export**. The export has no
`transaction_type` filter, so those rows may be quotations or invoices rather
than acknowledgments. One query settles it, and it decides whether a SHAGTOOLS
exclusion is meaningful or moot.

### Deliverable

`C:\_P25\SA54321-Talking-Points-Tina-20260918.txt` (also clipboarded). Asks
Tina for three decisions: confirm PO-only as the final Prod scope; rule on a
SHAGTOOLS exclusion; and whether the profanity / error-admission findings go to
Ops separately — they exist today whether or not the field is ever emailed.

> **Status (2026-09-15): DEPLOYED to P21Play, confirmed working, ticket
> updated — ready for UAT.** PO#-only, v1.0.0.4, no content scrubbing.
> BRR rebuild after the 9/11 refresh needed three fixes (business_rule row,
> document_nos column, Field Selector) — see the 9/15 entries below. Play
> needed the same table/Field-Selector class of fix applied separately
> there (Play's `asi_email_context_flag` predates SA 54321 entirely — it's
> SA 53475's live rule, edited in place, not recreated): `document_nos`
> ALTER re-run against P21Play, and `document_nos` added to its already-live
> Field Selector alongside `form_type`. Confirmed working with a live send
> in Play. Posted a UAT-readiness note to the SysAid ticket (SA-54321) via
> clipboard. Outstanding: user acceptance sign-off, then Prod promotion;
> decide whether to run `Create-asi-email-context-flag.sql` against Prod now
> to stop the `document_nos`-column trap recurring on future BRR refreshes
> (still not done); rewrite the stale Outlook draft to Jossy Vadakkel.
>
> Also 2026-09-15: Rule Manager's **Create PreSQL rule** IMPORT threw
> "does not pass the validation test" on both this rule's and
> `asi_email_context_flag`'s `GetDescription()`. Cosmetic, cause is the
> **apostrophe** (not the length — the 80-char cut is display truncation).
> Fixed in `asi_email_context_flag` and rebuilt; **this rule's repo source
> still carries the apostrophe** — see the 2026-09-15 (b) section before
> rebuilding it for Play/Prod.
>
> **Status (2026-09-14): SCOPE NARROWED to PO# only, no scrubbing.**
> Business decisions: 2026-09-11 dropped Sidemark entirely (no
> reason given); 2026-09-14 dropped all content filtering too — PO#-only
> needs no scrubbing, `po_no` ships to the customer verbatim.
> `CSharp\asi_oe_order_ack_email_subject.cs` is now **v1.0.0.4**: Sidemark
> label, `job_name` lookup, and PO/Sidemark dedup are gone, and so is
> `SegmentPolicy` (`IdentifierOnly` / `ScrubAndCap`), `MaxSegmentLen`, and
> `BlockedTerms` — the only thing still applied to the value is whitespace
> collapsing (CR/LF/TAB -> space, for subject-header hygiene, not content
> filtering) and the overall 60-char `SubjectCap`. Everything below this
> banner describes the PO+Sidemark, `IdentifierOnly`-filtered v1.0.0.3 build
> that was proven in BRR; it is historical record, not the current target.
> The measurement numbers (PO coverage 88%/98%, subject-length impact) still
> apply to the PO segment; **Concerns #1 and #2 below (internal-note
> free text, dropped legitimate project names) are now moot** — the code no
> longer filters, so nothing is dropped or blocked, by decision.
>
> **uid 171 no longer exists** — wiped by the 2026-09-11 BRR
> refresh-from-Prod (`business_rule` wiped wholesale from Prod's backup;
> BRR-only row, not preserved on purpose — confirmed do-not-preserve).
> Rebuild fresh in BRR with v1.0.0.4: register `asi_oe_order_ack_email_subject`
> On-Demand on `cb_ok` / `w_email_response`, multi-row, Field Selector
> `d_dw_email_info` → `subject` + `company_id`, Buttons → `cb_ok` (Selected +
> Triggers Rule). Not `memo` — that belongs to uid 170
> (`asi_oe_email_close_diag`, SA 53475's ASAP message). Probe first
> (`ReadOnlyProbe = true`), confirm a clean PO-only "would set subject" line,
> then flip to `false` and verify a live send. Test-env live-SMTP hazard
> applies — see Concern #6 below.
>
> **Outlook draft to Jossy Vadakkel is now stale** — it was written and
> updated for the PO+Sidemark build and predates both Tina's ASAP point and
> the scope narrowing. Needs a rewrite, not a resend, once this is live.
>
> **2026-09-15 — the `document_nos` trap recurred, root-caused in two
> layers.** Rebuilt subject rule fired as **uid 165** (not 171 — new uid on
> rebuild, as expected). Rule Manager "Test Business Rule" showed PASSED
> (expected, doesn't exercise `Data.Set`). Live send #1
> (order 6135555, `** BusinessRules 20260911 **`) failed with
> `Invalid column name 'document_nos'` — **layer 1, fixed:** the 9/11 BRR
> refresh-from-Prod restores the whole database from Prod's backup, not just
> `business_rule`, so `asi_email_context_flag` reverted to Prod's schema,
> which never got the 9/6 `document_nos` ALTER. Re-ran
> `Sql-Scripts\Business-Rules\Create-asi-email-context-flag.sql` against BRR
> (idempotent) — confirmed fixed, the SQL exception is gone.
>
> Live send #2, same order, now failed differently:
> `Context flag says Order Ack but carries no usable order number in
> document_nos`, with the flag-check log showing
> `document_nos='' updated_at=2026-09-06T15:35:43.3030000` — **a 9-day-stale
> row**, not a fresh write. **Layer 2, root cause:** `asi_email_context_flag`
> **was** registered on FormPreEmail (not wiped after all), but its Field
> Selector had only `Form Type` checked — `Document Nos` was unchecked, so
> the rule never even saw the column to write it. **Fixed 2026-09-15:**
> checked `Document Nos` in the Field Selector (`Form Type` left checked
> too), saved. **User confirmed working on retest — PO now stamps into the
> live Order Ack subject.**
>
> **To stop the layer-1 trap recurring on every future refresh:** run
> `Create-asi-email-context-flag.sql` once against Prod too — nullable
> column, no current Prod writer, safe no-op for SA 53475 — so future
> BRR-from-Prod refreshes inherit the column instead of losing it. Not yet
> done as of this writing.

## 2026-09-15 (b) — Rule Manager IMPORT: "does not pass the validation test"

Cosmetic, resolved, but worth knowing before the Play/Prod promotion because it
will reappear in every environment this rule lands in.

**Symptom.** Clicking **Create PreSQL rule** in Rule Manager threw a chain of
dialogs:

```
Item 'Records the about-to-open email window's context -- whether it is an Order Ackno'
does not pass the validation test.
        -> Item validation error on IMPORT. Continue IMPORT?
Item 'SA 54321 -- prepends customer PO (oe_hdr.po_no) to the rep's portion of the Orde'
does not pass the validation test.
```

**What it is.** Nothing to do with the Pre-SQL rule being created. That button
makes Rule Manager re-**IMPORT** rule metadata scanned out of every DLL in
`\\ASP21FS1.ahi.local\{Instance}\BusinessRulesDLL\` — the same all-DLL scan
documented in `businessrulesdll-share-cleanup.md` as the source of the
`business_rule_log` `Initialize` noise. The quoted text is each rule's
**`GetDescription()`** return value.

**The 80-character cut is display truncation, not the validator.** Both quoted
strings measure exactly 80 characters — that is the message box's own limit.
Treating length as the cause leads to the wrong fix.

**The trigger is the apostrophe.** Compared against what is actually deployed in
BRR's share (not against the whole `CSharp/` folder, most of which is
never-deployed diagnostic iterations):

| Deployed DLL | Desc len | has `--` | has `'` | Flagged |
|---|---|---|---|---|
| `asi_oe_email_close_diag` | 251 | yes | no | no |
| `asi_item_maint_loc_sort_t1` | 212 | no | no | no |
| `asi_Order_Validator_t2` | 156 | no | no | no |
| `asi_ribbon_rm_default_products` | 121 | no | no | no |
| `asi_email_context_flag` | 272 | yes | **yes** | **YES** |
| `asi_oe_order_ack_email_subject` | 396 | yes | **yes** | **YES** |

`asi_oe_email_close_diag` imports clean from the same folder at 251 chars *with*
`--` in it, which rules out both length and the double-dash. The apostrophe
(`window's`, `rep's`) is the only attribute unique to the two failures. The
apparent mechanism is Rule Manager building the import validation expression as
a string that an unescaped `'` terminates early — not proven at the PowerBuilder
level, but the deployed-DLL evidence is one-sided.

**Impact: none functionally.** `GetDescription()` is import-time metadata, never
read at execute time. The subject rule was tested live in the same session and
confirmed still firing correctly. Answering **Yes** to "Continue IMPORT?" skips
the offending rows and imports the rest.

**Do not "fix" it by saving the rule in Rule Manager.** Saving replaces the whole
`business_rule_data_element` list and silently drops every DataWindow the UI had
not loaded — the mechanism that damaged `asi_Order_Validator` uid 133 on
2026-09-01. Fix in source, rebuild, redeploy the DLL.

**Applied.** `asi_email_context_flag.GetDescription()` shortened to
`"Records Order Ack email context (form_type, document_nos) for the subject rule."`
(79 chars, no apostrophe, no `--`) and rebuilt. Both DLLs on BRR's share carry
2026-09-15 timestamps (`asi_oe_order_ack_email_subject.dll` 11:54,
`asi_email_context_flag.dll` 11:56). User confirms the error no longer appears.

**OPEN — carry into the Play/Prod promotion.** The repo copy of
`CSharpsi_oe_order_ack_email_subject.cs` still returns the original 396-char
description containing `rep's`; only `asi_email_context_flag.cs` was edited.
Rebuilding the subject rule from repo source as it stands would reintroduce the
apostrophe and, with it, the import error in whichever environment it is
registered next. Suggested replacement, if/when that file is next touched:

```csharp
return "SA 54321: prepends customer PO to the Order Ack email subject (cb_ok).";   // 70 chars
```

## 2026-09-15 (c) — P21Play deployment, ready for UAT

Play is not a fresh environment for this shared table — `asi_email_context_flag`
was already live there for SA 53475 (uid 165 in Play — a **different** rule
instance than BRR's uid 165, same number by coincidence) since 2026-08-26, and
predates `document_nos` entirely.

**Applied:**
- Bumped `AssemblyVersion` on both DLLs before rebuilding, per
  [[feedback_p21_presql_rule_registration]] — P21 holds a DLL in a loaded
  AppDomain and keeps serving the old binary silently otherwise;
  `business_rule_log.rule_assembly_name` is the only way to prove which
  binary actually ran, which mattered here specifically because a stale
  `asi_email_context_flag.dll` would reproduce the exact same
  "`document_nos` empty" symptom as a real bug.
- Ran `Create-asi-email-context-flag.sql` against **P21Play** — the table
  already existed there (0 rows, SA 53475), idempotent ALTER added
  `document_nos`. Hit the same mistake once: a first attempt landed against
  the wrong catalog (BRR and Play share one SQL Server —
  `P21Dev.allsurfaces.com` — as separate catalogs, easy to re-run a script
  against the wrong one right after doing this exact thing in BRR). Fixed by
  explicitly confirming `SELECT DB_NAME()` before rerunning.
- **Edited `asi_email_context_flag`'s Field Selector in place in Play — did
  not delete/recreate it**, since that rule is SA 53475's live UAT
  dependency. Added `document_nos` under `EmailDataMisc`, kept `form_type`
  checked.
- Registered `asi_oe_order_ack_email_subject` fresh in Play (same shape as
  BRR: On-Demand, `cb_ok`/`w_email_response`, multi-row, Field Selector
  `d_dw_email_info` → `subject` + `company_id`, not `memo`).

**Confirmed:** live test send in Play — PO number appears correctly in the
delivered Order Acknowledgment subject. Rule Manager's "Test Business Rule"
pane again threw `Data.Fields cannot be accessed in a multi-row rule` on the
self-test — same known false alarm as BRR
([[feedback_p21_rule_manager_test_pane_multirow]]), not a real failure;
ignored in favor of the live-send test.

**Posted to SysAid ticket SA-54321** (clipboard, no API —
[[feedback_sysaid_means_worklog]]): UAT-readiness note, PO#-only scope
called out explicitly since the original ask also named Sidemark.

**Not yet done — regression check owed:** confirm SA 53475's ASAP memo
message still appends correctly in Play after editing its shared
`asi_email_context_flag` dependency. Editing that rule's Field Selector
carries real risk to SA 53475 (Rule Manager save replaces the whole element
list) even though this edit was additive, not a save-triggered rebuild.

## 2026-09-08 — built, proven, measured, then put on hold

### Registrations rebuilt (uids changed)

The two `cb_ok` rules were deleted and re-registered. **Every uid in the older
sections below is stale.** Current: **169** `asi_email_context_flag`,
**170** `asi_oe_email_close_diag`, **171** `asi_oe_order_ack_email_subject` —
all `multirow_flag = Y`, `run_type_cd = 3424` (Synchronous), one live row each.

Field Selector for 171: `d_dw_email_info` → `subject` + `company_id`,
Buttons → `cb_ok` (Selected + Triggers Rule). **Not** `memo` — 170 owns that.
The first attempt had memo and subject swapped, the mirror image of the 9/6
failure on 170.

### Corrections to earlier entries

- BRR's `asi_oe_email_close_diag.dll` is **1.0.0.8** (dated 8/26), not 1.0.0.7.
  The "BRR is appending `[DIAG-MARKER-7A29]` to real emails" warning was stale.
- The Rule Manager **Test Business Rule** pane cannot test any of these rules.
  It throws `Data.Fields cannot be accessed in a multi-row rule` — from the
  harness's own grid, not the rule (none of this code calls `Data.Fields`).
  It has no `w_email_response` window and no `cb_ok` click to give a rule.
  Ignore it; test with a real send plus `business_rule_log`.
- `Invalid column name 'document_nos'` (error 207) on the first live run: the
  BRR flag table had not had `Create-asi-email-context-flag.sql` re-run against
  it. The rule caught it and the email still sent.

### Proven working

Probe run, order 6108923, v1.0.0.2:

```
Context flag check: is_order_ack=True form_type='Order Acknowledgement'
                    document_nos='6108923' order_no='6108923'
PROBE (no write) order 6108923 -- would set subject 'After Table rebuild'
                 -> '| PO 57354 After Table rebuild'
```

Live write, v1.0.0.3, order 6109021 — delivered subject:

```
** BusinessRules 20260825 ** - Acknowledgement# 6109021 | PO 111-6053217-3210625 | Sidemark x Test
```

No PowerBuilder error on the write.

### Concerns #1–#3 are now measured, not estimated

`Sql-Scripts\Business-Rules\Analyze-OrderAck-Subject-RepText-2026.sql` against
all 211,236 Order Acks sent in 2026 (`email_log`, `transaction_type =
'ORDER ACKNOWLEDGEMENT'` — it stores the **delivered** subject, which is how the
rep's typed text turned out to be recoverable after all).

**Concern #3 (subject length) — effectively closed.** 67.1% of acks have
nothing typed in the subject box. Of the third that do, mean 13 chars; only 301
of 211,236 exceeded 50. Independent confirmation of `char(60)`: max observed
rep text is exactly 60, with zero rows above it. Collision modelling: 209,129
fit untouched, 1,763 (0.8%) lose the Sidemark, 344 (0.2%) are left alone —
**~1% degraded**, under today's stricter policy.

**Concern #2 (spaces) — quantified.**

| | Renders today | If spaces allowed |
|---|---|---|
| PO | 186,237 (88%) | ~207,000 (98%) |
| Sidemark | 93,599 (44%) | 183,274 (87%) |

**+89,675 orders** would gain a Sidemark. Also: 35,246 orders have
`po_no = job_name` (the dedup earns its place), and 1,571 have a 1–2 char
sidemark — the "`| Sidemark x`" case.

**Concern #1 (internal notes) — partly answered, and the evidence has a known
hole.** The 100 most-used spaced sidemarks are mostly legitimate: Bielinski
Homes, Tim Obrien Homes, Fischer Homes, Illinois Holocaust Museum, Wisconsin
Lutheran College, Residences at Eastbank, plus benign operational tags
(Warehouse Stock, Denver Stock). Uncomfortable tail: "Cesar picked up",
"Mike Dipalo picked up", "will advise", "PERSONAL USE", "built qc".
**But that list ranks by frequency, and note-style text is written once** —
"Replacement for Leyza" and "put on wrong account" cannot appear in it.
`Analyze-OrderAck-Sidemark-Tail-2026.sql` was written to sample the single-use
tail and score a middle policy (allow spaces, ≥3 chars, keep the 30-char cap
and a blocklist). **It has not been run.**

### Recommendation if this resumes

Do not flip `SegmentPolicy` to `ScrubAndCap` wholesale. Run the tail script
first, then consider the middle policy. Also settle whether the subject line is
still the right target at all — the memo/body route has no length limit and is
already proven (SA 53475), but note 170 already writes `memo`, so it would need
one rule writing both pieces rather than two independent writers on the same
field and click.

### Outstanding

- Outlook draft to Jossy Vadakkel — **written, updated with the measured
  findings, NOT sent.** Its framing predates Tina's ASAP point and would need
  that added before it goes anywhere.
- Test orders 6109022 (both-empty no-op) and 6108970 (dedup) were never run.
- The SA 53475 regression check — subject stamp *and* ASAP memo on one email —
  was never confirmed; uid 170 has not been seen firing in any log this session.

## 2026-09-06 (b) — second BRR test: assumption disproved

Log rows 8807679–8807683 (`asi_oe_order_ack_email_subject`, uid 167, v1.0.0.1).

**Resolved by this run:**

| Open item | Answer | Evidence |
|---|---|---|
| 1. Is `subject` writable at `cb_ok`? | **Yes** | `subject column: MaxLength=-1 ReadOnly=False DataType=String`, and `readOnly="N"` in the Return XML — unlike `attachment*`, which were `"Y"` and threw an uncatchable PowerBuilder error |
| 2. Real width? | **`char(60)`** | `dataType="char(60)"` in the Return XML. The DataColumn reports `MaxLength=-1`, so .NET will **not** catch an overrun — the in-code clamp is the only guard |

**Disproved by this run:**

```
Context flag says Order Ack, but subject has no 'Acknowledgement# <digits>'
marker -- not modifying. subject='Test 4'
```

The gate passed (`is_order_ack=True`, `form_type='Order Acknowledgement'`). The
parse could not. In the sibling rule's Return XML 48 s earlier — window already
open — `d_dw_email_info.subject` is **empty**; it only became `Test 4` because
the tester typed it.

So **`d_dw_email_info.subject` is not the delivered subject line.** It is the
rep's free-text portion. P21 generates
`All Surfaces - Acknowledgement# <order>` itself at send time and appends this
field — consistent with `char(60)` and with `b_default_subject` /
`use_branch_name_in_subject_flag` existing as separate columns. There is no
order number in this field to parse, and never will be.

**Rework (decided 2026-09-06):** stay at `cb_ok` — writability is proven here
and a `cb_ok` write is already proven to reach the delivered email (SA 53475) —
and source the order number from the flag table instead.

- `asi_email_context_flag` **v1.0.0.2** now also writes `document_nos` (that
  event does expose it). One extra column on a row this rule already reads for
  its gate — no new query, no extra round trip.
- `asi_oe_order_ack_email_subject` **v1.0.0.2**: `ExtractOrderNoFromSubject` /
  `AckMarker` deleted; order number from `document_nos`; segment **prepended**
  rather than spliced after digits; `SubjectCap` 255 → **60**.
- Table gains `document_nos VARCHAR(255) NULL` (ALTER in
  `Create-asi-email-context-flag.sql`). NULLable so an older flag-writer DLL
  keeps working — the subject rule then logs "no order number" and changes
  nothing.

Delivered result for order 5977563 (`po_no = JS001561`, `job_name = ROACH CHRIS`,
rep types `Test 4`):

```
All Surfaces - Acknowledgement# 5977563 | PO JS001561 Test 4
```

`ROACH CHRIS` is a customer name with a space — correctly dropped by
`IdentifierOnly`.

### The 60-char cap is now a real constraint

It applies to **this field only** — P21's `Acknowledgement#` prefix does not
count against it. Budget from the test table:

| Segment | Chars | Left for the rep |
|---|---|---|
| `\| PO 111-6053217-3210625 \| Sidemark x` | 38 | 22 |
| `\| PO 111-6053217-3210625` | 24 | 36 |
| `\| PO 57354` | 10 | 50 |

Drop-order is unchanged (Sidemark first, then leave the subject alone) and never
truncates a value mid-string.

### Side note — `asi_oe_email_close_diag` in BRR (SA 53475)

**It is now failing outright**, separately from the stale-DLL problem. Every
fire logs `d_dw_email_info missing memo column or has no rows.` because its
data-element list holds `d_dw_email_info.subject` and **not** `memo` — Rule
Manager replaced the list (`feedback_p21_rule_manager_destroys_data_elements`).
`business_rule_log` also shows `rule_state.uid = 168`, not the 164/165 recorded
earlier, and two fires 48 s apart with different field ordering — so the
duplicate-registration bug has likely recurred a third time.

Fix order: run
`Sql-Scripts\Business-Rules\Audit-OrderAck-Email-Rule-Registrations.sql` →
deregister duplicates → re-add `d_dw_email_info` → `memo` to the surviving
registration (and drop `subject` from it) → **then** push 1.0.0.8, since BRR is
still on the pre-SA-53475 **1.0.0.7** DLL that appends `[DIAG-MARKER-7A29]`.
Tracked in `Deploy-Guides\order-ack-custom-email-message.md`.

## 2026-09-06 (a) — first BRR test (order 5977563)

- Registered `asi_oe_order_ack_email_subject` at the **`cb_ok` / `w_email_response`**
  attach point (not FormPreEmail). First two runs failed
  `Data.Set cannot be accessed in a non-multi-row rule`; recreated multi-row
  (uid 167). Next runs failed `EmailDataMisc table not found` — that table only
  exists on the FormPreEmail event. **Note in hindsight:** that error came from
  the rule having been *registered* at `cb_ok`, not from FormPreEmail being
  unworkable. The retarget was a response to a registration mismatch.
- **Field Selector on uid 167 (edit in place — do NOT recreate):**
  `d_dw_email_info` → `subject` (Selected), `company_id` (Selected);
  Window Controls → Buttons → `cb_ok` (Selected + Triggers Rule). Not `memo`.

## Request

> "Today, when someone sends an order acknowledgement to a customer via email,
> the subject line references our Order Number. It would be helpful to also
> include the customer's PO and Sidemark (if they exist), so customers and
> territory managers can search their email for a number they're familiar with."

Today's subject: `All Surfaces - Acknowledgement# 5731144 {whatever the rep types}`
Target subject:  `All Surfaces - Acknowledgement# 5731144 | PO 12345 | Sidemark KITCHEN {rep's text}`

## Artifacts

- `CSharp\asi_oe_order_ack_email_subject.cs` — On-Demand rule on **`cb_ok` /
  `w_email_response`**, multi-row. Gates on `asi_email_context_flag.is_order_ack`,
  takes the order number from that row's `document_nos`, pulls `oe_hdr.po_no` /
  `oe_hdr.job_name`, and prepends `| PO … | Sidemark …` to
  `d_dw_email_info.subject` (the rep's portion). Never blocks the send.
- `CSharp\asi_email_context_flag.cs` — On-Event rule on **FormPreEmail**
  (event uid 24). **v1.0.0.2 also records `document_nos`.** Shared with
  SA 53475: `asi_oe_email_close_diag` reads the same row for its own gate, so
  re-registering this rule affects both. Re-saving it in Rule Manager replaces
  its element list — confirm `form_type` **and** `document_nos` survive.
- `Sql-Scripts\Business-Rules\Create-asi-email-context-flag.sql` — creates or
  ALTERs the flag table (adds `document_nos`). Idempotent; re-runnable.
- `Sql-Scripts\Business-Rules\Audit-OrderAck-Email-Rule-Registrations.sql` —
  read-only. Duplicate registrations + per-uid data-element verdict for all
  three rules. Run before any Rule Manager work.

Code is independent of SA 53475; the **flag table and `asi_email_context_flag`
are shared**, so a botched re-registration of that rule breaks the ASAP message
too.

## Concerns / open items

**1. Free-text fields going to a customer-facing subject.**
`oe_hdr.po_no` and `oe_hdr.job_name` have no validation. A content review of
2026 orders and the P21BusinessRules sample shows staff routinely park internal
notes in them — e.g. "Replacement for Leyza", "put on wrong account",
"082426 Mike", "Quote / Pricing", "wrong material sent". Echoing that verbatim
into the subject line a customer receives is the main risk.
*Mitigation in the draft:* `SegmentPolicy = IdentifierOnly` — a value is added
only if it looks like a bare token (no spaces, ≤30 chars, `A–Z a–z 0–9 / # . _ -`).
That drops essentially all of the note-style prose. CR/LF/tab are stripped
regardless (subject-header hygiene). A looser `ScrubAndCap` mode (length cap +
blocklist) exists but should not be enabled until the full 2026 content scan is
reviewed.

**2. The safe policy also drops legitimate project names.**
`IdentifierOnly` suppresses values like "Serena Residence",
"Stuckert-Smaglick OR506247", "Fireplace Surround OR506459" — exactly the kind
of thing a territory manager might search on. `ScrubAndCap` would keep those but
would also pass borderline content ("Replacement for Leyza" contains no
blocklisted word). **Decision needed** on how aggressive to be, after the
content scan. Recommend starting with `IdentifierOnly` in Play and revisiting.

**3. Subject length — RESOLVED, and tighter than assumed.** ⚠️
The earlier 255-char analysis (1,146,440 orders, assembled subject 39–141 chars,
p99 = 93) measured the **whole delivered line**, which is not what this rule
writes. The writable field is the rep's portion only, and it is **`char(60)`**.
P21's `Acknowledgement#` prefix does not count against it. `SubjectCap = 60`;
see the budget table above. Because the DataColumn reports `MaxLength=-1`, .NET
will not catch an overrun — the in-code clamp is the only thing standing between
a long PO and a client-side PowerBuilder error, so do not relax it.

**4. Field writability — RESOLVED at `cb_ok`.**
`ReadOnly=False` / `readOnly="N"`, unlike the `attachment*` fields that threw an
uncatchable client error on the sibling rule. Still run once with
`ReadOnlyProbe = true` to see a real "would set subject" line, then one
`false` run watched for a PowerBuilder error before Play/Prod. Writability at
**FormPreEmail** remains untested — not needed on the chosen path.

**7. Shared dependency on `asi_email_context_flag`.** ⚠️
Both SA 54321 and SA 53475 now read the same flag row. Re-registering that rule
to add `document_nos` replaces its whole element list; if `form_type` is
silently dropped, `is_order_ack` goes false for everything and **both** features
stop working with no error a user would notice. Snapshot
`business_rule_data_element` before and after, and re-verify with the audit
script.

**5. Data-quality quirks seen in the sample (cosmetic).**
- One customer (3023035) systematically uses `job_name = 'x'`; `IdentifierOnly`
  passes single characters, so their acks would read `… | Sidemark x`. Consider
  a 2–3 char minimum.
- When `po_no` already starts with "PO" (`PO216636`), the subject reads
  `… | PO PO216636`. Harmless; could strip a leading "PO" from the value.

**6. Test-environment hazard.**
P21BusinessRules and P21Play have real customer data and a **live outbound SMTP
path** — a prior test on this window emailed 4 real customers on 2026-07-28.
Every test send must have the **To: field changed to the tester** before
clicking OK, and must be verified against the delivered `.msg` (via Outlook),
not just `business_rule_log`.

**Resolved (not a concern):** an Order Acknowledgment is always sent for a
single order, so there is no multi-order / list-parsing case to handle.

## Test orders (picked from P21BusinessRules, 2026-09-06)

| Order | Case | `po_no` → `job_name` | Expected subject suffix |
|-------|------|----------------------|-------------------------|
| 6109021 | both render | `111-6053217-3210625` → `x` | ` \| PO 111-6053217-3210625 \| Sidemark x` |
| 6108923 | prose dropped | `57354` → `Serena Residence` | ` \| PO 57354` |
| 6109022 | no-op (both empty) | *(empty)* → *(empty)* | *subject unchanged* |
| 6108970 | dedup (optional) | `26415` → `26415` | ` \| PO 26415` |

## Next steps (BRR)

Order matters — steps 1–2 also unblock SA 53475's ASAP message.

1. **Audit before touching anything.** Run
   `Sql-Scripts\Business-Rules\Audit-OrderAck-Email-Rule-Registrations.sql` in
   SSMS. Expect exactly one live registration per rule; section 3 gives the
   `memo` / `subject` / `company_id` verdict per uid. Save the output — it is
   the "before" snapshot for step 2.
2. **Repair the registrations** in Rule Manager, one rule at a time, re-running
   the audit after each:
   - `asi_oe_email_close_diag` — deregister any duplicate; on the survivor add
     `d_dw_email_info` → `memo`, remove `subject`. Keep `cb_ok`.
   - `asi_email_context_flag` — add `EmailDataMisc` → `document_nos`, confirm
     `form_type` survived.
   - `asi_oe_order_ack_email_subject` (uid 167) — confirm `subject`,
     `company_id`, `cb_ok` all still present.
3. **Run the table script.** `Create-asi-email-context-flag.sql` on BRR — adds
   `document_nos`. Check the trailing column listing.
4. **Build and deploy** `asi_email_context_flag` **1.0.0.2**. Send one Order Ack
   and confirm `business_rule_log` shows `document_nos='…'` in its Info line and
   that the flag row now holds an order number.
5. **Probe the subject rule.** Build `asi_oe_order_ack_email_subject` **1.0.0.2**
   with `ReadOnlyProbe = true`. Run the 4 test orders; expect
   `PROBE (no write) order … would set subject '' -> '| PO … '`.
6. **Go live on the write.** Flip `ReadOnlyProbe = false`, rebuild, re-test the
   4 orders **with the To: address changed to yourself**, and verify the
   delivered `.msg` **subject line** (via Outlook), not just `business_rule_log`.
   Watch for a PowerBuilder error on the write.
7. **Push 1.0.0.8 of `asi_oe_email_close_diag`** so BRR stops appending
   `[DIAG-MARKER-7A29]`, and confirm the ASAP message in the body.
8. Run the 2026 `po_no` / `job_name` content scan; revisit `SegmentPolicy`.
9. Promote to Play for UAT, then Prod.

### Regression to re-check at every step

`asi_email_context_flag` is shared. After any change to it, confirm **both**
the subject stamp *and* the ASAP memo message appear on the same test email —
a dropped `form_type` breaks both silently.

## Status 2026-11-16 (BRR / Dev)
- **P21BRR: current and verified.** uid 163 `asi_email_context_flag` (Synchronous; Field Selector `EmailDataMisc > form_type` AND `document_nos`), uid 164 `asi_oe_email_close_diag`, uid 165 `asi_oe_order_ack_email_subject` (multi-row, Synchronous, `cb_ok` + `d_dw_email_info.subject` + `company_id`). DLLs on the share: flag 1.0.0.3, close_diag 1.0.0.8, subject 1.1.0.1. Proven by a real send (order 6210186): subject `| PO 16145 | Job Stock`, ASAP text appended. After every Rule Manager save, re-open the rule and re-check the ticked fields - it drops elements.
- **P21Dev: NOT done.** 163 and 164 registered, subject rule missing, Dev share behind (flag DLL 8/4), `document_nos` column unverified. Steps: check `COL_LENGTH('dbo.asi_email_context_flag','document_nos')`, run `Create-asi-email-context-flag.sql` on Dev only, copy the 3 DLLs, register the subject rule, restart the client, real send.
- **Dev blocker:** an Order Ack send fails inside Crystal - `{HDRXXXXDEF.CUSTOMER_UD_SURCHARGES_EXEMPT}` unknown. Likely stale Dev xsd / `customer_ud` setup (unproven). Resolve before testing on Dev.
- Prod: still PO-only build in Play/Prod; nothing here is approved for Prod.

## Status 2026-11-17 (Dev)
- Mark: the 11/16 Dev send failure was a bad form; he copied the BRR Order Ack form into Dev and the email works. Not re-audited by me: Dev registration of the subject rule (multi-row, Sync, `cb_ok` + `subject` + `company_id`), the 3 DLL versions on the Dev share (flag 1.0.0.3, close_diag 1.0.0.8, subject 1.1.0.1) and `COL_LENGTH('dbo.asi_email_context_flag','document_nos')`.
- Dev's `ACKNOWLEDGEMENTS_user.rpt` is a testing copy with the SA 58047 Non-Stock label; do not copy it to BRR/Prod without that ticket's approval. Prod/Play/BRR still hold the identical 4,274,688-byte file.
- Process document v0.2 (`Docs\Order-Acknowledgement-Process-Document-v0.2.docx`) built from Dev; not sent.

## Status 2026-11-24 (Dev) - KNOWN DEFECT: multi-order send (fix NOT built)
- **12/09 decision: NOT being fixed** - accepted behaviour, nobody uses multi-order sends; see the 2026-12-09 section at the top.
- **Finding:** the Order Acknowledgement Report window can email several orders in one run. `asi_email_context_flag` stores the whole list in `document_nos` (e.g. `6133508,6133504,6133502,...`), but `asi_oe_order_ack_email_subject` fires ONCE per run and `ParseFirstOrderNo` uses only the first number, so one subject (`| PO 058269 | Job COLIN`) is written and P21 reuses it for every email - including emails to OTHER customers. Proven 11/24 in Dev: orders 6133501-6133508 -> 7 emails, all stamped with 6133508's PO/Job (Dev `business_rule_log` shows one `-> '| PO 058269 | Job COLIN'` line at 12:07:03). Rule 5 (location 281) also checks only the first order. The window includes cancelled orders and RMAs (RMA 6133507 was stamped); deleted orders are skipped.
- **Usage:** none in Prod ever - `email_log` (asdwdb01) has no send with several order numbers sharing sender + recipient + timestamp back to Aug 2016. So not urgent, but it is a data-exposure path if someone tries it.
- **Proposed fix (needs Mark's OK, then DLL rebuild + Dev test, Prod via the normal deploy):** in `ProcessEmailInfo`, split `document_nos` on commas; if more than one order, log "batch send - subject left unchanged" and return; add `rma_flag` to the oe_hdr lookup and return unchanged for an RMA. No table change, flag rule untouched. Test: single order still stamps; the 11/24 run (6133501-6133508) leaves every subject at the P21 default; one-customer run (1001991) too.
- **Before any batch test:** open the Recipients tab and replace every address with your own - Dev contacts are real customers and email is live.

