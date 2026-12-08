/* =====================================================================
   Insurance Claims Data Analysis & Visualization Using SQL and Excel
   File   : healthcare_claims_analysis.sql
   Engine : MySQL 8.0  (tested on MySQL 8.0.46)
   Data   : dataset/healthcare_claims.csv  (5,000 SYNTHETIC claims, 2025)

   Contents
     PART 0  Database, tables, import, data checks
     PART A  Basic SQL          (SELECT, WHERE, ORDER BY, DISTINCT,
                                 COUNT/SUM/AVG/MIN/MAX, GROUP BY, HAVING)
     PART B  Intermediate SQL   (CASE WHEN, JOINs, subqueries, CTEs,
                                 date functions, NULL handling)
     PART C  Window functions   (RANK, ROW_NUMBER, LAG, PARTITION BY)

   Definitions used everywhere (Excel uses the same ones):
     Approval Rate  = Approved claims / ALL claims (incl. pending) * 100
     Rejection Rate = Rejected claims / ALL claims (incl. pending) * 100
     Processing-time figures only use decided claims, because pending
     claims have Processing_Days = NULL and AVG() ignores NULLs.
   ===================================================================== */


/* =====================================================================
   PART 0 - SETUP
   ===================================================================== */

-- 0.1 Create the database and switch to it
CREATE DATABASE IF NOT EXISTS insurance_claims_db;
USE insurance_claims_db;

-- Drop in child -> parent order so the script can be re-run safely
DROP TABLE IF EXISTS claims;
DROP TABLE IF EXISTS departments;
DROP TABLE IF EXISTS insurance_types;

-- 0.2 Lookup table: departments
-- Adds a category that is NOT in the CSV, so joining to it lets us
-- compare groups of departments (Surgical vs Medical).
-- The grouping is a simplification made for this project.
CREATE TABLE departments (
    Department          VARCHAR(30) PRIMARY KEY,
    Department_Category VARCHAR(20) NOT NULL
);

INSERT INTO departments (Department, Department_Category) VALUES
    ('Orthopedics',      'Surgical'),
    ('Gynecology',       'Surgical'),
    ('ENT',              'Surgical'),
    ('General Medicine', 'Medical'),
    ('Pediatrics',       'Medical'),
    ('Cardiology',       'Medical'),
    ('Neurology',        'Medical'),
    ('Oncology',         'Medical');

-- 0.3 Lookup table: insurance types
-- Adds the sector (Private / Government) of each insurance type.
CREATE TABLE insurance_types (
    Insurance_Type VARCHAR(30) PRIMARY KEY,
    Sector         VARCHAR(20) NOT NULL
);

INSERT INTO insurance_types (Insurance_Type, Sector) VALUES
    ('Individual',        'Private'),
    ('Family Floater',    'Private'),
    ('Group (Employer)',  'Private'),
    ('Government Scheme', 'Government');

-- 0.4 Main table: one row per claim
-- CHECK constraints reject invalid rows at import time.
-- FOREIGN KEYs make sure every department / insurance type exists in the
-- lookup tables.
CREATE TABLE claims (
    Claim_ID         VARCHAR(12)   PRIMARY KEY,
    Patient_ID       VARCHAR(12)   NOT NULL,
    Department       VARCHAR(30)   NOT NULL,
    Claim_Amount     DECIMAL(12,2) NOT NULL,
    Approved_Amount  DECIMAL(12,2) NULL,        -- NULL = pending
    Claim_Status     VARCHAR(10)   NOT NULL,
    Submission_Date  DATE          NOT NULL,
    Processing_Date  DATE          NULL,        -- NULL = pending
    Insurance_Type   VARCHAR(30)   NOT NULL,
    Rejection_Reason VARCHAR(60)   NULL,        -- only for rejected claims
    Processing_Days  INT           NULL,        -- NULL = pending
    CONSTRAINT chk_amount_positive  CHECK (Claim_Amount > 0),
    CONSTRAINT chk_approved_le_claim CHECK (Approved_Amount IS NULL OR Approved_Amount <= Claim_Amount),
    CONSTRAINT chk_status CHECK (Claim_Status IN ('Approved', 'Rejected', 'Pending')),
    CONSTRAINT fk_department FOREIGN KEY (Department)     REFERENCES departments (Department),
    CONSTRAINT fk_insurance  FOREIGN KEY (Insurance_Type) REFERENCES insurance_types (Insurance_Type)
);

