# Options not used by the included runs

The code reads its settings from environment variables. The 58 runs in `reproduce/runs.tsv` set the options documented in [PARAMETERS.md](PARAMETERS.md). The code also carries the options listed here, which no included run sets. They are optional features of the model (for example other ways to allocate a capped good, wage rigidity, tariffs, a static solve) or diagnostics.

What to know before using one:

- Each option is described in a comment where it is read (the file in the second column).
- The settings check stops a run that sets an option its settings file does not allow ([SETTINGS_CHECK.md](SETTINGS_CHECK.md)), so a run with one of these options needs its own settings file.
- Some options need input files that were built outside the model and are not included (other variants of the split of minerals and chips, and AI task files on other maps). The code stops with a message naming the missing file.
- The results of the included runs do not depend on any of these options.

## Model options

| Option | Read in |
|---|---|
| `AI_CHIP_MARGIN_MU` | `scenarios/ai_ci_link/run_link.jl` |
| `AI_CHIP_MARGIN_TO` | `scenarios/ai_ci_link/run_link.jl` |
| `AI_EQUIP_R` | `scenarios/ai_ci_link/run_link.jl` |
| `AI_GMAX_CLIP` | `scenarios/ai_economy/ai_model.jl` |
| `AI_HBM_LOG` | `GTAP-modules/ai_tasks.jl`, `scenarios/ai_ci_link/run_link.jl` |
| `AI_IMPORT_HOLD` | `scenarios/ai_economy/ai_model.jl` |
| `AI_IMPORT_HOST` | `scenarios/ai_economy/ai_model.jl` |
| `AI_IMPORT_LEVERS` | `scenarios/ai_economy/ai_model.jl` |
| `AI_IMPORT_SHARES` | `scenarios/ai_economy/ai_model.jl` |
| `AI_PRICE_MODE` | `scenarios/ai_economy/ai_model.jl` |
| `AI_PRICE_PATH` | `scenarios/ai_ci_link/run_link.jl`, `scenarios/ai_economy/ai_model.jl` |
| `AI_SELECTION` | `scenarios/ai_economy/ai_model.jl` |
| `AI_SIGMA_H` | `scenarios/ai_economy/ai_model.jl` |
| `AI_SIGMA_S` | `scenarios/ai_economy/ai_model.jl` |
| `ANCHOR_YEAR` | `scenarios/ai_economy/ai_model.jl` |
| `AUG_SCALE` | `scenarios/ai_economy/ai_model.jl` |
| `CAL_INCP_CAP` | `GTAP-RD-revised/setup/model_setup.jl` |
| `CAL_TRIM_LAND` | `GTAP-RD-revised/setup/model_setup.jl` |
| `CAL_TRIM_WEDGE` | `GTAP-RD-revised/setup/model_setup.jl` |
| `CAL_TRIM_WEDGE_MAX` | `GTAP-RD-revised/setup/model_setup.jl` |
| `CAPFLOOR_LMIN` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_ADV_ICT` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_COST_FILL` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_DECAY` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_HOME_CAP` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_HOME_LEARN` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_HOME_SHIFT` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_LAG` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_MT` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_OWN_TABLE` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_PACE_FLOOR_FREE` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_PACE_REG` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_PREMIUM_KEEP` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_SHRINK` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_SIGMA_ICA` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_SPLIT` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_TOOLS` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_TOOLS_MOVE_ALL` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_TOOLS_SHARE` | `scenarios/ai_ci_link/run_link.jl` |
| `CHIP_TOOLS_S_REG` | `scenarios/ai_ci_link/run_link.jl` |
| `DYN_REL_LB` | `GTAP-RD-revised/GTAPRD.jl`, `src/initialize_model!.jl` |
| `DYN_TIGHT_FROM` | `GTAP-RD-revised/GTAPRD.jl` |
| `DYN_TIGHT_IPOPT` | `GTAP-RD-revised/GTAPRD.jl` |
| `DYN_TIGHT_REL_LB` | `GTAP-RD-revised/GTAPRD.jl` |
| `EXPAND_ANY_SCENARIO` | `scenarios/ai_economy/ai_model.jl` |
| `EXPAND_IOTA_MAX` | `scenarios/ai_economy/ai_model.jl` |
| `HARD_ONEGO_CAP` | `GTAP-RD-revised/GTAPRD.jl` |
| `HYSTERESIS` | `scenarios/ai_economy/ai_model.jl` |
| `HYSTERESIS_DECAY` | `scenarios/ai_economy/ai_model.jl` |
| `HYSTERESIS_REJOIN` | `scenarios/ai_economy/ai_model.jl` |
| `LINK_CAP_HYBRID_K` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_CAP_OUT_WASTE` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_DENY` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_HOLD_DUST` | `GTAP-modules/rare_earth_nest.jl`, `scenarios/ai_ci_link/run_link.jl` |
| `LINK_HOLD_FROM` | `GTAP-modules/rare_earth_nest.jl` |
| `LINK_HOLD_OUT` | `GTAP-modules/rare_earth_nest.jl` |
| `LINK_HOLD_SHARE` | `GTAP-modules/rare_earth_nest.jl` |
| `LINK_PMAX` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_PMAX_K` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_RENT_IMPORTER` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_REROUTE_SKIP_RR` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_STOCKS` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_SUBCAP` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_SUBCAP_K` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_SUBCAP_MINSHARE` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_SUBCAP_ONESIDED` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_SUBCAP_START` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_SUBCAP_YEARS` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_TARIFF` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_TARIFF_BASE` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_TARIFF_FROM` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_TAX` | `scenarios/ai_ci_link/extract_link.jl`, `scenarios/ai_ci_link/run_link.jl` |
| `LINK_TAX_TO` | `scenarios/ai_ci_link/extract_link.jl`, `scenarios/ai_ci_link/run_link.jl` |
| `LINK_THRIFT` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_THRIFT_BUYERS` | `scenarios/ai_ci_link/run_link.jl` |
| `LINK_THRIFT_CAP` | `scenarios/ai_ci_link/run_link.jl` |
| `LOCK_IN` | `scenarios/ai_economy/ai_model.jl` |
| `MARKUP_TO_FILE` | `scenarios/ai_economy/ai_model.jl` |
| `MU_STEP_BUMP` | `scenarios/ai_ci_link/run_link.jl` |
| `NATURAL_RATE` | `scenarios/ai_economy/ai_model.jl` |
| `NATURAL_RATE_COL` | `scenarios/ai_economy/ai_model.jl` |
| `PARTICIPATION` | `scenarios/ai_economy/ai_model.jl` |
| `PHASE_IN` | `scenarios/ai_ci_link/run_link.jl`, `scenarios/ai_economy/ai_model.jl` |
| `POOL_EXIT` | `scenarios/ai_economy/ai_model.jl` |
| `POOL_EXIT_COL` | `scenarios/ai_economy/ai_model.jl` |
| `POOL_EXIT_FILE` | `scenarios/ai_economy/ai_model.jl` |
| `REE_ALLOC` | `scenarios/ai_ci_link/ref_tag.jl`, `scenarios/ai_ci_link/run_link.jl` |
| `REE_ALLOC_REF` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_CAP_PATH_BASE` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_CAP_PATH_K2` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_CAP_PATH_REF` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_CUT` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_DEP_FIXED` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_DEP_SIGMA_OUT` | `scenarios/ai_ci_link/ref_tag.jl`, `scenarios/ai_ci_link/run_link.jl` |
| `REE_DEP_TAKE` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_EPS` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_FEED_POOL` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_IDLE` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_RAMP_DELAY` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_RENT_WASTE` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_SIGM_LONG` | `scenarios/ai_ci_link/run_link.jl` |
| `REE_TO` | `scenarios/ai_ci_link/run_link.jl` |
| `RHO_REF` | `scenarios/ai_economy/ai_model.jl` |
| `RHO_REF_ANY_SPEC` | `scenarios/ai_economy/ai_model.jl` |
| `RHO_REF_YEAR` | `scenarios/ai_economy/ai_model.jl` |
| `SKILL_DECAY` | `scenarios/ai_economy/ai_model.jl` |
| `SKILL_RECOVERY` | `scenarios/ai_economy/ai_model.jl` |
| `SKILL_RETURN` | `scenarios/ai_economy/ai_model.jl` |
| `STATIC_BLEND` | `scenarios/ai_ci_link/run_link.jl` |
| `STATIC_LONG` | `scenarios/ai_ci_link/run_link.jl` |
| `STATIC_STEPS` | `scenarios/ai_economy/ai_model.jl` |
| `STATIC_YEAR` | `scenarios/ai_economy/ai_model.jl` |
| `SUPPLY_ITERS` | `GTAP-RD-revised/GTAPRD.jl` |
| `SUPPLY_WARM` | `GTAP-RD-revised/GTAPRD.jl` |
| `SWITCHING` | `scenarios/ai_economy/ai_model.jl` |
| `WAGE_CURVE` | `scenarios/ai_economy/ai_model.jl` |
| `WAGE_CURVE_OCC` | `scenarios/ai_economy/ai_model.jl` |
| `XFER_SCALE` | `GTAP-modules/rare_earth_nest.jl` |

