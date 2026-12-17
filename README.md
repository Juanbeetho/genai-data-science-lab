# Generative AI for Data Science — Prompt Engineering Lab

![Python](https://img.shields.io/badge/Python-3.9%2B-3776AB?logo=python&logoColor=white)
![Jupyter](https://img.shields.io/badge/Jupyter-Notebook-F37626?logo=jupyter&logoColor=white)
![pandas](https://img.shields.io/badge/pandas-2.x-150458?logo=pandas&logoColor=white)
![SQL](https://img.shields.io/badge/SQL-SQLite-003B57?logo=sqlite&logoColor=white)

This lab works through three real-world data science scenarios, using **generative AI to write code**. The focus is on how **different prompting strategies produce different solutions**. For each scenario, I compare a naive prompt with an engineered prompt, review and test the AI's first output, refine it with follow-up prompts, and document the final working solution.

> **Author:** [Beauvais Juan Antonio Gamaliel] · **Course:** Generative AI for Data Science · **Date:** December 2026

---

## Table of Contents
- [Scenarios](#scenarios)
- [Key Results](#key-results)
- [Methodology](#methodology)
- [Repository Structure](#repository-structure)
- [How to Run](#how-to-run)
- [Notes on Data and AI Use](#notes-on-data-and-ai-use)

---

## Scenarios

| # | Scenario | Business question | Notebook |
|---|----------|-------------------|----------|
| 1 | **Retail Inventory Analysis** | Which items are slow-moving, and which will run out before the next delivery? | [01_retail_inventory_analysis.ipynb](notebooks/01_retail_inventory_analysis.ipynb) |
| 2 | **Website Analytics Debug** | Why does the dashboard show bounce rates over 100% and negative session times? | [02_website_analytics_debug.ipynb](notebooks/02_website_analytics_debug.ipynb) |
| 3 | **Customer Segmentation Query** | Who are the active, high-value customers, and what preferences do they share? | [03_customer_segmentation_query.ipynb](notebooks/03_customer_segmentation_query.ipynb) |

Each notebook follows the same structure:

1. **Your Prompt**: a naive baseline vs. an engineered prompt (role, context, schema, constraints, output format)
2. **Generated Code**: the AI's first version, with my code review
3. **Follow-up Prompts**: the refinements and why each was needed
4. **Final Solution**: tested, documented, working code with visualizations
5. **Discussion**: answers to the scenario's discussion questions

---

## Key Results

### 1. Retail Inventory Analysis
- Calculates **30-day and annualized turnover**, **days of supply**, **reorder points** (lead time + safety stock) and a **4-level stockout risk**.
- Slow-moving items are judged **relative to their own category**, with a separate **dead-stock** flag.
- Input validation flags bad dates, negative stock, missing values and duplicates **without silently dropping rows**.

![Inventory dashboard](images/01_inventory_dashboard.png)

### 2. Website Analytics Debug
- **Root cause:** every metric was computed per **log row** instead of per **session**, and session time summed **client-reported durations** that contained clock and time-zone errors.
- **Fix:** session-level metrics, **timezone-aware UTC** timestamps, a data-quality report, and assertions that fail on impossible values.
- **Result:** bounce rate goes from an impossible **216% → 50.1%**, with **0 negative sessions** (previously 186).

![Engagement summary](images/02_engagement_summary.png)

### 3. Customer Segmentation Query
- A CTE-based SQL query: **active users** (last 30 days) → **top 20% by net spend** (tie-safe `CUME_DIST`) → **preference trends with lift**.
- Sargable, **timestamp-safe date filters** (half-open ranges), with users who have no preferences kept as `'not set'`.
- Validated against an **independent pandas calculation**. Optimization was **measured with `EXPLAIN QUERY PLAN`**: about **3–4× faster** after the second optimization round.
- Final SQL query: [`sql/customer_segmentation.sql`](sql/customer_segmentation.sql)

![Preference trends](images/03_preference_trends.png)

---

## Methodology

**Prompt engineering process**

| Step | How it was applied |
|------|--------------------|
| 1. Problem definition & scope | Wrote out the tasks and defined ambiguous metrics (e.g., "top 20% by spending") before prompting |
| 2. Context setting & framework | Gave the AI an expert **role**, the exact schema, data types and known data problems |
| 3. Initial prompt construction | Role + context + tasks + constraints + output format |
| 4. Refinement & testing | Ran the AI's code on deliberately messy data; documented every issue found |
| 5. Iteration & optimization | Targeted follow-up prompts, then re-tested |

**Code generation process:** requirement analysis → small single-purpose functions → iterative generation → `assert`-based tests → refinement and optimization.

**Main lessons**
- The AI only handles the edge cases you **name** in the prompt.
- Asking the AI to **explain the bug before fixing it** led to root-cause fixes instead of hidden symptoms.
- AI-generated code and "optimizations" **must be tested and measured**. Every scenario needed at least one human-found correction.

The full discussion answers are in [`docs/discussion.md`](docs/discussion.md).

---

## Repository Structure

```
genai-data-science-lab/
├── README.md                     # Project overview (this file)
├── requirements.txt              # Python dependencies
├── .gitignore
├── notebooks/
│   ├── 01_retail_inventory_analysis.ipynb
│   ├── 02_website_analytics_debug.ipynb
│   └── 03_customer_segmentation_query.ipynb
├── sql/
│   └── customer_segmentation.sql   # Final SQL query + indexes
├── images/                       # Charts shown in this README
│   ├── 01_inventory_dashboard.png
│   ├── 02_engagement_summary.png
│   └── 03_preference_trends.png
└── docs/
    └── discussion.md             # Discussion questions and answers
```

---

## How to Run

```bash
# 1. Clone the repository
git clone https://github.com/<Juanbeetho>/genai-data-science-lab.git
cd genai-data-science-lab

# 2. Create and activate a virtual environment
python -m venv .venv
# Windows:      .venv\Scripts\activate
# macOS/Linux:  source .venv/bin/activate

# 3. Install the dependencies
pip install -r requirements.txt

# 4. Open the notebooks (or open them in VS Code with the Jupyter extension)
jupyter notebook notebooks/
```

Run each notebook with **Restart & Run All**. Each one ends with a test cell that prints `All tests passed ✅`. No database server is needed: Scenario 3 uses Python's built-in `sqlite3`.

---

## Notes on Data and AI Use

- **All data is synthetic.** Each notebook generates its own reproducible sample data (fixed random seeds), with data-quality problems injected deliberately (missing values, bad dates, duplicates, time-zone errors, refunds) to test the validation logic. The business findings illustrate the method; they are not real insights.
- **Generative AI** was used to draft the code, as required by the lab. All prompts, AI outputs, follow-ups and my own corrections are documented in the notebooks.
- Scenario 3 uses standard SQL (CTEs, window functions, `CASE WHEN`). Date functions such as `date(x, '-30 days')` are SQLite syntax, and the query is executed and tested in the notebook.
