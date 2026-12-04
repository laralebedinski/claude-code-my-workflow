/*------------------------------------------------------------
File:       04_analyze_gt_overall_muni.do
Purpose:    Municipality-grain analogue of the archived district-level
            05_analyze_gt_overall.do -- Gonzalez-Trommlerova
            interrupted-time-series design, overall level (p = all),
            at MUNICIPALITY instead of district resolution (researcher,
            2026-09-30: robustness/granularity check on Step C).
            researcher, 2026-11-20: 2 trend types (common quadratic
            trend vs municipality-specific quadratic trend), all with
            wage/unemployment controls. One table PER OUTCOME; within
            each, common/polynomial trend first, then
            municipality-specific trend. Clustering at muni_code (169
            clusters), not okrug_code -- researcher decision
            2026-09-30.
            researcher, 2026-11-26: reads muni_month.dta directly --
            01_data_cleaning.do's Step 12 already pools parity and
            ethnicity to exactly this grain and builds bd/br
            there, so no local collapse or outcome recomputation is
            needed here (this script previously re-collapsed
            muni_parity_ethnicity_month.dta by hand with buggy,
            partially-undefined outcome variables -- removed).
            researcher, 2026-11-27: outcomes renamed from the generic
            Y/Y2/Y3 to their actual names -- lb = ln(bd) (births per
            day, zero cells floored at ln(0.01), G&T convention),
            br = birthrate (the raw, non-logged births/100,000 women
            15-49 rate, already on muni_month.dta). The previously
            added lnbirths outcome is dropped from these tables
            (researcher decision: not part of this outcome set).
            researcher, 2026-11-30: the third outcome, lbr = ln(br),
            is also dropped (researcher decision: 01_'s lnbr column
            was removed, and lbr is not being recomputed inline
            either -- only lb/br remain). `lb` itself is then renamed
            to `lbd` (researcher decision, same day) for clarity
            against `bd`. 2 outcomes x 2 trend types = 4 models, one
            table per outcome.
            researcher, 2026-12-01: lbr = ln(br) is reintroduced as a
            third outcome, but ONLY in this script (not in
            04_/05_/06_analyze_gt_*_muni.do, which keep lbd/br only --
            researcher's explicit scope). Same zero-cell convention as
            lbd (floor at ln(0.01) when births == 0). 3 outcomes x 2
            trend types = 6 models, one table per outcome.
            researcher, 2026-12-01 (later same day): lbr removed again
            -- back to 2 outcomes x 2 trend types = 4 models.
            2026-12-01 (comparability): adds percentage versions of all
            four models so lbd and br can be compared in one table.
            lbd -> 100*(exp(b)-1); br -> 100*b / pre-reform mean of br
            (G&T 2021, Table 1 "Average Y" rows). Pre-reform windows =
            12 months before each announcement: Reform 1 Jan-Dec 2017,
            Reform 2 Dec 2020 - Nov 2021, Covid Mar 2019 - Feb 2020.
            Means are unweighted over municipality-months in e(sample),
            matching the unweighted regressions. The br table also
            reports the three means. New output:
            tab_gt_overall_muni_pct.tex.
Inputs:     scripts/stata/data_out/muni_month.dta
Outputs:    scripts/stata/tables/tab_gt_overall_muni_lbd.tex (lbd, 2 cols: common, muni trend)
            scripts/stata/tables/tab_gt_overall_muni_br.tex (br, 2 cols: common, muni trend; + pre-reform means)
            scripts/stata/tables/tab_gt_overall_muni.tex (lbd + br side by side, levels, 4 cols)
            scripts/stata/tables/tab_gt_overall_muni_pct.tex (all 4 models as % effects)
            scripts/stata/logs/04_log.smcl
Run order:  After 01_data_cleaning.do
------------------------------------------------------------*/

version 17
clear all
set more off
set seed 12345
set sortseed 12345
cap log close
cap log close _all
capture mkdir "scripts/stata/data_out"
capture mkdir "scripts/stata/logs"
capture mkdir "scripts/stata/tables"
log using "scripts/stata/logs/04_log.smcl", replace

