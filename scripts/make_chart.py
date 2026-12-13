"""Draws docs/risk_overview.png from results/risk_scorecard.csv and data/transactions.csv (run after the SQL)."""
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
sc = pd.read_csv(ROOT / "results" / "risk_scorecard.csv")
tx = pd.read_csv(ROOT / "data" / "transactions.csv")
INK, MUTED, GRID = "#1f2a30", "#6b7a82", "#e3e9ec"
COL = {"High": "#c0392b", "Medium": "#e0a030", "Low": "#7a9aa8"}
plt.rcParams.update({"font.family": "DejaVu Sans", "axes.edgecolor": GRID, "axes.labelcolor": MUTED, "xtick.color": MUTED, "ytick.color": MUTED})

fig, (a, b) = plt.subplots(1, 2, figsize=(12, 4.6), gridspec_kw={"width_ratios": [1, 1.25]})
tiers = ["High", "Medium", "Low"]
g = sc.groupby("risk_tier").agg(customers=("customer_id", "count"), spend=("total_spend", "sum")).reindex(tiers)
share = 100 * g.spend / g.spend.sum()
bars = a.bar(tiers, g.customers, color=[COL[t] for t in tiers], width=0.6)
for bar, n, s in zip(bars, g.customers, share):
    a.text(bar.get_x() + bar.get_width() / 2, n + 4, f"{n} customers\n{s:.0f}% of spend", ha="center", va="bottom", fontsize=9, color=INK)
a.set_ylim(0, g.customers.max() * 1.25)
a.set_title("Customers by risk tier", loc="left", fontsize=12, color=INK, fontweight="bold")
a.set_ylabel("Customers"); a.grid(axis="y", color=GRID); a.set_axisbelow(True)
for s in ("top", "right"):
    a.spines[s].set_visible(False)

fr = (tx.assign(flagged=tx.transaction_status.eq("Flagged")).groupby("merchant_category").flagged.mean() * 100).sort_values()
colors = ["#c0392b" if v >= 4 else "#7a9aa8" for v in fr]
b.barh(fr.index, fr.values, color=colors, height=0.65)
for i, v in enumerate(fr.values):
    b.text(v + 0.08, i, f"{v:.1f}%", va="center", fontsize=9, color=INK)
b.set_xlim(0, fr.max() * 1.18)
b.set_title("Share of transactions flagged, by category", loc="left", fontsize=12, color=INK, fontweight="bold")
b.set_xlabel("% of transactions flagged"); b.grid(axis="x", color=GRID); b.set_axisbelow(True)
for s in ("top", "right"):
    b.spines[s].set_visible(False)
fig.text(0.01, 0.01, "Simulated data: 300 customers, 5,735 transactions, Jan-Jun 2026", fontsize=8, color=MUTED)
plt.tight_layout(rect=(0, 0.03, 1, 1))
plt.savefig(ROOT / "docs" / "risk_overview.png", dpi=150)
print("saved")
