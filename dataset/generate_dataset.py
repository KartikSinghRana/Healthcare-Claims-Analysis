"""
generate_dataset.py
-------------------
Creates healthcare_claims.csv: 5,000 FICTIONAL insurance claims for 2025.
No real patients, hospitals or insurers are involved.

Run:  python generate_dataset.py
Needs: pandas, numpy

Every rule used here is written down in data_dictionary.md, so anyone can
see which patterns were built into the data on purpose.
"""

import numpy as np
import pandas as pd

rng = np.random.default_rng(42)          # fixed seed -> same file every run

N_CLAIMS = 5000
N_PATIENTS = 3300
START = pd.Timestamp("2025-01-01")
SNAPSHOT = pd.Timestamp("2025-12-31")    # "as of" date of the data

# ---------------------------------------------------------------------------
# Department settings
#   share        : share of all claims
#   median_amt   : typical claim amount in INR
#   avg_days     : typical processing time in days
#   reject_prob  : base chance that a processed claim is rejected
# ---------------------------------------------------------------------------
departments = pd.DataFrame([
    # name,               share, median_amt, avg_days, reject_prob
    ("General Medicine",  0.20,   15000,     12.0,     0.20),
    ("Orthopedics",       0.15,   85000,     17.0,     0.24),
    ("Cardiology",        0.14,  120000,     18.5,     0.22),
    ("Pediatrics",        0.12,   20000,     11.0,     0.18),
    ("Gynecology",        0.12,   45000,     14.0,     0.21),
    ("Neurology",         0.10,   95000,     23.0,     0.27),
    ("ENT",               0.09,   25000,     12.0,     0.19),
    ("Oncology",          0.08,  160000,     25.0,     0.26),
], columns=["name", "share", "median_amt", "avg_days", "reject_prob"]).set_index("name")

# Insurance type settings: share of patients, change in rejection chance, extra days
insurance = pd.DataFrame([
    ("Individual",         0.30,  0.03, 0.0),
    ("Family Floater",     0.25,  0.00, 0.0),
    ("Group (Employer)",   0.28, -0.05, 0.0),
    ("Government Scheme",  0.17,  0.02, 3.0),
], columns=["name", "share", "reject_shift", "extra_days"]).set_index("name")

# Relative number of submissions per month (Jan..Dec).
# Slightly busier in the monsoon months (Jul-Sep) and in winter.
month_weights = np.array([1.00, 0.92, 0.95, 0.90, 0.88, 0.97,
                          1.12, 1.18, 1.10, 1.00, 0.98, 1.05])

rejection_reasons = ["Incomplete Documentation", "Treatment Not Covered",
                     "Pre-existing Condition Exclusion", "Policy Lapsed",
                     "Late Submission", "Duplicate Claim"]
reason_weights = np.array([0.30, 0.20, 0.17, 0.13, 0.11, 0.09])

# ---------------------------------------------------------------------------
# 1. Patients: each fictional patient has ONE insurance type
# ---------------------------------------------------------------------------
patient_ids = np.array([f"PAT{10001 + i}" for i in range(N_PATIENTS)])
patient_ins = rng.choice(insurance.index, size=N_PATIENTS, p=insurance["share"].values)
patient_ins = dict(zip(patient_ids, patient_ins))

# ---------------------------------------------------------------------------
# 2. One row per claim
# ---------------------------------------------------------------------------
pid = rng.choice(patient_ids, size=N_CLAIMS)
dept = rng.choice(departments.index, size=N_CLAIMS, p=departments["share"].values)
ins = np.array([patient_ins[p] for p in pid])

# Submission date: pick a month (weighted), then a random day in that month
month = rng.choice(np.arange(1, 13), size=N_CLAIMS, p=month_weights / month_weights.sum())
days_in_month = pd.to_datetime([f"2025-{m:02d}-01" for m in month]).days_in_month
day = (rng.random(N_CLAIMS) * days_in_month).astype(int) + 1
submission = pd.to_datetime({"year": 2025, "month": month, "day": day})

