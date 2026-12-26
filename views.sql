-- =====================================================================
-- EMERALD BASIN PETROLEUM - SQL VIEWS (fictional company, simulated data)
-- 27 views: 1 helper, 21 question views (24 incl. extras), 3 dashboard support views
-- Database: emerald_basin | Period: Dec 2025 - Nov 2026
-- Run the whole file once. Views are created in dependency order.
-- Notes:
--  * "barrels" means actual delivered barrels unless a column says potential.
--  * Money is in US dollars. Revenue = barrels x realized price of that field-month.
--  * Royalty = royalty_rate x revenue. Tax = hydrocarbon_tax_rate x profit (only if profit > 0).
-- =====================================================================
USE emerald_basin;

-- ---------------------------------------------------------------------
-- 0. HELPER VIEW (used by several views below, not for dashboards)
--    One row per field per month: barrels, price and revenue.
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS vw_base_field_month;
CREATE VIEW vw_base_field_month AS
SELECT
    c.month_start,
    w.field_id,
    f.field_name,
    SUM(d.potential_output_barrels) AS potential_barrels,
    SUM(d.actual_output_barrels)    AS actual_barrels,
    p.realized_price_usd,
    SUM(d.potential_output_barrels) * p.realized_price_usd AS potential_revenue_usd,
    SUM(d.actual_output_barrels)    * p.realized_price_usd AS revenue_usd
FROM daily_production d
JOIN wells w      ON d.well_id = w.well_id
JOIN fields f     ON w.field_id = f.field_id
JOIN calendar c   ON d.production_date = c.calendar_date
JOIN oil_prices p ON p.field_id = w.field_id AND p.price_month = c.month_start
GROUP BY c.month_start, w.field_id, f.field_name, p.realized_price_usd;

-- =====================================================================
-- GROUP 1: PRODUCTION (questions 1-4)
-- =====================================================================

-- Q1. Which field and which well produce the most barrels in total?
DROP VIEW IF EXISTS vw_production_by_well;
CREATE VIEW vw_production_by_well AS
SELECT
    f.field_name,
    w.well_name,
    SUM(d.actual_output_barrels) AS total_barrels,
    SUM(SUM(d.actual_output_barrels)) OVER (PARTITION BY f.field_name) AS field_total_barrels,
    RANK() OVER (ORDER BY SUM(d.actual_output_barrels) DESC) AS company_rank,
    RANK() OVER (PARTITION BY f.field_name ORDER BY SUM(d.actual_output_barrels) DESC) AS rank_in_field
FROM daily_production d
JOIN wells w  ON d.well_id = w.well_id
JOIN fields f ON w.field_id = f.field_id
GROUP BY f.field_name, w.well_name;

-- Q2. How does monthly production change for each field?
DROP VIEW IF EXISTS vw_monthly_production_by_field;
CREATE VIEW vw_monthly_production_by_field AS
SELECT
    c.month_start,
    f.field_name,
    SUM(d.actual_output_barrels) AS total_barrels,
    ROUND(SUM(d.actual_output_barrels) * 1.0 / COUNT(DISTINCT d.production_date), 0) AS avg_barrels_per_day
FROM daily_production d
JOIN wells w    ON d.well_id = w.well_id
JOIN fields f   ON w.field_id = f.field_id
JOIN calendar c ON d.production_date = c.calendar_date
GROUP BY c.month_start, f.field_name;

-- Q3. Which month had the highest and the lowest total production?
--     Ranked on average barrels per day so that short months are not penalised.
DROP VIEW IF EXISTS vw_best_worst_months;
CREATE VIEW vw_best_worst_months AS
SELECT
    c.month_start,
    SUM(d.actual_output_barrels) AS total_barrels,
    ROUND(SUM(d.actual_output_barrels) * 1.0 / COUNT(DISTINCT d.production_date), 0) AS avg_barrels_per_day,
    RANK() OVER (ORDER BY SUM(d.actual_output_barrels) * 1.0 / COUNT(DISTINCT d.production_date) DESC) AS rank_highest,
    RANK() OVER (ORDER BY SUM(d.actual_output_barrels) * 1.0 / COUNT(DISTINCT d.production_date) ASC)  AS rank_lowest
