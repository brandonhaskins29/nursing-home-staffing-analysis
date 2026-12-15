select weekday_num,
round(sum(total_nurse_hrs) / sum(census), 2) as hours_per_resident_day
from clean_pbj
group by weekday_num
order by weekday_num;


with d as(
select state, weekday_num,
	Sum(total_nurse_hrs) / Sum (census) as hprd
	from clean_pbj cp group by state, weekday_num
	),
	r as(
	select *, row_number() over (partition by State Order by hprd) as rk 
	from d 
	)
	select state, weekday_num as lowest_day, round(hprd,2) as hprd
	from r
	where rk = 1
	order by hprd;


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



SELECT "CMS Certification Number (CCN)" AS ccn,
       State,
       "Reported Total Nurse Staffing Hours per Resident per Day" AS reported_hprd,
       "Case-Mix Total Nurse Staffing Hours per Resident per Day" AS expected_hprd,
       "Processing Date"
FROM raw_provider_info
LIMIT 10;


SELECT typeof("Reported Total Nurse Staffing Hours per Resident per Day") AS reported_type,
       typeof("Case-Mix Total Nurse Staffing Hours per Resident per Day") AS expected_type,
       COUNT(*) AS facilities
FROM raw_provider_info
GROUP BY 1, 2;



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



SELECT "Ownership Type", COUNT(*) AS facilities
FROM raw_provider_info
GROUP BY 1
ORDER BY 2 DESC;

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



SELECT provider_name, state, residents, reported_hprd, expected_hprd, gap_hprd
FROM facility_summary
WHERE gap_hprd IS NOT NULL
ORDER BY ABS(gap_hprd) DESC
LIMIT 10;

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


