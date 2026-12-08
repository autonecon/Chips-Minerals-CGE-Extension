# Critical minerals, chips and AI on one map: the run script of this repository. It
# sets up the AI model (scenarios/ai_economy/ai_model.jl) on the 23-region map, splits
# the minerals, magnets, chips and chipmaking tools out of their parent sectors, and adds
# the critical-inputs block (GTAP-modules/rare_earth_nest.jl, rare_earths_data.jl,
# tools_invest.jl).
#
#   bash reproduce/run.sh <run id>      one of the runs in reproduce/runs.tsv
#
# reproduce/run.sh sets a run's settings in the environment and calls this script through
# tools/run_row.sh. The settings are documented in docs/PARAMETERS.md and checked against
# the run's settings file (param_frozen.jl). The comments below document every option of
# this script, including optional features that no included run uses (docs/OPTIONS.md).
#
# Every setting of ai_model.jl works as there (its header). This wrapper only:
#   - sets the map to model_map_link.csv (beside this file): the critical-input block's
#     23 regions and its 15 goods sectors (the 16-sector map the rare-earth split file
#     is built on), with its single services sector split into the AI map's nine,
#     so AI's service detail is kept. 24 sectors.
#   - sets the AI inputs to files on that map (inputs/derived/), built outside the model
#     from the same detailed AI shock files as the AI model's own inputs.
#   - with CI_REE=1 (default), splits rare earths (ree, out of chm) and magnets (mag,
#     out of fmp) in memory and adds RareEarthNest after the AI modules. The new
#     activities (ree, mag and each dependent part a_re) take their parent sector's AI
#     task rows (AI_ACT_ALIAS; assumed: their workers face the same AI shock as the
#     sector they come from). CI_REE=0 gives the AI model alone on this map.
# Rare-earth settings (defaults in rare_earths_data.jl and rare_earth_nest.jl): REE_CUT (0 here: no cap), REE_TO (comma list; default the US bloc of the region map),
# REE_EPS (0.1), REE_EPS_LONG (0.5), REE_SIGM_LONG (2.0), REE_PHASE (3), REE_IDLE (0.01),
# REE_START (2025).
# With SPEC swe or swqe (GTAP-E) the rare-earth nest is built inside GTAP-E's non-energy
# intermediate nest (RareEarthNest with_gtape); swq is swqe without GTAP-E.
# PHASE_IN is not available on this map (there is no phase-in task file for it).
#
# Chips (CI_CHIPS=1, needs CI_REE=1): chips join the block, so rare earths, gallium and
# chips reach AI through the data: chips feed into AI and rare earths feed into chips.
#   - the split adds logic chips (icl) and memory chips (icm) out of electronics (elc),
#     and gallium, germanium and antimony (ga, ge, sb) out of non-ferrous metals, from
#     the chips split file in inputs/derived/ (built outside the model):
#     BACI 2022 trade, chip buyers from national input-output tables, gallium into logic chips in USGS's end-use shares. What chip makers buy
#     (rare earths, magnets, gallium, the other chip) is measured content
#     (rare_earths_data.jl).
#   - AI tasks buy chips (AiTasks hardware): a share AI_CHIP_SHARE of an AI task's cost
#     is chips, bought through the ICT services sector of its region (the chip buyer in
#     the input-output tables that holds data centres and cloud services), the rest
#     capital and electricity. Default 0.576 (the runs use 0.558 = 0.6 x (1 - ELY_SHARE
#     0.07); docs/PARAMETERS.md): chips are 50-70% of an AI data centre's capital
#     spending (SIA 2026, p. 9), midpoint 0.6, applied to the non-electricity part.
#     AI_CHIP_MEM: memory's share of those chips. Default "data", the ICT sector's memory
#     share of its own chip purchases in the split file (about 0.13; accelerators are
#     traded as processors with their memory inside, which reaches AI through logic
#     chips' memory purchases). The runs use 0.6342, memory's share of AI chip component
#     cost, with AI_CHIP_MEM_NET=1 (Somala 2026; docs/PARAMETERS.md). Japan's table has no direct ICT chip purchases;
#     the split file gives its ICT the mean ICT share of the other four tables.
#   - caps: LINK_CAPS="name:good:sources:destinations:cut;..." (sources and destinations
#     dash lists of regions, or US_BLOC, CN_BLOC (China, Russia, other cn_bloc), ALL), each a
#     pooled cap with its own wedge, phased in from REE_START over REE_PHASE years;
#     LINK_START="name,name:year;..." starts the named caps in a later year instead.
#     An optional sixth field names the buyers ("name:good:src:dst:cut:act-act", or
#     DENIAL = the chip plants ica, icl, icm (never the toolmakers tol), and the AI
#     hardware host ict): the cap then binds only on those activities' purchases in the
#     destinations (RareEarthNest block_buyers); without it, all buyers.
#     Without LINK_CAPS, REE_CUT caps every critical good from China to REE_TO.
#   - buyers' ε (REE_EPS 0.1 rising to REE_EPS_LONG 0.5) is one nest for all critical
#     goods; chip and magnet makers' content is fixed. Chips' sourcing σM by default
#     follows the rare-earth path (0.76 rising to 2.0, the sourcing path for all critical
#     goods (REE_SIGM_LONG)); the runs set flat values for chips (CHIP_SIGMA,
#     REE_SIGM_GOODS; docs/PARAMETERS.md); gallium, germanium and antimony 8.4 flat.
# With REE_CUT > 0 the cut is in every policy run (the baseline always has an open cap),
# so each AI scenario is AI plus the cut; RUNS=no_ai gives the cut alone (AI levers at
# their no-AI values, LINK_NO_AI), and a CI_REE=1 REE_CUT=0 file gives AI alone with the
# same data split. Scenario minus baseline in each year, as ai_model.jl.
#
# Split files: only the split files of the central runs are included in inputs/derived
# (gtaprd_split_r23.csv, rebuild/ga_reg/... with its split_accepted/ lists, and
# rebuild/rb_set/..._parts.csv). The other split variants named by options in this file
# are built outside the model and not included.
LINK_NO_AI = true
const LINK_DIR = @__DIR__
const LINK_DERIVED = get(ENV, "LINK_DERIVED_TEST", "inputs/derived")
include(joinpath(LINK_DIR, "param_frozen.jl")); param_frozen_check()   # PARAM_FROZEN: checks the run's settings against one fixed parameter set (off when unset)
get!(ENV, "MAP", joinpath(LINK_DIR, "model_map_link.csv"))
get!(ENV, "SHOCKS", joinpath(LINK_DERIVED, get(ENV, "TASKS", "0") == "1" ? "model_tasks_link_sector.csv.gz" : "model_shocks_link_sector.csv.gz"))
haskey(ENV, "PHASE_IN") && error("run_link.jl: PHASE_IN is not built on the link map")
const CI_REE = get(ENV, "CI_REE", "1") == "1"
CI_REE || for k in ("LINK_MU_STEP", "LINK_CAP_PATH", "LINK_STOCKS", "AI_MEM_FROM", "LINK_TARIFF", "LINK_TARIFF_FROM", "LINK_TARIFF_BASE", "AI_EQUIP_MIX", "AI_EQUIP_R", "CI_CHIPS", "CHIP_ADV", "CHIP_ADV_ICT", "LINK_CAPS", "LINK_TAX", "LINK_CAP_REF", "CHIP_LAG", "CHIP_TOOLS", "CHIP_LOSS", "CHIP_PACE", "CHIP_PACE_REG", "CHIP_ROUTE", "AI_CHIP_LIFE", "AI_CHIP_SHARE", "AI_CHIP_MEM", "AI_CHIP_FAB", "AI_CHIP_INHERIT", "CHIP_PACE_START", "CHIP_PREMIUM_TO", "CHIP_CAP", "LINK_TAX_TO", "CHIP_TOOLS_SHARE", "CHIP_PACE_CAPACITY", "CHIP_PACE_FLOOR", "CHIP_SIGMA_ICA", "CHIP_HOME_SHIFT", "CHIP_HOME_LEARN", "CHIP_PACE_FLOOR_FREE", "CHIP_SPLIT", "AI_CHIP_MEM_NET", "AI_CHIP_MARGIN_TO", "CHIP_PACE_BASE", "CHIP_SHRINK", "CHIP_TOOLS_S", "CHIP_TOOLS_MOVE", "CHIP_PREMIUM_OWN", "AI_CHIP_MARGIN_MU", "REE_DEP", "TOOLS_SPLIT", "CHIP_TOOLS_LINK", "CHIP_TOOLS_CUT", "CHIP_TOOLS_RECV", "CHIP_CATCHUP", "LINK_DENY", "CHIP_TOOLS_REF", "CHIP_TOOLS_MOVE_ALL", "CHIP_TOOLS_S_REG", "CHIP_TOOLS_INV_SIGMA", "CHIP_OWNUSE", "CHIP_MINFIX", "AI_HBM_LOG", "CHIP_EFF", "CHIP_HOME_SIGMA", "CHIP_HOME_LEARN_ENDO", "CHIP_YW", "LINK_STOCKS_CARRY", "CHIP_YW_FILE", "LINK_THRIFT", "CHIP_MT", "CHIP_COST", "CHIP_HOME_CAP", "CHIP_ADV_NORM", "TOOLS_COST", "CHIP_CELL_SWAP", "CHIP_ADV_LOOK", "CHIP_OWN_TABLE", "CHIP_FEED_V2", "REE_FEED_POOL", "CHIP_COST_V2", "CHIP_COST_FILL", "CHIP_BASE", "LINK_THRIFT_ETA", "LINK_RENT_EXPORTER", "CHIP_CAPFLOOR", "CHIP_YTUSE", "CHIP_ICMB", "CHIP_ICMB_SIGMA", "REE_ALLOC", "REE_ALLOC_REF", "CHIP_PACE_PATH", "LINK_REROUTE", "REE_CAP_PATH_HARD", "CHIP_DECAY", "CHIP_PREMIUM_KEEP", "LINK_CAPS_STACK", "LINK_BUYER_CUT_TOTAL", "CHIP_GA_REG", "LINK_THRIFT_CAP", "LINK_THRIFT_BUYERS", "LINK_REROUTE_GROW", "LINK_SUBCAP", "LINK_SUBCAP_START", "LINK_SUBCAP_YEARS", "LINK_SUBCAP_K", "LINK_CAP_HYBRID_K", "LINK_SUBCAP_ONESIDED", "LINK_PMAX", "LINK_PMAX_K", "LINK_SUBCAP_MINSHARE")
    haskey(ENV, k) && error("$k needs CI_REE=1 (the critical-input block)")