FROM daily_production d
JOIN calendar c ON d.production_date = c.calendar_date
GROUP BY c.month_start;

-- Q4. How does each field's production compare with its target each quarter?
DROP VIEW IF EXISTS vw_quarterly_vs_target;
CREATE VIEW vw_quarterly_vs_target AS
WITH actual_q AS (
    SELECT c.fiscal_quarter, w.field_id, SUM(d.actual_output_barrels) AS actual_barrels
    FROM daily_production d
    JOIN wells w    ON d.well_id = w.well_id
    JOIN calendar c ON d.production_date = c.calendar_date
    GROUP BY c.fiscal_quarter, w.field_id
),
quarters AS (
    SELECT DISTINCT month_start, fiscal_quarter FROM calendar
),
target_q AS (
    SELECT q.fiscal_quarter, t.field_id, SUM(t.target_barrels_for_month) AS target_barrels
    FROM targets t
    JOIN quarters q ON t.target_month = q.month_start
    GROUP BY q.fiscal_quarter, t.field_id
)
SELECT
    a.fiscal_quarter,
    f.field_name,
    a.actual_barrels,
    t.target_barrels,
    a.actual_barrels - t.target_barrels AS gap_barrels,
    ROUND(a.actual_barrels * 100.0 / t.target_barrels, 1) AS pct_of_target
FROM actual_q a
JOIN target_q t ON a.fiscal_quarter = t.fiscal_quarter AND a.field_id = t.field_id
JOIN fields f   ON a.field_id = f.field_id;

-- =====================================================================
-- GROUP 2: WELL PERFORMANCE (questions 5-8)
-- =====================================================================

-- Q5. Which are the top 3 wells inside each field?
DROP VIEW IF EXISTS vw_top3_wells_per_field;
CREATE VIEW vw_top3_wells_per_field AS
SELECT field_name, well_name, total_barrels, rank_in_field
FROM vw_production_by_well
WHERE rank_in_field <= 3;

-- Q6. Which wells are declining fastest from the first month to the last?
--     potential_change_pct shows the underlying decline; actual_change_pct includes losses.
DROP VIEW IF EXISTS vw_well_decline;
CREATE VIEW vw_well_decline AS
WITH bounds AS (
    SELECT MIN(month_start) AS first_m, MAX(month_start) AS last_m FROM calendar
),
monthly AS (
    SELECT d.well_id, c.month_start,
           AVG(d.potential_output_barrels) AS avg_potential,
           AVG(d.actual_output_barrels)    AS avg_actual
    FROM daily_production d
    JOIN calendar c ON d.production_date = c.calendar_date
    GROUP BY d.well_id, c.month_start
)
SELECT
    f.field_name,
    w.well_name,
    ROUND(m1.avg_potential, 0) AS first_month_potential,
    ROUND(m2.avg_potential, 0) AS last_month_potential,
    ROUND((m2.avg_potential - m1.avg_potential) * 100.0 / m1.avg_potential, 1) AS potential_change_pct,
    ROUND(m1.avg_actual, 0) AS first_month_actual,
    ROUND(m2.avg_actual, 0) AS last_month_actual,
    ROUND((m2.avg_actual - m1.avg_actual) * 100.0 / m1.avg_actual, 1) AS actual_change_pct,
    RANK() OVER (ORDER BY (m2.avg_potential - m1.avg_potential) / m1.avg_potential ASC) AS decline_rank
FROM bounds b
JOIN monthly m1 ON m1.month_start = b.first_m
JOIN monthly m2 ON m2.well_id = m1.well_id AND m2.month_start = b.last_m
JOIN wells w    ON w.well_id = m1.well_id
JOIN fields f   ON f.field_id = w.field_id;

