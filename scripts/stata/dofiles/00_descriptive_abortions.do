/*------------------------------------------------------------
File:       00_descriptive_abortions.do
Purpose:    Import the abortions raw data (Sheet1, A1:O15 -- the full
            extent of the sheet) and plot total abortions (Abortions)
            against abortions by choice (abort_choice) over time.
Inputs:     data/raw/abortions.xlsx
Outputs:    Figures/fig_vol_abortions.pdf / .png
            scripts/stata/logs/00_log.smcl
Run order:  Standalone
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
log using "scripts/stata/logs/00_log.smcl", replace

capture confirm file "data/raw/abortions.xlsx"
if _rc {
    display as error "data/raw/abortions.xlsx not found."
    log close
    exit 601
}

import excel "data/raw/abortions.xlsx", sheet("Sheet1") cellrange(A1:O15) firstrow clear

describe
list, clean

gen Abortions_th = Abortions / 1000
gen abort_choice_th = abort_choice / 1000

twoway ///
    (line Abortions_th Year, lcolor("29 53 87") lwidth(medthick)) ///
    (line abort_choice_th Year, lcolor("196 77 88") lwidth(medthick)), ///
    xtitle("Year") ytitle("Abortions (thousands)") ylabel(0(5)25) yscale(range(0 25)) ///
    xlabel(2010(5)2023) xscale(range(2010 2023)) ///
    legend(order(1 "Total abortions" 2 "Voluntary abortions") position(6) rows(1)) ///
    graphregion(color(white)) plotregion(margin(zero))

graph export "Figures/fig_vol_abortions.pdf", replace as(pdf)
graph export "Figures/fig_vol_abortions.png", replace as(png) width(2000)

log close
exit, clear STATA
