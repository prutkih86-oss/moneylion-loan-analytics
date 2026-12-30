# MoneyLion | Lending Analytics

![SQL Server](https://img.shields.io/badge/SQL%20Server-CC2927?style=flat-square)
![Power BI](https://img.shields.io/badge/Power%20BI-F2C811?style=flat-square&logo=powerbi&logoColor=black)
![DAX](https://img.shields.io/badge/DAX-414141?style=flat-square)
![Deneb](https://img.shields.io/badge/Deneb-007AFF?style=flat-square)
![Vega](https://img.shields.io/badge/Vega-4C78A8?style=flat-square)
![CSV](https://img.shields.io/badge/CSV-217346?style=flat-square)

**Business question:** Which lead types generate funded applications efficiently, and how do the observed loan outcomes differ between those groups?

This portfolio project uses a lending dataset attributed to MoneyLion to analyse the application funnel, recorded lead acquisition costs, loan status outcomes and cohort-level financial proxies. It is an independent analytical case study, not an official MoneyLion report.

## Executive summary

The analysis follows the lending lifecycle from marketing acquisition to funded loans, observed loan outcomes and cohort-level financial performance.

| Applications | Funded loans | Funding rate | Recorded cost per funded loan |
|---:|---:|---:|---:|
| 577,680 | 38,982 | 6.75% | $116.40 |

### Key findings

- **Acquisition concentration:** BvMandatory generates approximately 82% of applications, but only 3.49% of its applications are funded.
- **Spending efficiency:** BvMandatory and Lead account for 98.5% of recorded lead cost and 72.2% of funded loans. Organic contributes 19.5% of funded loans with just 0.17% of recorded lead cost.
- **Application funnel:** 97.37% of approved applications are funded.
- **Loan outcomes:** 55.0% of funded BvMandatory loans are recorded as being in collection, the highest observed share among the six main lead types.
- **Cohort performance:** Lead applications from July 2016 onward have a net cash proxy of −$4.80M, compared with +$0.07M for the earlier cohort. The portfolio-wide proxy is −$5.50M; this is not profit or verified cash flow.

These findings identify channels and cohorts for further investigation, rather than establishing causal effects or recommending changes to lending or marketing policy.

## Dashboard Preview

Dashboard screenshots will be published in the `screenshots/` directory:

- [Marketing Acquisition](screenshots/marketing_acquisition.png) — preview pending upload.
- [Loan Performance](screenshots/loan_performance.png) — preview pending upload.

## Repository Structure

```text
moneylion-loan-analytics/
├── README.md
├── sql/          # SQL scripts 01–06
├── deneb/        # Vega specifications for both dashboards
└── screenshots/  # Dashboard previews
```

The Power BI project file (.pbix) is available upon request.

## Power BI dashboards

### Marketing Acquisition — From acquisition to funding

Application funnel, funding efficiency, recorded acquisition cost, bubble chart comparing funding rates and costs, and lead-type comparisons.

### Loan Performance — From funding to repayment

Observed loan status outcomes, collection rates, first-payment rejection rates, cohort-level net cash proxy and portfolio reconciliation.

Both pages use custom **Deneb (Vega)** visuals, with consistent navigation, lead-type highlighting and shared visual conventions. Portfolio totals include all ten lead types; the main comparisons show six.

**Project status:** SQL analysis and the two-page Power BI report are complete. Report assets and clean dashboard previews will be added to the repository separately. Automated staging initialization and loading remain outside the current reproducible scope.

## Data

Source: [public dataset mirror](https://github.com/englianhu/mortgage-repayment). The licence and original data definitions have not been confirmed. Raw CSV files are not distributed in this repository.

| Source file | Staging rows |
|---|---:|
| loan.csv | 577,682 |
| payment.csv | 689,364 |
| clarity_underwriting_variables.csv | 49,752 |
| **Total** | **1,316,798** |

The application period is reported as December 2014 to March 2017; the extract date is not documented and payment dates may extend beyond that period.

## Architecture

```text
CSV files
    -> SQL Server staging tables (raw text)
    -> Data quality audit
    -> Typed clean tables
    -> Analytical SQL and Power BI views
    -> Power BI semantic model and DAX measures
    -> Deneb (Vega) dashboard visuals
```

| Script | Purpose | Status |
|---|---|---|
| `01_create_database.sql` | Database initialization | Planned |
| `02_load_staging.sql` | Reproducible staging table creation and CSV loading | Planned |
| `03_data_quality_audit.sql` | Read-only data profiling and quality checks | Complete |
| `04_create_clean_layer.sql` | Typed clean tables, keys, validation | Complete |
| `05_marketing_funnel.sql` | Funnel, recorded lead costs, outcomes and cohort analysis | Complete |
| `06_powerbi_views.sql` | SQL views for the initial Power BI model | Complete |

The original staging tables (`stg_loan`, `stg_payment`, `stg_clarity`) were loaded using the SSMS Import Flat File wizard and `BULK INSERT`. Reproducible initialization and loading scripts are not yet included. The clean-layer script rebuilds its output tables; it is not transactional. Staging data remains unchanged.

## Data quality findings and decisions

The audit covers key integrity, duplicate detection, referential integrity, missing values, business-rule checks and type conversions.

| Finding | Decision |
|---|---|
| 256 applications have no `loanId`; their recorded lead cost is $1,875 | Retain in the acquisition funnel using a surrogate application ID |
| 13,157 repeated loan + installment pairs consist of a regular record and a collection record | Retain both; payment key includes the collection flag |
| No orphan payments were found | Map payments to their application through the source loan ID |
| `NA` in APR (3,922), loan amount (2,250) and paid-off count (24) | Convert to SQL NULL |
| `None` in payment status (164,057) | Preserve as a category because its business meaning is undocumented |
| Some non-funded applications have `originated = True` | Use `isFunded = 1` to define funded loans |
| 104 funded applications have no payment records; 1,074 non-funded applications have payment records | Retain and flag payment-record coverage |
| Two states end in `-TEST` | Flag as likely test records and exclude from analysis |
| Only 36,334 application records (6.29%) match a Clarity report | Retain coverage flags; score results are conditional on the matched subset |
| 137 Clarity scores are missing | Keep NULL; do not impute |

The initial audit was run and reviewed in SSMS. An additional diagnostic for the `None` status was added after that run; its date-based count was not independently revalidated in SSMS. All three clean tables retained their original staging row counts.

## Power BI semantic model

| View | Grain | Rows |
|---|---|---:|
| `vw_loan` | One application | 577,680 |
| `vw_payment` | One payment record per loan, installment and collection flag | 689,364 |

The views have been created and their counts verified in SQL Server. The model design relates `vw_loan[application_id]` (one) to `vw_payment[application_id]` (many), with single-direction filtering from applications to payments. The 256 applications without source loan IDs remain in the model. Both views must be refreshed together after rebuilding the clean layer because surrogate application IDs may be reassigned.

## SQL-validated KPI baseline

These SQL-validated control totals provide the reconciliation baseline for the Power BI report; two test-marked applications are excluded.

| KPI | Value |
|---|---:|
| Applications | 577,680 |
| Approved | 40,036 |
| Funded loans | 38,982 |
| Approval rate | 6.93% |
| Funding rate | 6.75% |
| Approved-to-funded rate | 97.37% |
| Recorded lead cost | $4,537,336 |
| Recorded cost per funded loan | $116.40 |
| Funded amount | $24,937,863 |
| Checked payment amount (funded loans) | $23,973,402.80 |
| Net cash proxy | -$5,501,796.20 |

## Results by lead type

| Lead type | Applications | Funding rate | Lead cost per funded loan | Funded loans in collection |
|---|---:|---:|---:|---:|
| bvMandatory | 475,000 | 3.49% | $133.45 | 55.0% |
| lead | 72,673 | 15.92% | $195.00 | 38.5% |
| organic | 22,850 | 33.25% | $1.03 | 32.9% |
| prescreen | 4,515 | 28.95% | $0.00* | 43.0% |
| rc_returning | 2,069 | 89.08% | $0.00* | 14.2% |
| california | 479 | 10.23% | $1,262.67 | 30.6% |

*Zero recorded lead cost does not demonstrate cost-free acquisition.*

### Observations

- `bvMandatory` accounts for approximately 82% of applications, but its funding rate is 3.49%.
- `organic` combines a higher funding rate with much lower recorded lead cost per funded loan than `bvMandatory` or `lead`.
- `bvMandatory` has the highest observed collection share among the six largest lead types. Differences in loan age and borrower mix may contribute.
- `rc_returning` has a high funding rate, but returning customers should not be treated as directly comparable to newly acquired leads.
- `california` has a high recorded lead cost per funded loan and only 49 funded loans, so the sample is limited.

## Net cash proxy by application cohort

The proxy is the amount of payments recorded with status `Checked` for funded loans, less funded amount and recorded lead cost for all applications.

| Lead type | Before July 2016 | July 2016 and later |
|---|---:|---:|
| organic | +$1.08M | -$0.12M |
| prescreen | +$0.15M | -$0.18M |
| lead | +$0.07M | -$4.80M |
| bvMandatory | -$0.14M | -$1.58M |
| rc_returning | No records | +$0.05M |

Comparing cohorts reveals why a single aggregate proxy can be misleading. The earlier `lead` cohort is close to zero, while the newer cohort has a much lower observed proxy. Differences in follow-up duration and cohort size, as well as portfolio composition, may contribute.

## Metric definitions and limitations

- **Funding rate:** funded applications divided by all applications in the selected group.
- **Lead cost per funded loan:** recorded lead cost across all applications divided by funded applications. It is not full customer acquisition cost (CAC).
- **Paid-off share:** funded loans with the exact status `Paid Off Loan` divided by funded loans.
- **Collection share:** funded loans with status `Internal Collection` or `External Collection` divided by funded loans. It is not a final default rate.
- **First-payment rejection rate:** rejected first-payment statuses divided by the first-payment statuses `Checked` and `Rejected`.
- **Net cash proxy:** not profit, ROI, or verified cash flow. `Checked` is not confirmed cash receipt; loan amount is assumed to be the disbursed amount, and operating costs are absent.
- The July 2016 cohort boundary is an analytical choice, not a documented maturity date. Older loans are not guaranteed to be closed, and follow-up durations are not standardized.
- `leadType` mixes acquisition sources, customer segments and lending rules. The analysis identifies descriptive associations, not causal effects.
- Clarity coverage is strongly associated with approval and funding; matched records are not representative of all applications.

## Reproduction and publication scope

1. Obtain the source CSV files separately and confirm that your use is permitted.
2. Load the staging tables in SQL Server using the original column names for loan and payment data, and the shortened Clarity column names used in the audit.
3. Execute scripts 03–06 in order against `MoneyLion_Analytics`.
4. In Power BI Desktop, import the two SQL views and use the application ID relationship described above.
5. Reconcile the DAX measures with the SQL-validated baseline before interpreting any visual.
6. Use the corresponding Deneb Vega specifications for the two dashboard pages once the report assets are available in this repository.

The original loading process is documented above; automated staging setup is not included. Report refresh requires access to a compatible SQL Server database. Raw CSV files, credentials and user-level data extracts must not be committed.

## Author

**Ihor Prudkyi** — Data Analyst

Independent portfolio case study. Not affiliated with or endorsed by MoneyLion.
