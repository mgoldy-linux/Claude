/* SA 61305 - Teresa Doerr (12/10): 3 items show a balance in the LOST bin at 0 and every clear attempt says
   "cannot have a zero change".  Looks like SA 56558 again.  READ ONLY - run on PROD (P21.allsurfaces.com / P21),
   one section at a time.  No writes, no temp tables.
   Items as typed in the ticket (lower case, look mistyped): cblap107fh, lfcoubaii900110, con88062121
   Location 342 is ASSUMED (section 1b lists every location that holds a LOST bin row for these items).

   Two suspects:
     (a) sub-penny residue: display 0.00 (rounds to zero), the zero-change adjustment is dropped -> see section 3 flag RESIDUE
     (b) lot header (lot.qty_on_hand) <> bins (lot_bin_xref.qty_linked), msg 5649 -> see section 2 flag LOT HEADER <> BINS
   Also checked: leading-space lot ids (SA 56558 10/8), open allocations (return entry / pick ticket).
   Every quantity is CAST(x AS decimal(38,12)) so residues are visible. */
SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @loc int = 342;
DECLARE @items TABLE (typed varchar(40));
INSERT @items VALUES ('cblap107fh'), ('lfcoubaii900110'), ('con88062121');

/* 1) do the item ids resolve?  An empty inv_mast_uid = mistyped -> use the close matches in 1a */
SELECT t.typed, im.inv_mast_uid, im.item_id, im.delete_flag, im.track_lots,
       COALESCE(iml.use_lot_cost_as_inventory_cost, 'N') AS lot_cost_flag   -- Y = a rebuild changes inventory value, no GL entry
FROM @items t
LEFT JOIN dbo.inv_mast im ON im.item_id = t.typed
LEFT JOIN dbo.inv_mast_lot iml ON iml.inv_mast_uid = im.inv_mast_uid;

/* 1a) close matches for any id that did not resolve above (same first 8 characters) */
SELECT t.typed, im.inv_mast_uid, im.item_id, im.delete_flag
FROM @items t
JOIN dbo.inv_mast im ON im.item_id LIKE LEFT(t.typed, 8) + '%'
WHERE NOT EXISTS (SELECT 1 FROM dbo.inv_mast x WHERE x.item_id = t.typed)
ORDER BY t.typed, im.item_id;

/* 1b) where does each item hold a LOST bin row at all (confirms 342)? */
SELECT im.item_id, x.location_id, x.bin_cd, COUNT(*) AS xref_rows,
       CAST(SUM(x.qty_linked) AS decimal(38,12)) AS sum_linked
FROM @items t
JOIN dbo.inv_mast im ON im.item_id = t.typed
JOIN dbo.lot_bin_xref x ON x.inv_mast_uid = im.inv_mast_uid AND x.bin_cd = 'LOST'
GROUP BY im.item_id, x.location_id, x.bin_cd
ORDER BY im.item_id, x.location_id;

/* 2) per item at @loc: inv_loc vs lot header vs bins.  All on-hand numbers should agree. */
SELECT im.item_id, il.location_id,
       CAST(il.qty_on_hand  AS decimal(38,12)) AS inv_loc_on_hand,
       CAST(il.qty_allocated AS decimal(38,12)) AS inv_loc_alloc,
       CAST(l.lot_on_hand   AS decimal(38,12)) AS lot_on_hand,
       CAST(l.lot_alloc     AS decimal(38,12)) AS lot_alloc,
       CAST(ib.bin_qty      AS decimal(38,12)) AS inv_bin_qty,
       CAST(b.bin_linked    AS decimal(38,12)) AS xref_linked,
       CAST(b.bin_alloc     AS decimal(38,12)) AS xref_alloc,
       CASE WHEN ISNULL(l.lot_on_hand,0) <> ISNULL(b.bin_linked,0) THEN '<< LOT HEADER <> BINS' ELSE '' END AS flag_header,
       CASE WHEN ISNULL(ib.bin_qty,0)   <> ISNULL(b.bin_linked,0) THEN '<< INV_BIN <> XREF'    ELSE '' END AS flag_bin,
       CASE WHEN ISNULL(il.qty_on_hand,0) <> ISNULL(ib.bin_qty,0)  THEN '<< INV_LOC <> INV_BIN' ELSE '' END AS flag_loc
FROM @items t
JOIN dbo.inv_mast im ON im.item_id = t.typed
JOIN dbo.inv_loc il ON il.inv_mast_uid = im.inv_mast_uid AND il.location_id = @loc
OUTER APPLY (SELECT SUM(lt.qty_on_hand) lot_on_hand, SUM(lt.qty_allocated) lot_alloc
             FROM dbo.lot lt WHERE lt.inv_mast_uid = il.inv_mast_uid AND lt.location_id = il.location_id) l
