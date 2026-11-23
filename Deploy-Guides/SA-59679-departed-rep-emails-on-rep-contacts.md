# Deployment Guide — SA 59679 Departed rep emails on rep contacts

> Produced during development. Update as the artifact changes; commit with the code.

## Artifact(s)
- `Sql-Scripts/Alerts/Fix-Contact-1063-Remove-Departed-Rep-Email.sql` — one-row UPDATE (commit 9b8353e)
- `Sql-Scripts/Alerts/Fix-Contacts-Remove-Departed-Rep-Emails.sql` — 21-row UPDATE, explicit id list (commit 9ad1a10)
- Ticket: SA 59679 (Jim Geerling: Low Margin alert email for order 6281085 went to departed rep Kevin Wilde)

## Target environments
- Play (P21Play @ P21Dev.allsurfaces.com) → Prod (P21 @ P21.allsurfaces.com). **Both scripts ran on Play and Prod 2026-11-23 per Mark.**

## Dependencies & deploy order
1. `Fix-Contact-1063-...` first (placeholder rep 1063 "Open Michigan/Blakely", email `kwilde@allsurfaces.com`).
2. `Fix-Contacts-Remove-Departed-Rep-Emails.sql` second (21 other rep contacts).
- No view or alert change. The alert reads `contacts_salesrep.email_address` of the primary rep (`p21_view_alert_oe_OrderEntry` line 118); `p21_fn_validate_email_address(NULL)` returns `<email_not_found/>`.
- Not a counter issue (UPDATE only).

## Backward-compatibility notes
- NULL email is the existing convention for the other "Open ..." placeholders (1020, 1031, 1038, 1093). Alerts addressed to the primary rep no longer email anyone for these reps; managers/others on the alert are unaffected.
- `contacts` triggers `t_contacts_iu` / `t_contact_MM_direct_fax_u` may restamp `last_maintained_by` / `date_last_modified` — expected.

## Deploy steps
1. Run each script with `@Commit = 0` first. Read BEFORE and the "TARGET NOT VALID" result (second script), then set `@Commit = 1`.
2. SAVE the printed rollback statements (second script) before committing.
3. Each script has a row-count guard (1 and 21); a mismatch rolls back with nothing changed.
- **Confirm before Prod:** `delete_flag = Y` on the login means deactivated, not always "left". Sharer (2,130 orders/90d), Desten (1,640) and Schobinger (1,541) are high-volume — verify they are really gone, and whether any territory needs a manager address instead of NULL.

## Verification
- `SELECT id, first_name, last_name, email_address FROM dbo.contacts WHERE id = 1063;` → email NULL.
- Script 2 VERIFY result → 0 rows still set.
- Prod watch: no more alert mail to the departed addresses (Mark watching for mail to Kevin).

## Rollback
- 1063: `UPDATE dbo.contacts SET email_address = 'kwilde@allsurfaces.com' WHERE id = 1063;`
- 21-row script: the per-row `UPDATE ... SET email_address = '<old>' WHERE id = <id>;` statements it prints before the change (Mark has them from the run).

## Not covered (needs a decision)
- Reps with no matching login: Breunig 8827 (759 orders/90d), Schrupp 18158, Toth 1037, Kirsch 1015, IMC Rep 1014, Claussen 1061 (Yahoo) and ~10 idle `@alltileccs.com` contacts — see `Fix-Salesrep-Email-Domain-Swap.sql`.
- Root cause of departed reps still being primary on orders (default rep assignment via customer / commission-class table); process-change request raised.