-- Q7. What is each well's rolling 7-day average output?
--     (the first 6 days of the period average over fewer than 7 days)
DROP VIEW IF EXISTS vw_rolling_7day_output;
CREATE VIEW vw_rolling_7day_output AS
SELECT
    d.production_date,
    f.field_name,
    w.well_name,
    d.actual_output_barrels,
    ROUND(AVG(d.actual_output_barrels) OVER (
        PARTITION BY d.well_id
        ORDER BY d.production_date
        ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 0) AS rolling_7day_avg_barrels
FROM daily_production d
JOIN wells w  ON d.well_id = w.well_id
JOIN fields f ON w.field_id = f.field_id;

-- Q8. Which wells have the most downtime days?
--     A downtime day = a day with at least 6 hours of lost production.
DROP VIEW IF EXISTS vw_well_downtime;
CREATE VIEW vw_well_downtime AS
SELECT
    f.field_name,
    w.well_name,
    SUM(CASE WHEN d.downtime_hours >= 6 THEN 1 ELSE 0 END) AS downtime_days,
    ROUND(SUM(d.downtime_hours), 1) AS total_downtime_hours,
    SUM(d.potential_output_barrels - d.actual_output_barrels) AS barrels_lost,
    RANK() OVER (ORDER BY SUM(CASE WHEN d.downtime_hours >= 6 THEN 1 ELSE 0 END) DESC) AS downtime_rank
FROM daily_production d
JOIN wells w  ON d.well_id = w.well_id
JOIN fields f ON w.field_id = f.field_id
GROUP BY f.field_name, w.well_name;

-- =====================================================================
-- GROUP 3: COSTS AND PROFITABILITY (questions 9-12)
-- =====================================================================

-- Q9. What is the cost per barrel at each field?
DROP VIEW IF EXISTS vw_cost_per_barrel;
CREATE VIEW vw_cost_per_barrel AS
WITH cost_f AS (
    SELECT field_id,
           SUM(operating_cost_usd)   AS operating_cost_usd,
           SUM(maintenance_cost_usd) AS maintenance_cost_usd,
           SUM(pipeline_tariff_usd)  AS pipeline_tariff_usd,
           SUM(security_cost_usd)    AS security_cost_usd,
           SUM(operating_cost_usd + maintenance_cost_usd + pipeline_tariff_usd + security_cost_usd) AS total_cost_usd
    FROM monthly_costs
    GROUP BY field_id
),
prod_f AS (
    SELECT w.field_id, SUM(d.actual_output_barrels) AS total_barrels
    FROM daily_production d
    JOIN wells w ON d.well_id = w.well_id
    GROUP BY w.field_id
)
SELECT
    f.field_id,
    f.field_name,
    c.operating_cost_usd,
    c.maintenance_cost_usd,
    c.pipeline_tariff_usd,
    c.security_cost_usd,
    c.total_cost_usd,
    p.total_barrels,
    ROUND(c.total_cost_usd * 1.0 / p.total_barrels, 2) AS cost_per_barrel_usd,
    RANK() OVER (ORDER BY c.total_cost_usd * 1.0 / p.total_barrels DESC) AS cost_rank
FROM fields f
JOIN cost_f c ON f.field_id = c.field_id
JOIN prod_f p ON f.field_id = p.field_id;

-- Q10. How do monthly operating costs compare with revenue for each field?
DROP VIEW IF EXISTS vw_monthly_revenue_vs_cost;
CREATE VIEW vw_monthly_revenue_vs_cost AS
SELECT
    b.month_start,
    b.field_name,
    ROUND(b.revenue_usd, 0) AS revenue_usd,
    m.operating_cost_usd + m.maintenance_cost_usd + m.pipeline_tariff_usd + m.security_cost_usd AS cost_usd,
    ROUND(b.revenue_usd - (m.operating_cost_usd + m.maintenance_cost_usd + m.pipeline_tariff_usd + m.security_cost_usd), 0) AS operating_result_usd
FROM vw_base_field_month b
JOIN monthly_costs m ON m.field_id = b.field_id AND m.cost_month = b.month_start;

-- Q12 comes before Q11 because the profit view is reused.
-- Q12. After royalty and tax, how much profit does each field make?
--      Columns follow the waterfall: potential revenue, minus lost revenue = revenue,
--      minus royalty, minus costs = profit before tax, minus tax = net profit.
DROP VIEW IF EXISTS vw_field_profit;
CREATE VIEW vw_field_profit AS
WITH rev AS (
    SELECT field_id, field_name,
           SUM(potential_revenue_usd) AS potential_revenue_usd,
           SUM(revenue_usd)           AS revenue_usd
    FROM vw_base_field_month
    GROUP BY field_id, field_name
),
cost AS (
    SELECT field_id,
           SUM(operating_cost_usd + maintenance_cost_usd + pipeline_tariff_usd + security_cost_usd) AS cost_usd
    FROM monthly_costs
    GROUP BY field_id
),
calc AS (
    SELECT
        rev.field_id,
        rev.field_name,
        rev.potential_revenue_usd,
        rev.potential_revenue_usd - rev.revenue_usd AS lost_revenue_usd,
        rev.revenue_usd,
        rev.revenue_usd * r.royalty_rate AS royalty_usd,
        cost.cost_usd,
        rev.revenue_usd * (1 - r.royalty_rate) - cost.cost_usd AS pretax_profit_usd,
        r.hydrocarbon_tax_rate
    FROM rev
    JOIN cost ON rev.field_id = cost.field_id
    JOIN royalty_tax r ON rev.field_id = r.field_id
)
SELECT
    field_id,
    field_name,
    ROUND(potential_revenue_usd, 0) AS potential_revenue_usd,
    ROUND(lost_revenue_usd, 0)      AS lost_revenue_usd,
    ROUND(revenue_usd, 0)           AS revenue_usd,
    ROUND(royalty_usd, 0)           AS royalty_usd,
    ROUND(cost_usd, 0)              AS cost_usd,
    ROUND(pretax_profit_usd, 0)     AS pretax_profit_usd,
    ROUND(CASE WHEN pretax_profit_usd > 0 THEN pretax_profit_usd * hydrocarbon_tax_rate ELSE 0 END, 0) AS tax_usd,
    ROUND(pretax_profit_usd - CASE WHEN pretax_profit_usd > 0 THEN pretax_profit_usd * hydrocarbon_tax_rate ELSE 0 END, 0) AS net_profit_usd,
    ROUND((pretax_profit_usd - CASE WHEN pretax_profit_usd > 0 THEN pretax_profit_usd * hydrocarbon_tax_rate ELSE 0 END) * 100.0 / revenue_usd, 1) AS profit_margin_pct
FROM calc;

-- Q11. At what oil price does each field break even?
--      Breakeven price = cost per barrel / (1 - royalty rate), the price where profit before tax is zero.
DROP VIEW IF EXISTS vw_breakeven_price;
CREATE VIEW vw_breakeven_price AS
WITH price_f AS (
    SELECT field_id,
           SUM(revenue_usd) * 1.0 / SUM(actual_barrels) AS avg_realized_price_usd
    FROM vw_base_field_month
    GROUP BY field_id
)
SELECT
    cb.field_name,
    cb.cost_per_barrel_usd,
    r.royalty_rate,
    ROUND(cb.cost_per_barrel_usd / (1 - r.royalty_rate), 2) AS breakeven_price_usd,
    ROUND(pf.avg_realized_price_usd, 2) AS avg_realized_price_usd,
    ROUND(pf.avg_realized_price_usd - cb.cost_per_barrel_usd / (1 - r.royalty_rate), 2) AS price_cushion_usd,
    ROUND((pf.avg_realized_price_usd - cb.cost_per_barrel_usd / (1 - r.royalty_rate)) * 100.0 / pf.avg_realized_price_usd, 1) AS cushion_pct
FROM vw_cost_per_barrel cb
JOIN royalty_tax r ON cb.field_id = r.field_id
JOIN price_f pf    ON cb.field_id = pf.field_id;

-- =====================================================================
-- GROUP 4: LOSSES (questions 13-16)
-- =====================================================================

-- Q13. How many barrels are lost to each cause?
DROP VIEW IF EXISTS vw_loss_by_cause_field;
CREATE VIEW vw_loss_by_cause_field AS
SELECT
    f.field_name,
    l.loss_cause,
    SUM(l.barrels_lost) AS barrels_lost,
    COUNT(DISTINCT l.incident_id) AS incidents,
    ROUND(SUM(l.barrels_lost) * 100.0 / SUM(SUM(l.barrels_lost)) OVER (PARTITION BY f.field_name), 1) AS pct_of_field_loss
FROM loss_events l
JOIN wells w  ON l.well_id = w.well_id
JOIN fields f ON w.field_id = f.field_id
GROUP BY f.field_name, l.loss_cause;

-- Q13 (Pareto chart). Causes ranked by size with a running percentage.
DROP VIEW IF EXISTS vw_loss_pareto;
CREATE VIEW vw_loss_pareto AS
WITH by_cause AS (
    SELECT loss_cause, SUM(barrels_lost) AS barrels_lost
    FROM loss_events
    GROUP BY loss_cause
)
SELECT
    loss_cause,
    barrels_lost,
    ROUND(barrels_lost * 100.0 / SUM(barrels_lost) OVER (), 1) AS pct_of_total,
    ROUND(SUM(barrels_lost) OVER (ORDER BY barrels_lost DESC) * 100.0 / SUM(barrels_lost) OVER (), 1) AS cumulative_pct
FROM by_cause;

-- Q14. What is the money value of the lost crude at each field?
DROP VIEW IF EXISTS vw_loss_value_by_field_cause;
CREATE VIEW vw_loss_value_by_field_cause AS
SELECT
    f.field_name,
    l.loss_cause,
    SUM(l.barrels_lost) AS barrels_lost,
    ROUND(SUM(l.barrels_lost * p.realized_price_usd), 0) AS lost_revenue_usd
FROM loss_events l
JOIN wells w      ON l.well_id = w.well_id
JOIN fields f     ON w.field_id = f.field_id
JOIN calendar c   ON l.loss_date = c.calendar_date
JOIN oil_prices p ON p.field_id = w.field_id AND p.price_month = c.month_start
GROUP BY f.field_name, l.loss_cause;

-- Q15. Which pipelines lose the most, and in which months?
DROP VIEW IF EXISTS vw_pipeline_losses;
CREATE VIEW vw_pipeline_losses AS
SELECT
    pl.pipeline_name,
    f.field_name,
    c.month_start,
    SUM(l.barrels_lost) AS barrels_lost,
    COUNT(DISTINCT l.incident_id) AS incidents,
    SUM(SUM(l.barrels_lost)) OVER (PARTITION BY pl.pipeline_name) AS pipeline_total_barrels
FROM loss_events l
JOIN pipelines pl ON l.pipeline_id = pl.pipeline_id
JOIN fields f     ON pl.field_id = f.field_id
JOIN calendar c   ON l.loss_date = c.calendar_date
GROUP BY pl.pipeline_name, f.field_name, c.month_start;

-- Q16. What share of production is lost each month?
DROP VIEW IF EXISTS vw_monthly_loss_share;
CREATE VIEW vw_monthly_loss_share AS
WITH prod AS (
    SELECT c.month_start,
           SUM(d.potential_output_barrels) AS potential_barrels,
           SUM(d.actual_output_barrels)    AS actual_barrels
    FROM daily_production d
    JOIN calendar c ON d.production_date = c.calendar_date
    GROUP BY c.month_start
)
SELECT
    month_start,
    potential_barrels,
    actual_barrels,
    potential_barrels - actual_barrels AS barrels_lost,
    ROUND((potential_barrels - actual_barrels) * 100.0 / potential_barrels, 2) AS loss_pct
FROM prod;

-- =====================================================================
-- GROUP 5: STRATEGIC (questions 17-20)
-- =====================================================================

-- Q17. Which fields are Healthy, Needs Attention or At Risk?
--      Each field is ranked 1-4 on four measures (higher output vs target, lower cost per barrel,
--      lower loss share, higher profit margin). The average rank is the health score:
--      2.0 or less = Healthy, up to 3.0 = Needs Attention, above 3.0 = At Risk.
DROP VIEW IF EXISTS vw_field_health;
CREATE VIEW vw_field_health AS
WITH tgt AS (
    SELECT field_name, SUM(actual_barrels) AS a, SUM(target_barrels) AS t
    FROM vw_quarterly_vs_target
    GROUP BY field_name
),
metrics AS (
    SELECT
        fp.field_name,
        ROUND(tgt.a * 100.0 / tgt.t, 1) AS pct_of_target,
        cb.cost_per_barrel_usd,
        ROUND(fp.lost_revenue_usd * 100.0 / fp.potential_revenue_usd, 1) AS loss_pct,
        fp.profit_margin_pct
    FROM vw_field_profit fp
    JOIN tgt ON tgt.field_name = fp.field_name
    JOIN vw_cost_per_barrel cb ON cb.field_id = fp.field_id
),
ranked AS (
    SELECT m.*,
        RANK() OVER (ORDER BY pct_of_target DESC)       AS rank_target,
        RANK() OVER (ORDER BY cost_per_barrel_usd ASC)  AS rank_cost,
        RANK() OVER (ORDER BY loss_pct ASC)             AS rank_loss,
        RANK() OVER (ORDER BY profit_margin_pct DESC)   AS rank_margin
    FROM metrics m
),
scored AS (
    SELECT r.*, ROUND((rank_target + rank_cost + rank_loss + rank_margin) / 4.0, 2) AS health_score
    FROM ranked r
)
SELECT
    field_name,
    pct_of_target,
    cost_per_barrel_usd,
    loss_pct,
    profit_margin_pct,
    health_score,
    CASE WHEN health_score <= 2.0 THEN 'Healthy'
         WHEN health_score <= 3.0 THEN 'Needs Attention'
         ELSE 'At Risk' END AS health_status
FROM scored;

-- Q18. Which wells produce a lot but cost the most per barrel?
--      Field costs are shared across the wells by potential output (capacity), so a well that loses a lot
--      of its output pays the same cost for fewer barrels. "High output, high cost" = above its field
--      average on both total barrels and cost per barrel.
DROP VIEW IF EXISTS vw_high_output_high_cost_wells;
CREATE VIEW vw_high_output_high_cost_wells AS
WITH well_prod AS (
    SELECT w.well_id, w.well_name, w.field_id,
           SUM(d.potential_output_barrels) AS potential_barrels,
           SUM(d.actual_output_barrels)    AS actual_barrels
    FROM daily_production d
    JOIN wells w ON d.well_id = w.well_id
    GROUP BY w.well_id, w.well_name, w.field_id
),
field_cost AS (
    SELECT field_id,
           SUM(operating_cost_usd + maintenance_cost_usd + pipeline_tariff_usd + security_cost_usd) AS cost_usd
    FROM monthly_costs
    GROUP BY field_id
),
alloc AS (
    SELECT wp.field_id, wp.well_name, wp.actual_barrels,
           fc.cost_usd * wp.potential_barrels * 1.0 / SUM(wp.potential_barrels) OVER (PARTITION BY wp.field_id) AS allocated_cost_usd
    FROM well_prod wp
    JOIN field_cost fc ON wp.field_id = fc.field_id
),
calc AS (
    SELECT a.field_id, a.well_name, a.actual_barrels, a.allocated_cost_usd,
           a.allocated_cost_usd * 1.0 / a.actual_barrels AS cost_per_barrel_usd
    FROM alloc a
)
SELECT
    f.field_name,
    c.well_name,
    c.actual_barrels AS total_barrels,
    ROUND(c.allocated_cost_usd, 0) AS allocated_cost_usd,
    ROUND(c.cost_per_barrel_usd, 2) AS cost_per_barrel_usd,
    RANK() OVER (PARTITION BY c.field_id ORDER BY c.actual_barrels DESC) AS output_rank_in_field,
    RANK() OVER (PARTITION BY c.field_id ORDER BY c.cost_per_barrel_usd DESC) AS cost_rank_in_field,
    CASE WHEN c.actual_barrels > AVG(c.actual_barrels) OVER (PARTITION BY c.field_id)
          AND c.cost_per_barrel_usd > AVG(c.cost_per_barrel_usd) OVER (PARTITION BY c.field_id)
         THEN 'High output, high cost' ELSE 'Other' END AS flag
FROM calc c
JOIN fields f ON c.field_id = f.field_id;

-- Q19. How much extra profit would we make by cutting theft losses in half?
--      Assumes the recovered crude is sold at the month's realized price, pays royalty, and pays
--      tax only where the field already makes a profit. No extra cost is added.
DROP VIEW IF EXISTS vw_halve_theft_scenario;
CREATE VIEW vw_halve_theft_scenario AS
WITH theft AS (
    SELECT w.field_id,
           SUM(l.barrels_lost) AS theft_barrels,
           SUM(l.barrels_lost * p.realized_price_usd) AS theft_value_usd
    FROM loss_events l
    JOIN wells w      ON l.well_id = w.well_id
    JOIN calendar c   ON l.loss_date = c.calendar_date
    JOIN oil_prices p ON p.field_id = w.field_id AND p.price_month = c.month_start
    WHERE l.loss_cause = 'Theft'
    GROUP BY w.field_id
),
calc AS (
    SELECT fp.field_name,
           COALESCE(t.theft_barrels, 0)   AS theft_barrels,
           COALESCE(t.theft_value_usd, 0) AS theft_value_usd,
           COALESCE(t.theft_value_usd, 0) * 0.5 AS recovered_value_usd,
           COALESCE(t.theft_value_usd, 0) * 0.5 * (1 - r.royalty_rate)
             * (1 - CASE WHEN fp.pretax_profit_usd > 0 THEN r.hydrocarbon_tax_rate ELSE 0 END) AS extra_net_profit_usd,
           fp.net_profit_usd AS current_net_profit_usd
    FROM vw_field_profit fp
    JOIN royalty_tax r ON fp.field_id = r.field_id
    LEFT JOIN theft t  ON fp.field_id = t.field_id
)
SELECT
    field_name,
    theft_barrels,
    ROUND(theft_value_usd, 0)        AS theft_value_usd,
    ROUND(recovered_value_usd, 0)    AS recovered_value_usd,
    ROUND(extra_net_profit_usd, 0)   AS extra_net_profit_usd,
    current_net_profit_usd,
    ROUND(current_net_profit_usd + extra_net_profit_usd, 0) AS new_net_profit_usd,
    CASE WHEN current_net_profit_usd > 0
         THEN ROUND(extra_net_profit_usd * 100.0 / current_net_profit_usd, 1)
         ELSE NULL END AS profit_increase_pct
FROM calc;

-- Q20. If the oil price falls by 20%, which fields stop making a profit?
--      Shows five price-drop scenarios (0, 10, 20, 30, 40%). Filter price_drop_pct = 20 for the question.
DROP VIEW IF EXISTS vw_price_drop_scenario;
CREATE VIEW vw_price_drop_scenario AS
WITH drops AS (
    SELECT 0 AS price_drop_pct
    UNION ALL SELECT 10
    UNION ALL SELECT 20
    UNION ALL SELECT 30
    UNION ALL SELECT 40
),
price_f AS (
    SELECT field_id, SUM(revenue_usd) AS revenue_usd, SUM(actual_barrels) AS actual_barrels
    FROM vw_base_field_month
    GROUP BY field_id
),
base AS (
    SELECT cb.field_name, cb.total_barrels, cb.total_cost_usd, cb.cost_per_barrel_usd,
           r.royalty_rate, r.hydrocarbon_tax_rate,
           pf.revenue_usd * 1.0 / pf.actual_barrels AS avg_price_usd
    FROM vw_cost_per_barrel cb
    JOIN royalty_tax r ON cb.field_id = r.field_id
    JOIN price_f pf    ON cb.field_id = pf.field_id
),
calc AS (
    SELECT b.field_name, d.price_drop_pct, b.cost_per_barrel_usd, b.hydrocarbon_tax_rate,
           b.avg_price_usd * (1 - d.price_drop_pct / 100.0) AS new_price_usd,
           b.total_barrels * b.avg_price_usd * (1 - d.price_drop_pct / 100.0) * (1 - b.royalty_rate) - b.total_cost_usd AS pretax_profit_usd,
           b.avg_price_usd * (1 - d.price_drop_pct / 100.0) * (1 - b.royalty_rate) - b.cost_per_barrel_usd AS profit_per_barrel_usd
    FROM base b
    CROSS JOIN drops d
)
SELECT
    field_name,
    price_drop_pct,
    ROUND(new_price_usd, 2) AS new_avg_price_usd,
    cost_per_barrel_usd,
    ROUND(profit_per_barrel_usd, 2) AS profit_per_barrel_usd,
    ROUND(pretax_profit_usd - CASE WHEN pretax_profit_usd > 0 THEN pretax_profit_usd * hydrocarbon_tax_rate ELSE 0 END, 0) AS net_profit_usd,
    CASE WHEN pretax_profit_usd > 0 THEN 'Profitable' ELSE 'Loss-making' END AS status
FROM calc;

-- =====================================================================
-- GROUP 6: WEATHER (question 21)
-- =====================================================================

-- Q21. Which months and weather events cause the most lost production, and what is it worth?
DROP VIEW IF EXISTS vw_weather_loss_by_month_label;
CREATE VIEW vw_weather_loss_by_month_label AS
SELECT
    c.month_start,
    wx.weather_label,
    f.field_name,
    COUNT(DISTINCT l.loss_date) AS days_affected,
    SUM(l.barrels_lost) AS barrels_lost,
    ROUND(SUM(l.barrels_lost * p.realized_price_usd), 0) AS lost_revenue_usd
FROM loss_events l
JOIN wells w      ON l.well_id = w.well_id
JOIN fields f     ON w.field_id = f.field_id
JOIN weather wx   ON wx.field_id = w.field_id AND wx.weather_date = l.loss_date
JOIN calendar c   ON l.loss_date = c.calendar_date
JOIN oil_prices p ON p.field_id = w.field_id AND p.price_month = c.month_start
WHERE l.loss_cause = 'Weather'
GROUP BY c.month_start, wx.weather_label, f.field_name;

-- Q21 (chart). Monthly rainfall against production for each field.
DROP VIEW IF EXISTS vw_rainfall_vs_production;
CREATE VIEW vw_rainfall_vs_production AS
WITH rain AS (
    SELECT c.month_start, wx.field_id,
           SUM(wx.rainfall_mm) AS total_rainfall_mm,
           AVG(wx.wave_height_m) AS avg_wave_height_m,
           SUM(CASE WHEN wx.weather_label <> 'Normal' THEN 1 ELSE 0 END) AS severe_weather_days
    FROM weather wx
    JOIN calendar c ON wx.weather_date = c.calendar_date
    GROUP BY c.month_start, wx.field_id
),
wl AS (
    SELECT c.month_start, w.field_id, SUM(l.barrels_lost) AS weather_loss_barrels
    FROM loss_events l
    JOIN wells w    ON l.well_id = w.well_id
    JOIN calendar c ON l.loss_date = c.calendar_date
    WHERE l.loss_cause = 'Weather'
    GROUP BY c.month_start, w.field_id
)
SELECT
    r.month_start,
    b.field_name,
    ROUND(r.total_rainfall_mm, 1) AS total_rainfall_mm,
    ROUND(r.avg_wave_height_m, 2) AS avg_wave_height_m,
    r.severe_weather_days,
    b.actual_barrels,
    COALESCE(wl.weather_loss_barrels, 0) AS weather_loss_barrels
FROM rain r
JOIN vw_base_field_month b ON b.field_id = r.field_id AND b.month_start = r.month_start
LEFT JOIN wl ON wl.field_id = r.field_id AND wl.month_start = r.month_start;


-- =====================================================================
-- DASHBOARD SUPPORT VIEWS (used by the Power BI report)
-- =====================================================================

-- Month list for the Month slicer (one row per month)
DROP VIEW IF EXISTS vw_dim_month;
CREATE VIEW vw_dim_month AS
SELECT DISTINCT month_start, month_name, fiscal_quarter, season
FROM calendar;

-- Well by month output for the heatmap on Page 2
DROP VIEW IF EXISTS vw_well_monthly_output;
CREATE VIEW vw_well_monthly_output AS
SELECT f.field_name, w.well_name, c.month_start,
       SUM(d.actual_output_barrels) AS total_barrels
FROM daily_production d
JOIN wells w    ON d.well_id = w.well_id
JOIN fields f   ON w.field_id = f.field_id
JOIN calendar c ON d.production_date = c.calendar_date
GROUP BY f.field_name, w.well_name, c.month_start;

-- Steps for the revenue-to-profit waterfall on Page 3
DROP VIEW IF EXISTS vw_profit_waterfall;
CREATE VIEW vw_profit_waterfall AS
SELECT field_name, 1 AS step_order, 'Potential revenue' AS step, potential_revenue_usd AS amount_usd FROM vw_field_profit
UNION ALL SELECT field_name, 2, 'Lost to disruptions', -lost_revenue_usd FROM vw_field_profit
UNION ALL SELECT field_name, 3, 'Royalty', -royalty_usd FROM vw_field_profit
UNION ALL SELECT field_name, 4, 'Costs', -cost_usd FROM vw_field_profit
UNION ALL SELECT field_name, 5, 'Tax', -tax_usd FROM vw_field_profit;