/* 0.5 IMPORT THE CSV
   ------------------------------------------------------------------
   Why LOAD DATA and not the Workbench "Table Data Import Wizard"?
   The CSV uses empty cells for pending claims. LOAD DATA lets us turn
   those empty strings into real NULLs with NULLIF(). It is also much
   faster for 5,000 rows.

   Option 1 (easiest on Windows) - server-side file:
     1. Run:  SHOW VARIABLES LIKE 'secure_file_priv';
        It usually shows C:\ProgramData\MySQL\MySQL Server 8.0\Uploads\
     2. Copy healthcare_claims.csv into that folder.
     3. In the statement below, remove the word LOCAL and use that path
        with forward slashes, e.g.
        'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/healthcare_claims.csv'

   Option 2 - client-side file (LOAD DATA LOCAL, as written below):
     1. Run once as admin:  SET GLOBAL local_infile = 1;
     2. In MySQL Workbench: Edit connection -> Advanced -> Others:
        add the line  OPT_LOCAL_INFILE=1  and reconnect.
     3. Change the path below to where your CSV is saved.

   Do NOT open and re-save the CSV in Excel before importing. Excel can
   change the date format and line endings.
   ------------------------------------------------------------------ */
LOAD DATA LOCAL INFILE 'C:/path/to/Insurance-Claims-Analysis/dataset/healthcare_claims.csv'
INTO TABLE claims
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(Claim_ID, Patient_ID, Department, Claim_Amount, @approved, Claim_Status,
 Submission_Date, @proc_date, Insurance_Type, @reason, @days)
SET Approved_Amount  = NULLIF(@approved, ''),
    Processing_Date  = NULLIF(@proc_date, ''),
    Rejection_Reason = NULLIF(@reason, ''),
    Processing_Days  = NULLIF(TRIM(TRAILING '\r' FROM @days), '');   -- TRIM handles Windows line endings


/* ---------------------------------------------------------------------
   0.6 DATA QUALITY CHECKS - run these right after the import
   --------------------------------------------------------------------- */

-- 0.6.1 Row count
-- Question : Did all rows load?
-- Concepts : COUNT(*) counts every row.
-- Meaning  : Should return 5000. Anything else means the import failed.
-- Result   : 5000
SELECT COUNT(*) AS total_rows FROM claims;

-- 0.6.2 NULL check per column
-- Question : Where are the missing values, and are they expected?
-- Concepts : SUM(condition) - in MySQL a true condition counts as 1, so
--            SUM(col IS NULL) counts the NULLs in a column.
-- Meaning  : Only Approved_Amount, Processing_Date and Processing_Days
--            should have NULLs (= pending claims), and Rejection_Reason
--            (= approved + pending claims). All other columns must be 0.
-- Result   : 252 / 252 / 252 NULLs (pending) and 3,946 NULL reasons; others 0
SELECT
    SUM(Patient_ID       IS NULL) AS null_patient,
    SUM(Department       IS NULL) AS null_department,
    SUM(Claim_Amount     IS NULL) AS null_claim_amount,
    SUM(Approved_Amount  IS NULL) AS null_approved_amount,
    SUM(Submission_Date  IS NULL) AS null_submission_date,
    SUM(Processing_Date  IS NULL) AS null_processing_date,
    SUM(Processing_Days  IS NULL) AS null_processing_days,
    SUM(Rejection_Reason IS NULL) AS null_rejection_reason
