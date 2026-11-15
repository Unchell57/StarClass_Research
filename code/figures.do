version 16.0
clear all
set more off
args project_root
if `"`project_root'"' == "" {
    local project_root "C:/Users/Вадимъ/Documents/Projects/StarClass_Research"
}
cd `"`project_root'"'
confirm file "input/analysis.dta"
capture mkdir "output"
foreach folder in tables figures models {
    capture mkdir "output/`folder'"
}
use "input/analysis.dta", clear
set scheme s2color

* Export coefficients with the model's own covariance matrix and df.
capture program drop export_model
program define export_model
    args name
    estimates save "output/models/`name'.ster", replace
    tempname handle
    tempfile coefficients
    postfile `handle' str100 term double coefficient se t p lower upper N r2 using `coefficients'
    local terms : colnames e(b)
    foreach term of local terms {
        local b = _b[`term']
        local se = _se[`term']
        local t = cond(`se'>0, `b'/`se', .)
        local p = 2*ttail(e(df_r), abs(`t'))
        local c = invttail(e(df_r), .025)
        post `handle' ("`term'") (`b') (`se') (`t') (`p') ///
            (`b'-`c'*`se') (`b'+`c'*`se') (e(N)) (e(r2))
    }
    postclose `handle'
    preserve
    use `coefficients', clear
    export delimited using "output/tables/`name'.csv", replace
    restore
end

local raw "c.skipper_exp c.crew_exp c.joint_exp i.home c.temperature c.wind_speed c.field_size"
local logs "c.ln_skipper_exp c.ln_crew_exp c.ln_joint_exp i.home c.temperature c.wind_speed c.field_size"
regress result_ratio `raw' if sample_main
estimates store linear
export_model linear_ols
estat vif
estat hettest
estat imtest, white
estat ovtest
predict double residual if e(sample), residuals
predict double fitted if e(sample), xb
predict double cooksd if e(sample), cooksd
summarize cooksd, detail
sktest residual

regress result_ratio `logs' if sample_main
estimates store log_experience
estat ovtest
export_model log_experience_ols
* Same outcome and sample permit comparison of fit and information criteria.
estimates stats linear log_experience
regress result_ratio `logs' if sample_main, vce(cluster year)
estat ovtest
export_model log_experience_cluster_year

* Interection of skipper's and crew's ln experience
regress result_ratio `logs' c.ln_skipper_exp#c.ln_crew_exp if sample_main, vce(cluster year)

* Home-country dummy interaction required by the course.
regress result_ratio c.ln_skipper_exp c.ln_crew_exp ///
    c.ln_joint_exp##i.home c.temperature c.wind_speed c.field_size ///
    if sample_main, vce(cluster year)
test 1.home#c.ln_joint_exp
export_model home_interaction

* Classical Chow test: equal intercept and all slopes for home vs away crews.
regress result_ratio i.home##(c.ln_skipper_exp c.ln_crew_exp ///
    c.ln_joint_exp c.temperature c.wind_speed c.field_size) if sample_main
testparm 1.home 1.home#c.ln_skipper_exp 1.home#c.ln_crew_exp ///
    1.home#c.ln_joint_exp 1.home#c.temperature 1.home#c.wind_speed 1.home#c.field_size
* Repeat with clustered covariance because classical Chow assumes homoskedasticity.
regress result_ratio i.home##(c.ln_skipper_exp c.ln_crew_exp ///
    c.ln_joint_exp c.temperature c.wind_speed c.field_size) ///
    if sample_main, vce(cluster year)
testparm 1.home 1.home#c.ln_skipper_exp 1.home#c.ln_crew_exp ///
    1.home#c.ln_joint_exp 1.home#c.temperature 1.home#c.wind_speed 1.home#c.field_size

* Championship effects control for event-level differences.
* Main weather effects are absorbed; interaction measures differential performance.
regress result_ratio c.ln_skipper_exp c.ln_crew_exp ///
    c.ln_joint_exp##i.home c.ln_joint_exp#c.wind_speed i.year ///
    if sample_main, vce(cluster year)
estimates store event_effects
export_model event_effects
margins, dydx(ln_joint_exp) at(wind_speed=(5 15 25))
marginsplot, title("Joint experience and wind") ytitle("Effect on normalized placing")
graph export "output/figures/experience_wind.png", replace width(1800)

* Weather interactions with all three experience measures, with event effects.
* Retain the home indicator as a control; no home interactions in this model.
* Event effects absorb the main effects of temperature and wind speed.
regress result_ratio c.ln_skipper_exp c.ln_crew_exp c.ln_joint_exp ///
    i.home i.year ///
    c.ln_skipper_exp#c.temperature c.ln_skipper_exp#c.wind_speed ///
    c.ln_crew_exp#c.temperature c.ln_crew_exp#c.wind_speed ///
    c.ln_joint_exp#c.temperature c.ln_joint_exp#c.wind_speed ///
    if sample_main, vce(cluster year)
estimates store weather_experience
export_model weather_experience_interactions
testparm c.ln_skipper_exp#c.temperature c.ln_skipper_exp#c.wind_speed ///
    c.ln_crew_exp#c.temperature c.ln_crew_exp#c.wind_speed ///
    c.ln_joint_exp#c.temperature c.ln_joint_exp#c.wind_speed

* Parsimonious model on the same sample for direct comparison.
regress result_ratio c.ln_skipper_exp c.ln_crew_exp ///
    if sample_main, vce(cluster year)
estimates store simple_experience
export_model simple_experience

foreach sample in sample_final sample_history {
    quietly count if `sample'
    if r(N)>30 {
        regress result_ratio `logs' if `sample', vce(cluster year)
        export_model sensitivity_`sample'
    }
}
* Exploratory serial-dependence diagnostic for recurring pairs in consecutive years.
* This is a residual-lag check, not a formal Wooldridge panel test.
xtset pair_numeric year
generate double lag_residual = L.residual
quietly count if !missing(residual, lag_residual)
if r(N)>30 {
    regress residual lag_residual if sample_main, vce(cluster pair_numeric)
    test lag_residual
}

histogram result_ratio if sample_main, fraction title("Normalized championship placing")
graph export "output/figures/result_distribution.png", replace width(1800)
graph box result_ratio if sample_main, over(home) title("Placing by home status")
graph export "output/figures/home_boxplot.png", replace width(1800)
twoway (scatter result_ratio joint_exp if sample_main, msize(tiny)) ///
    (lfit result_ratio joint_exp if sample_main), ///
    title("Joint experience and championship placing") legend(off)
graph export "output/figures/experience_scatter.png", replace width(1800)
twoway scatter residual fitted, yline(0) title("OLS residuals and fitted values")
graph export "output/figures/residual_fitted.png", replace width(1800)
qnorm residual, title("OLS residual normal quantile plot")
graph export "output/figures/residual_qq.png", replace width(1800)
pwcorr result_ratio skipper_exp crew_exp joint_exp home temperature wind_speed field_size if sample_main, sig obs
preserve
collapse (count) N=result_ratio (mean) mean_result=result_ratio ///
    mean_joint_exp=joint_exp temperature wind_speed rain_coverage if sample_main, by(year)
export delimited using "output/tables/year_summary.csv", replace
twoway connected wind_speed year, title("Mean wind over racing days") ytitle("km/h")
graph export "output/figures/weather_by_year.png", replace width(1800)
restore
display "Inference uses only 18 championship clusters in the main sample; interpret p-values cautiously."
display "Complete rankings mechanically constrain event-average placing. Weather coefficients describe relative outcomes."
display "Experience may reflect ability and partner selection. Causal identification and instruments require substantive justification."
