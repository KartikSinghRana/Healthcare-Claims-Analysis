# Statistical Analysis

All calculations were done with Excel formulas on the `Statistical_Analysis` sheet of `excel/healthcare_claims_dashboard.xlsx`. I cross-checked the key results against the SQL output and an independent calculation, and they agree.

**Data used:** the 4,748 *decided* claims (Approved + Rejected). The 252 pending claims have a blank `Processing_Days`, and Excel's statistical functions skip blank cells automatically.

> Reminder: the dataset is **synthetic**. The results describe this generated data, not a real insurer.

---

## A. Descriptive statistics – Processing Days

| Statistic | Excel formula | Processing Days | Claim Amount (₹) |
|---|---|---|---|
| Count | `=COUNT(range)` | 4,748 | 5,000 |
| Mean | `=AVERAGE(range)` | **17.04** | 75,747 |
| Median | `=MEDIAN(range)` | **14** | 48,405 |
| Mode | `=MODE(range)` | **10** | not meaningful* |
| Minimum | `=MIN(range)` | 2 | 3,440 |
| Maximum | `=MAX(range)` | 149 | 7,87,890 |
| Standard deviation | `=STDEV.S(range)` | 12.54 | 78,907 |
| Q1 (25th percentile) | `=QUARTILE.INC(range,1)` | 10 | 20,248 |
| Q3 (75th percentile) | `=QUARTILE.INC(range,3)` | 21 | 1,05,083 |

\*Almost every claim amount is different, so several values tie for "most common" and the mode tells us nothing.

**What these mean in plain language:**

- **Mean (17.04 days):** the average waiting time. Add up all the processing days and divide by 4,748.
- **Median (14 days):** sort all claims from fastest to slowest and take the middle one. Half the claims are decided within 14 days.
- **Mode (10 days):** the single most common processing time.
- **Min / Max (2 / 149 days):** the fastest and slowest claims. 149 days is far away from everything else.
- **Standard deviation (12.54 days):** roughly how far a typical claim is from the mean. 12.5 days is large compared with a mean of 17, so processing times vary a lot.
- **Q1 / Q3 (10 / 21 days):** 25% of claims finish within 10 days and 75% within 21 days. The middle half of claims takes 10–21 days.

**Shape of the data:** mean (17.04) > median (14) > mode (10). When the mean is pulled above the median like this, the data is **right-skewed**: most claims are fairly quick, and a long tail of slow claims drags the average up. Claim amounts show the same pattern (mean ₹75,747 vs median ₹48,405). For skewed data like this, the **median is the better "typical" value**.

---

## B. Correlation – Claim Amount vs Processing Days

| Measure | Formula | Result |
|---|---|---|
| Correlation coefficient (r) | `=CORREL(Claim_Amount, Processing_Days)` | **0.275** |
| Direction | `=IF(r>0,"Positive","Negative")` | Positive |
| Strength | `=IF(ABS(r)<0.3,"Weak",IF(ABS(r)<0.7,"Moderate","Strong"))` | **Weak** |
| R² | `=r^2` | 7.6% |

**How to read r:**

- **Positive correlation:** as one value goes up, the other tends to go up (bigger claims → longer processing).
- **Negative correlation:** as one goes up, the other tends to go down.
- **Strength:** values near 0 mean a weak relationship and values near ±1 a strong one. I used the common rule of thumb: |r| < 0.3 weak, 0.3–0.7 moderate, > 0.7 strong.
- **R² = 7.6%:** only about 7.6% of the variation in processing time "moves together" with claim amount. Most of the variation is explained by something else.

**Within-department check.** I also calculated r separately inside each department, using an array formula (`=CORREL(IF(dept=X, amount), IF(dept=X, days))`):

| Department | r |
|---|---|
| Cardiology | 0.166 |
| Gynecology | 0.103 |
| Orthopedics | 0.066 |
| Oncology | 0.049 |
| ENT | 0.039 |
| Neurology | 0.020 |
| General Medicine | 0.019 |
| Pediatrics | 0.006 |

Inside each department the correlation is almost zero. The overall r of 0.275 appears mainly because **expensive departments (Oncology, Neurology, Cardiology) are also the slow departments**. Department is acting as a third factor (a *confounding variable*).

**Correlation is not causation.** Even if the correlation were strong, it would not prove that a large claim *causes* slow processing. A third factor, here the department, can push both numbers up at the same time. This is a good example of why that rule matters.

---

## C. Hypothesis test – Cardiology vs Orthopedics

**Research question:** Is there a statistically significant difference in the average processing time between Cardiology and Orthopedics claims?

**What hypothesis testing means:** we start by assuming there is *no* difference (the null hypothesis), then check whether the data is surprising enough to reject that assumption. A difference seen in a sample might just be random variation, and the test tells us how likely that is.

