# Deployment Guide — SA 59311 RMA Reason Code alert to POI

> Produced during development (11/17/2026). Update as the artifact changes; commit with the code.

## Artifact(s)
- P21 alert **"RMA Reason Code for POI SA 59311"** — alert type 15 "RMA Entry" (view `p21_view_alert_oe_OrderEntry`). Built by hand in Alert Maintenance (client), not by SQL script. Play: `alert_implementation_uid` 109, `alert_message_uid` 112.
- Ticket: SA 59311 (Jessica Martin, Manager Customer Experience). Ask: when an RMA is entered with one of 13 reason codes, email servicerecovery@allsurfaces.com (RMA #, Customer #, items).
- No SQL objects, no DLL, no portal. Nothing else to deploy first.

## Target environments
- Play (P21Play @ P21Dev.allsurfaces.com) — **built and tested 11/17**, recipient = Mark only.
- Prod (P21 @ P21.allsurfaces.com) — **built INACTIVE 11/25 (alert 109, msg 112), not live; 3 fixes open (see Prod notes).** **NOT deployed live. Jessica approved 11/23: go-live Mon 11/30/26.** Uids will differ (match by name).

## Dependencies & deploy order
1. Reason codes (`lost_sales`) and alert type 15 tokens already exist in Prod (read-only check 11/17): all 13 codes active (CDN, DAMAGED, DEFECTIVE, DUPLICATE, ENTRY, LOST, OTHER, REFUSED, **SALESMEN**, SHIPPING, SHORTAGE, TRIM, WCB); tokens `reason_cd` 35, `new_order` 32, `order_number` 11, `customer_id` 43, `item_id` 36, `item_description` 4 are all registered to type 15. Nothing to create.
2. Then build the alert in Prod (below).
- **Filter-bit check (alerts):** `reason_cd` = 35 and `new_order` = 32 both carry bit 32. Still run `Sql-Scripts\Alerts\Check-Alert-Filter-Tokens-Bit32-ReadOnly.sql` before and after (Q2 must return 0 rows).
- **Overlap, expected:** Prod already has ACTIVE RMA alerts uid 9 (Shipping Error), 20 (Return to Supplier), 22, 25, 90; 7 and 8 are off. An RMA that matches both (e.g. class Shipping Error + reason SHIPPING) sends BOTH emails. This is by design — tell Jessica.

## Backward-compatibility notes
- Additive only: a new alert; no existing alert or view is edited. The shared OE alert view is untouched (it has no `kb_`/`js_`/`ds_` references).
- `DN` (legacy "Customer Doesn't Need", inactive, cannot be chosen on new RMAs) is deliberately NOT in the list. Add it only if POI reports a missing RMA.

## Definition (copy into Prod exactly)
| Setting | Value |
|---|---|
| Name | RMA Reason Code for POI SA 59311 |
| Alert type | RMA Entry |
| Execution mode | Immediate (1092), Email Notification checked, Task Notification unchecked |
| Filter grid (2 rows, AND) | `New Order` equals `Yes`; `Reason Code` is one of `CDN,DAMAGED,DEFECTIVE,DUPLICATE,ENTRY,LOST,OTHER,REFUSED,SALESMEN,SHIPPING,SHORTAGE,TRIM,WCB` |
| Resulting where_clause | `new_order = 'Y' AND reason_cd IN (...13 codes...) AND rma_flag = 'Y'` |
| Subject | `RMA <order_number> – <reason_cd>` (en dash; Outlook displayed it as a hyphen) |
| Header | `RMA #: <order_number> and Customer #: <customer_id>` (optional: two lines with a blank line between) |
| Line item | `Item ID: <item_id>  Item Description: <item_description>` followed by one line break (gives a blank line between items; Outlook merges single breaks). **Applied in Play 11/17, NOT yet re-tested.** |
| Footer | leave blank in Prod (Play's "(Sent from P21Play)" comes from the Play env-tag script) |
| Sender | leave NULL — never an empty string (an empty string parks mail in `alert_queued_mail` with 1060) |

Note: `rma_flag = 'Y'` has no grid row (P21 adds it for type 15). Same as Prod alerts 9/20/22. Do not hand-edit the where_clause in SQL; the client rebuilds it from the grid on every save.

## Deploy steps (Prod) — dark first, then one save to go live
0. **Before touching Prod:** Jessica approved the Play version 11/23 and set go-live for 11/30 (Mark confirmed 11/23: (a) fire on RMA creation only, (b) one email per RMA listing all items - both match what is built in Play). Build dark (steps 1-3) on **Wed 11/25** (Prod read-only checks already clean 11/23); steps 4-5 on **Mon 11/30**. (servicerecovery@ receiving internal mail is already known by Mark; the reason-code list was given by Jessica.) Tell Tony/Jossy a new Prod alert is going in.
1. Run the filter-bit check script on Prod (read-only). Q2 = 0 rows.
2. Alert Maintenance in Prod: create the alert per the table above, status **Inactive**, recipient **mgoldyn@allsurfaces.com only** (To). Save.
3. Read-only SQL check on Prod: where_clause text and the 2 grid rows match the table; `alert_message.sender_email_address` IS NULL; one recipient. Keep the result.
4. **Go-live, one client save:** add To `servicerecovery@allsurfaces.com`, add BCC `mgoldyn@allsurfaces.com` (proof of delivery — there is no permanent send log for alerts), set the alert Active. Save once.
5. Re-run the SQL check: `row_status_flag` 704, both recipients active, where_clause unchanged after the save, `alert_queued_mail` empty.

## Prod build notes (11/25, verified by SQL)
- Built by Mark in the client, Inactive; name is "RMA Reason Code for POI" (no ticket suffix). Correct: type, mode, where_clause, subject, header, recipients (servicerecovery@ To, Mark BCC), queue empty.
- **Fix 1:** New Order = Yes grid row stored inactive (705); enable in the client, confirm 704 and where_clause still has `new_order = 'Y'`.
- **Fix 2:** sender must be NULL (tested) or the Prod standard noreply@allsurfaces.com; it was saved as ` noreply@allsurfaces.com` with a leading space (24 chars).
- **Fix 3:** trailing CRLF after the item line is stripped by the client. `line_item` is a `text` column: use `CAST(line_item AS varchar(max))` in SQL (RIGHT() fails, Msg 8116). Guarded UPDATE on alert_message 112 given to Mark; not yet confirmed applied. After Monday's go-live save, recheck the break.

## Verification
- **Do not enter a fake RMA in Prod** (it would be a real record and would email POI). Wait for the first real RMA with a listed reason.
- Expected: one email to servicerecovery@, subject `RMA <#> – <REASON>`, header RMA # and Customer #, one line per item; BCC copy arrives in Mark's inbox (read via Outlook). Confirm with Jessica/POI.
- An RMA with an unlisted reason (e.g. SCRAP, WMO) sends nothing; `alert_queued_mail` stays empty. A resend from the client drops CC/BCC (the queue keeps To only), so a missing BCC after a resend is not a failure.
- Re-run the filter-bit script → Q2 = 0 rows.

## Play test results (11/17, Mark; recipient mgoldyn only)
| RMA | Reason | Email |
|---|---|---|
| 6238635 | SHIPPING | yes, subject and body correct |
| 6238636 | SALESMEN | yes |
| 6238637 | CDN, 2 lines | one email, both items |
| 6238638 | SCRAP | none (correct) |
| 6238639 | WMO | none (correct) |
| 6238640 | CDN, then re-saved as SHIPPING | one email (first save only); the re-save sent none |

Not run: non-RMA control order; DN (inactive, cannot be selected); the logistics-surcharge line; the line-break change made 11/17 PM. Play alert 8 "RMA - Credit Only" was turned off by Mark during testing (it emails a real person).

## Live state + SysAid requester (11/30)
- **LIVE in Prod 11/30 7:50 AM**, verified by SQL (Active, where_clause, both grid rows 704, sender 23 chars, line item 58 bytes CRLF, recipients, queue empty). The 3 build fixes held.
- First real RMA 6293628 (CDN) -> SysAid ticket #60,116 (CX queue): **P1 Critical, Request user blank.** Cause: SysAid maps the sender to a SysAid user; noreply@allsurfaces.com is not one. Jessica wants a lower priority and "Service Recovery" as requester.
- **Option under test:** set sender to `<taker_email>` (resolves to the P21 user who ENTERS the RMA; proven in Play with Mark and ISLAND2, mail server accepts it, SPF pass). Risks: SysAid user must exist for every taker (two use @shagtools.com; ISLAND1/ISLAND2 have blank email in Prod), and that person may get SysAid "request created" notifications. Waiting on Tony (priority source; notifications). Fallbacks: SysAid user for noreply@, or SysAid default requester.
- To apply: Mark edits the sender in the client (no leading space), saves; then verify by SQL that sender = `<taker_email>`, where_clause keeps new_order='Y', both grid rows 704, line item still 58 bytes. Compare the next real ticket with #60,116.

## Rollback
- Prod: set the alert Inactive in Alert Maintenance (or remove the servicerecovery@ recipient). Nothing else changes, so nothing else to revert. Delete the alert later once it is confirmed unused.
