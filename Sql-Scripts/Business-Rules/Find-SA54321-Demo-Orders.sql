-- ============================================================
-- Find-SA54321-Demo-Orders.sql
-- ============================================================
-- Purpose : SA 54321 -- pick the orders to demo the Order Ack subject rule
--           with, one per rule in the requirements document (v1.1), and
--           print the subject segment the rule SHOULD produce for each so
--           the demo compares a prediction against the delivered email
--           instead of just "looks right".
--
-- Run on   : P21BusinessRules (the demo environment), NOT the DW and NOT
--            Prod. The orders have to exist in BRR to be re-emailed there,
--            and BRR's copy of oe_hdr is only current to its last refresh.
--            Read-only. The sandbox blocks TDS from the workspace, so run
--            it in SSMS -- confirm DB_NAME() first (BRR and Play share one
--            SQL Server as separate catalogs).
--
-- Reads    : section 1 = does BRR data even contain each case;
--            sections 2-8 = candidate orders per rule, newest first,
--            with the predicted subject segment;
--            section 9 = the safety list (who the ack would really go to).
--
-- Labels / cap below MUST match the built rule's constants
-- (CSharp\asi_oe_order_ack_email_subject.cs: PoLabel, SubjectCap).
--
-- NOTE on Rule 5: the document says "source location 281". This script
-- reads oe_hdr.location_id. If 281 is held somewhere else for your orders
-- (e.g. a ship-to or a taker convention -- 281 looks like the ShagTools
-- branch), change @Rule5Column usage in section 7 before trusting it.
--
-- Author   : 2026-11-02
-- ============================================================

SET NOCOUNT ON;

SELECT db = DB_NAME(), server = @@SERVERNAME;   -- confirm BRR before reading on

DECLARE @PoLabel       varchar(20) = '| PO ';
-- "| Job ", not "| Sidemark " -- label changed 2026-11-02 (doc v1.2). Must
-- stay identical to SidemarkLabel in the rule source or the predicted
-- segments below will not match the delivered subjects.
DECLARE @SidemarkLabel varchar(20) = '| Job ';
DECLARE @SubjectCap    int         = 60;   -- d_dw_email_info.subject is char(60)
DECLARE @MinSidemark   int         = 3;    -- document rule: under 3 chars, skip
DECLARE @Rule5Location varchar(8)  = '281';
DECLARE @Since         date        = DATEADD(month, -6, CAST(GETDATE() AS date));

-- 2026-11-02: order 6003925 came back as a demo candidate and is a QUOTE.
-- oe_hdr holds quotes and RMAs alongside sales orders, so the pool has to be
-- narrowed. The filter used is email_log.transaction_type, because it needs
-- no guessing: a quote logs as 'QUOTATION' and an RMA acknowledgment logs
-- under its own type, so requiring an 'ORDER ACKNOWLEDGEMENT' row excludes
-- both by construction. It also makes the candidates realistic -- these are
-- orders that genuinely get acknowledged, not just rows in oe_hdr.
--
-- Set to 0 only if BRR's email_log is too stale to leave any candidates; the
-- fallback is then the order_type/quote predicates in section 0b, which must
-- be confirmed against section 0a first.
DECLARE @RequireAckEmailed bit = 1;

-- A specific order to explain, e.g. the quote that prompted this. Set to
-- NULL to skip section 9b.
DECLARE @SpotCheckOrder varchar(20) = '6003925';

-- ------------------------------------------------------------
-- Candidate pool: recent orders in THIS database, with the two
-- source values and a predicted segment.
-- ------------------------------------------------------------
-- Orders that actually received an Order Acknowledgment email, built in ONE
-- pass. email_log has no useful index on transaction_type, so a correlated
-- EXISTS against it would re-scan the table per candidate order -- unusable
-- over a 6-month window. One scan here, then equality joins everywhere else.
IF OBJECT_ID('tempdb..#acked') IS NOT NULL DROP TABLE #acked;

SELECT order_no = LTRIM(RTRIM(CONVERT(varchar(20), e.transaction_number))),
       ack_emails = COUNT(*)
INTO   #acked
FROM   dbo.email_log e
WHERE  e.transaction_type = 'ORDER ACKNOWLEDGEMENT'
GROUP BY LTRIM(RTRIM(CONVERT(varchar(20), e.transaction_number)));

CREATE UNIQUE CLUSTERED INDEX ix_acked ON #acked (order_no);

