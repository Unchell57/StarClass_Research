version 16.0
clear all
set more off
set linesize 160
args storage_root
local project_root "/Users/akhuseiinov/Documents/Codex/2026-11-27/x20/outputs/StarClass_Research"
if `"`storage_root'"' == "" {
    local storage_root "`project_root'/output/model_runs"
}
local model "model_3.1"
capture mkdir "`storage_root'"
capture mkdir "`storage_root'/results"
capture mkdir "`storage_root'/graphs"
capture mkdir "`storage_root'/results/`model'"
capture mkdir "`storage_root'/graphs/`model'"
local results "`storage_root'/results/`model'"
local graphs "`storage_root'/graphs/`model'"
log using "`results'/stata_output.log", text replace
cd "`project_root'"
use "input/analysis.dta", clear

* model_3.1: личный опыт, его взаимодействие и home; робастные SE HC1
generate double ln_player1_exp = ln(1 + player1_matches_prev10)
generate double ln_player2_exp = ln(1 + player2_matches_prev10)
generate double ln_exp_interaction = ln_player1_exp * ln_player2_exp
generate double ln_exp_sum = ln_player1_exp + ln_player2_exp
generate double home_ln_sum = home * ln_exp_sum

* FE чемпионатов и робастные стандартные ошибки; без кластеризации
regress result_ratio ln_player1_exp ln_player2_exp ln_exp_interaction ///
    home home_ln_sum i.year if sample_main == 1, vce(robust)
assert "`e(vce)'" == "robust"
estimates store model_3_1
estimates save "`results'/model.ster", replace

* Прежний классический RESET; этот тест не использует робастную ковариацию.
estat ovtest
scalar reset_F = r(F)
scalar reset_df = r(df)
scalar reset_df_r = r(df_r)
scalar reset_p = r(p)

* Прежняя проверка Уайта по остаткам текущей модели
capture noisily estat imtest, white
local white_rc = _rc
if `white_rc' != 0 {
    display as text "WHITE_TEST_NOT_COMPUTED: return code = `white_rc'"
}
else {
    scalar white_chi2 = r(chi2)
    scalar white_df = r(df)
    scalar white_p = r(p)
}

* Остатки только для выборки регрессии
predict double residual if e(sample), residuals

* Within R2 отдельно от общего R2, включающего индикаторы чемпионатов
egen double championship_mean_y = mean(result_ratio) if e(sample), by(year)
generate double within_y_sq = (result_ratio - championship_mean_y)^2 if e(sample)
quietly summarize within_y_sq if e(sample), meanonly
scalar r2_within = 1 - e(rss)/r(sum)
display as text "WITHIN_R2 = " as result %12.8f r2_within
display as text "RESIDUAL_DF = " as result e(df_r)
display as text "RESET_P = " as result %12.8f reset_p
display as text "WHITE_RETURN_CODE = " as result `white_rc'

tempname diagnostic_file
file open `diagnostic_file' using "`results'/diagnostics.csv", write text replace
file write `diagnostic_file' "metric,value" _n
file write `diagnostic_file' "N," (e(N)) _n
file write `diagnostic_file' "r2_overall," %16.12f (e(r2)) _n
file write `diagnostic_file' "r2_within," %16.12f (r2_within) _n
file write `diagnostic_file' "residual_df," (e(df_r)) _n
file write `diagnostic_file' "reset_F," %16.12f (reset_F) _n
file write `diagnostic_file' "reset_df," (reset_df) _n
file write `diagnostic_file' "reset_df_r," (reset_df_r) _n
file write `diagnostic_file' "reset_p," %16.12f (reset_p) _n
file write `diagnostic_file' "white_return_code,`white_rc'" _n
if `white_rc' == 0 {
    file write `diagnostic_file' "white_chi2," %16.12f (white_chi2) _n
    file write `diagnostic_file' "white_df," (white_df) _n
    file write `diagnostic_file' "white_p," %16.12f (white_p) _n
}
file close `diagnostic_file' 

twoway scatter residual year, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Год") ytitle("Остаток") ///
    title("model_3.1: остатки по годам") ///
    name(residuals_year, replace)
graph export "`graphs'/residuals_year.png", replace width(1800)

twoway scatter residual ln_player1_exp, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("ln(1 + опыт игрока 1)") ytitle("Остаток") ///
    title("Остатки: игрок 1") ///
    name(residuals_player1, replace)
graph export "`graphs'/residuals_player1.png", replace width(1800)

twoway scatter residual ln_player2_exp, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("ln(1 + опыт игрока 2)") ytitle("Остаток") ///
    title("Остатки: игрок 2") ///
    name(residuals_player2, replace)
graph export "`graphs'/residuals_player2.png", replace width(1800)

twoway scatter residual ln_exp_interaction, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("ln(1 + опыт 1) × ln(1 + опыт 2)") ytitle("Остаток") ///
    title("Остатки: взаимодействие опытов") ///
    name(residuals_interaction, replace)
graph export "`graphs'/residuals_interaction.png", replace width(1800)

twoway scatter residual home, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Домашний чемпионат (0/1)") ytitle("Остаток") ///
    title("Остатки: home") ///
    name(residuals_home, replace)
graph export "`graphs'/residuals_home.png", replace width(1800)

twoway scatter residual home_ln_sum, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("home × (L1 + L2)") ytitle("Остаток") ///
    title("Home × сумма логарифмов") ///
    name(residuals_home_sum, replace)
graph export "`graphs'/residuals_home_sum.png", replace width(1800)

graph combine residuals_player1 residuals_player2 residuals_interaction, ///
    cols(3) ycommon xsize(15) ysize(5) ///
    name(residuals_experience, replace)
graph export "`graphs'/residuals_experience.png", replace width(3300)

graph combine residuals_home residuals_home_sum, ///
    cols(2) ycommon xsize(10) ysize(5) ///
    note("L1 = ln(1 + опыт 1); L2 = ln(1 + опыт 2)") ///
    name(residuals_home_effects, replace)
graph export "`graphs'/residuals_home_effects.png", replace width(2200)

* Экспорт коэффициентов с робастными SE и соответствующими p и интервалами
assert "`e(vce)'" == "robust"
tempname handle
tempfile coefficients
postfile `handle' str40 term str20 covariance double coefficient se t p lower upper N r2 using `coefficients'
local terms "ln_player1_exp ln_player2_exp ln_exp_interaction home home_ln_sum _cons"
foreach term of local terms {
    local b = _b[`term']
    local se = _se[`term']
    local t = `b'/`se'
    local p = 2*ttail(e(df_r), abs(`t'))
    local c = invttail(e(df_r), .025)
    post `handle' ("`term'") ("HC1_robust") (`b') (`se') (`t') (`p') ///
        (`b'-`c'*`se') (`b'+`c'*`se') (e(N)) (e(r2))
}
postclose `handle'
preserve
    use `coefficients', clear
    export delimited using "`results'/coefficients.csv", replace
restore
estimates restore model_3_1
log close
