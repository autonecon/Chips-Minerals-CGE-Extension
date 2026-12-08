# The AI model: GTAP-RD over the SSP2 baseline (from 2022) with AI's effect on labour,
# either as labour-efficiency shocks (TASKS=0) or through the AI task module (TASKS=1,
# GTAP-modules/ai_tasks.jl).
#
# The runs in this repository start from scenarios/ai_ci_link/run_link.jl, which sets the
# region and sector map and the AI input files and then includes this script. They use:
#   SPEC=rde             GTAP-RD with GTAP-E and fixed employment
#   TASKS=1              the AI task module
#   ADOPTION=cost        AI's task share responds to its cost (AI_THETA=10), with task selection
#   AI_SIGMA=0.5         substitution between AI tasks and human tasks
#   ELY_SHARE=0.07       electricity's share of an AI task's cost
#   AK_PATH=eff_neutral  AI's cost path net of the baseline's labour-efficiency growth
#   AUG_ENDOGENOUS=1     augmentation follows AI use
# Every other option described below is an optional feature that no included run uses
# (docs/OPTIONS.md lists them). Some need input files that are built outside the model and
# are not included; this script stops with a message when such a file is missing.
#
# Environment: SPEC (rd, sw, swe or static; swqe adds
# occupational switching, SWITCHING default 0.05; rde is GTAP-E with fixed
# employment, the fixed-jobs counterpart of swqe), RUNS (comma
# list of scenarios, default all in the shock file), LAST_YEAR (2040),
# STATIC_YEAR (2035: the year whose shocks the static run applies to the 2022
# data base), SHOCKS (the grouped shock file), MAP
# (the region and sector grouping CSV), OUT_DIR, OUT_TAG.
# PARTICIPATION, HYSTERESIS, HYSTERESIS_DECAY (sw, swe, swqe; default 0 =
# off): the structural labour-market extensions of StickyWages (participation
# elasticity of each occupation's labour force to its real wage last year;
# yearly share by which the labour supply path drifts down towards past
# employment; yearly decay of that drift). Output files get "_p<value>",
# "_h<value>", "_d<value>" when on. HYSTERESIS_REJOIN=1: a recovery in jobs
# pulls those who left back in, up to the SSP path (tag "_rejoin").
# WAGE_CURVE=<beta> (sw, swe, swqe; default 0 = off; 0.1 central, Blanchflower
# and Oswald 1994): structural unemployment, the wage rule steers to a jobless
# rate that rises when the region's real wage falls (StickyWages header);
# NATURAL_RATE = csv of each region's normal unemployment rate (built outside
# the model from ILOSTAT), column NATURAL_RATE_COL (2015-19 average by
# default; unemployment_rate_pct_2022 adds tag "_u2022"); WAGE_CURVE_OCC=1
# uses each occupation's own wage instead of the region's average
# (exploratory, assumed). Tag "_wc<beta>" ("_occ").
#
# Labour-efficiency shocks (TASKS=0): in each year from 2026, afe[labour, sector, region] is multiplied by
# the grouped factor 1 / (1 - cost cut) on top of the baseline's afe (GTAP-RD
# resets afe to the baseline's each year before this shock). On dataset v5.5
# the five occupations are kept; on GTAP 10 the factors are those of skilled
# and unskilled labour, weighted by v5.5 wage bills (in the shock file).
# Results are saved as solved states; the report takes scenario minus baseline
# in each year.
#
# The AI task module (TASKS=1): the module (GTAP-modules/ai_tasks.jl, AiTasks)
# is added to the model, and AI enters through its levers instead of afe: in
# each year from 2026, at_gamma (share of an occupation's tasks done by AI)
# and at_al (augmentation of the human tasks left) from the grouped task file
# (built outside the model; default inputs/ai-economy/model_tasks_map2.csv.gz), and at_ak
# (AI efficiency) = ai_cost_anchor on the baseline's 2026 state (an AI task
# then costs 27% less than a person's) x (1 + AK_GROWTH)^(year - 2026).
# ELY_SHARE (electricity's share of an AI task's cost; required),
# AK_GROWTH (required; 0 = no fall) and AI_SIGMA (default 1.0). The
# anchor's 27% is against the no-AI baseline's 2026 human cost; the scenario's
# own price moves and augmentation then shift the solved saving, which the shock
# log reports. Before 2026 the levers stay as in the baseline. Static: the
# anchor is on the 2022 data base and A_K takes the STATIC_YEAR cost path. Cells with no row
# keep at_gamma 0, at_al 1. COMPARE_BASELINE (a TASKS=0 runs file of the same
# spec, map and horizon) checks that the module at Γ = 0 reproduces that
# baseline. RUNS=none solves only the baseline and checks.
#
# AK_PATH=real_flat (sensitivity; unset = the central case above): AI's whole
# cost per task, capital and electricity (the module's
# pk = (pfe[cap] kc + pfa[ely] ec) / A_K), stays at its 2026 level in units of
# the region's consumer price (ppriv) along the BASELINE, cell by cell:
#   at_ak(t) = anchor x [R_b(t) / ppriv_b(t)] / [R_b(2026) / ppriv_b(2026)] x (1 + AK_GROWTH)^(t - 2026)
# with R_b = at_pk x at_ak in the baseline state (the AI task's cost at A_K = 1,
# electricity included). Assumed: the flat target covers the whole AI task
# cost, not capital alone, and the deflator is ppriv. In the scenario's own
# solve prices move, so the solved saving is near 27%, not exactly; the shock
# log adds the solved real AI cost index and the baseline-anchored check.
# Dynamic specs only. Output files get "_akreal".
# AK_PATH=eff_neutral (off unless set; ai_eff_neutral_adj in
# GTAP-modules/ai_tasks.jl): at_ak is also
# multiplied, cell by cell, by (afe_b(t) / afe_b(2026))^-1, the baseline's labour
# efficiency growth since the anchor year taken off AI's efficiency, so a flat
# cost path (AK_GROWTH=0) does not give AI the baseline's human efficiency
# growth as a falling relative cost. It acts on the AI runs only; the no-AI
# baseline does not use at_ak. Dynamic specs only; not with real_flat. Output
# files get "_akeff"; the log prints the multiplier's range in LAST_YEAR.
#
# ADOPTION=cost (TASKS=1 only; unset or "data" = the data path above):
# AiTasks(adoption=:cost, theta=AI_THETA) (GTAP-modules/ai_tasks.jl,
# header). The task file's gamma becomes the ceiling at_gmax and the model
# solves Γ = Γmax F(ρ)/F(1 - 0.27), F(ρ) = 1/(1 + ρ^θ), ρ = pk A_L / w: the
# data path where AI saves 27%, less where AI loses its edge, at most
# 1/F(0.73) - 1 above it (4.3% at θ = 10). AI_THETA default 10 (5 and 20 as
# sensitivities). The module refuses Γmax/F(0.73) >= 1 in a cell; this script
# checks the requested runs before solving and stops with the cells (no
# clipping unless AI_GMAX_CLIP is set). Output files get "_cost_th<θ>"; the shock log adds the solved
# task share and the largest Γ/Γmax. Task selection is on by default with
# ADOPTION=cost: files get "_cost_th<θ>_sel", and AI_SELECTION=0 gives exactly
# the model without selection described here (0.73, 4.3%). With
# selection (below) 0.73 becomes
# RHOC, the shock log's saving is the mean saving on the tasks AI does, and
# the lock-in cost premium is the mean premium of the tasks kept by lock-in.
#
# ADOPTION=expand (TASKS=1, dynamic specs only):
# AiTasks(adoption=:expand, theta=AI_THETA, default 5; 3 and 10 as
# sensitivities). The model solves Γ = Γtech / (1 + κ (ρ/ρref)^θ),
# κ = (1 - ι)/ι, ρ = pk A_L / w. ι is the scenario's intensity, used when
# the shock file is built (IOTA below: 0.45 for central and every scenario
# built on its settings, 0.07 slow_narrow, 1 fast_broad); the shock file has
# no intensity column. The technical ceiling is Γtech = the task file's gamma / ι
# (at_gmax): for central this is the fast_broad path (intensity 1) to the
# file's 6-decimal rounding, which this script checks when fast_broad is in the
# file; for uneven, the survey runs (central_survey_uk_us, central_survey_uk_eu)
# and the cut-off runs (aug0.2_central, aug0.3_central, sub0.4_central,
# sub0.6_central) it is their own exposure x
# adoption, which the fast_broad file does not hold. ρref (at_rref) is the
# cost ratio solved in the data-mode central run of the same spec, by cell and
# year, read from RHO_REF (a CSV built outside the model from that runs
# file; default inputs/ai-economy/rho_ref_<that runs file>_central.csv.gz). The
# CSV names its source file, and this script refuses one from another spec, map,
# shock file, electricity share, σ or horizon (RHO_REF_ANY_SPEC=1 overrides,
# and the central run then does not reproduce its data run exactly). At
# AK_GROWTH=0 the central run reproduces the data-mode central run (the shock
# log's max_gap_to_data); with AI cheaper Γ rises towards Γtech, never past
# it. Refused before solving: Γtech >= 1 or a missing ρref in any requested
# cell-year. Output files get "_expand_th<θ>"; the shock log adds the solved
# task share, the data path ι Γtech, the largest Γ/Γtech and the gap to the
# data run. Refused under expand:
# AI_SIGMA != 1 (σ > 1 counts the cost response twice; run σ in data mode);
# any scenario other than the one ρref was solved in (default central: the
# others move off their own data paths at AK_GROWTH=0 through A_L and prices),
# and fast_broad (ι = 1: Γ = Γtech whatever AI costs; its retreat check stays
# on ADOPTION=cost AI_THETA=10). EXPAND_ANY_SCENARIO=1 overrides the scenario
# refusals (compare each such run with its own expand AK_GROWTH=0 run).
# Sensitivities: RHO_REF_YEAR=2026 holds each cell's
# ρref at its 2026 value in every later year (wage growth along central then
# raises adoption; central does not reproduce its data run after 2026), tag
# "_rref2026"; EXPAND_IOTA_MAX=0.8 adds a non-cost ceiling, Γ = ιmax Γtech /
# (1 + κ' (ρ/ρref)^θ), κ' = ιmax/ι - 1 (the data path is still reproduced at
# ρref; as AI gets cheaper Γ tends to ιmax Γtech, not Γtech), set through the
# levers at_gmax = ιmax Γtech and at_iota = ι/ιmax, tag "_imax0.8" (refused
# when ιmax < ι). With it the shock log's mean_task_share and
# max_gamma_over_gtech are against ιmax Γtech.
#
# PHASE_IN=2023 (TASKS=1, dynamic specs): AI starts in
# 2023 instead of 2026. Default SHOCKS: inputs/ai-economy/model_tasks_map2_sector_phasein2023.csv.gz
# (built outside the model; central only). Three paths share one set of non-AI drivers:
#   no-AI baseline   the baseline as without PHASE_IN (saved as :baseline_no_ai);
#                    the AI cost anchor (27% saving) is set on its ANCHOR_YEAR
#                    state (default 2026, as the central runs; below), A_K flat from 2023
#   baseline         the AI that actually happened: central's task shares and
#                    augmentation in 2023, 2024 and 2025, held at the 2025 level
#                    from 2026, AI cost flat at the anchor. GDP still hits SSP2:
#                    the baseline's labour efficiency absorbs AI's 2023-2025 part
#   central          the file's central levers in every year from 2023 (equal to
#                    the baseline's to 2025), AK_GROWTH from 2026 as without PHASE_IN
#   no_ai            task shares 0 and augmentation 1 in every year, on the
#                    baseline's labour efficiency: a world without generative AI
# Results: central minus no_ai = the whole AI effect (the central result); central minus
# baseline = the effect still to come after 2025; baseline minus no_ai = the
# effect of AI to date (report_runs.jl REFERENCE=no_ai gives the first and the
# last). RUNS may name only central and no_ai. Output files get "_phasein2023".
#
# Loss-leader extensions (AI as a loss leader; each off unless set):
# AI_PRICE_PATH=<csv> (TASKS=1): AI's price per task by year from a file, on
# top of the cost path above: columns year,price_index, one row for every
# year from 2026 to LAST_YEAR, index > 0 (1 = the 2026 price; 2.5 = two and a
# half times as dear). The index multiplies the capital an AI task uses
# (AiTasks capital_price, lever at_kmark), so AI's capital
# cost per task rises with it and its electricity per task does not; with
# AK_PATH=real_flat the capital part of its real cost along the baseline.
# Years before 2026 and the AI baseline (PHASE_IN) keep index 1. The
# loss-leader path is built outside the model. Output files get
# "_pp<file name without .csv>"; the shock log adds the index.
# AI_PRICE_MODE=markup_home|markup_abroad (with AI_PRICE_PATH): the index is
# instead a markup on the capital part of AI's price, its revenue the buying
# region's income or (markup_abroad) paid to the regions in MARKUP_TO_FILE;
# see AI_PRICE_MODE below.
# LOCK_IN=<λ> (ADOPTION=cost or expand): firm lock-in (ai_tasks.jl header):
# AI's task share rises to its cost-best level at once but falls towards it
# closing only a share λ of the gap a year (1 = off, as without LOCK_IN; 0 =
# never falls), in each scenario from 2026 on (the AI baseline under
# PHASE_IN, and the check run without shocks, keep the plain rule). Output
# files get "_lock<λ>"; the shock log adds the wage-bill weighted share of
# tasks AI keeps only because of lock-in (Γ - Γ*), the share of AI cells
# where it binds, and the cost premium on the kept tasks (AI's cost per task
# over a person's, minus 1, weighted by the tasks kept).
# AUG_SCALE=1 (ADOPTION=cost or expand, dynamic): augmentation follows AI use
# (sensitivity). By default A_L (at_al, the boost to the
# human tasks left) follows the task file's data path whatever AI costs. With
# AUG_SCALE the boost in year t is 1 + (A_L data - 1) s, where s = min(1,
# Γ / Γmax) is last year's solved task share over its ceiling in that cell
# (1 where the ceiling is 0, and in the first year of each run). A one-year
# lag (assumed: the boost builds with use) keeps A_L a lever. Γ can sit just
# below Γmax with no price rise, so compare against a no-rise run with
# AUG_SCALE. Scenarios only (the AI baseline keeps the data path). Output
# files get "_augs". A lower A_L also lowers AI's relative cost ρ = pk A_L / w,
# so the cost rule keeps a little more AI, which raises s the next year (a
# damping feedback: AI is given back more slowly, not taken away). Under
# ADOPTION=expand the ceiling is Γtech ι (ιmax), the data share. Refused with
# PHASE_IN (the scenario's own levers before 2026 would be scaled).
# AUG_ENDOGENOUS=1 (ADOPTION=cost or expand; off unless set): augmentation follows AI use in the same
# year, inside the model (AiTasks aug_follows_adoption): the task file's A_L
# becomes the lever at_almax and A_L = 1 + (at_almax - 1) s is solved, s the
# cell's cost-adjusted adoption ratio (Γ/Γmax under ADOPTION=cost; with LOCK_IN
# the share kept). When dearer AI makes firms give back tasks the boost goes
# with them. Not with AUG_SCALE (the lagged lever form of the same idea).
# Output files get "_augend".
# SKILL_RETURN=<r>, SKILL_DECAY=<d> (SPEC=swqe): skill loss in occupational
# switching (sticky_wages.jl header): moving back into an occupation below its
# baseline goes at r times the normal speed, and the skill of those who left
# falls by a share d a year, so returners bring fewer efficiency units. Output
# files get "_sr<r>", "_sd<d>"; the labour report adds the lasting loss.
# SKILL_RECOVERY=<z>, POOL_EXIT=<x> (with SKILL_DECAY): the lasting loss fades
# at z a year and the pool of leavers shrinks at x a year; tags "_sz", "_sx".
# POOL_EXIT_FILE=<csv> (with SKILL_DECAY): x by occupation instead, from a
# file with columns gtap_occ and POOL_EXIT_COL (default
# labour_force_exit_rate_pct, in percent), built outside the model from BLS
# Table 1.10. It must list every labour type of the database (so it
# does not fit the GTAP 10 two-labour data as written); tag "_sxf<file>".
# The BLS rates are US rates, used for every region (assumed). The
# labour-force exit rate covers leaving the labour force only, not settling
# for good in another occupation, so as x it is a low rate (a more lasting
# loss); POOL_EXIT_COL=occupational_transfer_rate_pct is the natural
# sensitivity.
# With SKILL_DECAY on, labour supply and employment (qe) are in efficiency
# units: report_runs.jl's employment, labour-supply and labour-force rows then
# count skill lost as well as people. The skill loss is in the labour report's
# skill_loss_pct; report it with the results.
using Serialization, HeaderArrayFile, NamedArrays
const AI_DIR = @__DIR__
const MAP_CSV = get(ENV, "MAP", joinpath(AI_DIR, "model_map_v2.csv"))
const TASKS = get(ENV, "TASKS", "0") == "1"
const FIRST_SHOCK_YEAR = 2026   # first year of the scenarios' own AI path and of the AI cost path
const PHASE_IN = parse(Int, get(ENV, "PHASE_IN", "0"))
PHASE_IN == 0 || 2023 <= PHASE_IN < FIRST_SHOCK_YEAR || error("PHASE_IN must be unset, 0 or a year from 2023 to $(FIRST_SHOCK_YEAR - 1), not $PHASE_IN")
PHASE_IN > 0 && !TASKS && error("PHASE_IN needs TASKS=1 (the AI task module)")
const AI_START = PHASE_IN > 0 ? PHASE_IN : FIRST_SHOCK_YEAR   # first year with AI in the model
const BASE_KEY = "__baseline__"   # the AI baseline's levers (PHASE_IN)
const NO_AI = "no_ai"             # every year Γ 0, A_L 1 (PHASE_IN)
# LINK_NO_AI = true (set by a wrapper, scenarios/ai_ci_link/run_link.jl): no_ai may be
# named in RUNS without PHASE_IN, a policy run with the AI levers at their no-AI values
# and the wrapper's other shocks (the rare-earth cut alone).
const ALLOW_NO_AI = @isdefined(LINK_NO_AI) && LINK_NO_AI
const PHASE_SOURCE = "central"    # the scenario whose 2023-2025 levers are the baseline's
# ANCHOR_YEAR (PHASE_IN only; default 2026): the no-AI baseline year whose
# state sets the AI cost anchor (AI task 27% cheaper than a person there).
# A_K is then flat from PHASE_IN. 2026
# keeps AI's cost exactly as in the central runs, so the phase-in changes only
# the timing of adoption; AI is then dearer against wages in 2023-2025 (a
# smaller saving), in line with the fall in AI prices over those years.
# ANCHOR_YEAR=PHASE_IN anchors 27% in 2023;
# with flat A_K and rising wages AI is then cheaper than in the central runs by
# 2026. Output files with a year other
# than 2026 get "_anchor<year>".
const ANCHOR_YEAR = PHASE_IN > 0 ? parse(Int, get(ENV, "ANCHOR_YEAR", string(FIRST_SHOCK_YEAR))) : FIRST_SHOCK_YEAR
PHASE_IN > 0 && !(PHASE_IN <= ANCHOR_YEAR <= FIRST_SHOCK_YEAR) && error("ANCHOR_YEAR must be from $PHASE_IN to $FIRST_SHOCK_YEAR, not $ANCHOR_YEAR")
PHASE_IN == 0 && haskey(ENV, "ANCHOR_YEAR") && error("ANCHOR_YEAR is for PHASE_IN runs only")
const SHOCKS = get(ENV, "SHOCKS", "inputs/ai-economy/" *
    (PHASE_IN > 0 ? "model_tasks_map2_sector_phasein$(PHASE_IN).csv.gz" : TASKS ? "model_tasks_map2.csv.gz" : "model_shocks_map2.csv.gz"))