IF OBJECT_ID('tempdb..#cand') IS NOT NULL DROP TABLE #cand;

SELECT
    h.order_no,
    h.order_date,
    h.location_id,
    h.taker,
    h.customer_id,
    po        = LTRIM(RTRIM(ISNULL(h.po_no, ''))),
    sidemark  = LTRIM(RTRIM(ISNULL(h.job_name, ''))),
    po_len    = LEN(LTRIM(RTRIM(ISNULL(h.po_no, '')))),
    sm_len    = LEN(LTRIM(RTRIM(ISNULL(h.job_name, ''))))
INTO   #cand
FROM   dbo.oe_hdr h
WHERE  h.order_date >= @Since
  AND  h.delete_flag = 'N'
  -- Quotes and RMAs out. See the @RequireAckEmailed note above.
  AND (@RequireAckEmailed = 0
       OR EXISTS (SELECT 1 FROM #acked a WHERE a.order_no = h.order_no));

-- predicted segment, built the way the document describes:
--   location 281 -> nothing; sender-typed subject -> nothing (tester's choice,
--   not data); else PO, then Sidemark if >= @MinSidemark and it still fits.
IF OBJECT_ID('tempdb..#pred') IS NOT NULL DROP TABLE #pred;

SELECT c.*,
       po_seg = CASE WHEN c.po_len > 0 THEN @PoLabel + c.po ELSE '' END,
       sm_seg = CASE WHEN c.sm_len >= @MinSidemark THEN @SidemarkLabel + c.sidemark ELSE '' END
INTO   #pred
FROM   #cand c;

IF OBJECT_ID('tempdb..#demo') IS NOT NULL DROP TABLE #demo;

SELECT p.*,
       full_len   = LEN(p.po_seg + p.sm_seg),
       fits_both  = CASE WHEN LEN(p.po_seg + p.sm_seg) <= @SubjectCap THEN 'Y' ELSE 'N' END,
       predicted  = CASE
                      WHEN p.location_id = @Rule5Location THEN '(nothing - location 281)'
                      WHEN LEN(p.po_seg + p.sm_seg) <= @SubjectCap THEN p.po_seg + p.sm_seg
                      WHEN LEN(p.po_seg) <= @SubjectCap            THEN p.po_seg + ' (sidemark dropped/truncated)'
                      ELSE '(nothing usable)'
                    END
INTO   #demo
FROM   #pred p;

-- ------------------------------------------------------------
-- 0a. DISCOVERY -- the columns that distinguish a quote or an RMA from a
--     sales order in THIS database. Read this before adding any predicate
--     of your own; do not assume a column named quote_flag or rma_flag
--     exists, because on 2026-11-02 neither showed up here.
-- ------------------------------------------------------------
SELECT '0a. TYPE COLUMNS ON oe_hdr' AS section,
       c.name, t.name AS data_type, c.max_length, c.is_nullable
FROM   sys.columns c
JOIN   sys.types  t ON t.user_type_id = c.user_type_id
WHERE  c.object_id = OBJECT_ID('dbo.oe_hdr')
  AND (c.name LIKE '%quote%' OR c.name LIKE '%rma%'  OR c.name LIKE '%type%'
    OR c.name LIKE '%class%' OR c.name LIKE '%source%' OR c.name LIKE '%web%'
    OR c.name LIKE '%projected%' OR c.name LIKE '%will_call%')
ORDER BY c.name;

-- 0b. What those columns actually hold, split by whether the order ever got
--     an Order Acknowledgment emailed. The acked column is the behaviour we
--     care about; any type column that lines up with it is a usable
--     belt-and-braces filter. Add such a predicate to #cand above only
--     after reading this.
SELECT '0b. order_type vs ACKED' AS section,
       h.order_type,
       h.quote_type,
       orders = COUNT(*),
       acked  = SUM(CASE WHEN a.order_no IS NULL THEN 0 ELSE 1 END),
       pct_acked = CONVERT(decimal(5,1),
                     100.0 * SUM(CASE WHEN a.order_no IS NULL THEN 0 ELSE 1 END) / COUNT(*))
FROM   dbo.oe_hdr h
LEFT   JOIN #acked a ON a.order_no = h.order_no
WHERE  h.order_date >= @Since
  AND  h.delete_flag = 'N'
GROUP BY h.order_type, h.quote_type
ORDER BY orders DESC;

-- ------------------------------------------------------------
-- 1. Does this database contain each case at all? Run this first --
--    if a bucket is 0, that rule cannot be demoed on real data here
--    and needs a hand-made order (or a different environment).
-- ------------------------------------------------------------
SELECT '1. CASE AVAILABILITY' AS section,
       both_present      = SUM(CASE WHEN po_len > 0 AND sm_len >= @MinSidemark THEN 1 ELSE 0 END),
       po_only_no_sm     = SUM(CASE WHEN po_len > 0 AND sm_len = 0 THEN 1 ELSE 0 END),
       sidemark_too_short= SUM(CASE WHEN sm_len BETWEEN 1 AND @MinSidemark - 1 THEN 1 ELSE 0 END),
       needs_truncation  = SUM(CASE WHEN fits_both = 'N' AND po_len > 0 AND sm_len >= @MinSidemark THEN 1 ELSE 0 END),
       no_po_has_sm      = SUM(CASE WHEN po_len = 0 AND sm_len >= @MinSidemark THEN 1 ELSE 0 END),
       nothing_usable    = SUM(CASE WHEN po_len = 0 AND sm_len < @MinSidemark THEN 1 ELSE 0 END),
       location_281      = SUM(CASE WHEN location_id = @Rule5Location THEN 1 ELSE 0 END),
       total_in_window   = COUNT(*)
FROM   #demo;

-- ------------------------------------------------------------
-- 2. CASE A -- the headline demo: PO + Sidemark, both fit.
--    This is the 81.3% case in the document.
-- ------------------------------------------------------------
SELECT TOP 10 '2. CASE A - PO + SIDEMARK' AS section,
       order_no, order_date, location_id, po, sidemark, full_len, predicted
FROM   #demo
WHERE  po_len > 0 AND sm_len >= @MinSidemark AND fits_both = 'Y'
  AND  location_id <> @Rule5Location
ORDER BY order_date DESC;

-- ------------------------------------------------------------
-- 3. CASE B -- Sidemark under 3 characters: PO only, Sidemark skipped.
--    This is one of the two safeguards the reviewers are asked to approve,
--    so it is worth showing live rather than describing.
-- ------------------------------------------------------------
SELECT TOP 10 '3. CASE B - SIDEMARK TOO SHORT' AS section,
       order_no, order_date, po, sidemark, sm_len, predicted
FROM   #demo
WHERE  sm_len BETWEEN 1 AND @MinSidemark - 1
  AND  po_len > 0
  AND  location_id <> @Rule5Location
ORDER BY order_date DESC;

-- ------------------------------------------------------------
-- 4. CASE C -- too long for 60 characters: Sidemark truncated at a word
--    boundary (the other judgement call in the document).
--    Longest first, so you can pick one where the cut is obvious.
-- ------------------------------------------------------------
SELECT TOP 10 '4. CASE C - NEEDS TRUNCATION' AS section,
       order_no, order_date, po, sidemark, full_len,
       over_by = full_len - @SubjectCap,
       predicted
FROM   #demo
WHERE  fits_both = 'N' AND po_len > 0 AND sm_len >= @MinSidemark
  AND  location_id <> @Rule5Location
ORDER BY full_len DESC;

-- ------------------------------------------------------------
-- 5. CASE D -- no PO on the order: Sidemark only (14.8% / 3.1% rows
--    in the document's table).
-- ------------------------------------------------------------
SELECT TOP 10 '5. CASE D - NO PO' AS section,
       order_no, order_date, po, sidemark, predicted
FROM   #demo
WHERE  po_len = 0 AND sm_len >= @MinSidemark
  AND  location_id <> @Rule5Location
ORDER BY order_date DESC;

-- ------------------------------------------------------------
-- 6. CASE E -- neither value usable: the rule adds nothing and the
--    email looks exactly as it does today. The "does nothing visible"
--    cases are the ones that reassure a reviewer.
-- ------------------------------------------------------------
SELECT TOP 10 '6. CASE E - NOTHING USABLE' AS section,
       order_no, order_date, po, sidemark, predicted
FROM   #demo
WHERE  po_len = 0 AND sm_len < @MinSidemark
  AND  location_id <> @Rule5Location
ORDER BY order_date DESC;

-- ------------------------------------------------------------
-- 7. CASE F -- Rule 5, source location 281: checked before everything
--    else, nothing added even when both values are present.
--    Pick one that HAS a PO and Sidemark, or the demo proves nothing
--    (an order with neither would look identical without the rule).
-- ------------------------------------------------------------
SELECT TOP 10 '7. CASE F - LOCATION 281' AS section,
       order_no, order_date, location_id, taker, po, sidemark,
       would_have_added = po_seg + sm_seg,
       predicted
FROM   #demo
WHERE  location_id = @Rule5Location
  AND  (po_len > 0 OR sm_len >= @MinSidemark)
ORDER BY (CASE WHEN po_len > 0 AND sm_len >= @MinSidemark THEN 0 ELSE 1 END), order_date DESC;

-- ------------------------------------------------------------
-- 8. CASE G -- the content filter. The document's word list is a SAMPLE,
--    not an agreed list, so this is deliberately a review list rather
--    than a pass/fail: read what comes back and pick one that a reviewer
--    will agree should never reach a customer.
--    CHARINDEX, not LIKE (feedback_sql_like_charindex_mismatch).
-- ------------------------------------------------------------
IF OBJECT_ID('tempdb..#terms') IS NOT NULL DROP TABLE #terms;
CREATE TABLE #terms (term varchar(50) PRIMARY KEY);
INSERT INTO #terms (term) VALUES
    ('wrong'),('mistake'),('error'),('replacement'),('damage'),
    ('do not'),('dont'),('shit'),('fuck'),('lost'),('no charge'),
    ('see note'),('tbd'),('unknown'),('??');

SELECT TOP 25 '8. CASE G - FILTER CANDIDATES' AS section,
       d.order_no, d.order_date, d.po, d.sidemark, t.term
FROM   #demo d
JOIN   #terms t ON CHARINDEX(t.term, LOWER(d.sidemark)) > 0
WHERE  d.sm_len >= @MinSidemark
ORDER BY d.order_date DESC;

-- ------------------------------------------------------------
-- 9. SAFETY -- BRR sends REAL email (feedback_p21_test_env_live_email).
--    For every order you picked above, this is who P21 would mail if the
--    To address is not overridden. Confirm the chosen orders' customers
--    before the first send, and set To to yourself regardless.
-- ------------------------------------------------------------
SELECT '9. SAFETY - WHO WOULD BE MAILED' AS section,
       d.order_no, d.customer_id, c.customer_name,
       contact_email = ct.email_address
FROM   #demo d
JOIN   dbo.customer c  ON c.customer_id = d.customer_id
LEFT   JOIN dbo.contacts ct ON ct.id = c.customer_id
WHERE  d.order_no IN (
         /* paste the order numbers you picked from sections 2-8 */
         0
       );

-- ------------------------------------------------------------
-- 9b. SPOT CHECK -- why is one specific order in or out? Set
--     @SpotCheckOrder at the top. Written for 6003925, the quote that
--     prompted the filter, but reusable for any order a reviewer queries.
-- ------------------------------------------------------------
IF @SpotCheckOrder IS NOT NULL
SELECT '9b. SPOT CHECK' AS section,
       h.order_no,
       h.order_date,
       h.order_type,
       h.quote_type,
       h.delete_flag,
       h.location_id,
       po       = LTRIM(RTRIM(ISNULL(h.po_no, ''))),
       sidemark = LTRIM(RTRIM(ISNULL(h.job_name, ''))),
       ack_emails = ISNULL(a.ack_emails, 0),
       any_emails = (SELECT COUNT(*) FROM dbo.email_log e
                      WHERE LTRIM(RTRIM(CONVERT(varchar(20), e.transaction_number))) = h.order_no),
       email_types = STUFF((SELECT DISTINCT ', ' + e.transaction_type
                              FROM dbo.email_log e
                             WHERE LTRIM(RTRIM(CONVERT(varchar(20), e.transaction_number))) = h.order_no
                             FOR XML PATH('')), 1, 2, ''),
       in_candidate_pool = CASE WHEN EXISTS (SELECT 1 FROM #cand c WHERE c.order_no = h.order_no)
                                THEN 'YES' ELSE 'no - excluded' END
FROM   dbo.oe_hdr h
LEFT   JOIN #acked a ON a.order_no = h.order_no
WHERE  h.order_no = @SpotCheckOrder;

DROP TABLE #acked;
DROP TABLE #cand;
DROP TABLE #pred;
DROP TABLE #demo;
DROP TABLE #terms;
