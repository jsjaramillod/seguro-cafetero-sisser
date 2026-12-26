"""Refresh the offline comparison from public aggregate results without embedding policy data."""

import csv
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
PAGE = ROOT / "portfolio/reinsurance_2024.html"
MARKER = '<script id="portfolio-data" type="application/json">'


def data():
    with (ROOT / "results/reconciled_margin_limits_2024.csv").open() as f:
        terms = next(csv.DictReader(f))
    layers = {}
    fields = ("attachment_brl", "limit_brl", "rate_on_line_pct", "retained_tvar_brl",
              "expected_recovery_brl", "capital_released_brl", "exhausted_paths", "direct_paths",
              "net_capital_brl")
    with (ROOT / "results/reinsurance_2024.csv").open() as f:
        for row in csv.DictReader(f):
            key = "/".join(row[k] for k in ("scenario", "rule", "confidence_pct"))
            group = layers.setdefault(key, {"contracts": []})
            if int(row["limit_brl"]) == 0:
                group["expected"] = float(row["expected_all_in_cost_brl"])
            group["contracts"].append([float(row[k]) for k in fields])
    if len(layers) != 24 or any(len(g["contracts"]) != 7 or "expected" not in g for g in layers.values()):
        raise ValueError("The comparison needs all scenarios, rules, confidence levels and layers")
    return {"premium": float(terms["net_premiums_brl"]), "budget": float(terms["claims_budget_brl"]),
            "target": float(terms["target_margin_pct"]), "cases": layers}


if __name__ == "__main__":
    html = PAGE.read_text(encoding="utf-8")
    before, rest = html.split(MARKER)
    _, after = rest.split("</script>", 1)
    payload = json.dumps(data(), separators=(",", ":"), allow_nan=False).replace("<", r"\u003c")
    PAGE.write_text(before + MARKER + payload + "</script>" + after, encoding="utf-8")
