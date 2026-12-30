/*
    MoneyLion Analytics
    03_data_quality_audit.sql

    Purpose: profile the raw staging data before creating the clean layer.
    Sources: dbo.stg_loan, dbo.stg_payment, dbo.stg_clarity.
    Execution: run all checks together or select an individual check in SSMS.
    Safety: read-only profiling; no staging records are modified.
*/

USE MoneyLion_Analytics;
GO

-- ============================================================================
-- 01. Loan key integrity
-- ============================================================================

-- Check 01: Loan ID completeness and uniqueness
SELECT
    COUNT(*) AS total_rows,
    COUNT(loanId) AS non_null_ids,
    COUNT(DISTINCT loanId) AS unique_ids,
    COUNT(*) - COUNT(loanId) AS null_ids,
    COUNT(loanId) - COUNT(DISTINCT loanId) AS duplicate_ids
FROM dbo.stg_loan;

-- Check 02: Status combinations for applications without a loan ID
SELECT
    loanStatus,
    approved,
    originated,
    isFunded,
    COUNT(*) AS total_rows
FROM dbo.stg_loan
WHERE loanId IS NULL
GROUP BY
    loanStatus,
    approved,
    originated,
    isFunded
ORDER BY total_rows DESC;

-- Check 03: Acquisition cost and available attributes for missing loan IDs
SELECT
    leadType,
    COUNT(*) AS total_rows,
    COUNT(anon_ssn) AS customer_ids,
    COUNT(applicationDate) AS application_dates,
    SUM(TRY_CAST(leadCost AS DECIMAL(18,2))) AS total_lead_cost
FROM dbo.stg_loan
WHERE loanId IS NULL
GROUP BY leadType
ORDER BY total_rows DESC;

-- ============================================================================
-- 02. Payment grain and key integrity
-- ============================================================================

-- Check 04: Payment volume and key completeness
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT loanId) AS unique_loans,
    COUNT(*) - COUNT(loanId) AS null_loan_ids,
    COUNT(*) - COUNT(installmentIndex) AS null_installment_ids
FROM dbo.stg_payment;

-- Check 05: Repeated loan and installment pairs
SELECT
    COUNT(*) AS repeated_key_groups,
    SUM(row_count - 1) AS excess_rows
FROM (
    SELECT
        loanId,
        installmentIndex,
        COUNT(*) AS row_count
    FROM dbo.stg_payment
    GROUP BY loanId, installmentIndex
    HAVING COUNT(*) > 1
) AS duplicates;

-- Check 06: Exact duplicates across all payment columns
SELECT
    COUNT(*) AS duplicate_groups,
    COALESCE(SUM(row_count - 1), 0) AS duplicate_rows
FROM (
    SELECT
        loanId,
        installmentIndex,
        isCollection,
        paymentDate,
        principal,
        fees,
        paymentAmount,
        paymentStatus,
        paymentReturnCode,
        COUNT(*) AS row_count
    FROM dbo.stg_payment
    GROUP BY
        loanId,
        installmentIndex,
        isCollection,
        paymentDate,
        principal,
        fees,
        paymentAmount,
        paymentStatus,
        paymentReturnCode
    HAVING COUNT(*) > 1
) AS duplicates;

-- Check 07: Payment status and collection flag in repeated pairs
WITH repeated_payments AS (
    SELECT *,
        COUNT(*) OVER (
            PARTITION BY loanId, installmentIndex
        ) AS row_count
    FROM dbo.stg_payment
)
SELECT
    paymentStatus,
    isCollection,
    COUNT(*) AS total_rows
FROM repeated_payments
WHERE row_count > 1
GROUP BY paymentStatus, isCollection
ORDER BY total_rows DESC;

-- Check 08: Regular and collection records in repeated installment pairs
WITH payment_pairs AS (
    SELECT
        loanId,
        installmentIndex,
        COUNT(*) AS row_count,
        SUM(CASE WHEN isCollection = 'TRUE'
            THEN 1 ELSE 0 END) AS collection_rows,
        SUM(CASE WHEN isCollection = 'FALSE'
            THEN 1 ELSE 0 END) AS regular_rows
    FROM dbo.stg_payment
    GROUP BY loanId, installmentIndex
    HAVING COUNT(*) > 1
)
SELECT
    collection_rows,
    regular_rows,
    COUNT(*) AS total_pairs
