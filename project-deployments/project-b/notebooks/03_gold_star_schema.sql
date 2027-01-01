-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 03 — Gold star schema (Phase 3)
-- MAGIC
-- MAGIC Spec: [phase-3-gold-dimensional-model.md](../../../docs/developer/project-b/exercises/phase-3-gold-dimensional-model.md)
-- MAGIC
-- MAGIC Replace `sar_sandbox_<you>` with your catalog.
-- MAGIC
-- MAGIC Run against the **SQL warehouse** for dim/fact SQL. The optional CDF section uses **`%python` cells** — attach a cluster (or a warehouse that supports Python) for those steps.
-- MAGIC
-- MAGIC Build order: **dimensions first**, then **facts** (facts join to dim surrogate keys).
-- MAGIC Use **Silver clean tables only** — exclude quarantined rows in `silver.*_exceptions`.

-- COMMAND ----------

-- TODO: replace catalog placeholder
CREATE SCHEMA IF NOT EXISTS sar_sandbox_<you>.gold;
USE CATALOG sar_sandbox_<you>;
USE SCHEMA gold;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Declare grains (write these out for your mentor before building facts)
-- MAGIC
-- MAGIC | Table | Grain (one row means…) |
-- MAGIC |-------|-------------------------|
-- MAGIC | `fact_sar_request` | *TODO* |
-- MAGIC | `fact_status_event` | *TODO* |
-- MAGIC | `fact_api_call` | *TODO* |
-- MAGIC
-- MAGIC Naming: `fact_*`, `dim_*`, surrogate keys `*_sk`, natural keys `*_id`.

-- COMMAND ----------

-- MAGIC %md
-- MAGIC # Dimensions
-- MAGIC
-- MAGIC Conformed dimensions shared across facts. Assign surrogate keys (`row_number`, hash, or sequence — document your choice).

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### `gold.dim_date`
-- MAGIC
-- MAGIC Calendar dimension covering the date range in your Silver data.
-- MAGIC
-- MAGIC Suggested columns: `date_sk`, `calendar_date`, `year_num`, `month_num`, `day_of_month`, `day_name`, `is_weekend`.

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.dim_date AS
--       Generate or select distinct dates from silver.sar_requests / events / logs
--       Assign date_sk (e.g. yyyymmdd integer or row_number)

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### `gold.dim_officer`
-- MAGIC
-- MAGIC Source: `silver.officers` (clean reference data).
-- MAGIC
-- MAGIC Suggested columns: `officer_sk`, `officer_id` (NK), `name`, `role`.

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.dim_officer AS
--       SELECT ... FROM sar_sandbox_<you>.silver.officers

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### `gold.dim_document_type`
-- MAGIC
-- MAGIC Source: distinct `document_type` from `silver.sar_requests`.
-- MAGIC
-- MAGIC Suggested columns: `document_type_sk`, `document_type_code`, optional description.

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.dim_document_type AS
--       SELECT DISTINCT document_type FROM sar_sandbox_<you>.silver.sar_requests

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### `gold.dim_status`
-- MAGIC
-- MAGIC Source: distinct `status` values from requests and/or events (conformed status list).
-- MAGIC
-- MAGIC Suggested columns: `status_sk`, `status_code`.

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.dim_status AS
--       UNION distinct statuses from silver.sar_requests and silver.status_events as needed

-- COMMAND ----------