const _DB = get(ENV, "GTAP_BENCHMARK", "")
isempty(_DB) && error("set GTAP_BENCHMARK")
_codes(k) = Set(string.(collect(NamedArray(HeaderArrayFile.File(joinpath(_DB, "gsdfset.har"))[k]))))
const DB_REG, DB_COMM = _codes("reg"), _codes("comm")
const ON_GTAP10 = !("pet" in DB_COMM)

# Grouping from the map: on v5.5 the v55 codes; on GTAP 10 the v55 region codes
# it has plus its own composite regions, and its own sector codes.
const MAPROWS = [split(l, ",") for l in Iterators.drop(eachline(MAP_CSV), 1)]
function _groups(kind)
    out = Pair{String,Vector{String}}[]
    # On GTAP 10 a code listed as a GTAP 10 code wins over the same v5.5 code,
    # because some composite codes mean different places (v5.5 XEF is the rest
    # of East Africa; GTAP 10 xef is the rest of EFTA).
    g10 = Set(c for f in MAPROWS if f[1] == kind for c in split(get(f, 4, "")))
    for f in MAPROWS
        f[1] == kind || continue
        v55 = lowercase.(split(f[3])); extra = split(get(f, 4, ""))
        codes = ON_GTAP10 ? (kind == "region" ? [filter(c -> c in DB_REG && !(c in g10), v55); filter(in(DB_REG), extra)] : String.(extra)) : v55
        push!(out, String(f[2]) => unique(String.(codes)))
    end
    return out
end
REGION_GROUPS = _groups("region")
COMMODITY_GROUPS = _groups("sector")
let listed = Set(c for (_, cs) in REGION_GROUPS for c in cs), lc = Set(c for (_, cs) in COMMODITY_GROUPS for c in cs)
    for G in (REGION_GROUPS, COMMODITY_GROUPS)
        allc = [c for (_, cs) in G for c in cs]
        length(allc) == length(unique(allc)) || error("a code is in two groups")
    end
    left = sort(collect(setdiff(DB_REG, listed)))
    isempty(left) || println(stderr, "regions in no group (go to rest): ", join(left, " "))
    lcl = setdiff(DB_COMM, lc)
    isempty(lcl) || error("sectors in no group: ", join(sort(collect(lcl)), " "))
end
KEEP_OCCUPATIONS = true   # ignored on GTAP 10, which has two labour types
include(joinpath(AI_DIR, "..", "..", "GTAP-modules", "setup", "data_setup.jl"))
# POST_CAL!() (a wrapper's function; unset here): changes to the calibrated base made after the
# calibration solve, e.g. an elasticity that is recalibrated analytically at the base
# (scenarios/ai_ci_link/run_link.jl CHIP_HOME_SIGMA)
@isdefined(POST_CAL!) && POST_CAL!()

# SSP2 drivers.
# The same drivers on both databases: the v5.5 SSP2 indexes (one row set per
# v5.5 region), summed to the model groups through the map's v5.5 codes.
const INDEX_CSV = joinpath(REPO, "GTAP-RD-revised", "ssp", "ssp2", "region_indexes.csv")
const FIRST_YEAR = 2022
const LAST_YEAR = parse(Int, get(ENV, "LAST_YEAR", "2040"))
const YEARS = FIRST_YEAR:LAST_YEAR
levels = Dict{Tuple{String,String,Int},Float64}()
for line in Iterators.drop(eachline(INDEX_CSV), 1)
    f = split(line, ",")
    f[1] == "SSP2" || continue
    y = parse(Int, f[4])
    y in YEARS && (levels[(f[2], f[3], y)] = parse(Float64, f[6]))
end
const SSP_REGION = Dict(lowercase(c) => String(f[2]) for f in MAPROWS if f[1] == "region" for c in split(f[3]))
let ssp = Set(k[1] for k in keys(levels))
    missing_ssp = setdiff(Set(keys(SSP_REGION)), ssp)
    isempty(missing_ssp) || error("v5.5 regions without SSP2 rows: ", join(sort(collect(missing_ssp)), " "))
end
index = Dict{Tuple{String,String,Int},Float64}()
for v in ("population", "labour_force", "gdp_mer")
    have = [c for c in unique(k[1] for k in keys(levels) if k[2] == v) if all(haskey(levels, (c, v, y)) for y in YEARS)]
    for r in regs
        members = [c for c in have if get(SSP_REGION, c, "") == r]
        isempty(members) && error("no SSP2 country for region $r ($v)")
        total(y) = sum(levels[(c, v, y)] for c in members)
        for y in YEARS
            index[(r, v, y)] = total(y) / total(FIRST_YEAR)
        end
    end
end
labour = labour_endowments(mc)
target(r, y) = index[(r, "gdp_mer", y)]
function demography!(m, year)
    note("solving $year")
    for r in regs
        m.data["pop"][r] = Float64(cal["pop"][r]) * index[(r, "population", year)]
        for e in labour
            m.data["qe"][e, r] = Float64(cal["qe"][e, r]) * index[(r, "labour_force", year)]
        end
    end
end

# Grouped shocks: scenario => year => [(labour, sector, region, factor)].
const ACTS = string.(collect(mc.sets["acts"]))
const FACTORS = Dict{String,Dict{Int,Vector{Tuple{String,String,String,Float64}}}}()
# Task module: scenario => year => [(labour, sector, region, gamma, al_factor)].
const LEVERS = Dict{String,Dict{Int,Vector{NTuple{5,Any}}}}()
open(`gzip -dc $SHOCKS`) do io
    head = split(readline(io), ",")
    col = Dict(h => i for (i, h) in enumerate(head))
    for line in eachline(io)
        f = split(line, ",")
        lab = String(f[col["labour"]])
        lab in labour || continue
        y = parse(Int, f[col["year"]])
        y <= LAST_YEAR || continue
        s, r = String(f[col["sector"]]), String(f[col["region"]])
        (s in ACTS && r in regs) || error("shock for $s, $r is not in the model")
        if TASKS
            c = parse(Float64, f[col["c"]])
            abs(c - 0.27) < 1e-9 || error("starting saving $c in $s, $r: this script assumes 0.27 everywhere")
            push!(get!(get!(LEVERS, String(f[col["scenario"]]), Dict{Int,Vector{NTuple{5,Any}}}()), y, NTuple{5,Any}[]),
                (lab, s, r, parse(Float64, f[col["gamma"]]), parse(Float64, f[col["al_factor"]])))
            # FACTORS keeps the scenario and year list for the checks below (factor 1: afe is not shocked).
            push!(get!(get!(FACTORS, String(f[col["scenario"]]), Dict{Int,Vector{Tuple{String,String,String,Float64}}}()), y, Tuple{String,String,String,Float64}[]),
                (lab, s, r, 1.0))
        else
            push!(get!(get!(FACTORS, String(f[col["scenario"]]), Dict{Int,Vector{Tuple{String,String,String,Float64}}}()), y, Tuple{String,String,String,Float64}[]),
                (lab, s, r, parse(Float64, f[col["afe_factor"]])))
        end
    end
end
isempty(FACTORS) && error("no shocks read from $SHOCKS for labour types ", join(labour, ", "))
# AI_ACT_ALIAS (child activity => parent sector; set by a wrapper such as
# scenarios/ai_ci_link/run_link.jl, unset here): activities made in memory from a
# parent sector (the rare-earth split's ree, mag and a_re parts) take the parent's
# rows, so their workers face the same AI shock as the sector they came from.
if @isdefined(AI_ACT_ALIAS)
    for (child, parent) in AI_ACT_ALIAS
        (child in ACTS && parent in ACTS) || error("AI_ACT_ALIAS: $child or $parent is not an activity")
    end
    for D in (FACTORS, LEVERS), (_, ys) in D, (_, v) in ys
        append!(v, [(x[1], child, x[3:end]...) for x in copy(v) for (child, parent) in AI_ACT_ALIAS if x[2] == parent])
    end
    note("AI_ACT_ALIAS: ", join(["$c <- $p" for (c, p) in sort(collect(AI_ACT_ALIAS))], ", "))
end
note("scenarios in the shock file: ", join(sort(collect(keys(FACTORS))), ", "))
for (k, ys) in FACTORS, (y, v) in ys
    # A cell with no v5.5 wage bill has no row (factor 1).
    length(v) <= length(labour) * length(ACTS) * length(regs) || error("$k $y: $(length(v)) shock cells, more than the model has")
    length(unique((x[1], x[2], x[3]) for x in v)) == length(v) || error("$k $y: a shock cell twice")
    all(x -> 1.0 <= x[4] < 2.0, v) || error("$k $y: a factor outside [1, 2)")
    y >= AI_START || error("$k: a shock in $y, before $AI_START")
end
if PHASE_IN > 0
    # The baseline takes PHASE_SOURCE's levers for PHASE_IN to the year before
    # FIRST_SHOCK_YEAR, so the file must have every one of those years.
    haskey(LEVERS, PHASE_SOURCE) || error("PHASE_IN: no $PHASE_SOURCE rows in $SHOCKS")
    LAST_YEAR >= FIRST_SHOCK_YEAR || error("PHASE_IN needs LAST_YEAR $FIRST_SHOCK_YEAR or later")
    for y in PHASE_IN:FIRST_SHOCK_YEAR
        haskey(LEVERS[PHASE_SOURCE], y) || error("PHASE_IN=$PHASE_IN: $SHOCKS has no $PHASE_SOURCE rows for $y (the shock file needs phase-in rows for these years)")
    end
end
TASKS && for (k, ys) in LEVERS, (y, v) in ys
    all(x -> 0 <= x[4] < 1 && 0.5 < x[5] < 2, v) || error("$k $y: a task share outside [0, 1) or augmentation outside (0.5, 2)")
end

num(x) = (x isa Number && isfinite(Float64(x))) ? Float64(x) : 0.0
# Shock log: per scenario and year, the largest gap between the solved afe
# ratio (policy / baseline) and the intended factor, and the wage-bill
# weighted mean factor by region (a check that the shock landed as intended).
const SHOCK_LOG = NamedTuple[]
# Task-module levers: every task cell is set each year (Γ 0, A_L 1 unless the
# file has a row), A_K = anchor x cost path. ANCHOR is set once the baseline's
# 2026 state exists (static: on the data base).
const ANCHOR = Dict{Tuple{String,String,String},Float64}()
const NO_NEST = Ref(0)   # grouped rows skipped because the cell has no task nest (logged per run)
ak_path(year) = (1 + AK_GROWTH)^max(year - FIRST_SHOCK_YEAR, 0)
# AI_PRICE_PATH (header): AI's price index by year, 1 before FIRST_SHOCK_YEAR;
# it sets the lever at_kmark (capital per AI task); the A_K multiplier stays cost_path = ak_path.
const PRICE_PATH_FILE = get(ENV, "AI_PRICE_PATH", "")
const PRICE_INDEX = Dict{Int,Float64}()
if !isempty(PRICE_PATH_FILE)
    TASKS || error("AI_PRICE_PATH needs TASKS=1")
    isfile(PRICE_PATH_FILE) || error("AI_PRICE_PATH: no file $PRICE_PATH_FILE")
    let lines = filter(l -> !isempty(strip(l)) && !startswith(l, "#"), readlines(PRICE_PATH_FILE))
        hdr = strip.(split(lines[1], ","))
        iy, ip = findfirst(==("year"), hdr), findfirst(==("price_index"), hdr)
        (iy === nothing || ip === nothing) && error("AI_PRICE_PATH: $PRICE_PATH_FILE needs columns year and price_index")
        for l in lines[2:end]
            f = strip.(split(l, ","))
            y, v = parse(Int, f[iy]), parse(Float64, f[ip])
            haskey(PRICE_INDEX, y) && error("AI_PRICE_PATH: year $y twice")
            (isfinite(v) && v > 0) || error("AI_PRICE_PATH: price_index $v in $y must be positive")
            PRICE_INDEX[y] = v
        end
    end
    isempty(PRICE_INDEX) && error("AI_PRICE_PATH: $PRICE_PATH_FILE has no data rows")
    missing_y = [y for y in FIRST_SHOCK_YEAR:LAST_YEAR if !haskey(PRICE_INDEX, y)]
    isempty(missing_y) || error("AI_PRICE_PATH: $PRICE_PATH_FILE has no row for ", join(missing_y, ", "), " (every year from $FIRST_SHOCK_YEAR to $LAST_YEAR)")
    abs(PRICE_INDEX[FIRST_SHOCK_YEAR] - 1) < 1e-12 || error("AI_PRICE_PATH: the $FIRST_SHOCK_YEAR index must be 1 (the anchor year), not $(PRICE_INDEX[FIRST_SHOCK_YEAR])")
    sy = parse(Int, get(ENV, "STATIC_YEAR", "2035"))
    get(ENV, "SPEC", "rd") == "static" && !haskey(PRICE_INDEX, sy) && error("AI_PRICE_PATH: no row for STATIC_YEAR $sy")
    early = [y for y in keys(PRICE_INDEX) if y < FIRST_SHOCK_YEAR && PRICE_INDEX[y] != 1]
    isempty(early) || error("AI_PRICE_PATH: rows before $FIRST_SHOCK_YEAR must be 1 (they are not used): ", join(sort(early), ", "))
