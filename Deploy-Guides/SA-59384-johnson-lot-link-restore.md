# Deployment Guide - SA 59384 Johnson lot-link restore

> One-off Prod data repair (already run 11/17). Kept so it can be reused if the leading-space lot pattern recurs.

## Artifact(s)
- `Sql-Scripts/Inventory/SA59384-Johnson-Receipt-Bin-Trace.sql` - read-only trace (receipts, on-hand vs bins, bin + lot-link audit timeline)
- `Sql-Scripts/Inventory/SA59384-Johnson-Restore-PREVIEW.sql` - read-only preview + scan for spaced lot codes (section E)
- `Sql-Scripts/Inventory/SA59384-Johnson-Restore-APPLY.sql` - the repair; `@commit = 0` = dry run (rolls back), `1` = commit
- `Sql-Scripts/Inventory/Check-Loc342-Inventory-Integrity-ReadOnly.sql` - read-only integrity check for one location (5 checks; all should be empty)
- `Sql-Scripts/Inventory/Trace-Loc342-Check1-Gaps-ReadOnly.sql` - read-only trace of on-hand vs bin gaps (transactions + bin/link audits since 9/1)
- `C:\PowerShell-Scripts\SQL\Check-Inventory-Integrity.ps1` - PowerShell version of the check; prompts for location id + environment; Launch Menu > P21 (PowerShell-Scripts repo e06b2e4). Parse-checked only, not yet run.
- Ticket: SA 59384

## Target environments
- Prod (P21 @ p21.allsurfaces.com). The read-only scripts also work on the DW (asdwdb01) but it is last night's restore.

## Dependencies & deploy order
1. Run PREVIEW on Prod; compare with the audit facts in the script header (the pre-flight in APPLY also stops if the state changed).
2. APPLY with `@commit = 0` -> expect "DRY RUN - all checks passed".
3. APPLY with `@commit = 1`; save the BEFORE result sets.
4. Then Rebuild Inventory Quantities (extended, both boxes, ONE item + location) ONLY if the lot header is short; lot-cost items change value with no GL entry.
- Notes: UPDATEs only (no INSERT, so no counter). Row ids are specific to JOHFM18209 / JOHPHS17806 / JOHVTWPCASP23801 @ 342 - edit the @ren/@add tables for any other case.

## Backward-compatibility notes
- None; no schema change. Rows keep their lot_bin_xref_uid.

## Deploy steps
Done 2026-11-17 09:03:58 by Mark (SSMS). Rebuild run 5536 afterwards: VIETNAM 841.28 -> 2370.88, value +3,663.23, account 14000-000-342.

## Verification
- P21 Bin Movement (Lot/Bin tab): JOHFM18209 H15A/H18A/H21E 40 CT each (19.12 SF/CT), total 161 CT = on-hand. Checked.
- Trace script section 2: on_hand_minus_bins = 0 for all three items. NOT re-run after the rebuild.
- Next morning after the ~3:40 AM job (11/18): integrity check on Prod loc 342 - Johnson items clean, renamed/added links intact. DONE (inferred from the check output, not the audit table).
- The same check flagged other gaps (JOHFM18205, JOHBVS19409, CON72005121, MDPCM1750HSI12/HTI12, FOPDR) - not part of this fix, not acted on.

## Rollback
- Per-row before-values are in the script's BEFORE result sets and `C:\_P25\SA59384-before-rebuild-snapshot-2026-11-17.txt`. Rolling back the restore means setting the renamed rows' lot_cd back to the spaced value (not recommended - the nightly job zeroes them) and inv_bin H15A/H18A to 0. The rebuild's header change has no automatic undo.