FROM payment_pairs
GROUP BY collection_rows, regular_rows;

-- Check 09: Candidate composite key uniqueness
SELECT
    loanId,
    installmentIndex,
    isCollection,
    COUNT(*) AS row_count
FROM dbo.stg_payment
GROUP BY
    loanId,
    installmentIndex,
    isCollection
HAVING COUNT(*) > 1;

-- Check 10: Missing collection flags
SELECT COUNT(*) AS null_collection_flags
FROM dbo.stg_payment
WHERE isCollection IS NULL;

-- ============================================================================
-- 03. Clarity keys and referential integrity
-- ============================================================================

-- Check 11: Underwriting ID completeness and uniqueness
SELECT
    COUNT(*) AS total_rows,
    COUNT(underwritingid) AS non_null_ids,
    COUNT(DISTINCT underwritingid) AS unique_ids,
    COUNT(*) - COUNT(underwritingid) AS null_ids,
    COUNT(underwritingid) -
        COUNT(DISTINCT underwritingid) AS duplicate_ids
FROM dbo.stg_clarity;

-- Check 12: Payments without a matching loan
SELECT
    COUNT(*) AS orphan_payment_rows,
    COUNT(DISTINCT p.loanId) AS orphan_loan_ids
FROM dbo.stg_payment AS p
LEFT JOIN dbo.stg_loan AS l
    ON p.loanId = l.loanId
WHERE l.loanId IS NULL;

-- Check 13: Clarity ID coverage and join matches
SELECT
    COUNT(*) AS total_applications,
    COUNT(l.clarityFraudId) AS applications_with_clarity_id,
    COUNT(c.underwritingid) AS matched_clarity_records,
    COUNT(l.clarityFraudId) -
        COUNT(c.underwritingid) AS unmatched_clarity_ids
FROM dbo.stg_loan AS l
LEFT JOIN dbo.stg_clarity AS c
    ON l.clarityFraudId = c.underwritingid;

-- Check 14: Clarity identifier lengths and trailing carriage returns
SELECT
    'Loan' AS source_table,
    MIN(LEN(clarityFraudId)) AS min_length,
    MAX(LEN(clarityFraudId)) AS max_length,
    SUM(CASE WHEN RIGHT(clarityFraudId, 1) = CHAR(13)
        THEN 1 ELSE 0 END) AS trailing_cr
FROM dbo.stg_loan

UNION ALL

SELECT
    'Clarity',
    MIN(LEN(underwritingid)),
    MAX(LEN(underwritingid)),
    SUM(CASE WHEN RIGHT(underwritingid, 1) = CHAR(13)
        THEN 1 ELSE 0 END)
FROM dbo.stg_clarity;

-- Check 15: Approval and funding by Clarity match group
WITH clarity_coverage AS (
    SELECT
        CASE
            WHEN c.underwritingid IS NOT NULL
                THEN 'Matched'
            WHEN l.clarityFraudId IS NOT NULL
                THEN 'Unmatched'
            ELSE 'No ID'
        END AS clarity_group,
        l.approved,
        l.isFunded
    FROM dbo.stg_loan AS l
    LEFT JOIN dbo.stg_clarity AS c
        ON l.clarityFraudId = c.underwritingid
)
SELECT
    clarity_group,
    COUNT(*) AS total_applications,
    SUM(CASE WHEN approved = 'True'
        THEN 1 ELSE 0 END) AS approved_loans,
    SUM(CASE WHEN isFunded = '1'
        THEN 1 ELSE 0 END) AS funded_loans,
    CAST(
        100.0 * SUM(CASE WHEN approved = 'True'
            THEN 1 ELSE 0 END) / COUNT(*)
        AS DECIMAL(10,2)
    ) AS approval_rate_pct
FROM clarity_coverage
GROUP BY clarity_group;

-- Check 16: Clarity reports without a matching application
SELECT COUNT(*) AS orphan_clarity_records
FROM dbo.stg_clarity AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM dbo.stg_loan AS l
    WHERE l.clarityFraudId = c.underwritingid
);

