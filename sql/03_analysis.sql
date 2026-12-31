-- 03_analysis.sql
-- Answers the three project questions and runs a robustness check.
-- Reads clean_pbj (built by 02_cleaning.sql) and, for the last two queries, facility_summary
-- (built by 04_dashboard_data.sql, so run that script before the robustness checks at the bottom).

-- ===== Day of week: which day is least staffed? (question 2) =====

-- National nurse hours per resident per day by weekday (0 = Sunday ... 6 = Saturday).
-- Sums hours and census first, so large facilities weigh more than small ones.
-- Result: Sun 3.30, Mon 3.89, Tue 3.99, Wed 3.99, Thu 3.95, Fri 3.86, Sat 3.35.
SELECT weekday_num,
       ROUND(SUM(total_nurse_hrs) / SUM(census), 2) AS hours_per_resident_day
FROM clean_pbj
GROUP BY weekday_num
ORDER BY weekday_num;

-- Lowest-staffed weekday in each state. ROW_NUMBER ranks the 7 days within each state from lowest
-- to highest hours per resident, and the final WHERE keeps rank 1.
-- Result: 52 rows (50 states, DC, PR). Lowest Sundays: PR 2.76, IL 2.91, TX 2.91.
WITH d AS (
    SELECT state, weekday_num,
           SUM(total_nurse_hrs) / SUM(census) AS hprd
    FROM clean_pbj
    GROUP BY state, weekday_num
),
r AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY state ORDER BY hprd) AS rk
    FROM d
)
SELECT state, weekday_num AS lowest_day, ROUND(hprd, 2) AS hprd
FROM r
WHERE rk = 1
ORDER BY hprd;

-- How many states have each weekday as their lowest day?
-- Result: Sunday (weekday 0) is the lowest day in all 52 states and territories (50 states, DC, PR).
WITH d AS (
    SELECT state, weekday_num,
           SUM(total_nurse_hrs) / SUM(census) AS hprd
    FROM clean_pbj
    GROUP BY state, weekday_num
),
r AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY state ORDER BY hprd) AS rk
    FROM d
)
SELECT weekday_num, COUNT(*) AS states
FROM r
WHERE rk = 1
GROUP BY weekday_num;

-- Weekend drop by state: weekend (Sat + Sun) vs. weekday (Mon-Fri) hours per resident, as a % drop.
-- A CASE inside SUM adds up only the matching days. weekday_num is TEXT, so it is compared as '0' and '6'.
-- Result: 52 rows. Largest drops: PR 22.2%, MS 21.3%, AL 21.1%, AR 19.6%, LA 19.6%, SD 19.2%.
WITH s AS (
    SELECT state,
        SUM(CASE WHEN weekday_num IN ('0','6') THEN total_nurse_hrs END)
          / SUM(CASE WHEN weekday_num IN ('0','6') THEN census END) AS weekend_hprd,
        SUM(CASE WHEN weekday_num NOT IN ('0','6') THEN total_nurse_hrs END)
          / SUM(CASE WHEN weekday_num NOT IN ('0','6') THEN census END) AS weekday_hprd
    FROM clean_pbj
    GROUP BY state
)
SELECT state,
       ROUND(weekday_hprd, 2) AS weekday_hprd,
       ROUND(weekend_hprd, 2) AS weekend_hprd,
       ROUND(100.0 * (weekday_hprd - weekend_hprd) / weekday_hprd, 1) AS pct_drop
FROM s
ORDER BY pct_drop DESC;

-- ===== State staffing gap: actual vs. expected hours (question 1) =====

-- Preview the staffing columns in Provider Information (reported vs. CMS case-mix expected hours).
-- Result: both columns sit side by side; Processing Date is 2026-08-01 on every row, so these figures
-- come from the Aug 2026 snapshot, not from the 2025 PBJ data.
SELECT "CMS Certification Number (CCN)" AS ccn,
       State,
       "Reported Total Nurse Staffing Hours per Resident per Day" AS reported_hprd,
       "Case-Mix Total Nurse Staffing Hours per Resident per Day" AS expected_hprd,
       "Processing Date"
FROM raw_provider_info
LIMIT 10;

