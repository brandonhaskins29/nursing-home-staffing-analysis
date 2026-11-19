--cleaning.sql

DROP TABLE IF EXISTS clean_pbj;

CREATE TABLE clean_pbj AS
WITH base AS (
    SELECT
        PROVNUM    AS ccn,
        STATE      AS state,
        -- WorkDate is stored as an integer like 20250101; convert to a real date
        date(substr(WorkDate,1,4) || '-' || substr(WorkDate,5,2) || '-' || substr(WorkDate,7,2)) AS work_date,
        MDScensus  AS census,
        COALESCE(Hrs_RNDON,0) + COALESCE(Hrs_RNadmin,0) + COALESCE(Hrs_RN,0)       AS rn_hrs,
        COALESCE(Hrs_LPNadmin,0) + COALESCE(Hrs_LPN,0)                             AS lpn_hrs,
        COALESCE(Hrs_CNA,0) + COALESCE(Hrs_NAtrn,0) + COALESCE(Hrs_MedAide,0)      AS aide_hrs
    FROM raw_pbj_2025
    WHERE MDScensus > 0   -- removes 2,140 rows with zero residents (can't compute hours per resident)
)
SELECT *,
       rn_hrs + lpn_hrs + aide_hrs   AS total_nurse_hrs,
       strftime('%w', work_date)     AS weekday_num   -- 0 = Sunday ... 6 = Saturday
FROM base;

CREATE INDEX idx_clean_pbj_ccn ON clean_pbj(ccn);

SELECT COUNT(*) FROM clean_pbj;

select * from clean_pbj limit 10;

select round(sum(total_nurse_hrs) / sum(census), 2) as avg_hours_per_resident_day
from clean_pbj;

