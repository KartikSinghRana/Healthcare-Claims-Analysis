# Findings and Observations

This report summarises what the SQL queries, the Excel dashboard and the statistical tests showed.

> **Important context:** the dataset is **synthetic**. I generated it with documented rules (see `dataset/data_dictionary.md`). Some patterns were put in on purpose, for example "Oncology is slower". The aim of the analysis was to see whether SQL, Excel and basic statistics can **detect and measure** these patterns correctly. None of these findings describe a real insurance company, and no recommendation here has been tested.

Each finding is split into:
- **Data shows**: what the numbers say.
- **Possible explanation**: ideas that *might* explain it (not proven).
- **Cannot conclude**: the limits of what this data can tell us.

---

## 1. Overall picture

| Measure | Value |
|---|---|
| Total claims | 5,000 (2,590 different patients) |
| Approved | 3,694 (73.9%) |
| Rejected | 1,054 (21.1%) |
| Pending | 252 (5.0%) |
| Total claimed | ₹37.87 crore |
| Total approved | ₹24.76 crore (65.4% of claimed) |
| Average processing time | 17.0 days (median 14 days) |

- **Data shows:** about 3 in 4 claims are approved. Of every ₹100 claimed, about ₹65 is approved. The rest is rejected, still pending, or deducted from approved claims.
- **Possible explanation:** the ₹65 figure is lower than the approval rate (74%) because it also includes deductions. Approved claims were paid about 92–93% of what was asked.
- **Cannot conclude:** whether 21% rejections is "high" or "low". There is no real benchmark to compare against.

## 2. Department-wise differences

| Department | Claims | Rejection rate | Avg processing days | Avg claim (₹) |
|---|---|---|---|---|
| Neurology | 487 | **25.7%** | 24.5 | 1,12,992 |
| Oncology | 403 | **25.3%** | **25.4** | **1,88,772** |
| Orthopedics | 725 | 23.3% | 18.7 | 1,00,932 |
| General Medicine | 993 | 20.9% | 13.1 | 17,159 |
| Gynecology | 643 | 20.7% | 15.0 | 52,913 |
| ENT | 430 | 20.0% | 13.7 | 28,300 |
| Cardiology | 687 | 18.5% | 19.6 | 1,40,610 |
| Pediatrics | 632 | **16.5%** | **12.4** | 23,149 |

- **Data shows:**
  - Neurology and Oncology have the highest rejection rates (about 25%) and the longest processing times (about 25 days).
  - Pediatrics has the lowest rejection rate and is the fastest.
  - General Medicine has the most claims (993) but the smallest amounts.
  - Grouping departments with a JOIN to the lookup table shows that **surgical (21.6%) and medical (20.8%) departments have almost the same rejection rate**.
- **Possible explanation:** in real life, complex and expensive treatments often need more documents and medical review. That could mean more rejections and slower decisions. In this dataset the differences come from the generator's settings.
- **Cannot conclude:** that a department's doctors or staff "perform worse". Rejection depends on the policy, the paperwork and the insurer, and none of these are in the data.

## 3. Common rejection patterns

| Reason | Rejected claims | % of rejections |
|---|---|---|
| Incomplete Documentation | 300 | 28.5% |
| Treatment Not Covered | 218 | 20.7% |
| Pre-existing Condition Exclusion | 192 | 18.2% |
| Policy Lapsed | 142 | 13.5% |
| Late Submission | 114 | 10.8% |
| Duplicate Claim | 88 | 8.3% |

- **Data shows:**
  - **Incomplete Documentation** is the top reason overall and the No.1 reason in 7 of 8 departments (SQL window-function query C3). Neurology's top reason is Treatment Not Covered.
  - In Cardiology, **Pre-existing Condition Exclusion** ties with Incomplete Documentation (38 each) and makes up 30% of Cardiology's rejections, compared with 13–19% in other departments.
  - Late Submission, Duplicate Claim and Incomplete Documentation together make up almost half (47.6%) of all rejections. These are *administrative* reasons.
- **Possible explanation:** administrative reasons could in principle be reduced with better checklists before submission. That is a hypothesis to test, not a result.
- **Interesting check:** the generator made Pre-existing Condition Exclusion 1.6× more likely in Cardiology, Oncology **and** Neurology. The effect is clearly visible only in Cardiology. In Oncology (102 rejections) and Neurology (125), random variation hides it. **Small groups can hide real effects**, which is a useful lesson for any analysis.
- **Cannot conclude:** that fixing documentation *would* reduce rejections. That would need an actual before/after comparison or experiment.