# Claim amount: log-normal around the department's typical amount, rounded to Rs 10
median_amt = departments.loc[dept, "median_amt"].values
amount = np.exp(np.log(median_amt) + rng.normal(0, 0.55, N_CLAIMS))
amount = np.clip(np.round(amount, -1), 2000, 800000)

# Processing days: right-skewed (gamma) around the department average.
# Larger claims take slightly longer (weak effect, exponent 0.08).
avg_days = departments.loc[dept, "avg_days"].values + insurance.loc[ins, "extra_days"].values
size_effect = (amount / median_amt) ** 0.08
proc_days = rng.gamma(shape=5, scale=avg_days / 5) * size_effect
proc_days = np.maximum(1, np.round(proc_days)).astype(int)

# About 1.5% of claims are stuck much longer (e.g. sent for extra review) -> outliers
is_outlier = rng.random(N_CLAIMS) < 0.015
proc_days[is_outlier] = rng.integers(60, 151, size=is_outlier.sum())

# ---------------------------------------------------------------------------
# 3. Status
#    If the claim would finish AFTER the snapshot date, it is still Pending.
#    Otherwise it is Rejected (with a probability) or Approved.
# ---------------------------------------------------------------------------
finish = submission + pd.to_timedelta(proc_days, unit="D")
pending = finish > SNAPSHOT

reject_p = departments.loc[dept, "reject_prob"].values + insurance.loc[ins, "reject_shift"].values
rejected = (~pending) & (rng.random(N_CLAIMS) < reject_p)
status = np.where(pending, "Pending", np.where(rejected, "Rejected", "Approved"))

# Rejection reason (pre-existing condition a bit more common in Cardiology/Oncology/Neurology)
reason = np.full(N_CLAIMS, "", dtype=object)
for i in np.where(rejected)[0]:
    w = reason_weights.copy()
    if dept[i] in ("Cardiology", "Oncology", "Neurology"):
        w[2] *= 1.6
    reason[i] = rng.choice(rejection_reasons, p=w / w.sum())

# Approved amount: about 55% of approved claims are paid in full,
# the rest get 70-98% (deductions for non-payable items). Rejected -> 0.
full_pay = rng.random(N_CLAIMS) < 0.55
share_paid = np.where(full_pay, 1.0, rng.uniform(0.70, 0.98, N_CLAIMS))
approved_amt = np.where(status == "Approved", np.round(amount * share_paid), 0.0)

# ---------------------------------------------------------------------------
# 4. Build the table. Pending claims get BLANK processing fields and
#    a BLANK approved amount (the decision has not been made yet).
# ---------------------------------------------------------------------------
df = pd.DataFrame({
    "Patient_ID": pid,
    "Department": dept,
    "Insurance_Type": ins,
    "Claim_Amount": amount.astype(int),
    "Approved_Amount": approved_amt.astype(int).astype(object),
    "Claim_Status": status,
    "Submission_Date": submission,
    "Processing_Date": finish,
    "Processing_Days": proc_days.astype(object),
    "Rejection_Reason": reason,
})
df.loc[pending, ["Approved_Amount", "Processing_Days"]] = ""
df["Submission_Date"] = df["Submission_Date"].dt.strftime("%Y-%m-%d")
df["Processing_Date"] = df["Processing_Date"].dt.strftime("%Y-%m-%d")
df.loc[pending, "Processing_Date"] = ""

# Claim IDs in order of submission date
df = df.sort_values(["Submission_Date", "Patient_ID"]).reset_index(drop=True)
df.insert(0, "Claim_ID", [f"CLM{100001 + i}" for i in range(len(df))])

cols = ["Claim_ID", "Patient_ID", "Department", "Claim_Amount", "Approved_Amount",
        "Claim_Status", "Submission_Date", "Processing_Date", "Insurance_Type",
        "Rejection_Reason", "Processing_Days"]
df[cols].to_csv("healthcare_claims.csv", index=False, lineterminator="\n")
print(f"Saved healthcare_claims.csv with {len(df)} rows")
