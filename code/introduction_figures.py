"""Reproduce the figures and descriptive evidence in report sections I and II."""

from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter
import numpy as np
import pandas as pd


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "output" / "figures"
OUT.mkdir(parents=True, exist_ok=True)
data = pd.read_stata(ROOT / "input" / "analysis.dta", convert_categoricals=False)
sample = data.loc[data["sample_main"].eq(1)]
plt.rcParams.update({"font.family": "serif",
                     "font.serif": ["Times New Roman", "Liberation Serif", "DejaVu Serif"],
                     "font.size": 11, "axes.spines.top": False, "axes.spines.right": False,
                     "axes.spines.left": False, "axes.spines.bottom": False})


def format_axes(ax):
    ax.set_axisbelow(True)
    ax.grid(axis="y", color="#dadada", linewidth=0.6)
    ax.tick_params(length=0)
    ax.set_ylim(0, 0.8)
    ax.set_yticks([0, 0.2, 0.4, 0.6, 0.8])
    ax.yaxis.set_major_formatter(FuncFormatter(lambda x, _: f"{x:.1f}".replace(".", ",")))
    ax.set_ylabel("Среднее нормированное место")


# The count above each point makes sparse experience levels visible.
fig, ax = plt.subplots(figsize=(6.55, 2.25 + 0.5 / 2.54), layout="constrained")
joint = sample.groupby("joint_exp")["result_ratio"].agg(["mean", "size"])
ax.plot(joint.index, joint["mean"], color="#263e56", marker="o", linewidth=1.4)
for x, row in joint.iterrows():
    ax.annotate(f"{int(row['size'])}", (x, row["mean"]), xytext=(0, 7),
                textcoords="offset points", ha="center", fontsize=10)
    ax.annotate(f"{row['mean']:.2f}".replace(".", ","), (x, row["mean"]),
                xytext=(0, -15), textcoords="offset points", ha="center", fontsize=10)
ax.set_xticks(joint.index)
ax.set_xlabel("Число предыдущих чемпионатов в том же составе")
format_axes(ax)
fig.savefig(OUT / "intro_joint_experience.png", dpi=300)
plt.close(fig)

# Pool the right tail so that very rare levels do not dominate the role comparison.
fig, (ax, home_ax) = plt.subplots(1, 2, figsize=(6.55, 2.38),
                                 width_ratios=[2.65, 1], layout="constrained")
for column, label, marker, line, color in [
    ("skipper_exp", "Опыт рулевого", "o", "-", "#263e56"),
    ("crew_exp", "Опыт шкотового", "s", "--", "#9b4b24"),
]:
    means = sample.groupby(sample[column].clip(upper=6))["result_ratio"].mean()
    ax.plot(means.index, means.values, label=label, marker=marker, linestyle=line,
            linewidth=1.4, color=color, markerfacecolor="white")
ax.set_xticks(range(7), ["0", "1", "2", "3", "4", "5", "6+"])
ax.set_xlabel("Предыдущие чемпионаты спортсмена")
format_axes(ax)
ax.legend(frameon=False, ncols=2, loc="upper center", fontsize=10)
home = sample.groupby("home")["result_ratio"].mean()
home_ax.bar(["В гостях", "Дома"], home, color=["#8895a1", "#405971"], width=0.57)
format_axes(home_ax)
home_ax.set_ylabel("")
home_ax.set_yticklabels([])
home_ax.set_xlabel("Место проведения")
for x, mean in enumerate(home):
    home_ax.text(x, mean + 0.025, f"{mean:.2f}".replace(".", ","), ha="center")
fig.savefig(OUT / "intro_individual_experience.png", dpi=300)
plt.close(fig)

# Section II. Give each championship one vote for fleet size and weather summaries.
tables = ROOT / "output" / "tables"
tables.mkdir(parents=True, exist_ok=True)
crew_vars = ["result_ratio", "skipper_exp", "crew_exp", "joint_exp", "home"]
event_vars = ["field_size", "temperature", "wind_speed", "rain_share"]
events = sample.drop_duplicates("year")
summary = pd.concat([sample[crew_vars].describe().T, events[event_vars].describe().T])
summary["r_with_result"] = sample[crew_vars + event_vars].corr()["result_ratio"]
summary.loc[["result_ratio", "rain_share"], "r_with_result"] = np.nan
summary.to_csv(tables / "description_statistics.csv", index_label="variable")

