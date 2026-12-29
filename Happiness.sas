/* =========================================================================
WORLD HAPPINESS REPORT (2011-2025): COMPLETE END-TO-END SAS ODA SCRIPT
Includes:
Step 1: Library Setup & Global Graphics Theme
Step 2: Data Import & Column Standardization (HAPPY.WHR)
Step 3: Assignment Basics (PROC CONTENTS, PRINT, MEANS, CORR, TTEST, FREQ)
Step 4: Top 10 Happiness Gainers & Decliners (2019 to 2025)
Step 5: Multiple Regression & Outlier Sensitivity (Afghanistan)
Step 6: K-Means Clustering (k=4), Profiling & Chi-Square Test
Step 7: Principal Component Analysis (Clean PCA Plot)
Step 8: Longitudinal Panel Mixed Model (2011-2025)
========================================================================= */

/* --- STEP 1: Library Setup & Modern Graphics Theme --- */
%let path = /home/u64549177/happiness;
libname happy "&path.";

/* Note: 'ods html5 style=HTMLBlue;' is omitted because SAS Studio manages its own HTML output */
ods graphics on / width=900px height=550px imagemap=on;

/* --- STEP 2: Import Main WHR Dataset & Standardize Column Names --- */
proc import datafile="&path./whr2026.xlsx"
out=happy.whr_raw
dbms=xlsx
replace;
getnames=yes;
run;

data happy.whr;
set happy.whr_raw;
rename
'Country name'n                     = Country
'Life evaluation (3-year average)'n = Happiness
'Explained by: Log GDP per capita'n = GDP
'Explained by: Social support'n     = Support
'Explained by: Healthy life expec'n = Health
'Explained by: Freedom to make li'n = Freedom
'Explained by: Generosity'n         = Generosity
'Explained by: Perceptions of cor'n = Corruption
;
keep Year Rank
'Country name'n
'Life evaluation (3-year average)'n
'Explained by: Log GDP per capita'n
'Explained by: Social support'n
'Explained by: Healthy life expec'n
'Explained by: Freedom to make li'n
'Explained by: Generosity'n
'Explained by: Perceptions of cor'n
;
run;

/* Create 2025 Cross-Section Dataset */
data happy.whr_2025;
set happy.whr;
where Year = 2025;
run;

/* --- STEP 3: Assignment Basics (SAS_VAP.pdf & VAP.pdf Sessions 3-6) --- /
/ 3a. Dataset Structure & Sample Rows */
title "Dataset Structure: HAPPY.WHR (Variable Types, Labels & Formats)";
proc contents data=happy.whr varnum;
run;

title "Sample Data: First 10 Observations of HAPPY.WHR (2025)";
proc print data=happy.whr_2025 (obs=10) label;
run;

/* 3b. Missing Data Audit & Summary Statistics */
title "Missing Data Audit & Summary Statistics (All Years: 2011-2025)";
proc means data=happy.whr n nmiss min mean std max maxdec=3;
var Happiness GDP Support Health Freedom Generosity Corruption;
run;

/* 3c. Correlation Matrix (2025) */
title "Correlation Matrix of 2025 Happiness & Explanatory Factors";
proc corr data=happy.whr_2025 nosimple;
var Happiness GDP Support Health Freedom Generosity Corruption;
run;

/* 3d. Create Median-Split GDP Group & Happiness Level Categories */
proc rank data=happy.whr_2025 groups=2 out=work.whr_2025_groups;
var GDP;
ranks GDP_Group_Num;
run;

data work.whr_2025_groups;
set work.whr_2025_groups;
length GDP_Group $15 Happiness_Level $15;
if GDP_Group_Num = 0 then GDP_Group = "Lower GDP";
else if GDP_Group_Num = 1 then GDP_Group = "Higher GDP";

if Happiness < 5.0 then Happiness_Level = "Low (<5.0)";
else if Happiness <= 6.5 then Happiness_Level = "Medium (5-6.5)";
else Happiness_Level = "High (>6.5)";


run;

/* 3e. Independent Two-Sample T-Test */
title "Two-Sample T-Test: Happiness by GDP Group (2025)";
proc ttest data=work.whr_2025_groups;
class GDP_Group;
var Happiness;
run;

/* 3f. Chi-Square Test of Independence */
title "Chi-Square Test: GDP Group vs. Happiness Level (2025)";
proc freq data=work.whr_2025_groups;
tables GDP_Group * Happiness_Level / chisq expected norow nocol;
run;

/* --- STEP 4: Top 10 Happiness Gainers & Decliners (2019 to 2025) --- */
proc sql;
create table work.whr_change_19_25 as
select a.Country,
a.Happiness as Happiness_2019,
b.Happiness as Happiness_2025,
(b.Happiness - a.Happiness) as Change format=6.4
from (select Country, Happiness from happy.whr where Year = 2019) as a
inner join (select Country, Happiness from happy.whr where Year = 2025) as b
on a.Country = b.Country
order by Change desc;
quit;

proc sort data=work.whr_change_19_25 out=work.gainers_sorted;
by descending Change;
run;

data work.top10_gainers;
set work.gainers_sorted (obs=10);
run;

proc sort data=work.whr_change_19_25 out=work.decliners_sorted;
by Change;
run;

data work.top10_decliners;
set work.decliners_sorted (obs=10);
run;