FROM claims;

-- 0.6.3 Invalid / contradictory records
-- Question : Do any rows break the data rules?
-- Concepts : WHERE with OR to combine several "bad row" conditions;
--            DATEDIFF(later, earlier) returns the number of days between.
-- Meaning  : Should return 0 rows.
-- Result   : Empty set (0 rows)
SELECT Claim_ID, Claim_Status, Approved_Amount, Rejection_Reason, Processing_Days
FROM claims
WHERE (Claim_Status = 'Rejected' AND (Rejection_Reason IS NULL OR Approved_Amount <> 0))
   OR (Claim_Status = 'Approved' AND (Rejection_Reason IS NOT NULL OR Approved_Amount <= 0))
   OR (Claim_Status = 'Pending'  AND (Processing_Date IS NOT NULL OR Approved_Amount IS NOT NULL))
   OR (Processing_Days <> DATEDIFF(Processing_Date, Submission_Date))
   OR (Processing_Date > '2025-12-31');

-- 0.6.4 Duplicate Claim IDs
-- Question : Is every Claim_ID unique?
-- Concepts : GROUP BY + HAVING COUNT(*) > 1 finds repeated values.
-- Meaning  : 0 rows (the PRIMARY KEY also guarantees this).
-- Result   : Empty set
SELECT Claim_ID, COUNT(*) AS times_found
FROM claims
GROUP BY Claim_ID
HAVING COUNT(*) > 1;


/* =====================================================================
   PART A - BASIC SQL
   ===================================================================== */

-- A1. Overall summary
-- Question : How many claims were submitted, and how much money was claimed?
-- Concepts : Aggregate functions COUNT, SUM, AVG, MIN, MAX on the whole
--            table (no GROUP BY = one summary row). ROUND for readability.
-- Meaning  : Size of the dataset and the typical / smallest / largest claim.
-- Result   : 5,000 claims, Rs 37,87,36,890 claimed, average Rs 75,747.38,
--            min Rs 3,440, max Rs 7,87,890
SELECT
    COUNT(*)                  AS total_claims,
    SUM(Claim_Amount)         AS total_claim_amount,
    ROUND(AVG(Claim_Amount), 2) AS avg_claim_amount,
    MIN(Claim_Amount)         AS min_claim_amount,
    MAX(Claim_Amount)         AS max_claim_amount
FROM claims;

-- A2. Claims by status
-- Question : How many claims were approved, rejected or pending, and what %?
-- Concepts : GROUP BY creates one row per status. The subquery
--            (SELECT COUNT(*) FROM claims) gives the grand total so we can
--            turn counts into percentages.
-- Meaning  : The overall outcome mix. These % are the dashboard KPIs.
-- Result   : Approved 3,694 (73.88%), Rejected 1,054 (21.08%), Pending 252 (5.04%)
SELECT
    Claim_Status,
    COUNT(*) AS claims,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM claims), 2) AS pct_of_all_claims
FROM claims
GROUP BY Claim_Status
ORDER BY claims DESC;

-- A3. List of departments
-- Question : Which departments appear in the data?
-- Concepts : DISTINCT removes duplicate values.
-- Meaning  : 8 departments.
-- Result   : 8 rows
SELECT DISTINCT Department
FROM claims
ORDER BY Department;

-- A4. Department-wise claim distribution
-- Question : Which departments have the most claims and the highest amounts?
-- Concepts : GROUP BY Department + several aggregates; ORDER BY ... DESC
--            puts the biggest department first.
-- Meaning  : Volume and money do not rank the same way - some departments
--            have fewer but much larger claims.
-- Result   : General Medicine has the most claims (993) but Oncology has the
--            highest average (Rs 1,88,772) and Cardiology the highest total.
SELECT
    Department,
    COUNT(*)                    AS claims,
    SUM(Claim_Amount)           AS total_claim_amount,
    ROUND(AVG(Claim_Amount), 2) AS avg_claim_amount
