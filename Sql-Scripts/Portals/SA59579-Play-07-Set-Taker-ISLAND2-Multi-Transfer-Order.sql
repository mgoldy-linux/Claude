-- SA 59579 - Play ONLY (P21Dev.allsurfaces.com, database P21Play). Test data change: give ONE open order whose Disp T lines
-- have SEVERAL transfers (6212848: lines 9, 34, 45 have 3 transfers each) to taker ISLAND2, so MINE (logged in as ISLAND2)
-- can be used to check the one-row-per-transfer change. Script 04 orders have only one transfer each.
-- ISLAND2 is role 2 (Branch Manager, checked 12/4): shows in MINE and Back Order ALL, not in Team. Needs a MINE portal assignment (it had none on 12/4).
-- The UPDATE checks the current taker (ELOPEZ), so a re-run changes nothing. Rollback at the bottom.
USE P21Play;
GO
SET NOCOUNT ON;

-- BEFORE
SELECT order_no, taker, location_id, customer_id FROM dbo.oe_hdr WHERE order_no = 6212848;

BEGIN TRAN;
UPDATE dbo.oe_hdr SET taker = 'ISLAND2' WHERE order_no = 6212848 AND taker = 'ELOPEZ';

-- expect 9 rows (3 lines x 3 transfers: 8400999, 8401000, 8401001), taker ISLAND2; if not, run ROLLBACK TRAN instead of COMMIT
SELECT h.order_no, h.taker, x.line_no, x.transfer_no
FROM dbo.oe_hdr h
JOIN dbo.asi_view_oe_line_transfer x ON x.order_no = h.order_no
WHERE h.order_no = 6212848 AND h.taker = 'ISLAND2'
ORDER BY x.line_no, x.transfer_no;
-- COMMIT TRAN;      -- <- highlight and run this after the check above shows 9 rows
-- ROLLBACK TRAN;

/* ROLLBACK (puts the original taker back)
UPDATE dbo.oe_hdr SET taker = 'ELOPEZ' WHERE order_no = 6212848 AND taker = 'ISLAND2';
*/