end
price_index(year) = isempty(PRICE_INDEX) || year < FIRST_SHOCK_YEAR ? 1.0 : PRICE_INDEX[year]
cost_path(year) = ak_path(year)
# AK_PATH=real_flat: per cell and year, [R_b(t)/ppriv_b(t)] / [R_b(2026)/ppriv_b(2026)]
# (header); REAL_REF holds R_b(2026)/(anchor ppriv_b(2026)), AI's real cost per task in 2026.
const AK_PATH = get(ENV, "AK_PATH", "")
AK_PATH in ("", "real_flat", "eff_neutral") || error("AK_PATH must be unset, real_flat or eff_neutral, not $AK_PATH")
const REAL_FLAT = AK_PATH == "real_flat"
REAL_FLAT && !TASKS && error("AK_PATH=real_flat needs TASKS=1")
const REAL_ADJ = Dict{Tuple{String,String,String,Int},Float64}()
const REAL_REF = Dict{Tuple{String,String,String},Float64}()
const BASE_STATES = Ref{Any}(nothing)   # the baseline's states, for the real_flat check
# AK_PATH=eff_neutral (header): the at_ak multiplier by (labour, sector, region, year)
const EFF_NEUTRAL = AK_PATH == "eff_neutral"
EFF_NEUTRAL && !TASKS && error("AK_PATH=eff_neutral needs TASKS=1")
EFF_NEUTRAL && get(ENV, "SPEC", "rd") == "static" && error("AK_PATH=eff_neutral needs a dynamic spec (it follows the baseline's labour efficiency)")
const EFF_ADJ = Dict{Tuple{String,String,String,Int},Float64}()
# ADOPTION=cost: the task file's gamma is the ceiling at_gmax; Γ is solved (header).
const ADOPTION = get(ENV, "ADOPTION", "data")
ADOPTION in ("data", "cost", "expand") || error("ADOPTION must be data, cost or expand, not $ADOPTION")
const COST_ADOPT = ADOPTION == "cost"
const EXPAND = ADOPTION == "expand"
# Task selection (ADOPTION=cost): AI tasks cost the mean of the tasks firms pick
# (ai_tasks.jl header, "Task selection"). On by default with ADOPTION=cost;
# AI_SELECTION=0 gives the model without selection (every AI task at the
# median cost), exactly. The calibration
# ratio RHOC (0.73 without it) then solves RHOC S(F(RHOC)) = 0.73.
const _SEL_ENV = get(ENV, "AI_SELECTION", "")
_SEL_ENV in ("", "0", "1") || error("AI_SELECTION must be 0 or 1, not $_SEL_ENV")
_SEL_ENV == "1" && !COST_ADOPT && error("AI_SELECTION=1 needs ADOPTION=cost")
const AI_SELECTION = COST_ADOPT && _SEL_ENV != "0"
COST_ADOPT && !TASKS && error("ADOPTION=cost needs TASKS=1")
EXPAND && !TASKS && error("ADOPTION=expand needs TASKS=1")
EXPAND && get(ENV, "SPEC", "rd") == "static" && error("ADOPTION=expand needs a dynamic spec (ρref is by year from a dynamic data-mode run)")
const AI_THETA = parse(Float64, get(ENV, "AI_THETA", EXPAND ? "5" : "10"))
const RHOC = _at_rhoc_val(0.27, AI_THETA, AI_SELECTION)
(COST_ADOPT || EXPAND) && !(AI_THETA > 0 && isfinite(AI_THETA)) && error("AI_THETA must be positive")
const THETA_TAG = isinteger(AI_THETA) ? string(Int(AI_THETA)) : string(AI_THETA)
# ADOPTION=expand sensitivities (header).
# RHO_REF_YEAR (unset = ρref by year): each cell's ρref from that year on is
# its value in RHO_REF_YEAR (2026: held at the first shock year's ratio).
const RHO_REF_YEAR = haskey(ENV, "RHO_REF_YEAR") ? parse(Int, ENV["RHO_REF_YEAR"]) : 0
# EXPAND_IOTA_MAX (unset = 1): non-cost ceiling ιmax on the share of exposed
# tasks, Γ = ιmax Γtech / (1 + κ' (ρ/ρref)^θ), κ' = ιmax/ι - 1, set through
# the levers at_gmax = ιmax Γtech and at_iota = ι/ιmax (the module unchanged).
const IOTA_MAX = parse(Float64, get(ENV, "EXPAND_IOTA_MAX", "1"))
const IOTA_MAX_SET = IOTA_MAX != 1
!EXPAND && (haskey(ENV, "RHO_REF_YEAR") || haskey(ENV, "EXPAND_IOTA_MAX")) && error("RHO_REF_YEAR and EXPAND_IOTA_MAX need ADOPTION=expand")
EXPAND && haskey(ENV, "RHO_REF_YEAR") && !(FIRST_SHOCK_YEAR <= RHO_REF_YEAR <= LAST_YEAR) &&
    error("RHO_REF_YEAR must be a year from $FIRST_SHOCK_YEAR to $LAST_YEAR, not $RHO_REF_YEAR")
EXPAND && !(0 < IOTA_MAX <= 1) && error("EXPAND_IOTA_MAX must be in (0, 1], not $IOTA_MAX")
const GAMMA_KEY = COST_ADOPT || EXPAND ? "at_gmax" : "at_gamma"   # the lever the task file's gamma sets
# LOCK_IN (header): firm lock-in, λ = the yearly share of the gap to a lower cost-best share closed.
const LOCK_IN = parse(Float64, get(ENV, "LOCK_IN", "1"))
const LOCKED = LOCK_IN != 1
LOCKED && !(COST_ADOPT || EXPAND) && error("LOCK_IN needs ADOPTION=cost or expand (with the data path the task share is set, not chosen)")
LOCKED && !(0 <= LOCK_IN < 1) && error("LOCK_IN must be in [0, 1), not $LOCK_IN (1 = off: leave it unset)")
LOCKED && get(ENV, "SPEC", "rd") == "static" && error("LOCK_IN needs a dynamic spec (it follows last year's task share)")
const HAS_PRICE_PATH = haskey(ENV, "AI_PRICE_PATH") && !isempty(ENV["AI_PRICE_PATH"])
# AI_PRICE_MODE (with AI_PRICE_PATH; AiTasks price_mode): capital (default) = the
# index is more capital used up per AI task (upper bound); markup_home = a
# wedge on the capital part of the AI task price whose revenue is the user
# region's own income; markup_abroad = the same wedge, the AI home regions in
# MARKUP_TO_FILE (csv: region,share; shares sum to 1) keep it on their own
# purchases and receive every other region's by share. Tags "_mkh", "_mka<file name>".
const AI_PRICE_MODE = get(ENV, "AI_PRICE_MODE", "capital")
AI_PRICE_MODE in ("capital", "markup_home", "markup_abroad") || error("AI_PRICE_MODE must be capital, markup_home or markup_abroad, not $AI_PRICE_MODE")
AI_PRICE_MODE != "capital" && !HAS_PRICE_PATH && error("AI_PRICE_MODE=$AI_PRICE_MODE needs AI_PRICE_PATH (the markup is the price index)")
# A markup below 1 would be a subsidy paid by the markup's owners: a falling AI
# cost belongs in the capital mode or A_K, not in the markup.
AI_PRICE_MODE != "capital" && any(<(1 - 1e-12), values(PRICE_INDEX)) &&
    error("AI_PRICE_MODE=$AI_PRICE_MODE needs every price_index >= 1 (the markup); $PRICE_PATH_FILE goes down to $(minimum(values(PRICE_INDEX)))")
const MARKUP_TO_FILE = get(ENV, "MARKUP_TO_FILE", "")
(AI_PRICE_MODE == "markup_abroad") == isempty(MARKUP_TO_FILE) && error("MARKUP_TO_FILE is needed with AI_PRICE_MODE=markup_abroad and only then")
function read_markup_to(path)
    out = Dict{String,Float64}()
    header = true
    for ln in eachline(path)
        (isempty(strip(ln)) || startswith(strip(ln), "#")) && continue
        f = strip.(split(ln, ","))
        length(f) == 2 || error("$path: need two columns (region,share), got: $ln")
        header && (header = false; f == ["region", "share"] || error("$path: first line must be region,share, not $ln"); continue)
        haskey(out, f[1]) && error("$path: region $(f[1]) twice")
        v = tryparse(Float64, f[2]); v === nothing && error("$path: share $(f[2]) for $(f[1]) is not a number")
        out[f[1]] = v
    end
    isempty(out) && error("$path: no shares")
    t = sum(values(out))
    abs(t - 1) <= 1e-6 || error("$path: shares sum to $t, not 1")
    # Rounded shares (0.3333333 x 3) are scaled to sum to exactly 1.
    return Dict(r => v / t for (r, v) in out)
end
const MARKUP_TO = isempty(MARKUP_TO_FILE) ? Dict{String,Float64}() : read_markup_to(MARKUP_TO_FILE)
# AI import channel (AiTasks header, "AI import channel").
# AI_IMPORT_SHARES (csv: region,home,<supplier>,...; one row per buyer region,
# shares of its AI spending summing to 1) turns it on: buyers are the rows,
# suppliers the other columns; a buyer's import share m = 1 - home and its
# supplier shares are those of imports, at the calibration point (the
# anchor-year baseline). A row with home 1 is home-only (nest off).
# AI_IMPORT_LEVERS (optional csv: year,region,supplier,lever,value): a step
# path, each row sets the lever from its year on (until a later row for the
# same lever and cell); levers imark, iwedge, iblock (region and supplier),
# ion, hmark, hprem, hfill, ifill (region; supplier blank), ieff (supplier;
# region blank). hfill / ifill 1: a home-only cut / a block moves the lost
# weight to home AI / the other suppliers (no CES variety loss; default 0).
# Every scenario in the run gets the same levers. AI_IMPORT_HOLD (optional
# csv: region,from,to): capacity hold years. AI_IMPORT_HOST (default ict),
# AI_SIGMA_H (default 2), AI_SIGMA_S (default 5). Not with AI_PRICE_PATH
# (one markup instrument: a price path goes through hmark and imark),
# PHASE_IN or a static spec. Tag "_imp<shares>[_lv<levers>][_hold<file>]_sh<σh>_ss<σs>".
const IMPORT_SHARES_FILE = get(ENV, "AI_IMPORT_SHARES", "")
const IMPORT_ON = !isempty(IMPORT_SHARES_FILE)
const IMPORT_LEVERS_FILE = get(ENV, "AI_IMPORT_LEVERS", "")
const IMPORT_HOLD_FILE = get(ENV, "AI_IMPORT_HOLD", "")
const IMPORT_HOST = get(ENV, "AI_IMPORT_HOST", "ict")
const SIGMA_H = parse(Float64, get(ENV, "AI_SIGMA_H", "2"))
const SIGMA_S = parse(Float64, get(ENV, "AI_SIGMA_S", "5"))
if !IMPORT_ON
    any(k -> haskey(ENV, k), ("AI_IMPORT_LEVERS", "AI_IMPORT_HOLD", "AI_IMPORT_HOST", "AI_SIGMA_H", "AI_SIGMA_S")) &&
        error("AI_IMPORT_LEVERS, AI_IMPORT_HOLD, AI_IMPORT_HOST, AI_SIGMA_H and AI_SIGMA_S need AI_IMPORT_SHARES")
else
    TASKS || error("AI_IMPORT_SHARES needs TASKS=1")
    HAS_PRICE_PATH && error("AI_IMPORT_SHARES cannot be combined with AI_PRICE_PATH (one markup instrument: put the price path in AI_IMPORT_LEVERS as hmark and imark)")
    PHASE_IN > 0 && error("AI_IMPORT_SHARES with PHASE_IN is not supported")
    get(ENV, "SPEC", "rd") == "static" && error("AI_IMPORT_SHARES needs a dynamic spec (calibrated on the anchor-year baseline)")
    get(ENV, "AK_PATH", "") == "real_flat" && error("AI_IMPORT_SHARES with AK_PATH=real_flat is not supported (it would flatten the home cost only)")
end
function read_csv_rows(path, need)
    isfile(path) || error("no file $path")
    lines = filter(l -> !isempty(strip(l)) && !startswith(strip(l), "#"), readlines(path))
    hdr = String.(strip.(split(lines[1], ",")))
    all(in(hdr), need) || error("$path needs columns ", join(need, ","), "; has ", join(hdr, ","))
    fields = [String.(strip.(split(l, ","; keepempty=true))) for l in lines[2:end]]
    any(f -> length(f) != length(hdr), fields) && error("$path: a row has the wrong number of fields")
    rows = [Dict(zip(hdr, f)) for f in fields]
    return hdr, rows
end
const IMPORT_SHARES = Dict{String,Tuple{Float64,Dict{String,Float64}}}()   # buyer => (m, supplier shares of imports)
const IMPORT_SUPPLIERS = String[]
if IMPORT_ON
    let (hdr, rows) = read_csv_rows(IMPORT_SHARES_FILE, ["region", "home"])
        append!(IMPORT_SUPPLIERS, [h for h in hdr if !(h in ("region", "home"))])
        isempty(IMPORT_SUPPLIERS) && error("$IMPORT_SHARES_FILE has no supplier columns")
        for r in rows
            haskey(IMPORT_SHARES, r["region"]) && error("$IMPORT_SHARES_FILE: region $(r["region"]) twice")
            r["region"] in IMPORT_SUPPLIERS && parse(Float64, r[r["region"]]) != 0 &&
                error("$IMPORT_SHARES_FILE: $(r["region"]) buys from itself; put its own AI in home")
            v = Dict(k => parse(Float64, r[k]) for k in ["home"; IMPORT_SUPPLIERS])
            all(x -> 0 <= x <= 1, values(v)) || error("$IMPORT_SHARES_FILE: $(r["region"]) has a share outside [0, 1]")
            abs(sum(values(v)) - 1) <= 1e-6 || error("$IMPORT_SHARES_FILE: $(r["region"])'s shares sum to $(sum(values(v))), not 1")
            mI = 1 - v["home"]
            IMPORT_SHARES[r["region"]] = (mI, Dict(j => mI > 0 ? v[j] / mI : 0.0 for j in IMPORT_SUPPLIERS))
        end
    end
end
# Lever steps: (lever, region, supplier) => sorted (year, value).
const IMPORT_LEVERS = Dict{Tuple{String,String,String},Vector{Tuple{Int,Float64}}}()
const IMPORT_LEVER_KIND = Dict("imark" => :rs, "iwedge" => :rs, "iblock" => :rs, "ion" => :reg, "hfill" => :reg, "ifill" => :reg, "hmark" => :reg, "hprem" => :reg, "ieff" => :sup)
if !isempty(IMPORT_LEVERS_FILE)
    let (_, rows) = read_csv_rows(IMPORT_LEVERS_FILE, ["year", "region", "supplier", "lever", "value"])
        for r in rows
            k = get(IMPORT_LEVER_KIND, r["lever"], nothing)
            k === nothing && error("$IMPORT_LEVERS_FILE: unknown lever $(r["lever"]) (", join(sort(collect(keys(IMPORT_LEVER_KIND))), ", "), ")")
            reg, sup = r["region"], r["supplier"]
            (k == :sup) == isempty(reg) || error("$IMPORT_LEVERS_FILE: lever $(r["lever"]) needs region $(k == :sup ? "blank" : "set")")
            (k == :reg) == isempty(sup) || error("$IMPORT_LEVERS_FILE: lever $(r["lever"]) needs supplier $(k == :reg ? "blank" : "set")")
            isempty(reg) || haskey(IMPORT_SHARES, reg) || error("$IMPORT_LEVERS_FILE: region $reg is not a buyer in $IMPORT_SHARES_FILE")
            isempty(sup) || sup in IMPORT_SUPPLIERS || error("$IMPORT_LEVERS_FILE: supplier $sup is not a column of $IMPORT_SHARES_FILE")
            y = parse(Int, r["year"])
            y >= FIRST_SHOCK_YEAR || error("$IMPORT_LEVERS_FILE: lever rows start in $FIRST_SHOCK_YEAR or later (the calibration point is the $ANCHOR_YEAR baseline), not $y")
            v = get!(IMPORT_LEVERS, ("at_" * r["lever"], reg, sup), Tuple{Int,Float64}[])
            any(x -> x[1] == y, v) && error("$IMPORT_LEVERS_FILE: $(r["lever"]) $reg $sup $y twice")
            push!(v, (y, parse(Float64, r["value"])))
            sort!(v)
        end
    end
