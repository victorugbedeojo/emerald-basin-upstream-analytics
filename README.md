# Emerald Basin Petroleum: Upstream Oil and Gas Analytics

An end-to-end analytics project for a fictional Nigerian upstream oil and gas operator. It answers 21 business questions about production, well performance, costs, profit, crude losses and weather, using **MySQL** (27 SQL views) and a 3-page **Power BI** dashboard.

> **Note:** Emerald Basin Petroleum is a fictional company and all data is synthetic (generated for this project). Oil prices, costs, royalty and tax rates are simulated for practice and are not real market or tax figures.

**Built:** December 2026 | **Data period:** December 2025 to November 2026 | **Tools:** MySQL, SQL (CTEs, window functions), Power BI, DAX

---

## Dashboard preview

### Page 1: Overview
![Overview](screenshots/01-overview.png)

### Page 2: Wells and Losses
![Wells and Losses](screenshots/02-wells-and-losses.png)

### Page 3: Costs and Profit
![Costs and Profit](screenshots/03-costs-and-profit.png)

---

## The business scenario

Emerald Basin Petroleum runs **4 fields** and **20 producing wells**, connected by **8 pipelines**:

| Field | Terrain | Wells |
|---|---|---|
| Ebony Ridge | Onshore | 5 |
| Palm Basin | Onshore | 5 |
| Mangrove Flats | Swamp | 5 |
| Atlantic Shelf | Shallow offshore | 5 |

Management wants to know where production is falling short, what is causing lost crude, what each barrel really costs, how much profit is left after royalty and tax, and how exposed each field is to a fall in the oil price.

## Business questions answered

| Group | Questions |
|---|---|
| **Production** | Which field and well produce the most? How does output change month by month? Which months were best and worst? How does each field compare with its quarterly target? |
| **Well performance** | Top 3 wells per field, fastest-declining wells, rolling 7-day average output, wells with the most downtime days |
| **Costs and profitability** | Cost per barrel by field, monthly revenue against cost, breakeven oil price, profit after royalty and tax |
| **Losses** | Barrels lost by cause, money value of lost crude, pipelines that lose the most (and when), monthly loss share |
| **Strategic** | Field health rating, high-output wells with high cost, extra profit if theft is halved, which fields lose money if the oil price falls 20% |
| **Weather** | Which months and weather events cause the most lost production, and what that is worth |

The full list of 21 questions maps to SQL views in [`sql/views.sql`](sql/views.sql).

---

## Key findings

- **Scale:** 18.53 million barrels produced (about 50.8 thousand barrels a day), generating **$218.9 million** net profit at a **16.6%** margin. Average cost is **$44.62 a barrel**, and **4.99%** of potential output was lost.
- **Revenue to profit:** potential revenue of $1,391M falls by $69M to disruptions, $182M to royalty, $827M to costs and $94M to tax, leaving $219M.
- **Concentration:** Atlantic Shelf produces 40% of all barrels, earns about 60% of the profit ($131M) and is the only field rated Healthy.
- **Targets:** every quarter finished below target, and the gap widened from 6.6% in Q1 to 18.2% in Q4. Output fell from 56.2K barrels a day in December to a low of 45.3K in July.
- **Losses:** weather is the biggest cause of lost crude (41%), ahead of shutdowns (26%) and theft (21%). July was the worst month, with 12.9% of potential output lost.
- **Pipelines:** Ebony North Line suffers the most theft (83,229 barrels). Atlantic Subsea Line 1 loses the most crude overall (236,108 barrels) because it carries the most volume.
- **Wells:** Mangrove Flats 4 is declining fastest, with potential output down about 25%.
- **Price risk:** Palm Basin has the thinnest margin (6.3%), a cost of $54.16 a barrel and a breakeven price of $63.72 against a selling price near $71. If the oil price falls 20%, **Palm Basin (about -$18M) and Mangrove Flats (about -$9M) start losing money**, while Atlantic Shelf and Ebony Ridge stay profitable.
- **Theft:** halving theft losses would add about **$4.4 million** in profit.

---

## Repository structure

```
emerald-basin-upstream-analytics/
├── README.md
├── sql/
│   ├── schema.sql        # database and 11 tables
│   └── views.sql         # 27 views (questions 1-21 plus dashboard support)
├── data/                 # 11 synthetic CSV files + load-order notes
├── dashboard/
│   └── Emerald_basin.pbix
└── screenshots/
    ├── 01-overview.png
    ├── 02-wells-and-losses.png
    └── 03-costs-and-profit.png
```

