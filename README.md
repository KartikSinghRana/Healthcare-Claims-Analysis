# Insurance Claims Data Analysis & Visualization Using SQL and Excel

A personal data analytics project in which I analyse 5,000 **synthetic (fictional)** health insurance claims with **MySQL**, build an interactive **Excel dashboard**, and apply **basic statistics** (descriptive stats, correlation, a t-test and IQR outlier detection).

> ⚠️ **The dataset is synthetic.** I generated it with a Python script for learning purposes. It contains no real patients, hospitals or insurance companies, and the findings do not describe any real business.

![Excel dashboard](screenshots/dashboard.png)

---

## Problem statement

Insurance claims go through a process: they are submitted, reviewed, and then approved or rejected. I wanted to practise the kind of questions an analyst would ask about this process:

1. How many claims were submitted?
2. What percentage were approved, rejected or are still pending?
3. Which departments have the most claims?
4. What are the most common rejection reasons?
5. Which departments take the longest to process claims?
6. How do submissions change month to month?
7. Is there a relationship between claim amount and processing time?
8. Are there unusual processing times (outliers)?
9. Do Cardiology and Orthopedics have significantly different average processing times?

## Objectives

- Write clear, commented SQL, from basic aggregation to CTEs and window functions.
- Build an interactive Excel dashboard with Pivot Tables, Pivot Charts and slicers.
- Use Excel formulas for statistics and check that Excel and SQL give the **same numbers**.
- Write up findings honestly: what the data shows, what might explain it, and what can't be concluded.

## Tools used

| Tool | Used for |
|---|---|
| MySQL 8.0 | Database, data checks and all SQL analysis |
| Microsoft Excel | Excel Table, formulas, Pivot Tables, slicers, dashboard, statistics |
| Python (pandas, numpy) | Only to generate the synthetic dataset |
| Git / GitHub | Version control and documentation |

## Project structure

```
Insurance-Claims-Analysis/
├── README.md
├── dataset/
│   ├── healthcare_claims.csv        # 5,000 synthetic claims
│   ├── data_dictionary.md           # columns, rules, how the data was generated
│   └── generate_dataset.py          # script that created the CSV (seed 42)
├── sql/
│   └── healthcare_claims_analysis.sql
├── excel/
│   └── healthcare_claims_dashboard.xlsx
├── reports/
│   ├── statistical_analysis.md
│   └── findings_and_observations.md
└── screenshots/
    └── dashboard.png
```

## Dataset

- **5,000 claims** submitted between 1 Jan and 31 Dec 2025 (snapshot date: 31 Dec 2025).
- **11 columns:** Claim_ID, Patient_ID, Department, Claim_Amount, Approved_Amount, Claim_Status, Submission_Date, Processing_Date, Insurance_Type, Rejection_Reason, Processing_Days.
- **8 departments** and **4 insurance types** (Individual, Family Floater, Group (Employer), Government Scheme). Amounts are in ₹.
- **Pending claims** (not decided by 31 Dec) have blank Approved_Amount, Processing_Date and Processing_Days. These become `NULL` in MySQL and empty cells in Excel, so they are automatically left out of processing-time averages in both tools.
- 16 data-quality checks were run (unique IDs, approved ≤ claimed, rejected claims have reasons, days = date difference, and others). All passed.

See [`dataset/data_dictionary.md`](dataset/data_dictionary.md) for every rule used to generate the data.

## SQL analysis

File: [`sql/healthcare_claims_analysis.sql`](sql/healthcare_claims_analysis.sql). Tested on MySQL 8.0.46. Every query has a comment with the business question, the SQL concepts used, what the result means, and the actual result.

**Schema:** one `claims` table and two small lookup tables, `departments` (adds Surgical / Medical category) and `insurance_types` (adds Private / Government sector). These give the JOINs a real purpose. `CHECK` constraints and foreign keys block invalid rows at import.