# Check the rank support before interpreting the distribution and its extremes.
for year, entries in sample.groupby("year"):
    size = int(entries["field_size"].iloc[0])
    assert entries["field_size"].eq(size).all()
    assert np.array_equal(np.sort(entries["place"]), np.arange(1, size + 1))
assert np.allclose(sample["result_ratio"], sample["place"] / sample["field_size"])
experience = ["skipper_exp", "crew_exp", "joint_exp"]
assert sample["joint_exp"].le(sample[experience[:2]].min(axis=1)).all()
# Нетипичные наблюдения (таблица 3): частота крайних значений и конкретные выступления.
counts = sample[experience]
assert counts.ge(0).all().all() and counts.mod(1).eq(0).all().all()
screen = sample[["result_ratio", *experience]]
minimum, maximum = screen.min(), screen.max()
pd.DataFrame({"min": minimum, "max": maximum, "at_min": screen.eq(minimum).sum(),
              "at_max": screen.eq(maximum).sum(), "median": screen.median()}
             ).to_csv(tables / "description_outliers.csv", index_label="variable")
at_max_experience = counts.eq(counts.max()).any(axis=1)
cases = sample.loc[at_max_experience, ["year", "player1_name", "player2_name", "place",
                                       "field_size", *experience]]
cases.to_csv(tables / "description_extreme_starts.csv", index=False)
print("Starts with maximum experience on at least one measure:", len(cases))
print("Host championships:", events["host_country"].value_counts().to_dict())
print("Represented teams' country codes:", sample["team_country"].nunique())

ratio = sample["result_ratio"]
decimal = FuncFormatter(lambda value, _: f"{value:.1f}".replace(".", ","))
fig, ax = plt.subplots(figsize=(6.55, 2.15), layout="constrained")
# Count right-closed tenths from the integer ranks, avoiding floating-point bin edges.
tenths = (10 * sample["place"] - 1) // sample["field_size"]
shares = tenths.value_counts(normalize=True).reindex(range(10), fill_value=0) * 100
ax.bar(np.arange(10) / 10, shares, width=0.1, align="edge", color="#7390a7",
       edgecolor="white", linewidth=1)
ax.axhline(10, color="#333333", linestyle="--", linewidth=1)
ax.set(xlim=(0, 1), ylim=(0, 13), xticks=np.linspace(0, 1, 11),
       yticks=[0, 5, 10], xlabel="Нормированное место", ylabel="Доля выступлений, %")
ax.xaxis.set_major_formatter(decimal)
fig.savefig(OUT / "description_distribution.png", dpi=300)
plt.close(fig)

# A small reproducible horizontal offset separates crews with the same experience.
rng = np.random.default_rng(2026)
fig, axes = plt.subplots(1, 3, figsize=(6.55, 2.38), sharey=True, layout="constrained")
for ax, column, title in zip(axes, experience, ["Рулевой", "Шкотовый", "Пара"]):
    x = sample[column]
    ax.scatter(x + rng.uniform(-0.16, 0.16, len(x)), ratio, s=5, alpha=0.18,
               color="#344e64", edgecolors="none")
    means = ratio.groupby(x).mean()
    ax.plot(means.index, means.values, color="#a24c20", marker="o",
            markersize=3, linewidth=1.2)
    ax.set(title=title, xticks=np.arange(0, x.max() + 1, 2), ylim=(-0.02, 1.02))
axes[0].set_ylabel("Нормированное место")
axes[0].set_yticks(np.linspace(0, 1, 6))
axes[0].yaxis.set_major_formatter(decimal)
fig.supxlabel("Число предыдущих чемпионатов", fontsize=11)
fig.savefig(OUT / "description_experience.png", dpi=300)
plt.close(fig)

fig, ax = plt.subplots(figsize=(6.55, 1.78), layout="constrained")
groups = [sample.loc[sample["home"].eq(h), "result_ratio"] for h in (0, 1)]
bp = ax.boxplot(groups, vert=False, whis=(0, 100), widths=0.55, patch_artist=True,
                medianprops={"color": "#172936", "linewidth": 1.7})
for box, color in zip(bp["boxes"], ["#b6c7d3", "#e5bc9f"]):
    box.set_facecolor(color)
ax.set(yticks=[1, 2], yticklabels=["В гостях", "Дома"], xlim=(-0.015, 1.015),
       xticks=np.linspace(0, 1, 6), xlabel="Нормированное место")
ax.xaxis.set_major_formatter(decimal)
fig.savefig(OUT / "description_home.png", dpi=300)
plt.close(fig)
