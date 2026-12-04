/*------------------------------------------------------------
File:       m01_collapse_muni_parity_ethnicity_month.do
Purpose:    Main preparation file for the municipality-level analysis:
            municipality x parity x ethnicity x CONCEPTION MONTH. Formerly
            split across 01_collapse_district_parity_ethnicity_month.do
            (district-level covariates) and 10_prepare_population_women1549.do
            (population parsing) -- both archived 2026-11-26
            (scripts/stata/archive/archive26112026.zip) once the
            district-level (01_-08_, a01_-a05_) track was superseded by the
            municipality-level track below. Merged here (researcher,
            2026-11-26) so this script is standalone from raw inputs, with
            no other script needing to run first.
            Steps 1-6 (parity recode, sample window, crosswalk merge,
            densify, collapse to muni grain, treatment indicators) are
            unchanged from the prior version of this file.
            Step 7 (district covariates) is rebuilt directly from raw
            sources, reusing 01_'s already-verified wage-interpolation and
            NSZ-import logic, with one change: unemployed_avg now uses the
            NSZ file's "Men unemployed" column (not "Total unemployed"),
            and unempl_m_perc's (researcher, 2026-12-01: renamed from
            unemployment_share) denominator is now male population
            aged 15-64 in the district (not total census population --
            population_est is no longer built, per researcher decision
            2026-11-26) -- sourced from the same RZS population-estimates
            file already parsed for women_15_49 (Step 8), read via Mata
            exactly once and consumed by both steps.
            Step 8 (women 15-49, municipality grain) is the former
            10_prepare_population_women1549.do's Steps 2-5, inlined,
            reusing the single Mata parse from Step 7 instead of parsing
            the population file a second time.
            Steps 10-12 (researcher, 2026-11-26) additionally inline
            m02_collapse_muni_parity.do and m03_collapse_muni_ethnicity.do
            -- the pooled datasets m05_/m06_/m07_ read -- plus a fourth
            pooled-over-both dataset (Step 12, new) at the muni x month
            grain m04_'s overall-level regression needs -- so this one
            script prepares every dataset the analysis needs. m02_/m03_
            themselves are untouched and still work standalone (same
            collapse, re-reading this script's main output), just
            redundant with Steps 10-11 below.
            Outcome variables (researcher, 2026-11-26): the old
            `birthrate` column (births/women_15_49, no day or scale
            normalization) is REMOVED -- nothing downstream uses it.
            Replaced at every grain (Steps 9-12) by two outcomes:
            `bd` = births/days_c (births per day) and `br` = bd/women_15_49
            scaled per 100,000 women 15-49.
            (A fourth outcome, `lnbirths` = ln(births), was added
            2026-11-27 and removed the same day -- researcher decision:
            not part of this outcome set. A third outcome, `lnbr` =
            ln(br), was added 2026-11-26 and removed 2026-11-30 --
            researcher decision: the `lbr` outcome in the regression
            scripts is now computed inline there as ln(br) instead of
            reading this column.) `days_c` depends only on
            (year_conc, month_conc), so it is recomputed fresh at each
            grain, but `bd`/`br` are NOT carried across grains -- they
            depend on `births`, which is re-summed by each pooling
            collapse, so they are regenerated after every collapse,
            never merged in.
            women_15_49 (researcher, 2026-11-27): previously assigned
            as a flat step function (the annual, July-referenced
            estimate repeated across all 12 months of the year).
            Now linearly interpolated at the monthly grain between
            consecutive July anchors (`ipolate`), with linear
            extrapolation (`epolate`) for the handful of months
            (April-June 2009) that fall before the first available
            July anchor.
            researcher, 2026-12-02: added municipality development
            level from the 2014 classification (Step 8c) --
            `grupa_razvijenosti` (group 1-5) plus two dummies,
            `developed` (1 if group 1-2, 0 if group 3-5) and
            `underdev` (1 if group 4, 0 otherwise). Municipality-level
            constant, carried through Steps 10-12's (first) lists.
Inputs:     data/raw/births_by_muni_month_red.csv
            data/clean/muni_to_okrug_crosswalk.csv
            data/raw/average_net_wages_by_district_2011_2024.xlsx
            data/raw/NSZ_unemployment_by_district_monthly_2010_2026.xlsx
            data/raw/population estimations 2009-2025.xls
            data/raw/razvijenost_opstina_2014.xlsx
Outputs:    scripts/stata/data_out/muni_parity_ethnicity_month.dta
            scripts/stata/data_out/muni_parity_month.dta (pooled over ethnicity)
            scripts/stata/data_out/muni_ethnicity_month.dta (pooled over parity)
            scripts/stata/data_out/muni_month.dta (pooled over parity AND ethnicity)
            scripts/stata/data_out/population_flat.dta (intermediate)
            scripts/stata/logs/m01_log.smcl
Run order:  Standalone (first and only script needed before
            m02_/m03_/m04_)
------------------------------------------------------------*/

