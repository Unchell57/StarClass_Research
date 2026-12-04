version 18.0
clear all
set more off
set linesize 160
args storage_root
local project_root "/Users/akhuseiinov/Documents/Codex/2026-11-27/x20/outputs/StarClass_Research"
if `"`storage_root'"' == "" {
    local storage_root "`project_root'/output/model_runs"
}
local model "model_2.2.1"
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

generate double ln_player1_exp = ln(1 + player1_matches_prev10)
generate double ln_player2_exp = ln(1 + player2_matches_prev10)
generate double ln_joint_matches = ln(1 + joint_matches_prev10)
local regressors "ln_player1_exp ln_player2_exp ln_joint_matches i.year"

* Единственная основная модель: МНК с устойчивой ковариацией HC3.
regress result_ratio `regressors' if sample_main == 1, vce(hc3)
assert "`e(vce)'" == "hc3"
estimates store main_model
estimates save "`results'/model.ster", replace
generate byte model_sample = e(sample)
predict double residual if model_sample, residuals
predict double fitted if model_sample, xb

* RESET с HC3: совместный Wald/F-тест квадратов, кубов и четвертых степеней прогноза.
* estat ovtest не используется: его классическая вспомогательная регрессия не наследует HC3.
generate double fitted2 = fitted^2 if model_sample
generate double fitted3 = fitted^3 if model_sample
generate double fitted4 = fitted^4 if model_sample
quietly regress result_ratio `regressors' fitted2 fitted3 fitted4 if model_sample, vce(hc3)
assert "`e(vce)'" == "hc3"
test fitted2 fitted3 fitted4
scalar reset_F = r(F)
scalar reset_df = r(df)
scalar reset_df_r = r(df_r)
scalar reset_p = r(p)
estimates restore main_model

* Прежний тест Уайта; он проверяет дисперсию остатков, а не тип стандартных ошибок.
estat imtest, white
scalar white_chi2 = r(chi2)
scalar white_df = r(df)
scalar white_p = r(p)

scalar r2_within = .
egen double championship_mean_y = mean(result_ratio) if model_sample, by(year)
generate double within_y_sq = (result_ratio - championship_mean_y)^2 if model_sample
quietly summarize within_y_sq if model_sample, meanonly
scalar r2_within = 1 - e(rss)/r(sum)
tempname diag
file open `diag' using "`results'/diagnostics.csv", write text replace
file write `diag' "metric,value" _n
file write `diag' "N," (e(N)) _n
file write `diag' "r2_overall," %21.15g (e(r2)) _n
file write `diag' "r2_within," %21.15g (r2_within) _n
file write `diag' "residual_df," (e(df_r)) _n
file write `diag' "reset_F," %21.15g (reset_F) _n
file write `diag' "reset_df," (reset_df) _n
file write `diag' "reset_df_r," (reset_df_r) _n
file write `diag' "reset_p," %21.15g (reset_p) _n
file write `diag' "white_return_code,0" _n
file write `diag' "white_chi2," %21.15g (white_chi2) _n
file write `diag' "white_df," (white_df) _n
file write `diag' "white_p," %21.15g (white_p) _n
file close `diag'

* Остатки по годам
twoway scatter residual year, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Год") ytitle("Остаток") ///
    title("`model': остатки по годам") ///
    name(residuals_year, replace)
graph export "`graphs'/residuals_year.png", replace width(1800)

* Остатки по переменной ln_player1_exp
twoway scatter residual ln_player1_exp, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("ln(1 + опыт игрока 1)") ytitle("Остаток") ///
    title("Остатки: игрок 1") ///
    name(residuals_player1, replace)
graph export "`graphs'/residuals_player1.png", replace width(1800)

* Остатки по переменной ln_player2_exp
twoway scatter residual ln_player2_exp, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("ln(1 + опыт игрока 2)") ytitle("Остаток") ///
    title("Остатки: игрок 2") ///
    name(residuals_player2, replace)
graph export "`graphs'/residuals_player2.png", replace width(1800)

* Остатки по переменной ln_joint_matches
twoway scatter residual ln_joint_matches, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("ln(1 + совместный опыт)") ytitle("Остаток") ///
    title("Остатки: совместный опыт") ///
    name(residuals_joint, replace)
graph export "`graphs'/residuals_joint.png", replace width(1800)

* Общий график остатков по регрессорам
graph combine residuals_player1 residuals_player2 residuals_joint, ///
    cols(3) ycommon xsize(15) ysize(5) ///
    name(residuals_experience, replace)
graph export "`graphs'/residuals_experience.png", replace width(3300)



* Полная таблица коэффициентов, включая FE и базовые категории.
tempname handle fit_handle
tempfile coefficients fit
postfile `handle' str100 term str30 status str20 covariance double coefficient se t p lower upper N r2 using `coefficients'
local terms : colnames e(b)
foreach term of local terms {
    local b = _b[`term']
    local se = _se[`term']
    if `se' == 0 {
        post `handle' ("`term'") ("omitted_or_reference") ("HC3") (`b') (`se') (.) (.) (.) (.) (e(N)) (e(r2))
    }
    else {
        local t = `b'/`se'
        local p = 2*ttail(e(df_r), abs(`t'))
        local c = invttail(e(df_r), .025)
        post `handle' ("`term'") ("estimated") ("HC3") (`b') (`se') (`t') (`p') (`b'-`c'*`se') (`b'+`c'*`se') (e(N)) (e(r2))
    }
}
postclose `handle'
postfile `fit_handle' double N r2 r2_adj rmse model_F df_num df_den model_p using `fit'
post `fit_handle' (e(N)) (e(r2)) (e(r2_a)) (e(rmse)) (e(F)) (e(df_m)) (e(df_r)) (Ftail(e(df_m),e(df_r),e(F)))
postclose `fit_handle'
preserve
    use `coefficients', clear
    export delimited using "`results'/coefficients_all.csv", replace
    keep if inlist(term,"ln_player1_exp","ln_player2_exp","ln_joint_matches","_cons")
    export delimited using "`results'/coefficients.csv", replace
    use `fit', clear
    export delimited using "`results'/fit_statistics.csv", replace
restore
estimates restore main_model
log close
