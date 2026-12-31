# Nursing Home Staffing in the U.S., 2025

An end-to-end analysis of nursing home staffing using public data from the Centers for Medicare & Medicaid Services (CMS). SQL (SQLite, via DBeaver) handles the cleaning and analysis, and Tableau Public presents the results.

**Live dashboard:** [Nursing Home Staffing 2025 on Tableau Public](https://public.tableau.com/app/profile/brandon.haskins/viz/NursingHomeStaffing2025/NursingHomeStaffing2025Dashboard)

[![Dashboard preview](tableau/dashboard.png)](https://public.tableau.com/app/profile/brandon.haskins/viz/NursingHomeStaffing2025/NursingHomeStaffing2025Dashboard)

## Questions

1. Which states fall furthest short of CMS's expected nurse staffing?
2. Which day of the week is staffing lowest, and by how much?
3. How do staffing and turnover differ by ownership type (for-profit, non-profit, government)?

## Key findings

### Weekends are the weakest days

- Nationally, staffing is lowest on **Sunday (3.30 nurse hours per resident per day)** and **Saturday (3.35)**. Monday to Friday runs 3.86 to 3.99, so weekends average roughly 0.6 hours less per resident than weekdays.
- Sunday is the lowest-staffed day in every one of the 52 states and territories in the data (50 states, DC and Puerto Rico).
- The weekend drop ranges from 12.0% (Florida) to 22.2% (Puerto Rico) across the 52 states and territories. The largest drops are in Puerto Rico, Mississippi (21.3%), Alabama (21.1%), Arkansas and Louisiana (19.6% each); the smallest are in Florida, California (12.3%) and Maine (12.6%).

### Some states fall well short of expected staffing

"Expected" is CMS's case-mix measure, which adjusts for how much care a facility's residents need. Gaps are weighted by residents.

- **Illinois** has the largest shortfall: 3.27 reported hours against 4.69 expected (-1.42), with 81.3% of its facilities below expected.
- Indiana (-0.54), Ohio (-0.54), Texas (-0.50) and West Virginia (-0.50) follow. In Texas, 80.5% of facilities are below expected.
- Illinois also has the highest expected figure of any state (4.69, against 4.22 in Kentucky, the next highest), so part of its gap reflects a high benchmark and not only low staffing. Reported and expected hours for every state are in `exports/state_summary.csv`.

### For-profit homes are the only ownership group below expected staffing on average

| Ownership | Facilities | Reported hrs | Expected hrs | Gap | % of facilities below expected | Avg. turnover |
|---|---|---|---|---|---|---|
| For-profit | 10,643 | 3.62 | 3.93 | **-0.31** | 63.3% | 47.1% |
| Government | 893 | 4.18 | 3.61 | +0.57 | 36.3% | 44.0% |
| Non-profit | 2,752 | 4.21 | 3.67 | +0.54 | 20.0% | 41.1% |

**How to read the table:** the gap is the group's resident-weighted average (reported minus expected hours). "% of facilities below expected" counts each facility once. A group can be above expected on average while some of its facilities fall below, as in non-profit homes, where the average gap is +0.54 hours but 20.0% of facilities are still below expected.

On reported hours alone (no benchmark), for-profit homes are also lowest. These are descriptive differences: the groups differ in size, location and residents' needs, and this analysis does not show that ownership causes them.

## Data

| Dataset | Source | Used for |
|---|---|---|
| Payroll-Based Journal (PBJ) Daily Nurse Staffing, Q1-Q4 2025 | [data.cms.gov](https://data.cms.gov) | Daily staffing hours and resident census per facility, submitted by nursing homes from payroll records (about 5.3 million rows) |
| Provider Information (Aug 2026 snapshot) | [data.cms.gov/provider-data/dataset/4pq5-n9py](https://data.cms.gov/provider-data/dataset/4pq5-n9py) | Ownership type, location, expected (case-mix) hours, reported hours, turnover |

The two are joined on the CMS Certification Number (`PROVNUM` in PBJ, `CMS Certification Number (CCN)` in Provider Information).

## Method

1. **Load raw data.** Each CSV is loaded as-is into SQLite with DBeaver's import wizard. ID columns (CCN, ZIP, county codes) are forced to text so leading zeros survive, and the hours columns are stored as decimals.
2. **Explore.** Checks for date coverage, duplicate facility-days, unmatched facilities and missing census (`sql/00_exploration.sql`).
3. **Clean.** `sql/02_cleaning.sql` builds `clean_pbj` from the raw table. It removes 2,140 facility-days with a census of zero, converts dates, and totals nurse hours.
4. **Analyze.** `sql/03_analysis.sql` answers the three questions, plus a robustness check on extreme values (the robustness queries read `facility_summary`, which step 5 builds, so run `04` before them).
5. **Prepare dashboard tables.** `sql/04_dashboard_data.sql` builds one table per dashboard view and the CSVs in `exports/`.
6. **Visualize.** The Tableau workbook reads the exported CSVs.

**Definitions**

- **Total nurse hours** = RN (director of nursing + RN admin + RN) + LPN (LPN admin + LPN) + aides (CNA + nurse aide in training + medication aide), including employee and contract hours.
- **Hours per resident per day** = sum of nurse hours divided by sum of resident census. Facilities and days are weighted by residents, so a small home does not count the same as a large one.
- **Weekend** = Saturday and Sunday.
- **Gap** = reported hours minus expected (case-mix) hours per resident per day, from Provider Information.
- A national sanity check: the overall average is 3.76 hours per resident per day, in line with CMS's published national figures.

## Limitations

- **Time periods differ.** Day-of-week figures come from 2025 PBJ data. Ownership, expected hours, reported hours and turnover come from the August 2026 Provider Information snapshot.
- **Unmatched facilities.** 94 facilities in PBJ are not in Provider Information (likely closures or changed IDs). They are included in the day-of-week analysis and excluded from the gap and ownership analyses. 99 facilities in Provider Information have no PBJ data and are blank in the weekday/weekend views.
- **Missing staffing data.** 402 facilities (2.7%) have no reported staffing hours in Provider Information and are excluded from the gap analysis. Turnover is available for 10,025 for-profit, 806 government and 2,566 non-profit facilities.
- **Guam** (one facility, no PBJ data) is excluded from state-level views.
- **"Expected" is modeled.** It comes from CMS's case-mix adjustment, and it is higher for for-profit homes (3.93) than for the other groups (about 3.6), which makes their gap look larger. Reported hours are shown next to it in the table above for that reason.
- **Extreme values are kept.** A few specialty or hospital-based units report staffing more than 5 hours per resident above expected (the maximum is 13.1). As a check, excluding facilities beyond that cutoff changes Alaska's gap by 0.28 hours and no other state's by more than 0.11, and the states with the largest shortfalls are unaffected. The same check on the ownership groups leaves the finding intact: gaps become -0.31 (for-profit), +0.50 (government) and +0.53 (non-profit). The 5-hour cutoff is a test, not a cleaning rule.
- **Averages differ in weighting.** Staffing figures are weighted by residents. Turnover is a simple average across facilities.
- **Small states.** State figures for states with few facilities can swing on a single home.
- **Descriptive only.** This analysis shows where and when staffing is lower, not why.

## Repository structure

```
sql/
  00_exploration.sql      sanity checks on the raw tables
  02_cleaning.sql         builds clean_pbj from raw PBJ data
  03_analysis.sql         analysis queries and robustness checks
  04_dashboard_data.sql   builds the tables exported for Tableau
exports/                  CSVs the Tableau workbook reads (state_weekday.csv is not used by the published dashboard)
tableau/                  workbook (.twbx) and dashboard preview image
data/                     raw downloads (not committed; see below)
```

## Reproduce

1. Download the four PBJ Daily Nurse Staffing files for 2025 and the Provider Information file from the links above, and save them in a `data/` folder. Provider Information is refreshed regularly, so a new download will differ from the August 2026 snapshot used here.
2. In DBeaver, create a SQLite database and import each CSV (PBJ files into one table named `raw_pbj_2025`, Provider Information into `raw_provider_info`). Set `PROVNUM`, CCN, ZIP and county code columns to **TEXT**, and the `Hrs_` columns to **REAL**.
3. Run the scripts in `sql/` in this order: `02_cleaning.sql`, `04_dashboard_data.sql`, then `03_analysis.sql` (its robustness checks read tables built by `04`).
4. Export the tables built by `04_dashboard_data.sql` as CSVs and connect the Tableau workbook to them.

## Data issues handled

- IDs such as `015009` were read as numbers, which drops leading zeros and breaks the join. They are stored as text.
- Some CMS facility IDs contain letters, so Tableau could not read the CCN as a number. The dashboard data carries a plain numeric `facility_id` instead.
- Blank values in Provider Information arrive as empty text, not NULL. The scripts check each value's type before using it.

## Tools

SQLite, DBeaver, Tableau Public, GitHub Desktop.
