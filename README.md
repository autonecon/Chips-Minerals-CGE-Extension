# Critical minerals, chips and AI in a global CGE model

This repository holds a global computable general equilibrium (CGE) model of AI, chips and critical minerals: the model code, every input it reads, and the settings of 58 runs that can each be reproduced with one command.

The model is GTAP-RD, the recursive dynamic version of the standard GTAP model, written in Julia, with four layers added on top:

1. **AI as a layer of tasks.** In every occupation, industry and region a share of tasks is done by AI, and firms keep a task with AI only while AI is cheaper than a person. AI's chips are an installed stock with a five-year life, bought out of saving.
2. **Chips and chipmaking tools as goods of their own.** Advanced logic, mature logic and memory are split out of electronics, and chipmaking tools out of machinery. Chip output can grow only so fast each year, and a premium clears demand above that ceiling. China's own build-out of advanced logic follows a projected capacity path with learning by doing.
3. **Critical minerals.** Rare earths, magnets, gallium, germanium, antimony, yttrium and tungsten are split out of their parent sectors. Chip plants, toolmakers and magnet makers use them in fixed proportion to output. Other buyers can use less of them over time, at a rate that differs by mineral. Supply outside China follows announced projects.
4. **Restrictions as quantity limits cleared by price.** Chip controls, mineral cuts and tool controls are caps on trade flows, each with a price wedge that is zero when the cap is slack. The exporter keeps the premium.

| Document | Contents |
|---|---|
| [docs/EQUATIONS.md](docs/EQUATIONS.md) | every equation the layers add, and where it sits in the code |
| [docs/PARAMETERS.md](docs/PARAMETERS.md) | every setting, its value and its source; values without a source are marked as assumptions |
| [docs/OPTIONS.md](docs/OPTIONS.md) | the options of the code that the included runs do not use |
| [docs/SETTINGS_CHECK.md](docs/SETTINGS_CHECK.md) | how each run's settings are checked before it solves |
| [docs/CORE_MODEL.md](docs/CORE_MODEL.md) | the core GTAP v7 code in `src/` and the four additions to it |
| [docs/REFERENCES.md](docs/REFERENCES.md) | full references for the sources cited |

## Repository layout

```
src/                     GTAP v7 in Julia (Ivanič, 2025); see docs/CORE_MODEL.md
GTAP-RD-revised/         recursive dynamics (GTAP-RD) and the yearly solve loop
GTAP-modules/            the layers added on top of the core
  rare_earth_nest.jl       critical-goods nest, caps, chip capacity, tools, learning
  rare_earths_data.jl      splits the minerals, chips and tools out of their parent sectors
  ai_tasks.jl              AI task layer and the AI chip stock
  tools_invest.jl          chipmaking tools in investment
  gtap_e.jl                GTAP-E capital-energy nest
  sticky_wages.jl          wage rigidity and occupational switching (optional; not used by the included runs)
  tariff_layer.jl          tariff scenarios (optional; not used by the included runs)
  setup/                   reads and aggregates the base data, calibrates the model
scenarios/ai_economy/    the AI model (ai_model.jl) and the results report (report_runs.jl)
scenarios/ai_ci_link/    the run script (run_link.jl); the settings check (param_frozen.jl); the check of the split
                           (split_gate.jl); China's memory fabs and back-end plants (icmb_split.jl); the
                           reference-file builders (make_*.jl, extract_cap_flows.jl, ref_tag.jl); the results
                           extract (extract_link.jl)
inputs/                  every input the runs read (see "Data")
reproduce/               runs.tsv (one line per run), run.sh and make_taiwan_restart_floor.py
tools/                   run_row.sh (one run and its checks), check_state.jl
docs/                    equations, parameters, options, the settings check, the core model and references
papers/                  a two-page policy brief that uses the model
```

## Data

The runs need two kinds of data.

**The base data.** The Open CGE (OCGE) Data Base v5.5, a 2022 global build of input-output, trade and factor-payment data from public sources: <https://github.com/autonecon/OCGE---The-Open-CGE-Database>. The data files are assets of the `v0.5.5-beta` release, not files in that repository itself: download `gsdfdat.har`, `gsdfset.har` and `gsdfpar.har` from the release page into one folder and point `GTAP_BENCHMARK` to that folder. The model aggregates the data to 23 regions at run time. The licensed GTAP Data Base is not needed and is not included.