-- MAGIC %md
-- MAGIC # Facts
-- MAGIC
-- MAGIC Join to dimension surrogate keys. Exclude Silver exception rows.

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### `gold.fact_sar_request`
-- MAGIC
-- MAGIC Source: `silver.sar_requests` (clean only).
-- MAGIC
-- MAGIC FKs: `officer_sk`, `document_type_sk`, `status_sk`, `created_date_sk`
-- MAGIC NK: `request_id`
-- MAGIC Measures: `sla_days`, fulfilment duration (e.g. hours between created and completed), open/breach flags as you define.

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.fact_sar_request AS
--       SELECT
--         ... AS request_sk,
--         r.request_id,
--         o.officer_sk,
--         dt.document_type_sk,
--         s.status_sk,
--         d.date_sk AS created_date_sk,
--         r.sla_days,
--         ... AS fulfilment_hours
--       FROM sar_sandbox_<you>.silver.sar_requests r
--       JOIN gold.dim_officer o ON ...
--       JOIN gold.dim_document_type dt ON ...
--       JOIN gold.dim_status s ON ...
--       JOIN gold.dim_date d ON ...

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### `gold.fact_status_event`
-- MAGIC
-- MAGIC Source: `silver.status_events` (clean only).
-- MAGIC
-- MAGIC Grain: one row per valid status transition event.
-- MAGIC FKs: `changed_date_sk`, `changed_by_sk` (officer)
-- MAGIC NK: `event_id`
-- MAGIC Degenerate dimension: `request_id` (link to request; join to fact_sar_request in queries).

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.fact_status_event AS
--       SELECT
--         ... AS event_sk,
--         e.event_id,
--         e.request_id,
--         d.date_sk AS changed_date_sk,
--         o.officer_sk AS changed_by_sk,
--         e.from_status,
--         e.to_status
--       FROM sar_sandbox_<you>.silver.status_events e
--       JOIN gold.dim_date d ON ...
--       LEFT JOIN gold.dim_officer o ON ...

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### `gold.fact_api_call`
-- MAGIC
-- MAGIC Source: `silver.api_access_logs` (clean only).
-- MAGIC
-- MAGIC FK: `event_date_sk`
-- MAGIC Measures: `latency_ms`, `status_code`, `error_code`
-- MAGIC Attributes: `method`, `path`, optional `request_id` (may be null — document join policy).

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.fact_api_call AS
--       SELECT
--         ... AS api_call_sk,
--         d.date_sk AS event_date_sk,
--         l.method,
--         l.path,
--         l.status_code,
--         l.latency_ms,
--         l.error_code,
--         l.request_id
--       FROM sar_sandbox_<you>.silver.api_access_logs l
--       JOIN gold.dim_date d ON ...

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Prove joins — business questions 1–6
-- MAGIC
-- MAGIC Sketch SQL using **Gold only** (+ simple views if needed). See [business-questions.md](../../../docs/developer/project-b/business-questions.md).
-- MAGIC
-- MAGIC You do not need perfect KPI logic yet — show dimensions and facts join correctly.

-- COMMAND ----------

-- TODO: Question 1 — e.g. requests by status / document type
-- SELECT ...

-- COMMAND ----------

-- TODO: Question 2 — e.g. SLA / fulfilment analysis using fact_sar_request measures

-- COMMAND ----------

-- TODO: Question 3 — e.g. officer workload via dim_officer + fact_sar_request

-- COMMAND ----------

-- TODO: Questions 4–6 — status transitions, API errors/latency, time trends via dim_date

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Optional — incremental Gold load (Change Data Feed + MERGE)
-- MAGIC
-- MAGIC **Optional for Phase 3.** Agree with your mentor if you skip it.
-- MAGIC Spec detail: [phase-3-gold-dimensional-model.md §5](../../../docs/developer/project-b/exercises/phase-3-gold-dimensional-model.md).
-- MAGIC
-- MAGIC ### Why this exists
-- MAGIC
-- MAGIC | Full rebuild | Incremental (this section) |
-- MAGIC |--------------|----------------------------|
-- MAGIC | Rewrite all of Gold from Silver every run | Apply **only rows that changed** since last run |
-- MAGIC | Fine for tiny sandbox tables | Pattern you need when Silver grows |
-- MAGIC
-- MAGIC **Change Data Feed (CDF)** is a Delta Lake feature: after you enable it on a table, each commit records row-level inserts/updates/deletes. You read changes **between two table versions**, then **`MERGE`** them into Gold.
-- MAGIC
-- MAGIC ### Important Databricks limits (read before coding)
-- MAGIC
-- MAGIC 1. `table_changes(table, start, end)` only accepts **literal integers** for versions — not SQL variables or subqueries.
-- MAGIC 2. Custom `spark.conf.set("my.flag", ...)` is often **blocked** on serverless — use a normal Python variable instead.
-- MAGIC 3. Therefore this template uses: **Python to resolve versions + read CDF** → **SQL MERGE** → **Python to advance the watermark**.
-- MAGIC
-- MAGIC ### What you will fill in
-- MAGIC
-- MAGIC 1. Enable CDF + create a watermark table  
-- MAGIC 2. (Optional) Make a small Silver change so the feed is non-empty  
-- MAGIC 3. Python: read CDF into temp view `cdf_requests`  
-- MAGIC 4. Python: `MERGE` into `gold.fact_sar_request` (edit joins/columns to match **your** dims/facts)  
-- MAGIC 5. Python: advance watermark  
-- MAGIC 6. Write a short scheduling design note for your mentor  

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### Step 1 — Enable CDF and create the watermark table
-- MAGIC
-- MAGIC The watermark stores the **last Delta version you successfully applied** to Gold.
-- MAGIC Next run only reads versions **after** that number.

