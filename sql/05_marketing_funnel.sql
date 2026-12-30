/*
    MoneyLion Analytics
    05_marketing_funnel.sql

    Purpose: acquisition funnel, loan outcomes and net cash proxy by lead type.
    Sources: dbo.clean_loan, dbo.clean_payment.
    Scope: test-marked applications excluded.
    Safety: read-only analytical queries.
*/

USE MoneyLion_Analytics;
GO

-- ============================================================================
-- 01. Application funnel and lead cost
-- ============================================================================
-- Cost per funded loan covers recorded lead cost only; it is not full CAC.
-- Zero recorded lead cost does not establish cost-free acquisition.
-- Lead types include acquisition sources and other business segments.

SELECT
    lead_type,
    COUNT(*) AS applications,

    SUM(CAST(is_approved AS INT)) AS approved,
    SUM(CAST(is_funded AS INT)) AS funded,

    CAST(
        100.0 * SUM(CAST(is_approved AS INT)) / COUNT(*)
        AS DECIMAL(10,2)
    ) AS approval_rate_pct,

    CAST(
        100.0 * SUM(CAST(is_funded AS INT)) / COUNT(*)
        AS DECIMAL(10,2)
    ) AS funding_rate_pct,

    SUM(lead_cost) AS total_lead_cost,

    CAST(
        SUM(lead_cost) /
        NULLIF(SUM(CAST(is_funded AS INT)), 0)
        AS DECIMAL(18,2)
    ) AS cost_per_funded_loan

FROM dbo.clean_loan
WHERE is_test = 0
GROUP BY lead_type
ORDER BY applications DESC;

-- ============================================================================
-- 02. Funded loan outcomes by lead type
-- ============================================================================
-- Statuses reflect the data extract, not a final default outcome.
-- Paid-off share counts only 'Paid Off Loan'; settlements are not included.
-- still_open_pct counts only 'New Loan', not every potentially open loan.
-- First-payment rejection denominator includes only Checked and Rejected.

SELECT
    lead_type,
    COUNT(*) AS funded,
    CAST(100.0 * SUM(CASE WHEN loan_status = 'Paid Off Loan'
         THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(10,1)) AS paid_off_pct,
    CAST(100.0 * SUM(CASE WHEN loan_status IN ('Internal Collection', 'External Collection')
         THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(10,1)) AS collection_pct,
    CAST(100.0 * SUM(CASE WHEN loan_status = 'New Loan'
         THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(10,1)) AS still_open_pct,
    CAST(100.0 * SUM(CASE WHEN first_payment_status = 'Rejected' THEN 1 ELSE 0 END)
         / NULLIF(SUM(CASE WHEN first_payment_status IN ('Checked', 'Rejected')
                      THEN 1 ELSE 0 END), 0) AS DECIMAL(10,1)) AS first_payment_rejected_pct
FROM dbo.clean_loan
WHERE is_test = 0 AND is_funded = 1
GROUP BY lead_type
ORDER BY funded DESC;

-- ============================================================================
-- 03. Net cash proxy by lead type
-- ============================================================================
-- Net cash proxy = Checked payments - funded amount - recorded lead cost.
-- NOT profit: Checked is not confirmed cash receipt; open loans may pay later.
-- Operating costs are absent; loan_amount is assumed to be the disbursed amount.
-- Lead cost includes all applications, not only funded applications.
-- Aggregate payment records by loan before joining to avoid multiplying loan costs.

WITH paid AS (
    SELECT loan_id, SUM(payment_amount) AS checked_amount
    FROM dbo.clean_payment
    WHERE payment_status = 'Checked'
    GROUP BY loan_id
)
SELECT
    l.lead_type,
    SUM(CASE WHEN l.is_funded = 1 THEN l.loan_amount ELSE 0 END) AS funded_amount,
    SUM(l.lead_cost) AS lead_cost,
    SUM(CASE WHEN l.is_funded = 1 THEN ISNULL(p.checked_amount, 0) ELSE 0 END) AS checked_amount,
    SUM(CASE WHEN l.is_funded = 1 THEN ISNULL(p.checked_amount, 0) - l.loan_amount ELSE 0 END)
        - SUM(l.lead_cost) AS net_cash_proxy
FROM dbo.clean_loan AS l
LEFT JOIN paid AS p ON p.loan_id = l.loan_id
WHERE l.is_test = 0
GROUP BY l.lead_type
ORDER BY net_cash_proxy DESC;

-- ============================================================================
-- 04. Net cash proxy by application cohort
-- ============================================================================
-- July 2016 is an analytical cut-off, not a documented maturity or snapshot date.
-- Older loans are not guaranteed to be closed; follow-up periods may differ.
-- Use the same proxy definition; payment amounts cover the available observation period.

;WITH paid AS (
    SELECT
        loan_id,
        SUM(payment_amount) AS checked_amount
    FROM dbo.clean_payment
    WHERE payment_status = 'Checked'
    GROUP BY loan_id
),
cohorts AS (
    SELECT
        l.*,
        ISNULL(p.checked_amount, 0) AS checked_amount,
        CASE
            WHEN l.application_date < '20160701'
                THEN 'Before July 2016'
            ELSE 'July 2016 and later'
        END AS cohort
    FROM dbo.clean_loan AS l
    LEFT JOIN paid AS p ON p.loan_id = l.loan_id
    WHERE l.is_test = 0
)
SELECT
    cohort,
    lead_type,
    COUNT(*) AS applications,
    SUM(CAST(is_funded AS INT)) AS funded,

    SUM(CASE WHEN is_funded = 1
        THEN loan_amount ELSE 0 END) AS funded_amount,

    SUM(lead_cost) AS lead_cost,

    SUM(CASE WHEN is_funded = 1
        THEN checked_amount ELSE 0 END) AS checked_amount,

    SUM(CASE WHEN is_funded = 1
        THEN checked_amount - loan_amount ELSE 0 END)
        - SUM(lead_cost) AS net_cash_proxy,

    SUM(CASE WHEN is_funded = 1 AND loan_amount IS NULL
        THEN 1 ELSE 0 END) AS missing_funded_amount

FROM cohorts
GROUP BY cohort, lead_type
ORDER BY cohort, applications DESC;