version 17
clear all
set more off
set seed 12345
set sortseed 12345
cap log close
cap log close _all
cap cd "/Users/laralebedinski/Library/CloudStorage/Dropbox/research/AI/my-project/"
capture mkdir "scripts/stata/data_out"
capture mkdir "scripts/stata/logs"
log using "scripts/stata/logs/m01_log.smcl", replace

foreach f in "data/raw/births_by_muni_month_red.csv" "data/clean/muni_to_okrug_crosswalk.csv" ///
             "data/raw/average_net_wages_by_district_2011_2024.xlsx" ///
             "data/raw/NSZ_unemployment_by_district_monthly_2010_2026.xlsx" ///
             "data/raw/population estimations 2009-2025.xls" ///
             "data/raw/razvijenost_opstina_2014.xlsx" {
    capture confirm file "`f'"
    if _rc {
        display as error "`f' not found."
        log close
        exit 601
    }
}

* ============================================================
* Outcomes helper (researcher, 2026-11-26): bd/br are rebuilt at
* every grain below (Steps 9-12) with the identical formula, since
* each one re-sums births over a different set of pooled dimensions.
* Factored into one program so the four call sites can't silently
* drift apart.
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
    if "`label'" == "" {
        display as text "Rows with missing br: " r(N) " (expect 0)."
    }
    else {
        display as text "Rows with missing br (`label'): " r(N) " (expect 0)."
    }
end

preserve
    import delimited "data/clean/muni_to_okrug_crosswalk.csv", clear
    tempfile crosswalk
    save `crosswalk'
restore

import delimited "data/raw/births_by_muni_month_red.csv", delimiter("|") clear

foreach v in month_conc year_conc muni_mother_id my_ethn_mother tot_births births {
    capture confirm variable `v'
    if _rc {
        display as error "Expected variable `v' not found -- does the export still match the documented collapse?"
        log close
        exit 111
    }
}

quietly summarize births
local total_births_in = r(sum)
display as text "Total births in monthly input: `total_births_in'"

* ============================================================
* 1. Recode parity to v12's 4-category scheme (1, 2, 3, 4+).
* ============================================================
gen byte parity = .
replace  parity = 1 if tot_births == "First child"
replace  parity = 2 if tot_births == "Second child"
replace  parity = 3 if tot_births == "Third child"
replace  parity = 4 if tot_births == "Fourth child"
replace  parity = 4 if tot_births == "Fifth or later child"
assert !missing(parity)

* ============================================================
* 2. Sample window: April 2009 - February 2024.
* ============================================================
gen conc_ym = ym(year_conc, month_conc)
format conc_ym %tm

count if conc_ym < ym(2009,4) | conc_ym > ym(2024,2)
display as text "Dropping " r(N) " observations outside Apr 2009 - Feb 2024 (incomplete conception months)"
keep if conc_ym >= ym(2009,4) & conc_ym <= ym(2024,2)

quietly summarize births
local total_births_windowed = r(sum)
display as text "Total births after sample-window restriction: `total_births_windowed'"

