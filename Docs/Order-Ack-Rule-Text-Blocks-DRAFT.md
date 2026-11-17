# Order Acknowledgement business rules - text blocks (DRAFT 11/16)
Paste each block under its heading in the Google Doc, above the screenshots. Screenshots are from P21BusinessRules (BRR), not Prod.

## asi_email_context_flag
**Ticket:** SA 53475 (also used by SA 54321)
**Purpose:** The Email window (`w_email_response`) is shared by order acknowledgements, packing lists and RMA emails. This rule notes that the email being sent is an Order Acknowledgement and which order it is, so the two rules below act only on those emails.
**How it runs:** On-Event rule on `FormPreEmail`, Synchronous.
**Data it reads:** `EmailDataMisc` > `form_type` and `document_nos`. It writes them to the table `dbo.asi_email_context_flag`.
**DLL:** `asi_email_context_flag.dll`, v1.0.0.3.

## asi_oe_email_close_diag
**Ticket:** SA 53475
**Purpose:** Adds Matt's approved ASAP sign-up text to the end of the email memo ("Sign up for ASAP (All Surfaces, All Products) ... www.allsurfaces.com/asap."). It does nothing unless `asi_email_context_flag` says the email is an Order Acknowledgement.
**How it runs:** On-Demand, window `w_email_response`, triggered by the OK button (`cb_ok`). Multi-row: Yes. Synchronous.
**Data it reads:** `Buttons` > `cb_ok` (Selected, Triggers Rule) and `d_dw_email_info` > `memo`. It changes `memo` only.
**DLL:** `asi_oe_email_close_diag.dll`, v1.0.0.8.

## asi_oe_order_ack_email_subject
**Ticket:** SA 54321
**Purpose:** When the sender leaves the subject empty, fills it in with the customer PO and the job name, so customers can match the email to their own records. If the sender typed a subject, it is left exactly as typed. P21 adds its own prefix ("All Surfaces - Acknowledgement# <order number>") separately; the prefix does not count toward the 60-character limit.
**What it does, in order:**
1. Location 281 orders: the subject is left unchanged.
2. If the sender typed anything in the subject, nothing is added (the sender's text always wins).
3. PO: adds ` | PO <po number>`. Extra spaces are collapsed. A PO under 3 characters is ignored, and a PO is never shortened.
4. Job: adds ` | Job <job name>`. It is skipped if empty, under 3 characters or unsuitable wording. If the total would pass 60 characters, the job is cut at the last whole word that fits. If no whole word fits, the job is dropped.
**How it runs:** On-Demand, window `w_email_response`, triggered by `cb_ok`. Multi-row: Yes. Synchronous.
**Data it reads:** `Buttons` > `cb_ok` (Selected, Triggers Rule), `d_dw_email_info` > `subject` and `company_id`. It changes `subject` only.
**DLL:** `asi_oe_order_ack_email_subject.dll`, v1.1.0.1.
**Status:** Built, registered and verified by a real send in BRR (11/16). Play has the earlier PO-only build; not in Prod.

## Note under every "Test Business Rule" screenshot for multi-row rules
Rule Manager's test pane cannot run multi-row rules and may show "Data.Fields cannot be accessed in a multi-row rule". That is expected. These rules are tested by sending a real Order Acknowledgement email.
