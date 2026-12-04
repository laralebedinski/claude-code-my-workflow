/*------------------------------------------------------------
File:       08_analyze_gt_byethnicity_byparity_muni.do
Purpose:    Municipality-grain analogue of the archived district-level
            08_analyze_gt_byethnicity_byparity.do -- Gonzalez-
            Trommlerova design, by parity WITHIN each ethnicity group,
            at MUNICIPALITY resolution (researcher, 2026-09-30).
            Restricted to Roma and Serbian (researcher decision,
            matching district-level precedent). 04_'s exact equation
            run independently for each of 2 groups x 4 parities = 8
            cells. Unlike the archived district-level 08_ (which found
            zero district exclusions needed for any of its 8 cells),
            municipality-level cells are checked directly and dropped
            per-cell if a municipality has zero total births for that
            specific (group, parity) combination across the full
            window -- expected to be common at this resolution,
            reported not assumed.
            researcher, 2026-11-20: 2 trend types (common quadratic
            trend vs municipality-specific quadratic trend) per cell.
            One table PER OUTCOME; within each, 8 common/polynomial-
            trend columns first, then 8 municipality-specific-trend
            columns.
            researcher, 2026-11-26: bd/br are already on
            muni_parity_ethnicity_month.dta (01_data_cleaning.do, Step
            9, same grain -- only an ethnicity+parity filter and the
            zero-births exclusion are applied here, no further
            collapse), so no local days_c/rate recomputation is
            needed. Also fixed: the rate outcome previously referenced
            the removed `birthrate` column, and the two main
            16-column output tables were silently being written with
            ZERO models in them (`models_*_nat'/`models_*_muni' were
            declared but never appended to inside the loop) -- now
            appended after each eststo, so the tables actually contain
            all 16 columns.
            researcher, 2026-11-27: outcomes renamed from the generic
            Y/Y2/Y3 to their actual names -- lb = ln(bd), br =
            birthrate (raw, non-logged, already on
            muni_parity_ethnicity_month.dta). The previously added
            lnbirths outcome is dropped from these tables (not part of
            this outcome set).
            researcher, 2026-11-30: the third outcome, lbr = ln(br),
            is also dropped (01_'s lnbr column was removed; only
            lb/br remain). `lb` itself is then renamed to `lbd` for
            clarity against `bd`.
researcher, 2026-12-02: renamed from 07_ (shifted by the new 05_
            development-level heterogeneity script's insertion).
Inputs:     scripts/stata/data_out/muni_parity_ethnicity_month.dta
Outputs:    scripts/stata/tables/tab_gt_ethnparity_muni_lbd.tex (lbd, 16 cols)
            scripts/stata/tables/tab_gt_ethnparity_muni_br.tex (br, 16 cols)
            scripts/stata/logs/08_log.smcl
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
log using "scripts/stata/logs/08_log.smcl", replace

capture confirm file "scripts/stata/data_out/muni_parity_ethnicity_month.dta"
if _rc {
    display as error "muni_parity_ethnicity_month.dta not found -- run 01_data_cleaning.do first."
    log close
    exit 601
}
local ethn_groups Roma Serbian
local models_lbd_nat
local models_lbd_muni
local models_br_nat
local models_br_muni

foreach e of local ethn_groups {
    foreach p in 1 2 3 4 {
        display as text "================================================"
        display as text "`e', parity `p'"
        display as text "================================================"

        use "scripts/stata/data_out/muni_parity_ethnicity_month.dta", clear
        keep if my_ethn_mother == "`e'" & parity == `p'

        * ------------------------------------------------------------
        * Drop municipalities with ZERO total births for this
        * (group, parity) cell across the full window. Unlike the
        * archived district-level 08_ (0 districts ever needed this),
        * expected to be common at municipality grain -- computed
        * dynamically, reported explicitly.
        * ------------------------------------------------------------
        preserve
            collapse (sum) births, by(muni_code)
            keep if births == 0
            levelsof muni_code, local(drop_munis) missing
        restore

        quietly levelsof muni_code
        local ntotal : word count `r(levels)'

        if "`drop_munis'" != "" {
            local ndrop : word count `drop_munis'
            display as text "`e', parity `p': dropping `ndrop' of `ntotal' municipalities with zero total births across the full window."
            gen byte _drop = 0
            foreach d of local drop_munis {
                replace _drop = 1 if muni_code == `d'
            }
            drop if _drop == 1
            drop _drop
        }
        else {
            display as text "`e', parity `p': no municipalities with zero total births -- none dropped."
        }

        quietly count if births == 0
        display as text "`e', parity `p': municipality-months with N=0 (within retained municipalities): " r(N)
        display as text "Zero-cell rate: " %9.3f (r(N)/_N)
        local zerocell`e'`p' = (r(N)/_N)

        quietly levelsof muni_code
        local nclusters : word count `r(levels)'
        display as text "`e', parity `p': `nclusters' municipalities in sample (of 169 total)."

        * researcher, 2026-11-27: 2 outcomes, zero-cell convention
        * for lbd.
        gen double lbd = ln(bd) if births > 0
        replace lbd = ln(0.01) if births == 0
        assert !missing(lbd)

        assert !missing(br)

        gen conc_ym2 = ym(year_conc, month_conc)
        format conc_ym2 %tm
        quietly summarize conc_ym2
        local t0 = r(min)
        gen double t = conc_ym2 - `t0'
        gen double t2 = t^2

        * researcher, 2026-11-27: 2 (trend type) x 2 (outcome) = 4
        * models, covariates in all four.
        regress lbd c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
        eststo gt_`e'_p`p'_lbd_nat
        local models_lbd_nat `models_lbd_nat' gt_`e'_p`p'_lbd_nat

        regress lbd c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
            i.muni_code#c.t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
        eststo gt_`e'_p`p'_lbd_muni
        local models_lbd_muni `models_lbd_muni' gt_`e'_p`p'_lbd_muni

        regress br c.r1_c c.r2_c c.covid_c i.muni_code t t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
        eststo gt_`e'_p`p'_br_nat
        local models_br_nat `models_br_nat' gt_`e'_p`p'_br_nat

        regress br c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t ///
            i.muni_code#c.t2 i.calendar_month unempl_m_perc avg_net_wage_rsd, vce(cluster muni_code)
        eststo gt_`e'_p`p'_br_muni
        local models_br_muni `models_br_muni' gt_`e'_p`p'_br_muni
    }
}

esttab `models_lbd_nat' `models_lbd_muni', ///
    se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01)

esttab `models_br_nat' `models_br_muni', ///
    se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01)

local note_common `"Gonzalez-Trommlerova (2021) design, Section 6.2, by parity within ethnicity group, MUNICIPALITY grain. 8 INDEPENDENT regressions (Roma and Serbian only). Municipalities with zero total births for the (group, parity) cell across the full window dropped -- see log for counts. unempl_m_perc/avg_net_wage_rsd are the PARENT DISTRICT's values (no municipality-level source exists); included in every column. Cluster-robust SEs (muni_code) -- no wild cluster bootstrap; that correction is for few clusters, not needed here."'

* researcher, 2026-11-20: one table PER OUTCOME. Within each table,
* trend type is the column split: common (polynomial, non-interacted)
* trend first (8 cols), municipality-specific trend second (8 cols)
* -- 16 columns total per table.
esttab `models_lbd_nat' `models_lbd_muni' using "scripts/stata/tables/tab_gt_ethnparity_muni_lbd.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common Roma P1" "Common Roma P2" "Common Roma P3" "Common Roma P4+" "Common Serbian P1" "Common Serbian P2" "Common Serbian P3" "Common Serbian P4+" "Muni Roma P1" "Muni Roma P2" "Muni Roma P3" "Muni Roma P4+" "Muni Serbian P1" "Muni Serbian P2" "Muni Serbian P3" "Muni Serbian P4+") ///
    nonotes addnote("`note_common'" "Outcome: lbd = ln(births per day), zero cells: log(0.01) (G&T convention). Cols 1-8: common quadratic trend, NOT municipality-interacted. Cols 9-16: municipality-specific quadratic trend.")

esttab `models_br_nat' `models_br_muni' using "scripts/stata/tables/tab_gt_ethnparity_muni_br.tex", replace ///
    booktabs label se(3) b(3) ///
    keep(r1_c r2_c covid_c) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
    mtitles("Common Roma P1" "Common Roma P2" "Common Roma P3" "Common Roma P4+" "Common Serbian P1" "Common Serbian P2" "Common Serbian P3" "Common Serbian P4+" "Muni Roma P1" "Muni Roma P2" "Muni Roma P3" "Muni Roma P4+" "Muni Serbian P1" "Muni Serbian P2" "Muni Serbian P3" "Muni Serbian P4+") ///
    nonotes addnote("`note_common'" "Outcome: br = births per day / women_15_49 * 100,000 (raw, not logged). Cols 1-8: common quadratic trend, NOT municipality-interacted. Cols 9-16: municipality-specific quadratic trend.")

display as text "Done. By-parity-within-ethnicity (Roma, Serbian) Gonzalez-Trommlerova municipality regressions saved (2 outcomes x 2 trend types, one table per outcome)."
display as text "Zero-cell rate Serbian par1: " %9.3f `zerocellSerbian1'
display as text "Zero-cell rate Serbian par2: " %9.3f `zerocellSerbian2'
display as text "Zero-cell rate Serbian par3: " %9.3f `zerocellSerbian3'
display as text "Zero-cell rate Serbian par4: " %9.3f `zerocellSerbian4'
display as text "Zero-cell rate Roma par1: " %9.3f `zerocellRoma1'
display as text "Zero-cell rate Roma par2: " %9.3f `zerocellRoma2'
display as text "Zero-cell rate Roma par3: " %9.3f `zerocellRoma3'
display as text "Zero-cell rate Roma par4: " %9.3f `zerocellRoma4'

log close
exit, clear STATA
