# Mentor — Phase 3 Gold

Developer: [phase-3-gold-dimensional-model.md](../../developer/project-b/exercises/phase-3-gold-dimensional-model.md)

**Ask:** Kimball star with declared grains; facts + dims; naming conventions.

## Concepts they should explain unprompted

Grain; fact vs dim; surrogate vs natural key; conformed dim; SCD types (at least 1 vs 2).

## Acceptance rubric

| Level | Looks like |
|-------|------------|
| **Strong** | Written grains; dims + 3 facts; naming; Q1–6 join sketches; CDF/MERGE attempt or clear design; SCD2 or accumulating snapshot stretch |
| **Adequate** | Star exists; grains mostly right; can answer ≥2 questions via joins |
| **Not yet** | Undeclared grain; officer name on fact as only “model”; silver copied and renamed |

## Expected shapes

- `dim_officer` ~ 4 rows (unless SCD2 history grows)
- `dim_date` ~ one row per calendar day in the data span (order of hundreds for 2024–2025), not “only days with activity”
- Facts only from **clean** silver (no quarantined requests)

## Guiding `dim_date` (common stuck point)

Engineers often try to **build the calendar only from distinct dates in facts**. Steer them toward a **generated calendar** that covers the full range, so time-series joins and empty days still work.

**Teaching flow**

1. Ask: “Is `dim_date` a source extract or a warehouse calendar?” (Answer: generated / conformed calendar.)
2. Ask them to find **min/max** dates from **parsed** Silver timestamps (`created_at_ts`, event/log timestamps) — not raw mixed-format strings.
3. Prompt the Databricks pattern: `sequence(min_date, max_date, INTERVAL 1 DAY)` + `explode` → one row per day.
4. Agree a **surrogate key** convention before they write facts. Prefer `date_sk = CAST(date_format(calendar_date, 'yyyyMMdd') AS INT)` — easy to derive from fact timestamps and readable in reviews. Hash / `row_number` is acceptable if they document it.
5. Check they add reporting helpers (`year_num`, `month_num`, `day_name`, `is_weekend`, etc.) and that **all three facts** reuse the same `dim_date` (conformed).

**If they are stuck — tiered prompts**

1. “Write a temp view of the earliest and latest dates across requests, events, and logs.”
2. “How would you fill every day between those two dates without listing them by hand?”
3. Hint SQL keywords only: `sequence`, `explode`, `date_format(..., 'yyyyMMdd')`.
4. Only if still blocked: sketch the CTE shape (bounds → explode sequence → select attributes) — do not paste a full finished table.

**Sandbox range note:** Seed data spans roughly **2024 into early 2025**. A hard-coded `2024-01-01`–`2025-12-31` calendar is OK for demos; prefer **dynamic bounds from Silver** once timestamps are clean.

**Red flags for `dim_date`**

- Only distinct event dates (gaps in the calendar)
- Joining facts on string timestamps instead of `date_sk` / `calendar_date`
- Separate date tables per fact (“`request_dates`”, “`log_dates`”) instead of one conformed dim
- Building `dim_date` from Bronze raw strings before Silver parse/quarantine is stable

## Red flags

- Undeclared grain
- Degenerate mess: everything in one wide table called `fact`
- Joining to bronze for “convenience”

## Tiered hints

1. “Say the grain sentence before CREATE TABLE.”
2. “Which attributes change slowly and are shared across facts?”
3. “SCD2 needs effective dating / current flag — show a role change.”
4. For date dim: see [Guiding `dim_date`](#guiding-dim_date-common-stuck-point) above.

## Model answers

1. Grain example: “one row per SAR request (current state) as of load.”
2. Officer name on dim — facts stay numeric/keys; names change independently.
3. SCD2 when history of role/attribute matters for as-of analysis.
4. **`dim_date`:** generate a continuous calendar (sequence/explode) over Silver min–max dates; use a stable `date_sk` (e.g. `yyyyMMdd`); join facts on the **date part** of event timestamps.

## Stretch assessment

Prefer a clear accumulating-snapshot design note over a half-broken SCD2 implementation.
