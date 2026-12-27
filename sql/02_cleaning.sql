-- 02_cleaning.sql
-- Builds clean_pbj from raw_pbj_2025. The raw table is never modified, so this script can be re-run safely.
-- Output: one row per facility per day (5,284,425 rows) with total nurse hours and weekday.

DROP TABLE IF EXISTS clean_pbj;

CREATE TABLE clean_pbj AS
WITH base AS (
    SELECT
        PROVNUM    AS ccn,       -- facility ID (TEXT, keeps leading zeros), the join key to Provider Information
        STATE      AS state,
        -- WorkDate is stored as an integer like 20250101, so convert it to a real date
        date(substr(WorkDate,1,4) || '-' || substr(WorkDate,5,2) || '-' || substr(WorkDate,7,2)) AS work_date,
        MDScensus  AS census,    -- residents that day, the denominator for hours per resident
        -- Hours are grouped as RN, LPN and aides. Each Hrs_ column is employee plus contract hours already
        -- (verified for RN in 00_exploration.sql). COALESCE turns a blank into 0 so one empty cell
        -- does not wipe out a whole day's total.
        COALESCE(Hrs_RNDON,0) + COALESCE(Hrs_RNadmin,0) + COALESCE(Hrs_RN,0)       AS rn_hrs,
        COALESCE(Hrs_LPNadmin,0) + COALESCE(Hrs_LPN,0)                             AS lpn_hrs,
        COALESCE(Hrs_CNA,0) + COALESCE(Hrs_NAtrn,0) + COALESCE(Hrs_MedAide,0)      AS aide_hrs
    FROM raw_pbj_2025
    WHERE MDScensus > 0   -- removes 2,140 rows (0.04%) with zero residents, since hours per resident can't be computed
)
SELECT *,
       rn_hrs + lpn_hrs + aide_hrs   AS total_nurse_hrs,
       -- strftime returns TEXT, so filter with quotes later, e.g. weekday_num IN ('0','6')
       strftime('%w', work_date)     AS weekday_num   -- 0 = Sunday ... 6 = Saturday
FROM base;

-- Speeds up the join to Provider Information on facility ID
CREATE INDEX idx_clean_pbj_ccn ON clean_pbj(ccn);

-- Row count check. Result: 5,284,425 (5,286,565 raw rows minus the 2,140 zero-census rows)
SELECT COUNT(*) FROM clean_pbj;

-- Eyeball the output. Result: first facility (015009) on 2025-01-01 has census 51,
-- 56.47 RN + 22.55 LPN + 145.72 aide = 224.74 total hours, weekday_num 3 (Wednesday), as expected
SELECT * FROM clean_pbj LIMIT 10;

-- Plausibility check on the total-hours definition. Result: 3.76 nurse hours per resident per day,
-- in line with the national figures CMS publishes (about 3.5 to 4)
SELECT ROUND(SUM(total_nurse_hrs) / SUM(census), 2) AS avg_hours_per_resident_day
FROM clean_pbj;