## Diagnostics, checks and file locations

| Option | Read in |
|---|---|
| `BASELINE_CHECKPOINT` | `scenarios/ai_economy/ai_model.jl` |
| `BASELINE_FROM` | `scenarios/ai_economy/ai_model.jl` |
| `BASELINE_KEY` | `scenarios/ai_ci_link/run_link.jl`, `scenarios/ai_economy/ai_model.jl` |
| `CAL_DIAG` | `GTAP-RD-revised/setup/model_setup.jl` |
| `CAL_MAX_ITER` | `GTAP-RD-revised/setup/model_setup.jl` |
| `CHECK_TOL` | `tools/check_state.jl` |
| `CHIP_FEED_PARTIAL_TEST` | `scenarios/ai_ci_link/run_link.jl` |
| `COMPARE_BASELINE` | `scenarios/ai_economy/ai_model.jl` |
| `DATA_DUMP` | `GTAP-RD-revised/setup/model_setup.jl` |
| `HEADCOUNT` | `scenarios/ai_economy/report_runs.jl` |
| `LINK_DERIVED_TEST` | `scenarios/ai_ci_link/run_link.jl` |
| `MAP` | `scenarios/ai_ci_link/run_link.jl`, `scenarios/ai_economy/ai_model.jl` |
| `NOSHOCK_DIAG` | `scenarios/ai_economy/ai_model.jl` |
| `POLICY_CHECKPOINT` | `scenarios/ai_economy/ai_model.jl` |
| `PRICE_DIAG` | `GTAP-RD-revised/GTAPRD.jl` |
| `REFERENCE` | `scenarios/ai_economy/report_runs.jl` |
| `REGIONS_CSV` | `scenarios/ai_ci_link/extract_link.jl`, `scenarios/ai_ci_link/make_capref_blend.jl`, `scenarios/ai_ci_link/run_link.jl` |
| `SHOCKS` | `scenarios/ai_ci_link/run_link.jl`, `scenarios/ai_economy/ai_model.jl` |
| `SOLVE_DIAG` | `GTAP-RD-revised/GTAPRD.jl` |
| `SOLVE_DIAG_SKIP` | `GTAP-RD-revised/GTAPRD.jl` |
| `SOLVE_DIAG_TOP` | `GTAP-RD-revised/GTAPRD.jl` |
| `SPLIT_DUMP` | `scenarios/ai_ci_link/run_link.jl` |
| `STATIC_MAX_ITER` | `scenarios/ai_economy/ai_model.jl` |
| `STEP_DIAG_REGION` | `GTAP-RD-revised/GTAPRD.jl` |
| `STEP_VARDUMP` | `GTAP-RD-revised/GTAPRD.jl` |
