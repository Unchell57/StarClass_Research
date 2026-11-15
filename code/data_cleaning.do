version 16.0
clear all
set more off
args project_root
if `"`project_root'"' == "" {
    local project_root "C:/Users/Вадимъ/Documents/ChatGPT/EconometricsProject"
}
cd `"`project_root'"'
confirm file "input/final.dta"
confirm file "input/weather.dta"
capture mkdir "output"
capture mkdir "output/tables"

* Championship outcome requires one weather record per championship.
use "input/weather.dta", clear
isid year date
bysort year: assert host_country == host_country[1]
generate byte rainy_day = rain == 1 if !missing(rain)
collapse (mean) temperature wind_speed rain_share=rainy_day ///
    (count) racing_days=date rain_days_observed=rain ///
    (max) max_daily_wind=wind_speed, by(year host_country)
generate rain_coverage = rain_days_observed/racing_days
* Partial observations cannot establish the rain share of the whole event.
replace rain_share = . if rain_days_observed < racing_days
label variable temperature "Mean daily temperature over racing days, C"
label variable wind_speed "Mean daily wind over racing days, km/h"
label variable rain_share "Share of rainy days, complete coverage only"
save "input/weather_championship.dta", replace
export delimited using "output/tables/weather_coverage.csv", replace
tempfile weather
save `weather'

use "input/final.dta", clear
isid year pair_id
assert inrange(home, 0, 1) | missing(home)
assert inlist(skipper_id, player1_id, player2_id)
assert inlist(crew_id, player1_id, player2_id)
merge m:1 year host_country using `weather', assert(match) nogen

* Player numbering is not a sailing role. Map experience through role IDs.
generate skipper_exp = cond(skipper_id == player1_id, player1_matches_prev10, player2_matches_prev10)
generate crew_exp = cond(crew_id == player1_id, player1_matches_prev10, player2_matches_prev10)
generate joint_exp = joint_matches_prev10
generate ln_skipper_exp = ln(1 + skipper_exp)
generate ln_crew_exp = ln(1 + crew_exp)
generate ln_joint_exp = ln(1 + joint_exp)
egen pair_numeric = group(pair_id)
xtset pair_numeric year
generate byte sample_main = model_ready == 1 & identity_uncertain == 0 ///
    & skipper_id != crew_id & !missing(result_ratio, home, skipper_exp, crew_exp, joint_exp, temperature, wind_speed)
generate byte sample_final = sample_main & result_status == "final"
generate byte sample_history = sample_main & history_unresolved_rows == 0
generate byte sample_rain = sample_main & !missing(rain_share)
label variable result_ratio "Championship place / field size (lower is better)"
label variable skipper_exp "Skipper prior experience, source prev10 measure"
label variable crew_exp "Crew prior experience, source prev10 measure"
label variable joint_exp "Pair prior experience, source prev10 measure"
label variable sample_main "Source model-ready, known home, distinct resolved people"
label variable sample_history "Main sample with zero unresolved historical rows"
notes: Experience window follows source prev10 fields; historical construction has not been independently reconstructed.
notes: Weather is common to all crews in each championship. Year effects absorb direct weather effects.
notes: Provisional results and unresolved historical rows are retained in main sample and flagged for sensitivity analyses.
sort year place
compress
save "input/analysis.dta", replace
tabulate year sample_main, missing
tabulate result_status sample_main, missing
summarize result_ratio skipper_exp crew_exp joint_exp temperature wind_speed rain_share if sample_main