| Part | Concepts | Examples |
|---|---|---|
| 0. Setup | CREATE TABLE, constraints, LOAD DATA with `NULLIF()` | Import, NULL check, invalid-record check |
| A. Basic | SELECT, WHERE, ORDER BY, DISTINCT, COUNT/SUM/AVG/MIN/MAX, GROUP BY, HAVING | Totals, status split, department and insurance distribution |
| B. Intermediate | CASE WHEN, INNER/LEFT JOIN, subqueries, CTEs, date functions, COALESCE | Approval/rejection rates, monthly trend, rejection reasons, pending claims, claimed vs approved |
| C. Window functions | RANK, ROW_NUMBER, LAG, PARTITION BY | Rank departments by speed, month-over-month change, top reason per department |

## Excel dashboard

File: [`excel/healthcare_claims_dashboard.xlsx`](excel/healthcare_claims_dashboard.xlsx)

| Sheet | Contents |
|---|---|
| **Raw_Data** | The CSV as an Excel Table (`ClaimsTable`) plus a helper `Submission_Month` column (`=TEXT(date,"yyyy-mm")`) |
| **Data_Analysis** | Summary tables built with COUNTIFS, SUMIFS, AVERAGEIFS, IF, IFERROR, XLOOKUP and INDEX/MATCH, conditional formatting, and a column comparing each key number with the SQL result (all ✔ Match) |
| **Pivot_Tables** | 8 Pivot Tables from one pivot cache that feed the dashboard |
| **Dashboard** | 8 KPI cards, 6 Pivot Charts and 4 slicers |
| **Statistical_Analysis** | Descriptive statistics, CORREL, T.TEST and the IQR outlier analysis |

**KPIs:** Total Claims, Approved, Rejected, Pending, Approval Rate, Rejection Rate, Avg Processing Days, Total Claim Amount. The KPI cards read the KPI pivots with `GETPIVOTDATA`, so they change with the slicers.

**Charts:**
1. Donut: claim status distribution.
2. Bar: rejected claims by department.
3. Column: average processing days by department.
4. Line: monthly claim submissions.
5. Bar: most common rejection reasons.
6. Column: total claimed vs approved amount.

**Slicers:** Department, Insurance Type, Claim Status and Month. Each slicer is connected to all 8 pivots (PivotTable → Report Connections), so one click filters the whole dashboard.

<details>
<summary><b>How to build the dashboard yourself (step by step)</b></summary>

1. **Import the CSV:** Data → From Text/CSV → choose `healthcare_claims.csv` → Load. Check that the dates are recognised as dates.
2. **Make it a Table:** click inside the data → Ctrl+T → "My table has headers". Rename it `ClaimsTable` (Table Design → Table Name).
3. **Helper column:** in the first empty column type `Submission_Month` and `=TEXT([@Submission_Date],"yyyy-mm")`. The Table fills it down automatically.
4. **Create Pivot Tables:** Insert → PivotTable → Table/Range `ClaimsTable` → Existing worksheet `Pivot_Tables`. Repeat for each pivot, choosing the *same* source so they share one cache:
   - KPI: Columns = Claim_Status, Values = Count of Claim_ID
   - KPI 2: Values = Sum of Claim_Amount, Average of Processing_Days
   - Status: Rows = Claim_Status, Values = Count of Claim_ID
   - Rejected by dept: Rows = Department, Values = Count of Rejection_Reason (this counts only non-blank cells, i.e. rejected claims)
   - Days by dept: Rows = Department, Values = Average of Processing_Days (pending blanks are ignored)
   - Monthly: Rows = Submission_Month, Values = Count of Claim_ID
   - Reasons: Rows = Rejection_Reason, Values = Count of Claim_ID, filter out "(blank)"
   - Amounts: Values = Sum of Claim_Amount, Sum of Approved_Amount
5. **Pivot Charts:** click a pivot → PivotTable Analyze → PivotChart → choose the chart type → cut and paste it onto `Dashboard`. Hide field buttons (PivotChart Analyze → Field Buttons → Hide All).
6. **Slicers:** click any pivot → PivotTable Analyze → Insert Slicer → tick Department, Insurance_Type, Claim_Status, Submission_Month. Then for each slicer: right-click → **Report Connections** → tick all pivots.
7. **KPI cards:** in a cell type `=` and click the pivot value. Excel writes a `GETPIVOTDATA` formula. Wrap it in `IFERROR(...,0)` so a filtered-out status shows 0.
8. **Formatting:** turn off gridlines (View → Gridlines), use one font, a small colour palette, and align the charts to the cell grid (hold Alt while dragging).