end
const IMPORT_HOLD = Dict{String,Tuple{Int,Int}}()
if !isempty(IMPORT_HOLD_FILE)
    for r in read_csv_rows(IMPORT_HOLD_FILE, ["region", "from", "to"])[2]
        haskey(IMPORT_HOLD, r["region"]) && error("$IMPORT_HOLD_FILE: region $(r["region"]) twice")
        IMPORT_HOLD[r["region"]] = (parse(Int, r["from"]), parse(Int, r["to"]))
        # The no-shock check runs the policy phase to FIRST_SHOCK_YEAR with no AI in use.
        IMPORT_HOLD[r["region"]][1] > FIRST_SHOCK_YEAR || error("$IMPORT_HOLD_FILE: a hold must start after $FIRST_SHOCK_YEAR (AI in use the year before), not $(r["from"])")
    end
end
# The channel's intended levers in `year` (every buyer, supplier and cell of the channel).
function import_levers(year)
    out = Dict{Tuple{String,Vararg{String}},Float64}()
    for (r, (mI, s)) in IMPORT_SHARES
        out[("at_ishare", r)] = mI
        out[("at_ion", r)] = mI > 0 ? 1.0 : 0.0
        out[("at_hmark", r)] = 1.0; out[("at_hprem", r)] = 1.0
        out[("at_hfill", r)] = 0.0; out[("at_ifill", r)] = 0.0
        for j in IMPORT_SUPPLIERS
            out[("at_sshare", r, j)] = s[j]
            out[("at_imark", r, j)] = 1.0; out[("at_iwedge", r, j)] = 0.0; out[("at_iblock", r, j)] = 1.0
        end
    end
    foreach(j -> out[("at_ieff", j)] = 1.0, IMPORT_SUPPLIERS)
    for ((k, r, j), steps) in IMPORT_LEVERS
        i = findlast(x -> x[1] <= year, steps)
        i === nothing && continue
        out[Tuple(filter(!isempty, [k, r, j]))] = steps[i][2]
    end
    return out
end
const AUG_SCALE = get(ENV, "AUG_SCALE", "0") == "1"
AUG_SCALE && !(COST_ADOPT || EXPAND) && error("AUG_SCALE needs ADOPTION=cost or expand (with the data path the share and the boost both follow the data)")
AUG_SCALE && get(ENV, "SPEC", "rd") == "static" && error("AUG_SCALE needs a dynamic spec (it follows last year's task share)")
AUG_SCALE && PHASE_IN > 0 && error("AUG_SCALE with PHASE_IN is not supported (the scenario's own levers before $FIRST_SHOCK_YEAR would be scaled while the AI baseline's are not)")
# AUG_ENDOGENOUS=1 (header): A_L solved from adoption; the task file's A_L is the lever at_almax.
get(ENV, "AUG_ENDOGENOUS", "0") in ("0", "1") || error("AUG_ENDOGENOUS must be 0 or 1, not $(ENV["AUG_ENDOGENOUS"])")
const AUG_ENDOGENOUS = get(ENV, "AUG_ENDOGENOUS", "0") == "1"
AUG_ENDOGENOUS && !(COST_ADOPT || EXPAND) && error("AUG_ENDOGENOUS=1 needs ADOPTION=cost or expand")
AUG_ENDOGENOUS && AUG_SCALE && error("AUG_ENDOGENOUS=1 with AUG_SCALE=1: two rules for the same boost; set one")
const AL_KEY = AUG_ENDOGENOUS ? "at_almax" : "at_al"
# AUG_SCALE: last year's solved state in the run being solved (nothing = first year).
const PREV_STATE = Ref{Any}(nothing)
function aug_share(c)
    d = PREV_STATE[]; d === nothing && return 1.0
    ref = num(d["at_gmax"][c...]) * (EXPAND ? num(d["at_iota"][c...]) : 1.0)   # the data share under both rules
    ref > 0 || return 1.0
    return min(1.0, max(0.0, num(d["at_gamma"][c...]) / ref))
end
# ADOPTION=expand: intensity ι by scenario, as used when the shock file is built
# (the cut-off sensitivities and the rising ceiling are built on central's
# settings).
const IOTA = Dict("central" => 0.45, "productivity_only" => 0.45, "substitution_only" => 0.45, "slow_narrow" => 0.07,
    "fast_broad" => 1.0, "uneven" => 0.45, "internet_pace" => 0.45, "central_survey_uk_us" => 0.45,
    "central_survey_uk_eu" => 0.45, "aug0.2_central" => 0.45, "aug0.3_central" => 0.45, "sub0.4_central" => 0.45,
    "sub0.6_central" => 0.45, "central_rising_ceiling" => 0.45)
iota(key) = haskey(IOTA, key) ? IOTA[key] : error("ADOPTION=expand: no intensity for scenario $key (add it to IOTA)")
# The intensity lever at_iota: ι, or ι/ιmax with EXPAND_IOTA_MAX (then at_gmax = ιmax Γtech).
iota_lever(key) = iota(key) / IOTA_MAX
# The year whose ρref applies in `year` (RHO_REF_YEAR holds it from that year on).
rho_year(year) = RHO_REF_YEAR > 0 && year > RHO_REF_YEAR ? RHO_REF_YEAR : year
# ρref by (labour, sector, region, year) and the data run's Γ there (RHO_REF file).
const RHO_REF = Dict{NTuple{4,Any},Float64}()
const GAMMA_DATA = Dict{NTuple{4,Any},Float64}()
const RHO_META = Dict{String,String}()
ai_raw(d, o, a, r) = num(d["at_pk"][o, a, r]) * num(d["at_ak"][o, a, r])   # AI task cost at A_K = 1, electricity included
ai_real(d, o, a, r) = ai_raw(d, o, a, r) / num(d["ppriv"][r])
function set_real_flat!(states)
    BASE_STATES[] = states
    b0 = states[FIRST_SHOCK_YEAR]
    for c in keys(ANCHOR)
        r0 = ai_real(b0, c...)
        (r0 > 0 && isfinite(r0)) || error("real_flat: no AI cost at $c in the $FIRST_SHOCK_YEAR baseline")
        REAL_REF[c] = r0 / ANCHOR[c]
        for y in FIRST_SHOCK_YEAR:LAST_YEAR
            REAL_ADJ[(c..., y)] = ai_real(states[y], c...) / r0
        end
    end
end
# AK_PATH=eff_neutral: the at_ak multiplier from the (no-AI) baseline's afe, anchor year = 1.
function set_eff_neutral!(states)
    for c in keys(ANCHOR), y in AI_START:LAST_YEAR
        EFF_ADJ[(c..., y)] = ai_eff_neutral_adj(states, ANCHOR_YEAR, y, c...)
    end
end
function intended_levers(key, year; count=false)
    out = Dict{Tuple{String,String,String},Tuple{Float64,Float64,Float64}}()
    # Before AI_START the levers stay as in the no-AI data (A_K 1). The AI
    # baseline (PHASE_IN) keeps AI's cost at the anchor: the cost path is a
    # scenario setting, so every cost path shares one baseline.
    # (AK_PATH=eff_neutral: the multiplier applies to the AI baseline too)
    ak(c) = year >= AI_START || spec_name == "static" ?
        ANCHOR[c] * (key == BASE_KEY ? 1.0 : cost_path(year)) * (REAL_FLAT ? REAL_ADJ[(c..., year)] : 1.0) * (EFF_NEUTRAL ? EFF_ADJ[(c..., year)] : 1.0) : 1.0
    for c in keys(ANCHOR)
        out[c] = (0.0, 1.0, ak(c))
    end
    (PHASE_IN > 0 || ALLOW_NO_AI) && key == NO_AI && return out
    # The AI baseline: PHASE_SOURCE's levers to the year before FIRST_SHOCK_YEAR, then held there.
    src, ysrc = key == BASE_KEY ? (PHASE_SOURCE, min(year, FIRST_SHOCK_YEAR - 1)) : (key, year)
    key == BASE_KEY && year < AI_START && return out
    # ADOPTION=expand: the lever is the technical ceiling Γtech = gamma / ι
    # (times ιmax with EXPAND_IOTA_MAX).
    gdiv = EXPAND ? iota_lever(key) : 1.0
    for (lab, s, r, g, al) in get(get(LEVERS, src, Dict()), ysrc, ())
        c = (lab, s, r)
        haskey(out, c) || (count && (NO_NEST[] += 1); continue)   # no task nest there (the activity buys no capital or no such labour)
        AUG_SCALE && key != BASE_KEY && (al = 1 + (al - 1) * aug_share(c))
        out[c] = (g / gdiv, al, ak(c))
    end
    return out
end
# ADOPTION=expand: ι and ρref by cell (ι = 1, ρref = 1 before the first shock
# year, when Γtech = 0; ρref 1 where the data run has no ratio, which the
# check before solving allows only where Γtech = 0). With RHO_REF_YEAR the
# ρref of that year from then on; with EXPAND_IOTA_MAX the lever is ι/ιmax.
expand_levers(key, year, c) = year >= FIRST_SHOCK_YEAR ? (iota_lever(key), get(RHO_REF, (c..., rho_year(year)), 1.0)) : (1.0, 1.0)
function ai_shock!(m, key, year)
    if TASKS
        isempty(ANCHOR) && error("AI cost anchor not set")
        NO_NEST[] = 0
        for ((o, a, r), (g, al, ak)) in intended_levers(key, year; count=true)
            m.data[GAMMA_KEY][o, a, r] = g; m.data[AL_KEY][o, a, r] = al; m.data["at_ak"][o, a, r] = ak
            EXPAND && ((m.data["at_iota"][o, a, r], m.data["at_rref"][o, a, r]) = expand_levers(key, year, (o, a, r)))
            # LOCK_IN: the AI baseline's levers (PHASE_IN, and the check run without
            # shocks) keep the plain rule; the module sets the weight for scenarios.
            LOCKED && key == BASE_KEY && (m.data["at_lockw"][o, a, r] = 0.0)
            # AI_PRICE_PATH: capital per AI task follows the index (1 for the AI baseline and before 2026).
            HAS_PRICE_PATH && (m.data["at_kmark"][o, a, r] = key == BASE_KEY ? 1.0 : price_index(year))
        end
        IMPORT_ON && for (k, v) in import_levers(year)
            m.data[k[1]][k[2:end]...] = v
        end
        return
    end
    for (lab, s, r, f) in get(get(FACTORS, key, Dict()), year, ())
        m.data["afe"][lab, s, r] *= f
    end
end
function log_shock!(key, year, d, dbase)
    TASKS && return log_tasks!(key, year, d)
    worst = 0.0
    for (lab, s, r, f) in get(get(FACTORS, key, Dict()), year, ())
        a0 = num(dbase["afe"][lab, s, r]); a0 > 0 || continue
        worst = max(worst, abs(num(d["afe"][lab, s, r]) / a0 - f))
    end
    for r in regs
        wb = [(num(cal["pfe"][lab, s, r]) * num(cal["qfe"][lab, s, r]), f) for (lab, s, rr, f) in get(get(FACTORS, key, Dict()), year, ()) if rr == r]
        w = sum(first.(wb); init=0.0)
        push!(SHOCK_LOG, (; scen=key, year, region=r, mean_factor=w > 0 ? sum(x[1] * x[2] for x in wb) / w : 1.0, worst_gap=worst))
    end
    worst < 1e-9 || error("$key $year: afe off its intended factor by $worst")
end
# Task-module log: the solved levers against the intended ones, and per region
# the wage-bill weighted mean task share and AI's solved cost saving per task
# (1 - pk A_L / w; 27% in 2026 by the anchor, then moving with prices).
function log_tasks!(key, year, d)
    worst = 0.0
    want = intended_levers(key, year)
    for ((o, a, r), (g, al, ak)) in want
        for (k, v) in ((GAMMA_KEY, g), (AL_KEY, al), ("at_ak", ak))
            worst = max(worst, abs(num(d[k][o, a, r]) - v))
        end
        HAS_PRICE_PATH && (worst = max(worst, abs(num(d["at_kmark"][o, a, r]) - (key == BASE_KEY ? 1.0 : price_index(year)))))
        if EXPAND
            ι, ρr = expand_levers(key, year, (o, a, r))
            worst = max(worst, abs(num(d["at_iota"][o, a, r]) - ι), abs(num(d["at_rref"][o, a, r]) - ρr))
        end
    end
    # ADOPTION=expand: the solved Γ against the data-mode run ρref came from
    # (its Γ, in every cell with a ρref row): about 0 for that scenario at the
    # same cost path (central, AK_GROWTH=0), the expansion otherwise.
    IMPORT_ON && for (k, v) in import_levers(year)
        worst = max(worst, abs(num(d[k[1]][k[2:end]...]) - v))
    end
    gap_data = 0.0
    if EXPAND && year >= FIRST_SHOCK_YEAR
        for c in keys(want)
            haskey(GAMMA_DATA, (c..., year)) && (gap_data = max(gap_data, abs(num(d["at_gamma"][c...]) - GAMMA_DATA[(c..., year)])))
        end
    end
    # real_flat: AI's cost per task over ppriv at the BASELINE's prices and the
    # solved A_K, against its 2026 level (the target: 1 in every cell).
    flat_gap = 0.0
    shocked = year >= FIRST_SHOCK_YEAR   # real_flat only (refused with PHASE_IN)
    if REAL_FLAT && shocked
        bt = BASE_STATES[][year]
        for c in keys(want)
            flat_gap = max(flat_gap, abs(ai_raw(bt, c...) / num(d["at_ak"][c...]) / num(bt["ppriv"][c[3]]) / REAL_REF[c] * cost_path(year) - 1))  # the cost path on top
        end
    end
    flags = ai_cost_flags(mc, d)
    lk = LOCKED ? ai_lockin_status(at, mc, d) : nothing
    crat = LOCKED ? ai_cost_ratio(mc, d) : nothing
    for r in regs
        wsum = 0.0; gs = 0.0; ss = 0.0; rs = 0.0; gsol = 0.0; gratio = 0.0; gdat = 0.0
        kept = 0.0; nbind = 0; nai = 0; prem = 0.0; nabove = 0
        for ((o, a, rr), (g, al, ak)) in want
            rr == r || continue
            w = num(cal["pfe"][o, a, r]) * num(cal["qfe"][o, a, r]); w > 0 || continue
            human = num(d["peb"][o, a, r]) * num(d["tfe"][o, a, r]) / num(d["at_al"][o, a, r])
            # Saving per AI task: the median task's, or with selection the mean over the tasks AI does.
            wsum += w; gs += w * g; ss += w * (1 - _at_selfac(at, d, o, a, r; p=1.0) * num(d["at_pk"][o, a, r]) / human)
            REAL_FLAT && shocked && (rs += w * num(d["at_pk"][o, a, r]) / num(d["ppriv"][r]) / REAL_REF[(o, a, r)])
            if LOCKED   # tasks AI keeps only because of lock-in, and cells where it binds (weight on, Γ* below G)
                st = lk[(o, a, r)]
                kept += w * st.kept
                # AI's cost above a person's, on the tasks kept by lock-in. With selection the
                # kept tasks are those between the cost-best share F(ρ) and the share kept q:
                # mean cost ρ (q S1(q) - F S1(F)) / (q - F).
                if AI_SELECTION && st.kept > 1e-12
                    ρ = crat[(o, a, r)]; Fρ = 1 / (1 + ρ^AI_THETA); q = _at_selq(at, d, o, a, r)
                    prem += w * st.kept * (q > Fρ + 1e-12 ? ρ * (q * _at_sel(q, AI_THETA) - Fρ * _at_sel(Fρ, AI_THETA)) / (q - Fρ) - 1 : ρ - 1)
                else
                    prem += w * st.kept * (crat[(o, a, r)] - 1)
                end
                st.gamma > 1e-12 && (nai += 1)   # AI cells (Γ about 1e-20 is solver noise)
                # lock-in may hold Γ above this year's ceiling if the ceiling falls: count, do not hide
                st.gamma > (EXPAND ? g : g * (1 + RHOC^AI_THETA)) + 1e-9 && (nabove += 1)
                st.weight > 0 && st.gamma_star < st.gprev && (nbind += 1)
            end
            if COST_ADOPT || EXPAND   # the solved Γ against its ceiling (cost: the data path; expand: Γtech)
                gamma = num(d["at_gamma"][o, a, r]); gsol += w * gamma
                # LOCK_IN: the bound is on the cost-best share Γ* (Γ itself may stay at last year's share).
                g > 0 && (gratio = max(gratio, (LOCKED ? lk[(o, a, r)].gamma_star : gamma) / g))
                EXPAND && (gdat += w * g * expand_levers(key, year, (o, a, r))[1])   # the data path ι Γtech (ιmax Γtech × ι/ιmax)
            end
        end
        row = (; scen=key == BASE_KEY ? "baseline" : key, year, region=r, mean_factor=wsum > 0 ? gs / wsum : 0.0, worst_gap=worst,
            saving=wsum > 0 ? ss / wsum : NaN)
        # real_flat adds: the solved real AI cost index (AI cost per task over the
        # scenario's ppriv, 2026 baseline = 1; wage-bill weighted), the worst
        # baseline-anchored gap above, and the region's ai_cost_flags count
        # (index NaN before 2026, when A_K is not yet anchored).
        REAL_FLAT && (row = (; row..., real_cost=wsum > 0 && shocked ? rs / wsum : NaN, flat_gap,
            n_flags=count(f -> f.region == r, flags)))
        # cost adoption adds: the wage-bill weighted solved Γ (mean_factor is
        # the ceiling, the data path) and the region's largest Γ / Γmax.
        (COST_ADOPT || EXPAND) && (row = (; row..., gamma_solved=wsum > 0 ? gsol / wsum : 0.0, gamma_ratio_max=gratio))
        # expand adds the wage-bill weighted data path ι Γtech and the largest
        # |Γ - Γ of the data run ρref came from| (all regions).
        EXPAND && (row = (; row..., gamma_data=wsum > 0 ? gdat / wsum : 0.0, gap_data))
        # AI_PRICE_PATH adds the year's index; LOCK_IN the share of tasks kept by
        # lock-in (wage-bill weighted Γ - Γ*) and the share of AI cells where it binds.
        HAS_PRICE_PATH && (row = (; row..., price_index=key == BASE_KEY ? 1.0 : price_index(year)))
        LOCKED && (row = (; row..., lock_kept=wsum > 0 ? kept / wsum : 0.0, lock_binding_share=nai > 0 ? nbind / nai : 0.0,
            lock_cost_premium=kept > 1e-12 ? prem / kept : NaN))
        # Γ / Γmax is bounded by 1 / F(0.73) = 1 + 0.73^θ by construction.
        COST_ADOPT && gratio > 1 + RHOC^AI_THETA + 1e-9 && error("$key $year $r: solved Γ / Γmax $gratio above its bound $(1 + RHOC^AI_THETA)")
        # expand: Γ / Γtech is below 1 by construction (relative tolerance for solver noise).
        EXPAND && gratio > 1 + 1e-7 && error("$key $year $r: solved Γ / Γtech $gratio above 1")
        # LOCK_IN: gratio is the cost-best share Γ* over the ceiling (the bound above
        # holds for it by construction); the solved Γ is checked here: below 1 everywhere,
        # and cells held above this year's ceiling by lock-in (a falling ceiling) are noted.
        if LOCKED
            gmaxsol = maximum((lk[c].gamma for c in keys(lk) if c[3] == r); init=0.0)
            gmaxsol < 1 || error("$key $year $r: solved Γ $gmaxsol not below 1 under lock-in")
            nabove > 0 && note("$key $year $r: lock-in holds Γ above this year's ceiling in $nabove cells (the ceiling fell)")
        end
        push!(SHOCK_LOG, row)
    end
    EXPAND && year >= FIRST_SHOCK_YEAR && note("$key $year expand: largest |Γ - Γ of the data run ", get(RHO_META, "scenario", "?"), "| = ", gap_data,
        key == get(RHO_META, "scenario", "") && AK_GROWTH == 0 && !REAL_FLAT && RHO_REF_YEAR == 0 ? " (same scenario and cost path: should be about 0)" :
        RHO_REF_YEAR > 0 && year > RHO_REF_YEAR ? " (ρref held at $RHO_REF_YEAR: not expected to be 0)" : "")
    NO_NEST[] > 0 && (note("$key $year: ", NO_NEST[], " grouped task rows skipped (no task nest in the cell)"); NO_NEST[] = 0)
    isempty(flags) || note("$key $year: ", length(flags), " task cells where AI at the median task costs more than a person (ai_cost_flags",
        AI_SELECTION ? "; expected with task selection, which takes only the cheaper tasks)" : ")")
    worst < 1e-9 || error("$key $year: AI task levers off their intended values by $worst")
    if REAL_FLAT && shocked
        sv = [x.saving for x in SHOCK_LOG if x.scen == key && x.year == year]
        note("$key $year real_flat: solved saving by region ", round(minimum(sv), digits=4), " to ", round(maximum(sv), digits=4),
            "; AI cost / ppriv off its 2026 baseline level by at most ", flat_gap)
        flat_gap < 1e-6 || error("$key $year: real_flat AI cost off its 2026 level by $flat_gap (baseline prices)")
    end