capture confirm file "scripts/stata/data_out/muni_month.dta"
if _rc {
    display as error "muni_month.dta not found -- run 01_data_cleaning.do first."
    log close
    exit 601
}

* ============================================================
* Overall level: muni_month.dta is already pooled over parity and
* ethnicity (01_data_cleaning.do, Step 12), with bd/br already
* built at this exact grain -- no re-collapsing or recomputation
* needed here.
* ============================================================
use "scripts/stata/data_out/muni_month.dta", clear
quietly summarize births
display as text "Total births in muni_month.dta: " r(sum)

* ============================================================
* Outcomes: lbd = ln(births per day), zero cells floored at ln(0.01)
* (G&T convention). br = the raw (non-logged) birthrate, already on
* muni_month.dta -- no recomputation needed for br.
* ============================================================
display as text "===== Zero-cell check: municipalities x months with N_mc = 0 ====="
count if births == 0
display as text "Zero-cell rate: " %9.3f (r(N)/_N)
local zerocell = (r(N)/_N)

gen double lbd = ln(bd) if births > 0
replace lbd = ln(0.01) if births == 0
assert !missing(lbd)

assert !missing(br)

* ============================================================
* Municipality-specific quadratic trend: t = months since window start.
* ============================================================
summarize conc_ym
local t0 = r(min)
gen double t = conc_ym - `t0'
gen double t2 = t^2

display as text "===== Trend variable scaling check ====="
summarize t t2

quietly levelsof muni_code
local nclusters : word count `r(levels)'
display as text "Municipalities (clusters) in estimation sample: `nclusters' (expect 169)."

* ============================================================
* researcher, 2026-11-27: 2 (trend type) x 2 (outcome) = 4 models.
* Covariates included in all four, so the only thing that varies
* across the trend-type pair is the trend itself.
* ============================================================
regress lbd c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_lbd_nat

regress lbd c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
    i.muni_code#c.t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_lbd_muni

regress br c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_br_nat

regress br c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
    i.muni_code#c.t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_br_muni

