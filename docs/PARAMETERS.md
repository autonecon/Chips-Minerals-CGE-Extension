# Parameters and their sources

Every run reads one settings file and one sensitivity tag. The settings are environment variables; each run in `reproduce/runs.tsv` sets every one that differs from the default written in the code, and `scenarios/ai_ci_link/param_frozen.jl` stops a run whose settings depart from its settings file in `inputs/scenarios/settings/` other than by its shock or its one named sensitivity (see [SETTINGS_CHECK.md](SETTINGS_CHECK.md)).

Each value below has a source, or is labelled **Assumption** (our own choice, with the evidence that bears on it where there is any), **Model design** (a modelling choice, not an empirical value), **Calibration** (derived from the sources named) or **Scenario definition** (part of what a scenario is). Equation numbers refer to [EQUATIONS.md](EQUATIONS.md). Full references are in [REFERENCES.md](REFERENCES.md).

## AI and chip links

| Setting | Central | Meaning | Source |
|---|---|---|---|
| `ELY_SHARE` | 0.07 | Electricity's share of an AI task's cost | Michael and Cottier (2026): energy is $594m of the $8,514m annual cost of a one-gigawatt AI data centre |
| `AI_CHIP_SHARE` | 0.558 | Chips' share of an AI task's cost: 60% of the cost other than electricity, 0.6 × (1 − 0.07) | SIA (2026a, p. 9): 50% to 70% of AI data-centre capital spending; midpoint |
| `AI_CHIP_FAB` | 0.3 | Makers' share of an AI chip's price; the rest is the designer's margin and stays in the AI user's capital cost | Nvidia (2026): gross margin 71.1% in fiscal 2026 |
| `AI_CHIP_MEM` | 0.6342 | Memory's share of AI chip component cost (direct plus memory embedded in advanced logic); the model buys 60.3% directly | Somala (2026) |
| `AI_CHIP_LIFE` | 5 | Life of AI chips, years ($\delta$ = 0.2) | Amazon.com (2025, pp. 41-42); Meta Platforms (2025, p. 92) 5.5 years; Alphabet (2025, p. 62) 6 years |
| `AI_CHIP_INHERIT` | 1.4; chn 0.95 | Growth of the inherited AI chip stock over 2023-2025, a year; China set so it holds 10% of the 2025 stock | You et al. (2026) and Rahman (2024) for 140%; Melito and Juniewicz (2026) for China's 10% |
| `AI_HW_FINANCE` | saving | New AI hardware is investment out of saving; income is charged its wear (3a) | Model design |
| `AI_THETA` | 10 | Response of adoption to AI's cost, $\theta$ (2a) | **Assumption** |
| `AI_SIGMA` | 0.5 | Substitution between AI and human tasks, $\sigma$ (2b) | Acemoglu and Restrepo (2022, fn. 33, p. 2008), from Humlum (2020) |
| `AUG_ENDOGENOUS` | 1 | Augmentation of the human tasks left follows adoption (2c) | Model design |
| `AK_PATH` | eff_neutral | AI's efficiency gain is the same in every region | Model design |
| `CHIP_PACE` | ica 0.14, icl 0.07, icm 0.14 | Growth ceiling on chip output, a year (6a) | SEMI (2025a): advanced capacity +69% over 2024-2028. Memory at 14%: **Assumption** (SEMI 2025b gives 5% to 7% for memory wafers) |
| `CHIP_PACE_PATH` | `inputs/scenarios/supply/ai_chip_capacity_path.csv` | 2026 step for advanced logic in Taiwan and the United States, +37.5% | TSMC (2026) 7 nm-and-below revenue, Q1-Q3 2026 against Q1-Q3 2025, +44.4%, less a 5% price rise (TrendForce, 2025c) |
| `CHIP_CAPFLOOR` | 0.04 for each chip | Chip makers' held capital falls at most this share a year (6c) | GTAP-RD depreciation rate in the data; vintage treatment of LINKAGE (van der Mensbrugghe, 2005) |
| `CHIP_TOOLS_CUT` | CN_BLOC from 2027, 0.20 | Tools cut for the China bloc (6b) | **Calibration**: advanced logic and commodity memory are 23.9% to 34.9% of China's chip capacity (OECD, 2025) and China imports about 77% of its chipmaking tools (Yole Group, 2026); 0.24 to 0.35 × 0.77 gives 18% to 27% |
| `CHIP_TOOLS_S` | ica 0.05, icm 0.25, icl 1 | Share of tools the controls do not reach, $s_g$ | **Assumption**; lithography is the binding tool for advanced logic (Yole Group, 2026) |
| `CHIP_TOOLS_LINK` | 0.045 | Yearly recovery of capacity lost to the tool controls, $d$ | Yole Group (2026): China's tool localisation 8% (2021), 23.2% (2025), 39% (2030) |
| `CHIP_TOOLS_MOVE` | icm chn→kor 0.55 | Share of China's memory capacity additions built in Korea under a tool cut, $\omega$ (6g) | **Assumption**: approximate foreign-owned share of China's memory capacity in 2022 |
| `CHIP_TOOLS_INV_SIGMA` | 0.5 | Substitution between tools and the rest of investment, $\sigma_T$ (6h) | **Assumption**; no estimate found |
| `CHIP_PACE_FLOOR` | `inputs/scenarios/references/china_buildout/pacefloor.csv` | China's projected advanced-logic capacity path, $F_t$ (6e) | Gu (2026); Kim (2026), press reports of a bank projection: home supply 8% of China's use in 2025, 66% in 2035 |
| `CHIP_HOME_LEARN_ENDO` | chn ica, b 0.054, from 2027, s 0.5 | Learning by doing in China's advanced logic (6f) | $b$: Goldberg, Juhász, Lo Forte and Thurk (2026, Table A.2, col. 1), 3.7% per doubling. $s$: **Assumption** |
| `CHIP_CATCHUP` | `inputs/scenarios/supply/china_chip_catchup.csv` | China's productivity catch-up in mature logic and memory (6d) | NBS (2023; 2026) unit output; CSIA sales (Qianzhan, 2024; ICMTIA, 2026): closes 57% of the 2022-2025 gap |
| `CHIP_HOME_SIGMA` | ica 9.1; ree, yt 3.3; mag 3.75; ga, ge, sb, w 4.2 | Home against imported, $\sigma_D$ | ica: Fontagné, Guimbard and Orefice (2022), trade elasticity −8.1, so 9.1; as Carey (2026). Minerals: parent sector's GTAP value, $\sigma_D = \sigma_M/2$ (Hertel et al., 2007) |
| `REE_SIGM_GOODS` | ree, yt 6.6; mag 7.5; ica 9.1 | Between import sources, $\sigma_M$ | Parent sector's GTAP value (Hertel et al., 2007, Table 1); ica as above. Gallium, germanium, antimony and tungsten keep the non-ferrous metals value in the data, 8.4 |
| `CHIP_ICMB_SIGMA` | 8.8 | China's memory fabs against its back end | GTAP import elasticity of electronic equipment; its use here is an **Assumption**. Dies at 88% of back-end output: **Assumption** |
| `CHIP_PREMIUM_TO` | ica 0.7 to usa | Designers' share of the advanced-logic capacity premium | Nvidia (2026) gross margin |
| `CHIP_PREMIUM_OWN` | see `runs.tsv` | Foreign owners' shares of the makers' premium, by region | Micron Technology (2025); TrendForce (2025d-f, 2026c); Sandisk (2024); Kioxia (2024, 2026); IMF Portfolio Investment Positions by Counterpart Economy and Direct Investment Positions by Counterpart Economy (end-2022 equity holdings; IMF, n.d.); Lane and Milesi-Ferretti (2018) |
| `CHIP_ADV_LOOK` | 50 | Share of advanced logic reshipped through packaging hubs that is booked back to Taiwan and Korea, % | **Assumption**, bracketed by SingStat (2026) and DOSM (2026) re-export data |