-- COMMAND ----------

-- Enable row-level change tracking on the Silver source (run once; safe to re-run)
ALTER TABLE silver.sar_requests
SET TBLPROPERTIES (delta.enableChangeDataFeed = true);

-- COMMAND ----------

-- Remembers how far Gold has processed Silver's Delta history
CREATE TABLE IF NOT EXISTS gold.etl_watermarks (
  pipeline_name STRING,   -- e.g. which Gold load this is for
  source_table  STRING,   -- fully-ish qualified Silver table name (documentation)
  last_version  BIGINT,   -- last successfully processed Delta version
  updated_at    TIMESTAMP
);

-- Seed the watermark if this pipeline row does not exist yet.
-- Seeding to CURRENT max version means the first CDF run sees nothing until Silver changes again
-- (good for demos). Use 0 only if you intentionally want to replay history since CDF was enabled.
MERGE INTO gold.etl_watermarks AS t
USING (
  SELECT
    'gold_fact_sar_request' AS pipeline_name,
    'silver.sar_requests'   AS source_table,
    (SELECT COALESCE(MAX(version), 0) FROM (DESCRIBE HISTORY silver.sar_requests)) AS last_version,
    current_timestamp() AS updated_at
) AS s
ON t.pipeline_name = s.pipeline_name
WHEN NOT MATCHED THEN INSERT *;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### Step 2 — Create a Silver change (so CDF has something to read)
-- MAGIC
-- MAGIC Skip this cell if Silver already has a new commit you want to process.
-- MAGIC Pick a `request_id` that exists in **both** Silver and Gold.

-- COMMAND ----------

-- TODO: choose a real request_id and a status value that exists in gold.dim_status
-- UPDATE silver.sar_requests
-- SET status = '<a valid status value from your Silver / dim_status>'
-- WHERE request_id = '<existing request_id>';

SELECT 'Uncomment and run the UPDATE above, then continue' AS todo;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### Step 3 — Python: resolve versions and build `cdf_requests`
-- MAGIC
-- MAGIC - `start` = watermark (`last_version`)
-- MAGIC - `end` = latest Silver table version
-- MAGIC - Read CDF for versions `(start + 1)` … `end` so we do not re-apply the last processed commit
-- MAGIC - Keep `cdf_skip` / `cdf_end` as **Python variables** (not `spark.conf`)

-- COMMAND ----------

-- MAGIC %python
-- MAGIC from pyspark.sql import functions as F
-- MAGIC
-- MAGIC # --- config: change only if your table/pipeline names differ ---
-- MAGIC PIPELINE = "gold_fact_sar_request"
-- MAGIC SILVER = "silver.sar_requests"
-- MAGIC
-- MAGIC # Last version Gold already applied
-- MAGIC start = spark.sql(f"""
-- MAGIC   SELECT last_version
-- MAGIC   FROM gold.etl_watermarks
-- MAGIC   WHERE pipeline_name = '{PIPELINE}'
-- MAGIC """).collect()[0][0]
-- MAGIC
-- MAGIC # Newest commit on Silver
-- MAGIC end = spark.sql(f"""
-- MAGIC   SELECT MAX(version) AS v
-- MAGIC   FROM (DESCRIBE HISTORY {SILVER})
-- MAGIC """).collect()[0][0]
-- MAGIC
-- MAGIC start, end = int(start), int(end)
-- MAGIC print(f"CDF window: start(watermark)={start}, end(silver)={end}")
-- MAGIC
-- MAGIC # Ordinary Python flags — do NOT use spark.conf.set for custom keys (often blocked on serverless)
-- MAGIC cdf_skip = start >= end
-- MAGIC cdf_end = end
-- MAGIC
-- MAGIC if cdf_skip:
-- MAGIC     print("No new Delta versions — skip MERGE and watermark update")
-- MAGIC     spark.sql("DROP VIEW IF EXISTS cdf_requests")
-- MAGIC else:
-- MAGIC     # Spark CDF reader (versions are Python ints → valid "constants")
-- MAGIC     # _change_type values of interest for upserts:
-- MAGIC     #   insert            — new Silver row
-- MAGIC     #   update_postimage  — row after an update (use this for MERGE)
-- MAGIC     # (delete / update_preimage — handle later if you soft-delete in Gold)
-- MAGIC     cdf = (
-- MAGIC         spark.read.format("delta")
-- MAGIC         .option("readChangeFeed", "true")
-- MAGIC         .option("startingVersion", start + 1)
-- MAGIC         .option("endingVersion", end)
-- MAGIC         .table(SILVER)
-- MAGIC         .filter(F.col("_change_type").isin("insert", "update_postimage"))
-- MAGIC     )
-- MAGIC     cdf.createOrReplaceTempView("cdf_requests")
-- MAGIC     print(f"cdf_requests rows: {cdf.count()}")
-- MAGIC     display(cdf.select("request_id", "_change_type", "_commit_version"))

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### Step 4 — Python: MERGE CDF rows into `gold.fact_sar_request`
-- MAGIC
-- MAGIC **Critical:** the `USING` subquery must read **`cdf_requests`**, not the full `silver.sar_requests` table.
-- MAGIC
-- MAGIC TODO before you run:
-- MAGIC - Align join keys with **your** dimension column names (`officer_id`, `document_type_*`, `status_*`, date keys).
-- MAGIC - Align INSERT/UPDATE columns with **your** `fact_sar_request` schema.
-- MAGIC - Prefer a **stable** `request_sk` (e.g. `xxhash64(request_id)`) over `uuid()` so rebuilds stay deterministic.

