"""
Generates the SIMULATED credit card dataset used by this project (fixed seed, same files every run).

Outputs (in data/):
  customers.csv, transactions.csv      -> loaded into PostgreSQL
  simulation_truth.csv                 -> which customers were given risky behaviour on purpose
                                          (used only in sql/07_validation.sql to test the risk rules)

Normal customers spend a modest share of their income. About 10% of customers are given risky patterns
on purpose: spending far above income, crypto/cash/gaming heavy, mostly international, or rapid bursts of
transactions at night. Some KYC-pending customers are heavy spenders.
Run:  python scripts/generate_data.py
"""
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
rng = np.random.default_rng(2026)
N_CUST = 300
START, END = pd.Timestamp("2026-01-01"), pd.Timestamp("2026-06-30 23:59:59")

FIRST = ["Aarav", "Vivaan", "Aditya", "Arjun", "Rohan", "Karan", "Rahul", "Vikas", "Sahil", "Nikhil", "Amit", "Rajesh", "Suresh", "Manoj", "Deepak",
         "Priya", "Sneha", "Neha", "Anjali", "Meera", "Pooja", "Kavya", "Ishita", "Riya", "Divya", "Sunita", "Anita", "Kiran", "Nisha", "Swati",
         "Harsh", "Yash", "Mohit", "Varun", "Gaurav", "Tushar", "Pranav", "Akash", "Siddharth", "Abhishek", "Shruti", "Pallavi", "Tanvi", "Sakshi", "Aditi"]
LAST = ["Sharma", "Mehta", "Verma", "Patil", "Shah", "Joshi", "Rao", "Nair", "Das", "Iyer", "Khan", "Reddy", "Gupta", "Singh", "Kulkarni",
        "Deshmukh", "Jain", "Agarwal", "Bose", "Chatterjee", "Pillai", "Menon", "Kapoor", "Malhotra", "Bhat", "Naidu", "Thakur", "Pawar", "Gokhale", "Saxena"]
CITIES = ["Mumbai", "Delhi", "Bangalore", "Hyderabad", "Pune", "Chennai", "Kolkata", "Ahmedabad", "Jaipur", "Nagpur", "Lucknow", "Indore"]
CITY_W = np.array([14, 14, 13, 10, 10, 8, 7, 6, 5, 5, 4, 4], float)
# occupation: (monthly income range, base chance of a High onboarding risk label)
OCC = {"Software Engineer": (60000, 180000, 0.05), "Teacher": (25000, 60000, 0.04), "Business Owner": (80000, 300000, 0.25),
       "Student": (8000, 25000, 0.10), "Trader": (60000, 250000, 0.30), "Data Analyst": (45000, 110000, 0.05),
       "Consultant": (80000, 200000, 0.10), "HR Executive": (35000, 80000, 0.04), "Freelancer": (20000, 80000, 0.20),
       "Doctor": (100000, 350000, 0.05), "Sales Manager": (50000, 120000, 0.10), "Accountant": (30000, 80000, 0.06),
       "Government Employee": (35000, 90000, 0.03), "Bank Officer": (40000, 95000, 0.04)}
OCC_W = np.array([14, 8, 8, 5, 6, 9, 6, 6, 6, 5, 7, 7, 8, 5], float)
CATS = ["Grocery", "Fuel", "Dining", "Shopping", "Utilities", "Medical", "Electronics", "Travel", "Hotel", "Online Gaming", "Crypto", "Cash Withdrawal"]
CAT_W = np.array([.25, .10, .12, .18, .06, .04, .05, .07, .04, .03, .01, .05]); CAT_W /= CAT_W.sum()
CAT_MULT = dict(zip(CATS, [.4, .5, .5, 1.0, .6, 1.0, 2.2, 2.5, 2.0, .7, 2.0, 1.0]))
RISKY_CATS = ["Crypto", "Cash Withdrawal", "Online Gaming"]
ABROAD = ["UAE", "Singapore", "USA", "United Kingdom", "Thailand", "Malaysia"]

# ---------------- customers ----------------
names = set()
while len(names) < N_CUST:
    names.add(f"{rng.choice(FIRST)} {rng.choice(LAST)}")
names = sorted(names); rng.shuffle(names)
occs = list(OCC)
occ = rng.choice(occs, N_CUST, p=OCC_W / OCC_W.sum())
income = np.array([int(round(rng.uniform(OCC[o][0], OCC[o][1]), -3)) for o in occ])
kyc = np.where(rng.random(N_CUST) < 0.07, "Pending", "Completed")
p_high = np.array([OCC[o][2] for o in occ])
u = rng.random(N_CUST)
level = np.where(u < p_high, "High", np.where(u < p_high + 0.28, "Medium", "Low"))
limit = np.maximum(25000, (income * rng.uniform(2, 4, N_CUST) / 10000).round() * 10000).astype(int)
cust = pd.DataFrame({"customer_id": [f"C{i:04d}" for i in range(1, N_CUST + 1)], "customer_name": names,
                     "city": rng.choice(CITIES, N_CUST, p=CITY_W / CITY_W.sum()), "occupation": occ,
                     "monthly_income": income, "card_limit": limit, "kyc_status": kyc, "customer_risk_level": level})