**This repository's inputs**, all included. Most CSV files start with comment lines (`#`) saying what they hold and where they come from; the table below covers the rest.

| Path | Contents |
|---|---|
| `inputs/regions.csv` | the 23 model regions, the OCGE regions in each (`v55_regions`) and each region's bloc (`kind`); `score` and `net_pull_us` are the author's own alignment indicators, used only to place the regions outside the two blocs in a sphere; they were built outside the model, are not read by the code and enter no run |
| `inputs/derived/gtaprd_split_r23.csv` | the split of rare earths and magnets alone, read only when chips are switched off (`CI_CHIPS=0`); no included run uses it |
| `inputs/derived/rebuild/` | the split the runs read: how the minerals, chips and tools are split out of their parent sectors (trade, use and cost shares by region). It sits in `ga_reg/` (with gallium in chip plants by country; the long file name lists the options it was built with, e.g. `chips` the chip goods, `gagesb` gallium, germanium and antimony, `tol` chipmaking tools, `yw3` yttrium and tungsten as goods of their own, `gareg` gallium by country; each part is described where `run_link.jl` builds the file name) and the split of China's memory between fabs and back end (`rb_set/`); `split_accepted/` lists the known, stated gaps between the split and the base data that the split check accepts |
| `inputs/derived/model_tasks_link_sector.csv.gz` | the AI task data: the share of tasks AI can do by occupation, industry, region and year. It is the product of exposure (the ILO's task scores; Gmyrek et al., 2025), intensity and an adoption path (Radi, 2026). Only its `central` scenario is used |
| `inputs/ai-economy/headcount_shares_map2.csv` | employment by occupation and region (ILOSTAT; regions without data take a peer average, marked in the file), used only by the results report (`report_runs.jl`) to weight jobs by headcount; its regions are a reporting grouping of their own |
| `inputs/scenarios/settings/` | the central settings every run is checked against, and the settings of each sensitivity |
| `inputs/scenarios/supply/` | supply paths: mineral capacity outside China by mineral and by project region, the 2026 step in AI chip capacity, and China's productivity catch-up in mature logic and memory |
| `inputs/scenarios/cuts/` | the yearly cut paths of each scenario, by mineral and destination |
| `inputs/scenarios/references/` | reference paths that some runs read: cap sizes, chip capacity paths, the tools reference and China's projected capacity path (see docs/PARAMETERS.md, "Reference files") |
| `GTAP-RD-revised/ssp/ssp2/region_indexes.csv` | SSP2 paths of GDP, population and labour (KC and Lutz, 2017; Dellink et al., 2017) |

The files in `inputs/` were built outside the model from the sources named in `docs/PARAMETERS.md` and in each file's header.

## Installation

Julia 1.11.7, plus `bash`, `python3` and `gzip` for the run scripts. Every Julia package version is pinned in `Manifest.toml`.

```
git clone <URL of this repository> critical-minerals
cd critical-minerals
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

## Running the model

Each line of `reproduce/runs.tsv` is one run: its id, the run it is compared with, a description and its full settings. To run one:

```
GTAP_BENCHMARK=/path/to/OCGE_v5.5 OUT_DIR=out bash reproduce/run.sh status_quo
```

A run needs about 8 GB of memory and uses one core. A run to 2027 (baseline and scenario) takes about 75 minutes on one core of a 4-core machine, and a run to 2040 takes several times longer. To check the set-up, stop at an earlier year:

```
GTAP_BENCHMARK=/path/to/OCGE_v5.5 OUT_DIR=out bash reproduce/run.sh status_quo 2027
```

Before running, unset any environment variable whose name starts with `AI_`, `CHIP_`, `LINK_`, `REE_`, `TOOLS_` or `CI_`: the settings check reads every such variable and stops a run that has one it does not expect.

Each run solves the baseline and the scenario year by year, then writes to `OUT_DIR`:

| File | Contents |
|---|---|
| `<id>.log` | the run log |
| `*_runs.jls.gz` | the solved state of every year |
| `<id>_core.csv.gz` | economy-wide results by region and year: scenario, baseline and gap |
| `<id>_chips.csv.gz` | chip, mineral and trade results by region and year |
| `<id>_check.csv` | the residual check of every saved state |

The script exits with 0 only if every year solves and every check passes.

### The runs

The 58 runs in `reproduce/runs.tsv` are:

- **Today's controls and no controls.** `status_quo` (today's chip controls, China's actual yttrium and tungsten cuts and the tool cut), `no_controls`, `today_chips_only` and `today_minerals_only`.
- **The chip lever.** US-bloc caps on advanced logic and memory to the China bloc at 50% and 80% (`chips_*`), and both levers together (`both_*`).
- **The minerals lever.** China's cuts of seven minerals to the US bloc (`minerals_*`), to every destination, of rare earths and magnets only, a one-year cut to Japan, and a ban on gallium, germanium and antimony to the United States.
- **Targeted refusals.** China refusing 30%, 50% or 80% of its yttrium, tungsten and rare earths to allied chip plants and toolmakers, with none (`theta0`) or all (`theta1`) of the new supply outside China reaching them.
- **A Taiwan outage.** A loss of 30%, 50% or 80% of Taiwan's chip capacity from 2027, and a two-year loss of half of it (`taiwan_outage`).
- **Sensitivities.** Each changes one setting from the central case (docs/PARAMETERS.md, "Sensitivity runs").

To compare two runs, take the gap between a run and the run named in its `compare_with` column. Each lever is measured against a run with the other side's controls as they are today and none of its own: the chip runs against `today_minerals_only` (today's mineral cuts, no chip controls), and the mineral, targeted-refusal and Taiwan runs against `today_chips_only` (today's chip controls, no mineral cuts). Runs with both levers compare with `no_controls`, and `status_quo` against `no_controls` gives the effect of today's controls. Most sensitivity runs compare with their own run of today's controls under the same setting; the `compare_with` column gives each.

Notes on a few runs:

- `taiwan_outage` is run in two passes. `taiwan_outage_pass1` runs the outage to 2028; `reproduce/make_taiwan_restart_floor.py` turns its output into a floor on Taiwan's chip output from 2029; `taiwan_outage` then runs to 2040 with that floor. The floor file is included (`inputs/scenarios/references/taiwan_outage/`), so `taiwan_outage` can also be run on its own.
- Three runs (`ceiling_20_minerals_80`, `tungsten_stock_055_minerals_80`, `korea_magnets_minerals_80`) use the solver aid `LANE_CLOSE_MARGINS=1`. Solver aids were set run by run to reach a solution (docs/PARAMETERS.md, "Solver settings").
- Mineral cuts of 75% and 80% to every destination, and the flat 0.10 elasticity case at 80%, do not solve to 2040 and are not included.

Each run solves its own baseline first, so no stored baseline is needed. Before it solves anything, a run checks every setting it was given against its settings file ([docs/SETTINGS_CHECK.md](docs/SETTINGS_CHECK.md)).

## Policy brief

`papers/policy_brief.pdf` is a two-page policy brief that uses this model. `papers/policy_brief.md` is the same text in Markdown.

## Licence

MIT (`LICENSE`). The core GTAP v7 model in Julia (`src/`) is by Maros Ivanič. Everything outside `src/` is by David Radi.

## Citation

If you use this code, please cite it:

```
@software{radi2026criticalminerals,
  author = {Radi, David},
  title  = {Critical minerals, chips and AI in a global CGE model},
  year   = {2026}
}
```

Please also cite the models it builds on:

- Hertel, T.W. (ed.) (1997) *Global trade analysis: modeling and applications*. Cambridge: Cambridge University Press.
- Corong, E., Hertel, T., McDougall, R., Tsigas, M. and van der Mensbrugghe, D. (2017) 'The standard GTAP model, version 7', *Journal of Global Economic Analysis*, 2(1), pp. 1–119. doi:10.21642/JGEA.020101AF.
- Aguiar, A., Corong, E. and van der Mensbrugghe, D. (2019) *The GTAP Recursive Dynamic (GTAP-RD) Model: Version 1.0*. Center for Global Trade Analysis, Purdue University. <https://ageconsearch.umn.edu/record/333133>.
- Ivanič, M. (2025) 'The GTAP v7 model in Julia', *Journal of Global Economic Analysis*, 10(1), pp. 175–217. doi:10.21642/JGEA.100104AF.