FROM claims
GROUP BY Department
ORDER BY claims DESC;

-- A5. Insurance-type-wise claim distribution
-- Question : How are claims spread across insurance types?
-- Concepts : Same GROUP BY pattern on a different column.
-- Meaning  : Share of each insurance type in the claims.
-- Result   : Individual 30.58%, Group 26.74%, Family Floater 25.00%,
--            Government Scheme 17.68%; average amounts are similar.
SELECT
    Insurance_Type,
    COUNT(*)                    AS claims,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM claims), 2) AS pct_of_claims,
    ROUND(AVG(Claim_Amount), 2) AS avg_claim_amount
FROM claims
GROUP BY Insurance_Type
ORDER BY claims DESC;

-- A6. Largest rejected claims
-- Question : Which high-value claims (over Rs 2,00,000) were rejected?
-- Concepts : WHERE filters rows BEFORE grouping; AND combines conditions;
--            ORDER BY + LIMIT returns the top 10.
-- Meaning  : Big rejected claims are the ones most worth reviewing.
-- Result   : Largest is CLM103452 (Oncology, Rs 7,30,500, Duplicate Claim)
SELECT Claim_ID, Department, Insurance_Type, Claim_Amount, Rejection_Reason
FROM claims
WHERE Claim_Status = 'Rejected'
  AND Claim_Amount > 200000
ORDER BY Claim_Amount DESC
LIMIT 10;

-- A7. Departments with high average claim amounts
-- Question : Which departments have an average claim above Rs 50,000?
-- Concepts : HAVING filters GROUPS after aggregation. (WHERE cannot use
--            AVG() because WHERE runs before grouping.)
-- Meaning  : The "expensive" departments.
-- Result   : Oncology, Cardiology, Neurology, Orthopedics, Gynecology
SELECT
    Department,
    COUNT(*)                    AS claims,
    ROUND(AVG(Claim_Amount), 2) AS avg_claim_amount
FROM claims
GROUP BY Department
HAVING AVG(Claim_Amount) > 50000
ORDER BY avg_claim_amount DESC;

-- A8. Patients with many claims
-- Question : How many different patients are there, and who filed 5+ claims?
-- Concepts : COUNT(DISTINCT col) counts unique values; HAVING on COUNT(*).
-- Meaning  : Many patients have repeat claims; a few have 5 or more.
-- Result   : 2,590 unique patients; 49 patients have 5 or more claims (max 7)
SELECT COUNT(DISTINCT Patient_ID) AS unique_patients FROM claims;

SELECT Patient_ID, COUNT(*) AS claims, SUM(Claim_Amount) AS total_claimed
FROM claims
GROUP BY Patient_ID
HAVING COUNT(*) >= 5
ORDER BY claims DESC, total_claimed DESC;


/* =====================================================================
   PART B - INTERMEDIATE SQL
   ===================================================================== */

