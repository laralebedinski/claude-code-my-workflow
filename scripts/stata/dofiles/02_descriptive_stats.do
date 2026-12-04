/*------------------------------------------------------------
File:       02_descriptive_stats.do
Purpose:    Descriptive scatter plots of births and two derived
            outcomes (br = births/day scaled per 100,000 women 15-49;
            bd = births/day) by month of conception, reform/Covid
            dates marked: national, by region, region 4 by district,
            by parity, by ethnicity, Roma/Serbian by parity, Roma by 6
            districts.
            Rewritten (researcher, 2026-11-26) to: (1) read the
            municipality-grain outputs of 01_data_cleaning.do instead
            of the archived district-level file this script previously
            pointed at; (2) plot births, br, bd as separate
            scatter-plot figures per structure instead of a single
            births line+12-month moving average; (3) correct
            y-axis/title wording from "Conceptions" to "Births" (the
            data are births, organized by month of conception, not
            conception events).
            Every structure's own grain differs from 01_'s saved
            grains (each one pools ACROSS municipalities, which 01_
            never does), so births/women_15_49 are re-summed fresh at
            each structure's own grouping, then days_c/bd/br are
            regenerated locally -- never read off 01_'s own
            bd/br/lnbr columns, which are municipality-level and not
            valid once municipalities are pooled together.
Inputs:     scripts/stata/data_out/muni_parity_ethnicity_month.dta
            scripts/stata/data_out/muni_parity_month.dta
            scripts/stata/data_out/muni_ethnicity_month.dta
            scripts/stata/data_out/muni_month.dta
Outputs:    scripts/stata/graphs/fig_series_national_{births,br,bd}.pdf / .png
            scripts/stata/graphs/fig_series_byregion_{births,br,bd}.pdf / .png
            scripts/stata/graphs/fig_series_region4_bydistrict_{births,br,bd}.pdf / .png
            scripts/stata/graphs/fig_series_byparity_{births,br,bd}.pdf / .png
            scripts/stata/graphs/fig_series_byethnicity_{births,br,bd}.pdf / .png
            scripts/stata/graphs/fig_series_roma_byparity_{births,br,bd}.pdf / .png
            scripts/stata/graphs/fig_series_roma_bydistrict_{births,br,bd}.pdf / .png
            scripts/stata/graphs/fig_series_serbian_byparity_{births,br,bd}.pdf / .png
            scripts/stata/tables/tab_series_monthly.csv
            scripts/stata/logs/02_log.smcl
Run order:  After 01_data_cleaning.do
------------------------------------------------------------*/

version 17
clear all
set more off
set scheme s1color   // white graph background (researcher, 2026-11-26)
set seed 12345
set sortseed 12345
cap log close
cap log close _all
cap cd "/Users/laralebedinski/Library/CloudStorage/Dropbox/research/AI/my-project/"
capture mkdir "scripts/stata/data_out"
capture mkdir "scripts/stata/logs"
capture mkdir "scripts/stata/tables"
capture mkdir "scripts/stata/graphs"
log using "scripts/stata/logs/02_log.smcl", replace

foreach f in "muni_parity_ethnicity_month.dta" "muni_parity_month.dta" "muni_ethnicity_month.dta" "muni_month.dta" {
    capture confirm file "scripts/stata/data_out/`f'"
    if _rc {
        display as error "`f' not found -- run 01_data_cleaning.do first."
        log close
        exit 601
    }
}

label define paritylbl 1 "Parity 1" 2 "Parity 2" 3 "Parity 3" 4 "Parity 4+"

