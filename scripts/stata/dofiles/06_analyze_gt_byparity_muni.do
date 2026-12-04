/*------------------------------------------------------------
File:       06_analyze_gt_byparity_muni.do
Purpose:    Municipality-grain analogue of the archived district-level
            06_analyze_gt_byparity.do -- Gonzalez-Trommlerova design,
            p = parity 1/2/3/4+, at MUNICIPALITY resolution (researcher,
            2026-09-30). 04_'s exact equation run INDEPENDENTLY once
            per parity, clustered at muni_code (169 clusters).
            researcher, 2026-11-20: 2 trend types (common quadratic
            trend vs municipality-specific quadratic trend) per parity.
            One table PER OUTCOME; within each, common/polynomial
            trend columns first, then municipality-specific trend
            columns.
            researcher, 2026-11-26: bd/br are already on
            muni_parity_month.dta (01_data_cleaning.do, Step 10, same
            grain -- only a parity filter is applied here, no further
            collapse), so no local days_c/rate/birthrate recomputation
            is needed. Previously this script also tried to build a
            third, never-completed outcome (`lY`) that was referenced
            in a regression without ever being generated -- removed.
            The two combined per-outcome tables promised by Outputs
            below are now actually produced as single files (they were
            previously split into 6 separate, partially broken files).
            researcher, 2026-11-27: outcomes renamed from the generic
            Y/Y2/Y3 to their actual names -- lb = ln(bd), br =
            birthrate (raw, non-logged, already on
            muni_parity_month.dta). The previously added lnbirths
            outcome is dropped from these tables (not part of this
            outcome set).
            researcher, 2026-11-30: the third outcome, lbr = ln(br),
            is also dropped (01_'s lnbr column was removed; only
            lb/br remain). `lb` itself is then renamed to `lbd` for
            clarity against `bd`.
researcher, 2026-12-02: renamed from 05_ -- 05_ now holds the new
            development-level (developed/underdev) heterogeneity script.
Inputs:     scripts/stata/data_out/muni_parity_month.dta
Outputs:    scripts/stata/tables/tab_gt_byparity_muni_lbd.tex (lbd, 8 cols: common P1-4, muni P1-4)
            scripts/stata/tables/tab_gt_byparity_muni_br.tex (br, 8 cols: common P1-4, muni P1-4)
            scripts/stata/logs/06_log.smcl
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
log using "scripts/stata/logs/06_log.smcl", replace

capture confirm file "scripts/stata/data_out/muni_parity_month.dta"
if _rc {
    display as error "muni_parity_month.dta not found -- run 01_data_cleaning.do first."
    log close
    exit 601
}
* ============================================================
* Pre-reform parity shares, for the b1^all vs weighted-b1^p
* cross-check below.
* ============================================================
preserve
    use "scripts/stata/data_out/muni_parity_month.dta", clear
    keep if conc_ym < ym(2018,1)
    collapse (sum) births, by(parity)
    egen double tot = total(births)
    gen double share = births / tot
    tempfile pre_shares
    save `pre_shares'
restore

local zerocell1
local zerocell2
local zerocell3
local zerocell4

local models_lbd_nat
local models_lbd_muni
local models_br_nat
local models_br_muni

foreach p in 1 2 3 4 {
    display as text "================================================"
    display as text "Parity `p'"
    display as text "================================================"

    use "scripts/stata/data_out/muni_parity_month.dta", clear
    keep if parity == `p'

    display as text "===== Zero-cell check: municipalities x months with N_mc = 0 ====="
    count if births == 0
    display as text "Zero-cell rate: " %9.3f (r(N)/_N)
    local zerocell`p' = (r(N)/_N)

    * researcher, 2026-11-27: 2 outcomes, zero-cell convention for lbd.
    gen double lbd = ln(bd) if births > 0
    replace lbd = ln(0.01) if births == 0
    assert !missing(lbd)

    assert !missing(br)

    quietly summarize conc_ym
    local t0 = r(min)
    gen double t = conc_ym - `t0'
    gen double t2 = t^2

    quietly levelsof muni_code
    local nclusters : word count `r(levels)'
    display as text "Parity `p': `nclusters' municipalities (clusters) in sample (expect 169)."

    * researcher, 2026-11-27: 2 (trend type) x 2 (outcome) = 4 models,
    * covariates in all four.
    regress lbd c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
    eststo gt_p`p'_lbd_nat
    local models_lbd_nat `models_lbd_nat' gt_p`p'_lbd_nat

    regress lbd c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
        i.muni_code#c.t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
    eststo gt_p`p'_lbd_muni
    local models_lbd_muni `models_lbd_muni' gt_p`p'_lbd_muni

    * Cross-check capture: b1 from the muni-trend+covariates spec,
    * lbd outcome -- the analogue of 03_'s muni-trend+covariates spec.
    matrix b`p' = e(b)
    local b1_p`p' = b`p'[1,1]

    regress br c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
    eststo gt_p`p'_br_nat
    local models_br_nat `models_br_nat' gt_p`p'_br_nat

    regress br c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
        i.muni_code#c.t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
    eststo gt_p`p'_br_muni
    local models_br_muni `models_br_muni' gt_p`p'_br_muni
}

* ============================================================
* Cross-check: b1^all (from 04_, hard-coded from its saved log/table)
* vs weighted average of b1^p, weighted by pre-reform parity shares.
* ============================================================
use `pre_shares', clear
local weighted_b1 = 0
foreach p in 1 2 3 4 {
    quietly summarize share if parity == `p'
    local s`p' = r(mean)
    local weighted_b1 = `weighted_b1' + `s`p''*`b1_p`p''
}
display as text "===== Cross-check: b1^all vs weighted average of b1^p ====="
display as text "See 03_analyze_gt_overall_muni.do's saved log for b1^all (muni-trend + covariates spec, lbd outcome)."
display as text "Weighted average of b1^p (weights = pre-reform parity shares): " %9.4f `weighted_b1'
display as text "Parity 1 share: " %9.3f `s1' ", b1^1: " %9.4f `b1_p1'
display as text "Parity 2 share: " %9.3f `s2' ", b1^2: " %9.4f `b1_p2'
display as text "Parity 3 share: " %9.3f `s3' ", b1^3: " %9.4f `b1_p3'
display as text "Parity 4 share: " %9.3f `s4' ", b1^4: " %9.4f `b1_p4'

esttab `models_lbd_nat' `models_lbd_muni', ///
    se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01)

esttab `models_br_nat' `models_br_muni', ///
    se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01)

* researcher, 2026-11-27: one table PER OUTCOME. Within each table,
* trend type is the column split: common (polynomial, non-interacted)
* trend first (4 cols, P1-4), municipality-specific trend second
* (4 cols, P1-4) -- 8 columns total per table.
esttab `models_lbd_nat' `models_lbd_muni' using "scripts/stata/tables/tab_gt_byparity_muni_lbd.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common P1" "Common P2" "Common P3" "Common P4+" "Muni P1" "Muni P2" "Muni P3" "Muni P4+") ///
    nonotes addnote("Outcome: lbd = ln(births per day), zero cells: log(0.01) (G&T convention). Cols 1-4: common quadratic trend, NOT municipality-interacted. Cols 5-8: municipality-specific quadratic trend.")

esttab `models_br_nat' `models_br_muni' using "scripts/stata/tables/tab_gt_byparity_muni_br.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common P1" "Common P2" "Common P3" "Common P4+" "Muni P1" "Muni P2" "Muni P3" "Muni P4+") ///
    nonotes addnote("Outcome: br = births per day / women_15_49 * 100,000 (raw, not logged). Cols 1-4: common quadratic trend, NOT municipality-interacted. Cols 5-8: municipality-specific quadratic trend.")

display as text "Done. By-parity Gonzalez-Trommlerova municipality regressions saved (2 outcomes x 2 trend types, one table per outcome)."

display as text "Zero-cell rate parity 1: " %9.3f `zerocell1'
display as text "Zero-cell rate parity 2: " %9.3f `zerocell2'
display as text "Zero-cell rate parity 3: " %9.3f `zerocell3'
display as text "Zero-cell rate parity 4: " %9.3f `zerocell4'

log close
exit, clear STATA
