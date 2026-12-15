DROP TABLE IF EXISTS facility_summary;

CREATE TABLE facility_summary AS
WITH pbj AS (
    SELECT ccn,
        SUM(CASE WHEN weekday_num IN ('0','6') THEN total_nurse_hrs END)
          / SUM(CASE WHEN weekday_num IN ('0','6') THEN census END) AS weekend_hprd,
        SUM(CASE WHEN weekday_num NOT IN ('0','6') THEN total_nurse_hrs END)
          / SUM(CASE WHEN weekday_num NOT IN ('0','6') THEN census END) AS weekday_hprd
    FROM clean_pbj
    GROUP BY ccn
),
i AS (
    SELECT
        "CMS Certification Number (CCN)" AS ccn,
        "Provider Name" AS provider_name,
        "City/Town" AS city,
        State AS state,
        "Ownership Type" AS ownership_detail,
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
SELECT ROW_NUMBER() OVER (ORDER BY i.ccn) AS facility_id,
       i.*,
       ROUND(i.reported_hprd - i.expected_hprd, 2) AS gap_hprd,
       ROUND(p.weekday_hprd, 2) AS weekday_hprd,
       ROUND(p.weekend_hprd, 2) AS weekend_hprd,
       ROUND(100.0 * (p.weekday_hprd - p.weekend_hprd) / p.weekday_hprd, 1) AS weekend_drop_pct
FROM i
LEFT JOIN pbj p ON p.ccn = i.ccn;

SELECT COUNT(*) AS facilities,
       COUNT(latitude) AS with_location,
       COUNT(gap_hprd) AS with_gap,
       COUNT(weekend_drop_pct) AS with_weekend
FROM facility_summary;

select * from facility_summary;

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

SELECT (SELECT COUNT(*) FROM state_summary)     AS state_summary_rows,
       (SELECT COUNT(*) FROM state_weekday)     AS state_weekday_rows,
       (SELECT COUNT(*) FROM national_weekday)  AS national_rows;

SELECT * FROM state_summary WHERE weekend_hprd IS NULL;


SELECT COUNT(*) AS facilities,
       COUNT(DISTINCT facility_id) AS distinct_ids,
       MIN(facility_id) AS first_id,
       MAX(facility_id) AS last_id
FROM facility_summary;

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

SELECT * FROM ownership_summary;

