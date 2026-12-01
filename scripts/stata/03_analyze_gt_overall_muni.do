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
Inputs:     scripts/stata/_outputs/muni_month.dta
Outputs:    scripts/stata/_outputs/tab_gt_overall_muni_lbd.tex (lbd, 2 cols: common, muni trend)
            scripts/stata/_outputs/tab_gt_overall_muni_br.tex (br, 2 cols: common, muni trend)
            scripts/stata/_outputs/tab_gt_overall_muni_lbr.tex (lbr, 2 cols: common, muni trend)
            scripts/stata/_outputs/04_log.smcl
Run order:  After 01_data_cleaning.do
------------------------------------------------------------*/

version 17
clear all
set more off
set seed 12345
set sortseed 12345
cap log close
cap log close _all
capture mkdir "scripts/stata/_outputs"
log using "scripts/stata/_outputs/04_log.smcl", replace

capture confirm file "scripts/stata/_outputs/muni_month.dta"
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
use "scripts/stata/_outputs/muni_month.dta", clear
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

* researcher, 2026-12-01: lbr = ln(br), reintroduced in this script
* only, same zero-cell convention as lbd.
gen double lbr = ln(br) if births > 0
replace lbr = ln(0.01) if births == 0
assert !missing(lbr)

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
* researcher, 2026-12-01: + lbr (2 more models), this script only.
* ============================================================
regress lbd c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unemployed_avg avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_lbd_nat

regress lbd c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
    i.muni_code#c.t2 i.calendar_month unemployed_avg avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_lbd_muni

regress br c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unemployed_avg avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_br_nat

regress br c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
    i.muni_code#c.t2 i.calendar_month unemployed_avg avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_br_muni

regress lbr c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unemployed_avg avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_lbr_nat

regress lbr c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
    i.muni_code#c.t2 i.calendar_month unemployed_avg avg_net_wage_rsd, vce(cluster muni_code)
eststo gt_overall_lbr_muni

esttab gt_overall_lbd_nat gt_overall_lbd_muni gt_overall_br_nat gt_overall_br_muni gt_overall_lbr_nat gt_overall_lbr_muni, ///
    se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01)

esttab gt_overall_lbd_nat gt_overall_lbd_muni using "scripts/stata/_outputs/tab_gt_overall_muni_lbd.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common trend" "Muni-specific trend") ///
    nonotes addnote("Outcome: lbd = ln(births per day), zero cells: log(0.01) (G&T convention). Col 1: common quadratic trend, NOT municipality-interacted. Col 2: municipality-specific quadratic trend.")

esttab gt_overall_br_nat gt_overall_br_muni using "scripts/stata/_outputs/tab_gt_overall_muni_br.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common trend" "Muni-specific trend") ///
    nonotes addnote("Outcome: br = births per day / women_15_49 * 100,000 (raw, not logged). Col 1: common quadratic trend, NOT municipality-interacted. Col 2: municipality-specific quadratic trend.")

esttab gt_overall_lbr_nat gt_overall_lbr_muni using "scripts/stata/_outputs/tab_gt_overall_muni_lbr.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common trend" "Muni-specific trend") ///
    nonotes addnote("Outcome: lbr = ln(br), zero cells: log(0.01) (G&T convention). Col 1: common quadratic trend, NOT municipality-interacted. Col 2: municipality-specific quadratic trend.")

display as text "Zero-cell rate: " %9.3f `zerocell'

log close
exit, clear STATA
