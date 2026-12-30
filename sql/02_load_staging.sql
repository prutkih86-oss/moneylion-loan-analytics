/* 02_load_staging.sql
   Create and populate the raw-text staging layer from the original CSV files.
   Run after 01_create_database.sql, on a database without staging tables.
   Extract all three ZIP files into one folder and edit @DataDirectory.
   SQL Server must be able to read the folder. CSVs use UTF-8 and LF line endings.
   Existing staging tables are never overwritten. Failed imports are rolled back.
*/
USE MoneyLion_Analytics;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @DataDirectory NVARCHAR(4000) = N'C:\MoneyLion\data'; -- Edit this path

IF RIGHT(@DataDirectory, 1) NOT IN (N'\', N'/')
    SET @DataDirectory += N'\';

DECLARE @sql NVARCHAR(MAX);
DECLARE @loan_rows BIGINT, @payment_rows BIGINT, @clarity_rows BIGINT;

BEGIN TRY
    BEGIN TRANSACTION;

    IF OBJECT_ID(N'dbo.stg_loan', N'U') IS NOT NULL
       OR OBJECT_ID(N'dbo.stg_payment', N'U') IS NOT NULL
       OR OBJECT_ID(N'dbo.stg_clarity', N'U') IS NOT NULL
        THROW 50001, 'Staging already exists. No tables will be replaced or appended.', 1;

    -- Preserve source fields as text; type conversion belongs in the clean layer.

    CREATE TABLE dbo.stg_loan (
        [loanId] NVARCHAR(MAX) NULL,
        [anon_ssn] NVARCHAR(MAX) NULL,
        [payFrequency] NVARCHAR(MAX) NULL,
        [apr] NVARCHAR(MAX) NULL,
        [applicationDate] NVARCHAR(MAX) NULL,
        [originated] NVARCHAR(MAX) NULL,
        [originatedDate] NVARCHAR(MAX) NULL,
        [nPaidOff] NVARCHAR(MAX) NULL,
        [approved] NVARCHAR(MAX) NULL,
        [isFunded] NVARCHAR(MAX) NULL,
        [loanStatus] NVARCHAR(MAX) NULL,
        [loanAmount] NVARCHAR(MAX) NULL,
        [originallyScheduledPaymentAmount] NVARCHAR(MAX) NULL,
        [state] NVARCHAR(MAX) NULL,
        [leadType] NVARCHAR(MAX) NULL,
        [leadCost] NVARCHAR(MAX) NULL,
        [fpStatus] NVARCHAR(MAX) NULL,
        [clarityFraudId] NVARCHAR(MAX) NULL,
        [hasCF] NVARCHAR(MAX) NULL
    );

    -- Load loan.csv in the original CSV column order.
    SET @sql = N'BULK INSERT dbo.stg_loan
        FROM ''' + REPLACE(@DataDirectory + N'loan.csv', N'''', N'''''') + N'''
        WITH (
            FORMAT = ''CSV'',
            FIRSTROW = 2,
            FIELDTERMINATOR = '','',
            FIELDQUOTE = ''"'',
            ROWTERMINATOR = ''0x0a'',
            CODEPAGE = ''65001'',
            KEEPNULLS,
            TABLOCK
        );';
    EXEC sys.sp_executesql @sql;


    CREATE TABLE dbo.stg_payment (
        [loanId] NVARCHAR(MAX) NULL,
        [installmentIndex] NVARCHAR(MAX) NULL,
        [isCollection] NVARCHAR(MAX) NULL,
        [paymentDate] NVARCHAR(MAX) NULL,
        [principal] NVARCHAR(MAX) NULL,
        [fees] NVARCHAR(MAX) NULL,
        [paymentAmount] NVARCHAR(MAX) NULL,
        [paymentStatus] NVARCHAR(MAX) NULL,
        [paymentReturnCode] NVARCHAR(MAX) NULL
    );

    -- Load payment.csv in the original CSV column order.
    SET @sql = N'BULK INSERT dbo.stg_payment
        FROM ''' + REPLACE(@DataDirectory + N'payment.csv', N'''', N'''''') + N'''
        WITH (
            FORMAT = ''CSV'',
            FIRSTROW = 2,
            FIELDTERMINATOR = '','',
            FIELDQUOTE = ''"'',
            ROWTERMINATOR = ''0x0a'',
            CODEPAGE = ''65001'',
            KEEPNULLS,
            TABLOCK
        );';
    EXEC sys.sp_executesql @sql;


    CREATE TABLE dbo.stg_clarity (
        [thirtydaysago] NVARCHAR(MAX) NULL,
        [twentyfourhoursago] NVARCHAR(MAX) NULL,
        [oneminuteago] NVARCHAR(MAX) NULL,
        [onehourago] NVARCHAR(MAX) NULL,
        [ninetydaysago] NVARCHAR(MAX) NULL,
        [sevendaysago] NVARCHAR(MAX) NULL,
        [tenminutesago] NVARCHAR(MAX) NULL,
        [fifteendaysago] NVARCHAR(MAX) NULL,
        [threesixtyfivedaysago] NVARCHAR(MAX) NULL,
        [inquiryonfilecurrentaddressconflict] NVARCHAR(MAX) NULL,
        [totalnumberoffraudindicators] NVARCHAR(MAX) NULL,
        [telephonenumberinconsistentwithaddress] NVARCHAR(MAX) NULL,
        [inquiryageyoungerthanssnissuedate] NVARCHAR(MAX) NULL,
        [onfileaddresscautious] NVARCHAR(MAX) NULL,
        [inquiryaddressnonresidential] NVARCHAR(MAX) NULL,
        [onfileaddresshighrisk] NVARCHAR(MAX) NULL,
        [ssnreportedmorefrequentlyforanother] NVARCHAR(MAX) NULL,
        [currentaddressreportedbytradeopenlt90days] NVARCHAR(MAX) NULL,
        [inputssninvalid] NVARCHAR(MAX) NULL,
        [inputssnissuedatecannotbeverified] NVARCHAR(MAX) NULL,
        [inquiryaddresscautious] NVARCHAR(MAX) NULL,
        [morethan3inquiriesinthelast30days] NVARCHAR(MAX) NULL,
        [onfileaddressnonresidential] NVARCHAR(MAX) NULL,
        [creditestablishedpriortossnissuedate] NVARCHAR(MAX) NULL,
        [driverlicenseformatinvalid] NVARCHAR(MAX) NULL,
        [inputssnrecordedasdeceased] NVARCHAR(MAX) NULL,
        [inquiryaddresshighrisk] NVARCHAR(MAX) NULL,
        [inquirycurrentaddressnotonfile] NVARCHAR(MAX) NULL,
        [bestonfilessnissuedatecannotbeverified] NVARCHAR(MAX) NULL,
        [highprobabilityssnbelongstoanother] NVARCHAR(MAX) NULL,
        [maxnumberofssnswithanybankaccount] NVARCHAR(MAX) NULL,
        [bestonfilessnrecordedasdeceased] NVARCHAR(MAX) NULL,
        [currentaddressreportedbynewtradeonly] NVARCHAR(MAX) NULL,
        [creditestablishedbeforeage18] NVARCHAR(MAX) NULL,
        [telephonenumberinconsistentwithstate] NVARCHAR(MAX) NULL,
        [driverlicenseinconsistentwithonfile] NVARCHAR(MAX) NULL,
        [workphonepreviouslylistedascellphone] NVARCHAR(MAX) NULL,
        [workphonepreviouslylistedashomephone] NVARCHAR(MAX) NULL,
        [ssnnamematch] NVARCHAR(MAX) NULL,
        [nameaddressmatch] NVARCHAR(MAX) NULL,
        [phonematchtype] NVARCHAR(MAX) NULL,
        [ssnnamereasoncodedescription] NVARCHAR(MAX) NULL,
        [phonematchresult] NVARCHAR(MAX) NULL,
        [nameaddressreasoncodedescription] NVARCHAR(MAX) NULL,
        [phonematchtypedescription] NVARCHAR(MAX) NULL,
        [overallmatchresult] NVARCHAR(MAX) NULL,
        [phonetype] NVARCHAR(MAX) NULL,
        [ssndobreasoncode] NVARCHAR(MAX) NULL,
        [ssnnamereasoncode] NVARCHAR(MAX) NULL,
        [nameaddressreasoncode] NVARCHAR(MAX) NULL,
        [ssndobmatch] NVARCHAR(MAX) NULL,
        [overallmatchreasoncode] NVARCHAR(MAX) NULL,
        [clearfraudscore] NVARCHAR(MAX) NULL,
        [underwritingid] NVARCHAR(MAX) NULL
    );

    -- Load clarity_underwriting_variables.csv in the original CSV column order.
    SET @sql = N'BULK INSERT dbo.stg_clarity
        FROM ''' + REPLACE(@DataDirectory + N'clarity_underwriting_variables.csv', N'''', N'''''') + N'''
        WITH (
            FORMAT = ''CSV'',
            FIRSTROW = 2,
            FIELDTERMINATOR = '','',
            FIELDQUOTE = ''"'',
            ROWTERMINATOR = ''0x0a'',
            CODEPAGE = ''65001'',
            KEEPNULLS,
            TABLOCK
        );';
    EXEC sys.sp_executesql @sql;


    -- Match the staging convention of the original SSMS import:
    -- empty CSV fields become SQL NULL, but literal NA and None stay unchanged.
    DECLARE @table SYSNAME, @set NVARCHAR(MAX), @predicate NVARCHAR(MAX);
    DECLARE staging_cursor CURSOR LOCAL FAST_FORWARD FOR
        SELECT name FROM sys.tables
        WHERE schema_id = SCHEMA_ID(N'dbo')
          AND name IN (N'stg_loan', N'stg_payment', N'stg_clarity');

    OPEN staging_cursor;
    FETCH NEXT FROM staging_cursor INTO @table;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SELECT
            @set = STRING_AGG(
                CONVERT(NVARCHAR(MAX), QUOTENAME(name) + N' = CASE WHEN DATALENGTH('
                    + QUOTENAME(name) + N') = 0 THEN NULL ELSE ' + QUOTENAME(name) + N' END'), N', '),
            @predicate = STRING_AGG(
                CONVERT(NVARCHAR(MAX), N'DATALENGTH(' + QUOTENAME(name) + N') = 0'), N' OR ')
        FROM sys.columns
        WHERE object_id = OBJECT_ID(N'dbo.' + QUOTENAME(@table));

        SET @sql = N'UPDATE dbo.' + QUOTENAME(@table)
            + N' SET ' + @set + N' WHERE ' + @predicate + N';';
        EXEC sys.sp_executesql @sql;
        FETCH NEXT FROM staging_cursor INTO @table;
    END;
    CLOSE staging_cursor;
    DEALLOCATE staging_cursor;

    -- Reconcile against the supplied source snapshot before committing.
    SELECT @loan_rows = COUNT_BIG(*) FROM dbo.stg_loan;
    SELECT @payment_rows = COUNT_BIG(*) FROM dbo.stg_payment;
    SELECT @clarity_rows = COUNT_BIG(*) FROM dbo.stg_clarity;

    IF @loan_rows <> 577682 OR @payment_rows <> 689364 OR @clarity_rows <> 49752
        THROW 50002, 'Unexpected staging row counts. Check the CSV files and import settings.', 1;

    -- Catch common parsing and missing-value discrepancies.
    IF (SELECT COUNT(*) FROM dbo.stg_loan WHERE loanId IS NULL) <> 256
       OR (SELECT COUNT(*) FROM dbo.stg_loan WHERE originatedDate IS NULL) <> 531638
       OR (SELECT COUNT(*) FROM dbo.stg_loan WHERE clarityFraudId IS NULL) <> 219989
       OR (SELECT COUNT(*) FROM dbo.stg_loan WHERE apr = N'NA') <> 3922
       OR (SELECT COUNT(*) FROM dbo.stg_loan WHERE loanAmount = N'NA') <> 2250
       OR (SELECT COUNT(*) FROM dbo.stg_loan WHERE nPaidOff = N'NA') <> 24
       OR (SELECT COUNT(*) FROM dbo.stg_payment WHERE paymentStatus = N'None') <> 164057
       OR (SELECT COUNT(*) FROM dbo.stg_payment WHERE paymentReturnCode IS NULL) <> 657831
       OR (SELECT COUNT(*) FROM dbo.stg_clarity WHERE clearfraudscore IS NULL) <> 137
        THROW 50003, 'Staging validation failed. Check the CSV field mapping and missing values.', 1;

    IF EXISTS (SELECT 1 FROM dbo.stg_loan WHERE hasCF NOT IN (N'0', N'1') OR hasCF IS NULL)
       OR EXISTS (SELECT 1 FROM dbo.stg_clarity
                  WHERE underwritingid IS NULL OR LEN(underwritingid) <> 24
                     OR RIGHT(underwritingid, 1) = NCHAR(13))
       OR EXISTS (SELECT 1 FROM dbo.stg_payment WHERE RIGHT(paymentReturnCode, 1) = NCHAR(13))
        THROW 50004, 'Unexpected last-column values. Check the CSV line endings.', 1;

    COMMIT TRANSACTION;

    SELECT N'stg_loan' AS table_name, @loan_rows AS total_rows
    UNION ALL SELECT N'stg_payment', @payment_rows
    UNION ALL SELECT N'stg_clarity', @clarity_rows;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