-- Check 17: Applications per matched Clarity report
WITH clarity_links AS (
    SELECT
        c.underwritingid,
        COUNT(*) AS application_count
    FROM dbo.stg_clarity AS c
    INNER JOIN dbo.stg_loan AS l
        ON c.underwritingid = l.clarityFraudId
    GROUP BY c.underwritingid
)
SELECT
    application_count,
    COUNT(*) AS clarity_records
FROM clarity_links
GROUP BY application_count
ORDER BY application_count;

-- Check 18: Distinct customer identifiers per reused Clarity report
WITH repeated_clarity AS (
    SELECT
        c.underwritingid,
        COUNT(*) AS applications,
        COUNT(DISTINCT l.anon_ssn) AS unique_customers
    FROM dbo.stg_clarity AS c
    INNER JOIN dbo.stg_loan AS l
        ON c.underwritingid = l.clarityFraudId
    GROUP BY c.underwritingid
    HAVING COUNT(*) > 1
)
SELECT
    unique_customers,
    COUNT(*) AS clarity_records
FROM repeated_clarity
GROUP BY unique_customers
ORDER BY unique_customers;

-- ============================================================================
-- 04. Missing values and business rules
-- ============================================================================

-- Check 19: Dynamic NULL and blank profiling across all staging columns
DECLARE @sql NVARCHAR(MAX);

