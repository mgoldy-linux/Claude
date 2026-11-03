-- ============================================================
-- Analyze-OrderAck-Delivery-Channel-12mo.sql
-- ============================================================
-- Purpose : SA 54321. How many orders get an Order Acknowledgment in the
--           last 12 months, and is every one of them EMAILED -- or are some
--           printed or faxed?
--
--           This decides a scope line in the requirements document. The
--           business rule fires on the email window's OK button
--           (w_email_response / cb_ok), so an acknowledgment that is printed
--           or faxed gets no PO and no Sidemark, silently. If that is a
--           rounding error, the document says "emailed acknowledgments" and
--           moves on. If it is 15% of orders, that is a gap reviewers must
--           be told about.
--
-- Method  : email_log is the only PROVEN source here (it holds the delivered
--           subject -- reference_p21_email_log_delivered_subject). It records
--           EMAIL ONLY, so printed and faxed acks cannot appear in it. The
--           channel question is therefore answered two ways:
--             (a) section 0 DISCOVERS whether P21 records a print/fax
--                 preference or a print log in this database at all, instead
--                 of guessing a column name;
--             (b) sections 3-5 measure the GAP -- orders with no emailed ack
--                 -- which is the pool that printing, faxing, or simply never
--                 acknowledging has to account for.
--
--           RUN SECTION 0 FIRST and read it. Sections 6+ are templates that
--           need a real column name from section 0 before they will run.
--
-- Run on   : asdwdb01.ahi.local / P21 (the warehouse -- nightly ~2:05 AM
--            restore of Prod, so current through last night). NOT Prod:
--            email_log has no useful index on transaction_type, so every
--            section below scans it. Read-only. Sandbox blocks TDS from the
--            workspace; run in SSMS.
--
-- Author   : 2026-11-02
-- ============================================================

SET NOCOUNT ON;

SELECT db = DB_NAME(), server = @@SERVERNAME;   -- expect the DW, not Prod

-- Trailing 12 months. Change to '2026-01-01'/'2027-01-01' for calendar 2026,
-- which is the window the earlier SA 54321 analysis used (216,912 acks).
DECLARE @From date = DATEADD(month, -12, CAST(GETDATE() AS date));
DECLARE @To   date = CAST(GETDATE() AS date);

SELECT '*** WINDOW ***' AS section, window_from = @From, window_to = @To;

-- ============================================================
-- 0. DISCOVERY -- read this before trusting anything below.
-- ============================================================

-- 0a. Does oe_hdr carry an acknowledgment delivery preference? Anything
--     named for print, fax, email, delivery or confirmation shows up here.
SELECT '0a. oe_hdr CANDIDATE COLUMNS' AS section,
       c.name, t.name AS data_type, c.max_length, c.is_nullable
FROM   sys.columns c
JOIN   sys.types  t ON t.user_type_id = c.user_type_id
WHERE  c.object_id = OBJECT_ID('dbo.oe_hdr')
  AND (c.name LIKE '%ack%'    OR c.name LIKE '%print%'  OR c.name LIKE '%fax%'
    OR c.name LIKE '%email%'  OR c.name LIKE '%deliv%'  OR c.name LIKE '%confirm%'
    OR c.name LIKE '%form%'   OR c.name LIKE '%quote%'  OR c.name LIKE '%type%'
    OR c.name LIKE '%status%')
ORDER BY c.name;

-- 0b. Same question on the customer and contact records, which is where a
--     "how does this customer want documents sent" flag would normally live.
SELECT '0b. customer/contacts CANDIDATE COLUMNS' AS section,
       OBJECT_NAME(c.object_id) AS table_name,
       c.name, t.name AS data_type, c.max_length
FROM   sys.columns c
JOIN   sys.types  t ON t.user_type_id = c.user_type_id
WHERE  c.object_id IN (OBJECT_ID('dbo.customer'), OBJECT_ID('dbo.contacts'),
                       OBJECT_ID('dbo.customer_ud'), OBJECT_ID('dbo.ship_to'))
  AND (c.name LIKE '%ack%'   OR c.name LIKE '%print%' OR c.name LIKE '%fax%'
    OR c.name LIKE '%deliv%' OR c.name LIKE '%form%')
ORDER BY table_name, c.name;

-- 0c. Is there a print/fax/form log table at all? P21's form printing runs
--     through scheduled jobs named FormToDocumentJob and
--     GenerateAndSendFormJobEmail, so a queue or log table may exist.
SELECT '0c. CANDIDATE TABLES' AS section,
       s.name AS schema_name, o.name AS table_name, o.type_desc,
       row_estimate = SUM(p.rows)