OUTER APPLY (SELECT SUM(x.qty_linked) bin_linked, SUM(x.qty_allocated) bin_alloc
             FROM dbo.lot_bin_xref x WHERE x.inv_mast_uid = il.inv_mast_uid AND x.location_id = il.location_id) b
OUTER APPLY (SELECT SUM(bn.quantity) bin_qty
             FROM dbo.inv_bin bn WHERE bn.inv_mast_uid = il.inv_mast_uid AND bn.location_id = il.location_id) ib
ORDER BY im.item_id;

/* 3) the LOST-bin rows behind it: lot_bin_xref with leading-space check (hx starts 20 = leading space)
      RESIDUE = non-zero but rounds to 0.00 at 2 decimals (the SA 56558 case) */
SELECT im.item_id, x.bin_cd, '[' + x.lot_cd + ']' AS lot_cd, LEN(x.lot_cd) AS len, DATALENGTH(x.lot_cd) AS dl,
       CONVERT(varchar(60), CONVERT(varbinary(30), x.lot_cd), 2) AS hx,
       CAST(x.qty_linked    AS decimal(38,12)) AS xref_linked,
       CAST(x.qty_allocated AS decimal(38,12)) AS xref_alloc,
       CASE WHEN x.qty_linked <> 0 AND ROUND(x.qty_linked, 2) = 0 THEN '<< RESIDUE (shows 0.00)' ELSE '' END AS flag_residue,
       CASE WHEN x.lot_cd <> LTRIM(RTRIM(x.lot_cd)) THEN '<< SPACE IN LOT ID' ELSE '' END AS flag_space,
       (SELECT STRING_AGG('[' + lt.lot + ']=' + CAST(CAST(lt.qty_on_hand AS decimal(38,12)) AS varchar(40)), '; ')
        FROM dbo.lot lt
        WHERE lt.inv_mast_uid = x.inv_mast_uid AND lt.location_id = x.location_id
          AND LTRIM(RTRIM(lt.lot)) = LTRIM(RTRIM(x.lot_cd))) AS lot_header_variants   -- lot header(s) incl. no-space twin
FROM @items t
JOIN dbo.inv_mast im ON im.item_id = t.typed
JOIN dbo.lot_bin_xref x ON x.inv_mast_uid = im.inv_mast_uid AND x.location_id = @loc AND x.bin_cd = 'LOST'
ORDER BY im.item_id, x.lot_cd;

/* 4) every bin at @loc for these items (is the balance really only in LOST?) */
SELECT im.item_id, bn.bin, CAST(bn.quantity AS decimal(38,12)) AS inv_bin_qty
FROM @items t
JOIN dbo.inv_mast im ON im.item_id = t.typed
JOIN dbo.inv_bin bn ON bn.inv_mast_uid = im.inv_mast_uid AND bn.location_id = @loc
WHERE bn.quantity <> 0 OR bn.bin = 'LOST'
ORDER BY im.item_id, bn.bin;

/* 5) lot headers at @loc that are non-zero or allocated (header drift shows here) */
SELECT im.item_id, '[' + lt.lot + ']' AS lot,
       CAST(lt.qty_on_hand AS decimal(38,12)) AS lot_on_hand, CAST(lt.qty_allocated AS decimal(38,12)) AS lot_alloc,
       lt.last_maintained_by, lt.date_last_modified
FROM @items t
JOIN dbo.inv_mast im ON im.item_id = t.typed
JOIN dbo.lot lt ON lt.inv_mast_uid = im.inv_mast_uid AND lt.location_id = @loc
WHERE lt.qty_on_hand <> 0 OR lt.qty_allocated <> 0
ORDER BY im.item_id, lt.lot;

/* 6) what could hold an allocation: open pick tickets (ship_quantity 0 = not picked).
      Also look in the client for an open Inventory Return Entry on the item (SA 56558: #3070 held 83.34). */
SELECT TOP (30) im.item_id, pd.pick_ticket_no, pd.line_number, pd.qty_to_pick, pd.ship_quantity, pd.created_by, pd.date_created
FROM @items t
JOIN dbo.inv_mast im ON im.item_id = t.typed
JOIN dbo.oe_pick_ticket_detail pd ON pd.inv_mast_uid = im.inv_mast_uid
WHERE pd.ship_quantity = 0
ORDER BY pd.pick_ticket_no DESC;

/* READ THE RESULT:
   - flag_residue in section 3         -> SA 56558 residue script (copy SA-56558-Zero-LOST-Residue-Play.sql, Play first)
   - flag_header in section 2          -> extended Rebuild Inventory Quantities, ONE item + location, BEFORE/AFTER
                                          (SA61141-Rebuild-1-BEFORE-Snapshot.sql / -2-AFTER-Compare.sql);
                                          if lot_cost_flag = Y the value moves with no GL entry -> Mon 12/14 meeting list
   - flag_space in section 3           -> type the leading space when writing off (SA 56558 10/8)
   - nothing flagged                   -> open a fresh look at the exact error text/window with Teresa */
