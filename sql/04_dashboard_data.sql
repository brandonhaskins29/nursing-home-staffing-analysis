-- 04_dashboard_data.sql
-- Builds the tables behind the Tableau dashboard. Each one is exported to a CSV in exports/
-- (DBeaver: Export Data -> CSV, with "Format numbers" off and an empty NULL string).
-- Run after 02_cleaning.sql (needs clean_pbj). The robustness checks at the end of 03_analysis.sql
-- read facility_summary, so run this script before them.

-- ===== facility_summary: one row per facility (feeds the facility map) =====
-- Starts from Provider Information so all 14,690 facilities stay, then LEFT JOINs each facility's 2025
-- weekday and weekend staffing from clean_pbj. The 99 facilities with no PBJ data get blank weekday/weekend values.
-- Source mix: ownership, location, expected hours, gap and turnover come from the Aug 2026 Provider
-- Information snapshot; weekday/weekend hours come from the 2025 PBJ data.

DROP TABLE IF EXISTS facility_summary;

CREATE TABLE facility_summary AS
WITH pbj AS (
    -- Weekend (Sat + Sun) vs. weekday (Mon-Fri) nurse hours per resident per day, per facility.
    -- weekday_num is TEXT, so it is compared as '0' and '6'.
    SELECT ccn,
        SUM(CASE WHEN weekday_num IN ('0','6') THEN total_nurse_hrs END)
          / SUM(CASE WHEN weekday_num IN ('0','6') THEN census END) AS weekend_hprd,
        SUM(CASE WHEN weekday_num NOT IN ('0','6') THEN total_nurse_hrs END)
          / SUM(CASE WHEN weekday_num NOT IN ('0','6') THEN census END) AS weekday_hprd
    FROM clean_pbj
    GROUP BY ccn
),
i AS (
    -- Provider Information with short column names. Blank cells arrive as empty text, not NULL, so each
    -- numeric column is kept only if typeof() says it is a number; otherwise it becomes NULL,
    -- which Tableau reads as missing.
    SELECT
        "CMS Certification Number (CCN)" AS ccn,
        "Provider Name" AS provider_name,
        "City/Town" AS city,
        State AS state,
        "Ownership Type" AS ownership_detail,
        -- folds the 13 ownership labels into 3 groups
        CASE
            WHEN "Ownership Type" LIKE 'For profit%' THEN 'For-profit'
            WHEN "Ownership Type" LIKE 'Non profit%' THEN 'Non-profit'
            WHEN "Ownership Type" LIKE 'Government%' THEN 'Government'
        END AS ownership,
        CASE WHEN typeof(Latitude)  IN ('real','integer') THEN Latitude  END AS latitude,
        CASE WHEN typeof(Longitude) IN ('real','integer') THEN Longitude END AS longitude,
        CASE WHEN typeof("Average Number of Residents per Day") IN ('real','integer')
             THEN "Average Number of Residents per Day" END AS residents,
        CASE WHEN typeof("Reported Total Nurse Staffing Hours per Resident per Day") IN ('real','integer')
             THEN "Reported Total Nurse Staffing Hours per Resident per Day" END AS reported_hprd,
        CASE WHEN typeof("Case-Mix Total Nurse Staffing Hours per Resident per Day") IN ('real','integer')
             THEN "Case-Mix Total Nurse Staffing Hours per Resident per Day" END AS expected_hprd,
        CASE WHEN typeof("Total nursing staff turnover") IN ('real','integer')
             THEN "Total nursing staff turnover" END AS turnover_pct
    FROM raw_provider_info
)
-- facility_id is a plain number from 1 to 14,690. The CCN can't be the Tableau key because 247 CCNs contain
-- letters, so Tableau read the column as numbers and turned those IDs into blanks, merging their dots into one mark.
-- gap_hprd = reported minus expected hours per resident per day (negative = below expected).
SELECT ROW_NUMBER() OVER (ORDER BY i.ccn) AS facility_id,
       i.*,
       ROUND(i.reported_hprd - i.expected_hprd, 2) AS gap_hprd,
       ROUND(p.weekday_hprd, 2) AS weekday_hprd,
       ROUND(p.weekend_hprd, 2) AS weekend_hprd,
       ROUND(100.0 * (p.weekday_hprd - p.weekend_hprd) / p.weekday_hprd, 1) AS weekend_drop_pct
FROM i
LEFT JOIN pbj p ON p.ccn = i.ccn;

-- ===== state_summary: one row per state (feeds the state map) =====
-- Gap and pct_facilities_below use only the 14,288 facilities with all three staffing values
-- (the 402 with blank hours are left out) and are weighted by residents.
-- weekday/weekend figures come from clean_pbj. The inner JOIN keeps only states present in both sources,
-- which drops Guam (1 facility, no PBJ data). Result: 52 rows (50 states, DC, PR).

DROP TABLE IF EXISTS state_summary;