FROM   sys.objects o
JOIN   sys.schemas s ON s.schema_id = o.schema_id
LEFT   JOIN sys.partitions p ON p.object_id = o.object_id AND p.index_id IN (0, 1)
WHERE  o.type IN ('U', 'V')
  AND (o.name LIKE '%fax%'      OR o.name LIKE '%print%'
    OR o.name LIKE '%form%job%' OR o.name LIKE '%document%'
    OR o.name LIKE '%email%'    OR o.name LIKE '%deliver%')
GROUP BY s.name, o.name, o.type_desc
ORDER BY o.name;

-- 0d. What transaction_type values does email_log actually use? Confirms
--     'ORDER ACKNOWLEDGEMENT' is the only spelling, and shows whether a fax
--     channel is logged here under a different type.
SELECT '0d. email_log TRANSACTION TYPES' AS section,
       e.transaction_type,
       sends = COUNT(*),
       first_seen = MIN(e.date_created),
       last_seen  = MAX(e.date_created)
FROM   email_log e
WHERE  e.date_created >= @From AND e.date_created < @To
GROUP BY e.transaction_type
ORDER BY sends DESC;

-- 0e. Every column of email_log -- if the channel is recorded anywhere in
--     this table, it is here.
SELECT '0e. email_log COLUMNS' AS section,
       c.column_id, c.name, t.name AS data_type, c.max_length
FROM   sys.columns c
JOIN   sys.types  t ON t.user_type_id = c.user_type_id
WHERE  c.object_id = OBJECT_ID('dbo.email_log')
ORDER BY c.column_id;

-- ============================================================
-- 1-5. What can be measured with what is proven today.
-- ============================================================

-- The emailed acks in the window, one row per order (re-sends collapsed).
IF OBJECT_ID('tempdb..#emailed') IS NOT NULL DROP TABLE #emailed;

SELECT order_no = LTRIM(RTRIM(CONVERT(varchar(20), e.transaction_number))),
       sends    = COUNT(*),
       first_send = MIN(e.date_created),
       last_send  = MAX(e.date_created)
INTO   #emailed
FROM   email_log e
WHERE  e.transaction_type = 'ORDER ACKNOWLEDGEMENT'
  AND  e.date_created >= @From
  AND  e.date_created <  @To
GROUP BY LTRIM(RTRIM(CONVERT(varchar(20), e.transaction_number)));

CREATE UNIQUE CLUSTERED INDEX ix_emailed ON #emailed (order_no);

-- 1. Headline: emailed acknowledgments in the window.
SELECT '1. EMAILED ACKS' AS section,
       total_sends    = SUM(sends),
       distinct_orders = COUNT(*),
       resent_orders  = SUM(CASE WHEN sends > 1 THEN 1 ELSE 0 END),
       max_sends_one_order = MAX(sends)
FROM   #emailed;

-- 2. By month, so a channel change part way through the year is visible
--    rather than averaged away.
SELECT '2. BY MONTH' AS section,
       ym = CONVERT(char(7), first_send, 120),
       distinct_orders = COUNT(*),
       total_sends = SUM(sends)
FROM   #emailed
GROUP BY CONVERT(char(7), first_send, 120)
ORDER BY ym;

-- 3. THE CHANNEL QUESTION. Orders created in the window, split by whether an
--    acknowledgment was emailed. The "no emailed ack" count is the ceiling on
--    printing + faxing + never-acknowledged combined.
--    CAVEAT: oe_hdr holds quotes and other order types as well as plain sales
--            orders, and not every order is ever acknowledged. Use section 0a
--            to find the right type/quote column, then refine section 5.
IF OBJECT_ID('tempdb..#orders') IS NOT NULL DROP TABLE #orders;

SELECT h.order_no, h.order_date, h.location_id, h.taker, h.customer_id,
       h.delete_flag,
       emailed = CASE WHEN em.order_no IS NULL THEN 0 ELSE 1 END
INTO   #orders
FROM   oe_hdr h
LEFT   JOIN #emailed em ON em.order_no = h.order_no
WHERE  h.order_date >= @From
  AND  h.order_date <  @To;

