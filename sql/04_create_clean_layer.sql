/*
    MoneyLion Analytics
    04_create_clean_layer.sql

    Purpose: rebuild typed clean tables from the staging layer.
    Sources: dbo.stg_loan, dbo.stg_payment, dbo.stg_clarity.
    Outputs: dbo.clean_loan, dbo.clean_payment, dbo.clean_clarity.
    Execution: full rebuild; existing clean tables are dropped and recreated.
    Safety: staging tables remain unchanged; the rebuild is not transactional.
*/

USE MoneyLion_Analytics;
GO

-- ============================================================================
-- 01. Clean payment
-- ============================================================================
-- Grain: one payment record per loan, installment and collection flag.

DROP TABLE IF EXISTS dbo.clean_payment;
GO

CREATE TABLE dbo.clean_payment (
    loan_id              NVARCHAR(30)   NOT NULL,
    installment_index    INT            NOT NULL,
    is_collection        BIT            NOT NULL,
    payment_date         DATETIME2(7)   NULL,
    principal            DECIMAL(18,2)  NULL,
    fees                 DECIMAL(18,2)  NULL,
    payment_amount       DECIMAL(18,2)  NULL,
    payment_status       NVARCHAR(30)   NULL,
    payment_return_code  NVARCHAR(10)   NULL,

    CONSTRAINT PK_clean_payment PRIMARY KEY (
        loan_id, installment_index, is_collection
    )
);

INSERT INTO dbo.clean_payment WITH (TABLOCK)
SELECT
    loanId,
    TRY_CONVERT(INT, installmentIndex),
    CASE UPPER(isCollection)
        WHEN 'TRUE' THEN 1
        WHEN 'FALSE' THEN 0
    END,
    TRY_CONVERT(DATETIME2(7), paymentDate),
    TRY_CONVERT(DECIMAL(18,2), principal),
    TRY_CONVERT(DECIMAL(18,2), fees),
    TRY_CONVERT(DECIMAL(18,2), paymentAmount),
    paymentStatus,  -- 'None' kept as its own category: meaning is not documented
    paymentReturnCode
FROM dbo.stg_payment;
GO


-- ============================================================================
-- 02. Clean Clarity
-- ============================================================================
-- Grain: one underwriting report; only selected analytical fields are included.

DROP TABLE IF EXISTS dbo.clean_clarity;
GO

CREATE TABLE dbo.clean_clarity (
    underwriting_id     NVARCHAR(30)   NOT NULL,
    clearfraud_score    DECIMAL(18,4)  NULL,
    fraud_indicators    INT            NULL,
    inquiries_24h       INT            NULL,
    inquiries_30d       INT            NULL,
    inquiries_365d      INT            NULL,
    overall_match       NVARCHAR(20)   NULL,
    ssn_name_match      NVARCHAR(20)   NULL,
    name_address_match  NVARCHAR(20)   NULL,

    CONSTRAINT PK_clean_clarity
        PRIMARY KEY (underwriting_id)
);

INSERT INTO dbo.clean_clarity
SELECT
    underwritingid,
    TRY_CONVERT(DECIMAL(18,4), clearfraudscore),
    TRY_CONVERT(INT, totalnumberoffraudindicators),
    TRY_CONVERT(INT, twentyfourhoursago),
    TRY_CONVERT(INT, thirtydaysago),
    TRY_CONVERT(INT, threesixtyfivedaysago),
    overallmatchresult,
    ssnnamematch,
    nameaddressmatch
FROM dbo.stg_clarity;
GO


-- ============================================================================
-- 03. Clean loan
-- ============================================================================
-- Grain: one application; surrogate application_id retains missing loan IDs.

DROP TABLE IF EXISTS dbo.clean_loan;
GO

CREATE TABLE dbo.clean_loan (
    application_id            INT IDENTITY(1,1)  NOT NULL,
    loan_id                   NVARCHAR(30)       NULL,
    customer_id               NVARCHAR(40)       NOT NULL,
    application_date          DATETIME2(7)       NULL,
    originated_date           DATETIME2(7)       NULL,
    pay_frequency             NVARCHAR(5)        NULL,
    apr                       DECIMAL(18,4)      NULL,
    loan_amount               DECIMAL(18,2)      NULL,
    scheduled_payment_amount  DECIMAL(18,2)      NULL,
    paid_off_count            INT                NULL,
    is_approved               BIT                NULL,
    is_originated             BIT                NULL,
    is_funded                 BIT                NULL,
    has_cf                    BIT                NULL,
    loan_status               NVARCHAR(50)       NULL,
    first_payment_status      NVARCHAR(30)       NULL,
    state_code                NVARCHAR(10)       NULL,
    lead_type                 NVARCHAR(30)       NULL,
    lead_cost                 DECIMAL(18,2)      NULL,
    clarity_id                NVARCHAR(30)       NULL,
    is_test                   BIT                NOT NULL,
    has_payments              BIT                NOT NULL,
    has_clarity_match         BIT                NOT NULL,

    CONSTRAINT PK_clean_loan
        PRIMARY KEY (application_id)
);