end

spec_name = get(ENV, "SPEC", "rd")
const PARTICIPATION = parse(Float64, get(ENV, "PARTICIPATION", "0"))
const HYSTERESIS = parse(Float64, get(ENV, "HYSTERESIS", "0"))
const HYST_DECAY = parse(Float64, get(ENV, "HYSTERESIS_DECAY", "0"))
HYST_DECAY > 0 && HYSTERESIS == 0 && error("HYSTERESIS_DECAY needs HYSTERESIS above 0")
get(ENV, "HYSTERESIS_REJOIN", "0") in ("0", "1") || error("HYSTERESIS_REJOIN must be 0 or 1")
const HYST_REJOIN = get(ENV, "HYSTERESIS_REJOIN", "0") == "1"
HYST_REJOIN && HYSTERESIS == 0 && error("HYSTERESIS_REJOIN needs HYSTERESIS above 0")
const WAGE_CURVE = parse(Float64, get(ENV, "WAGE_CURVE", "0"))
WAGE_CURVE >= 0 || error("WAGE_CURVE (beta) must not be negative")
get(ENV, "WAGE_CURVE_OCC", "0") in ("0", "1") || error("WAGE_CURVE_OCC must be 0 or 1")
const WAGE_CURVE_OCC = get(ENV, "WAGE_CURVE_OCC", "0") == "1"
WAGE_CURVE_OCC && WAGE_CURVE == 0 && error("WAGE_CURVE_OCC needs WAGE_CURVE above 0")
const NATURAL_RATE_CSV = get(ENV, "NATURAL_RATE", "inputs/ai-economy/natural_rate_map2.csv")
# Each region's normal unemployment rate in % (ILOSTAT, labour-force weighted;
# built outside the model), read only when the wage curve is on: column
# NATURAL_RATE_COL, the 2015-19 average by default (central, assumed choice),
# unemployment_rate_pct_2022 as the sensitivity.
const NATURAL_RATE_COL = get(ENV, "NATURAL_RATE_COL", "unemployment_rate_pct_2015_19")
function read_natural_rate(path)
    lines = readlines(path)
    hdr = split(lines[1], ",")
    ir, iu = findfirst(==("region"), hdr), findfirst(==(NATURAL_RATE_COL), hdr)
    (ir === nothing || iu === nothing) && error("$path needs columns region and $NATURAL_RATE_COL")
    Dict(String(split(l, ",")[ir]) => parse(Float64, split(l, ",")[iu]) for l in lines[2:end] if !isempty(strip(l)))
end
const NATURAL_RATE = WAGE_CURVE > 0 ? read_natural_rate(NATURAL_RATE_CSV) : Dict{String,Float64}()
# Skill loss (header; sticky_wages.jl): SKILL_RETURN (r, default 1 = off) and SKILL_DECAY (d, default 0 = off).
const SKILL_RETURN = parse(Float64, get(ENV, "SKILL_RETURN", "1"))
const SKILL_DECAY = parse(Float64, get(ENV, "SKILL_DECAY", "0"))
# SKILL_RECOVERY (z) and POOL_EXIT (x), default 0: the lasting loss fades at z a year,
# the pool of leavers shrinks at x a year; need SKILL_DECAY.
const SKILL_RECOVERY = parse(Float64, get(ENV, "SKILL_RECOVERY", "0"))
const POOL_EXIT = parse(Float64, get(ENV, "POOL_EXIT", "0"))
const POOL_EXIT_FILE = get(ENV, "POOL_EXIT_FILE", "")
const POOL_EXIT_COL = get(ENV, "POOL_EXIT_COL", "labour_force_exit_rate_pct")
function read_pool_exit(path)
    lines = filter(l -> !isempty(strip(l)) && !startswith(l, "#"), readlines(path))
    isempty(lines) && error("$path is empty")
    h = split(lines[1], ","); io_, ix = findfirst(==("gtap_occ"), h), findfirst(==(POOL_EXIT_COL), h)
    (io_ === nothing || ix === nothing) && error("$path needs columns gtap_occ and $POOL_EXIT_COL")
    endswith(POOL_EXIT_COL, "_pct") || error("POOL_EXIT_COL must be a percentage column (name ending _pct)")
    rows = [(String(split(l, ",")[io_]), parse(Float64, split(l, ",")[ix]) / 100) for l in lines[2:end]]
    allunique(first.(rows)) || error("$path lists an occupation twice")
    d = Dict(rows)
    missing_ = setdiff(labour, keys(d))
    isempty(missing_) || error("$path has no $POOL_EXIT_COL for labour type(s) $(join(missing_, ", "))")
    all(x -> 0 <= x < 1, values(d)) || error("$path: $POOL_EXIT_COL must be a yearly percentage from 0 to below 100")
    Dict(o => d[o] for o in labour)
end
const POOL_EXIT_BY = isempty(POOL_EXIT_FILE) ? Dict{String,Float64}() : read_pool_exit(POOL_EXIT_FILE)
!isempty(POOL_EXIT_FILE) && POOL_EXIT != 0 && error("set POOL_EXIT or POOL_EXIT_FILE, not both")
const SKILL_ON = SKILL_RETURN != 1 || SKILL_DECAY != 0
SKILL_ON && !(spec_name in ("swqe", "swq")) && error("SKILL_RETURN and SKILL_DECAY act on occupational switching: SPEC=swqe or swq")
SKILL_ON && parse(Float64, get(ENV, "SWITCHING", "0.05")) == 0 && error("SKILL_RETURN and SKILL_DECAY need SWITCHING above 0")
(SKILL_RECOVERY != 0 || POOL_EXIT != 0 || !isempty(POOL_EXIT_FILE)) && SKILL_DECAY == 0 && error("SKILL_RECOVERY, POOL_EXIT and POOL_EXIT_FILE need SKILL_DECAY above 0")
(PARTICIPATION > 0 || HYSTERESIS > 0 || WAGE_CURVE > 0) && !(spec_name in ("sw", "swe", "swqe", "swq")) &&
    error("PARTICIPATION, HYSTERESIS and WAGE_CURVE need a sticky-wage spec (sw, swe, swqe or swq)")
swm(; switching=0.0) = StickyWages(; switching=switching, participation=PARTICIPATION, hysteresis=HYSTERESIS, hysteresis_decay=HYST_DECAY, hysteresis_rejoin=HYST_REJOIN,
    wage_curve=WAGE_CURVE, natural_rate=NATURAL_RATE, wage_curve_by_occupation=WAGE_CURVE_OCC,
    (switching > 0 ? (; skill_return=SKILL_RETURN, skill_decay=SKILL_DECAY, skill_recovery=SKILL_RECOVERY, pool_exit=POOL_EXIT, pool_exit_by=POOL_EXIT_BY) : (;))...)
const LM_TAG = (PARTICIPATION > 0 ? "_p$(PARTICIPATION)" : "") * (HYSTERESIS > 0 ? "_h$(HYSTERESIS)" : "") * (HYST_DECAY > 0 ? "_d$(HYST_DECAY)" : "") * (HYST_REJOIN ? "_rejoin" : "") *
    (WAGE_CURVE > 0 ? "_wc$(WAGE_CURVE)" * (WAGE_CURVE_OCC ? "_occ" : "") * (NATURAL_RATE_COL == "unemployment_rate_pct_2015_19" ? "" : "_u" * replace(NATURAL_RATE_COL, "unemployment_rate_pct_" => "")) : "") *
    (SKILL_RETURN != 1 ? "_sr$(SKILL_RETURN)" : "") * (SKILL_DECAY != 0 ? "_sd$(SKILL_DECAY)" : "") *
    (SKILL_RECOVERY != 0 ? "_sz$(SKILL_RECOVERY)" : "") * (POOL_EXIT != 0 ? "_sx$(POOL_EXIT)" : "") *
    (isempty(POOL_EXIT_FILE) ? "" : "_sxf" * first(splitext(basename(POOL_EXIT_FILE))) * (POOL_EXIT_COL == "labour_force_exit_rate_pct" ? "" : "_" * POOL_EXIT_COL))
SPECS = Dict("rd" => ModelSpec(GtapRD()), "sw" => ModelSpec(GtapRD(), swm()),
    "swe" => ModelSpec(GtapRD(), swm(), gtape), "static" => ModelSpec(),
    # GTAP-RD with GTAP-E and fixed employment (no sticky wages): the fixed-jobs
    # counterpart of swqe, so a fixed-jobs vs slow-wages comparison changes only
    # the labour market (rd alone also drops GTAP-E's energy substitution).
    "rde" => ModelSpec(GtapRD(), gtape),
    # Occupational switching (Dixon and Rimmer 2003, simplified; StickyWages
    # header): SWITCHING = yearly share choosing an occupation (5%, assumed),
    # with GTAP-E.
    "swqe" => ModelSpec(GtapRD(), swm(switching=parse(Float64, get(ENV, "SWITCHING", "0.05"))), gtape),
    # swqe without GTAP-E, for modules that also replace the intermediate nest
    # (the rare-earth block, scenarios/ai_ci_link/run_link.jl).
    "swq" => ModelSpec(GtapRD(), swm(switching=parse(Float64, get(ENV, "SWITCHING", "0.05")))))
spec = SPECS[spec_name]
if TASKS
    haskey(ENV, "ELY_SHARE") || error("TASKS=1 needs ELY_SHARE: electricity's share of an AI task's cost")
    global ELY_SHARE = parse(Float64, ENV["ELY_SHARE"])
    haskey(ENV, "AK_GROWTH") || error("TASKS=1 needs AK_GROWTH: AI's yearly cost fall on top of the 2026 anchor (0 = none)")
    global AK_GROWTH = parse(Float64, ENV["AK_GROWTH"])
    global AI_SIGMA = parse(Float64, get(ENV, "AI_SIGMA", "1.0"))
    # σ > 1 with a cost cut-off counts the response twice.
    EXPAND && AI_SIGMA != 1 && error("ADOPTION=expand needs AI_SIGMA = 1, not $AI_SIGMA: with σ > 1 cheaper AI already raises AI's cost share at a fixed Γ, ",
        "so the cost cut-off counts the same price fall twice. Run the σ sensitivity in data mode (ADOPTION unset), with its AK_GROWTH=0 counterpart")
    ELY_SHARE > 0 && !("ely" in string.(collect(mc.sets["comm"]))) && error("no ely commodity in the model")
    # AI_EXTRA_KW (a wrapper's NamedTuple of further AiTasks keywords, e.g. the AI
    # hardware channel of scenarios/ai_ci_link/run_link.jl; empty here)
    @isdefined(AI_EXTRA_KW) || (global AI_EXTRA_KW = (;))
    isempty(AI_EXTRA_KW) || note("AiTasks extra settings: ", AI_EXTRA_KW)
    IMPORT_KW = IMPORT_ON ? (; import_to=sort(collect(keys(IMPORT_SHARES))), import_from=IMPORT_SUPPLIERS, import_host=IMPORT_HOST,
                              sigma_h=SIGMA_H, sigma_s=SIGMA_S, hold=IMPORT_HOLD) : (;)
    global at = COST_ADOPT || EXPAND ?
        AiTasks(; sigma=AI_SIGMA, saving=0.27, electricity=ELY_SHARE > 0 ? "ely" : "", electricity_share=ELY_SHARE,
            adoption=Symbol(ADOPTION), theta=AI_THETA, (LOCKED ? (; lock_down=LOCK_IN, lock_from=FIRST_SHOCK_YEAR) : (;))...,
            (AI_SELECTION ? (; selection=true) : (;))..., (AUG_ENDOGENOUS ? (; aug_follows_adoption=true) : (;))...,
            capital_price=HAS_PRICE_PATH, price_mode=AI_PRICE_MODE == "capital" ? :capital : :markup, markup_to=MARKUP_TO, IMPORT_KW..., AI_EXTRA_KW...) :
        AiTasks(; sigma=AI_SIGMA, saving=0.27, electricity=ELY_SHARE > 0 ? "ely" : "", electricity_share=ELY_SHARE, capital_price=HAS_PRICE_PATH,
            price_mode=AI_PRICE_MODE == "capital" ? :capital : :markup, markup_to=MARKUP_TO, IMPORT_KW..., AI_EXTRA_KW...)
    spec = ModelSpec(spec.modules..., at)
    note("AI task module: ", describe(spec), " | electricity share ", ELY_SHARE, ", AI cost path +", AK_GROWTH, "/yr, sigma ", AI_SIGMA,
        REAL_FLAT ? ", AK_PATH=real_flat (AI cost per task flat over ppriv along the baseline)" : "",
        EFF_NEUTRAL ? ", AK_PATH=eff_neutral (at_ak times the baseline's afe growth since $ANCHOR_YEAR, inverted)" : "",
        AUG_ENDOGENOUS ? ", AUG_ENDOGENOUS=1 (A_L follows adoption; task file A_L is the lever at_almax)" : "",
        HAS_PRICE_PATH ? ", AI_PRICE_PATH=$(basename(PRICE_PATH_FILE)) (index $(round(minimum(values(PRICE_INDEX)), digits=3)) to $(round(maximum(values(PRICE_INDEX)), digits=3)))" : "",
        LOCKED ? ", LOCK_IN=$LOCK_IN (firm lock-in from $FIRST_SHOCK_YEAR)" : "",
        COST_ADOPT ? ", ADOPTION=cost (theta $AI_THETA; task file gamma is the ceiling at_gmax)" : "",
        EXPAND ? ", ADOPTION=expand (theta $AI_THETA; task file gamma / intensity is the technical ceiling at_gmax" *
            (IOTA_MAX_SET ? ", times EXPAND_IOTA_MAX $IOTA_MAX" : "") * (RHO_REF_YEAR > 0 ? "; ρref held at its $RHO_REF_YEAR value from then on" : "") * ")" : "",
        IMPORT_ON ? ", AI import channel ($(length(IMPORT_SHARES)) buyers, suppliers $(join(IMPORT_SUPPLIERS, "/")), host $IMPORT_HOST, sigma_h $SIGMA_H, sigma_s $SIGMA_S" *
            (isempty(IMPORT_LEVERS_FILE) ? "" : ", levers $(basename(IMPORT_LEVERS_FILE))") * (isempty(IMPORT_HOLD) ? "" : ", hold $(join(sort(collect(keys(IMPORT_HOLD))), "/"))") * ")" : "")
    REAL_FLAT && spec_name == "static" && error("AK_PATH=real_flat needs a dynamic spec (it follows the baseline's prices)")
    PHASE_IN > 0 && spec_name == "static" && error("PHASE_IN needs a dynamic spec")
    PHASE_IN > 0 && EXPAND && error("PHASE_IN with ADOPTION=expand is not supported: ρref would have to come from a phase-in data-mode run covering $PHASE_IN on; use ADOPTION=data or cost")
    PHASE_IN > 0 && REAL_FLAT && error("PHASE_IN with AK_PATH=real_flat is not supported (its 2026 reference would sit inside the AI baseline)")
    PHASE_IN > 0 && note("phase-in: AI from $PHASE_IN in the baseline (", PHASE_SOURCE, "'s levers, held at the $(FIRST_SHOCK_YEAR - 1) level), anchor on the no-AI baseline's $ANCHOR_YEAR state")