CREATE TABLE state_summary AS
WITH f AS (
    SELECT state, residents, reported_hprd, expected_hprd
    FROM facility_summary
    WHERE reported_hprd IS NOT NULL
      AND expected_hprd IS NOT NULL
      AND residents IS NOT NULL
),
g AS (
    SELECT state,
           COUNT(*) AS facilities,
           SUM(reported_hprd * residents) / SUM(residents) AS reported_hprd,
           SUM(expected_hprd * residents) / SUM(residents) AS expected_hprd,
           100.0 * SUM(reported_hprd < expected_hprd) / COUNT(*) AS pct_facilities_below
    FROM f
    GROUP BY state
),
w AS (
    SELECT state,
        SUM(CASE WHEN weekday_num IN ('0','6') THEN total_nurse_hrs END)
          / SUM(CASE WHEN weekday_num IN ('0','6') THEN census END) AS weekend_hprd,
        SUM(CASE WHEN weekday_num NOT IN ('0','6') THEN total_nurse_hrs END)
          / SUM(CASE WHEN weekday_num NOT IN ('0','6') THEN census END) AS weekday_hprd
    FROM clean_pbj
    GROUP BY state
)
SELECT g.state,
       g.facilities,
       ROUND(g.reported_hprd, 2) AS reported_hprd,
       ROUND(g.expected_hprd, 2) AS expected_hprd,
       ROUND(g.reported_hprd - g.expected_hprd, 2) AS gap_hprd,
       ROUND(g.pct_facilities_below, 1) AS pct_facilities_below,
       ROUND(w.weekday_hprd, 2) AS weekday_hprd,
       ROUND(w.weekend_hprd, 2) AS weekend_hprd,
       ROUND(100.0 * (w.weekday_hprd - w.weekend_hprd) / w.weekday_hprd, 1) AS weekend_drop_pct
FROM g
JOIN w ON w.state = g.state;

-- ===== state_weekday: hours per resident per day by state and weekday =====
-- 52 states x 7 days = 364 rows. Exported to exports/ but not used in the published dashboard;
-- kept for a possible state-by-weekday heat map.

DROP TABLE IF EXISTS state_weekday;

CREATE TABLE state_weekday AS
SELECT state,
       CAST(weekday_num AS INTEGER) AS weekday_num,
       CASE weekday_num
            WHEN '0' THEN 'Sunday'   WHEN '1' THEN 'Monday'
            WHEN '2' THEN 'Tuesday'  WHEN '3' THEN 'Wednesday'
            WHEN '4' THEN 'Thursday' WHEN '5' THEN 'Friday'
            WHEN '6' THEN 'Saturday'
       END AS weekday_name,
       ROUND(SUM(total_nurse_hrs) / SUM(census), 2) AS hprd
FROM clean_pbj
GROUP BY state, weekday_num;

-- ===== national_weekday: the national weekday pattern (feeds the weekday chart) =====
-- 7 rows. Weekday names are added so Tableau doesn't show 0-6.

DROP TABLE IF EXISTS national_weekday;

CREATE TABLE national_weekday AS
SELECT CAST(weekday_num AS INTEGER) AS weekday_num,
       CASE weekday_num
            WHEN '0' THEN 'Sunday'   WHEN '1' THEN 'Monday'
            WHEN '2' THEN 'Tuesday'  WHEN '3' THEN 'Wednesday'
            WHEN '4' THEN 'Thursday' WHEN '5' THEN 'Friday'
            WHEN '6' THEN 'Saturday'
       END AS weekday_name,
       ROUND(SUM(total_nurse_hrs) / SUM(census), 2) AS hprd
FROM clean_pbj
GROUP BY weekday_num;

-- ===== ownership_summary: staffing and turnover by ownership group (feeds the two ownership charts) =====
-- 3 rows. Staffing is weighted by residents, using only facilities with all three staffing values.
-- Turnover is a simple average over facilities that report it (COUNT(turnover_pct) shows how many).

DROP TABLE IF EXISTS ownership_summary;

CREATE TABLE ownership_summary AS
SELECT ownership,
       COUNT(*) AS facilities,
       ROUND(SUM(reported_hprd * residents) / SUM(residents), 2) AS reported_hprd,
       ROUND(SUM(expected_hprd * residents) / SUM(residents), 2) AS expected_hprd,
       ROUND((SUM(reported_hprd * residents) - SUM(expected_hprd * residents)) / SUM(residents), 2) AS gap_hprd,
       ROUND(100.0 * SUM(reported_hprd < expected_hprd) / COUNT(*), 1) AS pct_facilities_below,
       ROUND(AVG(turnover_pct), 1) AS avg_turnover_pct,
       COUNT(turnover_pct) AS facilities_with_turnover
FROM facility_summary
WHERE ownership IS NOT NULL
  AND reported_hprd IS NOT NULL
  AND expected_hprd IS NOT NULL
  AND residents IS NOT NULL
GROUP BY ownership;

-- ===== Sanity checks on all five tables =====
-- Expected: facilities 14,690 | distinct_ids 14,690 | with_location 14,690 | with_gap 14,288 | with_weekend 14,591
--           state_summary_rows 52 | states_missing_weekend 0 | state_weekday_rows 364 | national_rows 7 | ownership_rows 3
SELECT (SELECT COUNT(*) FROM facility_summary)                          AS facilities,
       (SELECT COUNT(DISTINCT facility_id) FROM facility_summary)       AS distinct_ids,
       (SELECT COUNT(latitude) FROM facility_summary)                   AS with_location,
       (SELECT COUNT(gap_hprd) FROM facility_summary)                   AS with_gap,
       (SELECT COUNT(weekend_drop_pct) FROM facility_summary)           AS with_weekend,
       (SELECT COUNT(*) FROM state_summary)                             AS state_summary_rows,
       (SELECT COUNT(*) FROM state_summary WHERE weekend_hprd IS NULL)  AS states_missing_weekend,
       (SELECT COUNT(*) FROM state_weekday)                             AS state_weekday_rows,
       (SELECT COUNT(*) FROM national_weekday)                          AS national_rows,
       (SELECT COUNT(*) FROM ownership_summary)                         AS ownership_rows;