SELECT '3. CHANNEL SPLIT' AS section,
       orders_in_window = COUNT(*),
       deleted          = SUM(CASE WHEN delete_flag = 'Y' THEN 1 ELSE 0 END),
       live             = SUM(CASE WHEN delete_flag = 'N' THEN 1 ELSE 0 END),
       emailed_ack      = SUM(CASE WHEN delete_flag = 'N' AND emailed = 1 THEN 1 ELSE 0 END),
       no_emailed_ack   = SUM(CASE WHEN delete_flag = 'N' AND emailed = 0 THEN 1 ELSE 0 END),
       pct_emailed      = CONVERT(decimal(5,1),
                            100.0 * SUM(CASE WHEN delete_flag = 'N' AND emailed = 1 THEN 1 ELSE 0 END)
                            / NULLIF(SUM(CASE WHEN delete_flag = 'N' THEN 1 ELSE 0 END), 0))
FROM   #orders;

-- 4. Is the no-email population concentrated? A channel difference clusters
--    by branch or by taker (a counter location that prints, an EDI/web taker
--    that never acknowledges). Random spread means "just not acknowledged".
SELECT TOP 25 '4. NO-EMAIL BY LOCATION' AS section,
       location_id,
       orders        = COUNT(*),
       emailed       = SUM(emailed),
       no_email      = SUM(CASE WHEN emailed = 0 THEN 1 ELSE 0 END),
       pct_no_email  = CONVERT(decimal(5,1), 100.0 * SUM(CASE WHEN emailed = 0 THEN 1 ELSE 0 END) / COUNT(*))
FROM   #orders
WHERE  delete_flag = 'N'
GROUP BY location_id
HAVING COUNT(*) >= 50
ORDER BY no_email DESC;

SELECT TOP 25 '4b. NO-EMAIL BY TAKER' AS section,
       taker,
       orders        = COUNT(*),
       emailed       = SUM(emailed),
       no_email      = SUM(CASE WHEN emailed = 0 THEN 1 ELSE 0 END),
       pct_no_email  = CONVERT(decimal(5,1), 100.0 * SUM(CASE WHEN emailed = 0 THEN 1 ELSE 0 END) / COUNT(*))
FROM   #orders
WHERE  delete_flag = 'N'
GROUP BY taker
HAVING COUNT(*) >= 50
ORDER BY no_email DESC;

-- 5. A sample of no-email orders to eyeball. If these are counter sales,
--    EDI orders or web orders, the answer is "never acknowledged", not
--    "acknowledged by another channel".
SELECT TOP 50 '5. NO-EMAIL SAMPLE' AS section,
       order_no, order_date, location_id, taker, customer_id
FROM   #orders
WHERE  delete_flag = 'N' AND emailed = 0
ORDER BY order_date DESC;

-- ============================================================
-- 6-8. The channel answer, using the columns section 0a found on 2026-11-02:
--        oe_hdr.order_ack_printed_flag   char(1)
--        oe_hdr.acknowledgement_date     datetime
--        oe_hdr.central_fax_number       varchar(20)
--        oe_hdr.order_ack_print_prices_flag char(1)   (formatting, not channel)
-- ============================================================

-- READ THIS BEFORE READING THE RESULTS.
-- In P21, emailing a form is internally "produce the document, then send it",
-- so order_ack_printed_flag may be set on EMAILED acks as well. If it is, the
-- flag means "an acknowledgment was produced", not "an acknowledgment was put
-- on paper", and it cannot be read as a print count. Section 6b is the test
-- that settles which meaning applies here -- read it FIRST.
--
-- P21 date trap: date columns are frequently sentinel values rather than NULL
-- (feedback_p21_date_fields_never_null), so "is it set" is tested as
-- NULL *or* earlier than 1900, never NULL alone.

-- 6. Raw distribution of the flag, so its real vocabulary is visible
--    (Y / N / null / blank / something else).
SELECT '6. order_ack_printed_flag VALUES' AS section,
       printed_flag = CASE WHEN h.order_ack_printed_flag IS NULL THEN '(null)'
                           WHEN LTRIM(RTRIM(h.order_ack_printed_flag)) = '' THEN '(blank)'
                           ELSE h.order_ack_printed_flag END,
       orders = COUNT(*),
       pct    = CONVERT(decimal(5,1), 100.0 * COUNT(*) / SUM(COUNT(*)) OVER ())
FROM   oe_hdr h
WHERE  h.order_date >= @From AND h.order_date < @To
  AND  h.delete_flag = 'N'
GROUP BY CASE WHEN h.order_ack_printed_flag IS NULL THEN '(null)'
              WHEN LTRIM(RTRIM(h.order_ack_printed_flag)) = '' THEN '(blank)'
              ELSE h.order_ack_printed_flag END
