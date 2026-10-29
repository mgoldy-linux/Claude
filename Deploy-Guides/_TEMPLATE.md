# Deployment Guide — <TICKET> <Short Title>

> Produced during development. Update as the artifact changes; commit with the code.

## Artifact(s)
- <file / object name> — <what it is: view / business rule / .srd / report / script>
- Ticket: <SA-#####>

## Target environments
- <e.g. Play (P21Play @ P21Dev.allsurfaces.com) → Prod (P21 @ P21.allsurfaces.com)>

## Dependencies & deploy order
1. <e.g. deploy the VIEW to target env FIRST>
2. <then the front-end artifact (.srd / report / rule)>
- Notes: <what must exist first; cross-env order>
- **Alerts only:** every token used in a Filter-grid row (`Alert_implementation_query`) must carry the filter bit in `token.available_areas` (`(available_areas / 32) % 2 = 1`), or Alert Maintenance throws error 7064 on open/save. Check with `Sql-Scripts\Alerts\Check-Alert-Filter-Tokens-Bit32-ReadOnly.sql` (Q2 must return 0 rows) before AND after; scripts that write grid rows carry a `@bad32` gate before COMMIT. (Found 2026-10-29: token 126 `job_name` = 27.)

## Backward-compatibility notes
- <columns/behavior an older version still relies on — keep to avoid breaking it>

## Deploy steps
1. <exact file to run> against <server> / `USE [<db>]`
2. <next step>

## Verification
- <what to run/click> → expected: <result>
- Alerts: re-run `Check-Alert-Filter-Tokens-Bit32-ReadOnly.sql` → expected: Q2 = 0 rows. In a lower env, open the alert in Alert Maintenance once (read-only look), and re-run the mgoldyn-only recipient script after any client save.

## Rollback
- <how to revert — saved prior definition / previous file version>