-- B1. Approval and rejection rate by department
-- Question : Which departments have the highest rejection rates?
-- Concepts : CASE WHEN inside SUM() = "conditional counting": each row adds
--            1 if the condition is true, else 0. Dividing by COUNT(*) gives a
--            rate per department.
-- Meaning  : Compares departments fairly even though they have different
--            numbers of claims.
-- Result   : Highest rejection: Neurology 25.67%, Oncology 25.31%.
--            Lowest: Pediatrics 16.46%.
SELECT
    Department,
    COUNT(*) AS total_claims,
    SUM(CASE WHEN Claim_Status = 'Approved' THEN 1 ELSE 0 END) AS approved,
    SUM(CASE WHEN Claim_Status = 'Rejected' THEN 1 ELSE 0 END) AS rejected,
    SUM(CASE WHEN Claim_Status = 'Pending'  THEN 1 ELSE 0 END) AS pending,
    ROUND(SUM(CASE WHEN Claim_Status = 'Approved' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) AS approval_rate_pct,
    ROUND(SUM(CASE WHEN Claim_Status = 'Rejected' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) AS rejection_rate_pct
FROM claims
GROUP BY Department
ORDER BY rejection_rate_pct DESC;

-- B2. Rejection rate by department category (INNER JOIN)
-- Question : Do surgical departments get rejected more or less than medical ones?
-- Concepts : INNER JOIN adds the Department_Category column from the lookup
--            table. INNER JOIN keeps only rows that match in BOTH tables
--            (here every claim matches, thanks to the foreign key).
-- Meaning  : A comparison the claims table alone cannot answer.
-- Result   : Medical 20.80% vs Surgical 21.58% - almost no difference.
SELECT
    d.Department_Category,
    COUNT(*) AS total_claims,
    ROUND(SUM(CASE WHEN c.Claim_Status = 'Rejected' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) AS rejection_rate_pct,
    ROUND(AVG(c.Processing_Days), 2) AS avg_processing_days
FROM claims AS c
INNER JOIN departments AS d
        ON c.Department = d.Department
GROUP BY d.Department_Category;

-- B3. Approval rate: private vs government insurance (INNER JOIN)
-- Question : Are government-scheme claims approved at a different rate?
-- Concepts : INNER JOIN to the insurance_types lookup table, then GROUP BY
--            two columns (sector and type).
-- Meaning  : Shows differences between sectors and between types.
-- Result   : Group (Employer) highest approval (77.34%); Government Scheme
--            lowest (70.59%) and slowest (19.98 days).
SELECT
    i.Sector,
    c.Insurance_Type,
    COUNT(*) AS total_claims,
    ROUND(SUM(CASE WHEN c.Claim_Status = 'Approved' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) AS approval_rate_pct,
    ROUND(AVG(c.Processing_Days), 2) AS avg_processing_days
FROM claims AS c
INNER JOIN insurance_types AS i
        ON c.Insurance_Type = i.Insurance_Type
GROUP BY i.Sector, c.Insurance_Type
ORDER BY i.Sector, approval_rate_pct DESC;

-- B4. Monthly claim trend
-- Question : How do claim submissions change from month to month?
-- Concepts : Date functions. DATE_FORMAT(date, '%Y-%m') turns a date into
--            '2025-01' so we can group by month; MONTHNAME() gives the name.
-- Meaning  : Seasonal pattern in submissions (busier months stand out).
-- Result   : Lowest May (368), peak August (521); Jul-Sep is the busiest period.
SELECT
    DATE_FORMAT(Submission_Date, '%Y-%m') AS submission_month,
    MONTHNAME(MIN(Submission_Date))       AS month_name,
    COUNT(*)                              AS claims_submitted,
    SUM(Claim_Amount)                     AS total_claim_amount
FROM claims
GROUP BY DATE_FORMAT(Submission_Date, '%Y-%m')
ORDER BY submission_month;

-- B5. Rejection reason analysis (subquery)
-- Question : What are the most common reasons for rejection?
-- Concepts : WHERE keeps only rejected claims; a scalar subquery returns the
--            number of rejected claims so each reason can be shown as a % of
--            all rejections.
-- Meaning  : The top reasons point to where rejections could be prevented.
-- Result   : Incomplete Documentation 300 (28.46%) is the top reason,
--            then Treatment Not Covered 218 (20.68%).
SELECT
    Rejection_Reason,
    COUNT(*) AS rejected_claims,
    ROUND(COUNT(*) * 100.0 /
          (SELECT COUNT(*) FROM claims WHERE Claim_Status = 'Rejected'), 2) AS pct_of_rejections,
    SUM(Claim_Amount) AS amount_rejected
FROM claims
WHERE Claim_Status = 'Rejected'
GROUP BY Rejection_Reason
ORDER BY rejected_claims DESC;

-- B6. Average processing time by department
-- Question : Which departments take longest to process claims?
-- Concepts : AVG() automatically ignores NULLs, so pending claims (NULL
--            Processing_Days) are left out. COUNT(Processing_Days) counts
--            only non-NULL values - compare it with COUNT(*).
-- Meaning  : The slowest departments; MAX shows extreme cases (outliers).
-- Result   : Oncology 25.37 days, Neurology 24.54 ... Pediatrics 12.35 days.
SELECT
    Department,
    COUNT(*)                        AS all_claims,
    COUNT(Processing_Days)          AS decided_claims,
    ROUND(AVG(Processing_Days), 2)  AS avg_processing_days,
    MIN(Processing_Days)            AS min_days,
    MAX(Processing_Days)            AS max_days
FROM claims
GROUP BY Department
ORDER BY avg_processing_days DESC;

-- B7. Pending claim analysis (date functions)
-- Question : How many claims are still pending and how long have they waited?
-- Concepts : DATEDIFF('2025-12-31', Submission_Date) = days waited as of the
--            snapshot date; WHERE filters to pending claims.
-- Meaning  : Pending claims are mostly recent submissions; the oldest ones have
--            waited the longest and would need follow-up.
-- Result   : 252 pending claims (Rs 2.46 crore). Most are from Dec, but the
--            oldest has waited 119 days (Oncology).
SELECT
    Department,
    COUNT(*) AS pending_claims,
    SUM(Claim_Amount) AS pending_amount,
    ROUND(AVG(DATEDIFF('2025-12-31', Submission_Date)), 1) AS avg_days_waiting,
    MAX(DATEDIFF('2025-12-31', Submission_Date))           AS max_days_waiting
FROM claims
WHERE Claim_Status = 'Pending'
GROUP BY Department
ORDER BY pending_claims DESC;

-- B8. Claimed vs approved amount
-- Question : For approved claims, how much of the requested money was paid?
-- Concepts : Filtering with WHERE, SUM of two columns, and a calculated
--            column (approved / claimed * 100).
-- Meaning  : Payout % below 100 means partial approvals (deductions).
-- Result   : Every department is paid about 92-93% of what approved claims asked for.
SELECT
    Department,
    COUNT(*)              AS approved_claims,
    SUM(Claim_Amount)     AS total_claimed,
    SUM(Approved_Amount)  AS total_approved,
    SUM(Claim_Amount) - SUM(Approved_Amount) AS total_deducted,
    ROUND(SUM(Approved_Amount) * 100.0 / SUM(Claim_Amount), 2) AS payout_pct
FROM claims
WHERE Claim_Status = 'Approved'
GROUP BY Department
ORDER BY payout_pct;

-- B8b. Same comparison for the whole dataset (used in the Excel chart)
-- Concepts : COALESCE(x, 0) replaces NULL with 0 (pending claims have
--            no approved amount yet).
-- Meaning  : Total claimed vs total approved across all 5,000 claims.
-- Result   : Rs 37,87,36,890 claimed vs Rs 24,75,77,013 approved (65.37%)
SELECT
    SUM(Claim_Amount)                 AS total_claimed_all,
    SUM(COALESCE(Approved_Amount, 0)) AS total_approved_all,
    ROUND(SUM(COALESCE(Approved_Amount, 0)) * 100.0 / SUM(Claim_Amount), 2) AS approved_pct_of_claimed
FROM claims;

-- B9. NULL handling - labelling missing values
-- Question : How many claims have no rejection reason, and why?
-- Concepts : COALESCE() returns the first non-NULL value, so NULL reasons
--            get a readable label. GROUP BY puts NULLs in their own group.
-- Meaning  : Approved and pending claims correctly have no reason.
-- Result   : 3,694 approved + 252 pending have no reason; 6 reasons for rejected.
SELECT
    Claim_Status,
    COALESCE(Rejection_Reason, 'No reason (not rejected)') AS reason_label,
    COUNT(*) AS claims
FROM claims
GROUP BY Claim_Status, reason_label
ORDER BY Claim_Status, claims DESC;

-- B10. Departments slower than average (CTE)
-- Question : Which departments are slower than the overall average?
-- Concepts : A CTE (WITH ... AS) is a named temporary result that makes a
--            query easier to read. Here: step 1 = averages per department,
--            step 2 = overall average, step 3 = compare them.
-- Meaning  : The departments above the line are the slow ones.
-- Result   : Overall average 17.04 days. Slower: Oncology (+8.32),
--            Neurology (+7.50), Cardiology (+2.58), Orthopedics (+1.68).
WITH dept_avg AS (
    SELECT Department, AVG(Processing_Days) AS avg_days
    FROM claims
    GROUP BY Department
),
overall AS (
    SELECT AVG(Processing_Days) AS overall_avg_days
    FROM claims
)
SELECT
    d.Department,
    ROUND(d.avg_days, 2)                       AS dept_avg_days,
    ROUND(o.overall_avg_days, 2)               AS overall_avg_days,
    ROUND(d.avg_days - o.overall_avg_days, 2)  AS difference_days
FROM dept_avg AS d
CROSS JOIN overall AS o          -- overall has 1 row, so this just attaches it
WHERE d.avg_days > o.overall_avg_days
ORDER BY difference_days DESC;

-- B11. Duplicate-claim rejections per department (LEFT JOIN)
-- Question : How many "Duplicate Claim" rejections does EVERY department
--            have - including departments with none?
-- Concepts : LEFT JOIN keeps ALL rows from the left table (departments) even
--            when there is no matching claim; unmatched rows get NULLs, and
--            COUNT(c.Claim_ID) counts them as 0.
--            Important: the reason filter is in the ON clause. If it were in
--            WHERE, departments with no match would be removed, and the
--            LEFT JOIN would behave like an INNER JOIN.
-- Meaning  : A complete list of all 8 departments.
-- Result   : All 8 departments listed (General Medicine 21 ... ENT 3).
SELECT
    d.Department,
    COUNT(c.Claim_ID) AS duplicate_claim_rejections
FROM departments AS d
LEFT JOIN claims AS c
       ON c.Department = d.Department
      AND c.Rejection_Reason = 'Duplicate Claim'
GROUP BY d.Department
ORDER BY duplicate_claim_rejections DESC;

-- B12. Claims above their department's average amount (correlated subquery)
-- Question : How many claims in each department are larger than that
--            department's own average?
-- Concepts : A correlated subquery runs once per outer row and refers to the
--            outer row (c2.Department = c.Department).
-- Meaning  : Usually well under half, because a few very large claims pull
--            the average up (right-skewed amounts).
--            the average up (right-skewed amounts).
-- Result   : e.g. Cardiology 266 of 687, Oncology 153 of 403 - all under half.
SELECT
    c.Department,
    COUNT(*) AS claims_above_dept_avg
FROM claims AS c
WHERE c.Claim_Amount > (SELECT AVG(c2.Claim_Amount)
                        FROM claims AS c2
                        WHERE c2.Department = c.Department)
GROUP BY c.Department
ORDER BY c.Department;


/* =====================================================================
   PART C - BASIC WINDOW FUNCTIONS
   A window function calculates across a set of rows (the "window") but,
   unlike GROUP BY, it does NOT collapse the rows - each row keeps its own
   line and just gets an extra calculated column.
   ===================================================================== */

-- C1. Rank departments by average processing time
-- Question : Rank the departments from slowest to fastest.
-- Concepts : RANK() OVER (ORDER BY ...) numbers rows by the given order.
--            Ties would get the same rank and the next rank is skipped.
--            The window runs on the grouped result, after GROUP BY.
-- Meaning  : Rank 1 = slowest department.
-- Result   : 1 Oncology, 2 Neurology, 3 Cardiology ... 8 Pediatrics
SELECT
    Department,
    ROUND(AVG(Processing_Days), 2) AS avg_processing_days,
    RANK() OVER (ORDER BY AVG(Processing_Days) DESC) AS slowness_rank
FROM claims
GROUP BY Department;

-- C2. Compare monthly claim volumes
-- Question : Which months were busiest, and how did each month change
--            compared with the month before?
-- Concepts : A CTE builds the monthly counts. RANK() ranks months by volume.
--            LAG(x) returns the value from the previous row in the window
--            order, so x - LAG(x) = change from last month.
--            (January has no previous month, so LAG returns NULL.)
-- Meaning  : Shows the peak months and the month-to-month ups and downs.
-- Result   : August is rank 1 (521, +80 vs July); September drops by 65.
WITH monthly AS (
    SELECT
        DATE_FORMAT(Submission_Date, '%Y-%m') AS submission_month,
        COUNT(*) AS claims_submitted
    FROM claims
    GROUP BY DATE_FORMAT(Submission_Date, '%Y-%m')
)
SELECT
    submission_month,
    claims_submitted,
    RANK() OVER (ORDER BY claims_submitted DESC)          AS volume_rank,
    LAG(claims_submitted) OVER (ORDER BY submission_month) AS previous_month,
    claims_submitted - LAG(claims_submitted) OVER (ORDER BY submission_month) AS change_vs_previous
FROM monthly
ORDER BY submission_month;

-- C3. Most common rejection reason in each department
-- Question : What is the No.1 rejection reason within each department?
-- Concepts : PARTITION BY Department restarts the numbering for every
--            department. ROW_NUMBER() gives 1, 2, 3 ... inside each
--            partition; we keep row 1 (the most frequent reason).
-- Meaning  : Shows whether every department has the same main problem.
-- Result   : Incomplete Documentation is No.1 in 7 of 8 departments;
--            Neurology's top reason is Treatment Not Covered.
--            Note: Cardiology is a tie (Incomplete Documentation 38 and
--            Pre-existing Condition Exclusion 38); ROW_NUMBER picks one, the
--            alphabetical tie-break in ORDER BY decides which. RANK() would
--            show both as rank 1.
WITH reason_counts AS (
    SELECT
        Department,
        Rejection_Reason,
        COUNT(*) AS rejected_claims
    FROM claims
    WHERE Claim_Status = 'Rejected'
    GROUP BY Department, Rejection_Reason
),
ranked AS (
    SELECT
        Department,
        Rejection_Reason,
        rejected_claims,
        ROW_NUMBER() OVER (PARTITION BY Department
                           ORDER BY rejected_claims DESC, Rejection_Reason) AS rn
    FROM reason_counts
)
SELECT Department, Rejection_Reason AS top_reason, rejected_claims
FROM ranked
WHERE rn = 1
ORDER BY rejected_claims DESC;

-- C4. Three slowest claims in each department
-- Question : Which individual claims took longest in each department?
-- Concepts : ROW_NUMBER() with PARTITION BY + filtering rn <= 3 = "top N per
--            group". WHERE ... IS NOT NULL removes pending claims first.
-- Meaning  : These are the processing-time outliers that the statistics
--            section flags with the IQR method.
-- Result   : 24 rows; the longest is CLM101751 (General Medicine, 149 days).
WITH ranked_claims AS (
    SELECT
        Claim_ID,
        Department,
        Claim_Amount,
        Processing_Days,
        ROW_NUMBER() OVER (PARTITION BY Department ORDER BY Processing_Days DESC, Claim_ID) AS rn
    FROM claims
    WHERE Processing_Days IS NOT NULL
)
SELECT Department, rn AS position, Claim_ID, Claim_Amount, Processing_Days
FROM ranked_claims
WHERE rn <= 3
ORDER BY Department, rn;

/* ============================ END OF FILE ============================ */