ORDER BY orders DESC;

-- 6b. THE DECIDING TEST. Of the orders that definitely WERE emailed (they
--     have an email_log row), how many also carry printed_flag = 'Y'?
--       high  -> the flag marks "ack produced" and says nothing about paper
--       ~zero -> the flag genuinely marks printing, and section 7 is a real
--                print count
SELECT '6b. FLAG MEANING TEST' AS section,
       emailed_orders        = COUNT(*),
       also_flagged_printed  = SUM(CASE WHEN h.order_ack_printed_flag = 'Y' THEN 1 ELSE 0 END),
       pct_flagged           = CONVERT(decimal(5,1),
                                 100.0 * SUM(CASE WHEN h.order_ack_printed_flag = 'Y' THEN 1 ELSE 0 END)
                                 / NULLIF(COUNT(*), 0)),
       reading               = CASE
                                 WHEN 100.0 * SUM(CASE WHEN h.order_ack_printed_flag = 'Y' THEN 1 ELSE 0 END)
                                      / NULLIF(COUNT(*), 0) > 50
                                   THEN 'Flag means ACK PRODUCED - not a print count'
                                 ELSE 'Flag looks like a genuine PRINT marker'
                               END
FROM   oe_hdr h
JOIN   #emailed em ON em.order_no = h.order_no
WHERE  h.order_date >= @From AND h.order_date < @To
  AND  h.delete_flag = 'N';

-- 7. The full cross-tab: printed flag x acknowledgement_date x emailed.
--    "printed Y / emailed N" is the population that would get no PO and no
--    Sidemark from this business rule.
SELECT '7. CHANNEL CROSS-TAB' AS section,
       printed_flag = ISNULL(h.order_ack_printed_flag, '(null)'),
       ack_date_set = CASE WHEN h.acknowledgement_date IS NULL
                             OR h.acknowledgement_date < '1900-01-01' THEN 'N' ELSE 'Y' END,
       emailed      = CASE WHEN em.order_no IS NULL THEN 'N' ELSE 'Y' END,
       orders       = COUNT(*),
       pct          = CONVERT(decimal(5,1), 100.0 * COUNT(*) / SUM(COUNT(*)) OVER ())
FROM   oe_hdr h
LEFT   JOIN #emailed em ON em.order_no = h.order_no
WHERE  h.order_date >= @From AND h.order_date < @To
  AND  h.delete_flag = 'N'
GROUP BY ISNULL(h.order_ack_printed_flag, '(null)'),
         CASE WHEN h.acknowledgement_date IS NULL
                OR h.acknowledgement_date < '1900-01-01' THEN 'N' ELSE 'Y' END,
         CASE WHEN em.order_no IS NULL THEN 'N' ELSE 'Y' END
ORDER BY orders DESC;

-- 7b. The gap that matters for SA 54321, as one number: acknowledged on
--     paper (or at least produced) but never emailed.
SELECT '7b. PRINTED BUT NOT EMAILED' AS section,
       printed_not_emailed = COUNT(*)
FROM   oe_hdr h
LEFT   JOIN #emailed em ON em.order_no = h.order_no
WHERE  h.order_date >= @From AND h.order_date < @To
  AND  h.delete_flag = 'N'
  AND  h.order_ack_printed_flag = 'Y'
  AND  em.order_no IS NULL;

-- 8. Fax. central_fax_number is a destination, not proof anything was faxed,
--    so this only sizes the population that COULD be faxed. If it is
--    near-empty, fax is not a live channel and the document can say so.
SELECT '8. FAX NUMBER PRESENT' AS section,
       has_fax_number = CASE WHEN h.central_fax_number IS NULL
                               OR LTRIM(RTRIM(h.central_fax_number)) = '' THEN 'N' ELSE 'Y' END,
       emailed        = CASE WHEN em.order_no IS NULL THEN 'N' ELSE 'Y' END,
       orders         = COUNT(*)
FROM   oe_hdr h
LEFT   JOIN #emailed em ON em.order_no = h.order_no
WHERE  h.order_date >= @From AND h.order_date < @To
  AND  h.delete_flag = 'N'
GROUP BY CASE WHEN h.central_fax_number IS NULL
               OR LTRIM(RTRIM(h.central_fax_number)) = '' THEN 'N' ELSE 'Y' END,
         CASE WHEN em.order_no IS NULL THEN 'N' ELSE 'Y' END
ORDER BY orders DESC;

DROP TABLE #emailed;
DROP TABLE #orders;
