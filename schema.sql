-- =====================================================================
-- EMERALD BASIN PETROLEUM - DATABASE SCHEMA (fictional company, simulated data)
-- Period: Dec 2025 - Nov 2026
-- Run this file first, then load the CSV files in the order shown in the README,
-- then run views.sql.
-- =====================================================================
CREATE DATABASE IF NOT EXISTS emerald_basin;
USE emerald_basin;

CREATE TABLE calendar (
    calendar_date  DATE PRIMARY KEY,
    year           INT,
    month_number   INT,
    month_name     VARCHAR(10),
    month_start    DATE,
    fiscal_quarter CHAR(2),
    season         VARCHAR(5),
    day_name       VARCHAR(10)
);

CREATE TABLE fields (
    field_id       VARCHAR(5) PRIMARY KEY,
    field_name     VARCHAR(30),
    terrain        VARCHAR(20),
    discovery_year INT,
    status         VARCHAR(15)
);

CREATE TABLE pipelines (
    pipeline_id              VARCHAR(5) PRIMARY KEY,
    pipeline_name            VARCHAR(40),
    field_id                 VARCHAR(5),
    pipeline_type            VARCHAR(20),
    length_km                INT,
    capacity_barrels_per_day INT,
    FOREIGN KEY (field_id) REFERENCES fields(field_id)
);

CREATE TABLE wells (
    well_id                          VARCHAR(5) PRIMARY KEY,
    well_name                        VARCHAR(30),
    field_id                         VARCHAR(5),
    well_type                        VARCHAR(15),
    start_year                       INT,
    baseline_output_barrels_per_day  INT,
    pipeline_id                      VARCHAR(5),
    FOREIGN KEY (field_id) REFERENCES fields(field_id),
    FOREIGN KEY (pipeline_id) REFERENCES pipelines(pipeline_id)
);

CREATE TABLE targets (
    target_id                VARCHAR(6) PRIMARY KEY,
    field_id                 VARCHAR(5),
    target_month             DATE,
    target_barrels_per_day   INT,
    target_barrels_for_month INT,
    FOREIGN KEY (field_id) REFERENCES fields(field_id)
);

CREATE TABLE oil_prices (
    price_id            VARCHAR(6) PRIMARY KEY,
    price_month         DATE,
    field_id            VARCHAR(5),
    benchmark_price_usd DECIMAL(6,2),
    differential_usd    DECIMAL(5,2),
    realized_price_usd  DECIMAL(6,2),
    FOREIGN KEY (field_id) REFERENCES fields(field_id)
);

CREATE TABLE royalty_tax (
    field_id             VARCHAR(5) PRIMARY KEY,
    royalty_rate         DECIMAL(5,3),
    hydrocarbon_tax_rate DECIMAL(5,3),
    FOREIGN KEY (field_id) REFERENCES fields(field_id)
);

CREATE TABLE monthly_costs (
    cost_id              VARCHAR(6) PRIMARY KEY,
    cost_month           DATE,
    field_id             VARCHAR(5),
    operating_cost_usd   INT,
    maintenance_cost_usd INT,
    pipeline_tariff_usd  INT,
    security_cost_usd    INT,
    FOREIGN KEY (field_id) REFERENCES fields(field_id)
);

CREATE TABLE daily_production (
    production_id            VARCHAR(10) PRIMARY KEY,
    production_date          DATE,
    well_id                  VARCHAR(5),
    potential_output_barrels INT,
    actual_output_barrels    INT,
    downtime_hours           DECIMAL(4,1),
    FOREIGN KEY (well_id) REFERENCES wells(well_id)
);

CREATE TABLE weather (
    weather_id    VARCHAR(10) PRIMARY KEY,
    weather_date  DATE,
    field_id      VARCHAR(5),
    rainfall_mm   DECIMAL(6,1),
    wave_height_m DECIMAL(4,2),
    weather_label VARCHAR(15),
    FOREIGN KEY (field_id) REFERENCES fields(field_id)
);

CREATE TABLE loss_events (
    loss_id      VARCHAR(10) PRIMARY KEY,
    incident_id  VARCHAR(10),
    loss_date    DATE,
    well_id      VARCHAR(5),
    pipeline_id  VARCHAR(5),
    loss_cause   VARCHAR(15),
    barrels_lost INT,
    FOREIGN KEY (well_id) REFERENCES wells(well_id),
    FOREIGN KEY (pipeline_id) REFERENCES pipelines(pipeline_id)
);