</details>

## Statistical methods

All statistics were calculated with Excel formulas. Details are in [`reports/statistical_analysis.md`](reports/statistical_analysis.md).

- **Descriptive statistics** (AVERAGE, MEDIAN, MODE, MIN, MAX, STDEV.S, QUARTILE.INC): processing days have mean 17.04, median 14 and SD 12.54. The data is right-skewed.
- **Correlation** (CORREL): claim amount vs processing days, r = 0.275 (weak positive). Inside each department r ≈ 0, so department is a confounding variable.
- **Independent two-sample t-test** (T.TEST, two-tailed, Welch): Cardiology 19.63 days vs Orthopedics 18.73 days, **p = 0.204 > 0.05**, so I fail to reject H0. There is no significant difference.
- **IQR outliers:** Q1 = 10, Q3 = 21, upper limit 37.5 days. **195 claims (4.1%)** are outliers, mostly in Oncology and Neurology. Removing them lowers the mean from 17.04 to 15.27 days, while the median stays at 14.

## Key findings

*(From synthetic data: these show the analysis method, not real-world facts.)*

- **73.9%** of claims were approved, **21.1%** rejected and **5.0%** pending. ₹24.76 crore of ₹37.87 crore claimed was approved (65.4%).
- **Neurology (25.7%) and Oncology (25.3%)** had the highest rejection rates and the longest processing times (about 25 days). **Pediatrics** had the lowest rejection rate (16.5%) and was the fastest (12.4 days).
- **Incomplete Documentation** was the top rejection reason (28.5% of rejections) and No.1 in 7 of 8 departments.
- **Government Scheme** claims had the lowest approval rate (70.6%) and took about 3–4 days longer than private insurance types.
- Submissions peaked in **August (521)** and were lowest in May (368).
- Surgical and medical departments had almost the same rejection rate (21.6% vs 20.8%).

More detail, with possible explanations and what *cannot* be concluded, is in [`reports/findings_and_observations.md`](reports/findings_and_observations.md).

## Limitations

- The data is **synthetic**: the patterns come from rules I wrote, so the project demonstrates methods, not real insights.
- Only **one year** of data, so seasonal patterns can't be confirmed.
- Pending claims are cut off at the snapshot date.
- No information on *why* claims are slow or rejected (staffing, documents, diagnosis).
- Only basic statistics were used: one two-group t-test, no regression or ANOVA.

## How to run the project

**1. (Optional) Re-generate the dataset**
```bash
cd dataset
pip install pandas numpy
python generate_dataset.py      # same file every time (random seed 42)
```

**2. MySQL**
1. Open `sql/healthcare_claims_analysis.sql` in MySQL Workbench.
2. Change the path in the `LOAD DATA` statement to where your CSV is saved. On Windows the easiest way is to copy the CSV into the folder shown by `SHOW VARIABLES LIKE 'secure_file_priv';` and remove the word `LOCAL`. The comments in the file explain both options.
3. Run PART 0 (setup and import), then each query one at a time.
4. The checks in 0.6 should show 5,000 rows and 0 invalid records.

**3. Excel**
- Open `excel/healthcare_claims_dashboard.xlsx` (Excel 2021 / Microsoft 365 recommended for XLOOKUP).
- Go to the **Dashboard** sheet and use the slicers. Clear a slicer with the filter icon in its top-right corner.
- If you change the data in `Raw_Data`: Data → Refresh All.

## What I learned

- The difference between `NULL` and `0`, and how both SQL and Excel skip blanks in averages.
- Why the median is often a better "typical" value than the mean.
- How a third variable can create a correlation.
- How to check one tool's results against another.

---

*Independent student project for learning and portfolio purposes.*
