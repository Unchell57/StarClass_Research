version 16.0
clear all
set more off
set linesize 160
args storage_root output_dir
local project_root "/Users/akhuseiinov/Documents/Codex/2026-11-27/x20/outputs/StarClass_Research"
if `"`storage_root'"' == "" {
    local storage_root "`project_root'/output/model_runs"
}
if `"`output_dir'"' == "" {
    local output_dir "`storage_root'/results/model_3.1"
}
capture mkdir "`output_dir'"
log using "`output_dir'/joint_tests.log", text replace

* Загружаем текущую model_3.1 с ее исходной ковариационной матрицей.
* Новая регрессия или другой способ расчета ошибок не используются.
estimates use "`storage_root'/results/model_3.1/model.ster"

tempname handle
tempfile tests
postfile `handle' str20 group str100 null_hypothesis double F df_num df_den p N using `tests'

* Проверка 1: оба взаимодействия температуры с опытом равны нулю.
test (_b[temperature_ln_player1] = 0) (_b[temperature_ln_player2] = 0)
post `handle' ("temperature") ("temperature_ln_player1 = temperature_ln_player2 = 0") ///
    (r(F)) (r(df)) (r(df_r)) (r(p)) (e(N))

* Проверка 2: оба взаимодействия ветра с опытом равны нулю.
test (_b[wind_ln_player1] = 0) (_b[wind_ln_player2] = 0)
post `handle' ("wind_speed") ("wind_ln_player1 = wind_ln_player2 = 0") ///
    (r(F)) (r(df)) (r(df_r)) (r(p)) (e(N))

* Проверка 3: оба взаимодействия home с опытом равны нулю.
* Основной коэффициент home в эту гипотезу не входит.
test (_b[home_ln_player1] = 0) (_b[home_ln_player2] = 0)
post `handle' ("home") ("home_ln_player1 = home_ln_player2 = 0") ///
    (r(F)) (r(df)) (r(df_r)) (r(p)) (e(N))

postclose `handle'
preserve
    use `tests', clear
    format F %12.8f
    format p %12.8f
    list, noobs abbreviate(100)
    export delimited using "`output_dir'/joint_tests.csv", replace
restore
log close