else
    global AK_GROWTH = 0.0
end
# EXTRA_MODULES() (a wrapper's function returning modules; unset here): added
# after the AI modules, e.g. the rare-earth block in scenarios/ai_ci_link/run_link.jl.
if @isdefined(EXTRA_MODULES)
    spec = ModelSpec(spec.modules..., EXTRA_MODULES()...)
    note("extra modules: ", describe(spec))
end
# Default batch: the seven scenarios (central, productivity_only,
# substitution_only, slow_narrow, fast_broad, uneven, internet_pace) and the
# two productivity cut-off sensitivities (aug0.2_central, aug0.3_central). The substitution cut-off sensitivities give the
# same total shock as central with TASKS=0 (both channels save the same cost per
# task) and run only with TASKS=1; the survey runs are
# named in RUNS when wanted.
const DEFAULT_RUNS = ["central", "productivity_only", "substitution_only", "slow_narrow", "fast_broad",
    "uneven", "internet_pace", "aug0.2_central", "aug0.3_central"]
# With TASKS=1 the substitution cut-offs move the task share, so they run too.
TASKS && append!(DEFAULT_RUNS, ["sub0.4_central", "sub0.6_central"])
PHASE_IN > 0 && (empty!(DEFAULT_RUNS); append!(DEFAULT_RUNS, [PHASE_SOURCE, NO_AI]))
runs = haskey(ENV, "RUNS") ? (ENV["RUNS"] == "none" ? String[] : String.(split(ENV["RUNS"], ","))) : DEFAULT_RUNS
# PHASE_IN: only the scenario the baseline comes from, and the world without AI.
# Another scenario's 2023-2025 levers would differ from the baseline's (they are
# history in this set-up), which would need a rule that is not set here.
PHASE_IN > 0 && foreach(k -> k in (PHASE_SOURCE, NO_AI) || error("PHASE_IN: RUNS may name only $PHASE_SOURCE and $NO_AI, not $k"), runs)
foreach(k -> ((PHASE_IN > 0 || ALLOW_NO_AI) && k == NO_AI) || haskey(FACTORS, k) || error("scenario $k is not in the shock file"), runs)
ALLOW_NO_AI && EXPAND && NO_AI in runs && error("RUNS=no_ai with ADOPTION=expand is not supported (no intensity for no_ai): run no_ai in data or cost mode")
# ADOPTION=cost: the module refuses Γmax / F(1 - 0.27) >= 1 (check_shock). Check
# the requested runs now, before the baseline is solved, and stop with the
# cells; nothing is clipped unless AI_GMAX_CLIP is set.
# AI_GMAX_CLIP=<f> (0 < f < 1, ADOPTION=cost only; off by default): a task share
# at or above f x the limit F(RHOC) is set to f x the limit in that cell-year,
# before the check. Every clipped cell-year is listed in the log and in
# <runs file>_gmax_clipped.csv; files get "_gclip<f>". For runs whose task file
# sits just above the limit (fast_broad at θ = 10 with task selection: one
# cell, Japan clerks in finance, in two cell-years, 2039 0.07% and 2040 0.25%
# over).
const GMAX_CLIP = parse(Float64, get(ENV, "AI_GMAX_CLIP", "0"))
GMAX_CLIP == 0 || (0 < GMAX_CLIP < 1 && COST_ADOPT) || error("AI_GMAX_CLIP must be in (0, 1) and needs ADOPTION=cost, not $GMAX_CLIP")
const GMAX_CLIPPED = Tuple{String,Int,String,String,String,Float64,Float64}[]   # run, year, labour, sector, region, file share, clipped share
if COST_ADOPT
    let lim = 1 / (1 + RHOC^AI_THETA), bad = Tuple{String,Int,String,String,String,Float64}[]
        yrs = spec_name == "static" ? (parse(Int, get(ENV, "STATIC_YEAR", "2035")),) : AI_START:LAST_YEAR   # PHASE_IN: from the first AI year
        if GMAX_CLIP > 0
            cap = GMAX_CLIP * lim
            for k in unique(runs), y in yrs
                v = get(get(LEVERS, k, Dict()), y, nothing)
                v === nothing && continue
                for i in eachindex(v)
                    (lab, s, r, g, al) = v[i]
                    g >= cap || continue
                    push!(GMAX_CLIPPED, (k, y, lab, s, r, g, cap))
                    v[i] = (lab, s, r, cap, al)
                end
            end
            note("AI_GMAX_CLIP = $GMAX_CLIP: task share capped at ", round(cap, digits=6), " in ", length(GMAX_CLIPPED), " cell-years",
                isempty(GMAX_CLIPPED) ? "" : ", largest cut " * string(round(maximum(x[6] - x[7] for x in GMAX_CLIPPED), sigdigits=4)) * ": " *
                join(["$(x[1]) $(x[2]) $(x[3]),$(x[4]),$(x[5]) $(round(x[6], digits=6))" for x in GMAX_CLIPPED], "; "))
        end
        for k in runs, y in yrs, (lab, s, r, g, _) in get(get(LEVERS, k, Dict()), y, ())
            g >= lim && push!(bad, (k, y, lab, s, r, g))
        end
        note("ADOPTION=cost, theta $AI_THETA: ceiling at_gmax must stay below F($(round(RHOC, digits=4))) = ", round(lim, digits=4),
            "; ", isempty(bad) ? "all requested runs do" : "$(length(bad)) cell-years do not")
        isempty(bad) || error("ADOPTION=cost with theta $AI_THETA: task share at or above F($(round(RHOC, digits=4))) = $(round(lim, digits=4)) in ",
            length(unique(x[3:5] for x in bad)), " cells of ", join(sort(unique(first.(bad))), ", "), ", from ", minimum(x[2] for x in bad),
            ", up to ", round(maximum(last.(bad)), digits=4), " (", round(maximum(last.(bad)) / lim, digits=4), " x the limit). Worst: ",
            join(["$(x[1]) $(x[2]) $(x[3]),$(x[4]),$(x[5]) $(round(x[6], digits=4))" for x in first(sort(bad, by=x -> -x[6]), 5)], "; "),
            ". Not clipped: drop the run, raise AI_THETA, or set AI_GMAX_CLIP")
    end
end
const CHECK_TOL = 1e-6
check(what, gap) = (note(what, ": largest difference ", gap); gap < CHECK_TOL || error("$what failed: $gap above $CHECK_TOL"))
ON_GTAP10 && !haskey(ENV, "OUT_DIR") && error("GTAP 10 runs need OUT_DIR (a private folder outside version control)")
# Full solved states are large: by default they stay on the machine's own disk
# (OUT_DIR); the report writes the result tables to the project folder.
const MAP_TAG = replace(basename(MAP_CSV), ".csv" => "")
const ADOPT_TAG = (COST_ADOPT ? "_cost_th$(THETA_TAG)" * (AI_SELECTION ? "_sel" : "") * (GMAX_CLIP > 0 ? "_gclip$(GMAX_CLIP)" : "") :
    EXPAND ? "_expand_th$(THETA_TAG)" * (RHO_REF_YEAR > 0 ? "_rref$(RHO_REF_YEAR)" : "") * (IOTA_MAX_SET ? "_imax$(IOTA_MAX)" : "") : "") * (AUG_ENDOGENOUS ? "_augend" : "")
# PHASE_IN tag after the adoption tag; LM_TAG (labour-market extensions) after the spec.
const PHASE_TAG = PHASE_IN > 0 ? "_phasein$(PHASE_IN)" * (ANCHOR_YEAR == FIRST_SHOCK_YEAR ? "" : "_anchor$(ANCHOR_YEAR)") : ""
# Loss-leader tags: price path, then lock-in (after the adoption tag).
const LL_TAG = (HAS_PRICE_PATH ? "_pp" * replace(basename(PRICE_PATH_FILE), r"\.csv$" => "") : "") * (LOCKED ? "_lock$(LOCK_IN)" : "") * (AUG_SCALE ? "_augs" : "") *
    (AI_PRICE_MODE == "markup_home" ? "_mkh" : AI_PRICE_MODE == "markup_abroad" ? "_mka" * replace(basename(MARKUP_TO_FILE), r"\.csv$" => "") : "") *
    (IMPORT_ON ? "_imp" * replace(basename(IMPORT_SHARES_FILE), r"\.csv$" => "") *
        (isempty(IMPORT_LEVERS_FILE) ? "" : "_lv" * replace(basename(IMPORT_LEVERS_FILE), r"\.csv$" => "")) *
        (isempty(IMPORT_HOLD_FILE) ? "" : "_hold" * replace(basename(IMPORT_HOLD_FILE), r"\.csv$" => "")) * "_sh$(SIGMA_H)_ss$(SIGMA_S)" *
        (IMPORT_HOST == "ict" ? "" : "_host$(IMPORT_HOST)") : "")
runs_name(; ak=AK_GROWTH, akreal=REAL_FLAT, adopt=ADOPT_TAG) =
    "ai_stage$(TASKS ? "2" : "1")_$(MAP_TAG)_$(spec_name)$(spec_name in ("swqe", "swq") ? "_q" * get(ENV, "SWITCHING", "0.05") : "")$(LM_TAG)$(TASKS ? "_el$(ELY_SHARE)_ak$(ak)$(akreal ? "_akreal" : "")$(EFF_NEUTRAL ? "_akeff" : "")_s$(AI_SIGMA)$(adopt)$(LL_TAG)" : "")$(PHASE_TAG)$(get(ENV, "OUT_TAG", ""))$(ON_GTAP10 ? "_gtap10" : "")_to$(LAST_YEAR)_runs.jls"
outfile = joinpath(get(ENV, "OUT_DIR", "out"), runs_name())
const SHOCKS_SHA = first(split(read(`sha256sum $SHOCKS`, String)))
# ADOPTION=expand: read ρref (the data-mode central run of this spec at
# AK_GROWTH=0, the file runs_name(ak=0.0, akreal=false, adopt="") names), and
# check the requested runs before the baseline is solved: Γtech = gamma / ι
# below 1 and a ρref wherever Γtech > 0. Nothing is clipped.
if EXPAND
    let src = runs_name(ak=0.0, akreal=false, adopt=""),
        path = get(ENV, "RHO_REF", "inputs/ai-economy/rho_ref_" * replace(src, "_runs.jls" => "") * "_central.csv.gz")
        srcpath = joinpath(get(ENV, "OUT_DIR", "out"), src)
        isfile(path) || error("ADOPTION=expand needs the ρref CSV $path, which does not exist",
            haskey(ENV, "RHO_REF") ? " (RHO_REF)" : " (the default name for this spec)", ". It is written once from this spec's data-mode central run, ",
            srcpath, isfile(srcpath) ? " (that runs file exists)" : " (that runs file does not exist either: run it first with ADOPTION unset and AK_GROWTH=0)",
            ", outside the model (source $srcpath, scenario central, output $path)\n",
            "(loads the whole runs file: check free memory first, about 6 GB), or set RHO_REF to an existing ρref CSV")
        open(endswith(path, ".gz") ? `gzip -dc $path` : `cat $path`) do io
            meta = readline(io)
            startswith(meta, "#") || error("$path: first line must be the # source=...; scenario=...; shocks_sha=... line")
            for kv in split(lstrip(meta, ['#', ' ']), ";")
                p = split(kv, "="; limit=2)
                length(p) == 2 && (RHO_META[String(strip(p[1]))] = String(strip(p[2])))
            end
            head = split(readline(io), ",")
            col = Dict(h => i for (i, h) in enumerate(head))
            for line in eachline(io)
                f = split(line, ",")
                y = parse(Int, f[col["year"]])
                c = (String(f[col["labour"]]), String(f[col["sector"]]), String(f[col["region"]]), y)
                RHO_REF[c] = parse(Float64, f[col["rho_ref"]]); GAMMA_DATA[c] = parse(Float64, f[col["gamma_data"]])
            end
        end
        same = get(RHO_META, "source", "") == src && get(RHO_META, "shocks_sha", "") == SHOCKS_SHA
        note("ADOPTION=expand: ρref for ", length(RHO_REF), " cell-years from $(basename(path)) (source ", get(RHO_META, "source", "?"),
            ", scenario ", get(RHO_META, "scenario", "?"), ")", same ? "" : "; NOT this spec's data run")
        if !same
            get(ENV, "RHO_REF_ANY_SPEC", "") == "1" || error("ADOPTION=expand: $(basename(path)) was written from ", get(RHO_META, "source", "?"),
                " (shock file sha ", first(get(RHO_META, "shocks_sha", "?"), 12), "), not from this spec's data-mode central run $src (sha ",
                first(SHOCKS_SHA, 12), "). ρref is spec-specific: extract it from that run, or set RHO_REF_ANY_SPEC=1 (central then differs from its data run)")
            note("RHO_REF_ANY_SPEC=1: ρref from another spec; central will not reproduce this spec's data run exactly")
        end
        # Which scenarios: ρref reproduces only the data run it was solved in.
        # Others differ from
        # their own data runs at AK_GROWTH=0 through A_L and prices, and
        # fast_broad (ι = 1) ignores AI's cost altogether.
        let rs = get(RHO_META, "scenario", "?"), anyok = get(ENV, "EXPAND_ANY_SCENARIO", "") == "1",
            other = [k for k in runs if k != rs]
            if "fast_broad" in runs && !anyok
                error("ADOPTION=expand RUNS=fast_broad: fast_broad has ι = 1, so Γ = Γtech whatever AI costs; the run is the data-mode fast_broad run ",
                    "and is not cost-driven. For fast_broad's cost response (the retreat check) use ADOPTION=cost AI_THETA=10; ",
                    "EXPAND_ANY_SCENARIO=1 overrides")
            end
            if !isempty(other)
                anyok || error("ADOPTION=expand: ρref is from the data-mode $rs run, so only $rs reproduces its data run at AK_GROWTH=0; ",
                    join(other, ", "), " would move off their own data paths with no change in AI's cost (their A_L and prices differ from $rs's). ",
                    "Set RUNS=$rs, extract a ρref from the scenario's own data run ",
                    "(then set RHO_REF to it), or set EXPAND_ANY_SCENARIO=1 and compare each with its own ",
                    "expand AK_GROWTH=0 run, not with its data run")
                note("EXPAND_ANY_SCENARIO=1: ", join(other, ", "), " use the $rs run's ρref; compare each with its own expand AK_GROWTH=0 run, not with its data run")
            end
        end
        # EXPAND_IOTA_MAX: ι/ιmax must stay in (0, 1].
        let low = [k for k in runs if iota(k) > IOTA_MAX]
            isempty(low) || error("EXPAND_IOTA_MAX = $IOTA_MAX is below the intensity of ", join(["$k (ι = $(iota(k)))" for k in low], ", "),
                ": the non-cost ceiling must be at least ι")
            IOTA_MAX_SET && note("EXPAND_IOTA_MAX = $IOTA_MAX: Γ = ιmax Γtech / (1 + (ιmax/ι - 1) (ρ/ρref)^θ); at_gmax = ιmax Γtech, at_iota = ι/ιmax")
        end
        RHO_REF_YEAR > 0 && note("RHO_REF_YEAR = $RHO_REF_YEAR: ρref held at its $RHO_REF_YEAR value from then on; the run does not reproduce the data run after $RHO_REF_YEAR")
        bad, nref, top = Tuple{String,Int,String,String,String,Float64}[], Tuple{String,Int,String,String,String}[], 0.0
        for k in runs, y in FIRST_SHOCK_YEAR:LAST_YEAR, (lab, s, r, g, _) in get(get(LEVERS, k, Dict()), y, ())
            gt = g / iota(k)
            top = max(top, gt)
            gt >= 1 && push!(bad, (k, y, lab, s, r, gt))
            gt > 0 && !(get(RHO_REF, (lab, s, r, rho_year(y)), NaN) > 0) && push!(nref, (k, y, lab, s, r))
        end
        note("ADOPTION=expand, theta $AI_THETA: technical ceiling Γtech = gamma / ι up to ", round(top, digits=4), " (must stay below 1); ",
            isempty(bad) ? "all requested runs do" : "$(length(bad)) cell-years do not")
        isempty(bad) || error("ADOPTION=expand: technical ceiling Γtech = gamma / ι at or above 1 in ", length(unique(x[3:5] for x in bad)),
            " cells of ", join(sort(unique(first.(bad))), ", "), ", from ", minimum(x[2] for x in bad), ", up to ", round(maximum(last.(bad)), digits=4),
            ". Worst: ", join(["$(x[1]) $(x[2]) $(x[3]),$(x[4]),$(x[5]) $(round(x[6], digits=4))" for x in first(sort(bad, by=x -> -x[6]), 5)], "; "),
            ". Not clipped: check the scenario's intensity in IOTA")
        isempty(nref) || error("ADOPTION=expand: no ρref for ", length(nref), " cell-years with Γtech > 0, first ", join(first(nref, 5), "; "),
            ": the RHO_REF file does not cover this map or horizon")
        # Γtech for central-type runs is the fast_broad path (intensity 1), to the file's rounding.
        if haskey(LEVERS, "fast_broad")
            fb = Dict((x[1], x[2], x[3], y) => x[4] for (y, v) in LEVERS["fast_broad"] for x in v)
            for k in intersect(runs, ("central", "substitution_only"))
                gap = maximum((abs(x[4] / iota(k) - get(fb, (x[1], x[2], x[3], y), 0.0)) for (y, v) in LEVERS[k] for x in v); init=0.0)
                note("ADOPTION=expand: $k Γtech = gamma / $(iota(k)) against the fast_broad path: largest gap ", gap, " (6-decimal rounding of the source)")
                gap < 1e-5 || error("ADOPTION=expand: $k gamma / ι is off the fast_broad path by $gap; check the intensity")
            end
        end
        "fast_broad" in runs && note("ADOPTION=expand (EXPAND_ANY_SCENARIO=1): fast_broad has ι = 1, so Γ = Γtech whatever AI costs (the data path); not a cost-driven run")
        global RHO_REF_PATH = path
    end