-- COMMAND ----------

-- MAGIC %python
-- MAGIC # Requires Step 3 in the same session (cdf_skip, cdf_end defined)
-- MAGIC
-- MAGIC if cdf_skip:
-- MAGIC     print("Skipping MERGE")
-- MAGIC else:
-- MAGIC     # Edit the SQL below to match YOUR gold.fact_sar_request + dim column names.
-- MAGIC     spark.sql(
-- MAGIC         """
-- MAGIC         MERGE INTO gold.fact_sar_request AS tar
-- MAGIC         USING (
-- MAGIC           SELECT
-- MAGIC               rqst.request_id
-- MAGIC             , offr.officer_sk
-- MAGIC             , docu.document_type_sk
-- MAGIC             , stat.status_sk
-- MAGIC             , dte1.date_sk AS created_date_sk
-- MAGIC             , rqst.created_at_ts AS created_date_ts
-- MAGIC             , dte2.date_sk AS completed_date_sk
-- MAGIC             , rqst.completed_at_ts AS completed_date_ts
-- MAGIC             -- TODO: adjust measure expressions to your Silver column names
-- MAGIC             , TIMEDIFF(HOUR, rqst.created_at_ts, rqst.completed_at_ts) AS fulfilment_duration_hours
-- MAGIC             , rqst.sla_days
-- MAGIC             , CASE
-- MAGIC                 WHEN TIMEDIFF(HOUR, rqst.created_at_ts, rqst.completed_at_ts) > (rqst.sla_days * 24)
-- MAGIC                 THEN TRUE ELSE FALSE
-- MAGIC               END AS sla_breach
-- MAGIC           FROM cdf_requests rqst
-- MAGIC           -- TODO: fix join predicates to match your dims
-- MAGIC           LEFT JOIN gold.dim_officer offr
-- MAGIC             ON rqst.requester_id = offr.officer_id
-- MAGIC           LEFT JOIN gold.dim_document_type docu
-- MAGIC             ON rqst.document_type = docu.document_type_cd
-- MAGIC           LEFT JOIN gold.dim_status stat
-- MAGIC             ON rqst.status = stat.status_cd
-- MAGIC           LEFT JOIN gold.dim_date dte1
-- MAGIC             ON CAST(date_format(DATE(rqst.created_at_ts), 'yyyyMMdd') AS INT) = dte1.date_sk
-- MAGIC           LEFT JOIN gold.dim_date dte2
-- MAGIC             ON CAST(date_format(DATE(rqst.completed_at_ts), 'yyyyMMdd') AS INT) = dte2.date_sk
-- MAGIC         ) AS src
-- MAGIC         ON tar.request_id = src.request_id
-- MAGIC
-- MAGIC         WHEN MATCHED THEN UPDATE SET
-- MAGIC             tar.officer_sk                = src.officer_sk
-- MAGIC           , tar.document_type_sk          = src.document_type_sk
-- MAGIC           , tar.status_sk                 = src.status_sk
-- MAGIC           , tar.created_date_sk           = src.created_date_sk
-- MAGIC           , tar.created_date_ts           = src.created_date_ts
-- MAGIC           , tar.completed_date_sk         = src.completed_date_sk
-- MAGIC           , tar.completed_date_ts         = src.completed_date_ts
-- MAGIC           , tar.fulfilment_duration_hours = src.fulfilment_duration_hours
-- MAGIC           , tar.sla_days                  = src.sla_days
-- MAGIC           , tar.sla_breach                = src.sla_breach
-- MAGIC           -- Do NOT list the same target column twice (DELTA_CONFLICT_SET_COLUMN)
-- MAGIC
-- MAGIC         WHEN NOT MATCHED THEN INSERT (
-- MAGIC             request_sk
-- MAGIC           , request_id
-- MAGIC           , officer_sk
-- MAGIC           , document_type_sk
-- MAGIC           , status_sk
-- MAGIC           , created_date_sk
-- MAGIC           , created_date_ts
-- MAGIC           , completed_date_sk
-- MAGIC           , completed_date_ts
-- MAGIC           , fulfilment_duration_hours
-- MAGIC           , sla_days
-- MAGIC           , sla_breach
-- MAGIC         ) VALUES (
-- MAGIC             xxhash64(src.request_id)
-- MAGIC           , src.request_id
-- MAGIC           , src.officer_sk
-- MAGIC           , src.document_type_sk
-- MAGIC           , src.status_sk
-- MAGIC           , src.created_date_sk
-- MAGIC           , src.created_date_ts
-- MAGIC           , src.completed_date_sk
-- MAGIC           , src.completed_date_ts
-- MAGIC           , src.fulfilment_duration_hours
-- MAGIC           , src.sla_days
-- MAGIC           , src.sla_breach
-- MAGIC         )
-- MAGIC         """
-- MAGIC     )
-- MAGIC     print("MERGE complete")

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### Step 5 — Python: advance the watermark
-- MAGIC
-- MAGIC Only after a **successful** MERGE. If you advance first and MERGE fails, you can skip changes forever.

