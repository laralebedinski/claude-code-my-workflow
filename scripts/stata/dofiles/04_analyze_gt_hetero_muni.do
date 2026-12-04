/*------------------------------------------------------------
File:       04_analyze_gt_hetero_muni.do
Purpose:    Heterogeneity analysis (Gonzalez-Trommlerova-style subgroup
            heterogeneity), municipality grain, FULLY INTERACTED model
            (researcher, 2026-12-02). Three binary mother
            characteristics -- old, married, hedu (higher education) --
            each run as its own fully-interacted regression (every
            regressor interacted with the characteristic via Stata's
            `##' operator). Two outcomes (researcher, 2026-12-02: br
            added alongside lbd): lbd = ln(bd) (zero cells floored at
            ln(0.01), G&T convention) and br = the raw, non-logged
            birthrate (bd per 100,000 women 15-49).

            *** PLACEHOLDER DATA -- DO NOT CITE ANY RESULT BELOW ***
            01_data_cleaning.do has no individual/mother-level old,
            married, or hedu flags -- the Serbia birth-registry extract
            this project uses is muni x parity x ethnicity x month
            aggregates only, with no per-birth mother characteristics.
            That real split does not exist yet. This script therefore
            FABRICATES a placebo split: each municipality-month's real
            `births' (from muni_month.dta) is randomly divided 50/50
            into <var>=0 / <var>=1 (reproducible: set seed 12345 below),
            purely so the heterogeneity-regression machinery is written
            and ready to run the moment real data lands. Every
            coefficient, table, and zero-cell rate this script produces
            is meaningless noise over a coin flip -- NOT a finding.
            researcher's own instruction for the real data's shape:
            "assume that the data will come from a collapse (sum)
            births, by(muni_code okrug_code okrug_name <old/young>
            year_conc month_conc) where old/young takes values 0 or 1"
            -- when that real collapse exists, delete the
            "PLACEHOLDER BUILD" program below and replace each loop
            iteration's `build_placebo_split `hetvar'' call with a
            plain `use' of the real muni x `hetvar' x month .dta.
Inputs:     scripts/stata/data_out/muni_month.dta (births + covariates,
            source for the placeholder split; the REAL input will
            instead be a muni x <var> x month collapse per var)
Outputs:    scripts/stata/tables/tab_gt_hetero_muni_old_lbd.tex     (PLACEHOLDER)
            scripts/stata/tables/tab_gt_hetero_muni_old_br.tex      (PLACEHOLDER)
            scripts/stata/tables/tab_gt_hetero_muni_married_lbd.tex (PLACEHOLDER)
            scripts/stata/tables/tab_gt_hetero_muni_married_br.tex  (PLACEHOLDER)
            scripts/stata/tables/tab_gt_hetero_muni_hedu_lbd.tex    (PLACEHOLDER)
            scripts/stata/tables/tab_gt_hetero_muni_hedu_br.tex     (PLACEHOLDER)
            scripts/stata/data_out/PLACEHOLDER_muni_het_old_month.dta
            scripts/stata/data_out/PLACEHOLDER_muni_het_married_month.dta
            scripts/stata/data_out/PLACEHOLDER_muni_het_hedu_month.dta
            scripts/stata/logs/04_hetero_log.smcl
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
log using "scripts/stata/logs/04_hetero_log.smcl", replace

display as error "=============================================================="
display as error "PLACEHOLDER DATA: old / married / hedu below are a FAKE random"
display as error "50/50 split of real births -- NOT real mother characteristics."
display as error "No result in this script's output may be interpreted, reported,"
display as error "or cited. Replace the placeholder build once real data exists."
display as error "=============================================================="

capture confirm file "scripts/stata/data_out/muni_month.dta"
if _rc {
    display as error "muni_month.dta not found -- run 01_data_cleaning.do first."
    log close
    exit 601
}

* ============================================================
* PLACEHOLDER BUILD -- delete this program and the calls to it once
* the real muni x <var> x month collapse exists; replace each call
* below with `use "scripts/stata/data_out/muni_het_<var>_month.dta", clear'.
* Fabricates a reproducible random 50/50 split of each municipality-
* month's real births into `hetvar' = 0 / 1, then reproduces exactly
* the grain the researcher specified for the real data:
*   collapse (sum) births, by(muni_code okrug_code okrug_name
*       `hetvar' year_conc month_conc)
* ============================================================
program define build_placebo_split
    args hetvar

    use "scripts/stata/data_out/muni_month.dta", clear
    keep muni_code okrug_code okrug_name year_conc month_conc conc_ym ///
        births r1_c r2_c covid_c calendar_month unempl_m_perc avg_net_wage_rsd women_15_49

    * Fake 50/50 draw, binomial, reproducible via the seed set above.
    gen long births1 = rbinomial(births, 0.5)
    gen long births0 = births - births1
    drop births

    expand 2
    sort muni_code year_conc month_conc
    by muni_code year_conc month_conc: gen byte `hetvar' = _n - 1
    gen long births = cond(`hetvar' == 1, births1, births0)
    drop births1 births0

    * No-op given the construction above, but mirrors the real-data
    * grain literally, so swapping in the real file later is a one-line
    * change (just the preceding `use').
    collapse (sum) births (first) conc_ym r1_c r2_c covid_c calendar_month ///
        unempl_m_perc avg_net_wage_rsd women_15_49, by(muni_code okrug_code okrug_name `hetvar' year_conc month_conc)

    gen int last_day = day(mdy(month_conc + 1, 1, year_conc) - 1) if month_conc < 12
    replace last_day = 31 if month_conc == 12
    rename last_day days_c
    gen double bd = births / days_c

    gen double lbd = ln(bd) if births > 0
    replace lbd = ln(0.01) if births == 0
    assert !missing(lbd)

    gen double br = (bd / women_15_49) * 100000
    assert !missing(br)

    summarize conc_ym
    local t0 = r(min)
    gen double t = conc_ym - `t0'
    gen double t2 = t^2

    save "scripts/stata/data_out/PLACEHOLDER_muni_het_`hetvar'_month.dta", replace
end

* ============================================================
* researcher, 2026-12-02: one fully-interacted regression PER
* heterogeneity variable PER outcome PER trend type = 3 vars x 2
* outcomes x 2 trend types = 12 models total. "Fully interacted" =
* every regressor (treatment indicators, trend, municipality FE,
* calendar-month FE, covariates) interacted with the heterogeneity
* dummy via Stata's `##' operator, so the #`hetvar' coefficients are
* directly the group-1-vs-group-0 difference in each effect.
* ============================================================
foreach hetvar in old married hedu {
    display as text "================================================"
    display as text "Heterogeneity variable: `hetvar' (PLACEHOLDER split)"
    display as text "================================================"

    build_placebo_split `hetvar'

    quietly count if `hetvar' == 0
    local n0 = r(N)
    quietly count if `hetvar' == 1
    local n1 = r(N)
    display as text "`hetvar' == 0 cells: `n0'; `hetvar' == 1 cells: `n1' (PLACEHOLDER 50/50 split, not real)."

    quietly count if births == 0
    display as text "Zero-birth cells (within `hetvar' split): " r(N) " (rate " %9.3f (r(N)/_N) ")."

    * Parameter-count flag, not solved here: the muni-specific-trend
    * spec below doubles municipality FE and trend interactions (169
    * munis x 2 groups, plus their #c.t/#c.t2 interactions) --
    * expect a slow run and watch for convergence/rank-deficiency
    * warnings once this is pointed at real (possibly sparser) data.
    foreach outc in lbd br {
        regress `outc' i.`hetvar'##(c.r1_c c.r2_c c.covid_c i.muni_code c.t c.t2 i.calendar_month c.unempl_m_perc c.avg_net_wage_rsd), vce(cluster muni_code)
        eststo gt_hetero_`hetvar'_`outc'_nat

        regress `outc' i.`hetvar'##(c.r1_c c.r2_c c.covid_c i.muni_code i.muni_code#c.t i.muni_code#c.t2 i.calendar_month c.unempl_m_perc c.avg_net_wage_rsd), vce(cluster muni_code)
        eststo gt_hetero_`hetvar'_`outc'_muni

        esttab gt_hetero_`hetvar'_`outc'_nat gt_hetero_`hetvar'_`outc'_muni, ///
            se(3) b(3) ///
            keep(r1_c r2_c covid_c 1.`hetvar' 1.`hetvar'#c.r1_c 1.`hetvar'#c.r2_c 1.`hetvar'#c.covid_c) ///
            star(* 0.10 ** 0.05 *** 0.01)

        esttab gt_hetero_`hetvar'_`outc'_nat gt_hetero_`hetvar'_`outc'_muni using "scripts/stata/tables/tab_gt_hetero_muni_`hetvar'_`outc'.tex", replace ///
            booktabs label se(3) b(3) ///
            keep(r1_c r2_c covid_c 1.`hetvar' 1.`hetvar'#c.r1_c 1.`hetvar'#c.r2_c 1.`hetvar'#c.covid_c) ///
            star(* 0.10 ** 0.05 *** 0.01) ///
            stats(N r2, fmt(%9.0fc %9.3f) labels("Observations" "R-sq")) ///
            mtitles("Common trend" "Muni-specific trend") ///
            nonotes addnote("PLACEHOLDER DATA -- `hetvar' is a fake random 50/50 split of real births, NOT a real mother characteristic. Do not cite." "Outcome: `outc' (lbd = ln(births per day), zero cells floored at log(0.01), G&T convention; br = raw, non-logged birthrate per 100,000 women 15-49, no zero-cell adjustment needed). Fully interacted model: every regressor interacted with `hetvar' via Stata's ## operator. Col 1: common quadratic trend. Col 2: municipality-specific quadratic trend.")
    }
}

display as text "Done. PLACEHOLDER heterogeneity regressions (old/married/hedu x lbd/br, fully interacted, common/muni trend) saved."
display as error "Reminder: every number above is a coin-flip placeholder. Replace build_placebo_split with real data before reporting anything from this script."

log close
exit, clear STATA