# ---------------- who gets risky behaviour ----------------
PATTERNS = ["overspend", "risky_categories", "international", "bursts"]
truth = {cid: {"planted_level": "None", "patterns": ""} for cid in cust.customer_id}
idx = rng.permutation(N_CUST)
high_idx, med_idx = idx[:22], idx[22:52]
assign = {}
for i in high_idx:
    k = int(rng.integers(3, 5)); assign[i] = ("High", list(rng.choice(PATTERNS, k, replace=False)))
for i in med_idx:
    assign[i] = ("Medium", [str(rng.choice(PATTERNS))])
# some heavy-spending KYC pending customers (a few of the planted ones are made pending)
for i in list(high_idx[:5]):
    cust.loc[i, "kyc_status"] = "Pending"
for i, (lvl, pats) in assign.items():
    truth[cust.customer_id[i]] = {"planted_level": lvl, "patterns": "|".join(sorted(pats))}

# ---------------- transactions ----------------
rows = []
span = (END - START).total_seconds()
for i, c in cust.iterrows():
    lvl, pats = assign.get(i, ("None", []))
    strength = 1.0 if lvl == "High" else 0.55
    n = int(rng.poisson(18))
    cw = CAT_W.copy()
    if "risky_categories" in pats:
        boost = 0.40 * strength
        for k in RISKY_CATS:
            cw[CATS.index(k)] += boost / 3
        cw /= cw.sum()
    p_abroad = 0.35 * strength if "international" in pats else 0.012
    scale = (rng.uniform(4, 8) if lvl == "High" else rng.uniform(2.5, 4)) if "overspend" in pats else 1.0
    txns = [START + pd.Timedelta(seconds=float(rng.random() * span)) for _ in range(n)]
    # time of day: mostly 7am-11pm
    hours_w = np.array([.2, .1, .1, .1, .1, .2, 1, 2.5, 4, 5, 5, 5, 5, 5, 5, 5, 5, 5.5, 6, 6, 5.5, 4, 2, 1]); hours_w /= hours_w.sum()
    recs = []
    for ts in txns:
        ts = ts.normalize() + pd.Timedelta(hours=int(rng.choice(24, p=hours_w)), minutes=int(rng.integers(0, 60)), seconds=int(rng.integers(0, 60)))
        cat = str(rng.choice(CATS, p=cw))
        amt = float(rng.lognormal(np.log(c.monthly_income * 0.04), 0.65)) * CAT_MULT[cat] * scale
        recs.append([ts, cat, amt])
    if "bursts" in pats:
        for _ in range(int(rng.integers(3, 6)) if lvl == "High" else 2):
            t0 = START + pd.Timedelta(days=int(rng.integers(0, 180)), hours=int(rng.choice([0, 1, 2, 3, 4, 23])), minutes=int(rng.integers(0, 40)))
            for k in range(int(rng.integers(4, 7))):
                cat = str(rng.choice(["Electronics", "Shopping", "Crypto", "Online Gaming", "Cash Withdrawal"]))
                amt = float(rng.lognormal(np.log(c.monthly_income * 0.08), 0.4)) * CAT_MULT[cat]
                recs.append([t0 + pd.Timedelta(minutes=int(k * rng.integers(2, 7))), cat, amt])
    for ts, cat, amt in recs:
        amt = float(np.clip(amt, 150, c.card_limit * 0.9))
        abroad = rng.random() < p_abroad or (cat in ("Travel", "Hotel") and rng.random() < 0.08)
        country = str(rng.choice(ABROAD)) if abroad else "India"
        channel = "ATM" if cat == "Cash Withdrawal" else ("Online" if cat in ("Online Gaming", "Crypto") else str(rng.choice(["POS", "Online", "Contactless"], p=[.55, .30, .15])))
        night = ts.hour < 5
        pf = 0.004
        if lvl != "None":
            pf = 0.03 + (0.10 if (cat in RISKY_CATS and amt > c.monthly_income * 0.3) else 0) + (0.08 if abroad else 0) + (0.10 if night else 0)
        elif cat in RISKY_CATS and amt > c.monthly_income * 0.6:
            pf = 0.04
        r = rng.random()
        status = "Flagged" if r < pf else ("Failed" if r < pf + 0.02 else "Completed")
        rows.append([c.customer_id, ts, cat, round(amt, 2), channel, status, country])
tx = pd.DataFrame(rows, columns=["customer_id", "transaction_ts", "merchant_category", "transaction_amount", "channel", "transaction_status", "country"])
tx = tx[(tx.transaction_ts >= START) & (tx.transaction_ts <= END)].sort_values(["transaction_ts", "customer_id"]).reset_index(drop=True)
tx.insert(0, "transaction_id", [f"T{i:06d}" for i in range(1, len(tx) + 1)])

cust.to_csv(ROOT / "data" / "customers.csv", index=False)
tx.to_csv(ROOT / "data" / "transactions.csv", index=False)
pd.DataFrame([{"customer_id": k, **v} for k, v in truth.items()]).to_csv(ROOT / "data" / "simulation_truth.csv", index=False)
print(len(cust), "customers,", len(tx), "transactions")
print(tx.transaction_status.value_counts(normalize=True).round(4).to_dict())
print("abroad share", round((tx.country != "India").mean(), 4), "| pending kyc", int((cust.kyc_status == "Pending").sum()))
print(pd.Series({k: v["planted_level"] for k, v in truth.items()}).value_counts().to_dict())