end
# A run resumes only into a file written with the same map, shock file and years.
const FINGERPRINT = (; map=read(MAP_CSV, String), shocks_sha=SHOCKS_SHA,
    last_year=LAST_YEAR, regions=copy(regs), acts=copy(ACTS), labour=copy(labour), db=_DB,
    (isempty(LM_TAG) ? (;) : (; labour_market=(; participation=PARTICIPATION, hysteresis=HYSTERESIS, decay=HYST_DECAY, rejoin=HYST_REJOIN,
        (WAGE_CURVE > 0 ? (; wage_curve=WAGE_CURVE, by_occupation=WAGE_CURVE_OCC, natural_rate_col=NATURAL_RATE_COL, natural_rate=sort(collect(NATURAL_RATE))) : (;))...,
        (SKILL_ON ? (; skill_return=SKILL_RETURN, skill_decay=SKILL_DECAY, skill_recovery=SKILL_RECOVERY, pool_exit=POOL_EXIT,
            (isempty(POOL_EXIT_BY) ? (;) : (; pool_exit_by=sort(collect(POOL_EXIT_BY))))...) : (;))...)))...,
    (TASKS ? (; tasks=(; ely_share=ELY_SHARE, ak_growth=AK_GROWTH, sigma=AI_SIGMA, (REAL_FLAT || EFF_NEUTRAL ? (; ak_path=AK_PATH) : (;))...,
        (AUG_ENDOGENOUS ? (; aug_follows_adoption=true) : (;))...,
        (COST_ADOPT ? (; adoption=:cost, theta=AI_THETA, (AI_SELECTION ? (; selection=true) : (;))..., (GMAX_CLIP > 0 ? (; gmax_clip=GMAX_CLIP) : (;))...) : (;))...,
        (EXPAND ? (; adoption=:expand, theta=AI_THETA, rho_ref_sha=first(split(read(`sha256sum $RHO_REF_PATH`, String))),
            (RHO_REF_YEAR > 0 ? (; rho_ref_year=RHO_REF_YEAR) : (;))..., (IOTA_MAX_SET ? (; iota_max=IOTA_MAX) : (;))...) : (;))...,
        (PHASE_IN > 0 ? (; phase_in=PHASE_IN, phase_source=PHASE_SOURCE, anchor_year=ANCHOR_YEAR) : (;))...,
        (HAS_PRICE_PATH ? (; price_path=sort(collect(PRICE_INDEX)), price_path_file=basename(PRICE_PATH_FILE)) : (;))...,
        (LOCKED ? (; lock_down=LOCK_IN, lock_from=FIRST_SHOCK_YEAR) : (;))...,
        (AUG_SCALE ? (; aug_scale=:lag1) : (;))...,
        (AI_PRICE_MODE == "capital" ? (;) : (; price_mode=AI_PRICE_MODE, markup_to=sort(collect(MARKUP_TO)), markup_pool=:home_keeps))...,
        (IMPORT_ON ? (; import_channel=(; shares=sort(collect(IMPORT_SHARES); by=first), levers=sort(collect(IMPORT_LEVERS)), hold=sort(collect(IMPORT_HOLD)),
            host=IMPORT_HOST, sigma_h=SIGMA_H, sigma_s=SIGMA_S, calibration=:anchor_year_baseline)) : (;))...)) : (;))...)
saved = isfile(outfile) ? deserialize(outfile) : Dict{Symbol,Any}()
haskey(saved, :fingerprint) && saved[:fingerprint] != FINGERPRINT &&
    error("$outfile was written with another map, shock file or horizon; move it away or set OUT_TAG")
saved[:fingerprint] = FINGERPRINT
saved[:sets] = mc.sets; saved[:cal] = cal; saved[:map] = MAP_CSV; saved[:shocks] = SHOCKS
saved[:labour] = labour; saved[:regions] = regs; saved[:acts] = ACTS
# a resumed file keeps the clip record of runs it skips
GMAX_CLIP > 0 && haskey(saved, :adoption) && foreach(x -> x in GMAX_CLIPPED || push!(GMAX_CLIPPED, x), get(saved[:adoption], :gmax_clipped, []))
COST_ADOPT && (saved[:adoption] = (; adoption=:cost, theta=AI_THETA, gamma_lever="at_gmax", (AI_SELECTION ? (; selection=true) : (;))...,
    (GMAX_CLIP > 0 ? (; gmax_clip=GMAX_CLIP, gmax_clipped=copy(GMAX_CLIPPED)) : (;))...))
if GMAX_CLIP > 0
    mkpath(dirname(outfile))
    open(replace(outfile, "_runs.jls" => "_gmax_clipped.csv"), "w") do io
        println(io, "run,year,labour,sector,region,file_share,clipped_share")
        foreach(x -> println(io, join(x, ",")), GMAX_CLIPPED)
    end
end
EXPAND && (saved[:adoption] = (; adoption=:expand, theta=AI_THETA, gamma_lever="at_gmax (technical ceiling, gamma / iota)",
    iota=Dict(k => iota(k) for k in runs), rho_ref=RHO_REF_PATH, rho_ref_meta=copy(RHO_META),
    rho_ref_year=RHO_REF_YEAR > 0 ? RHO_REF_YEAR : nothing, iota_max=IOTA_MAX))
# A resumed file keeps the shock-log rows of the runs it skips (the baseline is
# solved again, so its rows are not kept). The log is kept in the runs file in every
# mode, so a resumed run's shock log keeps the years solved before the restart.
append!(SHOCK_LOG, filter(r -> r.scen != "baseline" && haskey(saved, Symbol(r.scen)), get(saved, :shock_log, NamedTuple[])))
function save()
    saved[:shock_log] = copy(SHOCK_LOG)
    # written to a side file and moved into place: a process killed mid-write
    # (e.g. the process is stopped) leaves the last good file, never a torn one
    mkpath(dirname(outfile)); serialize(outfile * ".part", saved); mv(outfile * ".part", outfile; force=true)
    open(replace(outfile, "_runs.jls" => "_shocklog.csv"), "w") do io
        println(io, TASKS ? "scenario,year,region,mean_task_share,worst_gap,mean_ai_saving" *
            (REAL_FLAT ? ",ai_real_cost_index,real_flat_gap,n_ai_cost_flags" : "") *
            (COST_ADOPT ? ",mean_solved_task_share,max_gamma_over_gmax,adoption,theta" : "") *
            (EXPAND ? ",mean_solved_task_share,max_gamma_over_gtech,adoption,theta,mean_data_task_share,max_gap_to_data" : "") *
            (HAS_PRICE_PATH ? ",ai_price_index" : "") * (LOCKED ? ",mean_task_share_kept_by_lockin,share_ai_cells_locked,cost_premium_on_kept_tasks" : "") :
            "scenario,year,region,mean_afe_factor,worst_gap")
        foreach(r -> println(io, join(TASKS ? (r.scen, r.year, r.region, r.mean_factor, r.worst_gap, r.saving,
            (REAL_FLAT ? (r.real_cost, r.flat_gap, r.n_flags) : ())...,
            (COST_ADOPT ? (r.gamma_solved, r.gamma_ratio_max, "cost", AI_THETA) : ())...,
            (EXPAND ? (r.gamma_solved, r.gamma_ratio_max, "expand", AI_THETA, r.gamma_data, r.gap_data) : ())...,
            (HAS_PRICE_PATH ? (r.price_index,) : ())..., (LOCKED ? (r.lock_kept, r.lock_binding_share, r.lock_cost_premium) : ())...) :
            (r.scen, r.year, r.region, r.mean_factor, r.worst_gap), ",")), SHOCK_LOG)
    end
end

spec_name == "static" || !any(k -> haskey(ENV, k), ("STATIC_STEPS", "STATIC_MAX_ITER")) || error("STATIC_STEPS and STATIC_MAX_ITER need SPEC=static")
if spec_name == "static"
    # Comparative static: the STATIC_YEAR shocks on the 2022 data base.
    sy = parse(Int, get(ENV, "STATIC_YEAR", "2035"))
    # STATIC_STEPS / STATIC_MAX_ITER:
    # the stepped fallback's steps and Ipopt's iteration limit (run_static!'s defaults 4 and 200).
    # A converged solve does not depend on them, so they are not in the file name.
    global STATIC_KW = (; steps=parse(Int, get(ENV, "STATIC_STEPS", "4")), max_iter=parse(Int, get(ENV, "STATIC_MAX_ITER", "200")))
    (1 <= STATIC_KW.steps <= 64 && 50 <= STATIC_KW.max_iter <= 5000) || error("STATIC_STEPS must be 1-64 and STATIC_MAX_ITER 50-5000")
    mc.data = deepcopy(cal)
    # a wrapper's CHECK_SPEC (policy cuts at 0, same equations) for the re-solve, as the dynamic check
    st = run_static!(@isdefined(CHECK_SPEC) ? CHECK_SPEC(spec) : spec, mc, cal; STATIC_KW...).states[0]
    check("static re-solve of the data base", maxgap(st, cal, CORE))
    TASKS && merge!(ANCHOR, ai_cost_anchor(at, mc, st))
    for key in runs
        haskey(saved, Symbol(key)) && continue
        note("== static: $key ($sy shocks) ==")
        # STATIC_REF(key, sy) and STATIC_SHOCK!(m, key, ref) (a wrapper's functions; unset here):
        # a reference state solved first (e.g. the AI shock alone, which a cap is measured
        # against), and the wrapper's part of the shock (scenarios/ai_ci_link/run_link.jl)
        sref = @isdefined(STATIC_REF) ? STATIC_REF(key, sy) : nothing
        mc.data = deepcopy(cal)
        d = run_static!(spec, mc, cal; shock! = m -> (ai_shock!(m, key, sy); @isdefined(STATIC_SHOCK!) && STATIC_SHOCK!(m, key, sref)), STATIC_KW...).states[0]
        log_shock!(key, sy, d, cal)
        saved[Symbol(key)] = (; static=d, year=sy)
        save()
    end
