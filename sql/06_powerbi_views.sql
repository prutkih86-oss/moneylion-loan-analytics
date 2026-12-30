/*
    MoneyLion Analytics
    06_powerbi_views.sql

    Purpose: expose the clean layer to Power BI via SQL Server views.
    Sources: dbo.clean_loan, dbo.clean_payment.
    Outputs: dbo.vw_loan, dbo.vw_payment.
    Scope: exclude test-marked applications and their payments.
    Model: vw_loan[application_id] (1) --> vw_payment[application_id] (*).
    Cross-filter direction: single, from application to payment.
    Refresh: refresh both views together after a clean-layer rebuild because
             surrogate application IDs may be reassigned.
*/

USE MoneyLion_Analytics;
GO

-- ============================================================================
-- 01. Application view
-- ============================================================================
-- Grain: one row per application, including applications with no source loan ID.
-- Use application_id as the model key, not the nullable loan_id.
-- Cohort boundary is analytical; it is not a documented maturity date.

CREATE OR ALTER VIEW dbo.vw_loan AS
SELECT
    application_id,
    loan_id,
    CAST(application_date AS DATE) AS application_date,
    CAST(originated_date AS DATE) AS originated_date,

    CASE
        WHEN application_date < '20160701'
            THEN 'Before July 2016'
        ELSE 'July 2016 and later'
    END AS cohort,

    lead_type,
    state_code,
    loan_status,
    first_payment_status,
    pay_frequency,
    is_approved,
    is_originated,
    is_funded,
    loan_amount,
    apr,
    lead_cost,
    clarity_id,
    has_cf,
    has_payments,
    has_clarity_match

FROM dbo.clean_loan
WHERE is_test = 0;
GO


-- ============================================================================
-- 02. Payment view
-- ============================================================================
-- Grain: one record per loan, installment and collection flag.
-- Map each payment to the clean application key using the unique non-null loan ID.
-- Keep payment status as recorded, including None; Checked is not confirmed cash.

CREATE OR ALTER VIEW dbo.vw_payment AS
SELECT
    l.application_id,
    p.loan_id,
    p.installment_index,
    p.is_collection,
    CAST(p.payment_date AS DATE) AS payment_date,
    p.principal,
    p.fees,
    p.payment_amount,
    p.payment_status,
    p.payment_return_code

FROM dbo.clean_payment AS p
INNER JOIN dbo.clean_loan AS l
    ON p.loan_id = l.loan_id
WHERE l.is_test = 0;
GO


-- ============================================================================
-- 03. Validation - row counts
-- ============================================================================
-- Expected: vw_loan 577680 (two test-marked applications excluded).
-- Expected: vw_payment 689364 (all source payment records retained in the current data).

SELECT 'vw_loan' AS table_name, COUNT(*) AS total_rows
FROM dbo.vw_loan

UNION ALL

SELECT 'vw_payment', COUNT(*)
FROM dbo.vw_payment;