* ============================================================
* Helpers (researcher, 2026-11-26): bd/br are rebuilt at every
* structure's own grain below (each pools over a different set of
* municipalities/dimensions), with the identical formula each time --
* factored into one program so the 8 call sites can't silently drift
* apart. outc_ytitle sets the caller's `ytxt' local via c_local, so
* each outcome's y-axis wording is defined once, not 8 times.
* ============================================================
program drop _all
program define gen_bd_br
    args label

    gen int last_day = day(mdy(month_conc + 1, 1, year_conc) - 1) if month_conc < 12
    replace last_day = 31 if month_conc == 12
    rename last_day days_c

    gen double bd = births / days_c
    gen double br = (bd / women_15_49) * 100000
    count if missing(br)
    display as text "Rows with missing br (`label'): " r(N) " (expect 0)."
end

program define outc_ytitle
    args outc
    if "`outc'" == "births" c_local ytxt "Births"
    if "`outc'" == "br"     c_local ytxt "Births per 100,000 women aged 15-49"
    if "`outc'" == "bd"     c_local ytxt "Births per day"
end

* ============================================================
* 1. National (overall level): pool parity and ethnicity (already
*    pooled in muni_month.dta), pool across municipalities.
* ============================================================
use "scripts/stata/data_out/muni_month.dta", clear
quietly summarize births
local total_in = r(sum)

collapse (sum) births women_15_49, by(year_conc month_conc)
quietly summarize births
assert `total_in' == r(sum)

gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm
sort conc_ym

gen_bd_br "national"

keep year_conc month_conc conc_ym births br bd
export delimited using "scripts/stata/tables/tab_series_monthly.csv", replace

foreach outc in births br bd {
    outc_ytitle "`outc'"

    twoway (scatter `outc' conc_ym, mcolor(navy) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        note("Red dashed = reform announcements (Dec 2017, Nov 2021).")
    graph export "scripts/stata/graphs/fig_series_national_`outc'.pdf", replace as(pdf)
    graph export "scripts/stata/graphs/fig_series_national_`outc'.png", replace as(png) width(2000)
}

* ============================================================
* 2. By region. Standard Serbian NUTS-2 statistical regions, built
*    from okrug_code (same inlist() mapping as before this rewrite).
*    Pool across municipalities within each region.
* ============================================================
use "scripts/stata/data_out/muni_month.dta", clear
quietly summarize births
local total_in = r(sum)

label define regionlbl 1 "Belgrade" 2 "Vojvodina" ///
    3 "Sumadija and Western Serbia" 4 "Southern and Eastern Serbia"

gen byte region = .
replace region = 1 if okrug_code == 0
replace region = 2 if inlist(okrug_code, 1, 2, 3, 4, 5, 6, 7)
replace region = 3 if inlist(okrug_code, 8, 9, 12, 13, 16, 17, 18, 19)
replace region = 4 if inlist(okrug_code, 10, 11, 14, 15, 20, 21, 22, 23, 24)
label values region regionlbl
assert !missing(region)

