-- =====================================================================
-- Billing Reconciliation: SQL build (MySQL 8+)
-- Tables loaded from CSV: invoices, payments (all columns imported as text)
-- As-of date for ageing: 2026-09-30 (same as the Power BI slicer)
-- =====================================================================
USE billing_recon;

-- ---------------------------------------------------------------------
-- 1. Clean, typed views over the raw tables
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW invoices_clean AS
SELECT
    invoice_id,
    customer_id,
    customer_name,
    category,
    CAST(invoice_date AS DATE)          AS invoice_date,
    CAST(due_date AS DATE)              AS due_date,
    CAST(total_billed AS DECIMAL(14,2)) AS total_billed   -- billed amount + tax
FROM invoices;

CREATE OR REPLACE VIEW payments_clean AS
SELECT
    payment_id,
    invoice_id,
    STR_TO_DATE(payment_date, '%m/%d/%Y') AS payment_date,
    CAST(amount_paid AS DECIMAL(14,2))    AS amount_paid
FROM payments;

-- ---------------------------------------------------------------------
-- 2. Invoice-level reconciliation (one row per invoice)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW reconciliation AS
SELECT
    i.invoice_id,
    i.customer_name,
    i.invoice_date,
    i.due_date,
    i.total_billed                                   AS total_invoiced,
    COALESCE(SUM(p.amount_paid), 0)                  AS total_collected,
    GREATEST(i.total_billed - COALESCE(SUM(p.amount_paid), 0), 0) AS outstanding,
    GREATEST(COALESCE(SUM(p.amount_paid), 0) - i.total_billed, 0) AS excess_paid,
    CASE
        WHEN COALESCE(SUM(p.amount_paid), 0) = 0                  THEN 'Unpaid'
        WHEN COALESCE(SUM(p.amount_paid), 0) < i.total_billed     THEN 'Short Paid'
        WHEN COALESCE(SUM(p.amount_paid), 0) = i.total_billed     THEN 'Matched'
        ELSE 'Excess Paid'
    END                                              AS payment_status
FROM invoices_clean i
LEFT JOIN payments_clean p ON p.invoice_id = i.invoice_id
GROUP BY i.invoice_id, i.customer_name, i.invoice_date, i.due_date, i.total_billed;

-- ---------------------------------------------------------------------
-- 3. Control check: Collected + Outstanding - Excess = Invoiced
--    Dashboard: 56,020,697 / 41,993,646 / 14,905,661 / 878,610
-- ---------------------------------------------------------------------
SELECT
    SUM(total_invoiced)                                               AS invoiced,
    SUM(total_collected)                                              AS collected,
    SUM(outstanding)                                                  AS outstanding,
    SUM(excess_paid)                                                  AS excess_paid,
    SUM(total_collected) + SUM(outstanding) - SUM(excess_paid)        AS recon_total,
    CASE WHEN ROUND(SUM(total_collected) + SUM(outstanding) - SUM(excess_paid), 2)
              = SUM(total_invoiced) THEN 'Reconciled' ELSE 'Mismatch' END AS recon_status
FROM reconciliation;

-- ---------------------------------------------------------------------
-- 4. Status counts. Dashboard: Matched 375 / Unpaid 158 / Short Paid 62 / Excess Paid 37
-- ---------------------------------------------------------------------
SELECT payment_status, COUNT(*) AS invoices
FROM reconciliation
GROUP BY payment_status
ORDER BY invoices DESC;

-- ---------------------------------------------------------------------
-- 5. Collection rate (excl. excess). Dashboard: 73.39%
-- ---------------------------------------------------------------------
SELECT ROUND(100 * (SUM(total_collected) - SUM(excess_paid)) / SUM(total_invoiced), 2)
       AS collection_rate_pct
FROM reconciliation;

-- ---------------------------------------------------------------------
-- 6. Outstanding by ageing bucket as of 2026-09-30 (days past due date)
--    Dashboard: Current 3.13M / 1-30 3.47M / 31-60 2.25M / 61-90 1.22M / 90+ 4.84M
-- ---------------------------------------------------------------------
SELECT
    CASE
        WHEN DATEDIFF('2026-09-30', due_date) <= 0  THEN '1. Current'
        WHEN DATEDIFF('2026-09-30', due_date) <= 30 THEN '2. 1-30 days'
        WHEN DATEDIFF('2026-09-30', due_date) <= 60 THEN '3. 31-60 days'
        WHEN DATEDIFF('2026-09-30', due_date) <= 90 THEN '4. 61-90 days'
        ELSE '5. 90+ days'
    END                                         AS ageing_bucket,
    COUNT(*)                                    AS invoices,
    SUM(outstanding)                            AS outstanding,
    ROUND(100 * SUM(outstanding) / SUM(SUM(outstanding)) OVER (), 1) AS pct_of_outstanding
FROM reconciliation
WHERE outstanding > 0
GROUP BY ageing_bucket
ORDER BY ageing_bucket;

-- ---------------------------------------------------------------------
-- 7. Top 10 customers by outstanding, with share of total
--    Dashboard: Top 10 share 57.9% (Cedar 1.02M, Peak 0.96M, Zenith 0.95M)
-- ---------------------------------------------------------------------
WITH cust AS (
    SELECT customer_name, SUM(outstanding) AS outstanding
    FROM reconciliation
    GROUP BY customer_name
),
ranked AS (
    SELECT customer_name,
           outstanding,
           RANK() OVER (ORDER BY outstanding DESC)                AS rnk,
           100 * outstanding / SUM(outstanding) OVER ()           AS pct_of_total
    FROM cust
)
SELECT customer_name,
       ROUND(outstanding, 2)                       AS outstanding,
       rnk,
       ROUND(pct_of_total, 1)                      AS pct_of_total,
       ROUND(SUM(pct_of_total) OVER (ORDER BY rnk), 1) AS cumulative_pct
FROM ranked
WHERE rnk <= 10
ORDER BY rnk;

-- ---------------------------------------------------------------------
-- 8. Monthly collections (by payment date) with running total
-- ---------------------------------------------------------------------
WITH monthly AS (
    SELECT DATE_FORMAT(payment_date, '%Y-%m') AS month,
           SUM(amount_paid)                   AS collected
    FROM payments_clean
    GROUP BY DATE_FORMAT(payment_date, '%Y-%m')
)
SELECT month,
       collected,
       SUM(collected) OVER (ORDER BY month) AS running_collected
FROM monthly
ORDER BY month;

-- ---------------------------------------------------------------------
-- 9. Invoiced vs collected by invoice month, with month-on-month change
-- ---------------------------------------------------------------------
WITH m AS (
    SELECT DATE_FORMAT(invoice_date, '%Y-%m') AS month,
           SUM(total_invoiced)  AS invoiced,
           SUM(total_collected) AS collected
    FROM reconciliation
    GROUP BY DATE_FORMAT(invoice_date, '%Y-%m')
)
SELECT month, invoiced, collected,
       ROUND(100 * collected / invoiced, 1) AS collected_pct,
       invoiced - LAG(invoiced) OVER (ORDER BY month) AS invoiced_change_vs_prev_month
FROM m
ORDER BY month;