-- How are the staffing values stored? typeof() shows real numbers vs. text. Blank cells arrive as empty
-- text, not NULL, so IS NULL would miss them.
-- Result: 14,288 facilities have numbers in both columns; 402 are blank text (no reported hours).
SELECT typeof("Reported Total Nurse Staffing Hours per Resident per Day") AS reported_type,
       typeof("Case-Mix Total Nurse Staffing Hours per Resident per Day") AS expected_type,
       COUNT(*) AS facilities
FROM raw_provider_info
GROUP BY 1, 2;

-- State gap = reported minus expected hours per resident per day, weighted by residents
-- (hours per resident x residents = total hours, then divided by total residents).
-- pct_facilities_below = share of a state's facilities staffing below their own expected level.
-- Result: 53 rows (includes Guam, 1 facility, which the dashboard excludes). Largest shortfalls:
-- IL -1.42 (81.3% of facilities below), IN -0.54, OH -0.54, TX -0.50 (80.5% below), WV -0.50.
WITH f AS (
    SELECT State AS state,
           "Average Number of Residents per Day" AS residents,
           "Reported Total Nurse Staffing Hours per Resident per Day" AS reported_hprd,
           "Case-Mix Total Nurse Staffing Hours per Resident per Day" AS expected_hprd
    FROM raw_provider_info
    WHERE typeof("Reported Total Nurse Staffing Hours per Resident per Day") IN ('real','integer')
      AND typeof("Case-Mix Total Nurse Staffing Hours per Resident per Day") IN ('real','integer')
      AND typeof("Average Number of Residents per Day") IN ('real','integer')
)
SELECT state,
       COUNT(*) AS facilities,
       ROUND(SUM(reported_hprd * residents) / SUM(residents), 2) AS reported_hprd,
       ROUND(SUM(expected_hprd * residents) / SUM(residents), 2) AS expected_hprd,
       ROUND((SUM(reported_hprd * residents) - SUM(expected_hprd * residents)) / SUM(residents), 2) AS gap_hprd,
       ROUND(100.0 * SUM(reported_hprd < expected_hprd) / COUNT(*), 1) AS pct_facilities_below
FROM f
GROUP BY state
ORDER BY gap_hprd;

-- ===== Ownership: staffing and turnover by ownership type (question 3) =====

-- What ownership labels exist? Result: 13 labels, all starting with 'For profit', 'Non profit' or
-- 'Government', so LIKE patterns can fold them into three groups (10,877 / 2,868 / 945 facilities = 14,690).
SELECT "Ownership Type", COUNT(*) AS facilities
FROM raw_provider_info
GROUP BY 1
ORDER BY 2 DESC;

-- Staffing gap and turnover by ownership group. The CASE folds the 13 labels into 3 groups.
-- Turnover is a simple average over facilities that have a turnover figure (the staffing columns
-- are weighted by residents).
-- Result: For-profit 10,643 facilities, reported 3.62 vs. expected 3.93 (gap -0.31, 63.3% below, turnover 47.1%);
-- Government 893, 4.18 vs. 3.61 (+0.57, 36.3%, 44.0%); Non-profit 2,752, 4.21 vs. 3.67 (+0.54, 20.0%, 41.1%).
-- Turnover is available for 10,025 / 806 / 2,566 facilities respectively.
WITH f AS (
    SELECT
        CASE
            WHEN "Ownership Type" LIKE 'For profit%' THEN 'For-profit'
            WHEN "Ownership Type" LIKE 'Non profit%' THEN 'Non-profit'
            WHEN "Ownership Type" LIKE 'Government%' THEN 'Government'
        END AS ownership,
        "Average Number of Residents per Day" AS residents,
        "Reported Total Nurse Staffing Hours per Resident per Day" AS reported_hprd,
        "Case-Mix Total Nurse Staffing Hours per Resident per Day" AS expected_hprd,
        "Total nursing staff turnover" AS turnover
    FROM raw_provider_info
    WHERE typeof("Reported Total Nurse Staffing Hours per Resident per Day") IN ('real','integer')
      AND typeof("Case-Mix Total Nurse Staffing Hours per Resident per Day") IN ('real','integer')
      AND typeof("Average Number of Residents per Day") IN ('real','integer')
)
SELECT ownership,
       COUNT(*) AS facilities,
       ROUND(SUM(reported_hprd * residents) / SUM(residents), 2) AS reported_hprd,
       ROUND(SUM(expected_hprd * residents) / SUM(residents), 2) AS expected_hprd,
       ROUND((SUM(reported_hprd * residents) - SUM(expected_hprd * residents)) / SUM(residents), 2) AS gap_hprd,
       ROUND(100.0 * SUM(reported_hprd < expected_hprd) / COUNT(*), 1) AS pct_facilities_below,
       ROUND(AVG(CASE WHEN typeof(turnover) IN ('real','integer') THEN turnover END), 1) AS avg_turnover_pct,
       SUM(typeof(turnover) IN ('real','integer')) AS facilities_with_turnover
