--exploration.sql

select count(*) from raw_provider_info;

select "CMS Certification Number (CCN)", "Provider Name", State from raw_provider_info
where STATE = 'AL'
LIMIT 5;

select count(*) from raw_pbj_2025;

select count(*) from raw_pbj_2025
where Hrs_RN_ctr <> cast(Hrs_RN_ctr as integer);

select CY_Qtr, count(*), MIN(Length(PROVNUM)) AS shortest_id
from raw_pbj_2025
group by CY_Qtr;

select CY_Qtr, Count(Distinct PROVNUM) as Facilities,
	min(WorkDate) AS first_day, MAx(WorkDate) AS last_day
	from raw_pbj_2025 rp 
	group by CY_Qtr;

select count(*) from (
	Select PROVNUM, WorkDate
	From raw_pbj_2025
	Group by PROVNUM, WorkDate
	Having Count(*)>1
	);

select Count(Distinct p.PROVNUM)
From raw_pbj_2025 p 
Left Join raw_provider_info i
On p.PROVNUM = i."CMS Certification Number (CCN)"
Where i."CMS Certification Number (CCN)" IS NULL;

Select Count(*) AS total_rows,
SUM(MDScensus IS NULL) as null_census,
Sum(MDScensus = 0 ) as zero_census
From raw_pbj_2025;

select Count (*) from raw_pbj_2025
where ABS(Hrs_RN - (Hrs_RN_emp + Hrs_RN_ctr)) > 0.01;
