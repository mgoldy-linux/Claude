-- SA 59579 - Play ONLY (P21Dev.allsurfaces.com, database P21Play). Test data change: give 5 open Disp T orders that have a
-- transfer to taker ISLAND2 so the MINE portal (logged in as ISLAND2) can be tested. Chosen 11/20/2026 on Play: one open Disp T line each.
-- NOTE: ISLAND2 is role 2 (Branch Manager, checked 12/4; earlier note said Purchasing). It shows in MINE and Back Order ALL, but NOT in CSR Open Orders Team (CS roles only); (old note: ALL excludes taker roles 6 and 5)
-- Back Order ALL (excludes taker roles 6 and 5). ISLAND2 must also have access to the MINE portal (role or direct assignment).
-- Each UPDATE checks the current taker, so a re-run changes nothing. Rollback is at the bottom.
USE P21Play;
GO
SET NOCOUNT ON;

-- BEFORE
SELECT order_no, taker, location_id, customer_id FROM dbo.oe_hdr
WHERE order_no IN (6238303, 6238170, 6238144, 6237878, 6237810);

BEGIN TRAN;
UPDATE dbo.oe_hdr SET taker = 'ISLAND2' WHERE order_no = 6238303 AND taker = 'LBAKER';
UPDATE dbo.oe_hdr SET taker = 'ISLAND2' WHERE order_no = 6238170 AND taker = 'JDAUGHERTY';
UPDATE dbo.oe_hdr SET taker = 'ISLAND2' WHERE order_no = 6238144 AND taker = 'NRICHTER';
UPDATE dbo.oe_hdr SET taker = 'ISLAND2' WHERE order_no = 6237878 AND taker = 'ARICHARDSON';
UPDATE dbo.oe_hdr SET taker = 'ISLAND2' WHERE order_no = 6237810 AND taker = 'TBARCLIFT';

-- expect 5 rows, all ISLAND2; if not, run ROLLBACK TRAN instead of COMMIT
SELECT h.order_no, h.taker, x.line_no, x.transfer_no
FROM dbo.oe_hdr h
JOIN dbo.asi_view_oe_line_transfer x ON x.order_no = h.order_no
WHERE h.order_no IN (6238303, 6238170, 6238144, 6237878, 6237810) AND h.taker = 'ISLAND2';
-- COMMIT TRAN;      -- <- highlight and run this after the check above shows 5 rows
-- ROLLBACK TRAN;

/* ROLLBACK (puts the original takers back)
UPDATE dbo.oe_hdr SET taker = 'LBAKER'      WHERE order_no = 6238303 AND taker = 'ISLAND2';
UPDATE dbo.oe_hdr SET taker = 'JDAUGHERTY'  WHERE order_no = 6238170 AND taker = 'ISLAND2';
UPDATE dbo.oe_hdr SET taker = 'NRICHTER'    WHERE order_no = 6238144 AND taker = 'ISLAND2';
UPDATE dbo.oe_hdr SET taker = 'ARICHARDSON' WHERE order_no = 6237878 AND taker = 'ISLAND2';
UPDATE dbo.oe_hdr SET taker = 'TBARCLIFT'   WHERE order_no = 6237810 AND taker = 'ISLAND2';
*/