## Data model

Eleven tables in a MySQL database called `emerald_basin`:

| Table | Rows | What it holds |
|---|---|---|
| calendar | 365 | One row per day, with fiscal quarter (Q1 = Dec to Feb) and season (dry or rainy) |
| fields | 4 | The four fields |
| pipelines | 8 | Two pipelines per field |
| wells | 20 | Producing wells, linked to a field and a pipeline |
| targets | 48 | Monthly production target per field |
| oil_prices | 48 | Monthly benchmark and realized price per field |
| royalty_tax | 4 | Simplified royalty and hydrocarbon tax rates per field |
| monthly_costs | 48 | Operating, maintenance, pipeline tariff and security cost per field |
| daily_production | 7,300 | Potential and actual output per well per day |
| weather | 1,460 | Daily rainfall, wave height and a weather label per field |
| loss_events | 1,132 | Barrels lost per well per day, by cause (weather, theft, leak, shutdown, flaring) |

**Integrity check:** for every well and day, potential output minus actual output equals the barrels lost in `loss_events`. The check returns zero mismatches.

## SQL highlights

- **Window functions:** `RANK()` within groups, a rolling 7-day average with `ROWS BETWEEN 6 PRECEDING AND CURRENT ROW`, and `SUM(...) OVER (PARTITION BY ...)` for shares and running percentages (Pareto cumulative percent).
- **CTEs** to build multi-step calculations such as the revenue-to-profit waterfall and the field health score.
- **Scenario modelling:** a `CROSS JOIN` against a list of price drops (0 to 40%) to test profit at different oil prices, and a "halve theft" scenario that applies royalty and tax correctly.
- **Composite scoring:** each field is ranked on four measures (output against target, cost per barrel, loss share and profit margin), and the average rank gives a Healthy, Needs Attention or At Risk rating.
- **Views feeding Power BI:** all 27 views are created in dependency order, so the file runs top to bottom.

## Dashboard design

- Dark emerald and gold theme, with page navigation and field and month slicers that filter every page.
- Relationships follow a simple star pattern: the `fields` table and a month list (`vw_dim_month`) filter the views on the many side.
- Charts used: KPI cards, smooth line, donut, clustered columns, heatmap (matrix), Pareto, treemap, combined column and line, waterfall, stacked bars, scenario buttons and conditional colors.
- A **Key insights** box beside each page summarises what the charts show.

## Assumptions and definitions

- **Downtime day:** a day with at least 6 hours of lost production.
- **Breakeven price:** cost per barrel divided by (1 - royalty rate), the price at which profit before tax is zero.
- **Tax:** applied to profit only when profit is positive.
- **Well-level cost (question 18):** field costs are shared across wells in proportion to potential output, so wells that lose more of their output pay the same cost for fewer barrels.
- **Theft scenario:** recovered crude is sold at that month's realized price, pays royalty, and pays tax only where the field already makes a profit. No extra cost is added.
- **Flaring:** expressed as barrels of oil equivalent.
- **Net profit card:** shows the full year, because costs and royalty are not available by month.

## How to reproduce

1. Open MySQL Workbench and run `sql/schema.sql` to create the database and tables.
2. Import the CSV files from `data/` with the Table Data Import Wizard, in this order: calendar, fields, pipelines, wells, targets, oil_prices, royalty_tax, monthly_costs, daily_production, weather, loss_events.
3. Run `sql/views.sql` to create the 27 views.
4. Open `dashboard/Emerald_basin.pbix` in Power BI Desktop. If asked, point the data source to `localhost` and the database `emerald_basin`, then refresh.

## Limitations

- All data is synthetic and covers a single year, so trends and seasonality are illustrative.
- Prices, costs, royalty and tax rates are simplified and are not suitable for real financial decisions.
- Targets are set per month and compared by quarter, with no prior-year comparison.
- The Month slicer affects the production, loss and rainfall visuals, but not the full-year profit figures.

## About

Built by **Victor Ugbedeojo Adama**, an electrical and electronics engineer moving into data analytics, with a focus on the energy sector.

- LinkedIn: https://www.linkedin.com/in/victor-ugbedeojo-adama-43482942b/
- Open to data analyst roles, remote or on-site.