title "Top 10 Countries by Happiness Improvement (2019 to 2025)";
proc sgplot data=work.top10_gainers;
hbar Country / response=Change
categoryorder=respdesc
datalabel
fillattrs=(color=CX2E8B57)
outlineattrs=(color=CX1B5E3A);
xaxis label="Change in Happiness Score (2025 - 2019)" grid;
yaxis label="Country" discreteorder=data;
run;

title "Top 10 Countries by Happiness Decline (2019 to 2025)";
proc sgplot data=work.top10_decliners;
hbar Country / response=Change
categoryorder=respasc
datalabel
fillattrs=(color=CXC0392B)
outlineattrs=(color=CX7B241C);
xaxis label="Change in Happiness Score (2025 - 2019)" grid;
yaxis label="Country" discreteorder=data;
run;

/* --- STEP 5: Multiple Regression & Outlier Sensitivity (2025) --- */
title "Multiple Linear Regression: 2025 Happiness Drivers (Full Sample)";
proc reg data=happy.whr_2025;
model Happiness = GDP Support Health Freedom Generosity Corruption / stb vif tol influence;
run;
quit;

title "Sensitivity Analysis: 2025 Regression Excluding Afghanistan Outlier";
proc reg data=happy.whr_2025;
where Country ne 'Afghanistan';
model Happiness = GDP Support Health Freedom Generosity Corruption / stb vif tol;
run;
quit;

proc sql;
    create table work.whr_clusters as
    select a.*, b.Cluster
    from happy.whr_2025 as a
    left join work.whr_clusters_std as b
    on a.Country = b.Country;
quit;

/* --- STEP 6: K-Means Clustering (k=4), Profiling & Chi-Square Test --- */
proc standard data=happy.whr_2025 mean=0 std=1 out=work.whr_std;
var GDP Support Health Freedom Generosity Corruption;
run;

proc fastclus data=work.whr_std maxclusters=4 out=work.whr_clusters_std noprint;
var GDP Support Health Freedom Generosity Corruption;
id Country;
run;

/* Merge Cluster IDs back onto RAW 2025 scores for interpretable summaries /
proc sql;
create table work.whr_clusters as
select a., b.Cluster
from happy.whr_2025 as a
left join work.whr_clusters_std as b
on a.Country = b.Country;
quit;

title "Summary of K-Means Country Clusters (2025 Mean Raw Scores)";
proc means data=work.whr_clusters mean maxdec=3 nonobs;
class Cluster;
var Happiness GDP Support Health Freedom Generosity Corruption;
run;

/* 6b. Chi-Square Test: K-Means Cluster vs. Happiness Level */
data work.whr_clusters_cat;
set work.whr_clusters;
length Happiness_Level $15;
if Happiness < 5.0 then Happiness_Level = "Low (<5.0)";
else if Happiness <= 6.5 then Happiness_Level = "Medium (5-6.5)";
else Happiness_Level = "High (>6.5)";
run;

title "Chi-Square Test: K-Means Cluster vs. Happiness Level (2025)";
proc freq data=work.whr_clusters_cat;
tables Cluster * Happiness_Level / chisq expected;
run;

title "Distribution of 2025 Happiness Score by K-Means Cluster";
proc sgplot data=work.whr_clusters;
styleattrs datacolors=(CX1F77B4 CXFF7F0E CX2CA02C CXD62728);
vbox Happiness / category=Cluster
group=Cluster
fillattrs=(transparency=0.3)
lineattrs=(thickness=1.5);
xaxis label="K-Means Cluster";
yaxis label="Happiness Score (0-10)" grid;
keylegend / title="Cluster" position=bottom;
run;

/* --- STEP 7: Principal Component Analysis (Clean PCA Plot) --- */
proc princomp data=happy.whr_2025 out=work.pca_scores noprint;
var GDP Support Health Freedom Generosity Corruption;
run;

proc sql;
create table work.pca_clustered as
select a.*, b.Cluster
from work.pca_scores as a
left join work.whr_clusters as b
on a.Country = b.Country;
quit;

data work.pca_clustered_clean;
set work.pca_clustered;
length HighlightLabel $30;
if Country in (
'Finland', 'Iceland', 'Denmark', 'Costa Rica',
'United States', 'India', 'China', 'Viet Nam',
'Afghanistan', 'Lebanon', 'Myanmar', 'Indonesia'
) then HighlightLabel = Country;
else HighlightLabel = '';
run;

title "2025 Happiness Profiles: PCA (PC1 vs PC2) Colored by K-Means Cluster";
footnote "Only notable anchor & outlier countries are labeled to keep the plot clean.";
proc sgplot data=work.pca_clustered_clean;
styleattrs datacontrastcolors=(CX1F77B4 CXFF7F0E CX2CA02C CXD62728)
datasymbols=(circlefilled squarefilled trianglefilled diamondfilled);
scatter x=Prin1 y=Prin2 / group=Cluster
datalabel=HighlightLabel
datalabelpos=topright
datalabelattrs=(size=8 color=black weight=bold)
markerattrs=(size=11)
transparency=0.15;
xaxis label="PC1: Socio-Economic Well-Being (47.5%)" grid;
yaxis label="PC2: Generosity & Civic Values (18.8%)" grid;
keylegend / title="K-Means Cluster" position=bottom;
run;
footnote;

/* --- STEP 8: Longitudinal Panel Mixed Model (2011-2025) --- */
title "Longitudinal Panel Model of Happiness (Random Intercept by Country)";
proc mixed data=happy.whr;
where not missing(GDP) and not missing(Support);
class Country;
model Happiness = Year GDP Support Health Freedom Generosity Corruption / solution;
random intercept / subject=Country;
run;
title;