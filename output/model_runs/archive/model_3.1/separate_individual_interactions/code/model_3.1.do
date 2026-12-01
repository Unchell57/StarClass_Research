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

* model_3.1: home и погода с взаимодействиями с каждым логарифмом личного опыта
generate double ln_player1_exp = ln(1 + player1_matches_prev10)
generate double ln_player2_exp = ln(1 + player2_matches_prev10)
generate double ln_exp_interaction = ln_player1_exp * ln_player2_exp
generate double home_ln_player1 = home * ln_player1_exp
generate double home_ln_player2 = home * ln_player2_exp
generate double temperature_ln_player1 = temperature * ln_player1_exp
generate double temperature_ln_player2 = temperature * ln_player2_exp
generate double wind_ln_player1 = wind_speed * ln_player1_exp
generate double wind_ln_player2 = wind_speed * ln_player2_exp

* FE по чемпионатам через индикаторы годов (LSDV)
* Эта параметризация эквивалентна within-оценке коэффициентов опыта
* Прямые эффекты погоды поглощаются FE; взаимодействия с опытом идентифицируются.
* Ставим i.year перед погодой, чтобы сохранить полный набор FE.
regress result_ratio ln_player1_exp ln_player2_exp ln_exp_interaction ///
    home home_ln_player1 home_ln_player2 ///
    temperature_ln_player1 temperature_ln_player2 ///
    wind_ln_player1 wind_ln_player2 i.year ///
    temperature wind_speed if sample_main == 1
assert _se[temperature] == 0
assert _se[wind_speed] == 0
estimates store model_3_1
estimates save "`results'/model.ster", replace

* Рамсей RESET для полной модели, включая индикаторы чемпионатов
estat ovtest
scalar reset_F = r(F)
scalar reset_df = r(df)
scalar reset_df_r = r(df_r)
scalar reset_p = r(p)

* Та же команда Уайта; фиксируем доступность проверки для FE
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

* Остатки по взаимодействию логарифмов личного опыта
twoway scatter residual ln_exp_interaction, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("ln(1 + опыт 1) × ln(1 + опыт 2)") ytitle("Остаток") ///
    title("Остатки: взаимодействие опытов") ///
    name(residuals_interaction, replace)
graph export "`graphs'/residuals_interaction.png", replace width(1800)

* Общий график остатков по регрессорам
graph combine residuals_player1 residuals_player2 residuals_interaction, ///
    cols(3) ycommon xsize(15) ysize(5) ///
    name(residuals_experience, replace)
graph export "`graphs'/residuals_experience.png", replace width(3300)

* Остатки по home
twoway scatter residual home, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Домашний чемпионат (0/1)") ytitle("Остаток") ///
    title("Остатки: home") ///
    name(residuals_home, replace)
graph export "`graphs'/residuals_home.png", replace width(1800)

* Остатки по home_ln_player1
twoway scatter residual home_ln_player1, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("home × ln(1 + опыт игрока 1)") ytitle("Остаток") ///
    title("Остатки: home × опыт 1") ///
    name(residuals_home_player1, replace)
graph export "`graphs'/residuals_home_player1.png", replace width(1800)

* Остатки по home_ln_player2
twoway scatter residual home_ln_player2, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("home × ln(1 + опыт игрока 2)") ytitle("Остаток") ///
    title("Остатки: home × опыт 2") ///
    name(residuals_home_player2, replace)
graph export "`graphs'/residuals_home_player2.png", replace width(1800)

* Остатки по temperature
twoway scatter residual temperature, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Температура, °C") ytitle("Остаток") ///
    title("Остатки: температура") ///
    name(residuals_temperature, replace)
graph export "`graphs'/residuals_temperature.png", replace width(1800)

* Остатки по wind_speed
twoway scatter residual wind_speed, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Скорость ветра, км/ч") ytitle("Остаток") ///
    title("Остатки: ветер") ///
    name(residuals_wind, replace)
graph export "`graphs'/residuals_wind.png", replace width(1800)

* Общий график по добавленным переменным
graph combine residuals_home residuals_home_player1 residuals_home_player2 residuals_temperature residuals_wind, ///
    cols(3) ycommon xsize(15) ysize(8) ///
    name(residuals_added_variables, replace)
graph export "`graphs'/residuals_added_variables.png", replace width(3000)

* Остатки по temperature_ln_player1
twoway scatter residual temperature_ln_player1, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Температура × ln(1 + опыт игрока 1)") ytitle("Остаток") ///
    title("Температура × опыт игрока 1") ///
    name(residuals_temp_player1, replace)
graph export "`graphs'/residuals_temp_player1.png", replace width(1800)

* Остатки по temperature_ln_player2
twoway scatter residual temperature_ln_player2, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Температура × ln(1 + опыт игрока 2)") ytitle("Остаток") ///
    title("Температура × опыт игрока 2") ///
    name(residuals_temp_player2, replace)
graph export "`graphs'/residuals_temp_player2.png", replace width(1800)

* Остатки по wind_ln_player1
twoway scatter residual wind_ln_player1, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Ветер × ln(1 + опыт игрока 1)") ytitle("Остаток") ///
    title("Ветер × опыт игрока 1") ///
    name(residuals_wind_player1, replace)
graph export "`graphs'/residuals_wind_player1.png", replace width(1800)

* Остатки по wind_ln_player2
twoway scatter residual wind_ln_player2, ///
    mcolor(blue) msize(small) ///
    yline(0, lcolor(red) lpattern(dash)) ///
    xtitle("Ветер × ln(1 + опыт игрока 2)") ytitle("Остаток") ///
    title("Ветер × опыт игрока 2") ///
    name(residuals_wind_player2, replace)
graph export "`graphs'/residuals_wind_player2.png", replace width(1800)

* Общий график четырех взаимодействий погоды с опытом
graph combine residuals_temp_player1 residuals_temp_player2 residuals_wind_player1 residuals_wind_player2, ///
    cols(2) ycommon xsize(12) ysize(8) ///
    name(residuals_weather_interactions, replace)
graph export "`graphs'/residuals_weather_interactions.png", replace width(2600)

* Сохраняем таблицу коэффициентов основной модели
tempname handle
tempfile coefficients
postfile `handle' str40 term str20 status double coefficient se t p lower upper N r2 using `coefficients'
* В таблицу включаем регрессоры опыта и константу; все эффекты чемпионатов есть в model.ster
local terms "ln_player1_exp ln_player2_exp ln_exp_interaction home home_ln_player1 home_ln_player2 temperature_ln_player1 temperature_ln_player2 wind_ln_player1 wind_ln_player2 temperature wind_speed _cons"
foreach term of local terms {
    local b = _b[`term']
    local se = _se[`term']
    local c = invttail(e(df_r), .025)
    if `se' == 0 {
        * Omitted не означает нулевого эффекта: тесты и интервалы не определены.
        post `handle' ("`term'") ("omitted_collinear") (`b') (`se') (.) (.) (.) (.) (e(N)) (e(r2))
    }
    else {
        local t = `b'/`se'
        local p = 2*ttail(e(df_r), abs(`t'))
        post `handle' ("`term'") ("estimated") (`b') (`se') (`t') (`p') ///
            (`b'-`c'*`se') (`b'+`c'*`se') (e(N)) (e(r2))
    }
}
postclose `handle'
preserve
    use `coefficients', clear
    export delimited using "`results'/coefficients.csv", replace
restore
estimates restore model_3_1
log close