collapse (sum) births women_15_49, by(region year_conc month_conc)
quietly summarize births
assert `total_in' == r(sum)

gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm
sort region conc_ym

gen_bd_br "by region"

foreach outc in births br bd {
    outc_ytitle "`outc'"

    if "`outc'" == "br" | "`outc'" == "births" | "`outc'" == "bd" {
        * br/births/bd: one panel per region, combined into one 2x2 graph.
        local panels ""
        forvalues r = 1/4 {
            local lbl : label regionlbl `r'
            twoway (scatter `outc' conc_ym if region == `r', mcolor(navy) msize(small)), ///
                xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
                xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
                xtitle("Conception month") ytitle("") ///
                ylabel(, angle(horizontal)) ///
                title("`lbl'", size(medium)) legend(off) ///
                name(reg_`outc'_`r', replace) nodraw
            local panels `panels' reg_`outc'_`r'
        }
        graph combine `panels', rows(2) cols(2) xsize(10) ysize(8) ///
            l1title("`ytxt'", size(small) orientation(horizontal)) ///
            note("Red dashed = reform announcements (Dec 2017, Nov 2021). Separate y-axis scales per panel.", size(vsmall))
        graph export "scripts/stata/graphs/fig_series_byregion_`outc'.pdf", replace as(pdf)
        graph export "scripts/stata/graphs/fig_series_byregion_`outc'.png", replace as(png) width(2000)
        continue
    }

    twoway (scatter `outc' conc_ym if region == 1, mcolor(navy) msize(small)) ///
           (scatter `outc' conc_ym if region == 2, mcolor(red) msize(small)) ///
           (scatter `outc' conc_ym if region == 3, mcolor(green) msize(small)) ///
           (scatter `outc' conc_ym if region == 4, mcolor(orange) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'", orientation(horizontal)) ///
        ylabel(, angle(horizontal)) ///
        legend(order(1 "Belgrade" 2 "Vojvodina" 3 "Sumadija/W. Serbia" 4 "S./E. Serbia") rows(2) position(6)) ///
        note("Red dashed = reform announcements (Dec 2017, Nov 2021).")
    graph export "scripts/stata/graphs/fig_series_byregion_`outc'.pdf", replace as(pdf)
    graph export "scripts/stata/graphs/fig_series_byregion_`outc'.png", replace as(png) width(2000)
}

* ============================================================
* 3. Region 4 (Southern and Eastern Serbia), by district. Pool
*    across municipalities within each of the 9 districts.
* ============================================================
use "scripts/stata/data_out/muni_month.dta", clear
label define region4distlbl 10 "Podunavski" 11 "Branicevski" 14 "Borski" ///
    15 "Zajecarski" 20 "Nisavski" 21 "Toplicki" 22 "Pirotski" ///
    23 "Jablanicki" 24 "Pcinjski"
keep if inlist(okrug_code, 10, 11, 14, 15, 20, 21, 22, 23, 24)
label values okrug_code region4distlbl
quietly summarize births
local total_in = r(sum)

collapse (sum) births women_15_49, by(okrug_code year_conc month_conc)
quietly summarize births
assert `total_in' == r(sum)

gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm
sort okrug_code conc_ym

gen_bd_br "region 4 by district"

foreach outc in births br bd {
    outc_ytitle "`outc'"

    if "`outc'" == "br" | "`outc'" == "births" | "`outc'" == "bd" {
        * br/births/bd: one panel per district (9), combined into one 3x3 graph.
        local panels ""
        foreach d in 10 11 14 15 20 21 22 23 24 {
            local lbl : label region4distlbl `d'
            twoway (scatter `outc' conc_ym if okrug_code == `d', mcolor(navy) msize(small)), ///
                xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
                xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
                xtitle("Conception month") ytitle("") ///
                xlabel(`=ym(2010,1)' `=ym(2016,1)' `=ym(2022,1)', format(%tmCCYY)) ///
                ylabel(#3, angle(0)) ///
                title("`lbl'", size(medium)) legend(off) ///
                name(r4_`outc'_`d', replace) nodraw
            local panels `panels' r4_`outc'_`d'
        }
        graph combine `panels', rows(3) cols(3) xsize(10) ysize(9) ///
            l1title("`ytxt'", size(small)) ///
            note("Red dashed = reform announcements (Dec 2017, Nov 2021). Separate y-axis scales per panel.", size(vsmall))
        graph export "scripts/stata/graphs/fig_series_region4_bydistrict_`outc'.pdf", replace as(pdf)
        graph export "scripts/stata/graphs/fig_series_region4_bydistrict_`outc'.png", replace as(png) width(2000)
        continue
    }

    twoway (scatter `outc' conc_ym if okrug_code == 10, mcolor(navy) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 11, mcolor(red) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 14, mcolor(green) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 15, mcolor(orange) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 20, mcolor(purple) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 21, mcolor(gs8) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 22, mcolor(maroon) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 23, mcolor(teal) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 24, mcolor(lime) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        legend(order(1 "Podunavski" 2 "Branicevski" 3 "Borski" 4 "Zajecarski" ///
            5 "Nisavski" 6 "Toplicki" 7 "Pirotski" 8 "Jablanicki" 9 "Pcinjski") rows(3) position(6)) ///
        note("Red dashed = reform announcements (Dec 2017, Nov 2021).")
    graph export "scripts/stata/graphs/fig_series_region4_bydistrict_`outc'.pdf", replace as(pdf)
    graph export "scripts/stata/graphs/fig_series_region4_bydistrict_`outc'.png", replace as(png) width(2000)
}

* ============================================================
* 4. By parity (national, ethnicity pooled). Pool across
*    municipalities, keep parity.
* ============================================================
use "scripts/stata/data_out/muni_parity_month.dta", clear
label values parity paritylbl
quietly summarize births
local total_in = r(sum)

collapse (sum) births women_15_49, by(parity year_conc month_conc)
quietly summarize births
assert `total_in' == r(sum)

gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm
sort parity conc_ym

gen_bd_br "by parity"

foreach outc in births br bd {
    outc_ytitle "`outc'"

    twoway (scatter `outc' conc_ym if parity == 1, mcolor(navy) msize(small)) ///
           (scatter `outc' conc_ym if parity == 2, mcolor(red) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        title("Parity 1 and 2") legend(order(1 "Parity 1" 2 "Parity 2") rows(1) position(6)) ///
        name(natl_panel_low, replace)

    twoway (scatter `outc' conc_ym if parity == 3, mcolor(green) msize(small)) ///
           (scatter `outc' conc_ym if parity == 4, mcolor(orange) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        title("Parity 3 and 4+") legend(order(1 "Parity 3" 2 "Parity 4+") rows(1) position(6)) ///
        name(natl_panel_high, replace)

    graph combine natl_panel_low natl_panel_high, rows(2) altshrink ///
        xsize(8) ysize(11) ///
        note("Reform announcements: Dec 2017, Nov 2021. Note different y-axis scales.", size(vsmall))
    graph export "scripts/stata/graphs/fig_series_byparity_`outc'.pdf", replace as(pdf)
    graph export "scripts/stata/graphs/fig_series_byparity_`outc'.png", replace as(png) width(2000)
}

* ============================================================
* 5. By ethnicity (national, parity pooled). Pool across
*    municipalities, keep ethnicity.
* ============================================================
use "scripts/stata/data_out/muni_ethnicity_month.dta", clear
label define ethnlbl 1 "Serbian" 2 "Hungarian" 3 "Bosniak" 4 "Roma" 5 "Albanian" 6 "other"
gen byte ethn_id = .
replace ethn_id = 1 if my_ethn_mother == "Serbian"
replace ethn_id = 2 if my_ethn_mother == "Hungarian"
replace ethn_id = 3 if my_ethn_mother == "Bosniak"
replace ethn_id = 4 if my_ethn_mother == "Roma"
replace ethn_id = 5 if my_ethn_mother == "Albanian"
replace ethn_id = 6 if my_ethn_mother == "other"
label values ethn_id ethnlbl
assert !missing(ethn_id)
quietly summarize births
local total_in = r(sum)

collapse (sum) births women_15_49, by(ethn_id year_conc month_conc)
quietly summarize births
assert `total_in' == r(sum)

gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm
sort ethn_id conc_ym

gen_bd_br "by ethnicity"

foreach outc in births br bd {
    outc_ytitle "`outc'"

    twoway (scatter `outc' conc_ym if ethn_id == 1, mcolor(navy) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        title("Serbian") legend(off) name(ethn_panel_serbian, replace)

    twoway (scatter `outc' conc_ym if ethn_id == 2, mcolor(red) msize(small)) ///
           (scatter `outc' conc_ym if ethn_id == 3, mcolor(green) msize(small)) ///
           (scatter `outc' conc_ym if ethn_id == 4, mcolor(orange) msize(small)) ///
           (scatter `outc' conc_ym if ethn_id == 5, mcolor(purple) msize(small)) ///
           (scatter `outc' conc_ym if ethn_id == 6, mcolor(gs8) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        title("Hungarian, Bosniak, Roma, Albanian, other") ///
        legend(order(1 "Hungarian" 2 "Bosniak" 3 "Roma" 4 "Albanian" 5 "other") rows(2) position(6)) ///
        name(ethn_panel_others, replace)

    graph combine ethn_panel_serbian ethn_panel_others, rows(2) altshrink ///
        xsize(8) ysize(11) ///
        note("Reform announcements: Dec 2017, Nov 2021. Note different y-axis scales.", size(vsmall))
    graph export "scripts/stata/graphs/fig_series_byethnicity_`outc'.pdf", replace as(pdf)
    graph export "scripts/stata/graphs/fig_series_byethnicity_`outc'.png", replace as(png) width(2000)
}

* ============================================================
* 6. Roma, by parity. Pool across municipalities, keep parity.
* ============================================================
use "scripts/stata/data_out/muni_parity_ethnicity_month.dta", clear
label values parity paritylbl
keep if my_ethn_mother == "Roma"
quietly summarize births
local total_in = r(sum)

collapse (sum) births women_15_49, by(parity year_conc month_conc)
quietly summarize births
assert `total_in' == r(sum)

gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm
sort parity conc_ym

gen_bd_br "Roma by parity"

foreach outc in births br bd {
    outc_ytitle "`outc'"

    twoway (scatter `outc' conc_ym if parity == 1, mcolor(navy) msize(small)) ///
           (scatter `outc' conc_ym if parity == 2, mcolor(red) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        title("Parity 1 and 2") legend(order(1 "Parity 1" 2 "Parity 2") rows(1) position(6)) ///
        name(roma_panel_low, replace)

    twoway (scatter `outc' conc_ym if parity == 3, mcolor(green) msize(small)) ///
           (scatter `outc' conc_ym if parity == 4, mcolor(orange) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        title("Parity 3 and 4+") legend(order(1 "Parity 3" 2 "Parity 4+") rows(1) position(6)) ///
        name(roma_panel_high, replace)

    graph combine roma_panel_low roma_panel_high, rows(2) altshrink ///
        xsize(8) ysize(11) ///
        note("Reform announcements: Dec 2017, Nov 2021. Roma mothers only. Note different y-axis scales.", size(vsmall))
    graph export "scripts/stata/graphs/fig_series_roma_byparity_`outc'.pdf", replace as(pdf)
    graph export "scripts/stata/graphs/fig_series_roma_byparity_`outc'.png", replace as(png) width(2000)
}

* ============================================================
* 7. Roma, by district -- the 6 districts with the most Roma births.
*    Pool across municipalities within each district.
* ============================================================
use "scripts/stata/data_out/muni_ethnicity_month.dta", clear
label define romadistlbl 0 "Grad Beograd" 6 "Juzno-backi" 20 "Nisavski" ///
    4 "Juzno-banatski" 23 "Jablanicki" 2 "Srednje-banatski"
keep if my_ethn_mother == "Roma"
keep if inlist(okrug_code, 0, 6, 20, 4, 23, 2)
label values okrug_code romadistlbl
quietly summarize births
local total_in = r(sum)

collapse (sum) births women_15_49, by(okrug_code year_conc month_conc)
quietly summarize births
assert `total_in' == r(sum)

gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm
sort okrug_code conc_ym

gen_bd_br "Roma by district"

foreach outc in births br bd {
    outc_ytitle "`outc'"

    if "`outc'" == "br" | "`outc'" == "births" {
        * br/births: one panel per district (6), combined into one 2x3 graph.
        local panels ""
        foreach d in 0 6 20 4 23 2 {
            local lbl : label romadistlbl `d'
            twoway (scatter `outc' conc_ym if okrug_code == `d', mcolor(navy) msize(small)), ///
                xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
                xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
                xtitle("Conception month") ytitle("") ///
                title("`lbl'", size(medium)) legend(off) ///
                name(roma_`outc'_`d', replace) nodraw
            local panels `panels' roma_`outc'_`d'
        }
        graph combine `panels', rows(2) cols(3) xsize(10) ysize(6.5) ///
            l1title("`ytxt'", size(small)) ///
            note("Reform announcements: Dec 2017, Nov 2021. Roma mothers only. Top 6 districts by Roma births. Separate y-axis scales per panel.", size(vsmall))
        graph export "scripts/stata/graphs/fig_series_roma_bydistrict_`outc'.pdf", replace as(pdf)
        graph export "scripts/stata/graphs/fig_series_roma_bydistrict_`outc'.png", replace as(png) width(2000)
        continue
    }

    twoway (scatter `outc' conc_ym if okrug_code == 0, mcolor(navy) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 6, mcolor(red) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 20, mcolor(green) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 4, mcolor(orange) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 23, mcolor(purple) msize(small)) ///
           (scatter `outc' conc_ym if okrug_code == 2, mcolor(gs8) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        legend(order(1 "Grad Beograd" 2 "Juzno-backi" 3 "Nisavski" ///
            4 "Juzno-banatski" 5 "Jablanicki" 6 "Srednje-banatski") rows(2) position(6)) ///
        xsize(8) ysize(6) ///
        note("Reform announcements: Dec 2017, Nov 2021. Roma mothers only. Top 6 districts by Roma births.", size(vsmall))
    graph export "scripts/stata/graphs/fig_series_roma_bydistrict_`outc'.pdf", replace as(pdf)
    graph export "scripts/stata/graphs/fig_series_roma_bydistrict_`outc'.png", replace as(png) width(2000)
}

* ============================================================
* 8. Serbian, by parity. Pool across municipalities, keep parity.
* ============================================================
use "scripts/stata/data_out/muni_parity_ethnicity_month.dta", clear
label values parity paritylbl
keep if my_ethn_mother == "Serbian"
quietly summarize births
local total_in = r(sum)

collapse (sum) births women_15_49, by(parity year_conc month_conc)
quietly summarize births
assert `total_in' == r(sum)

gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm
sort parity conc_ym

gen_bd_br "Serbian by parity"

foreach outc in births br bd {
    outc_ytitle "`outc'"

    twoway (scatter `outc' conc_ym if parity == 1, mcolor(navy) msize(small)) ///
           (scatter `outc' conc_ym if parity == 2, mcolor(red) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        title("Parity 1 and 2") legend(order(1 "Parity 1" 2 "Parity 2") rows(1) position(6)) ///
        name(serbian_panel_low, replace)

    twoway (scatter `outc' conc_ym if parity == 3, mcolor(green) msize(small)) ///
           (scatter `outc' conc_ym if parity == 4, mcolor(orange) msize(small)), ///
        xline(`=ym(2017,12)', lcolor(red) lpattern(dash)) ///
        xline(`=ym(2021,11)', lcolor(red) lpattern(dash)) ///
        xtitle("Conception month") ytitle("`ytxt'") ///
        title("Parity 3 and 4+") legend(order(1 "Parity 3" 2 "Parity 4+") rows(1) position(6)) ///
        name(serbian_panel_high, replace)

    graph combine serbian_panel_low serbian_panel_high, rows(2) altshrink ///
        xsize(8) ysize(11) ///
        note("Reform announcements: Dec 2017, Nov 2021. Serbian mothers only. Note different y-axis scales.", size(vsmall))
    graph export "scripts/stata/graphs/fig_series_serbian_byparity_`outc'.pdf", replace as(pdf)
    graph export "scripts/stata/graphs/fig_series_serbian_byparity_`outc'.png", replace as(png) width(2000)
}

display as text "Done. Descriptive scatter series (national, by-region, region4-by-district, by-parity, by-ethnicity, Roma/Serbian by-parity, Roma by-district) saved for births/br/bd."

log close
exit, clear STATA
