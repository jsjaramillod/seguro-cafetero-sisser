"""Show how recorded premiums cover mean claims in the worst 1% of paths."""

import csv

import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch

from plot_margin_risk import ROOT, RULES, SCENARIOS


def main():
    with (ROOT / "results/tail_capital_2024.csv").open() as stream:
        rows = {(r["scenario"], r["rule"]): r for r in csv.DictReader(stream) if r["confidence_pct"] == "99"}
    ink, muted, grid = "#132F41", "#4A6070", "#D8E2E7"
    colors = ("#237975", "#E9AC42", "#B4482C")
    fig = plt.figure(figsize=(13, 8.4), facecolor="white")
    fig.text(.044, .932, "Can premiums cover the average cost of the worst 1%?", size=21, weight="bold", color=ink)
    fig.text(.044, .888, "Brasilseg  /  Minas Gerais coffee  /  2024     •     TVaR at 99%     •     BRL millions",
             size=12, color=muted)
    legend = ["Covered within the 5% margin target", "Uses the target margin", "Exceeds premiums after expenses and commissions"]
    fig.legend(handles=[Patch(color=c, label=l) for c, l in zip(colors, legend)], ncol=3, frameon=False,
               loc="center left", bbox_to_anchor=(.036, .827), fontsize=10, labelcolor=ink, handlelength=1.3)
    for x, label in [(.044, "PAYMENT ASSUMPTION"), (.239, "AMOUNT USED"), (.35, "TOTAL CLAIMS  /  TVaR 99%"),
                     (.837, "LOSS GAP"), (.954, "5% TARGET GAP")]:
        fig.text(x, .766, label, size=9.3, weight="bold", color=muted, ha="right" if x > .8 else "left")
    ax = fig.add_axes([.35, .154, .403, .592])
    ax.set(xlim=(0, 96), ylim=(14.5, -0.5), yticks=[], xticks=[])
    ax.spines[:].set_visible(False)

    def center_y(y):
        return .154 + .592 * (14.5 - y) / 15

    for group, (scenario, title, subtitle) in enumerate(SCENARIOS):
        center = group * 4 + 1
        fig.text(.044, center_y(center) + .009, title, color=ink, weight="bold", size=11)
        fig.text(.044, center_y(center) - .023, subtitle, color=muted, size=9.5)
        if group:
            split = center_y(center - 2)
            fig.add_artist(Line2D([.044, .956], [split, split], transform=fig.transFigure, color=grid, lw=.8))
        for i, (rule, label) in enumerate(RULES):
            row, y = rows[scenario, rule], center + i - 1
            weight = "bold" if rule == "latest_first" else "normal"
            fig.text(.239, center_y(y), label, va="center", color=ink, weight=weight, size=10.5)
            total, loss, target = [float(row[key]) / 1e6 for key in
                                   ("tvar_indemnities_brl", "tvar_break_even_gap_brl", "tvar_target_gap_brl")]
            start = 0
            for width, color in zip((total - target, target - loss, loss), colors):
                ax.barh(y, width, left=start, height=.53, color=color)
                start += width
            ax.text(total + 1.3, y, f"{total:.2f}", va="center", size=10, color=ink, weight=weight)
            for x, gap in ((.837, loss), (.954, target)):
                fig.text(x, center_y(y), f"{gap:.2f}", ha="right", va="center", color=ink if gap else muted,
                         weight=weight, size=11)

    fig.text(.044, .084, "The loss gap is the amount above the break-even budget. The 5% target gap includes that amount.",
             size=11, color=ink)
    fig.text(.044, .041, "Source  /  SISSER     •     760 unresolved policies     •     Mean of the 10,000 highest claim totals in each million simulations",
             size=9.5, color=muted)
    fig.savefig(ROOT / "portfolio/tail_capital_2024.png", dpi=155)
    plt.close(fig)


if __name__ == "__main__":
    main()
