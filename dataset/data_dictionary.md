# Data Dictionary – `healthcare_claims.csv`

> **This dataset is synthetic.** It was generated with Python (`generate_dataset.py`) for a learning project. It does not contain any real patient, hospital or insurance company data. All IDs are made up.

## Overview

| Item | Value |
|---|---|
| Rows | 5,000 (one row = one insurance claim) |
| Columns | 11 |
| Period | Claims submitted 1 Jan 2025 – 31 Dec 2025 |
| Snapshot date | 31 Dec 2025 (the data shows the situation "as of" this day) |
| Currency | Indian Rupees (₹) |
| File format | UTF-8 CSV, comma separated, header row, dates as `YYYY-MM-DD` |
| Generator | `generate_dataset.py` (random seed 42, so it gives the same file every time) |

## Columns

| # | Column | Type | Description | Allowed values / rules | Blank allowed? |
|---|---|---|---|---|---|
| 1 | `Claim_ID` | Text | Unique ID of the claim | `CLM100001` – `CLM105000`, numbered in order of submission date | No |
| 2 | `Patient_ID` | Text | Fictional patient ID | `PAT10001` – `PAT13300`. 2,590 different patients, so many patients have more than one claim | No |
| 3 | `Department` | Text | Hospital department the treatment belongs to | Cardiology, Orthopedics, Neurology, Oncology, General Medicine, Pediatrics, Gynecology, ENT | No |
| 4 | `Claim_Amount` | Whole number (₹) | Amount requested by the hospital/patient | Always > 0. Range in this file: ₹3,440 – ₹7,87,890 | No |
| 5 | `Approved_Amount` | Whole number (₹) | Amount the insurer agreed to pay | Approved: > 0 and ≤ `Claim_Amount`. Rejected: 0. Pending: **blank** | Only for Pending |
| 6 | `Claim_Status` | Text | Decision on the claim | Approved, Rejected, Pending | No |
| 7 | `Submission_Date` | Date | Date the claim was submitted | 2025-01-01 to 2025-12-31 | No |
| 8 | `Processing_Date` | Date | Date the decision was made | = `Submission_Date` + `Processing_Days`, never after 2025-12-31. Pending: **blank** | Only for Pending |
| 9 | `Insurance_Type` | Text | Type of insurance policy | Individual, Family Floater, Group (Employer), Government Scheme. Each patient always has the same type | No |
| 10 | `Rejection_Reason` | Text | Why a claim was rejected | Only filled for Rejected claims (see list below). Approved and Pending: **blank** | Yes |
| 11 | `Processing_Days` | Whole number | Days from submission to decision | 2 – 149 in this file. Pending: **blank** | Only for Pending |

**Rejection reasons:** Incomplete Documentation, Treatment Not Covered, Pre-existing Condition Exclusion, Policy Lapsed, Late Submission, Duplicate Claim.

## How Pending claims are represented

A claim is **Pending** when it had not been decided by the snapshot date (31 Dec 2025). For these rows:

| Column | Value | Why |
|---|---|---|
| `Approved_Amount` | blank | The amount is unknown, which is different from ₹0 (₹0 means "rejected") |
| `Processing_Date` | blank | No decision yet |
| `Processing_Days` | blank | Still running. Leaving it out keeps processing-time averages honest |
| `Rejection_Reason` | blank | Not rejected |

- In **MySQL** these blanks are loaded as `NULL` (see the `NULLIF()` calls in the SQL import). `AVG()` and `SUM()` ignore `NULL`s.
- In **Excel** these are empty cells. `AVERAGEIFS`, `AVERAGE` and `MEDIAN` ignore empty cells, so both tools give the same averages.

## How the data was generated

The generator follows simple rules. Writing them down matters: any pattern found later was **put there by these rules**, and the analysis is checking whether SQL, Excel and basic statistics can detect them.

1. **Patients:** 3,300 fictional patient IDs. Each gets one insurance type (Individual 30%, Group 28%, Family Floater 25%, Government Scheme 17%). Each claim picks a patient at random, which gives 2,590 different patients in the file.
2. **Department:** picked at random with fixed shares (General Medicine 20%, Orthopedics 15%, Cardiology 14%, Pediatrics 12%, Gynecology 12%, Neurology 10%, ENT 9%, Oncology 8%).
3. **Submission date:** month picked with slightly higher weight in Jul–Sep and Dec, then a random day in that month.
4. **Claim amount:** log-normal (right-skewed) around a typical amount for each department (₹15,000 General Medicine up to ₹1,60,000 Oncology), rounded to ₹10 and kept between ₹2,000 and ₹8,00,000.
5. **Processing days:** gamma distribution (right-skewed) around a department average (11 days Pediatrics up to 25 days Oncology). Government Scheme claims get +3 days on average. Larger claims take slightly longer (a weak effect). About 1.5% of claims were given 60–150 days to create realistic outliers.
6. **Status:** if submission date + processing days falls after 31 Dec 2025, the claim is **Pending**. Otherwise it is **Rejected** with a probability of 18–27% depending on department, adjusted by insurance type (Group −5 points, Individual +3, Government +2). All remaining claims are **Approved**.
7. **Rejection reason:** picked with fixed weights (Incomplete Documentation most common). Pre-existing Condition Exclusion is 1.6× more likely in Cardiology, Oncology and Neurology.
8. **Approved amount:** 55% of approved claims are paid in full. The rest are paid 70–98% of the claim (deductions). Rejected claims are ₹0.

## Validation checks (all passed)

| Check | Result |
|---|---|
| 5,000 rows, `Claim_ID` unique | PASS |
| No blanks in ID, department, amount, status, submission date, insurance type | PASS |
| `Claim_Amount` > 0 | PASS |
| `Approved_Amount` ≤ `Claim_Amount` | PASS |
| Approved → amount > 0, Rejected → amount = 0 | PASS |
| Every Rejected claim has a reason, no other claim has one | PASS |
| Pending claims have blank approved amount, processing date and days | PASS |
| `Processing_Days` = `Processing_Date` − `Submission_Date` for every row | PASS |
| No processing date after the snapshot date | PASS |
| Each patient has only one insurance type | PASS |
| No fully duplicated records | PASS |

## Summary counts

| Status | Claims |
|---|---|
| Approved | 3,694 |
| Rejected | 1,054 |
| Pending | 252 |
| **Total** | **5,000** |