- **H0 (null hypothesis):** μ(Cardiology) = μ(Orthopedics). There is no difference in average processing time.
- **H1 (alternative hypothesis):** μ(Cardiology) ≠ μ(Orthopedics). There is a difference (two-tailed, because the difference could go either way).
- **Significance level α = 0.05:** I accept a 5% risk of wrongly rejecting H0. This was chosen before running the test.

**Method:** independent two-sample t-test, two-tailed, using Excel's `=T.TEST(Cardiology_days, Orthopedics_days, 2, 3)`.

- `2` = two-tailed.
- `3` = Welch's t-test, which does **not** assume both groups have the same variance. That is the safer choice here, because the standard deviations are 13.7 and 12.0.

The two groups of processing days are pulled from `Raw_Data` into helper columns H and I with `=IF(AND(Department="Cardiology", ISNUMBER(days)), days, "")`. `T.TEST` ignores the empty-text cells.

| | Cardiology | Orthopedics |
|---|---|---|
| Sample size (n) | 643 | 694 |
| Mean processing days | 19.63 | 18.73 |
| Standard deviation | 13.68 | 12.00 |
| Variance | 187.21 | 143.88 |

| Result | Value |
|---|---|
| Difference in means | 0.90 days |
| t statistic (Welch) = (mean1 − mean2) / √(var1/n1 + var2/n2) | 1.271 |
| **p-value** | **0.2039** |
| α | 0.05 |
| **Decision** | **Fail to reject H0** (0.2039 > 0.05) |

**P-value:** if there were truly no difference between the two departments, there would be about a **20% chance** of seeing a gap of 0.9 days or more just by random sampling. That is not unusual, so the data does not give strong evidence of a real difference.

**Interpretation in simple language:** Cardiology claims took slightly longer on average (about 0.9 days), but the difference is small compared with how much processing times vary. It is **not statistically significant** at the 5% level. We cannot say the two departments really differ.

Note that "fail to reject H0" does **not** prove the averages are equal. It only means this data is not strong enough evidence that they differ.

**Assumptions and limitations:**

1. **Independence:** each claim is assumed to be unrelated to the others. Some patients have several claims, which slightly weakens this.
2. **Normality:** processing days are right-skewed, not normal. With more than 600 claims per group, the t-test still works reasonably well because the *sample means* are close to normally distributed (Central Limit Theorem).
3. **Outliers:** both groups contain outliers (Cardiology 29, Orthopedics 22). They inflate the standard deviations. Re-running the test without outliers is a sensible extra check.
4. **Synthetic data:** the generator gave the two departments different but close averages (18.5 vs 17 days before random noise). The test is checking whether a small built-in gap is detectable in samples of this size.

---

## D. Outlier analysis – IQR method

| Step | Formula | Result |
|---|---|---|
| Q1 | `=QUARTILE.INC(days,1)` | 10 |
| Q3 | `=QUARTILE.INC(days,3)` | 21 |
| IQR = Q3 − Q1 | | 11 |
| Lower limit = Q1 − 1.5 × IQR | | −6.5 |
| Upper limit = Q3 + 1.5 × IQR | | **37.5** |
| Claims above upper limit | `=COUNTIF(days,">"&upper)` | **195 (4.1%)** |
| Claims below lower limit | `=COUNTIF(days,"<"&lower)` | 0 |

Any claim that took **38 days or more** is flagged as unusually slow. The lower limit is negative, and processing days can't be negative, so there are no "too fast" outliers.

**Effect on the mean and median:**

| | With outliers | Without outliers |
|---|---|---|
| Mean | 17.04 days | 15.27 days |
| Median | 14 days | 14 days |

Removing 4% of the claims lowers the mean by almost 2 days, while the median does not move at all. This shows that **the mean is sensitive to outliers and the median is robust**. For a "typical processing time" KPI, the median is the more honest number.

**Outliers by department:**

| Department | Outlier claims | % of that department's decided claims |
|---|---|---|
| Oncology | 59 | 16.1% |
| Neurology | 55 | 12.1% |
| Cardiology | 29 | 4.5% |
| Orthopedics | 22 | 3.2% |
| ENT | 9 | 2.2% |
| Gynecology | 8 | 1.3% |
| Pediatrics | 6 | 1.0% |
| General Medicine | 7 | 0.7% |

**Why these deserve investigation:**

- Very slow claims are a poor experience for patients and hospitals. Looking at their documents could show whether they share a cause, such as missing paperwork or extra medical review.
- Most outliers come from **Oncology and Neurology**, which are slow departments overall. A single company-wide limit (37.5 days) flags many claims that may be normal *for those departments*. A fairer next step would be to calculate the IQR limits **per department**.
- The data generator deliberately added about 1.5% "stuck" claims (60–150 days). The IQR method flagged more than that (4.1%), because it also catches the long natural tail of the slow departments. This is a useful reminder that an outlier rule flags *unusual* values, not necessarily *wrong* ones.
