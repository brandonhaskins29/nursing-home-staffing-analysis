-- 00_exploration.sql
-- Sanity checks on the raw tables (raw_provider_info, raw_pbj_2025) before cleaning.
-- Each query notes what it checks and what it returned.

-- Provider Information: one row per nursing home. Result: 14,690
SELECT COUNT(*) FROM raw_provider_info;

-- Spot-check that CCNs kept their leading zeros after import (stored as TEXT). Result: 015009, 015010, ...
SELECT "CMS Certification Number (CCN)", "Provider Name", State
FROM raw_provider_info
WHERE State = 'AL'
LIMIT 5;

-- PBJ row count across all four 2025 quarters. Result: 5,286,565
SELECT COUNT(*) FROM raw_pbj_2025;

-- Were decimal hours preserved? Counts rows with fractional contractor RN hours.
-- Result (checked after loading Q1 only): 157,975, so the hours columns kept their decimals.
SELECT COUNT(*) FROM raw_pbj_2025
WHERE Hrs_RN_ctr <> CAST(Hrs_RN_ctr AS INTEGER);

-- Rows per quarter, and the shortest facility ID (should be 6 characters; shorter means a lost leading zero).
-- Result: Q1 1,309,590 / Q2 1,322,867 / Q3 1,332,804 / Q4 1,321,304; shortest ID = 6 in every quarter.
SELECT CY_Qtr, COUNT(*), MIN(LENGTH(PROVNUM)) AS shortest_id
FROM raw_pbj_2025
GROUP BY CY_Qtr;

-- Facilities and date coverage per quarter.
-- Result: 14,551 / 14,537 / 14,487 / 14,362 facilities; each quarter spans its full dates (e.g. 20250101 to 20250331).
SELECT CY_Qtr, COUNT(DISTINCT PROVNUM) AS facilities,
       MIN(WorkDate) AS first_day, MAX(WorkDate) AS last_day
FROM raw_pbj_2025
GROUP BY CY_Qtr;

-- Duplicate check: each facility should have exactly one row per day. Result: 0 duplicates.
SELECT COUNT(*) FROM (
    SELECT PROVNUM, WorkDate
    FROM raw_pbj_2025
    GROUP BY PROVNUM, WorkDate
    HAVING COUNT(*) > 1
);

-- Join check: PBJ facilities with no match in Provider Information (closures or changed IDs). Result: 94.
SELECT COUNT(DISTINCT p.PROVNUM)
FROM raw_pbj_2025 p
LEFT JOIN raw_provider_info i
  ON p.PROVNUM = i."CMS Certification Number (CCN)"
WHERE i."CMS Certification Number (CCN)" IS NULL;

-- Census check: hours per resident can't be computed when census is 0 or blank.
-- Result: 5,286,565 rows; 0 blank; 2,140 with census = 0 (removed in 02_cleaning.sql).
SELECT COUNT(*) AS total_rows,
       SUM(MDScensus IS NULL) AS null_census,
       SUM(MDScensus = 0) AS zero_census
FROM raw_pbj_2025;

-- Is Hrs_RN employee hours plus contract hours? Counts rows where it isn't.
-- Result: 0, so the base hours columns are totals.
SELECT COUNT(*) FROM raw_pbj_2025
WHERE ABS(Hrs_RN - (Hrs_RN_emp + Hrs_RN_ctr)) > 0.01;
