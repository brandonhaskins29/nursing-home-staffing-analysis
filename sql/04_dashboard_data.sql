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
SELECT i.*,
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