FROM f
GROUP BY ownership
ORDER BY reported_hprd;

-- ===== Robustness check: extreme-gap facilities (needs facility_summary from 04_dashboard_data.sql) =====

-- Which facilities have the largest gaps in either direction? Result: all ten report staffing far ABOVE
-- expected (+6.9 to +13.1 hours per resident), led by Yakima Valley School (WA) at +13.09. Six have fewer
-- than 10 residents, and by name several look like specialty or hospital-based units.
SELECT provider_name, state, residents, reported_hprd, expected_hprd, gap_hprd
FROM facility_summary
WHERE gap_hprd IS NOT NULL
ORDER BY ABS(gap_hprd) DESC
LIMIT 10;

-- Do those extreme facilities move any state's gap? Compares each state's gap with and without facilities
-- more than 5 hours from expected. The 5-hour cutoff is a test, not a cleaning rule; the facilities stay in.
-- Result: 22 states have at least one. Alaska moves most (2.14 to 1.86, a 0.28 change), DE and WA by 0.11,
-- SD and NC by 0.05, all others by 0.02 or less. IL, IN, OH and TX are unaffected.
WITH base AS (
    SELECT state, residents, gap_hprd
    FROM facility_summary
    WHERE gap_hprd IS NOT NULL AND residents IS NOT NULL
)
SELECT state,
       SUM(CASE WHEN ABS(gap_hprd) > 5 THEN 1 ELSE 0 END) AS n_extreme,
       ROUND(SUM(gap_hprd * residents) / SUM(residents), 2) AS gap_all,
       ROUND(SUM(CASE WHEN ABS(gap_hprd) <= 5 THEN gap_hprd * residents END)
           / SUM(CASE WHEN ABS(gap_hprd) <= 5 THEN residents END), 2) AS gap_without
FROM base
GROUP BY state
HAVING n_extreme > 0
ORDER BY ABS(gap_all - gap_without) DESC;

-- Spread of weekend drops across states. Result: 12.0% (FL) to 22.2% (PR); smallest FL 12.0, CA 12.3, ME 12.6;
-- largest PR 22.2, MS 21.3, AL 21.1.
SELECT 'smallest' AS which, state, weekend_drop_pct
FROM (SELECT state, weekend_drop_pct FROM state_summary ORDER BY weekend_drop_pct ASC LIMIT 3)
UNION ALL
SELECT 'largest', state, weekend_drop_pct
FROM (SELECT state, weekend_drop_pct FROM state_summary ORDER BY weekend_drop_pct DESC LIMIT 3);

-- Do extreme-gap facilities change the ownership picture? Same 5-hour cutoff as the state check above.
-- Result: gap with / without extremes: For-profit -0.31 / -0.31, Government 0.57 / 0.50, Non-profit 0.54 / 0.53.
SELECT ownership,
       ROUND(SUM(gap_hprd * residents) / SUM(residents), 2) AS gap_all,
       ROUND(SUM(CASE WHEN ABS(gap_hprd) <= 5 THEN gap_hprd * residents END)
           / SUM(CASE WHEN ABS(gap_hprd) <= 5 THEN residents END), 2) AS gap_without_extremes
FROM facility_summary
WHERE gap_hprd IS NOT NULL AND residents IS NOT NULL AND ownership IS NOT NULL
GROUP BY ownership;