## 4. Insurance types

| Insurance type | Sector | Approval rate | Avg processing days |
|---|---|---|---|
| Group (Employer) | Private | **77.3%** | 16.7 |
| Family Floater | Private | 73.6% | 16.4 |
| Individual | Private | 73.0% | 16.2 |
| Government Scheme | Government | **70.6%** | **20.0** |

- **Data shows:** Government Scheme claims have the lowest approval rate and take about 3–4 days longer. Group (Employer) policies have the highest approval rate.
- **Possible explanation:** in practice, employer group policies often have broader coverage, and government schemes can have extra verification steps. In this data both effects were set in the generator.
- **Cannot conclude:** anything about real government health schemes.

## 5. Processing-time and monthly trends

- **Data shows:**
  - Submissions were lowest in **May (368)** and peaked in **August (521)**, with July–September being the busiest period. The SQL `LAG()` query shows the biggest jump was July → August (+80) and the biggest drop August → September (−65).
  - Processing times are right-skewed: median 14 days, mean 17 days, with a long tail up to 149 days.
  - All 252 pending claims were submitted from September onwards, and 221 of them in December. Pending claims are mostly just recent claims that haven't been decided yet.
  - A few pending claims have been waiting a long time (the oldest, an Oncology claim, has waited 119 days).
- **Possible explanation:** in India, monsoon months often bring more infections and hospital visits, which could explain a seasonal peak. In this dataset the seasonality was set in the generator.
- **Cannot conclude:** a yearly pattern. There is only **one year** of data, so August being the peak could be a one-off.

## 6. Statistical analysis results

| Test | Result | Meaning |
|---|---|---|
| Correlation (claim amount vs days) | r = 0.275 (weak positive) | Bigger claims take slightly longer on average |
| Correlation within each department | r = 0.006 to 0.166 | Almost no relationship inside a department |
| t-test Cardiology vs Orthopedics | p = 0.204 | **No significant difference** at 5% |
| IQR outliers | 195 claims > 37.5 days (4.1%) | Mostly Oncology (59) and Neurology (55) |
| Mean without outliers | 15.27 days (vs 17.04) | Median stays at 14 |

Full details are in `reports/statistical_analysis.md`.

## 7. Most interesting findings

1. **The correlation is mostly explained by department.** The overall r = 0.275 almost disappears inside each department. Expensive departments are also the slow ones, so department is a confounding variable. This is a real-world example of "correlation is not causation".
2. **A built-in effect was only visible in one of three departments** (pre-existing condition rejections). Sample size matters.
3. **The IQR rule flagged more outliers (4.1%) than were deliberately added (about 1.5%).** In slow departments, long processing times are partly normal, so a single rule for all departments over-flags them.
4. **Mean vs median:** removing 4% of claims moves the mean by almost 2 days but leaves the median unchanged.

## 8. Suggestions for further investigation

These are next steps for analysis, not proven business recommendations:

1. Calculate **IQR outlier limits per department** instead of one global limit.
2. Re-run the t-test **without outliers**, and compare other pairs (e.g. Oncology vs General Medicine, where the gap is large).
3. Look at **rejection reasons by insurance type** (a two-way pivot table).
4. Track the **252 pending claims** to see how long they eventually take, and check the oldest ones (submitted in September–October).
5. With real data: add columns such as hospital, diagnosis code and number of documents submitted, which could explain *why* claims are rejected or delayed.
6. Collect **more than one year** of data before calling anything a seasonal pattern.

## Limitations

- **Synthetic data:** patterns come from the generator's rules. The analysis shows the *method* works; it does not reveal real-world facts.
- **Snapshot:** pending claims are cut off at 31 Dec 2025, so processing-time averages slightly under-represent the slowest recent claims.
- **One year only:** no year-over-year comparison is possible.
- **No cost or staffing data:** I cannot say *why* a department is slow, only *that* it is slower.
- **Basic statistics only:** no regression or multi-group test (e.g. ANOVA) was used, by design. These would be the next step to compare all 8 departments at once.