## Mineral links

| Setting | Central | Meaning | Source |
|---|---|---|---|
| Fixed content (`content` buyers) | ε = 0 | Chip plants, toolmakers and magnet makers buy minerals in fixed proportion to output (4) | Model design; Gholz and Hughes (2021); Bogmans et al. (2026, p. 12) |
| `REE_EPS_GOODS` | yt 0.06→0.08; mag 0.07→0.20; ree, ga, ge, sb 0.10→0.20; w 0.08→0.20 | Other buyers' "use less" elasticity, short → long run, by mineral (9) | Shojaeddini et al. (2025), capped at 0.10 in the short run (Aguilar et al., 2026, pp. 16, 19) and 0.20 in the long run (Bolhuis, Chen and Kett, 2023, p. 10) |
| `REE_EPS_SHAPE` | geometric | Partial adjustment, $\psi = 1 - \varepsilon^S/\varepsilon^L$ | Shojaeddini et al. (2025) |
| Start years | yt, w 2025; others 2027 | First cut year of each mineral; no adaptation before | Yttrium and tungsten: China's licensing from 2025 (MOFCOM and GACC, 2025a, 2025b); others: first year of the scenario cuts |
| `REE_EPS`, `REE_EPS_LONG`, `REE_EPS_YEAR` | 0.1 → 0.5 by 2030 | Other inputs' and chip goods' "use less" path | **Assumption**. Evidence: Atalay (2017); Boehm, Flaaen and Pandalai-Nayar (2015); Peter and Ruane (2026); Bonadio et al. (2021) |
| `REE_SIGM_LONG`, `REE_SIGM_YEAR` | 2.0 by 2031 | Long-run floor on sourcing elasticity | **Assumption** |
| `LINK_THRIFT_ETA` | yt 0.25 | Price-driven yttrium thrift, $\eta$ (5) | **Assumption**: the lowest value at which the yttrium cuts solve; above Shojaeddini et al. (2025), 0.06-0.08 |
| `REE_FEED` | ree 0.60, ga 0.70, ge 0.92, sb 0.84, w 0.80 | Feedstock share of processors' output outside China | Price pairs: MP Materials (2026), Sovereign Metals (2026); USGS (2025a, 2025b); Perpetua Resources (2026, Table 16-2). Tungsten: **Assumption** (range 0.70-0.90) |
| `REE_CAP_PATH`, `REE_CAP_PATH_REG` | `inputs/scenarios/supply/` | Build-out path of mineral capacity outside China, $I_{k,r}(t)$ (8) | IEA (2026a, 2026b, 2026c); Korea Zinc (2025); company releases |
| `REE_CAP_PATH_K_GOODS` | ga 0.40, ge 0.50, sb 0.27, w 0.08, yt 0.14, ree 0.18, mag 0.13 | Short-run supply response above the path, $\zeta$ | Shojaeddini et al. (2025), short run (Nd for rare earths, Dy for magnets) |
| `REE_CAP_PATH_K2_GOODS` | ga 0.55, ge 1.04, sb 0.60, w 0.14, yt 0.44, ree 0.20, mag 0.14 | Long-run supply response from the curve year | Shojaeddini et al. (2025), long run |
| `REE_CURVE_FROM` | ree, mag, sb, w 2032; ga, ge 2029; yt 2033 | Year from which the long-run response and capacity curve apply | Lead times of new mines and plants (IEA, 2026a, pp. 116, 288) and the start dates of the projects in `inputs/scenarios/supply/` |
| `REE_CAP_PATH_HARD` | ree, mag 0.001 to the curve year | No price response above the path before 2032 | Lead times (IEA, 2026a, pp. 116, 288); the hold itself is **Assumption** |
| `REE_IDLE` | 0.01 | Rent on idle capacity relative to the base | Model calibration; **Assumption** |
| `LINK_STOCKS_CARRY` | yt 1.333, w 0.458, ga 0.1417, others 0.25 (years) | Stocks in years of normal flow (7a) | yt 16 months: Jackson et al. (2025); Reuters (2026); TOCALO (2026). w 5.5 months: TrendForce (2026d); half a month at plants **Assumption**. ga 1.7 months: USGS (2025a). Others 3 months: **Assumption**, between Japan's 60- and 180-day stockpile targets (IEA, 2024) |
| `LINK_RENT_EXPORTER` | every cap block | The exporter keeps the shortage premium | Bach and Pearson (1996); Bogmans et al. (2026, pp. 27-28) |
| `LINK_REROUTE` | NONBLOC | Third countries' sales to the bloc held at reference while a cut bites (7c) | State Council (2024, Arts. 16, 24) |
| `LINK_REROUTE_GROW` | Malaysia and Kazakhstan: ga, ree; Vietnam: ree, w | These sellers may grow with their own capacity path | Primary producers in their own right (USGS, 2026a, 2026b) |
| `LINK_CAP_PATH` (today's cuts) | `inputs/scenarios/cuts/today_yttrium_tungsten.csv` | China's actual cuts: yttrium from importers' records, tungsten from China's export record | MOF Japan (2026); KCS (2026); GACC (2026); Eurostat (2026a); US Census Bureau (2026) |
| `CHIP_YTUSE` | ypin2_eulow | Names the yttrium use of chip plants carried by the split file; with `CHIP_GA_REG=1` the file read is fixed by its name | BACI 2022 trade data by product code (Gaulier and Zignago, 2010) |
| `CHIP_GA_REG` | 1 | Gallium in chip plants by country | USGS (2026a) end-use shares |

## Other settings in the runs

**Economic values and shocks.**

| Setting | Value in the runs | Meaning | Source |
|---|---|---|---|
| `CHIP_SIGMA` | 4.4, 8.8 | $\sigma_D$ and $\sigma_M$ of memory and mature logic | GTAP values of the parent sector, electronics (Hertel et al., 2007; Aguiar et al., 2019a) |
| `REE_SUPPLY_ETA` | ga 0.40, ge 0.50, sb 0.27, w 0.08, yt 0.14, ree 0.18, mag 0.13 | Short-run supply elasticity of each mineral's makers, before its curve year | Shojaeddini et al. (2025) |
| `REE_CAP_PATH_K` | 0.1 | Price response of output above a mineral's capacity path outside China, before its curve year (the rare earths and magnets are held at 0.001 by `REE_CAP_PATH_HARD`) | **Assumption** |
| `REE_CURVE` | all seven minerals | From its curve year a mineral's capacity outside China moves along a supply curve | Model design |
| `LINK_CAPS` | see `runs.tsv` | The caps of each scenario: chip controls on the US bloc's exports to the China bloc, and China's cuts by mineral and destination | Scenario definition. Today's chip controls: BIS (2023; 2024; 2026a), blocking a share 0.35 of AI-driven purchases (Melito and Juniewicz, 2026; Juniewicz, 2026). Today's mineral cuts: see `LINK_CAP_PATH` |
| `LINK_START` | chips 2027; in the targeted runs also the allied chip plants' caps from 2027 | First year of each cap | Scenario definition |
| `CHIP_LOSS`, `CHIP_LOSS_KILL` | twn 2027: 0.3, 0.5, 0.8 (lasting), and 0.5 for two years (`twn:2027:0.5:2`); idle | Taiwan runs: share of Taiwan's chip capacity lost in 2027; the capital stays in place, idle | Scenario definition (hypothetical) |
| `CHIP_EFF` | chn 2.5, induced | China's AI gets 2.5 times the work per chip, ramped over 2025-2027 | Scenario definition |
| `LINK_CAPS_EXEMPT_MAKERS` | route | Chip-control runs above today's controls: chip makers and toolmakers are exempt from the route caps | Scenario definition |
| `LINK_MU_STEP`, `LINK_CAP_ON_OUTPUT`, `LINK_CAPS_STACK`, `MU_STEP_THRIFT_HOLD` | 0.3, 2, 1, 0 | Targeted-refusal runs only: the refusal is a cap on the allied chip plants' and toolmakers' output share of the mineral, stacked on today's cuts | Scenario definition |
| `LINK_BUYER_CUT_TOTAL` | empty | Targeted-refusal runs only: list of buyer caps whose refusal is a cut of R on the buyers' total use of the mineral, cap = (1 − R) × reference use, rather than a cut on the refusing sources' share alone. The targeted rows name all 21 buyer blocks | Scenario definition |

**Sensitivity runs.** Each changes one setting, or one group of settings, from the central case. Most compare with their own run of today's controls under the same change; the `buildout_*` and `efficiency_*` runs compare with the central `today_minerals_only` or `no_controls`, so that their gap includes the effect of the change itself (see `compare_with` in `runs.tsv`).

| Runs | Setting | Central | Sensitivity |
|---|---|---|---|
| `ceiling_20_*` | `CHIP_PACE` | ica 0.14, icm 0.14 | ica 0.20, icm 0.20 |
| `memory_ceiling_07_*` | `CHIP_PACE` | icm 0.14 | icm 0.07 (SEMI, 2025b) |
| `tungsten_stock_055_*` | `LINK_STOCKS_CARRY` | tungsten 0.458 years (5.5 months) | 0.0458 years (0.55 months) |
| `flat_01_other_inputs_*` | `REE_EPS_LONG` | 0.5 | 0.1 |
| `home_elasticity_455_*` | `CHIP_HOME_SIGMA` | ica 9.1 | ica 4.55 |
| `learning_s1_*` | `CHIP_HOME_LEARN_ENDO` | s = 0.5 | s = 1 |
| `efficiency_125_*`, `efficiency_25_*`, `efficiency_chips_80` | `CHIP_EFF` | none | China 1.25 and 2.5. Scenario definition |
| `korea_magnets_*` | `REE_CAP_PATH_REG` | `capacity_by_project_region.csv` | `capacity_by_project_region_korea_magnets.csv` (Pohang plant, Korea Times, 2026) |
| `flat010_*` (tag `flat_010`) | `REE_EPS_GOODS` | short → long run, capped at 0.10 and 0.20 | long run 0.10 for every mineral except yttrium; short run as central (mag 0.07, w 0.08, others 0.10); yttrium 0.06 → 0.08 | 
| `uncapped_*` (tag `uncapped`) | `REE_EPS_GOODS` | capped at 0.10 and 0.20 | Shojaeddini et al. (2025) estimates uncapped: mag 0.07 → 0.66, ree 0.17 → 0.29, ga 0.50 → 0.94, ge 0.29 → 1.08, sb 0.12 → 0.86, w 0.08 → 0.97, yt 0.06 → 0.08 |
| `fast_*` (tag `fast_adaptation`) | `REE_EPS_YEAR`, `REE_SIGM_YEAR`, `REE_CURVE_FROM` | 2030, 2031; yt 2033, w 2032 | 2028, 2029; yt 2030, w 2029. **Assumption** (earlier adaptation, timing only) |
| `buildout_*` (tags `faster_buildout_c50`, `faster_buildout_c80`) | `CHIP_PACE_FLOOR` | `pacefloor.csv` | `pacefloor_faster_c50.csv`, `pacefloor_faster_c80.csv`: China's projected capacity path raised under tighter chip controls. Scenario definition |

**Model switches.** These select parts of the model and are the same in every run: `AI_CHIP_MEM_NET`, `AI_EQUIP_MIX`, `AI_MEM_FROM`, `CHIP_ADV`, `CHIP_ADV_NORM`, `CHIP_BASE`, `CHIP_CAP`, `CHIP_CELL_SWAP`, `CHIP_COST`, `CHIP_COST_V2`, `CHIP_FEED_V2`, `CHIP_ICMB`, `CHIP_MINFIX`, `CHIP_OWNUSE`, `CHIP_PACE_CAPACITY`, `CHIP_PACE_START`, `CHIP_ROUTE`, `CHIP_TOOLS_RECV`, `CHIP_YW`, `CHIP_YW_FILE`, `REE_CAP_PATH_HARD_TO_CURVE`, `REE_CAP_PATH_REAL`, `REE_DEP`, `RESUME_STOPPED`, `TOOLS_COST`, `TOOLS_SPLIT`. Each is described where it is read in `scenarios/ai_ci_link/run_link.jl`. `PARAM_FROZEN`, `PARAM_FAMILY` and `PARAM_SENS` name the settings check ([SETTINGS_CHECK.md](SETTINGS_CHECK.md)). Settings that appear in the settings files but not in this document are options that are off in every included run; each is described where it is read in `run_link.jl` or the module that uses it.

**The comparison runs without mineral cuts.** `no_controls` (tag `no_rerouting`) also leaves out three settings that only matter when China cuts minerals: the block on rerouting through third countries (`LINK_REROUTE`, `LINK_REROUTE_GROW`) and the hold on rare-earth and magnet supply outside China before 2032 (`REE_CAP_PATH_HARD`). `today_chips_only` (same tag) leaves out the rerouting block and keeps the supply hold. Without mineral cuts the rerouting block has nothing to act on, and without the hold supply outside China keeps its short-run price response. `flat_01_other_inputs_no_controls` (tag `no_rerouting_flat_01`) does the same for the flat 0.1 case.

## Run design and solver settings

The first five rows set the run design and change the results. The rest are solver settings. They were set run by run to reach a solution, which is why they differ between runs, and they are not meant to change the result. Two of them do alter the problem slightly: `LANE_CLOSE` fixes trade lanes that are already near empty (below 1e-12 of the flow) at zero, and `IPOPT_OPTS` sets a time limit, so whether those four runs solve can depend on the machine.

| Setting | Central | Meaning |
|---|---|---|
| `SPEC` | rde | GTAP-RD with GTAP-E and fixed employment |
| `ADOPTION` | cost | AI adoption follows cost (2a) |
| `LAST_YEAR` | 2040 | Last year solved |
| `REE_START` | 2025 | First year of the mineral layer |
| `REE_PHASE` | 1 | Years over which a cut phases in |
| `ZERO_HESS` | 1 | Zero Hessian of the Lagrangian for the square system |
| `DYN_STEPS`, `DYN_HARD_YEARS` | 64; 12 in 2026, 24 in 2027-28, 64 after (three runs: 64 from 2028, or from 2027) | Steps per year |
| `STEP_POWER` | 4 (37 runs), 3 (11 runs), 2 (10 runs) | Step shape |
| `MU_STEP_TIGHTEN` | 2 (39 runs), 1 (10 runs: the targeted-refusal runs and two others), unset (9 runs) | How fast the smoothing of the complementarity conditions is tightened |
| `RE_FB_NONCANCEL` | 1 (39 runs); unset (19 runs) | Non-cancelling form of the smoothed complementarity |
| `LANE_CLOSE` | mag, w: 1e-12 (14 runs); mag, w, ga: 1e-12 (3 runs) | Close near-empty magnet, tungsten (and gallium) trade lanes from `LANE_CLOSE_FROM` (2028; 2027 in 3 runs) |
| `LANE_CLOSE_MARGINS` | 1 (3 runs) | Closed lanes also fix their transport margins (solver aid) |
| `LINK_NOSHOCK_TOL` | 1e-4 | Tolerance of the zero-shock check |
| `SOLVE_MAX_ITER` | 1000 or 2000 | Ipopt iteration cap |
| `IPOPT_OPTS` | 4 runs | Extra Ipopt options (restoration-phase and time limits) |

## Reference files

Some settings point at reference files. These are provided inputs: they were built from reference runs of `run_link.jl` (the AI rollout with no caps and no cuts) whose settings are not among the 58 runs, so they cannot be rebuilt from `reproduce/runs.tsv` alone. The builder scripts are included to show how each file is made. The files are: the comparison path of chip capacity (`CHIP_PACE_BASE`), the reference flows for cap sizes (`LINK_CAP_REF`), the tool and learning reference (`CHIP_TOOLS_REF`) and China's projected capacity path (`CHIP_PACE_FLOOR`). The files the runs use are in `inputs/scenarios/references/`. They are built with `scenarios/ai_ci_link/make_pace_base.jl`, `make_capref_blend.jl`, `extract_cap_flows.jl` and `make_pace_floor.jl` from that reference run's output; `make_cap_path_ref.jl` builds an optional reference (`REE_CAP_PATH_REF`) that no included run uses. Each file's first line is a tag (`# split <hash> ...`) that `ref_tag.jl` checks against the split and settings of the run that reads it, so a file built for other settings is refused. The targeted-refusal rows use their own cap reference files in `inputs/scenarios/references/targeted/` (central, uncapped-AI and fast-AI versions), built the same way from the reference run with those rows' settings.