end
if CI_REE
    # with GTAP-E (SPEC swe, swqe) the rare-earth nest sits inside GTAP-E's non-energy
    # intermediate nest (RareEarthNest with_gtape, rare_earth_nest.jl header)
    const REE_WITH_GTAPE = get(ENV, "SPEC", "rd") in ("swe", "swqe", "rde")
    # SPEC=static (the static counterpart of the dynamic runs): one solve of the
    # STATIC_YEAR shocks on the 2022 data base, the caps set in the shock (re_static_cap!,
    # STATIC_SHOCK! below) at their full cut. Year-based switches are refused, not ignored:
    # phasing, stocks and sequencing (one step), the capref files (by year; with AI the
    # reference is the run's own AI-alone static solve, STATIC_REF), the equipment-to-capacity
    # chain and home build (capacity paths), denial taxes (from a year) and the premium-wasted
    # case. The output ceilings are out of reach in a static run (no capacity path), so chip
    # makers expand freely; CHIP_LOSS becomes a ceiling at (1 - share) x the reference output.
    const LINK_STATIC = get(ENV, "SPEC", "rd") == "static"
    if LINK_STATIC
        for k in ("LINK_CAP_REF", "LINK_CAP_PATH", "LINK_STOCKS", "LINK_STOCKS_CARRY", "LINK_THRIFT", "LINK_THRIFT_ETA", "LINK_START", "LINK_DENY", "LINK_TAX", "CHIP_TOOLS_LINK", "CHIP_TOOLS_CUT",
                  "CHIP_TOOLS_REF", "CHIP_TOOLS_MOVE", "CHIP_TOOLS_RECV", "CHIP_TOOLS_S_REG", "CHIP_TOOLS_INV_SIGMA", "CHIP_PACE_FLOOR", "CHIP_HOME_SHIFT", "CHIP_HOME_LEARN", "CHIP_HOME_LEARN_ENDO", "CHIP_PACE_PATH")
            haskey(ENV, k) && error("SPEC=static: $k acts by year and is not built for a static run")
        end
        get(ENV, "REE_RENT_WASTE", "0") == "0" || error("SPEC=static: REE_RENT_WASTE is not built for a static run")
    end
    # STATIC_BLEND="ica:0.35,icm:0.35" (static, AI runs): today's rules on these goods, as
    # make_capref_blend.jl with k 0: the reference flow is base + (1 - c) x max(0, AI-alone - base)
    # on every route (c of the AI-driven extra trade blocked), with LINK_CAPS cuts of 0.001
    # (the token) on blocks of these goods. Other goods' caps are measured on the AI-alone flow.
    get(ENV, "STATIC_LONG", "0") in ("0", "1") || error("STATIC_LONG is 0 or 1")
    get(ENV, "STATIC_LONG", "0") == "1" && !LINK_STATIC && error("STATIC_LONG is for SPEC=static (dynamic runs follow the ε and σM paths)")
    const STATIC_BLEND = let out = Dict{String,Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "STATIC_BLEND", ""), ",")))
            LINK_STATIC || error("STATIC_BLEND is for SPEC=static")
            q = split(x, ":"); length(q) == 2 || error("STATIC_BLEND: $x is not good:c")
            c = parse(Float64, q[2]); 0 < c <= 1 || error("STATIC_BLEND: c must be in (0, 1]")
            out[String(q[1])] = c
        end
        isempty(out) || !("no_ai" in split(get(ENV, "RUNS", ""), ",")) || error("STATIC_BLEND blends the AI-driven trade: not with RUNS=no_ai (use plain cuts)")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_sblend" * join(sort(["$(g)$(c)" for (g, c) in out]), "-"))
        out
    end
    # Only these rare-earth settings are wired here; any other REE_* (REE_BLOCKS,
    # REE_SPLIT, REE_RAMP_DELAY ...) is refused rather than ignored.
    # REE_FEED="ree,k": the feedstock link of rare_earths_data.jl
    # (`feed`: rare-earth makers buy rare earths as their material, k x min(1, imports /
    # output) of their output, pool 0.5 and floor 0.03 by default);
    # the fed good joins the fixed-content buyers. REE_EPS_YEAR / REE_SIGM_YEAR: the
    # years buyers' ε and sourcing σM reach their long-run values (module defaults 2032,
    # 2033, set for a 2025 start; a 2027 start with the same seven- and eight-year ramps
    # takes 2034 and 2035).
    # REE_RAMP_DELAY=<years> (sequenced restrictions): buyers' ε and sourcing
    # σM hold their first-year values this many years longer (RareEarthNest ramp_delay),
    # so a cut that starts later (LINK_START) meets buyers who have not yet adapted; e.g.
    # 2 with REE_START=2027 for a rare-earth cut from 2029.
    const CI_CHIPS = get(ENV, "CI_CHIPS", "0") == "1"
    const REE_SETTINGS = ["REE_CUT" => "0", "REE_TO" => "", "REE_EPS" => "0.1", "REE_EPS_LONG" => "0.5", "REE_SIGM_LONG" => "2.0",
        "REE_PHASE" => "3", "REE_IDLE" => "0.01", "REE_START" => "2025", "REE_FEED" => "", "REE_EPS_YEAR" => "2032", "REE_SIGM_YEAR" => "2033", "REE_RAMP_DELAY" => "0", "REE_DEP" => "", "REE_DEP_TAKE" => "", "REE_DEP_FIXED" => "0", "REE_RENT_WASTE" => "0", "REE_CURVE" => "", "REE_CURVE_FROM" => "0",
        "REE_CAP_PATH" => "", "REE_CAP_PATH_REF" => "", "REE_CAP_PATH_K" => "0.01", "REE_CAP_PATH_K_GOODS" => "", "REE_CAP_PATH_K2" => "0.5", "REE_CAP_PATH_K2_GOODS" => "", "REE_CAP_PATH_HARD" => "", "REE_CAP_PATH_HARD_TO_CURVE" => "0", "REE_CAP_PATH_BASE" => "2025", "REE_DEP_SIGMA_OUT" => "1", "REE_FEED_POOL" => "0.5",
        "REE_SIGM_GOODS" => "", "REE_EPS_GOODS" => "", "REE_EPS_SHAPE" => "linear", "REE_SUPPLY_ETA" => ""]
    # REE_EPS_GOODS "good:short:long,...": a buyers' ε per good, the
    # first-year (short-run) value rising in a straight line to the long run in REE_EPS_YEAR,
    # flat after (RareEarthNest eps_goods: the buyer nest becomes CRESH); the other goods, the
    # rest of the inputs and the fixed-content makers are unchanged. REE_SIGM_GOODS and
    # REE_EPS_GOODS are tagged by the first 8 hex of their value's SHA-256 (long lists).
    # REE_ALLOC, REE_ALLOC_REF: read and tagged further down (OUT_TAG _al<rule>, _aref<sha6>), not in this table
    # REE_CAP_PATH_REG and REE_CAP_PATH_REAL tag themselves where they are read (_cpreg<sha8>, _cpreal)
    let unknown = [k for k in keys(ENV) if startswith(k, "REE_") && !(k in first.(REE_SETTINGS)) && !(k in ("REE_ALLOC", "REE_ALLOC_REF", "REE_CAP_PATH_REG", "REE_CAP_PATH_REAL"))]
        isempty(unknown) || error("run_link.jl does not support ", join(sort(unknown), ", "), ": unset them (supported: ", join(first.(REE_SETTINGS), ", "), ")")
    end
    # every setting off its default goes into the file name, so a run never resumes
    # into a file solved with other rare-earth settings
    using HeaderArrayFile, NamedArrays, SHA
    # (REE_CAP_PATH, REE_CAP_PATH_REF, files: the first 8 hex of its content's SHA-256)
    ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_ree" * join(["_" * lowercase(replace(k, "REE_" => "")) *
        (k in ("REE_CAP_PATH", "REE_CAP_PATH_REF") ? bytes2hex(sha256(read(ENV[k])))[1:8] :
         (k in ("REE_SIGM_GOODS", "REE_EPS_GOODS") || (k == "REE_DEP" && occursin("@", ENV[k]))) ? bytes2hex(sha256(ENV[k]))[1:8] :   # per-mineral REE_DEP: too long for a file name
         replace(ENV[k], "," => "-", ":" => ""))
        for (k, d) in REE_SETTINGS if haskey(ENV, k) && ENV[k] != d]) *
        (haskey(ENV, "REGIONS_CSV") && !haskey(ENV, "REE_TO") ? "_to" * first(splitext(basename(ENV["REGIONS_CSV"]))) : "")
    include(joinpath(LINK_DIR, "..", "..", "GTAP-modules", "rare_earths_data.jl"))
    include(joinpath(LINK_DIR, "ref_tag.jl"))
    include(joinpath(LINK_DIR, "split_gate.jl"))
    include(joinpath(LINK_DIR, "icmb_split.jl"))
    link_ref_tag(; path=true, alloc=false) = link_ref_tag(LINK_SPLIT_FILE; path, alloc)
    # chips are carved first (memory, then logic), so that the rare-earth and magnet
    # makers' columns, and logic chips' own, are built after the goods they buy are out
    # of their parents
    # CHIP_ADV=1 (needs CHIP_ROUTE=world): advanced logic chips
    # (ica, the leading-edge nodes AI accelerators are made on) apart from mature logic
    # (icl), from the ..._world_adv.csv split file (built outside the model; its node
    # shares are an assumption (no published capacity split by node)). AI's logic chips are
    # advanced; CHIP_SIGMA then applies to mature logic and memory only, and advanced
    # logic keeps the hard-to-switch critical-good settings (no other maker can supply
    # it). Controls and taxes can then name ica alone.
    const CHIP_ADV = get(ENV, "CHIP_ADV", "0") == "1"
    CHIP_ADV && !(CI_CHIPS && get(ENV, "CHIP_ROUTE", "table") == "world") && error("CHIP_ADV=1 needs CI_CHIPS=1 and CHIP_ROUTE=world")
    haskey(ENV, "CHIP_ADV_ICT") && !CHIP_ADV && error("CHIP_ADV_ICT needs CHIP_ADV=1")
    # CHIP_ADV_NORM=1 (off by default):
    # the file set ..._advn... (built outside the model: buyers' advanced logic adds up to the
    # route-cut pools). With it every run passes the split gate
    # (split_gate.jl: ree_split's clips and file-vs-base gaps print in the log and stop the run
    # unless the gap is on the file's allowed-gap list in split_accepted/, each gap listed with
    # its reason) and must carry the feedstock link (REE_FEED, all of
    # LINK_FEED_REQUIRED). CHIP_COST reads only this set.
    get(ENV, "CHIP_ADV_NORM", "0") in ("0", "1") || error("CHIP_ADV_NORM must be 0 or 1")
    const CHIP_ADV_NORM = get(ENV, "CHIP_ADV_NORM", "0") == "1"
    CHIP_ADV_NORM && !CHIP_ADV && error("CHIP_ADV_NORM needs CHIP_ADV=1")
    haskey(ENV, "CHIP_ADV_ICT") && CHIP_ADV_NORM && error("CHIP_ADV_ICT has no _advn file")
    # CHIP_CELL_SWAP=1 (off by default): where a firm buyer's
    # imported-parent cell cannot hold the file's imports of a carved good (Japan's magnet makers'
    # rare earths), ree_split swaps
    # imported parent from the region's largest other importers of the parent for the same basic
    # value of home parent (ree_split cell_swap; markets, purchaser-price columns and total tax kept).
    get(ENV, "CHIP_CELL_SWAP", "0") in ("0", "1") || error("CHIP_CELL_SWAP must be 0 or 1")
    const CHIP_CELL_SWAP = get(ENV, "CHIP_CELL_SWAP", "0") == "1"
    CHIP_CELL_SWAP && !CHIP_ADV_NORM && error("CHIP_CELL_SWAP needs CHIP_ADV_NORM=1 (the _advn file set)")
    # CHIP_ADV_LOOK=<N> (off by default):
    # advanced logic shipped through the hubs is booked as Taiwanese and Korean exports, up to N%
    # of each hub route (files ..._advl<N>..., built outside the model).
    # Settings: 50 central (an assumption; no source), 98 the upper
    # bound; unset = as customs records (..._advn..., the low case).
    const CHIP_ADV_LOOK = get(ENV, "CHIP_ADV_LOOK", "")
    (isempty(CHIP_ADV_LOOK) || (all(isdigit, CHIP_ADV_LOOK) && 1 <= parse(Int, CHIP_ADV_LOOK) <= 98)) || error("CHIP_ADV_LOOK must be a whole percent, 1-98")
    !isempty(CHIP_ADV_LOOK) && !CHIP_ADV_NORM && error("CHIP_ADV_LOOK needs CHIP_ADV_NORM=1")
    # Lines that name icm carry an "ICMB:" marker that icmb_lists_check reads (with CHIP_ICMB=1).
    const CHIP_GOODS = CHIP_ADV ? ["ica", "icl", "icm"] : ["icl", "icm"]   # ICMB: out (as activities: pace, shrink, tools rule, premium act on own fab icm only)
    const AI_LOGIC = CHIP_ADV ? "ica" : "icl"
    # TOOLS_SPLIT=1 (default off): chipmaking tools (tol,
    # HS 8486 less 848630) carved out of machinery, bought by investment, magnets at fixed
    # content; the split file <file>_tol.csv (built outside the model). Changes the baseline.
    const TOOLS_SPLIT = get(ENV, "TOOLS_SPLIT", "0") == "1"
    get(ENV, "TOOLS_SPLIT", "0") in ("0", "1") || error("TOOLS_SPLIT must be 0 or 1")
    TOOLS_SPLIT && !CI_CHIPS && error("TOOLS_SPLIT needs CI_CHIPS=1")
    # CHIP_YW=1 (off by default): yttrium (yt,
    # out of the rare earths, parent chm) and tungsten (w, out of nfm) as their own goods, from the
    # split file <file>_yw.csv (built outside the model).
    # Unset: yttrium and tungsten stay inside their parent goods.
    const CHIP_YW = get(ENV, "CHIP_YW", "0") == "1"
    get(ENV, "CHIP_YW", "0") in ("0", "1") || error("CHIP_YW must be 0 or 1")
    CHIP_YW && !(CI_CHIPS && TOOLS_SPLIT && get(ENV, "CHIP_OWNUSE", "0") == "1" && get(ENV, "CHIP_MINFIX", "0") == "1") && error("CHIP_YW needs CI_CHIPS=1, TOOLS_SPLIT=1, CHIP_OWNUSE=1 and CHIP_MINFIX=1 (it is built on the split file made with those two, file suffix _own..._cmp)")
    # CHIP_YW_FILE: which yw split
    # file is read, as <file>_yw<CHIP_YW_FILE>.csv; unset = <file>_yw.csv. "2" pins US and Japan
    # yttrium and gives toolmakers their own magnet rows (100 t); "2_tm50",
    # "2_tm200", "2_tminh" are its toolmakers' magnet cases (50 t, 200 t, machinery's inherited mix)
    const CHIP_YW_FILE = strip(get(ENV, "CHIP_YW_FILE", ""))
    isempty(CHIP_YW_FILE) || (CHIP_YW && occursin(r"^[A-Za-z0-9_]+$", CHIP_YW_FILE)) || error("CHIP_YW_FILE needs CHIP_YW=1 and letters, digits or _ only")
    # CHIP_MT=1: the split file built with CHIP_OWNUSE=1 and CHIP_MINFIX=1 (file suffix
    # _own..._cmp), as <file>_mt.csv (built outside the model), with magnet
    # re-exports looked through to the country of origin, and the antimony, germanium and
    # tungsten codes that map to chemicals carved out of chm. With CHIP_YW the files with
    # the same treatment are CHIP_YW_FILE=3 (and 3_tm50, 3_tm200).
    # CHIP_MT=jpnse: sensitivity file <file>_mt_jpnse.csv, Japan's magnet purchases from
    # South-East Asia (asia_cn, asia_us, vnm, idn) not looked through
    const CHIP_MT_RAW = strip(get(ENV, "CHIP_MT", "0"))
    CHIP_MT_RAW in ("0", "1", "jpnse") || error("CHIP_MT must be 0, 1 or jpnse")
    const CHIP_MT = CHIP_MT_RAW != "0"
    const CHIP_MT_SUFFIX = CHIP_MT_RAW == "1" ? "_mt" : CHIP_MT_RAW == "jpnse" ? "_mt_jpnse" : ""
    # CHIP_COST=1 (off by default): the split file's _cc variant (built outside the model), whose "cost"
    # rows give the chip makers' cost shares outside their own commodity by region, from
    # national semiconductor columns (BEA 2017 334413, Japan 2015 3211, Korea 2020 3101+3102,
    # Taiwan 2021 076, China 2020 39092; other regions the mean of the five, an assumption).
    # ree_split re-mixes each chip maker's column to them; without it a maker keeps
    # electronics' column. The file's digest differs, so every reference file must be
    # built on the same file.
    get(ENV, "CHIP_COST", "0") in ("0", "1") || error("CHIP_COST must be 0 or 1")
    const CHIP_COST = get(ENV, "CHIP_COST", "0") == "1"
    # CHIP_COST_V2=1 (off by default): the chip makers'
    # cost re-mix places icl, icm, ica jointly with no spill between cost groups; what cannot reach
    # the table keeps the parent's mix (ree_split cost_v2); every maker's nine cost groups are checked
    # against the table (cost_gate!, strict). Run tag _cm2.
    get(ENV, "CHIP_COST_V2", "0") in ("0", "1") || error("CHIP_COST_V2 must be 0 or 1")
    const CHIP_COST_V2 = get(ENV, "CHIP_COST_V2", "0") == "1"
    CHIP_COST_V2 && !CHIP_COST && error("CHIP_COST_V2 needs CHIP_COST=1")
    # CHIP_COST_FILL=table|parent (with CHIP_COST_V2): where a short cost group's shortfall goes: in the
    # table's proportions, electronics last (default), or the parent's own proportions.
    # Non-default in the tag (_cm2p).
    const CHIP_COST_FILL = get(ENV, "CHIP_COST_FILL", "table")
    CHIP_COST_FILL in ("parent", "table") || error("CHIP_COST_FILL must be parent or table")
    haskey(ENV, "CHIP_COST_FILL") && !CHIP_COST_V2 && error("CHIP_COST_FILL needs CHIP_COST_V2=1")
    CHIP_MT && (CHIP_YW || !(CI_CHIPS && TOOLS_SPLIT && get(ENV, "CHIP_OWNUSE", "0") == "1" && get(ENV, "CHIP_MINFIX", "0") == "1")) && error("CHIP_MT needs CI_CHIPS=1, TOOLS_SPLIT=1, CHIP_OWNUSE=1 and CHIP_MINFIX=1 (the split file with suffix _own..._cmp) and not CHIP_YW (use CHIP_YW_FILE=3)")
    const YW_GOODS = CHIP_YW ? ["yt", "w"] : String[]
    const MINERALS = vcat(["ree", "mag", "ga", "ge", "sb"], YW_GOODS)
    const LINK_GOODS = CI_CHIPS ? [(CHIP_ADV ? ["icm" => "elc", "ica" => "elc", "icl" => "elc"] : ["icm" => "elc", "icl" => "elc"]); REE_GOODS_DEFAULT; ["ga" => "nfm", "ge" => "nfm", "sb" => "nfm"]; (TOOLS_SPLIT ? ["tol" => "mach"] : Pair{String,String}[]); (CHIP_YW ? ["yt" => "chm", "w" => "nfm"] : Pair{String,String}[])] : REE_GOODS_DEFAULT   # ICMB: good
    # chip capacity (CHIP_CAP; default curve, the runs use pace; docs/PARAMETERS.md):
    # curve = chip makers' capacity follows GTAP-RD's
    # natural-resource supply curve (elasticity 0.5 against the base) in every run, so the
    # AI rollout's chip demand raises capacity as chip rents rise; free = no fixed
    # capacity, makers expand as the electronics industry does (upper bound); fixed = the
    # no-AI baseline's capacity in policy runs, as rare earths' (memory prices rise more
    # than thirtyfold by 2027 under the AI path)
    # lag = capacity that takes time to build: each year chip
    # makers close a share a of the gap to a long-run supply curve of elasticity κL
    # (RareEarthNest lag_goods), CHIP_LAG="a,κL", default 0.25,5: a mean lag of three
    # years, between the 682 days from construction start to production of the average
    # fab (CSET, VerWey 2021, No Permits, No Fabs, 1990-2020), the 28 to 32 months to
    # volume production in East Asia (McKinsey, Ramping up at warp speed) and the three
    # to four years from investment decision to first wafer at the leading edge; κL 5
    # is an assumption (chip capacity is reproducible, so the long-run curve is flat
    # next to a natural resource's 0.5; free capacity is the limit).
    # pace = chip makers
    # expand like the electronics industry, paying for the capital and labour, but a
    # region's chip output can grow at most CHIP_PACE a year (RareEarthNest pace_goods;
    # a scarcity premium opens when the ceiling binds). Default 0.14: SEMI's 300mm Fab
    # Outlook (June 2025) projects capacity at 7 nm and below growing 14% a year to 2028
    # (15% in 2025), all capacity 7% a year; ranges 0.07 and 0.20. lag is a diagnostic
    # form only: its capacity is an endowment that grows free of cost, and with κL 5 it
    # gives a larger AI gain than free capacity.
    const CHIP_CAP = get(ENV, "CHIP_CAP", "curve")
    CHIP_CAP in ("curve", "free", "fixed", "lag", "pace") || error("CHIP_CAP must be curve, free, fixed, lag or pace")
    # CHIP_PACE is one rate for every chip, or "good:rate,good:rate"
    # (14% is SEMI's rate for 7 nm and below only; all capacity grows 7% a year. The runs
    # use ica:0.14,icl:0.07,icm:0.14, memory at 14% an assumption; docs/PARAMETERS.md).
    const CHIP_PACE_STR = get(ENV, "CHIP_PACE", "0.14")
    const CHIP_PACE = let q = split(CHIP_PACE_STR, ",")
        d = occursin(":", CHIP_PACE_STR) ? Dict(String(strip(first(split(x, ":")))) => parse(Float64, last(split(x, ":"))) for x in q) :
            Dict(g => parse(Float64, CHIP_PACE_STR) for g in CHIP_GOODS)
        (CHIP_CAP != "pace" || sort(collect(keys(d))) == sort(CHIP_GOODS)) || error("CHIP_PACE must name every chip good: $(join(CHIP_GOODS, ", "))")
        all(>(0), values(d)) || error("CHIP_PACE must be positive")
        d
    end
    haskey(ENV, "CHIP_PACE") && CHIP_CAP != "pace" && error("CHIP_PACE needs CHIP_CAP=pace")
    # CHIP_PACE_REG="good:region:rate,..." (sensitivity; off by default): the
    # growth ceiling of that chip in that region alone, in place of CHIP_PACE's rate for the
    # good (RareEarthNest pace_goods_reg). Example: China's mature logic at 0.14 (SEMI World
    # Fab Forecast, June 2024: China's total capacity about +15% in 2024 and +14% in 2025)
    # against 0.07 for all capacity elsewhere. It changes the no-control pair too: set it on both.
    const CHIP_PACE_REG = let s = get(ENV, "CHIP_PACE_REG", "")
        d = Dict{Tuple{String,String},Float64}()
        for x in filter(!isempty, strip.(split(s, ",")))
            p = split(x, ":"); length(p) == 3 || error("CHIP_PACE_REG: each entry is good:region:rate, got $x")
            g, r, v = String(p[1]), String(p[2]), parse(Float64, p[3])
            haskey(CHIP_PACE, g) || error("CHIP_PACE_REG: $g is not a CHIP_PACE good")
            v > 0 || error("CHIP_PACE_REG: rate must be positive")
            d[(g, r)] = v
        end
        isempty(d) || CHIP_CAP == "pace" || error("CHIP_PACE_REG needs CHIP_CAP=pace")
        d
    end
    # CHIP_PACE_START=<year>: the ceiling's first
    # year; 2026, the AI path's anchor year, so the anchor's jump in chip demand meets the
    # capacity installed (default REE_START, the first year of the restrictions).
    const CHIP_PACE_START = parse(Int, get(ENV, "CHIP_PACE_START", "0"))
    haskey(ENV, "CHIP_PACE_START") && CHIP_CAP != "pace" && error("CHIP_PACE_START needs CHIP_CAP=pace")
    # CHIP_TOOLS="regions:year:s" (needs CHIP_CAP=lag or pace, where it scales
    # the yearly growth ceiling; regions a dash list or
    # US_BLOC / CN_BLOC): controls on chipmaking equipment. From that year the regions'
    # chip makers expand capacity only at the share s of the normal pace (RareEarthNest
    # lag_limit), s = the share of their chipmaking equipment made at home. For China:
    # 23.2% in 2025 (Yole Group 2026). No included run uses CHIP_TOOLS (they use
    # CHIP_TOOLS_LINK and CHIP_TOOLS_CUT; docs/PARAMETERS.md). Policy runs only; the cut alone (no_ai) has it too.
    const CHIP_TOOLS = get(ENV, "CHIP_TOOLS", "")
    const CHIP_LAG = let q = tryparse.(Float64, split(get(ENV, "CHIP_LAG", "0.25,5"), ","))
        (length(q) == 2 && all(!isnothing, q) && 0 < q[1] <= 1 && q[2] > 0) || error("CHIP_LAG needs a,κL with 0 < a <= 1 and κL > 0")
        haskey(ENV, "CHIP_LAG") && CHIP_CAP != "lag" && error("CHIP_LAG needs CHIP_CAP=lag")
        (q[1], q[2])
    end
    # chipmaking tools (TOOLS_SPLIT) are made with capital and labour like the parent machinery
    # (`free`), in every setting, not held at the no-AI baseline's capacity in policy runs.
    # On the natural-resource supply curve their baseline price would rise about 20% by 2030,
    # and no source supports such a curve for tools.
    const LINK_FREE = [CI_CHIPS && CHIP_CAP in ("free", "pace") ? CHIP_GOODS : String[]; (CI_CHIPS && get(ENV, "TOOLS_SPLIT", "0") == "1") ? ["tol"] : String[]]
    # REE_CURVE="ree,mag,ga,ge,sb" (a mitigation case: the West better at
    # sourcing critical minerals; off by default): in a policy run these goods' makers' capacity
    # stays on its supply curve (GTAP-RD's natural-resource supply elasticity, 0.5) instead of
    # being held at the baseline's, so makers outside China expand when a cap raises the price
    # (RareEarthNest curve_goods; a baseline run is on the curve already, so it is unchanged).
    const REE_CURVE_GOODS = let v = filter(!isempty, strip.(split(get(ENV, "REE_CURVE", ""), ",")))
        all(in(MINERALS), v) || error("REE_CURVE: goods must be among $(join(MINERALS, ", "))")
        String.(v)
    end
    # REE_CURVE_FROM=<year> (off by default = 0): the
    # REE_CURVE goods' makers stay at the baseline's capacity before that year and join their
    # supply curve from it (RareEarthNest curve_from): a delay in building capacity outside China
    # (e.g. 2029 = two years after a 2027 cut). A step, not a gradual ramp: from the year the
    # curve applies in full at GTAP-RD's natural-resource elasticity (0.5).
    # Per good (e.g. for a retaliation ladder): REE_CURVE_FROM="ree:2032,mag:2032,sb:2032,ga:2029,ge:2029"
    # gives each listed good its own year (a good not listed joins from the start).
    const REE_CURVE_FROM, REE_CURVE_FROM_GOODS = let v = strip(get(ENV, "REE_CURVE_FROM", "0"))
        d = Dict{String,Int}()
        if occursin(":", v)
            for x in split(v, ",")
                q = strip.(split(x, ":")); length(q) == 2 || error("REE_CURVE_FROM: $x is not good:year")
                q[1] in REE_CURVE_GOODS || error("REE_CURVE_FROM: $(q[1]) is not in REE_CURVE")
                haskey(d, q[1]) && error("REE_CURVE_FROM: $(q[1]) twice")
                d[String(q[1])] = parse(Int, q[2])
            end
            (0, d)
        else
            (parse(Int, v), d)
        end
    end
    all(y -> 2023 <= y <= 2040, values(REE_CURVE_FROM_GOODS)) || error("REE_CURVE_FROM: years must be in 2023-2040")
    REE_CURVE_FROM == 0 || (!isempty(REE_CURVE_GOODS) && 2023 <= REE_CURVE_FROM <= 2040) || error("REE_CURVE_FROM needs REE_CURVE and a year in 2023-2040")
    # REE_CAP_PATH=<file> (capacity build-out outside China; off by default):
    # rows "good,year,index" ('#' comments, one header line "good,year,index"), an output path
    # for the good's makers outside China as an index on the baseline's output in
    # REE_CAP_PATH_BASE (2025), linear between the points (RareEarthNest out_path). In a policy
    # run from REE_START output above max(path, the baseline's output of the year) costs a premium
    # on the makers' output tax at elasticity REE_CAP_PATH_K (0.01, steep); for an REE_CURVE good
    # from its REE_CURVE_FROM year at REE_CAP_PATH_K2 (0.5, the natural-resource curve) instead.
    # Goods not in the file have no output path.
    const REE_CAP_PATH = let p = strip(get(ENV, "REE_CAP_PATH", ""))
        d = Dict{String,Vector{Tuple{Int,Float64}}}()
        if !isempty(p)
            ls = [strip(l) for l in eachline(p) if !isempty(strip(l)) && !startswith(strip(l), "#")]
            (!isempty(ls) && ls[1] == "good,year,index") || error("REE_CAP_PATH: $p needs the header good,year,index")
            for l in ls[2:end]
                f = strip.(split(l, ",")); length(f) == 3 || error("REE_CAP_PATH: bad row $l")
                f[1] in MINERALS || error("REE_CAP_PATH: $(f[1]) is not among $(join(MINERALS, ", "))")
                y = parse(Int, f[2]); v = parse(Float64, f[3])
                (2023 <= y <= 2040 && isfinite(v) && v > 0) || error("REE_CAP_PATH: bad year or index in $l")
                push!(get!(d, String(f[1]), Tuple{Int,Float64}[]), (y, v))
            end
            isempty(d) && error("REE_CAP_PATH: no rows in $p")
            for (g, v) in d
                (issorted(first.(v)) && allunique(first.(v))) || error("REE_CAP_PATH: $g's years must be in order, once each")
            end
        end
        d
    end
    # REE_CAP_PATH_REG=<csv good,region,year,index>: a
    # good's path by region in place of its REE_CAP_PATH row for the regions named; region "*" = every other region of that
    # good (RareEarthNest out_path_reg). Each good needs an REE_CAP_PATH row. Off by default; tag _cpreg<sha8>.
    const REE_CAP_PATH_REG = let p = strip(get(ENV, "REE_CAP_PATH_REG", ""))
        d = Dict{Tuple{String,String},Vector{Tuple{Int,Float64}}}()
        if !isempty(p)
            ls = [strip(l) for l in eachline(p) if !isempty(strip(l)) && !startswith(strip(l), "#")]
            (!isempty(ls) && ls[1] == "good,region,year,index") || error("REE_CAP_PATH_REG: $p needs the header good,region,year,index")
            for l in ls[2:end]
                f = strip.(split(l, ",")); length(f) == 4 || error("REE_CAP_PATH_REG: bad row $l")
                haskey(REE_CAP_PATH, f[1]) || error("REE_CAP_PATH_REG: $(f[1]) has no row in REE_CAP_PATH")
                y = parse(Int, f[3]); v = parse(Float64, f[4])
                (2023 <= y <= 2040 && isfinite(v) && v > 0) || error("REE_CAP_PATH_REG: bad year or index in $l")
                push!(get!(d, (String(f[1]), String(f[2])), Tuple{Int,Float64}[]), (y, v))
            end
            for (k, v) in d
                (issorted(first.(v)) && allunique(first.(v))) || error("REE_CAP_PATH_REG: $k's years must be in order, once each")
            end
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_cpreg" * bytes2hex(sha256(read(p)))[1:8]
        end
        d
    end
    # REE_CAP_PATH_REAL=1 (a capacity build-out case): the REE_CAP_PATH_REG regions' paths are
    # also real capacity (RareEarthNest out_path_reg_real): their makers' capacity anchor grows by the index in baseline
    # and policy runs alike. Needs REE_CAP_PATH_REG. Default 0: the paths set only the price ceiling. Tag _cpreal.
    get(ENV, "REE_CAP_PATH_REAL", "0") in ("0", "1") || error("REE_CAP_PATH_REAL must be 0 or 1")
    const REE_CAP_PATH_REAL = get(ENV, "REE_CAP_PATH_REAL", "0") == "1"
    REE_CAP_PATH_REAL && isempty(REE_CAP_PATH_REG) && error("REE_CAP_PATH_REAL=1 needs REE_CAP_PATH_REG")
    REE_CAP_PATH_REAL && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_cpreal")
    # REE_CAP_PATH_K_GOODS="good:k,..." (with REE_CAP_PATH): κ by good in place of
    # REE_CAP_PATH_K, e.g. REE_CAP_PATH_K=0.01 REE_CAP_PATH_K_GOODS=ga:0.1 (0.1 only where idle
    # capacity outside China justifies it: gallium; 0.01 the IMF short-run range). Off by default.
    const REE_CAP_PATH_K_GOODS = let d = Dict{String,Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "REE_CAP_PATH_K_GOODS", ""), ",")))
            q = strip.(split(x, ":")); length(q) == 2 || error("REE_CAP_PATH_K_GOODS: $x is not good:k")
            haskey(REE_CAP_PATH, q[1]) || error("REE_CAP_PATH_K_GOODS: $(q[1]) has no row in REE_CAP_PATH")
            k = tryparse(Float64, q[2]); (k !== nothing && isfinite(k) && k >= 0) || error("REE_CAP_PATH_K_GOODS: bad k in $x")
            d[String(q[1])] = k
        end
        d
    end
    # REE_CAP_PATH_HARD=κ (default off = unset): the output
    # ceiling outside China becomes hard for every REE_CAP_PATH good in every policy year: κ (e.g.
    # 0.001) in place of REE_CAP_PATH_K, REE_CAP_PATH_K2 (the curve years) and REE_CAP_PATH_K_GOODS.
    # With the soft ceiling (κ 0.1 then 0.5), outside-China magnet output runs 12% over its ceiling by 2027-29 and 39% by
    # 2035; Sb, W and Y 2-11%. The ceiling level is the same in both forms: max(path index x
    # 2025 output, the no-controls output of the year), so the cap is slack in the no-controls run.
    # Tagged by the REE_SETTINGS table (_cap_path_hard<κ>).
    # REE_CAP_PATH_K2_GOODS="good:k,...": κ by good from the good's curve year
    # (REE_CURVE) in place of REE_CAP_PATH_K2 (Shojaeddini et al. 2025 long-run supply elasticities; with
    # REE_CAP_PATH_K_GOODS for the short run). REE_CAP_PATH_HARD_TO_CURVE=1: the hard ceiling holds only before each hard
    # good's curve year, the long-run κ after it. Both off by default; tagged by the REE_SETTINGS table.
    const REE_CAP_PATH_K2_GOODS = let d = Dict{String,Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "REE_CAP_PATH_K2_GOODS", ""), ",")))
            q = strip.(split(x, ":")); length(q) == 2 || error("REE_CAP_PATH_K2_GOODS: $x is not good:k")
            k = tryparse(Float64, q[2]); (k !== nothing && isfinite(k) && k >= 0) || error("REE_CAP_PATH_K2_GOODS: bad κ in $x")
            d[String(q[1])] = k
        end
        isempty(d) || isempty(REE_CAP_PATH) && error("REE_CAP_PATH_K2_GOODS needs REE_CAP_PATH")
        all(in(keys(REE_CAP_PATH)), keys(d)) || error("REE_CAP_PATH_K2_GOODS: goods $(collect(keys(d))) not all in REE_CAP_PATH")
        d
    end
    get(ENV, "REE_CAP_PATH_HARD_TO_CURVE", "0") in ("0", "1") || error("REE_CAP_PATH_HARD_TO_CURVE must be 0 or 1")
    const REE_CAP_PATH_HARD = let v = strip(get(ENV, "REE_CAP_PATH_HARD", ""))
        if isempty(v)
            nothing
        else
            isempty(REE_CAP_PATH) && error("REE_CAP_PATH_HARD needs REE_CAP_PATH")
            # "κ" = every REE_CAP_PATH good; "κ:g1,g2" = only
            # those goods, the rest keep their soft κ (with all seven goods hard the solve stalls in 2027)
            kv, gv = occursin(':', v) ? split(v, ':'; limit=2) : (v, "")
            k = tryparse(Float64, kv); (k !== nothing && isfinite(k) && 0 < k <= 0.01) || error("REE_CAP_PATH_HARD: κ in (0, 0.01], got $v")
            gs = isempty(strip(gv)) ? nothing : [String(strip(g)) for g in split(gv, ',', keepempty=false)]
            gs === nothing || all(in(keys(REE_CAP_PATH)), gs) || error("REE_CAP_PATH_HARD: goods $gs not all in REE_CAP_PATH")
            println("REE_CAP_PATH_HARD: κ = $k for $(join(gs === nothing ? sort(collect(keys(REE_CAP_PATH))) : gs, ", ")) in every policy year")
            (k=k, goods=gs)
        end
    end
    # REE_CAP_PATH_REF=<file> (with REE_CAP_PATH): the paired run's output by year, good and
    # region outside China (rows "year,good,region,qca", header line "year,good,region,qca"
    # after '#' comments; make_cap_path_ref.jl), which the path's ceiling is set on instead of
    # the baseline's (RareEarthNest out_path_ref), so it is slack in the pair.
    # its first line "# split <digest>[ dep= catch=]" (written by make_cap_path_ref.jl
    # from the split file) names the data layer it was built on; checked against this run's below
    const REE_CAP_PATH_REF_TAG = let p = strip(get(ENV, "REE_CAP_PATH_REF", ""))
        l = isempty(p) ? "" : strip(first(eachline(p)))
        startswith(l, "# split ") ? String(l) : ""
    end
    const REE_CAP_PATH_REF = let p = strip(get(ENV, "REE_CAP_PATH_REF", ""))
        d = Dict{Tuple{Int,String,String},Float64}()
        if !isempty(p)
            isempty(REE_CAP_PATH) && error("REE_CAP_PATH_REF needs REE_CAP_PATH")
            ls = [strip(l) for l in eachline(p) if !isempty(strip(l)) && !startswith(strip(l), "#")]
            (!isempty(ls) && ls[1] == "year,good,region,qca") || error("REE_CAP_PATH_REF: $p needs the header year,good,region,qca")
            for l in ls[2:end]
                f = strip.(split(l, ",")); length(f) == 4 || error("REE_CAP_PATH_REF: bad row $l")
                v = parse(Float64, f[4]); (isfinite(v) && v >= 0) || error("REE_CAP_PATH_REF: bad output in $l")
                d[(parse(Int, f[1]), String(f[2]), String(f[3]))] = v
            end
            isempty(d) && error("REE_CAP_PATH_REF: no rows in $p")
        end
        d
    end
    const LINK_CURVE = unique([CI_CHIPS && CHIP_CAP == "curve" ? CHIP_GOODS : String[]; REE_CURVE_GOODS])
    # CHIP_ROUTE=world (needs CI_CHIPS=1): ICT, the sector AI buys
    # its chips through, buys each chip at home in the region's share of world output of
    # that chip and imports the rest (the ..._world.csv split file),
    # instead of the region's one home-import split for every buyer (US ICT: 52% of its
    # memory from home makers, who make under 2% of the world's). Meant to run with
    # CHIP_SIGMA, so the chips AI adds are bought on a world market.
    const CHIP_ROUTE = get(ENV, "CHIP_ROUTE", "table")
    CHIP_ROUTE in ("table", "world") || error("CHIP_ROUTE must be table or world")
    CHIP_ROUTE == "world" && !CI_CHIPS && error("CHIP_ROUTE needs CI_CHIPS=1")
    # the growth ceiling only with world routing: with the tables' one
    # home-import split, AI's chip demand lands on each region's own makers, and tiny
    # ones (Saudi Arabia's memory, 0.1% of world output) hit the ceiling at once and
    # carry scarcity premiums of 2x to 95x (2027-2034), which stalls
    # the solve in 2035
    CHIP_CAP == "pace" && CHIP_ROUTE != "world" && error("CHIP_CAP=pace needs CHIP_ROUTE=world (and CHIP_SIGMA): see the note above")
    # CHIP_SPLIT=cnmem20: the split file with China's
    # memory output re-routed to its fab-location share of world output, 20%
    # (the trade-based file gives 43%). The no-AI baseline changes with it. Default: the
    # trade-based file. cnmem20loc: the re-routed part also puts Japan at 14% and Taiwan at
    # least 11% of world memory by fab location; Korea 42.6%.
    const CHIP_SPLIT = get(ENV, "CHIP_SPLIT", "")
    CHIP_SPLIT in ("", "cnmem20", "cnmem20loc", "cnmem25loc") || error("CHIP_SPLIT must be cnmem20, cnmem20loc or cnmem25loc (or unset)")
    !isempty(CHIP_SPLIT) && !CI_CHIPS && error("CHIP_SPLIT needs CI_CHIPS=1")
    # CHIP_OWNUSE=1 (off by default): the split file's
    # variant in which the chip makers buy no chips of another type, except advanced logic's
    # memory (HBM in accelerator packages), and their own type at most 6.5% of output (BEA
    # 2017 detail Use table, 334413); the rest goes to the region's electronics (elc).
    # ree_split then also counts own type as measured content (chip_own). File ..._own.csv,
    # built outside the model. The file's digest differs, so every reference file (pace
    # base, cap and tools references) must be built on the same file.
    get(ENV, "CHIP_OWNUSE", "0") in ("0", "1") || error("CHIP_OWNUSE must be 0 or 1")
    const CHIP_OWNUSE = get(ENV, "CHIP_OWNUSE", "0") == "1"
    CHIP_OWNUSE && !CI_CHIPS && error("CHIP_OWNUSE needs CI_CHIPS=1")
    # CHIP_OWN_TABLE=1 (off by default): the own-type cap
    # from each region's own national table (US 6.5%, Japan 11.7%, Korea 28.5%, Taiwan 23.2%,
    # others their mean; files ..._ownt..., built outside the model).
    get(ENV, "CHIP_OWN_TABLE", "0") in ("0", "1") || error("CHIP_OWN_TABLE must be 0 or 1")
    const CHIP_OWN_TABLE = get(ENV, "CHIP_OWN_TABLE", "0") == "1"
    CHIP_OWN_TABLE && !CHIP_OWNUSE && error("CHIP_OWN_TABLE needs CHIP_OWNUSE=1")
    # CHIP_MINFIX=1 (off by default): the split
    # file's variant in which the chip makers (icl, icm, ica) buy no magnets and rare earths
    # at most 0.09% of their intermediate purchases (Bogmans et al. 2026, IMF WP/26/73,
    # Table II: US semiconductors 0.09% REE, 0.00% magnets, BEA 2017); the rest goes to the
    # region's electronics (elc), region totals kept. Without it the chip makers inherit
    # electronics' magnet and REE content, which a mineral cut then holds at fixed
    # proportions. File ..._cmp.csv, built outside the model; its digest differs, so
    # reference files (pace base, cap and tools references) must be built on the same file.
    get(ENV, "CHIP_MINFIX", "0") in ("0", "1") || error("CHIP_MINFIX must be 0 or 1")
    const CHIP_MINFIX = get(ENV, "CHIP_MINFIX", "0") == "1"
    CHIP_MINFIX && !CI_CHIPS && error("CHIP_MINFIX needs CI_CHIPS=1")
    CHIP_COST && !(CI_CHIPS && CHIP_OWNUSE) && error("CHIP_COST needs CI_CHIPS=1 and CHIP_OWNUSE=1")
    CHIP_COST && !CHIP_ADV_NORM && error("CHIP_COST needs CHIP_ADV_NORM=1 (the _cc files are built on the _advn file set)")
    # TOOLS_COST=1 (off by default): the toolmakers' (tol)
    # column, a copy of machinery's, is re-mixed like the chip makers' to semiconductor-machinery
    # columns (BEA 2017 333242, Japan 2015 3017-01; others the mean of the two, an assumption),
    # from the _cc file's __tolcost rows. Required with CHIP_ADV_NORM=1.
    get(ENV, "TOOLS_COST", "0") in ("0", "1") || error("TOOLS_COST must be 0 or 1")
    const TOOLS_COST = get(ENV, "TOOLS_COST", "0") == "1"
    TOOLS_COST && !(CHIP_COST && TOOLS_SPLIT) && error("TOOLS_COST needs CHIP_COST=1 and TOOLS_SPLIT=1")
    CHIP_ADV_NORM && !(CHIP_COST && TOOLS_COST) && error("CHIP_ADV_NORM=1 (the _advn file set) needs CHIP_COST=1 and TOOLS_COST=1")
    CHIP_ADV_NORM && !CHIP_CELL_SWAP && error("CHIP_ADV_NORM=1 (the _advn file set) needs CHIP_CELL_SWAP=1 (its allowed-gap lists in split_accepted/ assume the swap)")
    # CHIP_BASE=rb19 | rb19_e0 | rb19_e278 (the chips base file set): read the
    # split file (sourced home legs, China memory in two parts with e = 13.9 / 0 / 27.75, own-type purchases
    # from the national tables, final demand from the tables, net-output minerals, hub look-through 0.5, mean-of-four
    # cost columns) in place of the file named by the switches below. It must be run with the switches that file
    # stands for, and without CHIP_SPLIT, CHIP_OWN_TABLE or CHIP_MT; the output tag gets _rb19 (+ the e tag).
    const CHIP_BASE = strip(get(ENV, "CHIP_BASE", ""))
    CHIP_BASE in ("", "rb19", "rb19_e0", "rb19_e278") || error("CHIP_BASE must be rb19, rb19_e0 or rb19_e278 (or unset)")
    if !isempty(CHIP_BASE)
        (CI_CHIPS && isempty(CHIP_SPLIT) && CHIP_ROUTE == "world" && CHIP_ADV && CHIP_ADV_NORM && CHIP_ADV_LOOK == "50" && !haskey(ENV, "CHIP_ADV_ICT") &&
         TOOLS_SPLIT && CHIP_OWNUSE && !CHIP_OWN_TABLE && CHIP_MINFIX && CHIP_YW && CHIP_YW_FILE == "3" && isempty(CHIP_MT_SUFFIX) && CHIP_COST && CHIP_COST_V2 && CHIP_COST_FILL == "table") ||
            error("CHIP_BASE=$CHIP_BASE needs CI_CHIPS=1, CHIP_ROUTE=world, CHIP_ADV=1, CHIP_ADV_NORM=1, CHIP_ADV_LOOK=50, TOOLS_SPLIT=1, CHIP_OWNUSE=1, CHIP_MINFIX=1, CHIP_YW=1, CHIP_YW_FILE=3, CHIP_COST=1, CHIP_COST_V2=1 (fill table), and no CHIP_SPLIT, CHIP_ADV_ICT, CHIP_OWN_TABLE or CHIP_MT")
        ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_" * CHIP_BASE
    end
    # CHIP_YTUSE=ypin2 (the yttrium-use file): for the mineral runs only, with CHIP_BASE=rb19:
    # read the central base with Korea's and the EU's yttrium pinned to their customs volumes
    # in place of the base file; its SHA-256 is checked on load; tag _ypin2. Its allowed-gap lists
    # (each gap listed with its reason) sit in split_accepted/ beside the file; they are empty: no gap
    # is allowed on this file.
    const CHIP_YTUSE = strip(get(ENV, "CHIP_YTUSE", ""))
    # CHIP_YTUSE=ypin2_eulow: as ypin2 with the EU's yttrium at 559.2 t, net of the
    # non-yttrium content of the customs volume: the central file for
    # every mineral run. Same rows and keys as ypin2; SHA-256 checked on load; tag _ypin2_eulow.
    CHIP_YTUSE in ("", "ypin2", "ypin2_eulow") || error("CHIP_YTUSE must be ypin2_eulow, ypin2 or unset")
    isempty(CHIP_YTUSE) || CHIP_BASE == "rb19" || error("CHIP_YTUSE=$CHIP_YTUSE needs CHIP_BASE=rb19 (the layer exists for the central e only)")
    isempty(CHIP_YTUSE) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_" * CHIP_YTUSE)
    # CHIP_GA_REG=1: with CHIP_YTUSE, read
    # the same file with gallium re-split between icl and elc by each region's compound-chip share (built outside the model;
    # every other row identical); sha checked; tag _gareg. Off by default.
    get(ENV, "CHIP_GA_REG", "0") in ("0", "1") || error("CHIP_GA_REG must be 0 or 1")
    const CHIP_GA_REG = get(ENV, "CHIP_GA_REG", "0") == "1"
    CHIP_GA_REG && CHIP_YTUSE != "ypin2_eulow" && error("CHIP_GA_REG=1 needs CHIP_YTUSE=ypin2_eulow")
    CHIP_GA_REG && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_gareg")
    const LINK_SPLIT_FILE = CHIP_GA_REG ? joinpath(LINK_DERIVED, "rebuild", "ga_reg", "gtaprd_split_r23_link_chips_gagesb_rb_world_advlv_advl50_tol_ownrb_cmp_yw3ypin2_eulow_cc4_gareg.csv") :
        !isempty(CHIP_YTUSE) ? joinpath(LINK_DERIVED, "rebuild", "yt_use_layer", "gtaprd_split_r23_link_chips_gagesb_rb_world_advlv_advl50_tol_ownrb_cmp_yw3" * CHIP_YTUSE * "_cc4.csv") :
        !isempty(CHIP_BASE) ? joinpath(LINK_DERIVED, "rebuild", "rb_set", "gtaprd_split_r23_link_chips_gagesb_rb" * replace(CHIP_BASE, "rb19" => "") * "_world_advlv_advl50_tol_ownrb_cmp_yw3_cc4.csv") :
        CI_CHIPS ? joinpath(LINK_DERIVED, "gtaprd_split_r23_link_chips_gagesb" * (isempty(CHIP_SPLIT) ? "" : "_" * CHIP_SPLIT) * (CHIP_ROUTE == "world" ? "_world" : "") * (CHIP_ADV ? (CHIP_ADV_NORM ? (isempty(CHIP_ADV_LOOK) ? "_advn" : "_advl" * CHIP_ADV_LOOK) : "_adv") : "") * (CHIP_ADV && haskey(ENV, "CHIP_ADV_ICT") ? "_ict" * ENV["CHIP_ADV_ICT"] : "") * (TOOLS_SPLIT ? "_tol" : "") * (CHIP_OWNUSE ? (CHIP_OWN_TABLE ? "_ownt" : "_own") : "") * (CHIP_MINFIX ? "_cmp" : "") * (CHIP_YW ? "_yw" * CHIP_YW_FILE : "") * CHIP_MT_SUFFIX * (CHIP_COST ? "_cc" : "") * ".csv") : REE_SPLIT_FILE
    # CHIP_BASE files are a fixed set, checked by SHA-256 (below): print the file and its sha, fail on any other content.
    if !isempty(CHIP_BASE)
        let want = CHIP_GA_REG ? "3e6e37da" : isempty(CHIP_YTUSE) ? Dict("rb19" => "1c8c5f1b", "rb19_e0" => "e7326753", "rb19_e278" => "af894794")[CHIP_BASE] : Dict("ypin2" => "64557ec7", "ypin2_eulow" => "580c4e3d")[CHIP_YTUSE],
            got = bytes2hex(sha256(read(LINK_SPLIT_FILE)))[1:8]
            println("CHIP_BASE=$CHIP_BASE file=$(basename(LINK_SPLIT_FILE)) sha256[1:8]=$got (expected $want)")
            got == want || error("CHIP_BASE=$CHIP_BASE: file sha $got is not the expected $want")
        end
    end
    # CHIP_ICMB=1 (off by default; checked by icmb_lists_check): China's
    # memory in two activities, own fab icm and back-end icmb, one commodity (icmb_split.jl), from the parts file of
    # the CHIP_BASE set. CHIP_ICMB_SIGMA: the icm/icmb elasticity, default 10
    # (the runs use 8.8, the GTAP import elasticity of electronic equipment; docs/PARAMETERS.md). Every chip-activity list states its icmb decision (the table below); tag _icmb[sigma].
    const CHIP_ICMB = get(ENV, "CHIP_ICMB", "0") == "1"
    const CHIP_ICMB_SIGMA = parse(Float64, get(ENV, "CHIP_ICMB_SIGMA", "10"))
    get(ENV, "CHIP_ICMB", "0") in ("0", "1") || error("CHIP_ICMB is 0 or 1")
    !CHIP_ICMB && haskey(ENV, "CHIP_ICMB_SIGMA") && error("CHIP_ICMB_SIGMA needs CHIP_ICMB=1")
    CHIP_ICMB && isempty(CHIP_BASE) && error("CHIP_ICMB=1 needs CHIP_BASE (the parts file of that set)")
    (isfinite(CHIP_ICMB_SIGMA) && CHIP_ICMB_SIGMA > 0) || error("CHIP_ICMB_SIGMA must be positive")
    # the parts file of the CHIP_BASE set (also with CHIP_YTUSE: the layer changes yt and ree rows only, not China's memory)
    const ICMB_PARTS_FILE = CHIP_ICMB ? joinpath(LINK_DERIVED, "rebuild", "rb_set", "gtaprd_split_r23_link_chips_gagesb_rb" * replace(CHIP_BASE, "rb19" => "") * "_parts.csv") : ""
    if CHIP_ICMB
        ICMB_PARTS_FILE == LINK_SPLIT_FILE && error("CHIP_ICMB: cannot name the parts file of $LINK_SPLIT_FILE")
        println("CHIP_ICMB=1 parts=$(basename(ICMB_PARTS_FILE)) sha256[1:8]=$(bytes2hex(sha256(read(ICMB_PARTS_FILE)))[1:8]) sigma=$CHIP_ICMB_SIGMA")
        ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_icmb" * (CHIP_ICMB_SIGMA == 10 ? "" : replace(string(CHIP_ICMB_SIGMA), ".0" => ""))
    end
    # The chip-activity lists and their icmb decision (every list decides or the build fails).
    # A list in this file that names the chip activities is built from CHIP_MAKER_ACTS or carries "ICMB:" on its line;
    # icmb_lists_check() (run in the data hook with CHIP_ICMB) tests each decision on the lists as built.
    #   exempt makers (LINK_CAPS_EXEMPT_MAKERS): IN  - the back-end's die imports are not capped
    #   capped other buyers (same switch):        OUT - the complement of the above
    #   LINK_CAPS buyer caps on good icm:         IN  - added automatically; other goods OUT
    #   DENIAL buyers (LINK_DENY, LINK_CAPS DENIAL): OUT - a denial names the chip plants and ICT; dies are not an ICT purchase
    #   fixed-content buyers (RareEarthNest content): IN - dies per packaged chip are fixed (epsilon 0); no mineral content
    #   pace, shrink, tools rule, tools receipt, catch-up, home learning, premium (goods = activity icm): OUT - own fab only
    #   AI_ACT_ALIAS (AI task rows):              IN, as elc (icm's parent)
    const CHIP_MAKER_ACTS = CHIP_ICMB ? ("ica", "icl", "icm", "icmb", "tol") : ("ica", "icl", "icm", "tol")
    # REE_CAP_PATH_REF's data layer: a tagged file must match this run's split and settings;
    # an untagged one is accepted only without CHIP_OWNUSE and CHIP_MINFIX
    if haskey(ENV, "REE_CAP_PATH_REF")
        if !isempty(REE_CAP_PATH_REF_TAG)
            REE_CAP_PATH_REF_TAG == link_ref_tag(LINK_SPLIT_FILE) || error("REE_CAP_PATH_REF: built on another split layer or settings ($REE_CAP_PATH_REF_TAG, want $(link_ref_tag(LINK_SPLIT_FILE))); rebuild it with make_cap_path_ref.jl from the pair on this layer")
        else
            (CHIP_OWNUSE || CHIP_MINFIX) && error("REE_CAP_PATH_REF: the file has no split tag; with CHIP_OWNUSE or CHIP_MINFIX build it from the pair on this layer (make_cap_path_ref.jl)")
        end
    end
    if CI_CHIPS
        get(ENV, "TASKS", "0") == "1" || error("CI_CHIPS=1 needs TASKS=1 (AI buys chips through AiTasks)")
        haskey(ENV, "AI_PRICE_PATH") && error("AI_PRICE_PATH with CI_CHIPS is not built: the price index would move only AI's capital part, not its chips")
        haskey(ENV, "REE_TO") && haskey(ENV, "LINK_CAPS") && error("REE_TO is unused with LINK_CAPS (the caps name their destinations): unset it")
        const AI_CHIP_SHARE = parse(Float64, get(ENV, "AI_CHIP_SHARE", "0.576"))
        # AI_CHIP_FAB=m: the share of an AI chip's price that is
        # the cost of making it (wafer, high-bandwidth memory, packaging), bought from chip
        # makers; the rest is the designer's margin, left in AI's capital part unless
        # AI_CHIP_MARGIN_TO pays it to the designers' regions. 1 = the whole price to chip makers.
        # The runs use 0.3 (docs/PARAMETERS.md): Nvidia's cost of revenue 29% of revenue in fiscal 2026 (gross
        # margin 71.1%, results release 25 Feb 2026; 75.0% in fiscal 2025), Nvidia most of
        # the market, other accelerators at lower margins.
        const AI_CHIP_FAB = parse(Float64, get(ENV, "AI_CHIP_FAB", "1"))
        0 < AI_CHIP_FAB <= 1 || error("AI_CHIP_FAB in (0, 1]")
        # memory's share of AI's chips: by default the data's, the ICT sector's memory
        # share of its chip purchases in the split file, all regions together (0.128:
        # accelerators are traded as processors with their high-bandwidth memory inside,
        # so that memory reaches AI through logic chips' own memory purchases); a number
        # sets it (the runs use 0.6342, memory's share of AI chip component cost, Somala
        # 2026; docs/PARAMETERS.md)
        function _ict_mem_share()
            v = Dict(g => 0.0 for g in CHIP_GOODS)
            for l in Iterators.drop(eachline(LINK_SPLIT_FILE), 1)
                f = split(l, ","); (f[1] == "use" && f[3] == "ict" && haskey(v, f[2])) && (v[f[2]] += parse(Float64, f[6]) + parse(Float64, f[7]))
            end
            v["icm"] / sum(values(v))   # ICMB: good
        end
        const AI_CHIP_MEM_GROSS = get(ENV, "AI_CHIP_MEM", "data") == "data" ? _ict_mem_share() : parse(Float64, ENV["AI_CHIP_MEM"])
        # AI_CHIP_MEM_NET=1 (so memory is not counted twice): the AI
        # chips' memory share AI_CHIP_MEM (63.42% of component cost, Somala 2026) counts all the
        # memory in an AI chip, but the logic chips AI buys (ica with CHIP_ADV) also carry
        # memory as their makers' measured content (use rows, buyer = the logic good; 7.85%
        # of advanced logic output in the trade-based layer). With the switch the direct
        # share m is net of it: m + (1 - m) e = AI_CHIP_MEM, e = Σ memory bought by the logic
        # makers / Σ their output (split file, all regions), so AI's memory, direct plus
        # embedded, is AI_CHIP_MEM. Default 0: the direct share as given (the runs use 1;
        # docs/PARAMETERS.md).
        function _logic_mem_content()
            mem, out = 0.0, 0.0
            for l in Iterators.drop(eachline(LINK_SPLIT_FILE), 1)
                f = split(l, ",")
                f[1] == "use" && f[2] == "icm" && f[3] == AI_LOGIC && (mem += parse(Float64, f[6]) + parse(Float64, f[7]))   # ICMB: good
                f[1] == "out" && f[2] == AI_LOGIC && (out += parse(Float64, f[6]))
            end
            mem / out
        end
        const AI_CHIP_MEM_NET = get(ENV, "AI_CHIP_MEM_NET", "0") == "1"
        get(ENV, "AI_CHIP_MEM_NET", "0") in ("0", "1") || error("AI_CHIP_MEM_NET must be 0 or 1")
        const AI_CHIP_MEM_EMB = AI_CHIP_MEM_NET ? _logic_mem_content() : 0.0
        AI_CHIP_MEM_NET && !(0 <= AI_CHIP_MEM_EMB < AI_CHIP_MEM_GROSS) && error("AI_CHIP_MEM_NET: the logic chips' embedded memory ($(AI_CHIP_MEM_EMB)) is not below AI_CHIP_MEM")
        const AI_CHIP_MEM = AI_CHIP_MEM_NET ? (AI_CHIP_MEM_GROSS - AI_CHIP_MEM_EMB) / (1 - AI_CHIP_MEM_EMB) : AI_CHIP_MEM_GROSS
        AI_CHIP_MEM_NET && println("AI_CHIP_MEM_NET: logic makers' memory content ", round(AI_CHIP_MEM_EMB, digits=5), "; direct memory share ", round(AI_CHIP_MEM, digits=5), " (gross ", AI_CHIP_MEM_GROSS, ")")
        (0 < AI_CHIP_SHARE < 1 && 0 <= AI_CHIP_MEM < 1) || error("AI_CHIP_SHARE in (0, 1), AI_CHIP_MEM in [0, 1)")
        # AI_CHIP_LIFE=<years> (default 0 = chips as a yearly
        # running cost): AI's chips are an installed stock that wears out over this many
        # years (AiTasks hardware_life), so a chip restriction stops new capacity while
        # the installed base keeps running. The runs use 5, the server lives in company
        # accounts (Amazon 5 years from 2025, Meta 5.5, Alphabet 6; docs/PARAMETERS.md).
        const AI_CHIP_LIFE = parse(Float64, get(ENV, "AI_CHIP_LIFE", "0"))
        # AI_CHIP_INHERIT=g0 (needs AI_CHIP_LIFE): the
        # AI path's first year (2026) does not buy its whole compute stock in one year (five
        # years of chips at once would send world advanced chip output up 7.3x in 2026):
        # the stock was built over 2023-25, growing at g0 a year, and 2026 buys what a stock
        # growing at g0 buys (AiTasks hardware_inherit). Default 0 (off). The runs use 1.4,
        # 140% a year over 2023-2025 (You et al. 2026; Rahman 2024; docs/PARAMETERS.md).
        # A region list after the rate, "g0;REGIONS:g1", gives
        # those regions their own growth of the inherited stock (REGIONS a dash list,
        # CN_BLOC or US_BLOC). The runs use chn:0.95, set so that China holds 10% of the
        # 2025 stock (Melito and Juniewicz 2026; docs/PARAMETERS.md).
        const AI_CHIP_INHERIT_STR = get(ENV, "AI_CHIP_INHERIT", "0")
        const AI_CHIP_INHERIT = parse(Float64, first(split(AI_CHIP_INHERIT_STR, ";")))
        AI_CHIP_INHERIT >= 0 || error("AI_CHIP_INHERIT must be 0 or a growth rate")
        const AI_CHIP_INHERIT_REG = let out = Dict{String,Float64}()
            for x in Iterators.drop(split(AI_CHIP_INHERIT_STR, ";"), 1)
                q = strip.(split(x, ":")); length(q) == 2 || error("AI_CHIP_INHERIT: $x is not REGIONS:g")
                gr = parse(Float64, q[2]); gr > 0 || error("AI_CHIP_INHERIT: $x needs a positive rate")
                rf = get(ENV, "REGIONS_CSV", "inputs/regions.csv")
                bloc(b) = [String(f[1]) for f in (split(l, ",") for l in Iterators.drop(eachline(rf), 1)) if f[2] == b]
                rs = q[1] == "CN_BLOC" ? bloc("cn_bloc") : q[1] == "US_BLOC" ? bloc("us_bloc") : String.(split(q[1], "-"))
                foreach(r -> (out[r] = gr), rs)
            end
            isempty(out) || AI_CHIP_INHERIT > 0 || error("AI_CHIP_INHERIT: regional rates need a world rate")
            out
        end
        AI_CHIP_INHERIT > 0 && AI_CHIP_LIFE == 0 && error("AI_CHIP_INHERIT needs AI_CHIP_LIFE")
        # AI_CHIP_MARGIN_TO="region[-region]" (designer margins
        # and the scarcity premium treated alike; needs AI_CHIP_LIFE and AI_CHIP_FAB < 1): the
        # designer's margin on AI's chips, (1 - AI_CHIP_FAB) of the chip price, is paid to
        # these regions (equal weights) as the chips are bought (AiTasks margin, μ = (1 - m) / m
        # on the purchases at the makers' price), as CHIP_PREMIUM_TO pays them the scarcity
        # premium. No included run uses it. "usa" fits because the designers of AI accelerators (Nvidia, AMD, Broadcom and
        # the cloud firms' own chips) are almost all US firms. China-bloc buyers pay it on
        # their imported chips only (home designs, e.g. Huawei, keep theirs), as China-bloc
        # makers keep their premium. Without it the margin is capital income where the chips
        # are used (a stated limit).
        const AI_CHIP_MARGIN_TO = let rs = filter(!isempty, String.(split(get(ENV, "AI_CHIP_MARGIN_TO", ""), "-")))
            isempty(rs) || (AI_CHIP_FAB < 1 && AI_CHIP_LIFE > 0) || error("AI_CHIP_MARGIN_TO needs AI_CHIP_FAB < 1 and AI_CHIP_LIFE > 0")
            Dict(r => 1 / length(rs) for r in rs)
        end
        isempty(AI_CHIP_MARGIN_TO) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_margin" * replace(ENV["AI_CHIP_MARGIN_TO"], "-" => ""))
        # AI_CHIP_MARGIN_MU=μ: the margin per unit of chips bought at the makers' base price
        # (default (1 - AI_CHIP_FAB) / AI_CHIP_FAB = 2.33). With the model's
        # AI chip bill ($355bn at makers' prices in 2026) the default sends the US more than
        # Nvidia's whole revenue; no source gives a μ sized to designers' actual foreign
        # revenue, so no included run uses the margin.
        const AI_CHIP_MARGIN_MU = haskey(ENV, "AI_CHIP_MARGIN_MU") ? parse(Float64, ENV["AI_CHIP_MARGIN_MU"]) : (1 - AI_CHIP_FAB) / AI_CHIP_FAB
        AI_CHIP_MARGIN_MU > 0 || error("AI_CHIP_MARGIN_MU must be positive")
        haskey(ENV, "AI_CHIP_MARGIN_MU") && isempty(AI_CHIP_MARGIN_TO) && error("AI_CHIP_MARGIN_MU needs AI_CHIP_MARGIN_TO")
        haskey(ENV, "AI_CHIP_MARGIN_MU") && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "mu$(AI_CHIP_MARGIN_MU)")
        const AI_MARGIN_KW = isempty(AI_CHIP_MARGIN_TO) ? (;) : (; margin=AI_CHIP_MARGIN_MU, margin_to=AI_CHIP_MARGIN_TO,
            margin_keep=[String(f[1]) for f in (split(l, ",") for l in Iterators.drop(eachline(get(ENV, "REGIONS_CSV", "inputs/regions.csv")), 1)) if f[2] == "cn_bloc"])
        AI_EXTRA_KW = AI_CHIP_MEM > 0 ?
            (; hardware=[AI_LOGIC, "icm"], hardware_share=[AI_CHIP_FAB * AI_CHIP_SHARE * (1 - AI_CHIP_MEM), AI_CHIP_FAB * AI_CHIP_SHARE * AI_CHIP_MEM], hardware_host="ict", hardware_life=AI_CHIP_LIFE, hardware_inherit=AI_CHIP_INHERIT, hardware_inherit_reg=AI_CHIP_INHERIT_REG, transfer=haskey(ENV, "CHIP_PREMIUM_TO") || haskey(ENV, "LINK_TAX_TO") || haskey(ENV, "CHIP_PREMIUM_OWN"), AI_MARGIN_KW...) :   # ICMB: good
            (; hardware=[AI_LOGIC], hardware_share=[AI_CHIP_FAB * AI_CHIP_SHARE], hardware_host="ict", hardware_life=AI_CHIP_LIFE, hardware_inherit=AI_CHIP_INHERIT, hardware_inherit_reg=AI_CHIP_INHERIT_REG, transfer=haskey(ENV, "CHIP_PREMIUM_TO") || haskey(ENV, "LINK_TAX_TO") || haskey(ENV, "CHIP_PREMIUM_OWN"), AI_MARGIN_KW...)
        # the file name carries every chip setting and the split file's digest, so a run
        # never resumes into a file solved with other settings or data
        ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_chips" * bytes2hex(sha256(read(LINK_SPLIT_FILE)))[1:8] *
            (AI_CHIP_SHARE != 0.576 ? "_hw$(AI_CHIP_SHARE)" : "") * (AI_CHIP_FAB != 1 ? "_fab$(AI_CHIP_FAB)" : "") * (AI_CHIP_LIFE != 0 ? "_life$(AI_CHIP_LIFE)" * (AI_CHIP_INHERIT > 0 ? "inh$(AI_CHIP_INHERIT)" * (isempty(AI_CHIP_INHERIT_REG) ? "" : "r" * bytes2hex(sha256(AI_CHIP_INHERIT_STR))[1:6]) : "") : "") * "_mem$(round(AI_CHIP_MEM, digits=4))" *
            (CHIP_ROUTE != "table" ? "_route" * CHIP_ROUTE : "") * (CHIP_CAP != "curve" ? "_chip" * CHIP_CAP * (CHIP_CAP == "lag" ? "$(CHIP_LAG[1])-$(CHIP_LAG[2])" : CHIP_CAP == "pace" ? replace(CHIP_PACE_STR, ":" => "", "," => "-") * (isempty(CHIP_PACE_REG) ? "" : "r" * replace(get(ENV, "CHIP_PACE_REG", ""), ":" => "", "," => "-")) * (CHIP_PACE_START > 0 ? "s$(CHIP_PACE_START)" : "") : "") : "") * (haskey(ENV, "LINK_CAPS") ? "_caps" * bytes2hex(sha256(ENV["LINK_CAPS"]))[1:10] : "") *
            (haskey(ENV, "LINK_START") ? "_start" * bytes2hex(sha256(ENV["LINK_START"]))[1:8] : "") *
            # CHIP_FEED_V2 adds the tag _fv3: the feed rule that keeps value added, with both parts of two-parent goods fed
            (get(ENV, "CHIP_FEED_V2", "0") == "1" ? "_fv3" : "") *
            (get(ENV, "CHIP_COST_V2", "0") == "1" ? "_cm2" * (get(ENV, "CHIP_COST_FILL", "table") == "table" ? "" : "p") : "") *
            (get(ENV, "REE_FEED_POOL", "0.5") in ("0.5", "0.50") ? "" : "_fpool" * replace(get(ENV, "REE_FEED_POOL", ""), "0." => "")) *
            (get(ENV, "CHIP_ADV_NORM", "0") == "1" ? "_ff9" : "")   # firm floor 1e-9 on carved goods
        # AI_EQUIP_MIX=central|high (off by default): AI
        # also buys its other equipment through the hardware stock, each good with its own
        # life (AiTasks hardware_lives), through the same host (ict): power equipment and fibre
        # (eeq), cooling (mach) and buildings (con). Price channel only (no cap).
        #   capex per 100 of AI capex: IT (chips) 60 (McKinsey, Beyond compute, Oct 2025, p.2);
        #     central: power 9.62 (backup 4.23, distribution 5.38) and cooling 4.23, McKinsey's
        #     own dollars for AI workloads (Exhibit 2: $220bn, $280bn, $220bn of $5.2tn); high:
        #     Exhibit 1 midpoints (power 15, cooling 6). Fibre 1 (to eeq, insulated cable),
        #     construction, design and shell 14.8 (Exhibit 1 midpoints) in both.
        #   wear δ (BEA fixed-asset depreciation rates): backup 0.2063, distribution 0.05,
        #     cooling 0.1072, network 0.11, buildings 0.0247; chips 1/AI_CHIP_LIFE.
        #   The stock rule pays rentals equal to wear (no return on the hardware),
        #     so each good's share of an AI task's cost is its WEAR
        #     relative to the chips': AI_CHIP_SHARE x k_g δ_g / (60 δ_chip). The return on all
        #     AI capital stays in kc (GTAP's capital rental), so capital (kc) gives up exactly
        #     the wear shares (AiTasks: kc = 1 − electricity − Σ hardware shares; the
        #     double-count check) and the installed stocks keep McKinsey's capex ratios.
        haskey(ENV, "AI_EQUIP_R") && error("AI_EQUIP_R is not supported (the stock rule has no return; shares are on wear)")
        if haskey(ENV, "AI_EQUIP_MIX")
            mode = ENV["AI_EQUIP_MIX"]
            mode in ("central", "high") || error("AI_EQUIP_MIX must be central or high")
            AI_CHIP_LIFE > 0 || error("AI_EQUIP_MIX needs AI_CHIP_LIFE > 0 (equipment as stocks with their own lives)")
            kb, kd = mode == "central" ? (4.23, 5.38) : (0.45 * 15.0, 0.55 * 15.0)
            kcool = mode == "central" ? 4.23 : 6.0
            ke = kb + kd + 1.0                                   # power and fibre on eeq
            δe = (kb * 0.2063 + kd * 0.05 + 1.0 * 0.11) / ke      # capex-weighted wear of eeq
            eq = [("eeq", ke, δe), ("mach", kcool, 0.1072), ("con", 14.8, 0.0247)]
            eqsh = [AI_CHIP_SHARE * k * δ / (60.0 / AI_CHIP_LIFE) for (_, k, δ) in eq]
            kw = AI_EXTRA_KW
            any(g -> g in kw.hardware, first.(eq)) && error("AI_EQUIP_MIX: an equipment good is already AI hardware")
            AI_EXTRA_KW = merge(kw, (; hardware=[kw.hardware; first.(eq)], hardware_share=[kw.hardware_share; eqsh],
                hardware_lives=[fill(AI_CHIP_LIFE, length(kw.hardware)); [1 / δ for (_, _, δ) in eq]]))
            println("AI_EQUIP_MIX=$mode: shares of an AI task's cost ", join(["$(g) $(round(s, digits=4))" for ((g, _, _), s) in zip(eq, eqsh)], ", "),
                    "; capital part falls by ", round(sum(eqsh), digits=4))
            ENV["OUT_TAG"] = ENV["OUT_TAG"] * "_eq" * mode * "w"
        end
        # AI_MEM_FROM=hbm|pooled (default pooled): with
        # hbm, AI's memory purchases have their own home/import split (AiTasks hardware_home):
        # home share = the region's share of world high-bandwidth-memory output, the rest
        # imported through the region's import mix. Shares:
        # TrendForce 2025 HBM shares SK hynix 52.3%, Samsung 28.7%, Micron 19%;
        # Micron makes HBM in Hiroshima (Japan) and Taichung (Taiwan), split 50/50
        # (assumption). So kor 0.81, jpn 0.095, twn 0.095; no source shows US or Chinese HBM
        # output (0). Imports by origin stay region-wide (a US AI buyer's memory imports come
        # from the US import mix of memory, not from the HBM makers alone).
        get(ENV, "AI_MEM_FROM", "pooled") in ("pooled", "hbm") || error("AI_MEM_FROM must be pooled or hbm")
        if get(ENV, "AI_MEM_FROM", "pooled") == "hbm"
            "icm" in AI_EXTRA_KW.hardware || error("AI_MEM_FROM=hbm needs AI memory (AI_CHIP_MEM > 0)")   # ICMB: good
            hbm = Dict("kor" => 0.523 + 0.287, "jpn" => 0.19 / 2, "twn" => 0.19 / 2)
            regs_all = [String(split(l, ",")[1]) for l in Iterators.drop(eachline(get(ENV, "REGIONS_CSV", "inputs/regions.csv")), 1)]
            all(in(regs_all), keys(hbm)) || error("AI_MEM_FROM=hbm: kor, jpn and twn must be model regions")
            AI_EXTRA_KW = merge(AI_EXTRA_KW, (; hardware_home=Dict("icm" => Dict(r => get(hbm, r, 0.0) for r in regs_all))))   # ICMB: good
            ENV["OUT_TAG"] = ENV["OUT_TAG"] * "_memhbm"
        end
        # AI_HBM_LOG=1 (diagnostic option; off by default): the hbm sourcing rows in logs
        # (ai_tasks.jl), to trace a solver stall; hbm only
        get(ENV, "AI_HBM_LOG", "0") in ("0", "1") || error("AI_HBM_LOG must be 0 or 1")
        if get(ENV, "AI_HBM_LOG", "0") == "1"
            get(ENV, "AI_MEM_FROM", "pooled") == "hbm" || error("AI_HBM_LOG=1 needs AI_MEM_FROM=hbm")
            ENV["OUT_TAG"] = ENV["OUT_TAG"] * "log"
        end
        # CHIP_EFF=<region>:<E>:<mode>[;...] (off by default): a region's AI gets E
        # times more tasks out of each chip (ica, icm), phased in over 3 years from REE_START.
        # An UPPER-BOUND range sized from frontier capability (Epoch ECI lag vs compute share),
        # not from use. mode "induced": the controlled run only (needs LINK_CAPS; the pair runs
        # without it); "both": the pair carries it too (set it in the pair's run as well).
        if haskey(ENV, "CHIP_EFF")
            AI_CHIP_LIFE > 0 || error("CHIP_EFF needs AI_CHIP_LIFE > 0 (the stock form)")
            y0 = parse(Int, get(ENV, "REE_START", "2025"))
            eff = Dict{String,Tuple{Float64,Int,Int}}(); modes = Set{String}()
            regs_all = [String(split(l, ",")[1]) for l in Iterators.drop(eachline(get(ENV, "REGIONS_CSV", "inputs/regions.csv")), 1)]
            for x in filter(!isempty, strip.(split(ENV["CHIP_EFF"], ";")))
                q = strip.(split(x, ":")); length(q) == 3 || error("CHIP_EFF: $x is not region:E:mode")
                r, E, md = String(q[1]), parse(Float64, q[2]), String(q[3])
                r in regs_all || error("CHIP_EFF: unknown region $r")
                (isfinite(E) && E >= 1) || error("CHIP_EFF: E must be 1 or more ($x)")
                md in ("induced", "both") || error("CHIP_EFF: mode must be induced or both ($x)")
                haskey(eff, r) && error("CHIP_EFF: $r listed twice")
                eff[r] = (E, y0, 3); push!(modes, md)
            end
            length(modes) == 1 || error("CHIP_EFF: one mode per run")
            ("induced" in modes && !haskey(ENV, "LINK_CAPS")) && error("CHIP_EFF mode induced is a response to the controls: it needs LINK_CAPS (use both for a pair)")
            AI_EXTRA_KW = merge(AI_EXTRA_KW, (; hardware_eff=eff, hardware_eff_goods=[g for g in (AI_LOGIC, "icm") if g in AI_EXTRA_KW.hardware]))   # ICMB: good
            ENV["OUT_TAG"] = ENV["OUT_TAG"] * "_eff" * bytes2hex(sha256(ENV["CHIP_EFF"] * " start=$y0"))[1:8]
        end
        # AI_HW_FINANCE=income|saving (default income): who pays for AI's new hardware. income:
        # the owners' purchases (hw_new) are taken
        # from region income, so a shock that cuts chip buying raises income and consumption in the
        # year it bites. saving: income is charged
        # the wear of last year's stock only and the net purchases are investment met from saving,
        # crowding out other investment (AiTasks hardware_finance; as the AI model alone books its
        # AI capital).
        const AI_HW_FINANCE = get(ENV, "AI_HW_FINANCE", "income")
        AI_HW_FINANCE in ("income", "saving") || error("AI_HW_FINANCE must be income or saving, not $AI_HW_FINANCE")
        AI_HW_FINANCE == "saving" && AI_CHIP_LIFE == 0 && error("AI_HW_FINANCE=saving needs AI_CHIP_LIFE > 0 (the stock form)")
        if AI_HW_FINANCE == "saving"
            AI_EXTRA_KW = merge(AI_EXTRA_KW, (; hardware_finance=:saving))
            ENV["OUT_TAG"] = ENV["OUT_TAG"] * "_hwsav"
        end
    else
        haskey(ENV, "AI_HW_FINANCE") && error("AI_HW_FINANCE needs CI_CHIPS=1")
        for k in ("AI_EQUIP_MIX", "AI_MEM_FROM", "AI_HBM_LOG", "CHIP_EFF", "CHIP_SPLIT", "AI_CHIP_MEM_NET", "AI_CHIP_MARGIN_TO", "AI_CHIP_MARGIN_MU", "CHIP_PACE_BASE", "CHIP_PACE_PATH", "CHIP_SHRINK", "CHIP_TOOLS_S", "CHIP_TOOLS_MOVE", "CHIP_PREMIUM_OWN",
                  "LINK_CAPS", "LINK_START", "LINK_CAP_REF", "AI_CHIP_SHARE", "AI_CHIP_LIFE", "AI_CHIP_MEM", "AI_CHIP_FAB", "AI_CHIP_INHERIT", "CHIP_CAP", "CHIP_LAG", "CHIP_TOOLS", "CHIP_LOSS", "CHIP_LOSS_KILL", "CHIP_DECAY", "CHIP_PREMIUM_KEEP", "CHIP_PACE", "CHIP_PACE_REG", "CHIP_PACE_START", "CHIP_PREMIUM_TO")
            haskey(ENV, k) && error("$k needs CI_CHIPS=1")
        end
    end
    const LINK_FEED = let out = Dict{String,Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "REE_FEED", ""), ";")))
            q = strip.(split(x, ",")); length(q) == 2 || error("REE_FEED: $x is not good,k")
            # ga, ge, sb, w: the same rule, the feed drawn from imports
            # of the same good (an upstream stage: APT, ingot, GeO2, low-purity gallium), not ore;
            # k is the value ratio of the upstream to the downstream product (docs/PARAMETERS.md, REE_FEED)
            q[1] in ("ree", "ga", "ge", "sb", "w") || error("REE_FEED: goods are ree, ga, ge, sb, w (magnets and chips have measured content; yt is 99% Chinese)")
            k = tryparse(Float64, q[2]); (k !== nothing && 0 < k < 1) || error("REE_FEED: k in $x must be a number in (0, 1)")
            out[String(q[1])] = k
        end
        out
    end
    # the _advn file set must carry the feedstock link for every mineral good (so that it cannot be dropped by mistake)
    const LINK_FEED_REQUIRED = ("ree", "ga", "ge", "sb", "w")
    # CHIP_FEED_PARTIAL_TEST=1 (diagnostic option, off by default; for tracing a slow calibration): allows a
    # partial or empty REE_FEED on the _advn file set, for diagnostic runs that stop by 2026 only
    const CHIP_FEED_PARTIAL_TEST = get(ENV, "CHIP_FEED_PARTIAL_TEST", "0") == "1"
    CHIP_FEED_PARTIAL_TEST && parse(Int, get(ENV, "LAST_YEAR", "2040")) > 2026 &&
        error("CHIP_FEED_PARTIAL_TEST=1 is for calibration tests only: it needs LAST_YEAR 2026 or earlier")
    # CHIP_FEED_V2=1: the feedstock never touches value added (ree_split
    # feed_v2); required on the _advn file set whenever REE_FEED is set
    get(ENV, "CHIP_FEED_V2", "0") in ("0", "1") || error("CHIP_FEED_V2 must be 0 or 1")
    const CHIP_FEED_V2 = get(ENV, "CHIP_FEED_V2", "0") == "1"
    # REE_FEED_POOL=p (the full-k sensitivity pair, never central): the share
    # of other firms' imports that may be given as feed (default 0.5; up to 0.99). Buyers with measured
    # content (chip makers, toolmakers, magnet makers) never give feed, so the pair differs from central
    # in the processors' feed alone. Tag _fpool<p>; the feed gate reads the file's
    # allowed-gap list for this variant in split_accepted/ (<file>.fpool<p>.accepted.csv, each gap
    # listed with its reason).
    const REE_FEED_POOL = let v = tryparse(Float64, get(ENV, "REE_FEED_POOL", "0.5"))
        (v !== nothing && 0 < v < 1) || error("REE_FEED_POOL must be a number in (0, 1)"); v
    end
    REE_FEED_POOL != 0.5 && !CHIP_FEED_V2 && error("REE_FEED_POOL is built for CHIP_FEED_V2=1 only")
    CHIP_FEED_V2 && isempty(LINK_FEED) && error("CHIP_FEED_V2=1 needs REE_FEED")
    CI_CHIPS && CHIP_ADV_NORM && !isempty(LINK_FEED) && !CHIP_FEED_V2 && error("CHIP_ADV_NORM=1 with REE_FEED needs CHIP_FEED_V2=1 (the feed rule that keeps value added)")
    CHIP_FEED_PARTIAL_TEST && println("CHIP_FEED_PARTIAL_TEST=1: DIAGNOSTIC ONLY, the feed link is partial (", join(sort(collect(keys(LINK_FEED))), ", "), ")")
    CI_CHIPS && CHIP_ADV_NORM && !CHIP_FEED_PARTIAL_TEST && !all(in(keys(LINK_FEED)), filter(g -> g != "w" || CHIP_YW, collect(LINK_FEED_REQUIRED))) &&
        error("CHIP_ADV_NORM=1: REE_FEED must name every mineral good ($(join(filter(g -> g != "w" || CHIP_YW, collect(LINK_FEED_REQUIRED)), ", "))); it has $(join(sort(collect(keys(LINK_FEED))), ", "))")
    # CHIP_SIGMA="σD,σM" (needs CI_CHIPS=1): chips' home-import and
    # import-source elasticities, flat over time, in place of the rare-earth block's 0.38
    # and 0.76 rising to 2.0 (e.g. 4.4,8.8: GTAP's values for electronics, chips' parent)
    const CHIP_SIGMA = haskey(ENV, "CHIP_SIGMA") ? let q = tryparse.(Float64, split(ENV["CHIP_SIGMA"], ","))
            (CI_CHIPS && length(q) == 2 && all(x -> x !== nothing && x > 0, q)) || error("CHIP_SIGMA needs CI_CHIPS=1 and two positive numbers σD,σM")
            (q[1], q[2])
        end : nothing
    CHIP_SIGMA === nothing || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_chipsig$(CHIP_SIGMA[1])-$(CHIP_SIGMA[2])")
    # CHIP_SIGMA_ICA="σD": the home-import elasticity of
    # advanced logic chips, in place of the rare-earth block's 0.38. With the China floor
    # (CHIP_PACE_FLOOR) China's home chips sell at a fifth of the import price but buyers
    # barely switch at 0.38. 4.4 = GTAP's electronics value (as CHIP_SIGMA): Chinese AI
    # firms can move to home accelerators (Huawei Ascend). Changes the baseline.
    const CHIP_SIGMA_ICA = haskey(ENV, "CHIP_SIGMA_ICA") ? parse(Float64, ENV["CHIP_SIGMA_ICA"]) : nothing
    CHIP_SIGMA_ICA === nothing || (CHIP_ADV && CHIP_SIGMA_ICA > 0) || error("CHIP_SIGMA_ICA needs CHIP_ADV=1 and a positive σD")
    CHIP_SIGMA_ICA === nothing || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_icasigd$(CHIP_SIGMA_ICA)")
    # CHIP_HOME_SIGMA="chn:ica:17.6[;region:good:σD...]" (a
    # market-led China chip build): the home-import elasticity σD of that chip good in that
    # region only (others keep theirs). With home chips at 0.007% of what China's buyers use
    # in the data, σD 0.38 leaves the home industry unused at any import price; at σD buyers
    # take equal home and import volumes when a home chip costs (hd/hm)^(1/σD) of an import
    # (17.6: 0.58). Baked at build like CHIP_SIGMA: every run of a pair takes the same
    # value (baseline key). Default none. Use with CHIP_PACE_FLOOR as capacity, never with
    # CHIP_HOME_SHIFT (a forced re-weighting, not a market choice).
    const CHIP_HOME_SIGMA = let out = Dict{Tuple{String,String},Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_HOME_SIGMA", ""), r"[;,]")))   # "," too (the PARAM_FROZEN settings file uses ";")
            f = split(x, ":"); length(f) == 3 || error("CHIP_HOME_SIGMA: entries are region:good:σD, got $x")
            v = tryparse(Float64, f[3]); (v !== nothing && isfinite(v) && v > 0) || error("CHIP_HOME_SIGMA: σD must be positive in $x")
            # also the carved minerals, and region "*" = every region
            String(f[2]) in ("ica", "icl", "icm", "ree", "mag", "yt", "ga", "ge", "sb", "w") || error("CHIP_HOME_SIGMA: good must be a carved chip or mineral in $x")   # ICMB: good
            haskey(out, (String(f[1]), String(f[2]))) && error("CHIP_HOME_SIGMA: $(f[1]) $(f[2]) named twice")
            out[(String(f[1]), String(f[2]))] = v
        end
        isempty(out) || CI_CHIPS || error("CHIP_HOME_SIGMA needs CI_CHIPS=1")
        any(k -> k[2] == "ica", keys(out)) && !CHIP_ADV && error("CHIP_HOME_SIGMA on ica needs CHIP_ADV=1")
        isempty(out) || haskey(ENV, "CHIP_HOME_SHIFT") && error("CHIP_HOME_SIGMA is the market-led build: not with CHIP_HOME_SHIFT (forced sourcing)")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_hsig" * join(["$(r == "*" ? "all" : r)$(g)$(v)" for ((r, g), v) in sort(collect(out))], "-"))
        out
    end

    # the (region, good) cells of CHIP_HOME_SIGMA, "*" expanded to every region; a named region overrides "*"
    function home_sigma_cells(regs)
        out = Dict{Tuple{String,String},Float64}()
        for ((r, g), v) in CHIP_HOME_SIGMA; r == "*" && foreach(x -> (out[(x, g)] = v), regs); end
        for ((r, g), v) in CHIP_HOME_SIGMA; r == "*" || (out[(r, g)] = v); end
        out
    end
    # CHIP_HOME_CAP="chn:ica:10[;region:good:m...]" (a
    # replica of Carey with a capped home node; Carey p. 31: China's advanced node has room to
    # grow tenfold): the chip good's output ceiling in that region is at most m x the reference
    # output (dynamic: the baseline's output that year, RareEarthNest pace_mult_cap, policy
    # years with the ceiling on; static: the reference state's, set in the static shock, where
    # the ceiling is otherwise out of reach). Needs CHIP_CAP=pace. Default none.
    const CHIP_HOME_CAP = let out = Dict{Tuple{String,String},Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_HOME_CAP", ""), ";")))
            f = split(x, ":"); length(f) == 3 || error("CHIP_HOME_CAP: entries are region:good:m, got $x")
            v = tryparse(Float64, f[3]); (v !== nothing && isfinite(v) && v >= 1) || error("CHIP_HOME_CAP: m must be at least 1 in $x")
            String(f[2]) in ("ica", "icl", "icm") || error("CHIP_HOME_CAP: good must be ica, icl or icm in $x")   # ICMB: good
            haskey(out, (String(f[2]), String(f[1]))) && error("CHIP_HOME_CAP: $(f[1]) $(f[2]) named twice")
            out[(String(f[2]), String(f[1]))] = v   # (good, region), as RareEarthNest's pace cells
        end
        isempty(out) || (CI_CHIPS && CHIP_CAP == "pace") || error("CHIP_HOME_CAP needs CI_CHIPS=1 and CHIP_CAP=pace")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_hcap" * join(["$(r)$(g)$(v)" for ((g, r), v) in sort(collect(out))], "-"))
        out
    end
    # REE_DEP (default unset = REE_DEP_DEFAULT; the runs use `none`,
    # docs/PARAMETERS.md): each activity's magnet-dependent share φ (the part that splits off as a_re and
    # buys magnets). `measured` = Alfaro (2025) Table A.3 magnet-using products weighted by
    # BEA 2017 detail output: elc 0.29, eeq 0.21, mach 0.30, manuf 0.15, fmp 0.01, eint 0 (dropped);
    # mvh 0.80 (Alfaro codes 336111 cars but not 336112 light trucks and 336120 heavy trucks;
    # coding them like cars gives 0.801, the measured value; 0.40 = the coding
    # gap, `measured_mvh40`). `measured_petro25`:
    # petro 0.25, refining's La/Ce cracking catalysts, which Alfaro's magnet-only
    # weights cannot see (0.25 is an assumption); `measured` has petro 0. Chips and tools keep their fixed content
    # from the split file. Or "a:φ,a:φ,...".
    const REE_DEP_MEASURED = Dict("mvh" => 0.80, "elc" => 0.29, "eeq" => 0.21, "mach" => 0.30, "manuf" => 0.15, "fmp" => 0.01)
    const REE_DEP = let x = strip(get(ENV, "REE_DEP", ""))
        # "none" (the IMF/ECB design; the runs use it): no dependent split at all,
        # every sector buys rare earths and magnets in its own nest
        d = isempty(x) ? REE_DEP_DEFAULT : x == "none" ? Dict{String,Float64}() : x == "measured" ? REE_DEP_MEASURED :
            x == "measured_mvh40" ? merge(REE_DEP_MEASURED, Dict("mvh" => 0.40, "petro" => 0.25)) :   # measured_petro25 with vehicles at 0.40
            x == "measured_petro25" ? merge(REE_DEP_MEASURED, Dict("petro" => 0.25)) :
            Dict(String(strip(first(split(a, ":")))) => parse(Float64, last(split(a, ":"))) for a in split(x, ","))
        all(0 < φ < 1 for φ in values(d)) || error("REE_DEP: shares must be in (0, 1); leave a sector out for none")
        # (REE_DEP is in REE_SETTINGS, so its value is in the file name)
        d
    end
    # REE_DEP_TAKE="g,g;act:g,g;..." (diagnostic option; off by default): the
    # dependent part a_re takes all of its parent's purchases of only these goods; an entry "act:g,g" sets them for one
    # activity, a bare "g,g" for every other (e.g. "ree,mag;petro:ree": refining's catalysts take rare earths only); the
    # other critical materials are shared by φ. Unset = every critical material. In REE_SETTINGS, so in the
    # file name and the baseline key.
    const REE_DEP_TAKE = let out = Dict{String,Vector{String}}()
        for x in filter(!isempty, strip.(split(get(ENV, "REE_DEP_TAKE", ""), ";")))
            a, gs = occursin(":", x) ? strip.(split(x, ":"; limit=2)) : ("*", x)
            haskey(out, a) && error("REE_DEP_TAKE: $a named twice")
            out[String(a)] = String[strip(g) for g in split(gs, ",") if !isempty(strip(g))]
            isempty(out[String(a)]) && error("REE_DEP_TAKE: no goods in $x")
        end
        out
    end
    REE_SPLIT_LOG = NamedTuple[]
    const TOOLS_SIGM = Ref(NaN)
    AI_ACT_ALIAS = Dict{String,String}()
    GTAPE_ACT_ALIAS = AI_ACT_ALIAS   # split activities take their parent's GTAP-E treatment (petro_re as petro)
    function DATA_HOOK!(hData, hParameters, hSets)
        # REE_DEP_SIGMA_OUT (a sensitivity, not a central value):
        # the elasticity between a dependent split a_re and its parent a in making a's
        # commodity (ree_split sigma_out; default 1, unsourced). Higher: buyers move
        # to the part that needs no magnets more easily. In the baseline key (REE_ prefix).
        REE_DEP_SIGMA_OUT = parse(Float64, get(ENV, "REE_DEP_SIGMA_OUT", "1"))
        (isfinite(REE_DEP_SIGMA_OUT) && REE_DEP_SIGMA_OUT > 0) || error("REE_DEP_SIGMA_OUT must be positive")
        # REE_SUPPLY_ETA="good:eta,..." (to align with Shojaeddini et al. 2025): the supply elasticity of the named goods' makers in every region, China included (ree_split eta:
        # the natural-resource share of value added), in place of 0.175 (0.3 magnets), which is Nd/Pr's one-year value
        # applied to every good. Unnamed goods keep _rs_eta. In the baseline key (REE_ prefix)
        # and the reference signature (ref_tag.jl).
        REE_SUPPLY_ETA = let d = Dict(g => _rs_eta(g) for (g, _) in LINK_GOODS)
            for x in filter(!isempty, strip.(split(get(ENV, "REE_SUPPLY_ETA", ""), ",")))
                q = strip.(split(x, ":")); length(q) == 2 || error("REE_SUPPLY_ETA: $x is not good:eta")
                haskey(d, q[1]) || error("REE_SUPPLY_ETA: $(q[1]) is not a carved good")
                v = tryparse(Float64, q[2]); (v !== nothing && isfinite(v) && v > 0) || error("REE_SUPPLY_ETA: bad eta in $x")
                d[String(q[1])] = v
            end
            d
        end
        D, P, S, lg = ree_split(hData, hParameters, hSets; file=LINK_SPLIT_FILE, goods=LINK_GOODS, eta=REE_SUPPLY_ETA, dep=REE_DEP, dep_take=REE_DEP_TAKE, free=LINK_FREE, feed=LINK_FEED, feed_v2=CHIP_FEED_V2, feed_pool=REE_FEED_POOL, firm_floor=(CHIP_ADV_NORM ? 1e-9 : 0.0), chip_own=CHIP_OWNUSE, sigma_out=REE_DEP_SIGMA_OUT, reroute=CHIP_ADV_NORM, tools_cost=TOOLS_COST, cell_swap=CHIP_CELL_SWAP, cost_v2=CHIP_COST_V2, cost_fill=CHIP_COST_FILL)
        # SPLIT_DUMP=<path.csv> (the model's effective base after the split, beside the file):
        # writes every base cell (before the split) and split cell (after) of the chip goods and electronics, by row
        # and by column, then the run goes on. Diagnostic only; no effect on the model.
        if haskey(ENV, "SPLIT_DUMP")
            open(ENV["SPLIT_DUMP"], "w") do io
                println(io, "stage,array,c,a,r,value")
                gs = Set(["ica", "icl", "icm", "elc", "tol"])   # ICMB: good (dump is before the icmb split)
                for (stage, X) in (("base", hData), ("split", D)), (k, M) in X
                    M isa NamedArray || continue
                    nd = ndims(M); nd in (2, 3) || continue
                    ns = names(M)
                    for I in CartesianIndices(M)
                        v = M[I]; v == 0 && continue
                        lab = [string(ns[d][I[d]]) for d in 1:nd]
                        any(l -> l in gs, lab[1:nd-1]) || continue
                        println(io, stage, ",", k, ",", lab[1], ",", nd == 3 ? lab[2] : "", ",", lab[end], ",", v)
                    end
                end
            end
            println("SPLIT_DUMP written: ", ENV["SPLIT_DUMP"])
        end
        CI_CHIPS && !isempty(LINK_FEED) && feed_gate!(lg; strict=CHIP_ADV_NORM, file=LINK_SPLIT_FILE, variant=(REE_FEED_POOL != 0.5 ? "fpool" * replace(get(ENV, "REE_FEED_POOL", ""), "0." => "") : ""))
        CI_CHIPS && floor_gate!(D, LINK_GOODS; strict=CHIP_ADV_NORM)
        CI_CHIPS && CHIP_COST && cost_gate!(lg; strict=CHIP_COST_V2, file=LINK_SPLIT_FILE)
        # the gate compares the file with the base before the feedstock link, which moves fed goods
        # between buyers by design (a second split without feed, for the check only)
        # every chips run prints the gate; only the _advn set (CHIP_ADV_NORM=1) stops on an
        # item that is not on the file's allowed-gap list in split_accepted/; other files print the gate without stopping
        if CI_CHIPS
            if isempty(LINK_FEED)
                split_gate!(hData, D, S, LINK_SPLIT_FILE, lg, LINK_GOODS; strict=CHIP_ADV_NORM)
            else
                D0, _, S0, lg0 = ree_split(deepcopy(hData), deepcopy(hParameters), deepcopy(hSets); file=LINK_SPLIT_FILE, goods=LINK_GOODS, eta=REE_SUPPLY_ETA, dep=REE_DEP, dep_take=REE_DEP_TAKE, free=LINK_FREE, chip_own=CHIP_OWNUSE, sigma_out=REE_DEP_SIGMA_OUT, reroute=CHIP_ADV_NORM, tools_cost=TOOLS_COST, cell_swap=CHIP_CELL_SWAP, cost_v2=CHIP_COST_V2, cost_fill=CHIP_COST_FILL)
                split_gate!(hData, D0, S0, LINK_SPLIT_FILE, lg0, LINK_GOODS; strict=CHIP_ADV_NORM)
                D0 = nothing; S0 = nothing; GC.gc()
            end
        end
        if CHIP_ICMB
            D, P, S, ICMB_LOG[] = icmb_split(D, P, S; parts=ICMB_PARTS_FILE, sigma=CHIP_ICMB_SIGMA, carved=first.(LINK_GOODS))
            AI_ACT_ALIAS["icmb"] = "elc"   # ICMB: in, as elc (icm's parent; one level, the alias is not chained)
        end
        LINK_ACTS[] = string.(collect(S["acts"]))
        if CHIP_SIGMA !== nothing
            for g in ("icl", "icm"), r in string.(collect(S["reg"]))   # with CHIP_ADV, not ica; ICMB: good
                P["esbd"][g, r] = CHIP_SIGMA[1]; P["esbm"][g, r] = CHIP_SIGMA[2]
            end
        end
        CHIP_SIGMA_ICA === nothing || foreach(r -> (P["esbd"]["ica", r] = CHIP_SIGMA_ICA), string.(collect(S["reg"])))
        # CHIP_HOME_SIGMA is NOT set here: the calibration solve does not converge
        # at σD 17.6 or 4.4 (8.8 does: path-sensitive, steps of 1e7 from the tiny home share),
        # so the base is calibrated at the data σD and POST_CAL! switches it analytically
        for ((r, g), v) in home_sigma_cells(string.(collect(S["reg"])))
            r in string.(collect(S["reg"])) || error("CHIP_HOME_SIGMA: no region $r in the model")
            hd = sum(D["vdfb"][g, a, r] for a in S["acts"]); hm = sum(D["vmfb"][g, a, r] for a in S["acts"])
            println("CHIP_HOME_SIGMA: $g in $r σD $(P["esbd"][g, r]) -> $v after calibration; data home/import $(hd / hm); equal volumes at a home price of $((hd / hm)^(1 / v)) x the import's")
        end
        # tools take machinery's own Armington elasticities (not the
        # rare-earth 0.38 / 0.76 ree_split gives a carved good); σM also for RareEarthNest's
        # sourcing (the mean over regions, TOOLS_SIGM)
        if TOOLS_SPLIT
            rr = string.(collect(S["reg"]))
            for r in rr
                P["esbd"]["tol", r] = P["esbd"]["mach", r]; P["esbm"]["tol", r] = P["esbm"]["mach", r]
            end
            TOOLS_SIGM[] = sum(Float64(P["esbm"]["mach", r]) for r in rr) / length(rr)
            println("TOOLS_SPLIT: tol takes mach's esbd/esbm; sourcing σM ", round(TOOLS_SIGM[], digits=3))
        end
        global REE_SPLIT_LOG = lg
        for (g, parent) in LINK_GOODS
            AI_ACT_ALIAS[g] = parent
        end
        for a in keys(REE_DEP)   # "a" -> a_re; "a@grp" -> a_re_grp (rare_earths_data.jl _rs_twin)
            AI_ACT_ALIAS[_rs_twin(a)] = _rs_depbase(a)
        end
        CHIP_ICMB && icmb_lists_check()   # last: it builds the RareEarthNest spec, which needs the hook's settings
        return D, P, S
    end
    # CHIP_HOME_SIGMA after the calibration: set σD, then recalibrate each
    # domestic/imported nest of the good in the region (firms qfdqfm, households qpdqpm,
    # government qgdqgm, investment qidqim) at the calibrated base's prices and quantities:
    # α_i ∝ p_i q_i^(1/σ), keeping each cell's Σα (the model's normalisation), and γ from the
    # demand q_i = (Q/γ)(α_i A^(1/(1-σ))/p_i)^σ, A = Σ α_j^σ p_j^(1-σ). The base then solves
    # the model at the new σD as it is; checked below to 1e-9 on both sides of every cell.
    if !isempty(CHIP_HOME_SIGMA)
        function POST_CAL!()
            nf(x) = Float64(x)
            nests = (("α_qfdqfm", "γ_qfdqfm", "pfd", "pfm", "qfd", "qfm", "qfa", true), ("α_qpdqpm", "γ_qpdqpm", "ppd", "ppm", "qpd", "qpm", "qpa", false),
                     ("α_qgdqgm", "γ_qgdqgm", "pgd", "pgm", "qgd", "qgm", "qga", false), ("α_qidqim", "γ_qidqim", "pid", "pim", "qid", "qim", "qia", false))
            worst = 0.0; n = 0
            for ((r, g), σ) in home_sigma_cells(string.(collect(mc.sets["reg"])))
                mc.parameters["esubd"][g, r] = σ
                for (ka, kg, kpd, kpm, kqd, kqm, kQ, byact) in nests
                    haskey(cal, ka) || continue
                    for a in (byact ? string.(collect(mc.sets["acts"])) : [nothing])
                        ix = byact ? (g, a, r) : (g, r)
                        p = [nf(cal[kpd][ix...]), nf(cal[kpm][ix...])]; q = [nf(cal[kqd][ix...]), nf(cal[kqm][ix...])]; Q = nf(cal[kQ][ix...])
                        α0 = [nf(cal[ka]["dom", ix...]), nf(cal[ka]["imp", ix...])]
                        (all(isfinite, [p; q; Q; α0]) && all(>(0), [p; q; Q])) || continue
                        θ = p .* q .^ (1 / σ); α = sum(α0) .* θ ./ sum(θ)
                        A = sum(α .^ σ .* p .^ (1 - σ))
                        γ = Q * (α[1] * A^(1 / (1 - σ)) / p[1])^σ / q[1]
                        chk = GlobalTradeAnalysisProjectModelV7.ces(Q, p, α, σ, γ)
                        worst = max(worst, maximum(abs.(chk ./ q .- 1)))
                        for (k, side) in enumerate(("dom", "imp"))
                            cal[ka][side, ix...] = α[k]; mc.data[ka][side, ix...] = α[k]
                        end
                        cal[kg][ix...] = γ; mc.data[kg][ix...] = γ; n += 1
                    end
                end
            end
            worst < 1e-9 || error("CHIP_HOME_SIGMA: the recalibrated nests miss the base by $worst")
            rebuild_model!(mc)
            println("CHIP_HOME_SIGMA: σD switched after calibration, $n nest cells recalibrated (worst demand gap $worst); model rebuilt")
        end
    end
    const REE_REGIONS_CSV = get(ENV, "REGIONS_CSV", "inputs/regions.csv")
    const REE_US_BLOC = [String(f[1]) for f in (split(l, ",") for l in Iterators.drop(eachline(REE_REGIONS_CSV), 1)) if f[2] == "us_bloc"]
    const REE_CN_BLOC = [String(f[1]) for f in (split(l, ",") for l in Iterators.drop(eachline(REE_REGIONS_CSV), 1)) if f[2] == "cn_bloc"]
    const REE_ALL = [String(split(l, ",")[1]) for l in Iterators.drop(eachline(REE_REGIONS_CSV), 1)]
    # the buyers a licence denial names (DENIAL): the chip plants and the AI hardware host;
    # not the toolmakers
    const DENIAL_BUYERS = [intersect(first.(LINK_GOODS), ["ica", "icl", "icm"]); "ict"]   # ICMB: out (own fab icm only)
    # LINK_CAPS: (name, good, destinations, cut) blocks and their sources
    function link_caps(str)
        bl = Tuple{String,String,Vector{String},Float64}[]; src = Dict{String,Vector{String}}(); buy = Dict{String,Vector{String}}()
        # a dash list may mix blocs and regions, e.g. US_BLOC-asia_us-asia_cn (e.g.
        # tools exported from Singapore and Malaysia plants of US toolmakers)
        reg1(x) = x == "US_BLOC" ? REE_US_BLOC : x == "CN_BLOC" ? REE_CN_BLOC : x == "ALL" ? REE_ALL : [String(x)]
        regs(x) = unique(reduce(vcat, [reg1(y) for y in split(x, "-")]))
        for x in filter(!isempty, strip.(split(str, ";")))
            q = strip.(split(x, ":")); length(q) in (5, 6) || error("LINK_CAPS: $x is not name:good:sources:destinations:cut[:buyers]")
            length(q) == 6 && (buy[String(q[1])] = q[6] == "DENIAL" ? DENIAL_BUYERS : String.(split(q[6], "-")))
            # ICMB: memory buyer caps also cap the back-end's die imports (otherwise, under a memory buyer cap, China's
            # back-end imports capped memory as dies and passes it on to ICT at home, a bypass of 1.2-1.6). icmb is a buyer of good icm in the destination like any other: with CHIP_ICMB a
            # buyer cap on good icm names icmb too (a copy, so DENIAL_BUYERS itself stays without icmb).
            length(q) == 6 && CHIP_ICMB && q[2] == "icm" && !("icmb" in buy[String(q[1])]) && (buy[String(q[1])] = [buy[String(q[1])]; "icmb"]; ICMB_CAPPED[] = true)   # ICMB: in (memory buyer caps)
            # allowed with CHIP_TOOLS_INV_SIGMA: the tools leave the Leontief investment
            # bundle (ToolsInvest), and their shortfall reaches chip capacity through CHIP_TOOLS_RECV
            length(q) == 6 && "tol" in buy[String(q[1])] && isempty(get(ENV, "CHIP_TOOLS_INV_SIGMA", "")) && error("LINK_CAPS: no cap on toolmakers' purchases (without CHIP_TOOLS_INV_SIGMA tools are investment goods in a Leontief bundle, so cutting toolmakers' output cuts whole investment; CHIP_TOOLS_INV_SIGMA takes them out of it)")
            length(q) == 6 && "tol" in buy[String(q[1])] && get(ENV, "CHIP_TOOLS_RECV", "") != "1" && error("LINK_CAPS: a cap on toolmakers' purchases needs CHIP_TOOLS_RECV=1 (the tools' shortfall reaches chip capacity only through tools received)")
            q[2] == "tol" && error("LINK_CAPS: no trade cap on tools (investment is a Leontief bundle; equipment controls act on chip capacity, CHIP_TOOLS_LINK)")
            q[2] in first.(LINK_GOODS) || error("LINK_CAPS: $(q[2]) is not a critical good here ($(join(first.(LINK_GOODS), ", ")))")
            c = parse(Float64, q[5]); 0 <= c < 1 || error("LINK_CAPS: cut $c not in [0, 1)")
            s = regs(q[3]); d = regs(q[4])
            all(in(REE_ALL), [s; d]) || error("LINK_CAPS: unknown region in $x")
            push!(bl, (String(q[1]), String(q[2]), d, c)); src[String(q[1])] = s
        end
        bl, src, buy
    end
    const ICMB_CAPPED = Ref(false)
    # LINK_REROUTE="r1-r2[:g1,g2]" or "NONBLOC[:goods]" (default off = unset): China's
    # mineral caps leak through third countries: without it, Japan buys China-bloc rare earths via
    # asia_cn and vnm (uncapped, outside the US bloc) and sells magnets on to Korea and the EU. With
    # the switch, each whole-flow cap from chn alone on a mineral (all minerals, or the listed goods)
    # gets a twin block <name>_rr: the listed regions' pooled flows of that good to the same
    # destinations are held at their reference flow (LINK_CAP_REF, else the baseline), cut 0.001
    # (the token), in every year where the parent's cut is above zero, open otherwise (its path is
    # the parent's final path, after stocks). Rent rule: the parent's (exporter or importer list).
    # A stand-in for rules of origin on re-routed China-origin material: the third countries keep
    # their reference trade with the bloc but cannot grow it to fill the gap. Tag _rr<digest>.
    const LINK_REROUTE_OF = Dict{String,String}()
    const LINK_REROUTE_SKIP_RR = let v = get(ENV, "LINK_REROUTE_SKIP_RR", "0")
        v in ("0", "1") || error("LINK_REROUTE_SKIP_RR is 0 or 1")
        v == "1"
    end
    const LINK_REROUTE_SKIPPED = String[]   # caps to re-routing regions left without a twin (LINK_REROUTE_SKIP_RR=1)
    # LINK_REROUTE_GROW="r1,r2" (exempts named primary
    # producers: Malaysia/Lynas and Kazakhstan in asia_cn, Vietnam in vnm; Australia is in the US bloc): with LINK_REROUTE,
    # these regions get their own twin per parent cap, held at the reference flow times their own output-path index for
    # the good (REE_CAP_PATH_REG, else REE_CAP_PATH; 1 for a good with no path), so their exports to the bloc can grow as
    # fast as their own capacity may, but no faster (re-routed China-origin material shares that headroom). The other
    # re-routing regions keep the pooled twin at the reference flow. Default unset: no growing twins. Tag _rrg<sha6>.
    # Entries "r" (every mineral) or "r:g1+g2" (those goods only, so that only named primary
    # producers grow, e.g. "asia_cn:ga+ree,vnm:ree+w"). Set without LINK_REROUTE it is an error.
    const LINK_REROUTE_GROW_SPEC = String.(filter(!isempty, strip.(split(get(ENV, "LINK_REROUTE_GROW", ""), ","))))
    const LINK_REROUTE_GROW = [String(split(x, ":")[1]) for x in LINK_REROUTE_GROW_SPEC]
    const LINK_REROUTE_GROW_GOODS = Dict{String,Vector{String}}(String(split(x, ":")[1]) => (occursin(":", x) ? String.(split(split(x, ":"; limit=2)[2], "+")) : String[]) for x in LINK_REROUTE_GROW_SPEC)
    allunique(LINK_REROUTE_GROW) || error("LINK_REROUTE_GROW: a region is named twice")
    !isempty(LINK_REROUTE_GROW) && isempty(strip(get(ENV, "LINK_REROUTE", ""))) && error("LINK_REROUTE_GROW needs LINK_REROUTE")
    const LINK_REROUTE_GROW_OF = Dict{String,Tuple{String,String,String}}()   # twin => (parent, good, region)
    const LINK_REROUTE_GROW_DEST = Dict{String,Vector{String}}()   # growing twin => its destinations
    const LINK_GROW_PATHS = Dict{String,Vector{Tuple{Int,Float64}}}()   # growing twin => (year, cap multiplier) steps
    function link_reroute(bl, src, buy)
        v = strip(get(ENV, "LINK_REROUTE", "")); isempty(v) && return bl, src, buy
        q = split(v, ":"); length(q) in (1, 2) || error("LINK_REROUTE: $v is not regions[:goods]")
        # NONBLOC: every region outside the US bloc but chn. Under the caps
        # China's exports to nearly every such region rise above the pair's for the capped
        # minerals and their exports to the bloc rise with them (asia_cn, vnm, asia_us, ind, rus, afr_cn,
        # oth_us, oth_cnbloc, tur, mex, bra, idn, sau), so the twins pool all of them.
        rr = q[1] == "NONBLOC" ? [r for r in REE_ALL if !(r in REE_US_BLOC) && r != "chn"] : unique(String.(split(q[1], "-")))
        all(in(REE_ALL), rr) || error("LINK_REROUTE: unknown region in $v")
        ("chn" in rr || any(in(REE_US_BLOC), rr)) && error("LINK_REROUTE: the regions are third countries (not chn, not the US bloc)")
        gs = length(q) == 2 ? String.(split(q[2], ",")) : MINERALS
        all(in(MINERALS), gs) || error("LINK_REROUTE: goods must be minerals ($(join(MINERALS, ", ")))")
        # twins only where the regions trade the good with the destinations at all: a block with no
        # flows stops RareEarthNest, so read the reference file's first year (zero there = no cell)
        haskey(ENV, "LINK_CAP_REF") || error("LINK_REROUTE needs LINK_CAP_REF (the twins' reference flows)")
        ref = Dict{Tuple{String,String,String},Float64}(); y0 = typemax(Int)
        for l in eachline(ENV["LINK_CAP_REF"])
            f = split(l, ","); (length(f) == 5 && all(isdigit, f[1])) || continue
            y = parse(Int, f[1]); y < y0 && (empty!(ref); y0 = y); y == y0 || continue
            f[3] in rr && (ref[(String(f[2]), String(f[3]), String(f[4]))] = parse(Float64, f[5]))
        end
        all(gg -> all(in(MINERALS), gg), values(LINK_REROUTE_GROW_GOODS)) || error("LINK_REROUTE_GROW: goods must be minerals ($(join(MINERALS, ", ")))")
        all(in(rr), LINK_REROUTE_GROW) || error("LINK_REROUTE_GROW: $(join(LINK_REROUTE_GROW, ",")) must be among the re-routing regions ($(join(rr, "-")))")
        bl2 = copy(bl); src2 = copy(src)
        for (k, g, d, c) in bl
            (g in gs && src[k] == ["chn"] && !haskey(buy, k)) || continue
            # LINK_REROUTE_SKIP_RR=1 (for an all-destinations case; off by default):
            # a cap whose destinations are ALL re-routing regions (China's own cut to a third country) gets no twin and is
            # left as a plain whole-flow cap; caps to the bloc keep their twins. A cap that mixes re-routing
            # and other destinations still stops. Tag _rrskip only when a cap was skipped.
            if LINK_REROUTE_SKIP_RR && all(in(rr), d)
                push!(LINK_REROUTE_SKIPPED, k); continue
            end
            # this good's growing regions (a region with a goods list grows only for those goods; pooled for the rest)
            rg = [r for r in LINK_REROUTE_GROW if isempty(LINK_REROUTE_GROW_GOODS[r]) || g in LINK_REROUTE_GROW_GOODS[r]]
            rp = [r for r in rr if !(r in rg)]   # the pooled twin's regions
            sum((get(ref, (g, s, x), 0.0) for s in rr for x in d); init=0.0) > 0 || (println("LINK_REROUTE: no twin for $k (no $g flows from $(join(rr, "-")) in $y0)"); continue)
            any(in(rr), d) && error("LINK_REROUTE: cap $k already names a re-routing region as a destination")
            if sum((get(ref, (g, s, x), 0.0) for s in rp for x in d); init=0.0) > 0
                n = k * "_rr"; any(b -> b[1] == n, bl) && error("LINK_REROUTE: a cap is already named $n")
                push!(bl2, (n, g, d, c > 0 ? 0.001 : 0.0)); src2[n] = rp; LINK_REROUTE_OF[n] = k
            end
            for r in rg
                sum((get(ref, (g, r, x), 0.0) for x in d); init=0.0) > 0 || (println("LINK_REROUTE_GROW: no twin for $k from $r (no $g flows in $y0)"); continue)
                n = k * "_rr_" * r; any(b -> b[1] == n, bl) && error("LINK_REROUTE: a cap is already named $n")
                push!(bl2, (n, g, d, c > 0 ? 0.001 : 0.0)); src2[n] = [r]; LINK_REROUTE_OF[n] = k; LINK_REROUTE_GROW_OF[n] = (k, g, r); LINK_REROUTE_GROW_DEST[n] = collect(d)
            end
        end
        isempty(LINK_REROUTE_GROW) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_rrg" * bytes2hex(sha256(join(LINK_REROUTE_GROW_SPEC, ",")))[1:6])
        isempty(LINK_REROUTE_OF) && error("LINK_REROUTE: no whole-flow mineral cap from chn alone to twin")
        if !isempty(LINK_REROUTE_SKIPPED)
            println("LINK_REROUTE_SKIP_RR: $(length(LINK_REROUTE_SKIPPED)) caps to re-routing regions left without a twin: ", join(sort(LINK_REROUTE_SKIPPED), ", "))
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_rrskip"
        end
        ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_rr" * bytes2hex(sha256(v))[1:6]
        println("LINK_REROUTE: ", join(sort(collect(keys(LINK_REROUTE_OF))), ", "), " (sources ", join(rr, "-"), ")")
        bl2, src2, buy
    end
    const LINK_BLOCKS, LINK_SOURCES, LINK_BUYERS = link_reroute(link_caps(get(ENV, "LINK_CAPS", ""))...)
    # LINK_CAPS_STACK=1 (off by default): a buyer cap
    # (sixth field) may cap the named buyers' imports of a good on a route that a whole-flow cap already
    # cuts (RareEarthNest stack_buyers), e.g. a refusal to chip plants on top of today's yttrium and
    # tungsten caps. Each limit keeps its own wedge and rent rule (whole-flow: LINK_RENT_EXPORTER or
    # importer; buyer cap: the importer's tfm revenue, or the seller's through at_xfer when named in LINK_RENT_EXPORTER).
    const LINK_CAPS_STACK = let v = get(ENV, "LINK_CAPS_STACK", "0")
        v in ("0", "1") || error("LINK_CAPS_STACK is 0 or 1")
        v == "1" && isempty(LINK_BUYERS) && error("LINK_CAPS_STACK=1: no buyer cap in LINK_CAPS")
        v == "1" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_stk")
        v == "1"
    end
    # LINK_BUYER_CUT_TOTAL=b1,b2,... (default unset = as above): the named buyer caps cut the buyers' TOTAL reference
    # imports, cap = (1 - cut) x f, instead of the capped sources' part only (RareEarthNest buyer_cut_total). Used by
    # the targeted refusals, whose cut is a share of the plants' total use. Each name must be a buyer cap (sixth field)
    # in LINK_CAPS. Tag _bct<digest>.
    const LINK_BUYER_CUT_TOTAL = let v = strip(get(ENV, "LINK_BUYER_CUT_TOTAL", ""))
        ks = String.(filter(!isempty, strip.(split(v, ","))))
        for k in ks
            haskey(LINK_BUYERS, k) || error("LINK_BUYER_CUT_TOTAL: $k is not a buyer cap in LINK_CAPS")
        end
        allunique(ks) || error("LINK_BUYER_CUT_TOTAL: a block is named twice")
        isempty(ks) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_bct" * bytes2hex(sha256(join(sort(ks), ",")))[1:6])
        ks
    end
    # LINK_MU_STEP=x (default 0 = off): mu continuation for the MINERAL buyer caps (RareEarthNest mu_step): in a stepped solve a closing cap's
    # smoothing starts at x and falls geometrically to the usual mu by the last step, so the final equations are the usual ones. Tag _mus.
    const LINK_MU_STEP = let v = parse(Float64, get(ENV, "LINK_MU_STEP", "0"))
        (v == 0 || 1e-4 <= v <= 2) || error("LINK_MU_STEP is 0 (off) or in [1e-4, 2]")
        v > 0 && !any(b -> haskey(LINK_BUYERS, b[1]) && !(b[2] in ("ica", "icl", "icm")), LINK_BLOCKS) && error("LINK_MU_STEP: no mineral buyer cap in LINK_CAPS")   # ICMB: good (icm memory caps are chip caps, not minerals)
        v > 0 && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_mus")
        v
    end
    ICMB_CAPPED[] && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_icmbcap"; println("CHIP_ICMB: memory buyer caps also cap icmb's die imports (tag _icmbcap)"))
    # LINK_CAPS_EXEMPT_MAKERS=1 (default 0 = off):
    # whole-flow caps on chips (ica, icl, icm; no sixth field) become caps on every activity's
    # imports except the chip makers' (ica, icl, icm) and the toolmakers' (no cap on tol, as
    # in link_caps), as buyer caps (RareEarthNest block_buyers; the wedge on those buyers'
    # tfm, so the rent is the importer's). Why: a whole-flow cap also caps the makers' own-use
    # (a maker buying chips of its own type, at fixed proportions, mostly imported), so at a
    # deep cut the home industry cannot make chips. Final demand's
    # imports of chips are left uncapped (buyer caps cover activities). Not with LINK_CAP_REF
    # on those blocks (needs buyer-mode files) and, in dynamic runs, no_ai only.
    # LINK_CAPS_EXEMPT_MAKERS=route (=1 pools the
    # cap over every source and puts the wedge on every source): the chip whole-flow caps stay
    # caps on the capped routes (sources -> destinations) only, with the wedge on those routes'
    # tms (rent_importer, forced), and the chip makers and toolmakers (ica, icl, icm, tol) are
    # exempt: their tfm takes the route wedges off their import price, and the cap is
    # (1 - c) x route flow + c x the makers' part of it (RareEarthNest exempt_makers). Every
    # other buyer, final demand included, faces the cut. With LINK_CAP_REF the file must be a
    # plain buyer-mode one that holds no cut (capref_no_controls.csv; make_capref_blend.jl
    # "ica:0:0;icm:0:0" buyer=<sources>), since the cap applies the cut itself.
    const LINK_EXEMPT_ROUTE = get(ENV, "LINK_CAPS_EXEMPT_MAKERS", "0") == "route"
    const LINK_EXEMPT_MAKERS = let v = get(ENV, "LINK_CAPS_EXEMPT_MAKERS", "0")
        v in ("0", "1", "route") || error("LINK_CAPS_EXEMPT_MAKERS is 0, 1 or route")
        v != "0" && !any(b -> !haskey(LINK_BUYERS, b[1]) && b[2] in ("ica", "icl", "icm"), LINK_BLOCKS) &&   # ICMB: good
            error("LINK_CAPS_EXEMPT_MAKERS=$v: no whole-flow cap on a chip good in LINK_CAPS")
        if v == "route"
            haskey(ENV, "LINK_CAP_REF") && !occursin("no_controls", basename(ENV["LINK_CAP_REF"])) &&
                error("LINK_CAPS_EXEMPT_MAKERS=route: LINK_CAP_REF must be the reference file with no chip controls (capref_no_controls.csv); the cap applies LINK_CAPS' cut")
            any(b -> !haskey(LINK_BUYERS, b[1]) && b[2] in ("ica", "icl", "icm") && b[4] < 0.01, LINK_BLOCKS) &&   # ICMB: good
                error("LINK_CAPS_EXEMPT_MAKERS=route: the chip caps carry the cut (no 0.001 token)")
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_exmkr"
        end
        # with LINK_CAP_REF (an all-buyer cut with AI on): the file
        # must be buyer-mode (make_capref_blend.jl buyer=<sources>) and holds the cut, checked
        # below as for any buyer cap; without it, no_ai runs only
        v == "1" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_exmk")
        v == "1"
    end
    # the route-mode blocks and their exempt activities (set once the data hook has run)
    link_exempt() = !LINK_EXEMPT_ROUTE ? Dict{String,Vector{String}}() :
        (isempty(LINK_ACTS[]) && error("LINK_CAPS_EXEMPT_MAKERS=route: the activities are set in the data hook, which has not run");
         Dict(k => [a for a in CHIP_MAKER_ACTS if a in LINK_ACTS[]] for (k, g, _, _) in LINK_BLOCKS if !haskey(LINK_BUYERS, k) && g in ("ica", "icl", "icm")))
    const LINK_ACTS = Ref{Vector{String}}(String[])   # the model's activities, set in DATA_HOOK!
    const ICMB_LOG = Ref{Any}(nothing)
    # the icmb decisions (table at CHIP_MAKER_ACTS) tested on the lists as built; fails the build on any miss.
    # A line of this file naming "icm" must carry its decision ("ICMB:") or build from CHIP_MAKER_ACTS, so a new
    # chip-activity list cannot be added without one.
    function icmb_lists_check()
        bad = [i for (i, l) in enumerate(eachline(joinpath(LINK_DIR, "run_link.jl"))) if occursin("\"icm\"", l) && !startswith(lstrip(l), "#") && !occursin("ICMB:", l) && !occursin("CHIP_MAKER_ACTS", l)]
        isempty(bad) || error("CHIP_ICMB: run_link.jl lines $(join(bad, ", ")) name icm without an icmb decision (ICMB: ...)")
        "icmb" in LINK_ACTS[] || error("CHIP_ICMB: icmb is not an activity after the split")
        "icmb" in CHIP_MAKER_ACTS || error("CHIP_ICMB: icmb must be an exempt maker")
        "icmb" in DENIAL_BUYERS && error("CHIP_ICMB: icmb must not be a DENIAL buyer")
        # ICMB: only memory caps name icmb (its purchases of other goods are not chip-control targets)
        any(((k, v),) -> "icmb" in v && Dict(b[1] => b[2] for b in LINK_BLOCKS)[k] != "icm", collect(LINK_BUYERS)) && error("CHIP_ICMB: a LINK_CAPS buyer list on a good other than memory names icmb")   # ICMB: other goods out
        all(((k, v),) -> Dict(b[1] => b[2] for b in LINK_BLOCKS)[k] != "icm" || "icmb" in v, collect(LINK_BUYERS)) || error("CHIP_ICMB: a memory buyer cap leaves out the back-end icmb")   # ICMB: memory caps in
        for (k, v) in link_exempt()
            "icmb" in v || error("CHIP_ICMB: route block $k does not exempt icmb")
        end
        LINK_EXEMPT_MAKERS && for (k, v) in link_buyers()
            haskey(LINK_BUYERS, k) && continue
            "icmb" in v && error("CHIP_ICMB: exempt-maker block $k caps icmb")
        end
        "icmb" in CHIP_GOODS && error("CHIP_ICMB: icmb is not a chip good (pace, shrink, tools act on own fab icm)")
        any(k -> "icmb" in k, keys(CHIP_PACE_BASE)) && error("CHIP_ICMB: the pace base names icmb")
        "icmb" in ree_content() || error("CHIP_ICMB: icmb must be a fixed-content buyer")
        ("icmb" in first.(LINK_GOODS) || "icmb" in LINK_FREE || "icmb" in LINK_CURVE) && error("CHIP_ICMB: icmb must not be a RareEarthNest good")
        get(AI_ACT_ALIAS, "icmb", "") == "elc" || error("CHIP_ICMB: AI_ACT_ALIAS must map icmb to elc")
        println("CHIP_ICMB: list decisions checked (exempt maker in, DENIAL out, buyer caps out, chip goods/pace out, fixed content in, AI alias elc)")
    end
    function link_buyers()
        LINK_EXEMPT_MAKERS || return LINK_BUYERS
        isempty(LINK_ACTS[]) && error("LINK_CAPS_EXEMPT_MAKERS: the activities are set in the data hook, which has not run")
        out = copy(LINK_BUYERS)
        for (k, g, _, _) in LINK_BLOCKS
            (haskey(LINK_BUYERS, k) || !(g in ("ica", "icl", "icm"))) && continue   # ICMB: good
            out[k] = [a for a in LINK_ACTS[] if !(a in CHIP_MAKER_ACTS)]
        end
        out
    end
    # LINK_DENY="good:sources:destinations:c:p:first_year[:buyers];...":
    # a licence denial in price form. The named buyers
    # (default DENIAL_BUYERS; a dash list of activities otherwise) in each destination pay an
    # import tax power on the good of baseline x (1 + p x c x the sources' share of the
    # destination's imports in the baseline that year), from first_year: c = the share of
    # their supply from the sources that is denied, p = the ex-China price premium (West/China
    # price ratio - 1, from observed 2025-26 prices). They
    # re-source at the premium rather than cut output (a quantity cap on these buyers, who
    # have fixed content and no home supply, can only be met by cutting chip output; keep
    # LINK_CAPS buyer caps for a short rationing stress, one block per destination).
    # Revenue: the importing region's tax income (a tax-equivalent of the premium paid to
    # other suppliers; report it with the wasted-rent bound). Lists as in LINK_CAPS.
    const LINK_DENY = let out = Tuple{String,Vector{String},Vector{String},Vector{String},Float64,Int}[]
        reg1(x) = x == "US_BLOC" ? REE_US_BLOC : x == "CN_BLOC" ? REE_CN_BLOC : x == "ALL" ? REE_ALL : [String(x)]
        regs(x) = unique(reduce(vcat, [reg1(y) for y in split(x, "-")]))
        for x in filter(!isempty, strip.(split(get(ENV, "LINK_DENY", ""), ";")))
            q = strip.(split(x, ":")); length(q) in (6, 7) || error("LINK_DENY: $x is not good:sources:destinations:c:p:first_year[:buyers]")
            q[1] in first.(LINK_GOODS) && q[1] != "tol" || error("LINK_DENY: $(q[1]) is not a critical good here (tools excluded)")
            c = parse(Float64, q[4]); pp = parse(Float64, q[5]); y0 = parse(Int, q[6])
            (0 <= c <= 1 && 0 <= pp <= 200 && 2023 <= y0 <= 2040) || error("LINK_DENY: c in [0, 1], p in [0, 200], first year 2023-2040 ($x)")
            b = length(q) == 7 && q[7] != "DENIAL" ? String.(split(q[7], "-")) : DENIAL_BUYERS
            "tol" in b && error("LINK_DENY: not on toolmakers")
            s_ = regs(q[2]); d_ = regs(q[3]); all(in(REE_ALL), [s_; d_]) || error("LINK_DENY: unknown region in $x")
            push!(out, (String(q[1]), s_, d_, b, pp * c, y0))
        end
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_deny" * bytes2hex(sha256(ENV["LINK_DENY"]))[1:8])
        out
    end
    # LINK_RENT_IMPORTER="name,name": these caps are bans, not quotas
    # the exporter sells: the scarcity rent stays in the importing region and the
    # exporters only lose sales (RareEarthNest rent_importer). For the chip controls.
    const LINK_RENT_IMPORTER = let v = String.(filter(!isempty, strip.(split(get(ENV, "LINK_RENT_IMPORTER", ""), ","))))
        [v; sort([n for (n, k) in LINK_REROUTE_OF if k in v])]   # LINK_REROUTE twins take the parent's rule
    end
    all(in(first.(LINK_BLOCKS)), LINK_RENT_IMPORTER) || error("LINK_RENT_IMPORTER names no cap in LINK_CAPS")
    isempty(LINK_RENT_IMPORTER) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_rentimp" * bytes2hex(sha256(ENV["LINK_RENT_IMPORTER"]))[1:6])
    # CHIP_PREMIUM_TO="good:share:region[-region];..." (needs
    # CHIP_CAP=pace): that share of the growth ceiling's scarcity premium on the good is
    # paid to the listed regions (equal weights) instead of the region that makes the chip
    # (RareEarthNest pace_rent, AiTasks transfer). China-bloc makers keep theirs (their
    # customers are Chinese designers). The runs use "ica:0.7:usa": the designer sets the price
    # of a scarce AI chip and the foundry is paid a contract price that moves slowly (TSMC
    # wafer prices reported up 3 to 10% in 2026; Nvidia gross margin 71.1% in fiscal 2026),
    # so the premium is split as the chip's price is (1 - AI_CHIP_FAB to the designer), and
    # the designers of AI chips are almost all US firms (Nvidia 2026 gross margin; docs/PARAMETERS.md).
    # Memory and mature logic are sold by their makers: their premium stays with the maker.
    const CHIP_PREMIUM_TO = let out = Dict{String,Tuple{Float64,Dict{String,Float64},Vector{String}}}()
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_PREMIUM_TO", ""), ";")))
            q = strip.(split(x, ":")); length(q) == 3 || error("CHIP_PREMIUM_TO: $x is not good:share:regions")
            rs = String.(split(q[3], "-"))
            out[String(q[1])] = (parse(Float64, q[2]), Dict(r => 1 / length(rs) for r in rs), REE_CN_BLOC)
        end
        isempty(out) || CHIP_CAP == "pace" || error("CHIP_PREMIUM_TO needs CHIP_CAP=pace")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_prem" * replace(ENV["CHIP_PREMIUM_TO"], ":" => "", ";" => "-"))
        out
    end
    # LINK_TAX="good:sources:destinations:t;..." (the export
    # tax sensitivity, more neutral than a cap): an export tax at rate t on those flows,
    # phased in from REE_START over REE_PHASE years like a cut (RareEarthNest taxes). It
    # fixes the price wedge and lets the quantity adjust, where a cap fixes the quantity.
    # Revenue to the exporting region, as a cap's rent. Policy runs only.
    function link_tax(str)
        out = Tuple{String,Vector{String},Vector{String},Float64}[]
        regs(x) = x == "US_BLOC" ? REE_US_BLOC : x == "CN_BLOC" ? REE_CN_BLOC : x == "ALL" ? REE_ALL : String.(split(x, "-"))
        for x in filter(!isempty, strip.(split(str, ";")))
            q = strip.(split(x, ":")); length(q) == 4 || error("LINK_TAX: $x is not good:sources:destinations:t")
            q[1] in first.(LINK_GOODS) || error("LINK_TAX: $(q[1]) is not a critical good here")
            t = parse(Float64, q[4]); 0 < t <= 5 || error("LINK_TAX: rate $t not in (0, 5]")
            s = regs(q[2]); d = regs(q[3])
            all(in(REE_ALL), [s; d]) || error("LINK_TAX: unknown region in $x")
            push!(out, (String(q[1]), s, d, t))
        end
        out
    end
    const LINK_TAX = link_tax(get(ENV, "LINK_TAX", ""))
    haskey(ENV, "LINK_TAX") && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tax" * bytes2hex(sha256(ENV["LINK_TAX"]))[1:8])
    # LINK_TAX_TO="region[-region]" (without it, Taiwan gains from the fee
    # revenue on its own chip exports): the fee revenue above the baseline's export tax is
    # paid to these regions in equal shares (the controlling country charges the fee),
    # through AiTasks' at_xfer (RareEarthNest tax_to). Without it the exporter keeps it.
    const LINK_TAX_TO = let rs = filter(!isempty, String.(split(get(ENV, "LINK_TAX_TO", ""), "-")))
        isempty(rs) || !isempty(LINK_TAX) || error("LINK_TAX_TO needs LINK_TAX")
        all(in(REE_ALL), rs) || error("LINK_TAX_TO: unknown region in $(ENV["LINK_TAX_TO"])")
        isempty(rs) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_taxto" * join(rs, "-"))
        Dict(r => 1 / length(rs) for r in rs)
    end
    function chip_tools(str)
        out = Dict{String,Tuple{Int,Float64}}()
        isempty(str) && return out
        (CI_CHIPS && CHIP_CAP in ("lag", "pace")) || error("CHIP_TOOLS needs CI_CHIPS=1 and CHIP_CAP=lag or pace")
        for x in filter(!isempty, strip.(split(str, ";")))
            q = strip.(split(x, ":")); length(q) == 3 || error("CHIP_TOOLS: $x is not regions:year:s")
            rs = q[1] == "US_BLOC" ? REE_US_BLOC : q[1] == "CN_BLOC" ? REE_CN_BLOC : String.(split(q[1], "-"))
            all(in(REE_ALL), rs) || error("CHIP_TOOLS: unknown region in $x")
            y = parse(Int, q[2]); sc = parse(Float64, q[3]); 0 < sc <= 1 || error("CHIP_TOOLS: s must be in (0, 1]")
            foreach(r -> (out[r] = (y, sc)), rs)
        end
        out
    end
    isempty(CHIP_TOOLS) || (chip_tools(CHIP_TOOLS); ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tools" * bytes2hex(sha256(CHIP_TOOLS))[1:8])
    # CHIP_TOOLS_SHARE="good:w,...": the share of the limited regions'
    # capacity of each good that CHIP_TOOLS reaches. icm:0.45 = the Chinese-owned share of
    # China's memory output (approximate: CXMT about 10% of world DRAM, YMTC about 12% of
    # NAND; SK hynix Wuxi 35-40% of its DRAM, Dalian about 30% of its NAND, Samsung Xi'an
    # 30-40% of its NAND; TrendForce, Korea JoongAng Daily, Korea Times 2025-26). The
    # Korean-owned rest may grow (its owners build at home). Default: all capacity.
    # CHIP_PACE_CAPACITY=1: the output ceiling grows from last year's
    # ceiling (capacity built) as well as from output, so a dip does not lose capacity
    # growth for good (RareEarthNest pace_capacity). Policy runs only; data only.
    const CHIP_PACE_CAPACITY = get(ENV, "CHIP_PACE_CAPACITY", "0") == "1"
    CHIP_PACE_CAPACITY && (CHIP_CAP == "pace" || error("CHIP_PACE_CAPACITY needs CHIP_CAP=pace"))
    CHIP_PACE_CAPACITY && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_pcap")
    # CHIP_PACE_FLOOR=file.csv (year,good,region,level; make_pace_floor.jl):
    # in policy runs the chip output ceiling is at least that level, so
    # China can build its own advanced chips at the pace analysts expect under the
    # controls (RareEarthNest pace_floor). Default none.
    const CHIP_PACE_FLOOR = let out = Dict{Tuple{Int,String,String},Float64}()
        if haskey(ENV, "CHIP_PACE_FLOOR")
            CHIP_CAP == "pace" || error("CHIP_PACE_FLOOR needs CHIP_CAP=pace")
            for l in Iterators.drop(eachline(ENV["CHIP_PACE_FLOOR"]), 1)
                f = split(l, ","); length(f) == 4 || error("CHIP_PACE_FLOOR: bad row $l")
                v = parse(Float64, f[4]); (isfinite(v) && v >= 0) || error("CHIP_PACE_FLOOR: bad level in $l")
                out[(parse(Int, f[1]), String(f[2]), String(f[3]))] = v
            end
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_pfloor" * bytes2hex(sha256(read(ENV["CHIP_PACE_FLOOR"])))[1:8]
        end
        out
    end
    # CHIP_HOME_SHIFT=file.csv (year,good,region,M; built outside the model;
    # China builds, or fails to build, its own advanced chip industry, slowly): in policy runs the
    # region's buyers move towards home-made units (RareEarthNest home_shift). Use with
    # CHIP_PACE_FLOOR on the same path, so the home industry has the capacity.
    const CHIP_HOME_SHIFT = let out = Dict{Tuple{Int,String,String},Float64}()
        if haskey(ENV, "CHIP_HOME_SHIFT")
            for l in Iterators.drop(eachline(ENV["CHIP_HOME_SHIFT"]), 1)
                f = split(l, ","); length(f) == 4 || error("CHIP_HOME_SHIFT: bad row $l")
                v = parse(Float64, f[4]); (isfinite(v) && v > 0) || error("CHIP_HOME_SHIFT: bad factor in $l")
                out[(parse(Int, f[1]), String(f[2]), String(f[3]))] = v
            end
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_hshift" * bytes2hex(sha256(read(ENV["CHIP_HOME_SHIFT"])))[1:8]
        end
        out
    end
    # CHIP_PACE_FLOOR_FREE=1: where CHIP_PACE_FLOOR sets a floor, the
    # equipment controls (CHIP_TOOLS) do not slow that good there; the floor is a
    # minimum and capacity can grow at the full pace above it (China makes its own tools).
    const CHIP_PACE_FLOOR_FREE = let v = get(ENV, "CHIP_PACE_FLOOR_FREE", "0")
        v in ("0", "1") || error("CHIP_PACE_FLOOR_FREE must be 0 or 1")
        v == "1" && !haskey(ENV, "CHIP_PACE_FLOOR") && error("CHIP_PACE_FLOOR_FREE needs CHIP_PACE_FLOOR")
        v == "1" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_pffree")
        v == "1"
    end
    # CHIP_HOME_LEARN=file.csv (year,activity,region,A; built outside the model): the
    # activity's output productivity in that region is A x the baseline's (a learning curve:
    # home chips get cheaper as the industry scales). Use with CHIP_HOME_SHIFT.
    const CHIP_HOME_LEARN = let out = Dict{Tuple{Int,String,String},Float64}()
        if haskey(ENV, "CHIP_HOME_LEARN")
            for l in Iterators.drop(eachline(ENV["CHIP_HOME_LEARN"]), 1)
                f = split(l, ","); length(f) == 4 || error("CHIP_HOME_LEARN: bad row $l")
                v = parse(Float64, f[4]); (isfinite(v) && v > 0) || error("CHIP_HOME_LEARN: bad factor in $l")
                out[(parse(Int, f[1]), String(f[2]), String(f[3]))] = v
            end
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_hlearn" * bytes2hex(sha256(read(ENV["CHIP_HOME_LEARN"])))[1:8]
        end
        # CHIP_CATCHUP=file.csv (same columns; built outside the model):
        # China's mature-logic and memory fabs grew about 49% over 2022-25
        # (SEMI World Fab Forecast; NBS IC units), the no-AI baseline about 18%. The factors
        # lower the cost of China's icl and icm from 2023 so its 2025 output closes a share of
        # that gap (the runs' file closes 57%; docs/PARAMETERS.md), held from 2025 on (subsidised scale that stays). Every run
        # of a pair takes the same file, and the pace base comes from a reference run with it.
        # Multiplies CHIP_HOME_LEARN where both name a cell. Policy runs only (home_learn).
        if haskey(ENV, "CHIP_CATCHUP")
            for l in Iterators.drop(eachline(ENV["CHIP_CATCHUP"]), 1)
                f = split(l, ","); length(f) == 4 || error("CHIP_CATCHUP: bad row $l")
                v = parse(Float64, f[4]); (isfinite(v) && v > 0) || error("CHIP_CATCHUP: bad factor in $l")
                (String(f[2]) in ("icl", "icm") && String(f[3]) == "chn") || error("CHIP_CATCHUP: only chn, icl and icm (China's advanced logic stays as in the data): $l")   # ICMB: out (catch-up is a fab cost path: own fab icm only)
                k = (parse(Int, f[1]), String(f[2]), String(f[3]))
                out[k] = get(out, k, 1.0) * v
            end
            ly = parse(Int, get(ENV, "LAST_YEAR", "2040"))
            all(a -> haskey(out, (ly, a, "chn")), ("icl", "icm")) || error("CHIP_CATCHUP: the file stops before LAST_YEAR $ly (it must run to LAST_YEAR)")   # ICMB: out
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_catch" * bytes2hex(sha256(read(ENV["CHIP_CATCHUP"])))[1:8]
        end
        out
    end
    # CHIP_HOME_LEARN_ENDO="chn:ica:b:start:s" (market-led China build): learning
    # by doing from the run's own output, A = max(1, ((E + own) / (E + pair))^b) on the
    # activity's productivity from `start`, cumulative outputs to the year before against the
    # pair's (CHIP_TOOLS_REF rows qo), and a CHIP_PACE_FLOOR on it scaled by A^s (yield).
    # The runs use b = 0.054, 3.7% cheaper per doubling (Goldberg, Juhász, Lo Forte and Thurk
    # 2026, Table A.2, col. 1; docs/PARAMETERS.md). Policy runs only (RareEarthNest
    # home_learn_endo). Not with a CHIP_HOME_LEARN file on the same activity.
    # REE_RENT_WASTE=1: the "premium wasted" case, reported beside the
    # "premium kept by the importer" case (default 0). The premium on capped or denied imports
    # (LINK_CAPS buyer blocks and LINK_RENT_IMPORTER blocks, LINK_DENY) is spent on real
    # resources in the importing region (RareEarthNest rent_waste): a productivity loss of
    # the same value, so it is not income there. Makers' premia (CHIP_PREMIUM_TO / _OWN) and
    # exporters' quota rent are kept. In the baseline key (REE_ prefix).
    const REE_RENT_WASTE = let v = get(ENV, "REE_RENT_WASTE", "0")
        v in ("0", "1") || error("REE_RENT_WASTE must be 0 or 1")
        v == "1" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_rwaste")
        v == "1"
    end
    # LINK_RENT_EXPORTER="name,name" and the rent rule check: with
    # REE_RENT_WASTE=1 every mineral cap must say who holds its rent: LINK_RENT_IMPORTER (the
    # importer's, burned there) or LINK_RENT_EXPORTER (China's quota rent, kept by the exporter, as
    # under the 2025-26 controls). A buyer block (LINK_CAPS buyers) is the importer's by
    # construction. A mineral cap in neither list stops the run at start, printed first. Naming a
    # cap in LINK_RENT_EXPORTER changes nothing in the model (exporter-keeps is the default rule);
    # it states the rule and tags the name (_rexp).
    # Chip caps (exporter keeps on both sides): naming a BUYER cap
    # (LINK_CAPS sixth field) or a route cap with LINK_CAPS_EXEMPT_MAKERS=route does change the
    # model: its import-side premium is paid to the selling regions (RareEarthNest
    # rent_exporter, through at_xfer; tag _rexpchip). Not with REE_RENT_WASTE=1.
    const LINK_RENT_EXPORTER = let v = String.(filter(!isempty, strip.(split(get(ENV, "LINK_RENT_EXPORTER", ""), ","))))
        v = [v; sort([n for (n, k) in LINK_REROUTE_OF if k in v])]   # LINK_REROUTE twins take the parent's rule
        all(in(first.(LINK_BLOCKS)), v) || error("LINK_RENT_EXPORTER names no cap in LINK_CAPS")
        isempty(intersect(v, LINK_RENT_IMPORTER)) || error("LINK_RENT_EXPORTER and LINK_RENT_IMPORTER both name $(join(intersect(v, LINK_RENT_IMPORTER), ", "))")
        isempty(v) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_rexp")
        chipx = [k for (k, g, _, _) in LINK_BLOCKS if k in v && g in ("ica", "icl", "icm") && (haskey(LINK_BUYERS, k) || LINK_EXEMPT_ROUTE || LINK_EXEMPT_MAKERS)]   # ICMB: good
        # a mineral BUYER cap named here would also move its premium: refused (chip caps only)
        # mineral buyer caps (the targeted refusals keep the core rule, China keeps the rent):
        # allowed only with LINK_CAPS_STACK=1 (stacked refusals); RareEarthNest pays all of a mineral block's
        # premium to its capped sellers (a mineral is not a pace good, so no share goes to designers or owners). Tag _rexpmin. Refused otherwise.
        minx = [b[1] for b in LINK_BLOCKS if b[1] in v && haskey(LINK_BUYERS, b[1]) && !(b[2] in ("ica", "icl", "icm"))]   # ICMB: good
        isempty(minx) || LINK_CAPS_STACK || error("LINK_RENT_EXPORTER names a mineral buyer cap; the exporter rule is for chip caps (and txs mineral caps, where it is the default)")
        isempty(minx) || get(ENV, "REE_RENT_WASTE", "0") == "0" || error("LINK_RENT_EXPORTER names mineral buyer caps ($(join(minx, ", "))) with REE_RENT_WASTE=1")
        isempty(minx) || (haskey(ENV, "CHIP_PREMIUM_TO") || haskey(ENV, "LINK_TAX_TO") || haskey(ENV, "CHIP_PREMIUM_OWN")) || error("LINK_RENT_EXPORTER on mineral buyer caps needs the transfer (CHIP_PREMIUM_TO, LINK_TAX_TO or CHIP_PREMIUM_OWN set)")
        isempty(minx) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_rexpmin")
        if !isempty(chipx)
            get(ENV, "REE_RENT_WASTE", "0") == "1" && error("LINK_RENT_EXPORTER names chip caps ($(join(chipx, ", "))) with REE_RENT_WASTE=1: the premium is either the sellers' or spent")
            (haskey(ENV, "CHIP_PREMIUM_TO") || haskey(ENV, "LINK_TAX_TO") || haskey(ENV, "CHIP_PREMIUM_OWN")) || error("LINK_RENT_EXPORTER on chip caps needs the transfer (CHIP_PREMIUM_TO, LINK_TAX_TO or CHIP_PREMIUM_OWN set)")
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_rexpchip"
        end
        v
    end
    if REE_RENT_WASTE
        let miss = [k for (k, g, _, _) in LINK_BLOCKS if g in MINERALS && !(k in LINK_RENT_IMPORTER) && !(k in LINK_RENT_EXPORTER) && !haskey(LINK_BUYERS, k)]
            isempty(miss) || (println("REE_RENT_WASTE=1: mineral caps with no rent rule (neither LINK_RENT_IMPORTER nor LINK_RENT_EXPORTER): ", join(miss, ", ")); flush(stdout);
                error("REE_RENT_WASTE=1 with mineral caps that name no rent rule: $(join(miss, ", ")). List each in LINK_RENT_IMPORTER (premium wasted in the importer) or LINK_RENT_EXPORTER (China's quota rent)"))
        end
    end
    const CHIP_HOME_LEARN_ENDO = let out = Dict{Tuple{String,String},NTuple{3,Float64}}()
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_HOME_LEARN_ENDO", ""), ";")))
            f = split(x, ":"); length(f) == 5 || error("CHIP_HOME_LEARN_ENDO: entries are region:activity:b:start:s, got $x")
            b = tryparse(Float64, f[3]); st = tryparse(Int, f[4]); sy = tryparse(Float64, f[5])
            (b !== nothing && 0 < b <= 1) || error("CHIP_HOME_LEARN_ENDO: b must be in (0, 1] in $x")
            (st !== nothing && 2023 <= st <= 2040) || error("CHIP_HOME_LEARN_ENDO: start must be a year 2023-2040 in $x")
            (sy !== nothing && 0 <= sy <= 1) || error("CHIP_HOME_LEARN_ENDO: s must be in [0, 1] in $x")
            r, a = String(f[1]), String(f[2])
            a in ("ica", "icl", "icm") || error("CHIP_HOME_LEARN_ENDO: activity must be ica, icl or icm in $x")   # ICMB: out (learning by doing in fabs: own fab only)
            any(k -> k[2] == a && k[3] == r, keys(CHIP_HOME_LEARN)) && error("CHIP_HOME_LEARN_ENDO: $a in $r also has a CHIP_HOME_LEARN / CHIP_CATCHUP file (pick one)")
            haskey(out, (a, r)) && error("CHIP_HOME_LEARN_ENDO: $a in $r named twice")
            out[(a, r)] = (b, Float64(st), sy)
        end
        isempty(out) || haskey(ENV, "CHIP_TOOLS_REF") || error("CHIP_HOME_LEARN_ENDO needs CHIP_TOOLS_REF (the pair's output it learns against)")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_hlendo" * bytes2hex(sha256(ENV["CHIP_HOME_LEARN_ENDO"]))[1:8])
        out
    end
    # --- chip capacity paths and equipment controls ---
    # CHIP_PACE_BASE=file.csv (year,good,region,level; make_pace_base.jl): capacity installed
    # in that year, which the next year's ceiling grows from (RareEarthNest pace_base). With
    # CHIP_PACE_START=2026: the 2025 capacity that made the AI chips of 2023-25, which the
    # no-AI baseline does not hold (the ceiling from 2026). Data only.
    const CHIP_PACE_BASE = let out = Dict{Tuple{Int,String,String},Float64}()
        if haskey(ENV, "CHIP_PACE_BASE")
            CHIP_CAP == "pace" || error("CHIP_PACE_BASE needs CHIP_CAP=pace")
            # the file names the split layer it was built on (a base from another
            # split moves capacity between regions); first line "# split <sha256[1:16]>"
            ls = collect(eachline(ENV["CHIP_PACE_BASE"]))
            want = link_ref_tag(; path=false)   # built from the ceiling-free reference run, before any CHIP_PACE_PATH
            (length(ls) >= 2 && (ls[1] == want || ls[1] == want * " tcut")) || error("CHIP_PACE_BASE: built on another split layer or settings (first line $(isempty(ls) ? "" : ls[1]), want $want); rebuild it with make_pace_base.jl, the split file and the same REE_DEP / CHIP_CATCHUP")
            ls[2] == "year,good,region,level" || error("CHIP_PACE_BASE: second line must be the header year,good,region,level")
            for l in ls[3:end]
                f = split(l, ","); length(f) == 4 || error("CHIP_PACE_BASE: bad row $l")
                v = parse(Float64, f[4]); (isfinite(v) && v >= 0) || error("CHIP_PACE_BASE: bad level in $l")
                y = parse(Int, f[1])
                (String(f[2]) in CHIP_GOODS && String(f[3]) in REE_ALL) || error("CHIP_PACE_BASE: unknown good or region in $l")
                (CHIP_PACE_START > 0 && y == CHIP_PACE_START - 1) || error("CHIP_PACE_BASE: year $y is not the year before CHIP_PACE_START")
                out[(y, String(f[2]), String(f[3]))] = v
            end
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_pbase" * bytes2hex(sha256(read(ENV["CHIP_PACE_BASE"])))[1:8]
        end
        out
    end
    # CHIP_PACE_PATH=file.csv: a sourced path of capacity growth (in value at base prices, so node migration counts) for named chip cells, in
    # place of the flat CHIP_PACE rate (SEMI's wafer growth) from the pace base's year on. Rows
    # good,region,from,to,growth,source: capacity K grows at `growth` in each year from..to; K of the base year is the
    # pace base's level (CHIP_PACE_BASE). The ceiling of year y is (1 + pace) x the pace base of y - 1 (RareEarthNest
    # pace_top), so the path enters as pace_base(y - 1) = K_y / (1 + pace) for every year to the last path year. Cells
    # without rows keep CHIP_PACE. Every listed cell needs rows for each year from the pace start to the last path
    # year, and a pace base level. Unset (default): the flat pace (a sensitivity).
    if haskey(ENV, "CHIP_PACE_PATH")
        isempty(CHIP_PACE_BASE) && error("CHIP_PACE_PATH needs CHIP_PACE_BASE (the base year's level it grows from)")
        CHIP_PACE_START > 0 || error("CHIP_PACE_PATH needs CHIP_PACE_START (a ceiling-free run has no path)")
        let gr = Dict{Tuple{String,String},Dict{Int,Float64}}(), y0 = CHIP_PACE_START - 1
            ls = collect(eachline(ENV["CHIP_PACE_PATH"]))
            startswith(ls[1], "good,region,from,to,growth") || error("CHIP_PACE_PATH: header must start good,region,from,to,growth")
            for l in ls[2:end]
                isempty(strip(l)) && continue
                f = split(l, ","; limit=6); length(f) >= 5 || error("CHIP_PACE_PATH: bad row $l")
                g, r = String(f[1]), String(f[2]); a, b, x = parse(Int, f[3]), parse(Int, f[4]), parse(Float64, f[5])
                (g in CHIP_GOODS && r in REE_ALL && y0 < a <= b && -0.5 < x < 2) || error("CHIP_PACE_PATH: bad good, region, years or growth in $l")
                d = get!(gr, (g, r), Dict{Int,Float64}())
                for y in a:b
                    haskey(d, y) && error("CHIP_PACE_PATH: $g $r $y twice")
                    d[y] = x
                end
            end
            for ((g, r), d) in sort(collect(gr); by=first)
                haskey(CHIP_PACE_BASE, (y0, g, r)) || error("CHIP_PACE_PATH: no pace base level for $g in $r in $y0")
                ys = sort(collect(keys(d))); ys == collect(y0+1:last(ys)) || error("CHIP_PACE_PATH: $g $r needs every year from $(y0 + 1) to $(last(ys))")
                γ = get(CHIP_PACE_REG, (g, r), CHIP_PACE[g])
                K = L0 = CHIP_PACE_BASE[(y0, g, r)]
                for y in ys
                    K *= 1 + d[y]
                    CHIP_PACE_BASE[(y - 1, g, r)] = K / (1 + γ)
                end
                println("CHIP_PACE_PATH $g $r: $(y0) level $(round(L0; digits=1)), ceiling $(y0 + 1) $(round(L0 * (1 + d[y0 + 1]); digits=1)) (flat pace: $(round(L0 * (1 + γ); digits=1))), $(last(ys)) $(round(K; digits=1)); growth $(join(["$y:$(d[y])" for y in ys if y == y0 + 1 || d[y] != d[y - 1]], " ")) (pace $γ)")
            end
        end
        ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_ppath" * bytes2hex(sha256(read(ENV["CHIP_PACE_PATH"])))[1:8]
    end
    # CHIP_SHRINK="good:δ,...": a region's output of each named chip can
    # fall at most δ a year in a policy run, from the ceiling's first year (RareEarthNest
    # pace_shrink): fabs cannot switch freely between chip types; their equipment wears
    # out. No included run uses CHIP_SHRINK (they use CHIP_CAPFLOOR).
    const CHIP_SHRINK = let out = Dict{String,Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_SHRINK", ""), ",")))
            q = strip.(split(x, ":")); length(q) == 2 || error("CHIP_SHRINK: $x is not good:δ")
            q[1] in CHIP_GOODS || error("CHIP_SHRINK: $(q[1]) is not a chip good")
            d = parse(Float64, q[2]); 0 < d < 1 || error("CHIP_SHRINK: δ in (0, 1)")
            out[String(q[1])] = d
        end
        isempty(out) || CHIP_CAP == "pace" || error("CHIP_SHRINK needs CHIP_CAP=pace")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_shr" * replace(ENV["CHIP_SHRINK"], ":" => "", "," => "-"))
        out
    end
    # CHIP_CAPFLOOR="good:δ,...": in place of
    # CHIP_SHRINK's output floor (an output subsidy through `to`), a one-sided floor on the
    # named chip makers' capital. Capital moves up freely at the regional rental; held
    # capital (used + idle) cannot fall faster than δ a year (the runs use 0.04 for each
    # chip, the GTAP-RD depreciation rate in the data, as in the vintage treatment of
    # van der Mensbrugghe 2005; docs/PARAMETERS.md). Below
    # the floor the makers' capital price falls (owners' loss, through factor income, no
    # tax line), down to idle capital that earns nothing. Default off; not with
    # CHIP_SHRINK on the same good; not in static runs.
    const CHIP_CAPFLOOR = let out = Dict{String,Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_CAPFLOOR", ""), ",")))
            q = strip.(split(x, ":")); length(q) == 2 || error("CHIP_CAPFLOOR: $x is not good:δ")
            q[1] in CHIP_GOODS || error("CHIP_CAPFLOOR: $(q[1]) is not a chip good")
            d = parse(Float64, q[2]); 0 < d < 1 || error("CHIP_CAPFLOOR: δ in (0, 1)")
            out[String(q[1])] = d
        end
        isempty(out) || CHIP_CAP == "pace" || error("CHIP_CAPFLOOR needs CHIP_CAP=pace")
        isempty(out) || !LINK_STATIC || error("CHIP_CAPFLOOR is for dynamic runs")
        both = intersect(keys(out), keys(CHIP_SHRINK))
        isempty(both) || error("CHIP_CAPFLOOR and CHIP_SHRINK both name $(join(sort(collect(both)), ", "))")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_kfl" * replace(ENV["CHIP_CAPFLOOR"], ":" => "", "," => "-", "." => ""))
        out
    end
    # CHIP_TOOLS_S="good:s,...": with CHIP_TOOLS, each named chip's growth
    # share s in place of the regions' one s (RareEarthNest pace_limit_s). The equipment
    # rules bind through the tools each chip type needs: advanced logic through
    # lithography, where China's home share was under 5% in 2025 (Yole Group, Mainland
    # China Semiconductor Equipment Industry 2026: equipment 23.2% overall; deposition,
    # etch, clean, CMP over 30%; lithography under 5%, mostly packaging tools), so
    # ica:0.05; memory keeps the overall share, icm:0.25 (23.2%, Yole; an assumption,
    # docs/PARAMETERS.md); mature logic
    # unlimited (icl:1: the rules target advanced nodes).
    const CHIP_TOOLS_S = let out = Dict{String,Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_TOOLS_S", ""), ",")))
            q = strip.(split(x, ":")); length(q) == 2 || error("CHIP_TOOLS_S: $x is not good:s")
            q[1] in CHIP_GOODS || error("CHIP_TOOLS_S: $(q[1]) is not a chip good")
            v = parse(Float64, q[2]); (haskey(ENV, "CHIP_TOOLS_LINK") ? 0 <= v <= 1 : 0 < v <= 1) || error("CHIP_TOOLS_S: s in (0, 1] ([0, 1] with CHIP_TOOLS_LINK)")
            out[String(q[1])] = v
        end
        isempty(out) || ((!isempty(CHIP_TOOLS) || haskey(ENV, "CHIP_TOOLS_LINK")) && CHIP_CAP == "pace") || error("CHIP_TOOLS_S needs CHIP_TOOLS or CHIP_TOOLS_LINK, and CHIP_CAP=pace")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tools" * replace(ENV["CHIP_TOOLS_S"], ":" => "", "," => "-"))
        out
    end
    # CHIP_TOOLS_S_REG="regions:good=s,good=s;..." (tools-route
    # case; off by default): a region's own s that wins over CHIP_TOOLS_S
    # for the named regions (dash lists of regions, US_BLOC, CN_BLOC, ALL). s is the share of a
    # chip type's capacity additions that the tools cut does not reach. CHIP_TOOLS_S holds the
    # export-control values (tools China can still source at home); in a stoppage of a region's
    # own toolmakers there is no outside source, so the tools-route case sets s = 0 for ica, icl
    # and icm outside the China bloc. Needs CHIP_TOOLS_LINK.
    const CHIP_TOOLS_S_REG = let out = Dict{Tuple{String,String},Float64}()
        reg1(x) = x == "US_BLOC" ? REE_US_BLOC : x == "CN_BLOC" ? REE_CN_BLOC : x == "ALL" ? REE_ALL : [String(x)]
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_TOOLS_S_REG", ""), ";")))
            q = strip.(split(x, ":")); length(q) == 2 || error("CHIP_TOOLS_S_REG: $x is not regions:good=s,good=s")
            rs = unique(reduce(vcat, [reg1(y) for y in split(q[1], "-")]))
            all(in(REE_ALL), rs) || error("CHIP_TOOLS_S_REG: unknown region in $x")
            for y in filter(!isempty, strip.(split(q[2], ",")))
                p = strip.(split(y, "=")); length(p) == 2 || error("CHIP_TOOLS_S_REG: $y is not good=s")
                p[1] in CHIP_GOODS || error("CHIP_TOOLS_S_REG: $(p[1]) is not a chip good")
                v = parse(Float64, p[2]); 0 <= v <= 1 || error("CHIP_TOOLS_S_REG: s in [0, 1]")
                for r in rs
                    haskey(out, (String(p[1]), r)) && error("CHIP_TOOLS_S_REG: $(p[1]) in $r set twice")
                    out[(String(p[1]), r)] = v
                end
            end
        end
        isempty(out) || haskey(ENV, "CHIP_TOOLS_LINK") || error("CHIP_TOOLS_S_REG needs CHIP_TOOLS_LINK")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tsreg" * bytes2hex(sha256(ENV["CHIP_TOOLS_S_REG"]))[1:6])
        out
    end
    # CHIP_TOOLS_INV_SIGMA=σt (off by default, unset = the core's
    # Leontief investment, no equation touched): the chipmaking tools (tol, TOOLS_SPLIT) leave the
    # Leontief investment bundle for a CES(σt) nest of tools against the rest (GTAP-modules
    # tools_invest.jl), relative to the baseline's state of the year, so a
    # cut in tool output does not cut the region's whole investment. Lets LINK_CAPS name tol as
    # a buyer (with CHIP_TOOLS_RECV=1). σt is an assumption (no sourced value): 0.2, 0.5, 1.
    const CHIP_TOOLS_INV_SIGMA = let v = get(ENV, "CHIP_TOOLS_INV_SIGMA", "")
        if isempty(v)
            nothing
        else
            x = parse(Float64, v); (isfinite(x) && x > 0) || error("CHIP_TOOLS_INV_SIGMA must be positive")
            TOOLS_SPLIT || error("CHIP_TOOLS_INV_SIGMA needs TOOLS_SPLIT=1 (the tools good)")
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tinv" * string(x)
            x
        end
    end
    # CHIP_TOOLS_LINK=d with CHIP_TOOLS_CUT="regions:year:c" (needs CHIP_CAP=pace; in place
    # of CHIP_TOOLS): equipment controls cut the
    # chipmaking tools the named regions receive from the controlling sources by c from
    # `year` (steps allowed: "CN_BLOC:2027:0.15;CN_BLOC:2028:0.20"), and their chip capacity
    # follows with a one-year lag: capacity lost L_t = (1 - d) L_{t-1} + (1 - f_g) x the paired
    # run's capacity additions (its output, from CHIP_TOOLS_REF), ceiling = min(normal, pair's
    # output - L + f_g x the normal headroom over it), f_g = s_g + (1 - s_g)(1 - c), s_g from
    # CHIP_TOOLS_S (the share of g's capacity additions that need no controlled tools; mature
    # logic 1; unlisted 0); owners elsewhere (CHIP_TOOLS_MOVE) build their share o of the lost
    # additions at home (RareEarthNest pace_tools_cut, pace_tools_ref). The controls work on capacity only, not on the tools' trade (a cap on
    # tol would cut the region's whole investment: GTAP's investment nest is Leontief).
    # d = the yearly recovery of capacity lost to the controls (the runs use 0.045, from
    # China's tool localisation path, Yole Group 2026; docs/PARAMETERS.md). c: the runs use
    # CN_BLOC from 2027, 0.20 (docs/PARAMETERS.md, CHIP_TOOLS_CUT).
    const CHIP_TOOLS_LINK = haskey(ENV, "CHIP_TOOLS_LINK") ? parse(Float64, ENV["CHIP_TOOLS_LINK"]) : 0.0
    const CHIP_TOOLS_CUT = let out = Dict{String,Vector{Tuple{Int,Float64}}}()
        if haskey(ENV, "CHIP_TOOLS_LINK")
            CHIP_CAP == "pace" || error("CHIP_TOOLS_LINK needs CHIP_CAP=pace")
            isempty(CHIP_TOOLS) || error("CHIP_TOOLS_LINK replaces CHIP_TOOLS: unset CHIP_TOOLS")
            0 < CHIP_TOOLS_LINK < 1 || error("CHIP_TOOLS_LINK (tool wear d) must be in (0, 1)")
            for x in filter(!isempty, strip.(split(get(ENV, "CHIP_TOOLS_CUT", ""), ";")))
                q = strip.(split(x, ":")); length(q) == 3 || error("CHIP_TOOLS_CUT: $x is not regions:year:c")
                rs = q[1] == "CN_BLOC" ? REE_CN_BLOC : q[1] == "US_BLOC" ? REE_US_BLOC : String.(split(q[1], "-"))
                all(in(REE_ALL), rs) || error("CHIP_TOOLS_CUT: unknown region in $x")
                y = parse(Int, q[2]); c = parse(Float64, q[3]); 0 <= c <= 1 || error("CHIP_TOOLS_CUT: c in [0, 1]")
                foreach(r -> push!(get!(out, r, Tuple{Int,Float64}[]), (y, c)), rs)   # year steps: "CN_BLOC:2027:0.15;CN_BLOC:2028:0.20"
            end
            foreach(v -> (sort!(v); allunique(first.(v)) || error("CHIP_TOOLS_CUT: a region has two cuts in one year")), values(out))
            (haskey(ENV, "CHIP_TOOLS_CUT") || get(ENV, "CHIP_TOOLS_RECV", "") == "1") || error("CHIP_TOOLS_LINK needs CHIP_TOOLS_CUT or CHIP_TOOLS_RECV=1 (otherwise it does nothing)")
            haskey(ENV, "CHIP_TOOLS_S") || error("CHIP_TOOLS_LINK needs CHIP_TOOLS_S (each chip's share of additions the controls do not reach)")
            haskey(ENV, "CHIP_TOOLS_REF") || error("CHIP_TOOLS_LINK needs CHIP_TOOLS_REF (the paired run's tools and chip output)")
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tlink$(CHIP_TOOLS_LINK)" * (haskey(ENV, "CHIP_TOOLS_CUT") ? "c" * bytes2hex(sha256(ENV["CHIP_TOOLS_CUT"]))[1:6] : "")
        else
            haskey(ENV, "CHIP_TOOLS_CUT") && error("CHIP_TOOLS_CUT needs CHIP_TOOLS_LINK")
        end
        out
    end
    # CHIP_TOOLS_REF=<csv> (needed with CHIP_TOOLS_LINK): the paired run without the tools
    # shock: the AI path without CHIP_TOOLS_CUT, for both pieces (a pair that
    # keeps today's controls counts them twice; extractors tag such a file " tcut"
    # and it is refused here): its "tol,recv" and "tol,precv" rows (tools received and their unit price)
    # and its chips' "qo" rows (output), written by extract_cap_flows.jl on the pair with the
    # split file; headed by the reference tag (split digest, REE_DEP, CHIP_CATCHUP; checked).
    # CHIP_TOOLS_RECV=1: every region's chip capacity also follows the tools
    # it receives against the pair, counted only where its tools price is above the pair's (a
    # supply shortfall, not weaker investment demand): the chain rare
    # earths cut -> fewer tools -> slower chip capacity. Needs TOOLS_SPLIT=1. Neutral when the
    # run equals its pair (ratio within 1e-4 of 1, or a price not above the pair's).
    const CHIP_TOOLS_REF = let out = Dict{Tuple{Int,String,String,String},Float64}()
        if haskey(ENV, "CHIP_TOOLS_REF")
            haskey(ENV, "CHIP_TOOLS_LINK") || error("CHIP_TOOLS_REF needs CHIP_TOOLS_LINK")
            # one pair, one scenario: the file is that scenario's pair
            let rs = filter(!isempty, strip.(split(get(ENV, "RUNS", ""), ",")))
                # no_ai (no-AI twins of the chip controls): allowed when the file
                # comes from the no-AI pair (extract_cap_flows.jl SCENARIO=no_ai), whose
                # name must say so; an AI pair's file would compare a no-AI run with the AI path
                length(rs) == 1 || error("CHIP_TOOLS_REF: set RUNS to the one scenario the file is the pair of")
                (rs[1] == "no_ai") == occursin("noai", basename(ENV["CHIP_TOOLS_REF"])) || error("CHIP_TOOLS_REF: RUNS=$(rs[1]) with $(basename(ENV["CHIP_TOOLS_REF"])): a no_ai run takes the no-AI pair's file (name with \"noai\", from the no-AI pair), an AI run an AI pair's")
            end
            ls = collect(eachline(ENV["CHIP_TOOLS_REF"]))
            want = link_ref_tag()
            (!isempty(ls) && ls[1] == want) || error("CHIP_TOOLS_REF (from the pair WITHOUT the tools shock; a \" tcut\" tag means it came from a run with CHIP_TOOLS_CUT): the file is headed $(isempty(ls) ? "(empty)" : ls[1]), this run wants $want; rebuild it from the pair with extract_cap_flows.jl, the split file and the same REE_DEP / CHIP_CATCHUP")
            for l in ls[3:end]
                f = split(l, ",")
                (length(f) == 5 && ((f[2] == "tol" && f[3] in ("recv", "precv")) || (f[2] in CHIP_GOODS && f[3] == "qo"))) || continue
                out[(parse(Int, f[1]), String(f[2]), String(f[3]), String(f[4]))] = parse(Float64, f[5])
            end
            any(k -> k[3] == "qo", keys(out)) || error("CHIP_TOOLS_REF: no chip qo rows in $(ENV["CHIP_TOOLS_REF"]) (extract it again with extract_cap_flows.jl)")
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tref" * bytes2hex(sha256(read(ENV["CHIP_TOOLS_REF"])))[1:6]
        end
        out
    end
    const CHIP_TOOLS_RECV = let v = get(ENV, "CHIP_TOOLS_RECV", "")
        v in ("", "0", "1") || error("CHIP_TOOLS_RECV is 1 or unset (the reference is CHIP_TOOLS_REF)")
        v == "1" && !(haskey(ENV, "CHIP_TOOLS_LINK") && TOOLS_SPLIT) && error("CHIP_TOOLS_RECV needs CHIP_TOOLS_LINK and TOOLS_SPLIT=1")
        v == "1" && any(k -> k[3] == "recv", keys(CHIP_TOOLS_REF)) || v != "1" || error("CHIP_TOOLS_RECV: CHIP_TOOLS_REF has no tol,recv rows (the pair must be a TOOLS_SPLIT run)")
        v == "1" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_trecv")
        v == "1"
    end
    # REE_ALLOC=market|prorata: how a short mineral is shared between the chip types,
    # which buy it at fixed content. market (default): one price, the type that can pay most keeps it
    # (the ceiling rent decides). prorata: every chip type (CHIP_GOODS, plus icmb with CHIP_ICMB) loses the
    # same share of its reference use, through a per-type purchase wedge whose net is zero within the
    # region (RareEarthNest alloc_acts), so the premium's three rent cases are not affected. The reference
    # use is REE_ALLOC_REF: an extract_cap_flows.jl file of the pair without the mineral cut (rows
    # year,good,qfa:<activity>,region,value), headed by the same reference tag, which carries the rule
    # (ref_tag.jl), so a file built under one rule is refused under the other.
    const REE_ALLOC = let v = get(ENV, "REE_ALLOC", "market")
        v in ("market", "prorata") || error("REE_ALLOC is market or prorata")
        v == "prorata" && !CI_CHIPS && error("REE_ALLOC=prorata needs CI_CHIPS=1 (the chip types)")
        v == "prorata" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_alprorata")
        v
    end
    const REE_ALLOC_ACTS = REE_ALLOC == "prorata" ? [CHIP_GOODS; CHIP_ICMB ? ["icmb"] : String[]] : String[]
    const REE_ALLOC_REF = let out = Dict{Tuple{Int,String,String,String},Float64}()
        if haskey(ENV, "REE_ALLOC_REF")
            REE_ALLOC == "prorata" || error("REE_ALLOC_REF is read with REE_ALLOC=prorata only")
            ls = collect(eachline(ENV["REE_ALLOC_REF"]))
            want = link_ref_tag(alloc=true)
            (!isempty(ls) && ls[1] == want) || error("REE_ALLOC_REF: the file is headed $(isempty(ls) ? "(empty)" : ls[1]), this run wants $want; extract it from the pair without the mineral cut with extract_cap_flows.jl and the same REE_DEP / CHIP_CATCHUP / CHIP_ICMB / REE_ALLOC")
            for l in ls[3:end]
                f = split(l, ",")
                (length(f) == 5 && startswith(f[3], "qfa:") && String(f[3][5:end]) in REE_ALLOC_ACTS) || continue
                out[(parse(Int, f[1]), String(f[2]), String(f[3][5:end]), String(f[4]))] = parse(Float64, f[5])
            end
            isempty(out) && error("REE_ALLOC_REF: no qfa rows for $(join(REE_ALLOC_ACTS, ", ")) in $(ENV["REE_ALLOC_REF"]) (extract it with extract_cap_flows.jl)")
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_aref" * bytes2hex(sha256(read(ENV["REE_ALLOC_REF"])))[1:6]
        end
        out
    end
    # CHIP_TOOLS_MOVE="good:from:to:o;...": with CHIP_TOOLS in `from`, the
    # share o of its capacity of the good owned by firms of `to` does not grow there (US
    # licences allow upkeep, not expansion) and that growth is added to `to`'s ceiling
    # (RareEarthNest pace_move). The runs use icm:chn:kor:0.55 (assumption: the approximate
    # foreign-owned share of China's memory capacity in 2022; docs/PARAMETERS.md). Used in place of
    # CHIP_TOOLS_SHARE icm:0.45 (which leaves Korean-owned growth in China).
    # With CHIP_TOOLS_LINK: under a cut the owners build ALL of their share o
    # of the region's capacity additions at home (CHIP_TOOLS_MOVE_ALL=1, default): since the VEU
    # status of Samsung's and SK hynix's China fabs ended on 31 Dec 2025 the US approves their
    # tool imports yearly and "is reportedly maintaining its policy of prohibiting equipment
    # exports for plant expansions or upgrades in China" (TrendForce 30 Dec 2025, citing
    # Hankyung).
    # CHIP_TOOLS_MOVE_ALL=0: o (1 - f_g), their share of what the shortfall stops, since
    # in practice Samsung moved Xi'an to 236-layer NAND and SK hynix plans Dalian phase 2 tools
    # in H2 2026 (TrendForce 27 and 30 Mar 2026).
    const CHIP_TOOLS_MOVE = let out = Tuple{String,String,String,Float64}[]
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_TOOLS_MOVE", ""), ";")))
            q = strip.(split(x, ":")); length(q) == 4 || error("CHIP_TOOLS_MOVE: $x is not good:from:to:o")
            q[1] in CHIP_GOODS || error("CHIP_TOOLS_MOVE: $(q[1]) is not a chip good")
            (q[2] in REE_ALL && q[3] in REE_ALL) || error("CHIP_TOOLS_MOVE: unknown region in $x")
            o = parse(Float64, q[4]); 0 < o < 1 || error("CHIP_TOOLS_MOVE: o in (0, 1)")
            push!(out, (String(q[1]), String(q[2]), String(q[3]), o))
        end
        isempty(out) || !haskey(ENV, "CHIP_TOOLS_LINK") || CHIP_PACE_CAPACITY || error("CHIP_TOOLS_MOVE with CHIP_TOOLS_LINK needs CHIP_PACE_CAPACITY=1 (the moved stock is exact only then)")
        isempty(out) || ((!isempty(CHIP_TOOLS) || haskey(ENV, "CHIP_TOOLS_LINK")) && CHIP_CAP == "pace") || error("CHIP_TOOLS_MOVE needs CHIP_TOOLS or CHIP_TOOLS_LINK, and CHIP_CAP=pace")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tmove" * bytes2hex(sha256(ENV["CHIP_TOOLS_MOVE"]))[1:6])
        get(ENV, "CHIP_TOOLS_MOVE_ALL", "1") == "0" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_mvpart")
        out
    end
    # CHIP_PREMIUM_OWN="good:maker:share:recv=w/recv=w;...": after
    # CHIP_PREMIUM_TO's designer share, `share` of the rest of the maker region's scarcity
    # premium on the good goes to its foreign owners, split by the weights (RareEarthNest
    # pace_own). The runs use (reproduce/runs.tsv; sources in docs/PARAMETERS.md):
    #   icm:chn:0.55:kor=0.5/usa=0.245/eu=0.150/jpn=0.053/gbr=0.052  Korean-owned fabs'
    #     share of China's memory, as CHIP_TOOLS_MOVE (assumption), split like Korea's own
    #     premium, half to Korean and half to foreign holders;
    #   icm:kor:0.5 and ica:kor:0.5  Samsung and SK hynix about half foreign-held;
    #   ica:twn:0.7  TSMC's foreign-held share;
    #   icm:twn:0.85:usa=1  Micron's (US) share of Taiwan's memory (Micron Technology 2025;
    #     TrendForce 2025d-f, 2026c);
    #   icm:jpn:0.6:usa=1  US-owned memory in Japan: Sandisk's part of the Kioxia joint
    #     venture fabs and Micron Hiroshima (Sandisk 2024; Kioxia 2024, 2026).
    #   Foreign holders of Korean and Taiwanese equity: IMF Portfolio Investment Positions
    #   and Direct Investment Positions by Counterpart Economy (end-2022), the four
    #   largest allied holders normalised: Korea usa .489 eu .300 jpn .106 gbr .105;
    #   Taiwan usa .582 eu .267 gbr .093 jpn .058 (they hold 67% and 80% of the foreign
    #   holdings; the rest, ASEAN and Gulf funds among them, is pooled with these four).
    # Assumption: holders' shares of the market apply to the chip makers.
    const CHIP_PREMIUM_OWN = let out = Tuple{String,String,Float64,Dict{String,Float64}}[]
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_PREMIUM_OWN", ""), ";")))
            q = strip.(split(x, ":")); length(q) == 4 || error("CHIP_PREMIUM_OWN: $x is not good:maker:share:recv=w/...")
            q[1] in CHIP_GOODS && q[2] in REE_ALL || error("CHIP_PREMIUM_OWN: bad good or maker in $x")
            sh = parse(Float64, q[3]); 0 < sh <= 1 || error("CHIP_PREMIUM_OWN: share in (0, 1]")
            rec = Dict{String,Float64}()
            for y in split(q[4], "/")
                kv = split(y, "="); length(kv) == 2 && kv[1] in REE_ALL || error("CHIP_PREMIUM_OWN: bad receiver $y in $x")
                rec[String(kv[1])] = parse(Float64, kv[2])
            end
            tw = sum(values(rec)); tw > 0 || error("CHIP_PREMIUM_OWN: weights in $x")
            foreach(k -> (rec[k] /= tw), collect(keys(rec)))
            push!(out, (String(q[1]), String(q[2]), sh, rec))
        end
        isempty(out) || CHIP_CAP == "pace" || error("CHIP_PREMIUM_OWN needs CHIP_CAP=pace")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_own" * bytes2hex(sha256(ENV["CHIP_PREMIUM_OWN"]))[1:6])
        out
    end
    const CHIP_TOOLS_SHARE = let out = Dict{String,Float64}()
        for x in filter(!isempty, strip.(split(get(ENV, "CHIP_TOOLS_SHARE", ""), ",")))
            q = strip.(split(x, ":")); length(q) == 2 || error("CHIP_TOOLS_SHARE: $x is not good:w")
            w = parse(Float64, q[2]); 0 <= w <= 1 || error("CHIP_TOOLS_SHARE: w must be in [0, 1]")
            out[String(q[1])] = w
        end
        isempty(out) || (!isempty(CHIP_TOOLS) && CHIP_CAP == "pace") || error("CHIP_TOOLS_SHARE needs CHIP_TOOLS and CHIP_CAP=pace")
        isempty(out) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_toolsh" * replace(ENV["CHIP_TOOLS_SHARE"], ":" => "", "," => "-"))
        out
    end
    # CHIP_LOSS="regions:year:share" (needs CHIP_CAP=pace): a loss of chipmaking
    # capacity (the Taiwan scenario as lost fabs, not an export cap). In that year the
    # regions' chip output can be at most (1 - share) x the year before; capacity is then
    # rebuilt at the pace CHIP_PACE (RareEarthNest pace_loss). Policy runs only.
    # A 4th field n, "regions:year:share:n" (absent = a lasting
    # loss), makes the loss temporary: the loss ceiling holds n years and is then lifted, so
    # the held capacity (idle under CHIP_LOSS_KILL=idle) comes back into use (RareEarthNest pace_loss_years).
    function chip_loss(str)
        out = Dict{String,Tuple{Int,Float64}}()
        isempty(str) && return out
        (CI_CHIPS && CHIP_CAP == "pace") || error("CHIP_LOSS needs CI_CHIPS=1 and CHIP_CAP=pace")
        for x in filter(!isempty, strip.(split(str, ";")))
            q = strip.(split(x, ":")); length(q) in (3, 4) || error("CHIP_LOSS: $x is not regions:year:share[:years]")
            rs = String.(split(q[1], "-"))
            all(in(REE_ALL), rs) || error("CHIP_LOSS: unknown region in $x")
            y = parse(Int, q[2]); sh = parse(Float64, q[3]); 0 < sh < 1 || error("CHIP_LOSS: share must be in (0, 1)")
            foreach(r -> (out[r] = (y, sh)), rs)
        end
        out
    end
    function chip_loss_years(str)
        out = Dict{String,Int}()
        for x in filter(!isempty, strip.(split(str, ";")))
            q = strip.(split(x, ":")); length(q) == 4 || continue
            n = parse(Int, q[4]); n >= 1 || error("CHIP_LOSS: years in $x must be at least 1")
            foreach(r -> (out[r] = n), String.(split(q[1], "-")))
        end
        out
    end
    const CHIP_LOSS = get(ENV, "CHIP_LOSS", "")
    isempty(CHIP_LOSS) || (chip_loss(CHIP_LOSS); ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_loss" * bytes2hex(sha256(CHIP_LOSS))[1:8])
    (LINK_STATIC && !isempty(chip_loss_years(CHIP_LOSS))) && error("CHIP_LOSS: a loss's years (4th field) need a dynamic run")
    # CHIP_LOSS_KILL=1 (unset = off): the loss also destroys the lost share of
    # the makers' capital (RareEarthNest pace_loss_kill); needs CHIP_LOSS and CHIP_CAPFLOOR. Tag _kloss.
    # CHIP_LOSS_KILL=idle (idle, sector-specific, not written off): the lost
    # fabs' capital stays with the makers, idle (RareEarthNest pace_loss_idle: the capital floor also
    # holds in the loss year); nothing is destroyed. Needs CHIP_LOSS and CHIP_CAPFLOOR. Tag _kidle.
    const CHIP_LOSS_IDLE = get(ENV, "CHIP_LOSS_KILL", "") == "idle"
    const CHIP_LOSS_KILL = let v = get(ENV, "CHIP_LOSS_KILL", "")
        v in ("", "0", "1", "idle") || error("CHIP_LOSS_KILL must be 0, 1 or idle, got $v")
        v == "1"
    end
    CHIP_LOSS_KILL && (isempty(CHIP_LOSS) && error("CHIP_LOSS_KILL=1 needs CHIP_LOSS"); ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_kloss")
    CHIP_LOSS_IDLE && (isempty(CHIP_LOSS) && error("CHIP_LOSS_KILL=idle needs CHIP_LOSS"); ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_kidle")
    # CHIP_DECAY="regions:year:good:rate[:floor];..." (a Taiwan takeover case; unset = off): from `year` the regions' output ceiling on that chip good also
    # decays, D(t) = Q0 x (1 - loss share) x (1 - rate)^(t - year), never below floor x Q0 (default 0.1),
    # Q0 = the region's output in year - 1 (RareEarthNest pace_decay). Needs CHIP_CAP=pace. Tag _decay<sha8>.
    const CHIP_DECAY = let out = Dict{Tuple{String,String},Tuple{Int,Float64,Float64}}(), v = strip(get(ENV, "CHIP_DECAY", ""))
        if !isempty(v)
            (CI_CHIPS && CHIP_CAP == "pace") || error("CHIP_DECAY needs CI_CHIPS=1 and CHIP_CAP=pace")
            for x in filter(!isempty, strip.(split(v, ";")))
                q = strip.(split(x, ":")); length(q) in (4, 5) || error("CHIP_DECAY: $x is not regions:year:good:rate[:floor]")
                rs = String.(split(q[1], "-")); all(in(REE_ALL), rs) || error("CHIP_DECAY: unknown region in $x")
                y = parse(Int, q[2]); rate = parse(Float64, q[4]); fl = length(q) == 5 ? parse(Float64, q[5]) : 0.1
                (0 < rate < 1 && 0 <= fl < 1) || error("CHIP_DECAY: rate in (0, 1) and floor in [0, 1) in $x")
                for r in rs
                    haskey(out, (r, String(q[3]))) && error("CHIP_DECAY: $r $(q[3]) listed twice")
                    # the decay year must be the loss year (else the loss applies twice)
                    lr = get(isempty(CHIP_LOSS) ? Dict{String,Tuple{Int,Float64}}() : chip_loss(CHIP_LOSS), r, nothing)
                    (lr === nothing || lr[1] == y) || error("CHIP_DECAY: $r starts in $y but its CHIP_LOSS in $(lr[1]); use the loss year")
                    out[(r, String(q[3]))] = (y, rate, fl)
                end
            end
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_decay" * bytes2hex(sha256(v))[1:8]
        end
        out
    end
    # CHIP_PREMIUM_KEEP="regions:year;..." (a Taiwan takeover case; unset = off):
    # from that year the regions keep their whole chip scarcity premium: no CHIP_PREMIUM_TO share to the
    # designers and no CHIP_PREMIUM_OWN share to foreign owners, also on exporter-kept cap rents
    # (RareEarthNest pace_keep_from). E.g. "twn:2027": occupied Taiwan's premium stays in Taiwan. Tag _pkeep<sha8>.
    const CHIP_PREMIUM_KEEP = let out = Dict{String,Int}(), v = strip(get(ENV, "CHIP_PREMIUM_KEEP", ""))
        if !isempty(v)
            (CI_CHIPS && CHIP_CAP == "pace") || error("CHIP_PREMIUM_KEEP needs CI_CHIPS=1 and CHIP_CAP=pace")
            (haskey(ENV, "CHIP_PREMIUM_TO") || haskey(ENV, "CHIP_PREMIUM_OWN")) || error("CHIP_PREMIUM_KEEP needs CHIP_PREMIUM_TO or CHIP_PREMIUM_OWN")
            for x in filter(!isempty, strip.(split(v, ";")))
                q = strip.(split(x, ":")); length(q) == 2 || error("CHIP_PREMIUM_KEEP: $x is not regions:year")
                for r in String.(split(q[1], "-"))
                    r in REE_ALL || error("CHIP_PREMIUM_KEEP: unknown region $r")
                    haskey(out, r) && error("CHIP_PREMIUM_KEEP: $r listed twice")
                    out[r] = parse(Int, q[2])
                end
            end
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_pkeep" * bytes2hex(sha256(v))[1:8]
        end
        out
    end
    # LINK_START="name,name:year;...": these caps start in their own year (sequenced
    # restrictions), phased in over REE_PHASE years like the rest
    # (cut x 1/3, 2/3, full for 3), as RareEarthNest cut paths; caps not listed start in
    # REE_START. Buyers' ε and sourcing σM still follow REE_START for every good.
    function link_start(str)
        ph = parse(Int, get(ENV, "REE_PHASE", "3")); st0 = parse(Int, get(ENV, "REE_START", "2025"))
        cut = Dict(k => c for (k, _, _, c) in LINK_BLOCKS); out = Dict{String,Vector{Tuple{Int,Float64}}}()
        for x in filter(!isempty, strip.(split(str, ";")))
            q = strip.(split(x, ":")); length(q) == 2 || error("LINK_START: $x is not name,name:year")
            y = parse(Int, q[2]); y >= st0 || error("LINK_START: $y is before REE_START $st0")
            for k in String.(strip.(split(q[1], ",")))
                haskey(cut, k) || error("LINK_START: no cap named $k in LINK_CAPS")
                haskey(out, k) && error("LINK_START: $k listed twice")
                out[k] = [(y + i, cut[k] * (i + 1) / ph) for i in 0:ph-1]
            end
        end
        out
    end
    # LINK_CAP_PATH=file (off by default): observed cut
    # paths by cap name, rows year,block,cut[,basis] (e.g. the observed 2025-26 cut paths).
    # A listed cap takes its cut from its path (RareEarthNest
    # paths: the last step at or before the year, held after the last row; no phase-in);
    # caps not listed follow REE_START and REE_PHASE. Not with LINK_START on the same cap.
    function link_cap_path(file)
        names = Set(first.(LINK_BLOCKS)); st0 = parse(Int, get(ENV, "REE_START", "2025"))
        out = Dict{String,Vector{Tuple{Int,Float64}}}(); hdr = true
        for l in eachline(file)
            (isempty(strip(l)) || startswith(l, "#")) && continue
            f = strip.(split(l, ","; limit=4))
            if hdr
                f[1:3] == ["year", "block", "cut"] || error("LINK_CAP_PATH: $file must start with year,block,cut")
                hdr = false; continue
            end
            y, b, c = parse(Int, f[1]), String(f[2]), parse(Float64, f[3])
            b in names || error("LINK_CAP_PATH: no cap named $b in LINK_CAPS")
            0 <= c < 1 || error("LINK_CAP_PATH: cut $c of $b in $y not in [0, 1)")
            y >= st0 || error("LINK_CAP_PATH: $b in $y is before REE_START $st0")
            push!(get!(out, b, Tuple{Int,Float64}[]), (y, c))
        end
        for (b, p) in out
            sort!(p); allunique(first.(p)) || error("LINK_CAP_PATH: $b has a year twice")
        end
        isempty(out) && error("LINK_CAP_PATH: no rows in $file")
        out
    end
    # LINK_STOCKS=s (off by default; no included run uses it, the runs
    # use LINK_STOCKS_CARRY): buyers hold stocks of the critical minerals worth s of a year's flow, so the
    # first year of each mineral cap (ree, mag, ga, ge, sb) bites at max(0, cut − s): the stock
    # covers s of the year whatever the cut (not cut x (1 − s), which understates
    # stocks for small cuts); later years follow the path. No restocking (the model has no
    # inventories), so the stock is a one-off gift. 3 months: s = 0.25. The chip side (tools
    # to China) is in the tools cut steps (CHIP_TOOLS_CUT); chips under chip caps get no stock.
    function link_stocks(paths, s)
        s == 0 && return paths
        ph = parse(Int, get(ENV, "REE_PHASE", "3")); st0 = parse(Int, get(ENV, "REE_START", "2025"))
        out = copy(paths)
        for (k, g, _, c) in LINK_BLOCKS
            g in MINERALS || continue
            p = haskey(out, k) ? copy(out[k]) : [(st0 + i, c * (i + 1) / ph) for i in 0:ph-1]
            isempty(p) && continue
            y1, c1 = p[1]
            p[1] = (y1, max(0.0, c1 - s))
            # the next year goes back to the path's own cut (a one-row path
            # is held by RareEarthNest, so without this row the lowered cut would be permanent)
            (length(p) == 1 || p[2][1] > y1 + 1) && insert!(p, 2, (y1 + 1, c1))
            out[k] = p
        end
        out
    end
    # LINK_THRIFT="good:maker-maker...:s:first:years[;...]" (method: TOCALO covers "30% to 50%"
    # of its materials by thrift and recycling, TOCALO briefing 12 Nov 2026, PDF p. 36; off by
    # default): in the policy run each named fixed-content
    # maker's input of the good per unit falls to 1 - s x phase, phase rising over `years` from `first`
    # (rare_earth_nest.jl, thrift). The no-shock check keeps the shifters at 1. E.g.
    # yt:ica-icl-icm-tol:0.4:2027:2 = a 40% yttrium saving by chip plants and toolmakers, half in 2027.
    const LINK_THRIFT = let d = Dict{Tuple{String,String},Tuple{Float64,Int,Int}}(), v = strip(get(ENV, "LINK_THRIFT", ""))
        for q in filter(!isempty, strip.(split(v, ";")))
            f = split(q, ":"); length(f) == 5 || error("LINK_THRIFT: bad entry $q (good:makers:s:first:years)")
            g = String(f[1]); g in first.(LINK_GOODS) || error("LINK_THRIFT: $g is not a carved-out good")
            sv = parse(Float64, f[3]); y0 = parse(Int, f[4]); n = parse(Int, f[5])
            (0 <= sv < 1 && n >= 1) || error("LINK_THRIFT: saving in [0, 1) and years >= 1 in $q")
            for a in split(f[2], "-")
                haskey(d, (g, String(a))) && error("LINK_THRIFT: $g by $a twice")
                d[(g, String(a))] = (sv, y0, n)
            end
        end
        !isempty(v) && isempty(d) && error("LINK_THRIFT: no entry")
        isempty(d) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_thr" * bytes2hex(sha256(v))[1:8])
        d
    end
    # LINK_THRIFT_ETA="good:eta,..." (off by default): price-responsive thrift on these minerals by every buyer
    # (RareEarthNest thrift_eta). From REE_START in a policy run, each buyer's use per unit falls
    # with the good's price relative to the rest of its intermediates, against the same year's
    # baseline, at an elasticity of about max(eps, eta) (eps = REE_EPS path; 0 for fixed-content
    # buyers). One eta per good, calibrated on a run of the 2025-26 controls. Not with LINK_THRIFT on the
    # same good; not static. E.g. yt:0.08,w:0.08,mag:0.1.
    const LINK_THRIFT_ETA = let d = Dict{String,Float64}(), v = strip(get(ENV, "LINK_THRIFT_ETA", ""))
        for q in filter(!isempty, strip.(split(v, ",")))
            f = split(q, ":"); length(f) == 2 || error("LINK_THRIFT_ETA: bad entry $q (good:eta)")
            g = String(f[1]); g in MINERALS || error("LINK_THRIFT_ETA: $g is not a mineral ($(join(MINERALS, ", ")))")
            haskey(d, g) && error("LINK_THRIFT_ETA: $g twice")
            x = tryparse(Float64, f[2]); (x !== nothing && 0 <= x < 0.999) || error("LINK_THRIFT_ETA: eta in [0, 0.999) in $q")
            d[g] = x
        end
        !isempty(v) && isempty(d) && error("LINK_THRIFT_ETA: no entry")
        for (g, _) in keys(LINK_THRIFT)
            haskey(d, g) && error("LINK_THRIFT_ETA and LINK_THRIFT both on $g")
        end
        isempty(d) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_the" * bytes2hex(sha256(join(sort(["$k:$x" for (k, x) in d]), ",")))[1:8])
        d
    end
    # LINK_THRIFT_CAP="good:sbar,..." and LINK_THRIFT_BUYERS="good:act-act-...;..." (both off by
    # default): for a
    # LINK_THRIFT_ETA good, the capped form θ = 1 - sbar (1 - (p/P)^(-η/sbar)) in place of θ = (p/P)^(-η) (elasticity η at
    # the anchor, saving levelling off at sbar), and only the named buyers get the thrift (e.g. ga:ica-icl-icm-icmb-tol;
    # never the mineral makers' own feed). E.g. LINK_THRIFT_ETA=yt:0.25,ga:0.10 LINK_THRIFT_CAP=ga:0.20
    # LINK_THRIFT_BUYERS="ga:ica-icl-icm-icmb-tol". Tagged _thc<sha8>.
    const LINK_THRIFT_CAP = let d = Dict{String,Float64}()
        for q in filter(!isempty, strip.(split(strip(get(ENV, "LINK_THRIFT_CAP", "")), ",")))
            f = split(q, ":"); length(f) == 2 || error("LINK_THRIFT_CAP: bad entry $q (good:sbar)")
            g = String(f[1]); haskey(LINK_THRIFT_ETA, g) || error("LINK_THRIFT_CAP: $g has no LINK_THRIFT_ETA")
            x = tryparse(Float64, f[2]); (x !== nothing && 0 < x < 1) || error("LINK_THRIFT_CAP: sbar in (0, 1) in $q")
            d[g] = x
        end
        d
    end
    const LINK_THRIFT_BUYERS = let d = Dict{String,Vector{String}}()
        for q in filter(!isempty, strip.(split(strip(get(ENV, "LINK_THRIFT_BUYERS", "")), ";")))
            f = split(q, ":"); length(f) == 2 || error("LINK_THRIFT_BUYERS: bad entry $q (good:act-act)")
            g = String(f[1]); haskey(LINK_THRIFT_ETA, g) || error("LINK_THRIFT_BUYERS: $g has no LINK_THRIFT_ETA")
            g in String.(split(f[2], "-")) && error("LINK_THRIFT_BUYERS: $g's own makers cannot get thrift on their feed")
            d[g] = String.(split(f[2], "-"))
        end
        d
    end
    (isempty(LINK_THRIFT_CAP) && isempty(LINK_THRIFT_BUYERS)) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_thc" * bytes2hex(sha256(get(ENV, "LINK_THRIFT_CAP", "") * "|" * get(ENV, "LINK_THRIFT_BUYERS", "")))[1:8])
    # LINK_SUBCAP="good:sbar,..." (+ LINK_SUBCAP_START, LINK_SUBCAP_YEARS; diagnostic option, off by default;
    # tests whether a capped level of thrift works):
    # a ceiling sbar on how much EVERY buyer can save of the good per unit (RareEarthNest sub_cap). For buyers outside the
    # fixed-content makers, the good's CRESH response moves into the capped form θ = 1 - s_t (1 - r^(-η/s_t)), η = max(ε_g of
    # the year, LINK_THRIFT_ETA); fixed-content makers keep LINK_THRIFT_ETA (0 if absent). s_t rises from 0 to sbar over
    # LINK_SUBCAP_YEARS (default 3) from LINK_SUBCAP_START (default REE_START). Source of the 50%: TOCALO, 30-50%
    # (Yahoo Finance JP transcript, 18 Nov 2026). Not with LINK_THRIFT_CAP on the
    # same good. E.g. LINK_SUBCAP=yt:0.5,w:0.5,mag:0.5,ree:0.5,ga:0.5,ge:0.5,sb:0.5. Tagged _sbc<sha8>.
    const LINK_SUBCAP = let d = Dict{String,Float64}()
        for q in filter(!isempty, strip.(split(strip(get(ENV, "LINK_SUBCAP", "")), ",")))
            f = split(q, ":"); length(f) == 2 || error("LINK_SUBCAP: bad entry $q (good:sbar)")
            g = String(f[1]); g in MINERALS || error("LINK_SUBCAP: $g is not a mineral ($(join(MINERALS, ", ")))")
            haskey(d, g) && error("LINK_SUBCAP: $g twice")
            haskey(LINK_THRIFT_CAP, g) && error("LINK_SUBCAP and LINK_THRIFT_CAP both on $g")
            any(((g2, _),) -> g2 == g, keys(LINK_THRIFT)) && error("LINK_SUBCAP and LINK_THRIFT both on $g")
            x = tryparse(Float64, f[2]); (x !== nothing && 0 < x <= 1) || error("LINK_SUBCAP: sbar in (0, 1] in $q")
            d[g] = x
        end
        !isempty(strip(get(ENV, "LINK_SUBCAP", ""))) && isempty(d) && error("LINK_SUBCAP: no entry")
        isempty(d) && any(k -> haskey(ENV, k), ("LINK_SUBCAP_START", "LINK_SUBCAP_YEARS")) && error("LINK_SUBCAP_START/YEARS need LINK_SUBCAP")
        isempty(d) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_sbc" * bytes2hex(sha256(join(sort(["$k:$x" for (k, x) in d]), ",") * "|" * get(ENV, "LINK_SUBCAP_START", "") * "|" * get(ENV, "LINK_SUBCAP_YEARS", "")))[1:8])
        d
    end
    const LINK_SUBCAP_YEARS = parse(Int, get(ENV, "LINK_SUBCAP_YEARS", "3"))
    get(ENV, "LINK_CAP_ON_OUTPUT", "0") == "3" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_chy" * get(ENV, "LINK_CAP_HYBRID_K", "8"))   # hybrid runs get their own names (0/1/2 untagged)
    haskey(ENV, "LINK_CAP_HYBRID_K") && get(ENV, "LINK_CAP_ON_OUTPUT", "0") != "3" && error("LINK_CAP_HYBRID_K needs LINK_CAP_ON_OUTPUT=3")
    get(ENV, "LINK_CAP_OUT_WASTE", "0") == "1" && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_cow")   # output-wedge-waste runs get their own names
    # LINK_SUBCAP_K (diagnostic option): 0 = the smooth capped form; an even k (e.g. 8) = the sharp form that
    # follows the uncapped saving until near the ceiling (RareEarthNest sub_cap_k). Tagged _sbk<k>.
    const LINK_SUBCAP_K = parse(Float64, get(ENV, "LINK_SUBCAP_K", "0"))
    (LINK_SUBCAP_K == 0 || !isempty(LINK_SUBCAP)) || error("LINK_SUBCAP_K needs LINK_SUBCAP")
    LINK_SUBCAP_K == 0 || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_sbk" * string(Int(LINK_SUBCAP_K)))
    # LINK_SUBCAP_ONESIDED=1 (diagnostic option): floor form only on the saving side; a price fall gets the plain
    # Shojaeddini response r^(-η) (RareEarthNest sub_cap_onesided). Needs LINK_SUBCAP_K=0. Tagged _sbo.
    # LINK_SUBCAP_ONESIDED=2 (diagnostic option): the same one-sided curve in log form with no overflow-prone branch
    # (RareEarthNest sub_cap_onesided_log). Tagged _sbo2.
    (get(ENV, "LINK_SUBCAP_ONESIDED", "0") in ("0", "1", "2")) || error("LINK_SUBCAP_ONESIDED is 0, 1 or 2")
    const LINK_SUBCAP_ONESIDED = get(ENV, "LINK_SUBCAP_ONESIDED", "0") in ("1", "2")
    const LINK_SUBCAP_ONESIDED_LOG = get(ENV, "LINK_SUBCAP_ONESIDED", "0") == "2"
    LINK_SUBCAP_ONESIDED && (isempty(LINK_SUBCAP) || LINK_SUBCAP_K != 0) && error("LINK_SUBCAP_ONESIDED needs LINK_SUBCAP and LINK_SUBCAP_K=0")
    LINK_SUBCAP_ONESIDED && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * (LINK_SUBCAP_ONESIDED_LOG ? "_sbo2" : "_sbo"))
    # LINK_PMAX=1 (diagnostic option): the USGS OFR 2025-1047 p.14 price maximum for
    # every buyer of the capped goods (RareEarthNest pmax_all): a buyer's price rise stops near 1 + VA/cost, the rest of the
    # scarcity becomes its lost output. LINK_PMAX_K (default 8) = smoothness. Off by default. Tagged _pmx.
    (get(ENV, "LINK_PMAX", "0") in ("0", "1")) || error("LINK_PMAX is 0 or 1")
    const LINK_PMAX = get(ENV, "LINK_PMAX", "0") == "1"
    const LINK_PMAX_K = parse(Float64, get(ENV, "LINK_PMAX_K", "8"))
    LINK_PMAX && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_pmx")
    # LINK_SUBCAP_MINSHARE (diagnostic option; a check on tiny "dust" cells): buyer cells below this share of
    # the region's base spending on a capped good keep the plain uncapped thrift (RareEarthNest sub_cap_minshare). 0 = off. Tagged _sbmN.
    const LINK_SUBCAP_MINSHARE = parse(Float64, get(ENV, "LINK_SUBCAP_MINSHARE", "0"))
    (0 <= LINK_SUBCAP_MINSHARE < 1) || error("LINK_SUBCAP_MINSHARE must be in [0, 1)")
    LINK_SUBCAP_MINSHARE > 0 && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_sbm" * get(ENV, "LINK_SUBCAP_MINSHARE", "0"))
    # LINK_HOLD_DUST="yt,w" (+ LINK_HOLD_FROM/OUT/SHARE; against a solver fault in 2026; RareEarthNest
    # _re_hold_dust!): exports from sources with no own output held at the no-controls quantity. Tagged in OUT_TAG.
    let ks = filter(k -> haskey(ENV, k), ["LINK_HOLD_DUST", "LINK_HOLD_FROM", "LINK_HOLD_OUT", "LINK_HOLD_SHARE"])
        !isempty(ks) && isempty(strip(get(ENV, "LINK_HOLD_DUST", ""))) && error("LINK_HOLD_FROM/OUT/SHARE need LINK_HOLD_DUST")
        isempty(ks) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_hold" * bytes2hex(sha256(join(["$k=$(ENV[k])" for k in ks], ";")))[1:8])
    end
    # LINK_STOCKS_CARRY="block:S,..." or "*:S" (off by default): a stock S in years of the block's normal flow,
    # which may exceed 1, carried from year to year. Each year from the block's first cut year the
    # bite is max(0, cut - S_left) and S_left falls by the cut it covered; no restocking. Once the
    # stock is gone the block follows its own path. "*" sets every mineral block (MINERALS). Not with
    # LINK_STOCKS. S = 0.25 on a full first-year cut bites as LINK_STOCKS=0.25 does.
    const LINK_STOCKS_CARRY = let d = Dict{String,Float64}(), v = strip(get(ENV, "LINK_STOCKS_CARRY", ""))
        for q in filter(!isempty, strip.(split(v, ",")))
            f = split(q, ":"); length(f) == 2 || error("LINK_STOCKS_CARRY: bad entry $q (block:S)")
            x = parse(Float64, f[2]); (isfinite(x) && x >= 0) || error("LINK_STOCKS_CARRY: bad stock in $q")
            if f[1] == "*"
                for (k, g, _, _) in LINK_BLOCKS
                    g in MINERALS && (d[k] = x)
                end
            else
                i = findfirst(b -> b[1] == f[1], LINK_BLOCKS)
                i === nothing && error("LINK_STOCKS_CARRY: no cap named $(f[1]) in LINK_CAPS")
                LINK_BLOCKS[i][2] in MINERALS || error("LINK_STOCKS_CARRY: $(f[1]) is not a mineral block (chips hold no stock)")
                d[String(f[1])] = x
            end
        end
        !isempty(v) && isempty(d) && error("LINK_STOCKS_CARRY: no block set")
        d
    end
    function link_stocks_carry(paths, S)
        isempty(S) && return paths
        ph = parse(Int, get(ENV, "REE_PHASE", "3")); st0 = parse(Int, get(ENV, "REE_START", "2025"))
        out = copy(paths)
        for (k, g, _, c) in LINK_BLOCKS
            haskey(S, k) || continue
            p = haskey(out, k) ? copy(out[k]) : [(st0 + i, c * (i + 1) / ph) for i in 0:ph-1]
            isempty(p) && continue
            cut(y) = (i = findlast(t -> t[1] <= y, p); i === nothing ? 0.0 : p[i][2])
            s = S[k]; y = p[1][1]; q = Tuple{Int,Float64}[]
            while s > 1e-12 && y <= 2040
                cy = cut(y); b = max(0.0, cy - s); s -= cy - b
                push!(q, (y, b)); y += 1
            end
            y <= 2040 && push!(q, (y, cut(y)))
            for t in p
                t[1] > y && push!(q, t)
            end
            out[k] = q
        end
        out
    end
    const LINK_STOCKS = parse(Float64, get(ENV, "LINK_STOCKS", "0"))
    LINK_STOCKS > 0 && !isempty(LINK_STOCKS_CARRY) && error("LINK_STOCKS and LINK_STOCKS_CARRY: set one")
    0 <= LINK_STOCKS < 1 || error("LINK_STOCKS must lie in [0, 1)")
    LINK_STOCKS > 0 && isempty(LINK_BLOCKS) && error("LINK_STOCKS needs LINK_CAPS")
    const LINK_PATHS = let p0 = link_start(get(ENV, "LINK_START", ""))
        if haskey(ENV, "LINK_CAP_PATH")
            isfile(ENV["LINK_CAP_PATH"]) || error("LINK_CAP_PATH: no file $(ENV["LINK_CAP_PATH"])")
            pf = link_cap_path(ENV["LINK_CAP_PATH"])
            isempty(intersect(keys(p0), keys(pf))) || error("LINK_CAP_PATH and LINK_START both set $(join(intersect(keys(p0), keys(pf)), ", "))")
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_cpath" * bytes2hex(sha256(read(ENV["LINK_CAP_PATH"])))[1:8]
            p0 = merge(p0, pf)
        end
        LINK_STOCKS > 0 && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_stk$(LINK_STOCKS)")
        isempty(LINK_STOCKS_CARRY) || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_stkc" * bytes2hex(sha256(join(sort(["$k:$v" for (k, v) in LINK_STOCKS_CARRY]), ",")))[1:8])
        out = link_stocks_carry(link_stocks(p0, LINK_STOCKS), LINK_STOCKS_CARRY)
        # LINK_REROUTE twins: binding (the token) in the years the parent's final path cuts, open otherwise
        for (n, k) in LINK_REROUTE_OF
            haskey(out, n) && delete!(out, n)
            haskey(out, k) || continue
            out[n] = [(y, c > 0 ? 0.001 : 0.0) for (y, c) in out[k]]
            if haskey(LINK_REROUTE_GROW_OF, n)
                # a growing twin (LINK_REROUTE_GROW): its cap is the reference flow x the region's own path index for the
                # good, one step a year from the parent's first step to LAST_YEAR (RareEarthNest grow_paths)
                _, g, r = LINK_REROUTE_GROW_OF[n]
                v = get(REE_CAP_PATH_REG, (g, r), get(REE_CAP_PATH_REG, (g, "*"), get(REE_CAP_PATH, g, [(2025, 1.0)])))
                ix(y) = y <= v[1][1] ? v[1][2] : y >= v[end][1] ? v[end][2] :
                    (i = findlast(x -> x[1] <= y, v); v[i][2] + (v[i+1][2] - v[i][2]) * (y - v[i][1]) / (v[i+1][1] - v[i][1]))
                # the index is on 2025 output and the cap's reference flow f_y has already grown since the reference
                # file's first year y0, so the cap is max(f_y, f_y0 x ix(y)/ix(y0)), y0 = 2025 (the index's base) when the file has it: multiplier max(1, ix(y)/ix(y0) x f_y0/f_y)
                # (x ix(y) on f_y would count the reference growth twice)
                fr = Dict{Int,Float64}()
                for l in eachline(ENV["LINK_CAP_REF"])
                    f = split(l, ","); (length(f) == 5 && all(isdigit, f[1])) || continue
                    (f[2] == g && f[3] == r && f[4] in LINK_REROUTE_GROW_DEST[n]) || continue
                    yy = parse(Int, f[1]); fr[yy] = get(fr, yy, 0.0) + parse(Float64, f[5])
                end
                y0 = haskey(fr, 2025) ? 2025 : minimum(keys(fr)); fr[y0] > 0 || error("LINK_REROUTE_GROW: $n has no reference flow in $y0")
                mult(y) = (fy = get(fr, y, fr[maximum(keys(fr))]); fy > 0 ? max(1.0, ix(y) / ix(y0) * fr[y0] / fy) : 1.0)
                LINK_GROW_PATHS[n] = [(y, mult(y)) for y in minimum(first.(out[k])):parse(Int, get(ENV, "LAST_YEAR", "2040"))]
                println("LINK_REROUTE_GROW $n: cap multiplier on the year's reference flow ", join(["$y:$(round(m, digits=3))" for (y, m) in LINK_GROW_PATHS[n] if y % 5 == 0 || y == LINK_GROW_PATHS[n][1][1]], ", "))
            end
        end
        out
    end
    isempty(LINK_PATHS) || println("LINK cut paths: ", join(["$k " * join(["$y:$(round(c, digits=4))" for (y, c) in p], ",") for (k, p) in sort(collect(LINK_PATHS))], "; "))
    !isempty(LINK_BLOCKS) && haskey(ENV, "REE_CUT") && error("LINK_CAPS sets the cuts: unset REE_CUT")
    TOOLS_SPLIT && parse(Float64, get(ENV, "REE_CUT", "0")) > 0 && error("REE_CUT caps every critical good, tools included: with TOOLS_SPLIT=1 use LINK_CAPS")
    # LINK_CAP_REF=<csv>: the caps are measured against these
    # flows (year,good,src,dst,qxs: the AI-alone run's trade in the critical goods,
    # written by extract_cap_flows.jl from that run's file) instead of the no-AI
    # baseline's, so a 30% chip cut is 30% of the chip trade there would be with AI.
    # The reference must come from an AI-alone run with the same settings; RUNS=no_ai
    # (the cut alone) keeps the baseline as its reference, so it goes in a separate run.
    const LINK_CAP_FLOWS = let out = Dict{Tuple{Int,String,String,String},Float64}()
        if haskey(ENV, "LINK_CAP_REF")
            isempty(LINK_BLOCKS) && error("LINK_CAP_REF needs LINK_CAPS")
            "no_ai" in split(get(ENV, "RUNS", ""), ",") && error("LINK_CAP_REF: run no_ai (the cut alone, against the no-AI baseline) in a separate run without it")
            ls = collect(eachline(ENV["LINK_CAP_REF"]))
            # the split layer the reference runs used: a file headed
            # "# split <digest>" must match; one without needs the default layer
            # a buyer-mode file (make_capref_blend.jl buyer=) ends its first line
            # with " buyer=<sources>:<goods>": its qfm rows blend each buyer's own purchases
            # and " from=<year>" before it: rows before
            # that year are the AI path's, unblended; it must be REE_START (a file without it holds
            # the cut in 2026 too, where RareEarthNest's 1.65 x reference bound for China's ict)
            bm = isempty(ls) ? nothing : match(r"( from=([0-9]+))? buyer=([^ :]+):([^ ]+)$", ls[1])
            bsrc, bgoods = bm === nothing ? (String[], String[]) : (sort(String.(split(bm[3], "-"))), String.(split(bm[4], ",")))
            bm === nothing || bm[2] == get(ENV, "REE_START", "2025") || error("LINK_CAP_REF: buyer-mode file $(bm[2] === nothing ? "without from= (its rows before the cut hold the cut)" : "from=$(bm[2])") needs from=$(get(ENV, "REE_START", "2025")) (REE_START); rebuild it with make_capref_blend.jl and REE_START set")
            if !isempty(ls) && startswith(ls[1], "# split ")
                want = link_ref_tag(); l1 = bm === nothing ? ls[1] : ls[1][1:bm.offset-1]
                (l1 == want || l1 == want * " tcut") || error("LINK_CAP_REF: built on another split layer or settings ($(ls[1]), want $want; REE_DEP and CHIP_CATCHUP must match)")
                ls = ls[2:end]
            else
                (isempty(CHIP_SPLIT) && !TOOLS_SPLIT && !CHIP_OWNUSE && !CHIP_MINFIX) || error("LINK_CAP_REF: the file has no split digest; with CHIP_SPLIT=$CHIP_SPLIT (TOOLS_SPLIT, CHIP_OWNUSE) rebuild it (extract_cap_flows.jl / make_capref_blend.jl with the split file)")
                (isempty(strip(get(ENV, "REE_DEP", ""))) && !haskey(ENV, "CHIP_CATCHUP")) || error("LINK_CAP_REF: the file has no reference tag; with REE_DEP or CHIP_CATCHUP set rebuild it with the split file and the same settings")
            end
            for l in ls[2:end]
                f = split(l, ","); length(f) == 5 || error("LINK_CAP_REF: bad row $l")
                v = parse(Float64, f[5]); (isfinite(v) && v >= 0) || error("LINK_CAP_REF: bad flow in $l")
                out[(parse(Int, f[1]), String(f[2]), String(f[3]), String(f[4]))] = v
            end
            isempty(out) && error("LINK_CAP_REF: no rows in $(ENV["LINK_CAP_REF"])")
            # buyer caps on chips (LINK_CAPS sixth field): the cap is the file's qfm:<buyer> rows,
            # which only a buyer-mode file blends on the buyer's own purchases (the default file
            # scales them by the destination's all-buyer ratio: about twice the chips for an
            # ict-only cap). Whole-flow caps read the qxs rows, the same in both files.
            # (the source check holds for any buyer cap on a good the file
            # blends, and such a file already holds the cut, so the cap's own cut is the token)
            for (k, g, _, c) in LINK_BLOCKS
                # exempt-makers caps are buyer caps too (on every activity but the makers)
                (haskey(LINK_BUYERS, k) || (LINK_EXEMPT_MAKERS && g in ("ica", "icl", "icm"))) || continue   # ICMB: good
                g in CHIP_GOODS && !(g in bgoods) && error("LINK_CAP_REF: buyer cap $k on $g needs a file built with make_capref_blend.jl buyer=<the cap's sources> blending $g (first line ends \" buyer=...:$g\")")
                g in bgoods || continue
                sort(unique(LINK_SOURCES[k])) == bsrc || error("LINK_CAP_REF: buyer cap $k has sources $(join(sort(unique(LINK_SOURCES[k])), "-")), the file was built for $(join(bsrc, "-"))")
                c <= 0.001 || error("LINK_CAP_REF: buyer cap $k on $g has cut $c, but the buyer-mode file already holds the cut: use 0.001")
                all(x -> last(x) <= 0.001, get(LINK_PATHS, k, Tuple{Int,Float64}[])) || error("LINK_CAP_REF: buyer cap $k on $g has a cut path above 0.001 (LINK_CAP_PATH / LINK_STOCKS), but the buyer-mode file already holds the cut")
            end
            ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_capref" * bytes2hex(sha256(read(ENV["LINK_CAP_REF"])))[1:8]
        else
            # a buyer cap measured on the no-AI baseline binds on the AI path's larger purchases
            # before it starts: AI runs need the AI path's reference
            isempty(LINK_BUYERS) || split(get(ENV, "RUNS", ""), ",") == ["no_ai"] ||
                error("LINK_CAPS buyer caps in AI runs need LINK_CAP_REF (the AI path's purchases)")
            (LINK_EXEMPT_MAKERS && !LINK_STATIC) && split(get(ENV, "RUNS", ""), ",") != ["no_ai"] &&
                error("LINK_CAPS_EXEMPT_MAKERS in dynamic AI runs: the buyer caps would be measured on the no-AI baseline; no_ai runs only")
        end
        out
    end
    # the fixed-content buyers (RareEarthNest content; icmb in with CHIP_ICMB: dies per packaged chip are fixed)
    # REE_DEP_FIXED=1 (diagnostic option): the dependent parts a_re become fixed-content
    # buyers (ε = 0, as Nassar et al.'s rationing reading), instead of CRESH buyers with the goods' ε. Default 0 = off.
    get(ENV, "REE_DEP_FIXED", "0") in ("0", "1") || error("REE_DEP_FIXED must be 0 or 1")
    const REE_DEP_FIXED = get(ENV, "REE_DEP_FIXED", "0") == "1"
    ree_content() = [CI_CHIPS ? ["mag"; CHIP_GOODS; (CHIP_ICMB ? ["icmb"] : String[]); (TOOLS_SPLIT ? ["tol"] : String[])] : ["mag"]; sort(collect(keys(LINK_FEED)));
                     (REE_DEP_FIXED ? sort([_rs_twin(a) for a in keys(REE_DEP)]) : String[])]
    # with a cut, the no-shock check zeroes it (same equations, the blocks' cuts are data)
    # prorata with a cut needs its reference use (else the module stops in the first year of the cut)
    REE_ALLOC == "prorata" && isempty(REE_ALLOC_REF) && (parse(Float64, get(ENV, "REE_CUT", "0")) != 0 || any(b -> b[4] != 0, LINK_BLOCKS)) &&
        error("REE_ALLOC=prorata with a mineral cut needs REE_ALLOC_REF (the pair's qfa rows)")
    ree_module(; cut=parse(Float64, get(ENV, "REE_CUT", "0")), zero=false) = RareEarthNest(; goods=first.(LINK_GOODS),
        content=ree_content(), free=LINK_FREE, curve_goods=LINK_CURVE, curve_from=REE_CURVE_FROM, curve_from_goods=REE_CURVE_FROM_GOODS,
        out_path=REE_CAP_PATH, out_path_reg=REE_CAP_PATH_REG, out_path_reg_real=REE_CAP_PATH_REAL, out_path_ref=REE_CAP_PATH_REF, out_path_base=parse(Int, get(ENV, "REE_CAP_PATH_BASE", "2025")),
        out_path_k=(REE_CAP_PATH_HARD !== nothing && REE_CAP_PATH_HARD.goods === nothing) ? REE_CAP_PATH_HARD.k : parse(Float64, get(ENV, "REE_CAP_PATH_K", "0.01")), out_path_k2=(REE_CAP_PATH_HARD !== nothing && REE_CAP_PATH_HARD.goods === nothing) ? REE_CAP_PATH_HARD.k : parse(Float64, get(ENV, "REE_CAP_PATH_K2", "0.5")), out_path_k_goods=(REE_CAP_PATH_HARD === nothing || REE_CAP_PATH_HARD.goods !== nothing) ? REE_CAP_PATH_K_GOODS : Dict(g => REE_CAP_PATH_HARD.k for g in keys(REE_CAP_PATH)), out_path_hard=(REE_CAP_PATH_HARD === nothing || REE_CAP_PATH_HARD.goods === nothing) ? Dict{String,Float64}() : Dict(g => REE_CAP_PATH_HARD.k for g in REE_CAP_PATH_HARD.goods), out_path_k2_goods=REE_CAP_PATH_K2_GOODS, out_path_hard_to_curve=get(ENV, "REE_CAP_PATH_HARD_TO_CURVE", "0") == "1",
        lag_goods=(CI_CHIPS && CHIP_CAP == "lag") ? Dict(g => CHIP_LAG for g in CHIP_GOODS) : Dict{String,Tuple{Float64,Float64}}(),
        lag_limit=CHIP_CAP != "lag" ? Dict{String,Tuple{Int,Float64}}() : zero ? Dict(r => (y, 1.0) for (r, (y, _)) in chip_tools(CHIP_TOOLS)) : chip_tools(CHIP_TOOLS),
        pace_goods=(CI_CHIPS && CHIP_CAP == "pace") ? CHIP_PACE : Dict{String,Float64}(), pace_goods_reg=(CI_CHIPS && CHIP_CAP == "pace") ? CHIP_PACE_REG : Dict{Tuple{String,String},Float64}(),
        pace_start=CHIP_PACE_START, pace_rent=CHIP_PREMIUM_TO, pace_limit_goods=CHIP_TOOLS_SHARE, pace_capacity=CHIP_PACE_CAPACITY, pace_floor=zero ? Dict{Tuple{Int,String,String},Float64}() : CHIP_PACE_FLOOR, pace_floor_free=CHIP_PACE_FLOOR_FREE, pace_mult_cap=zero ? Dict{Tuple{String,String},Float64}() : CHIP_HOME_CAP, home_shift=zero ? Dict{Tuple{Int,String,String},Float64}() : CHIP_HOME_SHIFT, home_learn=zero ? Dict{Tuple{Int,String,String},Float64}() : CHIP_HOME_LEARN, home_learn_endo=zero ? Dict{Tuple{String,String},NTuple{3,Float64}}() : CHIP_HOME_LEARN_ENDO, rent_waste=REE_RENT_WASTE,
        pace_shrink=(CI_CHIPS && CHIP_CAP == "pace") ? CHIP_SHRINK : Dict{String,Float64}(),
        cap_floor=(CI_CHIPS && CHIP_CAP == "pace") ? CHIP_CAPFLOOR : Dict{String,Float64}(), pace_base=CHIP_PACE_BASE,
        pace_limit_s=(zero || haskey(ENV, "CHIP_TOOLS_LINK")) ? Dict{String,Float64}() : CHIP_TOOLS_S,
        pace_tools_cut=zero ? Dict{String,Vector{Tuple{Int,Float64}}}() : CHIP_TOOLS_CUT, pace_tools_d=CHIP_TOOLS_LINK > 0 ? CHIP_TOOLS_LINK : 0.12,
        pace_tools_s=(zero || !haskey(ENV, "CHIP_TOOLS_LINK")) ? Dict{String,Float64}() : CHIP_TOOLS_S, pace_tools_s_reg=(zero || !haskey(ENV, "CHIP_TOOLS_LINK")) ? Dict{Tuple{String,String},Float64}() : CHIP_TOOLS_S_REG,
        pace_tools_recv=(zero || !CHIP_TOOLS_RECV) ? "" : "tol", pace_move_all=get(ENV, "CHIP_TOOLS_MOVE_ALL", "1") != "0", pace_tools_ref=zero ? Dict{Tuple{Int,String,String,String},Float64}() : CHIP_TOOLS_REF, pace_move=zero ? Tuple{String,String,String,Float64}[] : CHIP_TOOLS_MOVE, buyer_taxes=zero ? Tuple{String,Vector{String},Vector{String},Vector{String},Float64,Int}[] : LINK_DENY, pace_own=CHIP_PREMIUM_OWN,
        pace_loss=(CHIP_CAP != "pace" || zero) ? Dict{String,Tuple{Int,Float64}}() : chip_loss(CHIP_LOSS),
        pace_loss_years=(CHIP_CAP != "pace" || zero) ? Dict{String,Int}() : chip_loss_years(CHIP_LOSS),
        pace_loss_kill=CHIP_LOSS_KILL && CHIP_CAP == "pace" && !zero, pace_loss_idle=CHIP_LOSS_IDLE && CHIP_CAP == "pace" && !zero,
        pace_decay=(CHIP_CAP != "pace" || zero) ? Dict{Tuple{String,String},Tuple{Int,Float64,Float64}}() : CHIP_DECAY,
        pace_keep_from=(CHIP_CAP != "pace" || zero) ? Dict{String,Int}() : CHIP_PREMIUM_KEEP,
        taxes=!zero ? LINK_TAX : isempty(LINK_TAX_TO) ? Tuple{String,Vector{String},Vector{String},Float64}[] : [(g, s, d, 0.0) for (g, s, d, _) in LINK_TAX],
        tax_to=LINK_TAX_TO,   # the no-shock check keeps the routed flows (same equations) at rate 0
        pace_limit=(CHIP_CAP != "pace" || zero) ? Dict{String,Tuple{Int,Float64}}() : chip_tools(CHIP_TOOLS),   # the no-shock check keeps the variable, at scale 1
        thrift=Dict(k => (zero ? 0.0 : sv, y0, n) for (k, (sv, y0, n)) in LINK_THRIFT),
        thrift_eta=Dict(g => (zero ? 0.0 : get(LINK_THRIFT_ETA, g, 0.0)) for g in union(keys(LINK_THRIFT_ETA), keys(LINK_SUBCAP))), thrift_cap=LINK_THRIFT_CAP, thrift_eta_buyers=LINK_THRIFT_BUYERS,
        sub_cap=LINK_SUBCAP, sub_cap_years=LINK_SUBCAP_YEARS, sub_cap_k=LINK_SUBCAP_K, sub_cap_onesided=LINK_SUBCAP_ONESIDED, sub_cap_onesided_log=LINK_SUBCAP_ONESIDED_LOG, pmax_all=LINK_PMAX, pmax_k=LINK_PMAX_K, sub_cap_minshare=LINK_SUBCAP_MINSHARE, sub_cap_active=!zero, sub_cap_start=parse(Int, get(ENV, "LINK_SUBCAP_START", get(ENV, "REE_START", "2025"))),   # diagnostic option: all-buyer saving ceiling (off = empty)   # the no-shock check keeps the cells at eta 0
        sigm_goods=merge(CI_CHIPS ? Dict("ga" => 8.4, "ge" => 8.4, "sb" => 8.4, (CHIP_YW ? ["w" => 8.4] : Pair{String,Float64}[])...) : Dict{String,Float64}(),
            CHIP_SIGMA === nothing ? Dict{String,Float64}() : Dict("icl" => CHIP_SIGMA[2], "icm" => CHIP_SIGMA[2]),   # ICMB: good
            TOOLS_SPLIT ? Dict("tol" => (isfinite(TOOLS_SIGM[]) ? TOOLS_SIGM[] : error("TOOLS_SPLIT: the tools' σM is set in the data hook, which has not run"))) : Dict{String,Float64}(),
            # REE_SIGM_GOODS "good:σ;...": a flat σM for the named goods in place of the
            # σM path (sigm0 -> REE_SIGM_LONG), as ga/ge/sb/w; the runs use the parent sector's GTAP ESUBM, ica 9.1 (docs/PARAMETERS.md)
            Dict(String(first(split(x, ":"))) => parse(Float64, last(split(x, ":"))) for x in split(get(ENV, "REE_SIGM_GOODS", ""), r"[;,]", keepempty=false))),
        ramp_delay=parse(Int, get(ENV, "REE_RAMP_DELAY", "0")), eps_year=parse(Int, get(ENV, "REE_EPS_YEAR", "2032")), sigm_year=parse(Int, get(ENV, "REE_SIGM_YEAR", "2033")),
        blocks=[(k, g, d, zero ? 0.0 : c) for (k, g, d, c) in LINK_BLOCKS], block_sources=LINK_SOURCES, rent_importer=unique([filter(k -> !haskey(link_buyers(), k), LINK_RENT_IMPORTER); collect(keys(link_exempt()))]), block_buyers=link_buyers(), stack_buyers=LINK_CAPS_STACK, buyer_cut_total=LINK_BUYER_CUT_TOTAL, exempt_makers=link_exempt(),
        rent_exporter=[k for (k, g, _, _) in LINK_BLOCKS if k in LINK_RENT_EXPORTER && ((g in ("ica", "icl", "icm") && (haskey(link_buyers(), k) || haskey(link_exempt(), k))) || (LINK_CAPS_STACK && g in MINERALS && haskey(link_buyers(), k)))],   # ICMB: good; mineral buyer caps only with stacked refusals (LINK_CAPS_STACK)
        mu_step=LINK_MU_STEP, mu_step_thrift_hold=let v = parse(Float64, get(ENV, "MU_STEP_THRIFT_HOLD", "0")); (v == 0 || 0 < v < 1) || error("MU_STEP_THRIFT_HOLD is 0 (linear) or in (0, 1)"); v end,   # solver path only, like DYN_STEPS (a fallback): not a model setting, the solution is the same
        mu_step_tighten=let v = parse(Int, get(ENV, "MU_STEP_TIGHTEN", "0")); v in (0, 1, 2) || error("MU_STEP_TIGHTEN is 0 (off), 1 (thrift) or 2 (thrift and mu)"); v end,   # solver path only: the step aids also fire when an already-closed refusal cap tightens (phased refusals, 2028-29); same solution
        fb_noncancel=let v = get(ENV, "RE_FB_NONCANCEL", "0"); v in ("0", "1") || error("RE_FB_NONCANCEL is 0 or 1"); v == "1" end,   # numerics only: non-cancelling FB form on the pace/floor/idle complementarities; same equations
        cap_on_output=let v = get(ENV, "LINK_CAP_ON_OUTPUT", "0"); v in ("0", "1", "2", "3") || error("LINK_CAP_ON_OUTPUT is 0, 1, 2 or 3"); v in ("1", "2") end,
        cap_hybrid=get(ENV, "LINK_CAP_ON_OUTPUT", "0") == "3", cap_hybrid_k=parse(Float64, get(ENV, "LINK_CAP_HYBRID_K", "8")),   # diagnostic option: price cap with rationing (USGS OFR 2025-1047 p.14)
        cap_out_waste=let v = get(ENV, "LINK_CAP_OUT_WASTE", "0"); v in ("0", "1") || error("LINK_CAP_OUT_WASTE is 0 or 1"); v == "1" && !(get(ENV, "LINK_CAP_ON_OUTPUT", "0") in ("1", "2")) && error("LINK_CAP_OUT_WASTE=1 needs LINK_CAP_ON_OUTPUT=1 or 2"); v == "1" end,   # diagnostic option: output-wedge revenue spent, not income
        cap_out_weighted=get(ENV, "LINK_CAP_ON_OUTPUT", "0") == "2",   # output wedge shared by each maker's mineral intensity (buyer-cap wedge on chip makers' output tax); off by default; used for targeted refusals (LINK_CAP_ON_OUTPUT=2)
        mu_step_bump=let v = get(ENV, "MU_STEP_BUMP", "0"); v in ("0", "1") || error("MU_STEP_BUMP is 0 or 1"); v == "1" end,   # solver path only (diagnostic): bump-shaped stepped mu, mu at both ends
        cap_floor_lmin=let v = parse(Float64, get(ENV, "CAPFLOOR_LMIN", "1e-6")); 1e-8 < v < 1 || error("CAPFLOOR_LMIN must be in (1e-8, 1)"); v end,   # diagnostic option: capital-floor idle threshold; default 1e-6; other values change results slightly
        mu_step_blocks=LINK_MU_STEP > 0 ? [k for (k, g, _, _) in LINK_BLOCKS if haskey(link_buyers(), k) && !(g in ("ica", "icl", "icm"))] : String[],   # ICMB: good
        paths=zero ? Dict{String,Vector{Tuple{Int,Float64}}}() : LINK_PATHS, grow_paths=zero ? Dict{String,Vector{Tuple{Int,Float64}}}() : LINK_GROW_PATHS,
        cap_flows=zero ? Dict{Tuple{Int,String,String,String},Float64}() : LINK_CAP_FLOWS,
        to=haskey(ENV, "REE_TO") ? String.(split(ENV["REE_TO"], ",")) : REE_US_BLOC, cut,
        eps0=parse(Float64, get(ENV, "REE_EPS", "0.1")), eps_long=parse(Float64, get(ENV, "REE_EPS_LONG", "0.5")),
        eps_goods=Dict(let f = split(x, ":"); length(f) in (3, 4) || error("REE_EPS_GOODS: \"$x\" is not good:short:long[:start]"); String(f[1]) => (parse(Float64, f[2]), parse(Float64, f[3])) end
                       for x in split(get(ENV, "REE_EPS_GOODS", ""), r"[;,]", keepempty=false)),
        # REE_EPS_GOODS 4th field (per-mineral adaptation clock): the good's
        # ramp start year (long run at start + REE_EPS_YEAR - REE_START); unset = the common clock. In the value, so in the
        # file tag, BASELINE_KEY and the reference signature (ref_tag.jl sig=) like the rest of REE_EPS_GOODS.
        # REE_EPS_SHAPE=geometric: the REE_EPS_GOODS goods
        # move from short to long run at the adjustment speed their own estimates imply, rho = 1 - short/long (RareEarthNest
        # eps_goods_geometric); linear (default) = the straight line.
        eps_goods_geometric=let v = get(ENV, "REE_EPS_SHAPE", "linear"); v in ("linear", "geometric") || error("REE_EPS_SHAPE is linear or geometric"); v == "geometric" end,
        eps_goods_start=Dict(let f = split(x, ":"); String(f[1]) => parse(Int, f[4]) end
                             for x in split(get(ENV, "REE_EPS_GOODS", ""), r"[;,]", keepempty=false) if length(split(x, ":")) == 4),
        sigm_long=parse(Float64, get(ENV, "REE_SIGM_LONG", "2.0")),
        start=parse(Int, get(ENV, "REE_START", "2025")), phase_in=parse(Int, get(ENV, "REE_PHASE", "3")),
        idle_rent=parse(Float64, get(ENV, "REE_IDLE", "0.01")), with_gtape=REE_WITH_GTAPE,
        alloc_acts=REE_ALLOC_ACTS, alloc_ref=zero ? Dict{Tuple{Int,String,String,String},Float64}() : REE_ALLOC_REF)
    # LINK_TARIFF=routes.csv (escalation on top of today's
    # US-China tariffs; off by default): TariffLayer (GTAP-modules/tariff_layer.jl) adds, from
    # LINK_TARIFF_FROM (default 2025), the same extra import tariff on every good of each
    # route so that the route's trade-weighted rate at base trade equals the file's target
    # (src,dst,target,asof,source rows; applied rates). The
    # critical goods (LINK_GOODS, and tol with TOOLS_SPLIT) are left out: the caps and fees
    # sit on their tms/txs. Policy runs only, unless LINK_TARIFF_BASE=1 (the tariffs then also
    # in the baseline, and in BASELINE_KEY below). Revenue to the importer (core GTAP).
    const LINK_TARIFF_SET = haskey(ENV, "LINK_TARIFF") ? (; file=(isfile(ENV["LINK_TARIFF"]) ? ENV["LINK_TARIFF"] : error("LINK_TARIFF: no file $(ENV["LINK_TARIFF"])")),
        from=parse(Int, get(ENV, "LINK_TARIFF_FROM", "2025")), base=get(ENV, "LINK_TARIFF_BASE", "0") == "1") : nothing
    get(ENV, "LINK_TARIFF_BASE", "0") in ("0", "1") || error("LINK_TARIFF_BASE must be 0 or 1")
    LINK_TARIFF_SET === nothing && (haskey(ENV, "LINK_TARIFF_FROM") || haskey(ENV, "LINK_TARIFF_BASE")) && error("LINK_TARIFF_FROM and LINK_TARIFF_BASE need LINK_TARIFF")
    LINK_TARIFF_SET === nothing || (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_tariff" * bytes2hex(sha256(read(ENV["LINK_TARIFF"])))[1:8] *
        "f$(LINK_TARIFF_SET.from)" * (LINK_TARIFF_SET.base ? "base" : ""))
    tariff_module() = TariffLayer(; routes=tariff_layer_routes(LINK_TARIFF_SET.file),   # built when the spec is (TariffLayer is defined by then)
        from=LINK_TARIFF_SET.from, base=LINK_TARIFF_SET.base,
        exclude=unique([String.(first.(LINK_GOODS)); get(ENV, "TOOLS_SPLIT", "0") == "1" ? ["tol"] : String[];
                        # services: the targets are merchandise rates; those in the model
                        intersect(["con", "trd", "transport", "ict", "fin", "realestate", "prof_bus", "public", "oth_svc", "obs", "osg", "dwe", "cmn", "ins", "otp", "wtp", "atp", "ros"],
                                  [String(f[2]) for f in (split(l, ",") for l in eachline(joinpath(LINK_DIR, "model_map_link.csv"))) if f[1] == "sector"])]))
    EXTRA_MODULES() = [[ree_module()]; LINK_TARIFF_SET === nothing ? [] : [tariff_module()]; CHIP_TOOLS_INV_SIGMA === nothing ? [] : [ToolsInvest(good="tol", sigma=CHIP_TOOLS_INV_SIGMA)]]
    # the no-shock check of ai_model.jl runs with the cut at 0 (same equations); a tariff
    # that is only a policy is left out of it, one in the baseline stays
    CHECK_SPEC(sp) = ModelSpec([m isa RareEarthNest ? ree_module(cut=0.0, zero=true) : m for m in sp.modules
                                if !(m isa TariffLayer && !m.base)]...)
    if LINK_STATIC
        # checks on the caps: a static run takes whole-flow caps only, and with
        # STATIC_BLEND the token cut on the blended goods
        isempty(LINK_BUYERS) || error("SPEC=static: buyer caps (LINK_CAPS sixth field) are not built for a static run; use whole-flow caps (with STATIC_BLEND for today's rules with AI)")
        for (k, g, _, c) in LINK_BLOCKS
            haskey(STATIC_BLEND, g) && !(0 < c <= 0.001) && error("SPEC=static: cap $k on blended good $g needs the token cut 0.001 (STATIC_BLEND holds the cut)")
        end
        isempty(STATIC_BLEND) || all(g -> any(b -> b[2] == g, LINK_BLOCKS), keys(STATIC_BLEND)) || error("STATIC_BLEND names a good with no cap in LINK_CAPS")
        const STATIC_REFS = Dict{String,Any}()
        # the reference a cap is measured on: the AI shock alone (policy cuts at 0), solved
        # once per AI scenario; the data base for no_ai
        function STATIC_REF(key, sy)
            key == "no_ai" && return nothing
            haskey(STATIC_REFS, key) && return STATIC_REFS[key]
            note("== static: $key, the AI shock alone (the caps' reference) ==")
            mc.data = deepcopy(cal)
            STATIC_REFS[key] = run_static!(CHECK_SPEC(spec), mc, cal; shock! = m -> (ai_shock!(m, key, sy); static_long!(m)), (@isdefined(STATIC_KW) ? STATIC_KW : (;))...).states[0]
        end
        sfin(x) = (v = Float64(x); isfinite(v) ? v : NaN)
        # STATIC_LONG=1 (Carey's medium-term frame): buyers' ε and the
        # sourcing σM at their long-run values (REE_EPS_LONG, REE_SIGM_LONG) instead of the
        # first year's; goods with a flat σM (sigm_goods) and makers' fixed content unchanged
        const STATIC_LONG = get(ENV, "STATIC_LONG", "0") == "1"
        STATIC_LONG && (ENV["OUT_TAG"] = get(ENV, "OUT_TAG", "") * "_slong")
        function static_long!(m)
            STATIC_LONG || return nothing
            rn = get_module(spec, RareEarthNest)
            for (a, r) in keys(m.parameters["ree_nests"])
                a in rn.content || (m.data["re_eps"][a, r] = rn.eps_long)
            end
            for g in keys(rn.eps_goods), r in string.(collect(m.sets["reg"]))
                m.data["re_epg"][g, r] = rn.eps_goods[g][2]
            end
            for g in rn.goods, r in string.(collect(m.sets["reg"]))
                haskey(rn.sigm_goods, g) || (m.data["re_sigm"][g, r] = rn.sigm_long)
            end
            return nothing
        end
        function STATIC_SHOCK!(m, key, sref)
            static_long!(m)
            rn = get_module(spec, RareEarthNest)
            ref = sref === nothing ? cal : sref
            q = deepcopy(ref["qxs"]); q0 = cal["qxs"]
            for (g, c) in STATIC_BLEND, s_ in names(q, 2), d in names(q, 3)
                v, v0 = sfin(q[g, s_, d]), sfin(q0[g, s_, d])
                (isfinite(v) && isfinite(v0)) && (q[g, s_, d] = v0 + (1 - c) * max(0.0, v - v0))
            end
            # LINK_CAPS_EXEMPT_MAKERS: the buyer caps read the buyers' imports, blended as qxs
            fm = deepcopy(ref["qfm"]); fm0 = cal["qfm"]
            for (g, c) in STATIC_BLEND, a in names(fm, 2), d in names(fm, 3)
                v, v0 = sfin(fm[g, a, d]), sfin(fm0[g, a, d])
                (isfinite(v) && isfinite(v0)) && (fm[g, a, d] = v0 + (1 - c) * max(0.0, v - v0))
            end
            re_static_cap!(rn, m, Dict("qxs" => q, "qfm" => fm))
            # CHIP_LOSS: the regions' chips capped at (1 - share) x the reference output
            for (r, (_, sh)) in chip_loss(CHIP_LOSS), (g, r2) in m.parameters["ree_pace"]
                r2 == r || continue
                m.data["re_ocap"][g, r] = (1 - sh) * sfin(ref["qca"][g, g, r])
            end
            # CHIP_HOME_CAP: the cell's output at most m x the reference output
            for ((g, r), mm) in CHIP_HOME_CAP
                (g, r) in m.parameters["ree_pace"] || error("CHIP_HOME_CAP: $g in $r is not a pace cell")
                m.data["re_ocap"][g, r] = min(m.data["re_ocap"][g, r], mm * sfin(ref["qca"][g, g, r]))
            end
            return nothing
        end
    end
end
# a file name over 255 bytes fails: above 165 characters the
# settings part of OUT_TAG (after the run's own tag) becomes a digest; the full tag is logged
let t = get(ENV, "OUT_TAG", "")
    if length(t) > 165
        i = something(findfirst("_ree", t), 1:0)
        head, rest = isempty(i) ? ("", t) : (t[1:first(i)-1], t[first(i):end])
        ENV["OUT_TAG"] = head * "_cfg" * bytes2hex(sha256(rest))[1:12]
        println("OUT_TAG settings (shortened to _cfg", bytes2hex(sha256(rest))[1:12], "): ", rest)
    end
end
# every setting the no-AI, no-policy baseline depends on (ai_model.jl BASELINE_FROM checks it;
# REE_PHASE and REE_CUT act in policy runs only)
# (REE_ALLOC, REE_ALLOC_REF: the sharing rule is off in baseline runs, RareEarthNest alloc_acts)
# (REE_CAP_PATH_HARD acts in policy years only, RareEarthNest out_path_hard: not a baseline setting)
ENV["BASELINE_KEY"] = join(["$k=$(ENV[k])" for k in sort(collect(keys(ENV))) if (startswith(k, "REE_") && !(k in ("REE_PHASE", "REE_CUT", "REE_ALLOC", "REE_ALLOC_REF", "REE_CAP_PATH_HARD"))) || startswith(k, "CI_") || k in ("SPEC", "CHIP_SIGMA", "CHIP_SIGMA_ICA", "CHIP_HOME_SIGMA", "CHIP_CAP", "CHIP_ROUTE", "CHIP_ADV", "CHIP_ADV_ICT", "REGIONS_CSV", "ELY_SHARE", "ADOPTION", "GTAP_BENCHMARK")], " ") *
    (get(ENV, "LINK_TARIFF_BASE", "0") == "1" ? " tariff_base=" * bytes2hex(sha256(read(ENV["LINK_TARIFF"])))[1:8] * "f" * get(ENV, "LINK_TARIFF_FROM", "2025") : "") *
    ((CI_REE && CI_CHIPS) ? " split=" * bytes2hex(sha256(read(LINK_SPLIT_FILE)))[1:8] : "") *
    (get(ENV, "AI_HW_FINANCE", "income") == "saving" ? " hwfin=saving" : "")   # AI hardware from saving
include(joinpath(LINK_DIR, "..", "ai_economy", "ai_model.jl"))
