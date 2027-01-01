# Databricks notebook source
# MAGIC %md
# MAGIC # 01 — Bronze ingest (Phase 1)
# MAGIC
# MAGIC Spec: [phase-1-bronze-ingestion.md](../../../docs/developer/project-b/exercises/phase-1-bronze-ingestion.md)
# MAGIC
# MAGIC Fill the TODOs. Do **not** cleanse business quality here.
# MAGIC
# MAGIC One Delta table per source under `{CATALOG}.bronze.*` with audit columns on every table.

# COMMAND ----------

from pyspark.sql import functions as F
import uuid

CATALOG = "sar_sandbox_<you>"
LANDING = "abfss://landing@<storage_account>.dfs.core.windows.net/"
BATCH_ID = str(uuid.uuid4())

spark.sql(f"CREATE SCHEMA IF NOT EXISTS {CATALOG}.bronze")
spark.sql(f"USE CATALOG {CATALOG}")

# COMMAND ----------

def with_raw_payload(df, cols=None):
    """Re-serialize business columns to JSON string (CSV / parsed JSON array rows)."""
    cols = cols or df.columns
    return df.withColumn("_raw_payload", F.to_json(F.struct(*[F.col(c) for c in cols])))


def with_audit(df, batch_id: str, source_path: str | None = None):
    """Add bronze audit columns.

    Unity Catalog does not support ``input_file_name()`` (UC_COMMAND_NOT_SUPPORTED).
    For single-file batch loads, pass ``source_path=`` explicitly.
    For multi-file / Auto Loader reads, use ``_metadata.file_path`` (included by spark.read).

    Call ``with_raw_payload`` *before* ``with_audit`` so audit cols are not in the payload.
    """
    if source_path is not None:
        source_col = F.lit(source_path)
    elif "_metadata" in df.columns:
        source_col = F.col("_metadata.file_path")
    else:
        raise ValueError(
            "Pass source_path= for single-file loads, or read with spark.read so "
            "_metadata is available — do not use input_file_name() on Unity Catalog."
        )
    return (
        df.withColumn("_source_file", source_col)
        .withColumn("_ingested_at", F.current_timestamp())
        .withColumn("_batch_id", F.lit(batch_id))
    )

# COMMAND ----------

# MAGIC %md
# MAGIC ## 1. Officers (`bronze.officers`)
# MAGIC
# MAGIC Source: `raw/reference/officers.csv` — small CSV reference file (~4 rows).
# MAGIC
# MAGIC `_raw_payload`: re-serialize with `with_raw_payload` after `read.csv`.

# COMMAND ----------

officers_path = f"{LANDING}raw/reference/officers.csv"

# TODO: read CSV with header
# officers = spark.read.format("csv").option("header", "true").load(officers_path)
# TODO: officers = with_raw_payload(officers)
# TODO: bronze_officers = with_audit(officers, BATCH_ID, source_path=officers_path)
# TODO: write Delta to f"{CATALOG}.bronze.officers" — choose overwrite vs append (idempotency)

# COMMAND ----------

# MAGIC %md
# MAGIC ## 2. SAR requests (`bronze.sar_requests`)
# MAGIC
# MAGIC Source: `raw/sar_requests/requests_2024.json` — **JSON array** file (~120 objects).
# MAGIC
# MAGIC - Use `.option("multiLine", "true")` — this is **not** JSONL.
# MAGIC - `_raw_payload`: re-serialize with `with_raw_payload` (not byte-identical to source).
# MAGIC - Do **not** drop nulls, fix enums, or rename `requestor_id` / `requester_id` yet.

# COMMAND ----------

requests_path = f"{LANDING}raw/sar_requests/requests_2024.json"

# TODO: read JSON array
# requests = spark.read.option("multiLine", "true").json(requests_path)
# TODO: requests = with_raw_payload(requests)
# TODO: bronze_requests = with_audit(requests, BATCH_ID, source_path=requests_path)
# TODO: write Delta to f"{CATALOG}.bronze.sar_requests"
# Sanity check: expect ~120 rows — spark.table(f"{CATALOG}.bronze.sar_requests").count()

# COMMAND ----------

# MAGIC %md
# MAGIC ## 3. Status events (`bronze.status_events`)
# MAGIC
# MAGIC Source: `raw/events/status_events.csv` — CSV (~102 rows).
# MAGIC
# MAGIC `_raw_payload`: re-serialize with `with_raw_payload` after `read.csv`.

# COMMAND ----------

events_path = f"{LANDING}raw/events/status_events.csv"

# TODO: read CSV with header
# events = spark.read.format("csv").option("header", "true").load(events_path)
# TODO: events = with_raw_payload(events)
# TODO: bronze_events = with_audit(events, BATCH_ID, source_path=events_path)
# TODO: write Delta to f"{CATALOG}.bronze.status_events"

# COMMAND ----------

# MAGIC %md
# MAGIC ## 4. API access logs (`bronze.api_access_logs`)
# MAGIC
# MAGIC Source: `raw/logs/api_access.jsonl` — **JSONL** (one JSON object per line, ~200 rows).
# MAGIC
# MAGIC - Read as **text** first; keep each line as `_raw_payload` (byte-faithful).
# MAGIC - Then parse with `from_json` — do **not** use the JSON-array pattern here.

# COMMAND ----------

logs_path = f"{LANDING}raw/logs/api_access.jsonl"

# TODO: define a schema (or infer from a sample line) for from_json
# logs_schema = "timestamp STRING, request_id STRING, method STRING, path STRING, status_code INT, latency_ms INT, error_code STRING"
# TODO: read text lines and parse
# lines = spark.read.text(logs_path).withColumnRenamed("value", "_raw_payload")
# logs = lines.withColumn("record", F.from_json(F.col("_raw_payload"), logs_schema)).select("record.*", "_raw_payload")
# TODO: bronze_logs = with_audit(logs, BATCH_ID, source_path=logs_path)
# TODO: write Delta to f"{CATALOG}.bronze.api_access_logs"

# COMMAND ----------

# MAGIC %md
# MAGIC ## Idempotency experiment
# MAGIC
# MAGIC 1. `COUNT(*)` on `bronze.sar_requests`
# MAGIC 2. Re-run this notebook
# MAGIC 3. `COUNT(*)` again — fix if doubled; document your write mode / mechanism

# COMMAND ----------

# spark.table(f"{CATALOG}.bronze.sar_requests").count()

# COMMAND ----------

# MAGIC %md
# MAGIC ## Micro-batches (guided)
# MAGIC
# MAGIC Slice requests by `created_at` month and load with distinct `_batch_id` values.

# COMMAND ----------

# TODO: best-effort parse created_at; group by year-month; write per month

# COMMAND ----------

# MAGIC %md
# MAGIC ## Stretch — Auto Loader
# MAGIC
# MAGIC Use checkpoints under the checkpoints external location + [`99_simulate_arrivals.py`](./99_simulate_arrivals.py).
# MAGIC
# MAGIC On Unity Catalog, use `col("_metadata.file_path")` for `_source_file` — not `input_file_name()`.
# MAGIC Do **not** include `requests_2024_tail_truncated.json` in the main load — handle corrupt files in the stretch.