else
    periods = LAST_YEAR - FIRST_YEAR
    note("== $spec_name ($(describe(spec))): baseline ==")
    t0 = time()
    mc.data = deepcopy(cal)
    # REUSE_BASELINE=1: take the baseline from the runs file when it holds
    # every year to LAST_YEAR, instead of solving it again (about 40% of a run's time).
    # The baseline has no AI and no policy, so it is the same for every run with the same
    # data, spec and drivers; the no-shock check below (policy with no shock = baseline to
    # 2026) fails if the file's baseline was solved on another model. Not with PHASE_IN.
    # BASELINE_FROM=<other runs file>: copy that file's baseline into this one first (implies
    # REUSE_BASELINE). BASELINE_KEY (a wrapper's string of every setting the baseline depends
    # on) is stored with the baseline and must match when the other file has one.
    if haskey(ENV, "BASELINE_FROM") && PHASE_IN == 0 && !haskey(saved, :baseline)
        src = deserialize(ENV["BASELINE_FROM"])
        haskey(src, :baseline) || error("BASELINE_FROM: $(ENV["BASELINE_FROM"]) has no baseline")
        (src[:map], src[:shocks]) == (MAP_CSV, SHOCKS) || error("BASELINE_FROM: that file was solved with another map or shock file")
        if haskey(src, :baseline_key)
            src[:baseline_key] == get(ENV, "BASELINE_KEY", "") || error("BASELINE_FROM: baseline settings differ: $(src[:baseline_key]) vs $(get(ENV, "BASELINE_KEY", ""))")
        else
            note("BASELINE_FROM: that file records no baseline settings; only the no-shock check to 2026 guards the match")
        end
        saved[:baseline] = src[:baseline]
        src = nothing
    end
    # if a start fails after the copy, the runs file already holds the copied baseline: reuse it too
    haskey(ENV, "BASELINE_FROM") && PHASE_IN == 0 && (ENV["REUSE_BASELINE"] = "1")
    haskey(ENV, "BASELINE_KEY") && (saved[:baseline_key] = ENV["BASELINE_KEY"])
    b = if get(ENV, "REUSE_BASELINE", "0") == "1" && PHASE_IN == 0 && haskey(saved, :baseline) && all(y -> haskey(saved[:baseline].states, y), FIRST_YEAR:LAST_YEAR)
        note("baseline: taken from the runs file (REUSE_BASELINE=1), years $FIRST_YEAR-$LAST_YEAR")
        _prepare!(spec, mc, :baseline)   # attach the modules at the calibrated base, as run_baseline! does
        ModelRun(spec, :baseline, NamedTuple[r for r in saved[:baseline].rows if r.year <= LAST_YEAR],
            Dict{Int,Dict{String,Any}}(y => saved[:baseline].states[y] for y in FIRST_YEAR:LAST_YEAR), collect(NamedTuple, saved[:baseline].reports), Dict{Symbol,Any}(), nothing)
    else
        get(ENV, "REUSE_BASELINE", "0") == "1" && note("REUSE_BASELINE=1 but the runs file has no baseline to $LAST_YEAR: solving it")
        # BASELINE_CHECKPOINT: after each solved year the baseline so far (states, rows, reports,
        # modules' store) is saved as :baseline_partial; a later run on the same file (same settings,
        # which are in its name) goes on from the last saved year,
        # as POLICY_CHECKPOINT does for policy paths. On by default; BASELINE_CHECKPOINT=0 turns it off.
        BCKPT = get(ENV, "BASELINE_CHECKPOINT", "1") == "1"
        bp = BCKPT ? get(saved, :baseline_partial, nothing) : nothing
        if bp !== nothing && (bp.phase_in != PHASE_IN || bp.key != get(ENV, "BASELINE_KEY", "") || bp.last_year != LAST_YEAR || bp.solved_to >= LAST_YEAR)
            note("baseline checkpoint to $(bp.solved_to) not used (other PHASE_IN, BASELINE_KEY or LAST_YEAR): solving from $FIRST_YEAR"); bp = nothing
        end
        bp !== nothing && note("baseline: resumed from $(bp.solved_to) (BASELINE_CHECKPOINT)")
        BR = Ref{Any}(nothing)
        brows(rows) = bp === nothing ? copy(rows) : vcat(bp.rows, filter(r -> r.year > bp.solved_to, rows))
        bkeep = function (m, year, rows)
            (BCKPT && year < LAST_YEAR) || return
            saved[:baseline_partial] = (; states=deepcopy(BR[].states), rows=brows(rows), reports=copy(BR[].reports), store=deepcopy(BR[].store),
                solved_to=year, phase_in=PHASE_IN, key=get(ENV, "BASELINE_KEY", ""), last_year=LAST_YEAR)
            save(); note("checkpoint: baseline saved to $year")
        end
        bb = run_baseline!(spec, mc, cal; periods, base_year=FIRST_YEAR, apply_shock=demography!, gdp_target=target, after_period=bkeep, run_ref=BR,
            resume=bp === nothing ? nothing : bp.states, resume_store=bp === nothing ? nothing : bp.store, resume_reports=bp === nothing ? nothing : bp.reports)
        bb.rows = brows(bb.rows)
        delete!(saved, :baseline_partial)
        bb
    end
    note("baseline", PHASE_IN > 0 ? " (no AI)" : "", " ready in ", round((time() - t0) / 60, digits=1), " min")
    function gdp_check(bb, what)
        gap = maximum(abs(row.real_gdp_index / target(row.region, row.year) - 1) for row in bb.rows)
        # 1e-4 (0.01%): well inside GTAP-RD's own targeting tolerance (0.3%, solve_period!); GTAP-E baselines land near 4e-5.
        note("worst GDP target gap$what: ", gap); gap < 1e-4 || error("GDP target gap$what $gap above 1e-4")
    end
    gdp_check(b, PHASE_IN > 0 ? " (no-AI baseline)" : "")
    saved[PHASE_IN > 0 ? :baseline_no_ai : :baseline] = (; states=b.states, rows=b.rows, reports=b.reports)
    save()
    if haskey(ENV, "COMPARE_BASELINE")
        # The task module at Γ = 0 must reproduce the model without it.
        other = deserialize(ENV["COMPARE_BASELINE"])[:baseline].states
        ys2 = sort([y for y in keys(b.states) if haskey(other, y)])
        check("baseline vs $(basename(ENV["COMPARE_BASELINE"])) over $(first(ys2))-$(last(ys2))",
            maximum(maxgap(b.states[y], other[y], CORE) for y in ys2))
    end
    if TASKS
        haskey(b.states, ANCHOR_YEAR) || error("the baseline needs $ANCHOR_YEAR for the AI cost anchor")
        # The import channel is calibrated on the same state, before the cost anchor (AiTasks, ai_import_anchor!).
        IMPORT_ON && ai_import_anchor!(at, mc, b.states[ANCHOR_YEAR])
        merge!(ANCHOR, ai_cost_anchor(at, mc, b.states[ANCHOR_YEAR]))
        note("AI cost anchor set on the $ANCHOR_YEAR", PHASE_IN > 0 ? " no-AI" : "", " baseline for ", length(ANCHOR), " task cells",
            PHASE_IN > 0 ? "; A_K flat from $PHASE_IN" : "")
        if REAL_FLAT
            set_real_flat!(b.states)
            adj = [REAL_ADJ[(c..., LAST_YEAR)] for c in keys(ANCHOR)]
            note("AK_PATH=real_flat: baseline real AI cost in $LAST_YEAR / $FIRST_SHOCK_YEAR (at_ak multiplier) ",
                round(minimum(adj), digits=4), " to ", round(maximum(adj), digits=4))
        elseif EFF_NEUTRAL
            set_eff_neutral!(b.states)
            adj = [EFF_ADJ[(c..., LAST_YEAR)] for c in keys(ANCHOR)]
            note("AK_PATH=eff_neutral: baseline afe in $ANCHOR_YEAR / $LAST_YEAR (at_ak multiplier) ",
                round(minimum(adj), digits=4), " to ", round(maximum(adj), digits=4), " over ", length(adj), " cells")
        end
    end
    if PHASE_IN > 0
        # The AI baseline: the AI that happened from PHASE_IN, held from
        # FIRST_SHOCK_YEAR; labour efficiency again hits SSP2 GDP.
        note("== $spec_name: baseline with AI from $PHASE_IN ==")
        t0 = time()
        b0 = b
        mc.data = deepcopy(cal)
        b = run_baseline!(spec, mc, cal; periods, base_year=FIRST_YEAR, gdp_target=target,
            apply_shock=(m, year) -> (demography!(m, year); ai_shock!(m, BASE_KEY, year)),
            after_period=(m, year, rows) -> log_shock!(BASE_KEY, year, m.data, nothing))
        note("baseline with AI solved in ", round((time() - t0) / 60, digits=1), " min")
        gdp_check(b, " (AI baseline)")
        # Checks that can fail: the no-AI baseline has no AI;
        # the AI baseline's levers equal PHASE_SOURCE's in PHASE_IN to the year
        # before FIRST_SHOCK_YEAR and are held there after.
        check("no-AI baseline: largest AI task share", maximum(abs, map(num, b0.states[LAST_YEAR]["at_gamma"])))
        held = FIRST_SHOCK_YEAR - 1
        check("AI baseline levers from $FIRST_SHOCK_YEAR vs $held", maximum(maximum(abs, map(num, b.states[y][k]) .- map(num, b.states[held][k]))
            for y in FIRST_SHOCK_YEAR:LAST_YEAR for k in (GAMMA_KEY, AL_KEY, "at_ak")))
        let src = Dict((x[1], x[2], x[3]) => x[4] for x in LEVERS[PHASE_SOURCE][PHASE_IN]), d = b.states[PHASE_IN]
            check("AI baseline task shares ($GAMMA_KEY) in $PHASE_IN vs $PHASE_SOURCE's file rows",
                maximum((haskey(src, c) ? abs(num(d[GAMMA_KEY][c...]) - src[c]) : 0.0) for c in keys(ANCHOR)))
        end
        # How much of the baseline's labour efficiency AI took over (afe, wage-bill weighted, by region).
        for r in regs
            w = [(num(cal["pfe"][e, a, r]) * num(cal["qfe"][e, a, r]), num(b.states[LAST_YEAR]["afe"][e, a, r]) / num(b0.states[LAST_YEAR]["afe"][e, a, r]))
                 for e in labour for a in ACTS if num(b0.states[LAST_YEAR]["afe"][e, a, r]) > 0]
            tw = sum(first.(w); init=0.0)
            tw > 0 && note("  $r: baseline labour efficiency in $LAST_YEAR, AI / no-AI baseline ", round(sum(x[1] * x[2] for x in w) / tw, digits=5))
        end
        saved[:baseline] = (; states=b.states, rows=b.rows, reports=b.reports)
        save()
    end
    # A policy run without the AI shock reproduces the baseline through the
    # first shock year (PHASE_IN: with the baseline's own AI levers).
    ys = FIRST_YEAR:min(2026, LAST_YEAR)
    bsub = ModelRun(spec, :baseline, b.rows, Dict(y => b.states[y] for y in ys), NamedTuple[], Dict{Symbol,Any}(), nothing)
    # CHECK_SPEC(spec) (a wrapper's function; unset here): the spec of this check, e.g.
    # the rare-earth block with its cut at 0, whose cut would otherwise be in the run.
    p0 = run_policy!(@isdefined(CHECK_SPEC) ? CHECK_SPEC(spec) : spec, mc, cal, bsub; apply_shock=PHASE_IN > 0 ? (m, year) -> (demography!(m, year); ai_shock!(m, BASE_KEY, year)) : demography!)
    if get(ENV, "NOSHOCK_DIAG", "0") == "1"
        for y in ys[2:end], k in CORE
            A = Array(Float64.(p0.states[y][k])); B = Array(Float64.(b.states[y][k])); G = abs.(A ./ B .- 1); G[.!isfinite.(G)] .= 0
            m, i = findmax(G); m > 1e-6 || continue
            nm = names(p0.states[y][k]); idx = Tuple(CartesianIndices(G)[i])
            println("NOSHOCK_DIAG $y $k gap=$m at ", [nm[j][idx[j]] for j in eachindex(idx)], " pol=", A[i], " base=", B[i], " n>1e-6=", count(>(1e-6), G))
        end
    end
    # LINK_NOSHOCK_TOL: a declared looser tolerance for this one check (default CHECK_TOL,
    # at most 1e-4); listed with class ifset in the PARAM_FROZEN settings file (scenarios/ai_ci_link/param_frozen.jl)
    let tol = parse(Float64, get(ENV, "LINK_NOSHOCK_TOL", "1e-6")), gap = maximum(maxgap(p0.states[y], b.states[y], CORE) for y in ys[2:end])
        (isfinite(tol) && 0 < tol <= 1e-4) || error("LINK_NOSHOCK_TOL must lie in (0, 1e-4]")
        note("no-shock policy vs baseline to $(last(ys)): largest difference ", gap, tol > CHECK_TOL ? " (declared tolerance LINK_NOSHOCK_TOL=$tol)" : "")
        gap < tol || error("no-shock policy vs baseline to $(last(ys)) failed: $gap above $tol")
    end
    stopped(e) = e isa ErrorException && any(x -> occursin(x, e.msg), ("solve failed", "did not solve", "did not converge", "guard at -30%"))   # StickyWages supply guard (participation, hysteresis, skill loss)
    # RESUME_STOPPED=1: a run saved as stopped (solved_to before LAST_YEAR) is solved on
    # from its last solved year instead of skipped (run_policy! resume), e.g. with
    # DYN_STEPS=12 for the year that failed; off by default (the run is skipped).
    RESUME = get(ENV, "RESUME_STOPPED", "0") == "1"
    # POLICY_CHECKPOINT: after each solved year the path so far is saved as a partial entry
    # (partial=true), and a later run on the same file always resumes a partial entry through the
    # resume path above (killed runs only; a stopped run still needs RESUME_STOPPED). On by
    # default; POLICY_CHECKPOINT=0 turns it off. RareEarthNest rent_waste rows checkpoint too:
    # resume redoes rent_waste's after_solve! reset of γ (resume_data!), so a resumed path
    # matches an unbroken one
    CHECKPOINT = get(ENV, "POLICY_CHECKPOINT", "1") == "1"
    # REUSE_BASELINE=1: a short
    # entry (solved_to before LAST_YEAR) is never taken as finished; it is resumed from its last
    # solved year where resume works (CHECKPOINT on), else solved again from the start.
    REDO = get(ENV, "REUSE_BASELINE", "0") == "1"
    for key in runs
        prior = get(saved, Symbol(key), nothing)
        short = prior !== nothing && get(prior, :solved_to, LAST_YEAR) < LAST_YEAR
        # A resume matches an unbroken run only with the
        # modules' carried state (run.store: sticky wages' lag, switching, hysteresis); entries
        # without the carried state are solved again from the start (RESUME_STOPPED=1 still resumes them,
        # inexactly, with a note)
        exact = short && haskey(prior, :store)
        partial = short && get(prior, :partial, false)
        res = (short && ((exact && (RESUME || partial || (REDO && CHECKPOINT))) || (!exact && RESUME))) ? prior : nothing
        res !== nothing && !exact && note("$key: resumed without the modules' carried state: not exact")
        # the shock log keeps this key's rows up to the resumed year only (a fresh solve logs every year again)
        filter!(r -> r.scen != key || (res !== nothing && r.year <= res.solved_to), SHOCK_LOG)
        prior !== nothing && res === nothing && !(short && (REDO || partial)) && continue
        note("== $spec_name: $key ==", res === nothing ? "" : " (resumed from $(res.solved_to))")
        t1 = time()
        RR = Ref{Any}(nothing)   # the run (run_policy! run_ref), for its store and reports
        # the store and reports at the last solved year (a failed year's before_solve! has
        # already moved the store on, so a stopped entry takes this snapshot, not the live one)
        SNAP = Ref{Any}(res === nothing ? (; store=Dict{Symbol,Any}(), reports_sofar=NamedTuple[]) :
                        (; store=get(res, :store, Dict{Symbol,Any}()), reports_sofar=get(res, :reports_sofar, NamedTuple[])))
        solved = res === nothing ? Dict{Int,Dict{String,Any}}(FIRST_YEAR => deepcopy(b.states[FIRST_YEAR])) : Dict{Int,Dict{String,Any}}(y => s for (y, s) in res.policy)
        solved_rows = Ref(res === nothing ? NamedTuple[] : copy(res.rows))
        PREV_STATE[] = res === nothing ? nothing : solved[res.solved_to]
        # a resumed run's rows: the saved rows, then this run's after its first (resumed) year
        allrows(rows) = res === nothing ? copy(rows) : vcat(res.rows, filter(r -> r.year != res.solved_to, rows))
        function keep(m, year, rows)
            # The record and the checkpoint hold the year as solved, BEFORE after_solve! (run.states,
            # as an unbroken run records it): m.data here is after it (rent_waste has reset γ to g0).
            # resume_data! redoes after_solve!'s change on resume. PREV_STATE keeps m.data, so
            # unbroken paths are unchanged. A resumed run equals an unbroken run to about
            # 1e-11 relative (not bitwise: the solve after a load starts from a restored state).
            log_shock!(key, year, m.data, b.states[year]); solved[year] = deepcopy(RR[].states[year]); solved_rows[] = allrows(rows); PREV_STATE[] = deepcopy(m.data)
            SNAP[] = (; store=deepcopy(RR[].store), reports_sofar=copy(RR[].reports))
            if CHECKPOINT && year < LAST_YEAR
                saved[Symbol(key)] = (; policy=copy(solved), rows=solved_rows[], reports=NamedTuple[], solved_to=year, partial=true, SNAP[]...)
                save(); note("checkpoint: $key saved to $year")
            end
        end
        try
            p = run_policy!(spec, mc, cal, b; apply_shock=(m, year) -> (demography!(m, year); ai_shock!(m, key, year)), after_period=keep,
                resume=res === nothing ? nothing : res.policy, run_ref=RR,
                resume_store=res === nothing ? nothing : get(res, :store, nothing), resume_reports=res === nothing ? nothing : get(res, :reports_sofar, nothing))
            res === nothing || (p.rows = allrows(p.rows))
            saved[Symbol(key)] = (; policy=p.states, rows=p.rows, reports=p.reports, solved_to=LAST_YEAR,
                (IMPORT_ON ? (; imports=ai_import_report(at, mc, p; anchor=b.states[ANCHOR_YEAR])) : (;))...)
        catch e
            stopped(e) || rethrow()
            last_year = maximum(keys(solved))
            note("$key stopped: $(e.msg); keeping the path to $last_year")
            saved[Symbol(key)] = (; policy=solved, rows=solved_rows[], reports=NamedTuple[], solved_to=last_year,
                SNAP[]...,
                (IMPORT_ON ? (; imports=ai_import_report(at, mc, ModelRun(spec, :policy, solved_rows[], solved, NamedTuple[], Dict{Symbol,Any}(), b);
                                                         anchor=b.states[ANCHOR_YEAR])) : (;))...)
        end
        note("$key solved in ", round((time() - t1) / 60, digits=1), " min")
        save()
    end
end
println("DONE")