* ============================================================
* Comparability (2026-12-01): percentage versions of all 4 models.
*   lbd (log): % effect = 100*(exp(b)-1)
*   br (level): % effect = 100*b / pre-reform mean of br, as in G&T
*   Windows = 12 months before each announcement (conception months):
*     Reform 1: Jan-Dec 2017 | Reform 2: Dec 2020-Nov 2021 |
*     Covid: Mar 2019-Feb 2020
*   Means: unweighted over municipality-months in e(sample), matching
*   the unweighted regressions. The mean is treated as fixed, so the
*   SE of the % effect is the SE of b divided by the mean.
*   Note: nlcom reports z-based p-values (regress uses t), so stars on
*   the % table can differ marginally from the level/log tables.
* ============================================================
capture program drop pct_post
program define pct_post
    args model kind
    estimates restore `model'
    local Nobs = e(N)
    if "`kind'" == "level" {
        local y `e(depvar)'
        quietly summarize `y' if e(sample) & inrange(conc_ym, ym(2017,1), ym(2017,12))
        local m1 = r(mean)
        quietly summarize `y' if e(sample) & inrange(conc_ym, ym(2020,12), ym(2021,11))
        local m2 = r(mean)
        quietly summarize `y' if e(sample) & inrange(conc_ym, ym(2019,3), ym(2020,2))
        local m3 = r(mean)
        * store the means on the level model itself (G&T "Average Y" rows)
        estadd scalar mean_r1  = `m1'
        estadd scalar mean_r2  = `m2'
        estadd scalar mean_cov = `m3'
        estimates store `model'
        nlcom (r1_c:    100*_b[r1_c]/`m1')    ///
              (r2_c:    100*_b[r2_c]/`m2')    ///
              (covid_c: 100*_b[covid_c]/`m3'), post
    }
    else {
        nlcom (r1_c:    100*(exp(_b[r1_c])-1))    ///
              (r2_c:    100*(exp(_b[r2_c])-1))    ///
              (covid_c: 100*(exp(_b[covid_c])-1)), post
    }
    estadd scalar Nobs = `Nobs'
    estimates store `model'_pct
end

pct_post gt_overall_lbd_nat  log
pct_post gt_overall_lbd_muni log
pct_post gt_overall_br_nat   level
pct_post gt_overall_br_muni  level

* Screen: all four models in % terms, directly comparable (Nobs is
* only ever estadd'd onto the _pct-suffixed stored estimates by
* pct_post, so this must reference those, not the plain models).
esttab gt_overall_lbd_nat_pct gt_overall_lbd_muni_pct gt_overall_br_nat_pct gt_overall_br_muni_pct, ///
    se(2) b(2) star(* 0.10 ** 0.05 *** 0.01) ///
    mtitles("lbd common" "lbd muni" "br common" "br muni") ///
    stats(Nobs, fmt(%9.0fc) labels("Observations")) ///
    title("Overall effects in percent (lbd: 100*(exp(b)-1); br: 100*b/pre-reform mean)")

esttab gt_overall_lbd_nat gt_overall_lbd_muni gt_overall_br_nat gt_overall_br_muni, ///
    se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01)

esttab gt_overall_lbd_nat gt_overall_lbd_muni using "scripts/stata/tables/tab_gt_overall_muni_lbd.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common trend" "Muni-specific trend") ///
    nonotes addnote("Outcome: lbd = ln(births per day), zero cells: log(0.01) (G&T convention). Col 1: common quadratic trend, NOT municipality-interacted. Col 2: municipality-specific quadratic trend.")

esttab gt_overall_br_nat gt_overall_br_muni using "scripts/stata/tables/tab_gt_overall_muni_br.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2 mean_r1 mean_r2 mean_cov, fmt(%9.0fc %9.3f %9.2f %9.2f %9.2f) ///
        labels("Observations" "R-sq" "Mean br, Jan-Dec 2017" "Mean br, Dec 2020-Nov 2021" "Mean br, Mar 2019-Feb 2020")) ///
    mtitles("Common trend" "Muni-specific trend") ///
    nonotes addnote("Outcome: br = births per day / women_15_49 * 100,000 (raw). Col 1: common quadratic trend, NOT municipality-interacted. Col 2: municipality-specific quadratic trend.")

esttab gt_overall_lbd_nat gt_overall_lbd_muni gt_overall_br_nat gt_overall_br_muni ///
    using "scripts/stata/tables/tab_gt_overall_muni.tex", replace ///
    booktabs se(2) b(2) star(* 0.10 ** 0.05 *** 0.01) ///
    keep(r1_c r2_c covid_c) ///
    mtitles("Common trend" "Muni-specific trend" "Common trend" "Muni-specific trend") ///
    coeflabels(r1_c "Reform 1" r2_c "Reform 2" covid_c "Covid") ///
    stats(N, fmt(%9.0fc) labels("Observations")) ///
    nonotes addnote("Cols (1) and (2) ln(births per day), cols (3) and (4) birthrate births per day / women_15_49 * 100,000 (raw). Delta-method SEs, clustered by municipality.")
	
	
esttab gt_overall_lbd_nat_pct gt_overall_lbd_muni_pct gt_overall_br_nat_pct gt_overall_br_muni_pct ///
    using "scripts/stata/tables/tab_gt_overall_muni_pct.tex", replace ///
    booktabs se(2) b(2) star(* 0.10 ** 0.05 *** 0.01) ///
    mgroups("ln(births per day)" "Birth rate (levels)", pattern(1 0 1 0) ///
        prefix(\multicolumn{@span}{c}{) suffix(}) span erepeat(\cmidrule(lr){@span})) ///
    mtitles("Common trend" "Muni-specific trend" "Common trend" "Muni-specific trend") ///
    coeflabels(r1_c "Reform 1" r2_c "Reform 2" covid_c "Covid") ///
    stats(Nobs, fmt(%9.0fc) labels("Observations")) ///
    nonotes addnote("All coefficients in percent. ln(births per day): 100*(exp(b)-1). Birth rate: 100*b divided by the pre-reform mean of the birth rate (12 months before each announcement: Jan-Dec 2017, Dec 2020-Nov 2021; Covid: Mar 2019-Feb 2020).")

display as text "Zero-cell rate: " %9.3f `zerocell'

log close
exit, clear STATA