* ============================================================
* 3. Merge the okrug crosswalk (kept for labeling and for the
*    covariate lookup merge below -- muni_code stays the collapse
*    unit, okrug_code/okrug_name are carried through as labels).
* ============================================================
rename muni_mother_id muni_code
merge m:1 muni_code using `crosswalk', keepusing(okrug_code okrug_name) assert(3) nogenerate

* ============================================================
* 4. Densify BEFORE collapsing.
* ============================================================
local rows_before = _N
fillin muni_code parity my_ethn_mother year_conc month_conc
local rows_after_raw = _N
replace births = 0 if _fillin == 1
drop _fillin

gen conc_ym_check = ym(year_conc, month_conc)
count if conc_ym_check < ym(2009,4) | conc_ym_check > ym(2024,2)
display as text "Dropping " r(N) " spurious out-of-window rows fillin fabricated"
keep if conc_ym_check >= ym(2009,4) & conc_ym_check <= ym(2024,2)
drop conc_ym_check
local rows_after = _N
display as text "Rows before densify: `rows_before'"
display as text "Rows after densify (post fillin-window cleanup): `rows_after' (added " (`rows_after' - `rows_before') " zero-birth rows)"

drop okrug_code okrug_name
merge m:1 muni_code using `crosswalk', keepusing(okrug_code okrug_name) assert(3) nogenerate

quietly summarize births
assert `total_births_windowed' == r(sum)
display as text "Total births after densify (should be unchanged): " r(sum)

* ============================================================
* 5. Collapse to MUNICIPALITY x parity x ethnicity x conception-month.
* ============================================================
collapse (sum) births, by(muni_code okrug_code okrug_name parity my_ethn_mother year_conc month_conc)

quietly summarize births
assert `total_births_windowed' == r(sum)
display as text "Total births after municipality aggregation: " r(sum)

* ============================================================
* 6. Treatment indicators + calendar_month.
* ============================================================
gen conc_ym2 = ym(year_conc, month_conc)
format conc_ym2 %tm
gen byte r1_c = (conc_ym2 >= ym(2018,1))
gen byte r2_c = (conc_ym2 >= ym(2021,12))
gen byte covid_c = inrange(conc_ym2, ym(2020,3), ym(2021,3))
drop conc_ym2

assert !missing(r1_c)
assert !missing(r2_c)
assert !missing(covid_c)
count if r1_c == 0 & r2_c == 1
assert r(N) == 0

gen int calendar_month = month_conc

* ============================================================
* 7. District-level covariates, built directly from raw sources
*    (formerly 01_'s job; inlined here so this script is standalone).
* ============================================================

* 7a. okrug_code -> district_no crosswalk (verbatim from 01_ -- the three
*     raw covariate files use their own 1-25 "District no." numbering,
*     verified against Serbia's real administrative geography; see
*     quality_reports/plans/declarative-shimmying-creek.md, 2026-09-30).
preserve
    clear
    input byte okrug_code byte district_no
        0   1
        1   2
        2   3
        3   4
        4   5
        5   6
        6   7
        7   8
        8   9
        9  10
       10  17
       11  18
       12  11
       13  12
       14  19
       15  20
       16  13
       17  14
       18  15
       19  16
       20  21
       21  22
       22  23
       23  24
       24  25
    end
    tempfile district_crosswalk
    save `district_crosswalk'
restore

* 7b. Average net wage, annual by district (2011-2024) -- verbatim from 01_.
preserve
    import excel "data/raw/average_net_wages_by_district_2011_2024.xlsx", ///
        sheet("Average wages") cellrange(A2) clear
    rename A year
    rename B district_no
    rename D avg_net_wage_rsd
    keep year district_no avg_net_wage_rsd
    merge m:1 district_no using `district_crosswalk', assert(3) nogenerate
    keep okrug_code year avg_net_wage_rsd
    tempfile wage_by_district_year
    save `wage_by_district_year'
restore

* 7b'. Interpolate the annual wage series to monthly resolution -- verbatim
*      from 01_ (July-anchor linear interpolation, hold-flat at the edges).
preserve
    use `wage_by_district_year', clear
    rename year wage_year
    rename avg_net_wage_rsd wage_annual
    tempfile wage_annual_lookup
    save `wage_annual_lookup'
restore

preserve
    clear
    set obs 25
    gen int okrug_code = _n - 1
    tempfile districts_25
    save `districts_25'
restore

preserve
    clear
    set obs 192
    gen int m_idx = _n - 1
    gen int year = 2009 + floor(m_idx/12)
    gen int month = mod(m_idx,12) + 1
    drop m_idx
    tempfile month_scaffold
    save `month_scaffold'
restore

preserve
    use `districts_25', clear
    cross using `month_scaffold'

    gen long t = ym(year, month)
    local anchor0 = ym(2011,7)
    local anchor_last = ym(2024,7)

    gen int y0 = 2011 + floor((t - `anchor0')/12)
    replace y0 = 2011 if t <= `anchor0'
    replace y0 = 2023 if t >= `anchor_last'
    gen double frac = (t - ym(y0,7))/12

    rename y0 wage_year
    merge m:1 okrug_code wage_year using `wage_annual_lookup', keepusing(wage_annual) assert(2 3) keep(3) nogenerate
    rename wage_annual wage_y0
    rename wage_year y0

    gen wage_year = y0 + 1
    merge m:1 okrug_code wage_year using `wage_annual_lookup', keepusing(wage_annual) assert(2 3) keep(3) nogenerate
    rename wage_annual wage_y1
    drop wage_year

    gen double avg_net_wage_rsd = wage_y0*(1-frac) + wage_y1*frac
    replace avg_net_wage_rsd = wage_y0 if t <= `anchor0'
    replace avg_net_wage_rsd = wage_y1 if t >= `anchor_last'
    assert !missing(avg_net_wage_rsd)

    keep okrug_code year month avg_net_wage_rsd
    tempfile wage_by_district_month
    save `wage_by_district_month'
restore

* 7c. Unemployment: mean of the 12 monthly "Men unemployed" values per
*     district-year (researcher decision 2026-11-26 -- was "Total
*     unemployed"; column H in the raw sheet, an in-file formula
*     Total-Women, read by import excel as its cached computed value).
*     Calendar year 2009 has zero months in the NSZ source (starts
*     2010-01) -- unemployed_avg is structurally missing for
*     year_conc==2009, documented below, not imputed.
preserve
    import excel "data/raw/NSZ_unemployment_by_district_monthly_2010_2026.xlsx", ///
        sheet("Monthly district data") cellrange(A2) clear
    rename B year
    rename D district_no
    rename H men_unemployed
    keep year district_no men_unemployed
    keep if inrange(year, 2010, 2024)
    collapse (mean) unemployed_avg=men_unemployed, by(district_no year)
    merge m:1 district_no using `district_crosswalk', assert(3) nogenerate
    keep okrug_code year unemployed_avg
    tempfile unemployment_by_district_year
    save `unemployment_by_district_year'
restore

* 7d. Male population aged 15-64 by district (researcher decision
*     2026-11-26, replaces the old census-based population_est as the
*     unemployment-rate denominator). Parsed from the same RZS
*     population-estimates file as women_15_49 (Step 8) -- the Mata
*     parse below runs ONCE and feeds both.
*
*     Step 7d(i): parse the HTML pivot table in Mata into a long dataset
*     territory x age_group x year x sex x population (verbatim from the
*     archived 10_prepare_population_women1549.do's Step 1).
preserve
    clear
    mata:
        dq = char(34)

        fh = fopen("data/raw/population estimations 2009-2025.xls", "r")
        content = ""
        line = fget(fh)
        while (line != J(0,0,"")) {
            content = content + line
            line = fget(fh)
        }
        fclose(fh)

        p1 = strpos(content, "<tbody>")
        p2 = strpos(content, "</tbody>")
        tbody = substr(content, p1 + 7, p2 - p1 - 7)

        trs = J(0, 1, "")
        pos = 1
        more = strpos(substr(tbody, pos, .), "<tr>")
        while (more > 0) {
            a = pos + more - 1
            b = a + strpos(substr(tbody, a, .), "</tr>") - 1
            trs = trs \ substr(tbody, a + 4, b - a - 4)
            pos = b + 5
            more = strpos(substr(tbody, pos, .), "<tr>")
        }
        n_tr = rows(trs)

        maxrows = n_tr * 34
        out_territory = J(maxrows, 1, "")
        out_age       = J(maxrows, 1, "")
        out_year      = J(maxrows, 1, 0)
        out_sex       = J(maxrows, 1, "")
        out_pop       = J(maxrows, 1, "")
        k = 0

        current_territory = ""

        for (i = 1; i <= n_tr; i++) {
            tr = trs[i]

            th_texts = J(0, 1, "")
            pos = 1
            more = strpos(substr(tr, pos, .), "<th")
            while (more > 0) {
                a = pos + more - 1
                copen = a + strpos(substr(tr, a, .), ">") - 1
                cclose = copen + strpos(substr(tr, copen, .), "</th>") - 1
                th_texts = th_texts \ substr(tr, copen + 1, cclose - copen - 1)
                pos = cclose + 5
                more = strpos(substr(tr, pos, .), "<th")
            }

            needle = "data-value=" + dq
            td_vals = J(0, 1, "")
            pos = 1
            more = strpos(substr(tr, pos, .), needle)
            while (more > 0) {
                a = pos + more - 1
                vstart = a + strlen(needle)
                vend = vstart + strpos(substr(tr, vstart, .), dq) - 1
                td_vals = td_vals \ substr(tr, vstart, vend - vstart)
                pos = vend + 1
                more = strpos(substr(tr, pos, .), needle)
            }

            if (rows(td_vals) != 34) continue

            if (rows(th_texts) == 3) {
                current_territory = strtrim(th_texts[2])
                age_label = strtrim(th_texts[3])
            }
            else if (rows(th_texts) == 2) {
                current_territory = strtrim(th_texts[1])
                age_label = strtrim(th_texts[2])
            }
            else if (rows(th_texts) == 1) {
                age_label = strtrim(th_texts[1])
            }
            else {
                continue
            }

            for (c = 1; c <= 34; c++) {
                zidx = c - 1
                yr = 2009 + floor(zidx / 2)
                sx = mod(zidx, 2) == 0 ? "M" : "F"
                v = td_vals[c]
                if (v == "-" | v == "null") v = ""

                k++
                out_territory[k] = current_territory
                out_age[k]       = age_label
                out_year[k]      = yr
                out_sex[k]       = sx
                out_pop[k]       = v
            }
        }

        out_territory = out_territory[1::k]
        out_age       = out_age[1::k]
        out_year      = out_year[1::k]
        out_sex       = out_sex[1::k]
        out_pop       = out_pop[1::k]

        st_addobs(k)
        idx_terr = st_addvar("str80", "territory")
        idx_age  = st_addvar("str20", "age_group")
        idx_year = st_addvar("int",   "year")
        idx_sex  = st_addvar("str1",  "sex")
        idx_pop  = st_addvar("str12", "population_str")

        st_sstore(., idx_terr, out_territory)
        st_sstore(., idx_age,  out_age)
        st_store(.,  idx_year, out_year)
        st_sstore(., idx_sex,  out_sex)
        st_sstore(., idx_pop,  out_pop)
    end

    destring population_str, generate(population) force
    drop population_str
    compress
    save "scripts/stata/data_out/population_flat.dta", replace

    display as result "Parsed " _N " (territory x age_group x year x sex) rows."
    quietly levelsof territory, local(nterr)
    display as result "Distinct territories: " r(r)
restore

* Step 7d(ii): oblast_name -> okrug_code crosswalk -- the population file
* carries direct district-level rows ("<Adjective> oblast"), the
* feminine-adjective NUTS-3 form of the same 25 districts in
* muni_to_okrug_crosswalk.csv's okrug_name (masculine-adjective + "okrug").
* Verified by hand, 2026-11-26 (all 25 stems match uniquely; see
* quality_reports/plans/declarative-shimmying-creek.md).
preserve
    clear
    input str30 territory byte okrug_code
        "Beogradska oblast"      0
        "Severnobačka oblast"    1
        "Srednjobanatska oblast" 2
        "Severnobanatska oblast" 3
        "Južnobanatska oblast"   4
        "Zapadnobačka oblast"    5
        "Južnobačka oblast"      6
        "Sremska oblast"         7
        "Mačvanska oblast"       8
        "Kolubarska oblast"      9
        "Podunavska oblast"     10
        "Braničevska oblast"    11
        "Šumadijska oblast"     12
        "Pomoravska oblast"     13
        "Borska oblast"         14
        "Zaječarska oblast"     15
        "Zlatiborska oblast"    16
        "Moravička oblast"      17
        "Raška oblast"          18
        "Rasinska oblast"       19
        "Nišavska oblast"       20
        "Toplička oblast"       21
        "Pirotska oblast"       22
        "Jablanička oblast"     23
        "Pčinjska oblast"       24
    end
    tempfile oblast_crosswalk
    save `oblast_crosswalk'
restore

* Step 7d(iii): male population 15-64 per district-year -- sex==M, the 10
* five-year bins 15-19 through 60-64, restricted to the 25 oblast rows
* (merge keep(3) drops every municipality row and the 4 coarser
* "region" (NUTS-2) rows automatically).
preserve
    use "scripts/stata/data_out/population_flat.dta", clear
    keep if sex == "M"
    keep if age_group == "15–19" | age_group == "20–24" | age_group == "25–29" ///
        | age_group == "30–34" | age_group == "35–39" | age_group == "40–44" ///
        | age_group == "45–49" | age_group == "50–54" | age_group == "55–59" ///
        | age_group == "60–64"
    merge m:1 territory using `oblast_crosswalk', keep(3) nogenerate

    bysort okrug_code year: egen n_nonmiss = count(population)
    bysort okrug_code year: egen male_pop_15_64 = total(population)
    replace male_pop_15_64 = . if n_nonmiss < 10
    by okrug_code year: keep if _n == 1
    keep okrug_code year male_pop_15_64
    tempfile male_pop_by_district_year
    save `male_pop_by_district_year'
restore

* 7e. Combine unemployment + male population into one district-year
*     spine; unempl_m_perc (researcher, 2026-12-01: renamed from
*     unemployment_share) now divides by male_pop_15_64, not total
*     census population -- no population_est is built at all (researcher
*     decision 2026-11-26: nothing downstream reads it).
preserve
    use `male_pop_by_district_year', clear
    merge 1:1 okrug_code year using `unemployment_by_district_year'
    display as text "Male population <-> unemployment merge: " %9.0f _N " rows; _merge tab:"
    tab _merge
    drop _merge

    gen double unempl_m_perc = unemployed_avg / male_pop_15_64
    tempfile district_year_covariates
    save `district_year_covariates'
restore

* 7f. Merge onto the main panel: unemployed_avg/unempl_m_perc by
*     (okrug_code, year_conc); wage by (okrug_code, year_conc, month_conc).
* _merge==2 (using-only) is expected here: district_year_covariates spans
* every year the raw population file covers (2009-2025), while the panel
* only runs through year_conc 2024, so year==2025's 25 district-rows are
* surplus and never match -- only _merge==1 (a panel row with no
* covariate row at all) would indicate a real gap.
rename year_conc year
merge m:1 okrug_code year using `district_year_covariates'
count if _merge == 1
display as text "Panel rows failing to match a district-year covariate row: " r(N) " (expect 0 -- every panel year 2009-2024 should have a covariate row, even if the covariate value itself is missing)."
assert r(N) == 0
drop if _merge == 2
drop _merge
rename year year_conc

rename year_conc year
rename month_conc month
merge m:1 okrug_code year month using `wage_by_district_month'
count if _merge == 1
display as text "Panel rows failing to match a district-month wage row: " r(N) " (expect 0 -- the wage scaffold covers all 25 districts x 2009-2024 x 12 months)."
assert r(N) == 0
drop if _merge == 2
drop _merge
rename year year_conc
rename month month_conc

quietly summarize births
assert `total_births_windowed' == r(sum)
display as text "Total births after covariate merges (should be unchanged): " r(sum)

count if missing(avg_net_wage_rsd)
display as text "Rows with missing avg_net_wage_rsd: " r(N) " (expect 0 -- monthly interpolation with hold-flat edges covers the full panel window)."
count if missing(unemployed_avg)
display as text "Rows with missing unemployed_avg: " r(N) " (expect: all year_conc 2009 rows -- NSZ source starts 2010)."
count if missing(male_pop_15_64)
display as text "Rows with missing male_pop_15_64: " r(N) " (expect 0)."

* ============================================================
* 8. Women 15-49 population, municipality grain (formerly
*    10_prepare_population_women1549.do's Steps 2-5, inlined; reuses the
*    population_flat parse from Step 7d instead of parsing a second time).
* ============================================================

* Step 8(i): collapse to women 15-49 per territory-year.
preserve
    use "scripts/stata/data_out/population_flat.dta", clear
    keep if sex == "F"
    keep if inlist(age_group, "15–19", "20–24", "25–29", "30–34", "35–39", "40–44", "45–49")

    bysort territory year: egen n_nonmiss = count(population)
    bysort territory year: egen women_15_49 = total(population)
    replace women_15_49 = . if n_nonmiss < 7
    by territory year: keep if _n == 1
    keep territory year women_15_49
    rename territory source_territory
    tempfile pop1549_by_territory
    save `pop1549_by_territory'
restore

* Step 8(ii): muni_code -> source_territory mapping, from the same
* crosswalk tempfile already loaded above (verbatim special cases from
* the archived 10_prepare_population_women1549.do's Step 3).
preserve
    use `crosswalk', clear
    gen source_territory = muni_name

    replace source_territory = subinstr(muni_name, "Beograd-", "", 1) if regexm(muni_name, "^Beograd-")
    replace source_territory = subinstr(muni_name, "Niš-", "", 1) if regexm(muni_name, "^Niš-")

    replace source_territory = "Palilula (Beograd)" if muni_name == "Beograd-Palilula"
    replace source_territory = "Savski venac"        if muni_name == "Beograd-Savski Venac"
    replace source_territory = "Stari grad"          if muni_name == "Beograd-Stari Grad"
    replace source_territory = "Palilula (Niš)"      if muni_name == "Niš-Palilula"
    replace source_territory = "Medijana"            if muni_name == "Niš-Mediana"

    replace source_territory = "Kragujevac"        if muni_name == "Kragujevac - grad"
    replace source_territory = "Petrovac na Mlavi" if muni_name == "Petrovac"
    replace source_territory = "Grad Novi Sad"      if inlist(muni_name, "Novi Sad - grad", "Novi Sad (recoded from 80284 post-2006)")
    replace source_territory = "Grad Vranje"        if muni_name == "Vranje"
    replace source_territory = "Grad Požarevac"     if muni_name == "Požarevac"

    replace source_territory = "Gornji Milanovac" if inlist(muni_code, 71340, 71358, 71366)

    tempfile muni_source_territory_map
    save `muni_source_territory_map'
restore

* Step 8(iii): join the mapping to the territory-year population data;
* Užice coalesce (muni_code 71145), verbatim from the archived script.
preserve
    use `muni_source_territory_map', clear
    joinby source_territory using `pop1549_by_territory', unmatched(master)
    rename _merge merge_main

    drop if muni_code == 71145
    tempfile women1549_main
    save `women1549_main'

    use `muni_source_territory_map', clear
    keep if muni_code == 71145
    expand 2
    bysort muni_code: gen byte pick = _n
    replace source_territory = "Grad Užice" if pick == 1
    replace source_territory = "Užice"      if pick == 2
    joinby source_territory using `pop1549_by_territory'
    gen byte nonmiss = !missing(women_15_49)
    gen byte pref = (pick == 1)
    bysort muni_code year (nonmiss pref): keep if _n == _N
    drop pick pref nonmiss
    tempfile uzice_fixed
    save `uzice_fixed'

    use `women1549_main', clear
    append using `uzice_fixed'

    keep muni_code year women_15_49
    rename year year_conc
    tempfile population_lookup
    save `population_lookup'
restore

* assert(2 3): merge==1 (master-only) would mean a conception-month with no
* population match -- not allowed. merge==2 (using-only) is expected: the
* population file runs through 2025, the birth panel only through Feb 2024.
merge m:1 muni_code year_conc using `population_lookup', assert(2 3) keep(3) nogenerate

quietly summarize births
assert `total_births_windowed' == r(sum)
display as text "Total births after population merge (should be unchanged): " r(sum)

count if missing(women_15_49)
display as text "Rows with missing women_15_49: " r(N) " (expect 0)."

* ============================================================
* 8b. women_15_49 is a population estimate referenced to July of each
*     year (the source file's single annual figure); the merge above
*     assigns that same annual figure to every month_conc in the year
*     (a flat step function). Replace that with a monthly series:
*     treat each year's figure as a point observed at month_conc==7,
*     blank out every other month, then linearly interpolate between
*     consecutive July anchors (ipolate) and linearly extrapolate
*     (epolate) for months outside the first/last anchor -- the
*     window starts April 2009, before the first available July 2009
*     anchor, so Apr/May/Jun 2009 are extrapolated from the July
*     2009/July 2010 slope; every other month falls between two
*     known July anchors and is interpolated. Done per muni_code, at
*     this script's municipality-month grain, before any pooling
*     collapse (same grain-dependence principle as bd/br).
* ============================================================
rename women_15_49 women_15_49_annual
gen double women_15_49 = women_15_49_annual if month_conc == 7

gen double t_ym = ym(year_conc, month_conc)
format t_ym %tm

sort muni_code t_ym
ipolate women_15_49 t_ym, by(muni_code) gen(women_15_49_i) epolate

drop women_15_49
rename women_15_49_i women_15_49
count if missing(women_15_49)
display as text "Rows with missing women_15_49 after July-anchored linear interpolation/extrapolation: " r(N) " (expect 0)."

drop women_15_49_annual t_ym

* ============================================================
* 8c. Municipality development level (grupa razvijenosti), from the
*     2014 classification (Uredba o utvrđivanju jedinstvene liste
*     razvijenosti regiona i JLS za 2014. godinu). Municipality-level
*     constant (does not vary by time/parity/ethnicity) -- merged
*     once here and carried through every later collapse via their
*     (first) lists, same as the other muni-level covariates.
*     researcher, 2026-12-02: developed = 1 if group 1-2, 0 if group
*     3-5; underdev = 1 if group 4, 0 otherwise. Only the group
*     itself and these two dummies are added -- no other columns
*     from this source (researcher's explicit scope).
* ============================================================
preserve
    import excel "data/raw/razvijenost_opstina_2014.xlsx", cellrange(A4) firstrow clear
    keep Matičnibrojopštinegrada Gruparazvijenosti Opštinagrad
    rename Matičnibrojopštinegrada muni_code_str
    rename Gruparazvijenosti grupa_razvijenosti
    rename Opštinagrad opstina_naziv
    destring muni_code_str, gen(muni_code) force
    drop if missing(muni_code)
    drop muni_code_str

    * Novi Sad: this source codes it 89010; the project's crosswalk
    * carries it under two codes (80519 current, 80284 legacy
    * pre-2006 recode -- both already appear in the estimation panel,
    * per muni_to_okrug_crosswalk.csv's own comment). Map the single
    * razvijenost row onto both.
    replace muni_code = 80519 if muni_code == 89010 & opstina_naziv == "Novi Sad"
    expand 2 if muni_code == 80519
    bysort muni_code: replace muni_code = 80284 if muni_code == 80519 & _n == 2

    * Drop the 5 city-level aggregate rows (Beograd, Niš, Požarevac,
    * Vranje, Užice) -- each city's real (sub-)municipalities already
    * have their own rows, so keeping the aggregate would double
    * count. The source file's own footnote flags exactly this.
    drop if inlist(muni_code, 79014, 79022, 79049, 79057, 79065)

    isid muni_code
    keep muni_code grupa_razvijenosti
    tempfile razvijenost
    save `razvijenost'
restore

merge m:1 muni_code using `razvijenost'
count if _merge != 3
display as text "Rows with no development-group match: " r(N) " (expect 0)."
assert _merge == 3
drop _merge

gen byte developed = cond(missing(grupa_razvijenosti), ., inlist(grupa_razvijenosti, 1, 2))
gen byte underdev  = cond(missing(grupa_razvijenosti), ., grupa_razvijenosti == 4)

* ============================================================
* 9. Outcomes: bd (births/day), br (bd per 100,000 women 15-49), at
*    this script's own grain (muni x parity x ethnicity x
*    conception-month) -- births is not yet summed across any
*    dimension here, so the ratio is well-defined per row.
* ============================================================
gen_bd_br ""

save "scripts/stata/data_out/muni_parity_ethnicity_month.dta", replace

display as text "Done. `total_births_windowed' total births across " %9.0f _N " municipality x parity x ethnicity x conception-month cells."

* ============================================================
* 10. Pooled over ethnicity (formerly m02_collapse_muni_parity.do),
*     inlined verbatim -- same collapse, applied directly to the
*     in-memory panel instead of re-reading muni_parity_ethnicity_month.dta.
* ============================================================
preserve
    collapse (sum) births (first) unemployed_avg unempl_m_perc avg_net_wage_rsd women_15_49 grupa_razvijenosti developed underdev, by(muni_code okrug_code okrug_name parity year_conc month_conc)

    quietly summarize births
    assert `total_births_windowed' == r(sum)
    display as text "Total births after pooling ethnicity: " r(sum)

    gen_bd_br "pooled ethnicity"

    gen conc_ym = ym(year_conc, month_conc)
    format conc_ym %tm
    gen byte r1_c = (conc_ym >= ym(2018,1))
    gen byte r2_c = (conc_ym >= ym(2021,12))
    gen byte covid_c = inrange(conc_ym, ym(2020,3), ym(2021,3))
    gen int calendar_month = month_conc

    gen byte parity1 = (parity == 1)
    gen byte parity2 = (parity == 2)
    gen byte parity3 = (parity == 3)
    gen byte parity4 = (parity == 4)

    save "scripts/stata/data_out/muni_parity_month.dta", replace
    display as text "Done. " %9.0f _N " municipality x parity x conception-month cells."
restore

* ============================================================
* 11. Pooled over parity (formerly m03_collapse_muni_ethnicity.do),
*     inlined verbatim -- keeps ALL ethnicity groups (the Serbian/Roma
*     restriction is applied downstream in the analysis scripts).
* ============================================================
preserve
    collapse (sum) births (first) unemployed_avg unempl_m_perc avg_net_wage_rsd women_15_49 grupa_razvijenosti developed underdev, by(muni_code okrug_code okrug_name my_ethn_mother year_conc month_conc)

    quietly summarize births
    assert `total_births_windowed' == r(sum)
    display as text "Total births after pooling parity: " r(sum)

    gen_bd_br "pooled parity"

    gen conc_ym = ym(year_conc, month_conc)
    format conc_ym %tm
    gen byte r1_c = (conc_ym >= ym(2018,1))
    gen byte r2_c = (conc_ym >= ym(2021,12))
    gen byte covid_c = inrange(conc_ym, ym(2020,3), ym(2021,3))
    gen int calendar_month = month_conc

    save "scripts/stata/data_out/muni_ethnicity_month.dta", replace
    display as text "Done. " %9.0f _N " municipality x ethnicity x conception-month cells."
restore

* ============================================================
* 12. Pooled over BOTH parity and ethnicity (muni x conception-month) --
*     the grain m04_'s overall-level regression needs. Added so m04_ can
*     read a ready-made file instead of re-collapsing and recomputing
*     bd/br itself (researcher, 2026-11-26).
* ============================================================
preserve
    collapse (sum) births (first) unemployed_avg unempl_m_perc avg_net_wage_rsd women_15_49 grupa_razvijenosti developed underdev, by(muni_code okrug_code okrug_name year_conc month_conc)

    quietly summarize births
    assert `total_births_windowed' == r(sum)
    display as text "Total births after pooling parity and ethnicity: " r(sum)

    gen conc_ym = ym(year_conc, month_conc)
    format conc_ym %tm
    gen byte r1_c = (conc_ym >= ym(2018,1))
    gen byte r2_c = (conc_ym >= ym(2021,12))
    gen byte covid_c = inrange(conc_ym, ym(2020,3), ym(2021,3))
    gen int calendar_month = month_conc

    gen_bd_br "pooled parity and ethnicity"

    save "scripts/stata/data_out/muni_month.dta", replace
    display as text "Done. " %9.0f _N " municipality x conception-month cells."
restore

log close
exit, clear STATA
