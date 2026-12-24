"""Render the margin distribution chart from the public Monte Carlo summary."""

import csv
from pathlib import Path

import matplotlib.pyplot as plt
from matplotlib.lines import Line2D


ROOT = Path(__file__).resolve().parents[1]
SCENARIOS = [
    ("reference", "3.42% frequency", "Independent payments"),
    ("shared_rate", "3.42% frequency", "1% payment correlation"),
    ("stress_15pct", "15% frequency", "Independent payments"),
    ("stress_30pct", "30% frequency", "Independent payments"),
]
RULES = [("original_first", "Original"), ("latest_first", "Latest"), ("higher_amount", "Higher")]


def risk_label(p):
    if p < 0.001:
        return "<0.001%"
    if p > 99.99:
        return ">99.99%"
    return f"{p:.2f}%"


def main():
    with (ROOT / "results/margin_risk_2024.csv").open() as f:
        data = {(r["scenario"], r["rule"]): r for r in csv.DictReader(f)}
    ink, muted, focus, line = "#132F41", "#4A6070", "#006B67", "#D8E2E7"
    fig = plt.figure(figsize=(12, 8.1), facecolor="white")
    fig.text(.048, .93, "How often does the margin fall below 5%?", size=21, weight="bold", color=ink)
    fig.text(.048, .883, "Brasilseg  /  Minas Gerais coffee  /  2024     •     2,688 policies, 760 unresolved indemnities",
             size=11.5, color=muted)
    for x, label in [(.048, "PAYMENTS ON THE 760"), (.261, "AMOUNT USED"), (.4, "MARGIN   /   MEDIAN AND CENTRAL 90%"), (.954, "BELOW 5%")]:
        fig.text(x, .808, label, size=9, weight="bold", color=muted, ha="right" if x > .9 else "left")

    ax = fig.add_axes([.395, .172, .432, .61])
    ax.set(xlim=(-42, 44), ylim=(14.5, -0.5), yticks=[])
    ax.spines[:].set_visible(False)
    ax.axvspan(-42, 5, color="#FFF1E8")
    ax.axvline(5, color="#B14A15", ls=(0, (3, 3)), lw=1.45)
    ticks = [-40, -20, 0, 5, 20, 40]
    ax.set_xticks(ticks, [f"{x}%" for x in ticks])
    ax.tick_params(length=0, labelsize=9, colors=muted, pad=7)
    ax.get_xticklabels()[3].set(color="#A73F0A", weight="bold")
    for x in [-40, -20, 0, 20, 40]:
        ax.axvline(x, color=line, lw=.8)

    def ycoord(y):
        return .172 + .61 * (14.5 - y) / 15

    for group, (scenario, title, subtitle) in enumerate(SCENARIOS):
        center = group * 4 + 1
        fig.text(.048, ycoord(center) + .009, title, color=ink, weight="bold", fontsize=11)
        fig.text(.048, ycoord(center) - .023, subtitle, color=muted, fontsize=9.5)
        if group:
            y = ycoord(center - 2)
            fig.add_artist(Line2D([.045, .956], [y, y], transform=fig.transFigure, color=line, lw=.85))
        for i, (rule, label) in enumerate(RULES):
            row, y = data[scenario, rule], center + i - 1
            color, weight = (focus, "bold") if i == 1 else (ink, "normal")
            lo, mid, hi = [float(row[f"margin_{q}_pct"]) for q in ("p05", "median", "p95")]
            ax.plot([lo, hi], [y, y], lw=3, solid_capstyle="round", color=color)
            ax.scatter(mid, y, s=70, color=color, edgecolor="white", linewidth=1.1, zorder=3)
            fig.text(.261, ycoord(y), label, va="center", color=color, weight=weight, size=10.5)
            risk = risk_label(float(row["probability_below_target_pct"]))
            fig.text(.954, ycoord(y), risk, va="center", ha="right", color=color, weight=weight, size=11)

    fig.text(.048, .068, "Shading marks margins below 5%. Each line spans the 5th to 95th percentiles. The dot marks the median.",
             color=ink, fontsize=10)
    fig.text(.048, .032, "Source  /  SISSER     •     Historical payment amounts from 2021–2023     •     Conditional Monte Carlo estimates",
             color=muted, fontsize=9)
    fig.savefig(ROOT / "portfolio/margin_risk_2024.png", dpi=155)
    plt.close(fig)


if __name__ == "__main__":
    main()
