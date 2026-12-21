# CarryBee Operations Intelligence

A reproducible business intelligence case study for a courier operations assessment. The project transforms shipment records and event logs into SQL answers, operational diagnostics, and a self-contained interactive dashboard.

## Project overview

The supplied fictitious dataset contains 700 closed consignments, 180 customers, 48 delivery riders, and 4,052 order logs. The analysis answers six business questions about successful delivery, average daily returns, SLA compliance, repeat recipients, city mismatches, rider rankings, and address-change exceptions.

| Metric | Result |
|---|---:|
| Closed consignments | 700 |
| Delivery success | 67.57% (473) |
| Overall return share | 26.86% (188) |
| Mean daily return ratio | 28.55% |
| SLA breaches | 282 (40.29%) |
| Excess SLA hours | 5,153.37 |
| City-change orders | 111 (26 returned) |

## What makes the analysis different

- **SLA burden:** service-level overrun in hours measures accumulated delay, complementing breach frequency.
- **Route and exception intelligence:** pickup-to-destination matrix and city-change / unreachable cohorts support operational triage.
- **Rider uncertainty:** Wilson 95% intervals contextualize return ratios when riders handle different numbers of orders. The intervals are descriptive, not causal.
- **Reproducibility:** SQLite answers are cross-checked against pandas calculations; 14 data quality checks passed.
- **SQL explorer:** each required query and its actual result can be inspected or exported in the dashboard.

## Repository contents

| File | Purpose |
|---|---|
| `index.html` | Standalone dashboard, including its sanitized static data |
| `CarryBee_Operations_Analysis.ipynb` | Executed, reproducible Jupyter analysis |
| `queries.sql` | SQLite fact view and required assessment queries |
| `README.md` | Project documentation |

The assessment PDF can be submitted separately.

## Open the dashboard

Open `index.html` in a desktop browser. It requires no web server, package manager, internet connectivity, external libraries, or API keys. Use the navigation and filters to explore the historical data. The SQL explorer shows fixed full-dataset assessment results rather than filtered recalculations.

### Deploy via GitHub Pages

1. Create a public GitHub repository named `carrybee-ops-intelligence`.
2. Add `index.html`, the notebook, `queries.sql` and this README to the repository root.
3. Under **Settings → Pages**, use **Deploy from a branch**, selecting `main` and `/ (root)`.
4. Open the published site and verify the four views and filter controls. Update the assignment report with your actual public link.

Do not upload the raw source workbooks or the assessment dataset ZIP to the public repository.

## Reproduce the analysis locally

Python 3.10+ with the following packages:

```bash
python -m pip install pandas numpy matplotlib openpyxl jupyter
jupyter notebook CarryBee_Operations_Analysis.ipynb
```

Place the original four XLSX workbooks in a local `data/` directory beside the notebook. The notebook can also read the supplied dataset ZIP. Run all cells in order. It builds the relational SQLite tables in memory, evaluates the SQL, validates the results, generates figures and exports a sanitized JSON snapshot and CSV answers. The optional final cell refreshes the embedded snapshot in `index.html` if that file is present.

Recommended `.gitignore` entries:

```gitignore
data/
*.xlsx
*.zip
.ipynb_checkpoints/
dashboard_data.json
answer_*.csv
figures/
```

## Methodology

- **Success rate:** final Delivery / all closed orders.
- **Daily average return ratio:** arithmetic mean of daily closure-based return shares, with equal weight for each observed day.
- **SLA:** pickup-to-final-closure aging greater than 24 hours for same-city routes or 48 hours otherwise; all final statuses included.
- **Historical lookback:** anchored to the maximum recorded closure timestamp, 2026-04-21 05:16:38.
- **City change:** latest recorded event per order, with deterministic tie handling.
- **Privacy:** customer names, IDs and addresses are omitted from public data. Rider names are replaced with Rider-ID aliases; source order/rider IDs and broad city-level geography remain for traceability. This is pseudonymized assessment data, not a guarantee of irreversibility.

## Operational recommendations

- Prioritize high-burden routes using both accumulated excess SLA hours and breach frequency.
- Review City Change and Unreachable cases through the exception filters and compare their outcome distributions.
- Use rider workload and Wilson intervals to prioritize records for follow-up.
- Export the underlying result tables to support operational reviews and documentation.

## Data source

CarryBee Data Analyst Technical Assessment, supplied fictitious dataset (March–April 2026). Raw workbooks are excluded from the public repository for privacy.
