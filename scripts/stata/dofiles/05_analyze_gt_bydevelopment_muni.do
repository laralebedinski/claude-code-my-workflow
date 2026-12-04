/*------------------------------------------------------------
File:       05_analyze_gt_bydevelopment_muni.do
Purpose:    Heterogeneity analysis by municipality development level
            (researcher, 2026-12-02), municipality grain, FULLY
            INTERACTED model -- same structure as
            04_analyze_gt_hetero_muni.do's old/married/hedu loop, but
            using REAL data: `developed' and `underdev' are actual
            municipality-level covariates built in 01_data_cleaning.do
            (Step 8c) from the 2014 development-group classification,
            not a placeholder split. Two binary heterogeneity
            variables, each run as its own fully-interacted
            regression (every regressor interacted with the
            characteristic via Stata's `##' operator):
              - developed = 1 if development group 1-2, 0 if group 3-5
              - underdev  = 1 if development group 4, 0 otherwise
            Two outcomes (researcher, 2026-12-02: br added alongside
            lbd): lbd = ln(bd) (zero cells floored at ln(0.01), G&T
            convention) and br = the raw, non-logged birthrate (bd
            per 100,000 women 15-49) -- already on muni_month.dta, no
            recomputation needed.
Inputs:     scripts/stata/data_out/muni_month.dta (births + covariates
            + developed/underdev, already on the file from
            01_data_cleaning.do's Step 8c)
Outputs:    scripts/stata/tables/tab_gt_bydevelopment_muni_developed_lbd.tex
            scripts/stata/tables/tab_gt_bydevelopment_muni_developed_br.tex
            scripts/stata/tables/tab_gt_bydevelopment_muni_underdev_lbd.tex
            scripts/stata/tables/tab_gt_bydevelopment_muni_underdev_br.tex
            scripts/stata/logs/05_log.smcl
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
log using "scripts/stata/logs/05_log.smcl", replace

capture confirm file "scripts/stata/data_out/muni_month.dta"
if _rc {
    display as error "muni_month.dta not found -- run 01_data_cleaning.do first."
    log close
    exit 601
}

use "scripts/stata/data_out/muni_month.dta", clear

count if missing(developed)
display as text "Rows with missing developed: " r(N) " (expect 0)."
count if missing(underdev)
display as text "Rows with missing underdev: " r(N) " (expect 0)."

gen double lbd = ln(bd) if births > 0
replace lbd = ln(0.01) if births == 0
assert !missing(lbd)

assert !missing(br)

summarize conc_ym
local t0 = r(min)
gen double t = conc_ym - `t0'
gen double t2 = t^2

quietly levelsof muni_code
local nclusters : word count `r(levels)'
display as text "Municipalities (clusters) in estimation sample: `nclusters' (expect 169)."

* ============================================================
* researcher, 2026-12-02: one fully-interacted regression PER
* heterogeneity variable PER outcome PER trend type = 2 vars x 2
* outcomes x 2 trend types = 8 models total. "Fully interacted" =
* every regressor (treatment indicators, trend, municipality FE,
* calendar-month FE, covariates) interacted with the heterogeneity
* dummy via Stata's `##' operator, so the #`hetvar' coefficients are
* directly the group-1-vs-group-0 difference in each effect.
* ============================================================
foreach hetvar in developed underdev {
    display as text "================================================"
    display as text "Heterogeneity variable: `hetvar'"
    display as text "================================================"

    quietly count if `hetvar' == 0
    local n0 = r(N)
    quietly count if `hetvar' == 1
    local n1 = r(N)
    display as text "`hetvar' == 0 cells: `n0'; `hetvar' == 1 cells: `n1'."

    foreach outc in lbd br {
        regress `outc' i.`hetvar'##(c.r1_c c.r2_c c.covid_c i.muni_code c.t c.t2 i.calendar_month c.unempl_m_perc c.avg_net_wage_rsd), vce(cluster muni_code)
        eststo gt_bydev_`hetvar'_`outc'_nat

        regress `outc' i.`hetvar'##(c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t i.muni_code#c.t2 i.calendar_month c.unempl_m_perc c.avg_net_wage_rsd), vce(cluster muni_code)
        eststo gt_bydev_`hetvar'_`outc'_muni

        esttab gt_bydev_`hetvar'_`outc'_nat gt_bydev_`hetvar'_`outc'_muni, ///
            se(3) b(3) ///
            keep(r1_c r2_c covid_c 1.`hetvar' 1.`hetvar'#c.r1_c 1.`hetvar'#c.r2_c 1.`hetvar'#c.covid_c) ///
            star(* 0.10 ** 0.05 *** 0.01)

        esttab gt_bydev_`hetvar'_`outc'_nat gt_bydev_`hetvar'_`outc'_muni using "scripts/stata/tables/tab_gt_bydevelopment_muni_`hetvar'_`outc'.tex", replace ///
            booktabs label se(3) b(3) ///
            keep(r1_c r2_c covid_c 1.`hetvar' 1.`hetvar'#c.r1_c 1.`hetvar'#c.r2_c 1.`hetvar'#c.covid_c) ///
            star(* 0.10 ** 0.05 *** 0.01) ///
            stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
            mtitles("Common trend" "Muni-specific trend") ///
            nonotes addnote("Outcome: `outc' (lbd = ln(births per day), zero cells floored at log(0.01), G&T convention; br = raw, non-logged birthrate per 100,000 women 15-49). `hetvar' from the 2014 municipality development-group classification (01_data_cleaning.do, Step 8c). Fully interacted model: every regressor interacted with `hetvar' via Stata's ## operator. Col 1: common quadratic trend. Col 2: municipality-specific quadratic trend.")
    }
}

display as text "Done. Development-level heterogeneity regressions (developed/underdev x lbd/br, fully interacted, common/muni trend) saved."

log close
exit, clear STATA
