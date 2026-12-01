version 16.0
clear all
set more off
set linesize 160
args storage_root
local project_root "/Users/akhuseiinov/Documents/Codex/2026-11-27/x20/outputs/StarClass_Research"
if `"`storage_root'"' == "" {
    local storage_root "`project_root'/output/model_runs"
}
local model "model_1.3"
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

* model_1.3: Логарифмы индивидуального и совместного опыта
generate double ln_player1_exp = ln(1 + player1_matches_prev10)
generate double ln_player2_exp = ln(1 + player2_matches_prev10)
generate double ln_joint_matches = ln(1 + joint_matches_prev10)

* Обычный МНК на основной выборке
regress result_ratio ln_player1_exp ln_player2_exp ln_joint_matches if sample_main == 1
estimates store model_1_3
estimates save "`results'/model.ster", replace

* Рамсей RESET
estat ovtest

* Уайт
estat imtest, white

* Остатки только для выборки регрессии
predict double residual if e(sample), residuals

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

* Сохраняем таблицу коэффициентов основной модели
tempname handle
tempfile coefficients
postfile `handle' str40 term double coefficient se t p lower upper N r2 using `coefficients'
local terms : colnames e(b)
foreach term of local terms {
    local b = _b[`term']
    local se = _se[`term']
    local t = `b'/`se'
    local p = 2*ttail(e(df_r), abs(`t'))
    local c = invttail(e(df_r), .025)
    post `handle' ("`term'") (`b') (`se') (`t') (`p') ///
        (`b'-`c'*`se') (`b'+`c'*`se') (e(N)) (e(r2))
}
postclose `handle'
preserve
    use `coefficients', clear
    export delimited using "`results'/coefficients.csv", replace
restore
estimates restore model_1_3
log close