SELECT @sql = STRING_AGG(
    CAST(
        'SELECT ' +
        QUOTENAME(t.name, '''') + ' AS table_name, ' +
        QUOTENAME(c.name, '''') + ' AS column_name, ' +
        'COUNT_BIG(*) AS total_rows, ' +
        'COUNT_BIG(*) - COUNT_BIG(' +
            QUOTENAME(c.name) + ') AS null_count, ' +
        'COUNT_BIG(CASE WHEN TRIM(' +
            QUOTENAME(c.name) + ') = ''''
            THEN 1 END) AS blank_count, ' +
        'CAST(100.0 * (COUNT_BIG(*) - COUNT_BIG(' +
            QUOTENAME(c.name) + ')) /
            NULLIF(COUNT_BIG(*), 0)
            AS DECIMAL(10,2)) AS null_pct ' +
        'FROM dbo.' + QUOTENAME(t.name)
        AS NVARCHAR(MAX)
    ),
    ' UNION ALL '
)
FROM sys.tables AS t
JOIN sys.columns AS c
    ON t.object_id = c.object_id
WHERE t.schema_id = SCHEMA_ID('dbo')
    AND t.name IN ('stg_loan', 'stg_payment', 'stg_clarity');

SET @sql = @sql +
    ' ORDER BY table_name, null_pct DESC, column_name;';

EXEC sp_executesql @sql;

-- Check 20: Approval, origination and funding combinations
SELECT
    approved,
    originated,
    isFunded,
    COUNT(*) AS total_rows,
    COUNT(originatedDate) AS with_origination_date,
    COUNT(fpStatus) AS with_first_payment_status
FROM dbo.stg_loan
GROUP BY approved, originated, isFunded
ORDER BY total_rows DESC;

-- Check 21: Payment return code completeness by status
SELECT
    paymentStatus,
    COUNT(*) AS total_rows,
    COUNT(paymentReturnCode) AS with_return_code,
    COUNT(*) - COUNT(paymentReturnCode) AS null_return_code
FROM dbo.stg_payment
GROUP BY paymentStatus
ORDER BY total_rows DESC;

-- Check 22: Approval and origination status discrepancies
SELECT
    approved,
    originated,
    isFunded,
    loanStatus,
    COUNT(*) AS total_rows
FROM dbo.stg_loan
WHERE (approved = 'False' AND originated = 'True')
   OR (approved = 'True' AND originated = 'False')
GROUP BY
    approved,
    originated,
    isFunded,
    loanStatus
ORDER BY total_rows DESC;

-- ============================================================================
-- 05. Type conversion and payment coverage
-- ============================================================================

-- Check 23: Loan numeric conversion failures
SELECT
    SUM(CASE WHEN apr IS NOT NULL
        AND TRY_CAST(apr AS DECIMAL(18,6)) IS NULL
        THEN 1 ELSE 0 END) AS invalid_apr,

    SUM(CASE WHEN loanAmount IS NOT NULL
        AND TRY_CAST(loanAmount AS DECIMAL(18,2)) IS NULL
        THEN 1 ELSE 0 END) AS invalid_loan_amount,

    SUM(CASE WHEN leadCost IS NOT NULL
        AND TRY_CAST(leadCost AS DECIMAL(18,2)) IS NULL
        THEN 1 ELSE 0 END) AS invalid_lead_cost,

    SUM(CASE WHEN nPaidOff IS NOT NULL
        AND TRY_CAST(nPaidOff AS INT) IS NULL
        THEN 1 ELSE 0 END) AS invalid_paid_off,

    SUM(CASE WHEN originallyScheduledPaymentAmount IS NOT NULL
        AND TRY_CAST(originallyScheduledPaymentAmount
            AS DECIMAL(18,2)) IS NULL
        THEN 1 ELSE 0 END) AS invalid_scheduled_amount
FROM dbo.stg_loan;

-- Check 24: Payment record coverage for funded and non-funded applications
WITH payment_loans AS (
    SELECT DISTINCT loanId
    FROM dbo.stg_payment
)
SELECT
    l.isFunded,
    COUNT(*) AS total_applications,
    COUNT(p.loanId) AS with_payment_records,
    COUNT(*) - COUNT(p.loanId) AS without_payment_records
FROM dbo.stg_loan AS l
LEFT JOIN payment_loans AS p
    ON l.loanId = p.loanId
GROUP BY l.isFunded;

-- Check 25: Payment numeric conversion failures
SELECT
    SUM(CASE WHEN installmentIndex IS NOT NULL
        AND TRY_CAST(installmentIndex AS INT) IS NULL
        THEN 1 ELSE 0 END) AS invalid_installment_index,

    SUM(CASE WHEN principal IS NOT NULL
        AND TRY_CAST(principal AS DECIMAL(18,2)) IS NULL
        THEN 1 ELSE 0 END) AS invalid_principal,

    SUM(CASE WHEN fees IS NOT NULL
        AND TRY_CAST(fees AS DECIMAL(18,2)) IS NULL
        THEN 1 ELSE 0 END) AS invalid_fees,

    SUM(CASE WHEN paymentAmount IS NOT NULL
        AND TRY_CAST(paymentAmount AS DECIMAL(18,2)) IS NULL
        THEN 1 ELSE 0 END) AS invalid_payment_amount
FROM dbo.stg_payment;

-- Check 26: Date conversion failures
SELECT
    'applicationDate' AS column_name,
    COUNT(*) AS invalid_dates
FROM dbo.stg_loan
WHERE applicationDate IS NOT NULL
    AND TRY_CAST(applicationDate AS DATETIME2(7)) IS NULL

UNION ALL

SELECT
    'originatedDate',
    COUNT(*)
FROM dbo.stg_loan
WHERE originatedDate IS NOT NULL
    AND TRY_CAST(originatedDate AS DATETIME2(7)) IS NULL

UNION ALL

SELECT
    'paymentDate',
    COUNT(*)
FROM dbo.stg_payment
WHERE paymentDate IS NOT NULL
    AND TRY_CAST(paymentDate AS DATETIME2(7)) IS NULL;

-- Check 27: Raw values of Boolean fields
SELECT 'approved' AS column_name, approved AS raw_value,
       COUNT(*) AS total_rows
FROM dbo.stg_loan
GROUP BY approved

UNION ALL

SELECT 'originated', originated, COUNT(*)
FROM dbo.stg_loan
GROUP BY originated

UNION ALL

SELECT 'isFunded', isFunded, COUNT(*)
FROM dbo.stg_loan
GROUP BY isFunded

UNION ALL

SELECT 'hasCF', hasCF, COUNT(*)
FROM dbo.stg_loan
GROUP BY hasCF

UNION ALL

SELECT 'isCollection', isCollection, COUNT(*)
FROM dbo.stg_payment
GROUP BY isCollection

ORDER BY column_name, raw_value;

-- ============================================================================
-- 06. Field lengths and Clarity profiling
-- ============================================================================

-- Check 28: Maximum loan text field lengths
SELECT
    MAX(LEN(loanId)) AS loan_id_length,
    MAX(LEN(anon_ssn)) AS customer_id_length,
    MAX(LEN(payFrequency)) AS pay_frequency_length,
    MAX(LEN(loanStatus)) AS loan_status_length,
    MAX(LEN(state)) AS state_length,
    MAX(LEN(leadType)) AS lead_type_length,
    MAX(LEN(fpStatus)) AS fp_status_length,
    MAX(LEN(clarityFraudId)) AS clarity_id_length
FROM dbo.stg_loan;

-- Check 29: Maximum payment text field lengths
SELECT
    MAX(LEN(loanId)) AS loan_id_length,
    MAX(LEN(paymentStatus)) AS payment_status_length,
    MAX(LEN(paymentReturnCode)) AS return_code_length
FROM dbo.stg_payment;

-- Check 30: Maximum Clarity underwriting ID length
SELECT
    MAX(LEN(underwritingid)) AS underwriting_id_length
FROM dbo.stg_clarity;

-- Check 31: Clarity score completeness, conversion and range
SELECT
    COUNT(*) AS total_rows,
    COUNT(clearfraudscore) AS non_null_scores,
    SUM(CASE WHEN clearfraudscore IS NOT NULL
        AND TRY_CAST(clearfraudscore AS DECIMAL(18,4)) IS NULL
        THEN 1 ELSE 0 END) AS invalid_scores,
    MIN(TRY_CAST(clearfraudscore AS DECIMAL(18,4))) AS min_score,
    MAX(TRY_CAST(clearfraudscore AS DECIMAL(18,4))) AS max_score
FROM dbo.stg_clarity;

-- Check 32: Missing and non-standard state codes
SELECT
    state,
    COUNT(*) AS total_rows
FROM dbo.stg_loan
WHERE LEN(state) <> 2 OR state IS NULL
GROUP BY state
ORDER BY total_rows DESC;

-- Check 33: Selected Clarity integer field lengths and conversion failures
SELECT
    column_name,
    MAX(LEN(raw_value)) AS max_length,
    SUM(CASE WHEN raw_value IS NOT NULL
        AND TRY_CAST(raw_value AS INT) IS NULL
        THEN 1 ELSE 0 END) AS invalid_int
FROM dbo.stg_clarity
CROSS APPLY (VALUES
    ('fraud_indicators', totalnumberoffraudindicators),
    ('inquiries_24h', twentyfourhoursago),
    ('inquiries_30d', thirtydaysago),
    ('inquiries_365d', threesixtyfivedaysago)
) AS v(column_name, raw_value)
GROUP BY column_name;

-- Check 34: Selected Clarity match field lengths
SELECT
    MAX(LEN(overallmatchresult)) AS overall_match_length,
    MAX(LEN(ssnnamematch)) AS ssn_name_match_length,
    MAX(LEN(nameaddressmatch)) AS name_address_match_length
FROM dbo.stg_clarity;

-- ============================================================================
-- 07. Placeholder value validation
-- ============================================================================

-- Check 35: Raw non-numeric values in loan numeric fields
SELECT 'apr' AS column_name, apr AS raw_value,
       COUNT(*) AS total_rows
FROM dbo.stg_loan
WHERE apr IS NOT NULL
    AND TRY_CAST(apr AS DECIMAL(18,4)) IS NULL
GROUP BY apr

UNION ALL

SELECT 'loanAmount', loanAmount, COUNT(*)
FROM dbo.stg_loan
WHERE loanAmount IS NOT NULL
    AND TRY_CAST(loanAmount AS DECIMAL(18,2)) IS NULL
GROUP BY loanAmount

UNION ALL

SELECT 'nPaidOff', nPaidOff, COUNT(*)
FROM dbo.stg_loan
WHERE nPaidOff IS NOT NULL
    AND TRY_CAST(nPaidOff AS INT) IS NULL
GROUP BY nPaidOff;

-- Check 36: 'None' placeholder in payment status
-- Kept as a separate category in the clean layer: business meaning is not documented.
SELECT
    COUNT(*) AS none_rows,
    COUNT(paymentReturnCode) AS with_return_code,
    SUM(CASE WHEN TRY_CAST(paymentDate AS DATETIME2(7)) >= '20170401'
        THEN 1 ELSE 0 END) AS dated_from_april_2017
FROM dbo.stg_payment
WHERE paymentStatus = 'None';
