/*------------------------------------------------------------
File:       07_analyze_gt_byethnicity_muni.do
Purpose:    Municipality-grain analogue of the archived district-level
            07_analyze_gt_byethnicity.do -- Gonzalez-Trommlerova
            design, p = ethnic group, at MUNICIPALITY resolution
            (researcher, 2026-09-30). Restricted to Serbian and Roma
            only (researcher decision 2026-09-30, matching the
            district-level precedent and ADR-0003's disclosure-risk
            flag for finer-grained ethnicity cross-tabs). Same
            dynamic zero-total-births exclusion logic as the
            archived district-level 07_, now at municipality grain --
            expect FAR more exclusions than the 1-2 districts seen at
            district level (169 small units vs 25 aggregated ones);
            reported explicitly, not assumed.
            researcher, 2026-11-20: 2 trend types (common quadratic
            trend vs municipality-specific quadratic trend) per group.
            One table PER OUTCOME; within each, common/polynomial
            trend columns first, then municipality-specific trend
            columns.
            researcher, 2026-11-26: bd/br are already on
            muni_ethnicity_month.dta (01_data_cleaning.do, Step 11,
            same grain -- only an ethnicity filter and the zero-births
            exclusion are applied here, no further collapse), so no
            local days_c/rate recomputation is needed. Also fixed:
            the per-day outcome previously referenced the removed
            `birthrate` column, and the per-day/rate outcomes' roles
            were swapped relative to 03_/04_/07_'s convention (per-day
            outcome first, rate outcome second) -- now consistent
            across all four analysis scripts. The two combined
            per-outcome tables promised by Outputs below are now
            produced as single 4-column files (they were previously
            split into 4 separate 2-column files).
            researcher, 2026-11-27: outcomes renamed from the generic
            Y/Y2/Y3 to their actual names -- lb = ln(bd), br =
            birthrate (raw, non-logged, already on
            muni_ethnicity_month.dta). The previously added lnbirths
            outcome is dropped from these tables (not part of this
            outcome set).
            researcher, 2026-11-30: the third outcome, lbr = ln(br),
            is also dropped (01_'s lnbr column was removed; only
            lb/br remain). `lb` itself is then renamed to `lbd` for
            clarity against `bd`.
researcher, 2026-12-02: renamed from 06_ (shifted by the new 05_
            development-level heterogeneity script's insertion).
Inputs:     scripts/stata/data_out/muni_ethnicity_month.dta
Outputs:    scripts/stata/tables/tab_gt_byethnicity_muni_lbd.tex (lbd, 4 cols: common Serbian/Roma, muni Serbian/Roma)
            scripts/stata/tables/tab_gt_byethnicity_muni_br.tex (br, 4 cols: common Serbian/Roma, muni Serbian/Roma)
            scripts/stata/logs/07_log.smcl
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
log using "scripts/stata/logs/07_log.smcl", replace

capture confirm file "scripts/stata/data_out/muni_ethnicity_month.dta"
if _rc {
    display as error "muni_ethnicity_month.dta not found -- run 01_data_cleaning.do first."
    log close
    exit 601
}
local groups Serbian Roma
local zerocellSerbian
local zerocellRoma

foreach e of local groups {
    display as text "================================================"
    display as text "Ethnicity group: `e'"
    display as text "================================================"

    use "scripts/stata/data_out/muni_ethnicity_month.dta", clear
    keep if my_ethn_mother == "`e'"

    * ------------------------------------------------------------
    * Drop municipalities with ZERO total births for this group
    * across the full window (can't support a trend). Computed
    * dynamically, reported explicitly -- expect many more than the
    * 1-2 districts seen at district level.
    * ------------------------------------------------------------
    preserve
        collapse (sum) births, by(muni_code)
        keep if births == 0
        local ndrop = _N
        levelsof muni_code, local(drop_munis) missing
    restore

    quietly levelsof muni_code
    local ntotal : word count `r(levels)'

    if "`drop_munis'" != "" {
        local ndrop : word count `drop_munis'
        display as text "`e': dropping `ndrop' of `ntotal' municipalities with zero total births across the full window."
        display as text "`e': dropped municipality codes: `drop_munis'"
        gen byte _drop = 0
        foreach d of local drop_munis {
            replace _drop = 1 if muni_code == `d'
        }
        drop if _drop == 1
        drop _drop
    }
    else {
        display as text "`e': no municipalities with zero total births -- none dropped."
    }

    quietly levelsof muni_code
    local nclusters : word count `r(levels)'
    display as text "`e': `nclusters' municipalities (clusters) in estimation sample (of 169 total)."

    quietly count if births == 0
    display as text "`e': municipality-months with N=0 (within retained municipalities): " r(N) " (rate: " %9.3f (r(N)/_N) ")"
    local zerocell`e' = (r(N)/_N)

    * researcher, 2026-11-27: 2 outcomes, zero-cell convention for lbd.
    gen double lbd = ln(bd) if births > 0
    replace lbd = ln(0.01) if births == 0
    assert !missing(lbd)

    assert !missing(br)

    quietly summarize conc_ym
    local t0 = r(min)
    gen double t = conc_ym - `t0'
    gen double t2 = t^2

    * researcher, 2026-11-27: 2 (trend type) x 2 (outcome) = 4 models,
    * covariates in all four.
    regress lbd c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
    eststo gt_`e'_lbd_nat

    regress lbd c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
        i.muni_code#c.t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
    eststo gt_`e'_lbd_muni

    regress br c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
    eststo gt_`e'_br_nat

    regress br c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
        i.muni_code#c.t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
    eststo gt_`e'_br_muni
}

esttab gt_Serbian_lbd_nat gt_Roma_lbd_nat gt_Serbian_lbd_muni gt_Roma_lbd_muni, ///
    se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01)

esttab gt_Serbian_br_nat gt_Roma_br_nat gt_Serbian_br_muni gt_Roma_br_muni, ///
    se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01)

local note_common `"Gonzalez-Trommlerova (2021) design, Section 6.2, by ethnicity group (Serbian/Roma only), MUNICIPALITY grain. Municipalities with zero total births for the group across the full window dropped -- see log for counts. unempl_m_perc/avg_net_wage_rsd are the PARENT DISTRICT's values (no municipality-level source exists); included in every column. Cluster-robust SEs (muni_code)."'

* researcher, 2026-11-20: one table PER OUTCOME. Within each table,
* trend type is the column split: common (polynomial, non-interacted)
* trend first (2 cols: Serbian, Roma), municipality-specific trend
* second (2 cols) -- 4 columns total per table.
esttab gt_Serbian_lbd_nat gt_Roma_lbd_nat gt_Serbian_lbd_muni gt_Roma_lbd_muni using "scripts/stata/tables/tab_gt_byethnicity_muni_lbd.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common: Serbian" "Common: Roma" "Muni: Serbian" "Muni: Roma") ///
    nonotes addnote("`note_common'" "Outcome: lbd = ln(births per day), zero cells: log(0.01) (G&T convention). Cols 1-2: common quadratic trend, NOT municipality-interacted. Cols 3-4: municipality-specific quadratic trend.")

esttab gt_Serbian_br_nat gt_Roma_br_nat gt_Serbian_br_muni gt_Roma_br_muni using "scripts/stata/tables/tab_gt_byethnicity_muni_br.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common: Serbian" "Common: Roma" "Muni: Serbian" "Muni: Roma") ///
    nonotes addnote("`note_common'" "Outcome: br = births per day / women_15_49 * 100,000 (raw, not logged). Cols 1-2: common quadratic trend, NOT municipality-interacted. Cols 3-4: municipality-specific quadratic trend.")

display as text "Done. By-ethnicity Gonzalez-Trommlerova municipality regressions saved (2 outcomes x 2 trend types, one table per outcome)."
display as text "Zero-cell rate Serbian: " %9.3f `zerocellSerbian'
display as text "Zero-cell rate Roma: " %9.3f `zerocellRoma'

log close
exit, clear STATA
