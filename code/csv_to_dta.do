version 16.0
clear all
set more off
set type double
* Optional first argument overrides the project location after moving it.
args project_root
if `"`project_root'"' == "" {
    local project_root "C:/Users/Вадимъ/Documents/Projects/StarClass_Research"
}
cd `"`project_root'"'
confirm file "input/csv/final_panel.csv"
confirm file "input/csv/weather.csv"

import delimited using "input/csv/final_panel.csv", clear varnames(1) encoding("utf-8")
isid year pair_id
assert inrange(year, 2001, 2019)
assert abs(result_ratio - place/field_size) < 1e-10
compress
save "input/final.dta", replace

import delimited using "input/csv/weather.csv", clear varnames(1) encoding("utf-8")
isid year month day
assert inrange(rain, 0, 1) | missing(rain)
assert !missing(temperature, wind_speed)
generate date = mdy(month, day, year)
format date %tdCCYY-NN-DD
assert !missing(date)
label variable temperature "Daily mean temperature, Celsius"
label variable wind_speed "Daily mean wind speed, km/h"
label variable rain "Rain observed (1), confirmed zero (0), otherwise missing"
compress
save "input/weather.dta", replace