INSERT INTO dbo.clean_loan (
    loan_id,
    customer_id,
    application_date,
    originated_date,
    pay_frequency,
    apr,
    loan_amount,
    scheduled_payment_amount,
    paid_off_count,
    is_approved,
    is_originated,
    is_funded,
    has_cf,
    loan_status,
    first_payment_status,
    state_code,
    lead_type,
    lead_cost,
    clarity_id,
    is_test,
    has_payments,
    has_clarity_match
)
SELECT
    l.loanId,
    l.anon_ssn,
    TRY_CONVERT(DATETIME2(7), l.applicationDate),
    TRY_CONVERT(DATETIME2(7), l.originatedDate),
    l.payFrequency,

    TRY_CONVERT(DECIMAL(18,4), NULLIF(l.apr, 'NA')),
    TRY_CONVERT(DECIMAL(18,2), NULLIF(l.loanAmount, 'NA')),

    TRY_CONVERT(
        DECIMAL(18,2),
        l.originallyScheduledPaymentAmount
    ),

    TRY_CONVERT(INT, NULLIF(l.nPaidOff, 'NA')),

    CASE l.approved
        WHEN 'True' THEN 1
        WHEN 'False' THEN 0
    END,

    CASE l.originated
        WHEN 'True' THEN 1
        WHEN 'False' THEN 0
    END,

    TRY_CONVERT(BIT, l.isFunded),
    TRY_CONVERT(BIT, l.hasCF),
    l.loanStatus,
    l.fpStatus,
    l.state,
    l.leadType,
    TRY_CONVERT(DECIMAL(18,2), l.leadCost),
    l.clarityFraudId,

    CASE
        WHEN l.state LIKE '%-TEST' THEN 1
        ELSE 0
    END,

    CASE
        WHEN EXISTS (
            SELECT 1
            FROM dbo.clean_payment AS p
            WHERE p.loan_id = l.loanId
        ) THEN 1
        ELSE 0
    END,

    CASE
        WHEN EXISTS (
            SELECT 1
            FROM dbo.clean_clarity AS c
            WHERE c.underwriting_id = l.clarityFraudId
        ) THEN 1
        ELSE 0
    END

FROM dbo.stg_loan AS l;


CREATE UNIQUE INDEX UX_clean_loan_loan_id
    ON dbo.clean_loan (loan_id)
    WHERE loan_id IS NOT NULL;
GO


-- ============================================================================
-- 04. Validation - row counts
-- ============================================================================
-- Expected: clean_loan 577682, clean_payment 689364, clean_clarity 49752.

SELECT
    'clean_loan' AS table_name,
    COUNT(*) AS total_rows
FROM dbo.clean_loan

UNION ALL

SELECT 'clean_payment', COUNT(*)
FROM dbo.clean_payment

UNION ALL

SELECT 'clean_clarity', COUNT(*)
FROM dbo.clean_clarity;


-- ============================================================================
-- 05. Validation - loan
-- ============================================================================
-- Verify numeric placeholders, funding, test markers, and join coverage.

SELECT
    SUM(CASE WHEN apr IS NULL
        THEN 1 ELSE 0 END) AS apr_null,

    SUM(CASE WHEN loan_amount IS NULL
        THEN 1 ELSE 0 END) AS amount_null,

    SUM(CASE WHEN paid_off_count IS NULL
        THEN 1 ELSE 0 END) AS paid_off_null,

    SUM(CASE WHEN application_date IS NULL
        THEN 1 ELSE 0 END) AS app_date_null,

    COUNT(originated_date) AS with_orig_date,

    SUM(CASE WHEN is_funded = 1
        THEN 1 ELSE 0 END) AS funded,

    SUM(CASE WHEN is_funded = 1 AND has_payments = 0
        THEN 1 ELSE 0 END) AS funded_no_pay,

    SUM(CASE WHEN is_funded = 0 AND has_payments = 1
        THEN 1 ELSE 0 END) AS nonfunded_with_pay,

    SUM(CASE WHEN is_test = 1
        THEN 1 ELSE 0 END) AS test_rows,

    SUM(CASE WHEN has_clarity_match = 1
        THEN 1 ELSE 0 END) AS clarity_matched

FROM dbo.clean_loan;


-- ============================================================================
-- 06. Validation - payment
-- ============================================================================
-- Expected: status_null 0, status_none 164057, date_null 0.

SELECT
    SUM(CASE WHEN payment_status IS NULL
        THEN 1 ELSE 0 END) AS status_null,

    SUM(CASE WHEN payment_status = 'None'
        THEN 1 ELSE 0 END) AS status_none,

    SUM(CASE WHEN payment_date IS NULL
        THEN 1 ELSE 0 END) AS date_null

FROM dbo.clean_payment;


-- ============================================================================
-- 07. Validation - Clarity
-- ============================================================================
-- Expected: 49752 records, 137 missing scores, score range 122 to 965.

SELECT
    COUNT(*) AS total_rows,
    COUNT(clearfraud_score) AS non_null_scores,
    COUNT(*) - COUNT(clearfraud_score) AS null_scores,
    MIN(clearfraud_score) AS min_score,
    MAX(clearfraud_score) AS max_score

FROM dbo.clean_clarity;