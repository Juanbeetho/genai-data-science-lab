# Discussion — Prompt Comparison & Best Practices

Answers to the discussion questions for each scenario. Full details, code and evidence are in the [notebooks](../notebooks/).

### Scenario 1 — Retail Inventory Analysis

**My prompt approach:** I compared a one-line naive prompt with an engineered prompt that gave the AI an **agentic role** ("senior retail inventory analyst and Python data engineer"), the exact schema **with units and types**, the 4 tasks, and explicit constraints: a fixed `as_of_date` instead of `datetime.now()`, no silent row drops, explicit division-by-zero handling, and thresholds as parameters. I then used 3 follow-up prompts to fix what I found when I tested the code.

**1. Date calculations:** The naive prompt subtracted `datetime.now()` from a column it never converted to datetime, so it crashes on string dates and gives different answers every run. My engineered prompt got an `as_of_date` parameter, but v1 still never parsed `last_restock_date` and crashed in `pd.to_timedelta` when sales were zero (infinite days to stockout). The final version uses `pd.to_datetime(errors="coerce")` + `.normalize()`, flags future and unparseable dates, and returns `NaT` when no stockout is expected.

**2. Visualizations:** naive = one histogram; v1 = a bar chart of average turnover by category. After I described the *audience* (a store manager) and the decision each chart should support, I got a 2×2 dashboard. The most useful chart is a **days-until-stockout vs. supplier-lead-time scatter with a y = x line**: everything below the line runs out before the next delivery could arrive.

**3. Error handling:** `TypeError`/`ValueError` for bad input, a data-quality report (missing values, bad dates, negative stock, duplicate IDs) that **flags rows instead of dropping them**, `NaN` instead of `inf`, an "Unknown (missing data)" risk level so missing stock is never reported as "Low risk", and `assert`-based unit tests on hand-calculated rows.

**Best-practice takeaway:** the AI only handles edge cases you **name**. "Handle dates properly" did nothing; listing the failure modes (string dates, future dates, zero sales) did. And you still have to run the code, because the AI's v1 crashed on realistic data.

### Scenario 2 — Website Analytics Debug

**My prompt approach:** I gave the AI the **full broken code**, the **two symptoms**, the **grain of the data** (one row per event, not per session) and the known tracking problems (retries, clock skew, -1 sentinels). Most importantly, I asked it to **explain each bug before fixing it**. I reproduced the bug on sample logs first: the dashboard-style bounce rate came out at **216%**, and **186 sessions had negative total time**.

**1. Error identification:** A naive "fix it" prompt just clamped bounce to ≤ 1 and clipped durations at 0. That **hides the symptoms**, and the numbers stay wrong while looking plausible. The engineered prompt found the root cause: every metric was computed at the **wrong unit of analysis**. `apply(lambda x: x == 1)` runs per *row*, `sum()` returned a Series instead of an average, `pages_per_session` averaged 0/1 flags (so it can never exceed 1), and the device table counted events, not unique sessions. The negative times came from **client-reported durations** with timezone/clock errors.

**2. Validation:** dedup of retried events (counted in a report), device normalization (`"Mobile "` → `"mobile"`), `page_views ∈ {0,1}`, trusted dwell only when `0 ≤ d ≤ 30 min`, plus **assertions on the outputs** (`0 ≤ bounce ≤ 1`, no negative durations, device sessions add up to the total), so impossible results fail loudly.

**3. Time handling:** timestamps parsed as **timezone-aware UTC** (`utc=True, format="ISO8601"`), because mixed `Z` and `-05:00` offsets broke the AI's first fix. Session duration is now computed from timestamps (first event to the later of the last event and the last page's end), capped at 4 h. My unit tests caught two subtle bugs in the AI's version: heartbeats were **double-counted**, and `groupby().last()` **skips NaN**, so it silently used an earlier page's dwell time. Corrected result: **50.1% bounce, ~2.1 pages/session, median session ~50 s**.

**Best-practice takeaway:** when debugging with AI, give it the **data grain and the symptoms**, ask for **root-cause explanations first**, and reproduce the bug yourself so you can prove the fix works.

### Scenario 3 — Customer Segmentation Query

**My prompt approach:** "Top 20% by spending" is ambiguous, so I **defined every metric in the prompt**: active = login within 30 days of an `as_of_date` and not in the future; spending = **net** (refunds are negative) over the trailing 365 days; top 20% = **of active users**. I gave the full schema with types, required CTEs and sargable dates, and asked for two outputs (the customer list and preference trends with **lift**). Then I asked the AI to **explain** the query and to **optimize** it, and I **measured** both versions.

**1. Percentiles:** the naive prompt used `LIMIT (SELECT COUNT(*) * 0.2 FROM user_activity)`: 20% of *all* users instead of active users, with tied spenders cut arbitrarily at the limit. v1 used `NTILE(5)`, which **splits tied spenders across buckets** (my tie test: three users who each spent $300 ended up in quintiles 2 and 3). Final: `CUME_DIST() OVER (ORDER BY total_spend DESC) <= 0.20`, which is tie-safe and deterministic. To report a dollar threshold, take `MIN(total_spend)` of the high-value group.

**2. Date filtering:** naive `julianday('now') - julianday(col) <= 30` is non-sargable (no index use) and not reproducible. v1 used `BETWEEN … AND date('now')` on a **date-time** column, which silently drops the last day's transactions (212 rows in my test), and it had no upper bound, so 40 future-dated logins counted as active. Final: a parameterized date; inclusive bounds on the DATE column; a **half-open range** (`>= start AND < date(as_of, '+1 day')`) on the date-time column.

**3. Optimization (CTE vs subquery):** CTEs make each step readable and testable, and both queries reuse them. The interesting part: **the AI's first optimization (indexes) gave no speedup when I measured it**. `EXPLAIN QUERY PLAN` still showed a full scan of transactions, and a nested-subquery version was faster. When I gave the plan back to the AI, it forced the join to start from the small active-user set. That turned the scan into an index range lookup and made the CTE version **~3–4× faster** with identical results. So the difference was **join order, not CTE vs. subquery syntax**. I also cross-checked every SQL number with an independent pandas calculation.

**Best-practice takeaway:** define ambiguous business metrics *before* prompting, and never accept an AI "optimization" without `EXPLAIN` and a timing.