-- COMMAND ----------

-- MAGIC %python
-- MAGIC PIPELINE = "gold_fact_sar_request"
-- MAGIC
-- MAGIC if cdf_skip:
-- MAGIC     print("Skipped — watermark unchanged")
-- MAGIC else:
-- MAGIC     spark.sql(
-- MAGIC         f"""
-- MAGIC         UPDATE gold.etl_watermarks
-- MAGIC         SET last_version = {int(cdf_end)},
-- MAGIC             updated_at = current_timestamp()
-- MAGIC         WHERE pipeline_name = '{PIPELINE}'
-- MAGIC         """
-- MAGIC     )
-- MAGIC     print(f"Watermark advanced to {int(cdf_end)}")

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ### Step 6 — Prove + scheduling design note
-- MAGIC
-- MAGIC 1. Re-run Steps 3–5 **without** a new Silver change → should print “No new Delta versions”.
-- MAGIC 2. Confirm the Gold row you updated in Step 2.
-- MAGIC 3. Write 5–8 sentences for your mentor covering:
-- MAGIC    - **What** runs (this notebook / Job task)
-- MAGIC    - **When** (e.g. nightly after Silver refresh)
-- MAGIC    - **Watermark** (`gold.etl_watermarks.last_version`)
-- MAGIC    - **Cost** (scheduled job + auto-terminate — not an always-on stream)
-- MAGIC    - **Rerun safety** (`MERGE` on `request_id`)

-- COMMAND ----------

-- TODO: SELECT the request_id you updated — confirm Gold measures / status_sk changed
-- SELECT * FROM gold.fact_sar_request WHERE request_id = '<your id>';

SELECT * FROM gold.etl_watermarks
WHERE pipeline_name = 'gold_fact_sar_request';

-- COMMAND ----------

-- MAGIC %md
-- MAGIC #### Scheduling design note (fill in)
-- MAGIC
-- MAGIC - Trigger / cadence: *TODO*
-- MAGIC - Watermark location: *TODO*
-- MAGIC - Failure / retry behaviour: *TODO*
-- MAGIC - Why not a continuous stream here: *TODO*

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Stretch — SCD Type 2 `dim_officer`
-- MAGIC
-- MAGIC Add `effective_from`, `effective_to`, `is_current`. Show history after a simulated role change.

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.dim_officer_scd2 AS ...
-- TODO: MERGE / INSERT pattern for a role change demo

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Stretch — accumulating snapshot fact (design + optional build)
-- MAGIC
-- MAGIC One row per request with milestone dates (submitted, in progress, fulfilled, …). Justify grain and update strategy to your mentor.

-- COMMAND ----------

-- TODO: CREATE OR REPLACE TABLE gold.fact_sar_request_snapshot AS ...
--       OR write design notes in a comment block if deferring implementation
