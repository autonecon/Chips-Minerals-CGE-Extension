# Model setup: reads the base data, aggregates it to the calling script's regions and
# sectors (default: nine regions and seven sectors), calibrates, and leaves `mc` in the
# standard closure with `cal` as the calibrated solution.
#
# GTAP_BENCHMARK points to the folder with gsdfdat.har, gsdfset.har and gsdfpar.har
# (the OCGE Data Base v5.5; a licensed GTAP Data Base also works).
# Without it, Data/GTAP10 is tried (a GTAP database the user provides; not included).
using GlobalTradeAnalysisProjectModelV7, HeaderArrayFile, JuMP, NamedArrays
const REPO = normpath(joinpath(@__DIR__, "..", ".."))
include(joinpath(REPO, "GTAP-RD-revised", "GTAPRD.jl"))
note(x...) = (println(stderr, x...); flush(stderr))

# Codes a database lacks are skipped (GTAP 10 folds some GTAP 11 countries
# into composite regions); any other unknown code is an error.
const _RETIRED_CODES = Set(["afg", "hti", "srb", "uzb", "irq", "lbn", "pse", "syr", "dza", "mli", "ner", "caf", "tcd", "cog", "cod", "gnq", "gab", "com", "sdn", "swz", "xcf"])
function assign_map!(dest, codes, label)
    known = Set(string.(names(dest)[1]))
    for c in codes
        if c in known
            dest[c] = label
        else
            c in _RETIRED_CODES || error("code $c is not in the database")
        end
    end
end

BASE = get(ENV, "GTAP_BENCHMARK", joinpath(REPO, "Data", "GTAP10"))
data_har = HeaderArrayFile.File(joinpath(BASE, "gsdfdat.har"))
sets_har = HeaderArrayFile.File(joinpath(BASE, "gsdfset.har"))
par_har = HeaderArrayFile.File(joinpath(BASE, "gsdfpar.har"))
hData0 = Dict(keys(data_har) .=> NamedArray.(values(data_har)))
hSets0 = Dict(keys(sets_har) .=> NamedArray.(values(sets_har)))
hPar0 = Dict(keys(par_har) .=> NamedArray.(values(par_har)))
reg_codes = string.(collect(hSets0["reg"])); com_codes = string.(collect(hSets0["comm"])); end_codes = string.(collect(hSets0["endw"]))
note("database: ", BASE, " | endw: ", join(end_codes, ","))
const GTAP10 = "sklab" in end_codes
# GTAP 10A ships ETRQ at about -1e-6, which breaks the make-matrix
# calibration; use GTAP 11's -5 (one commodity per activity, so the base is unchanged).
if all(x -> abs(x) < 1e-3, Array(hPar0["etrq"]))
    hPar0["etrq"] .= -5
    note("etrq was about zero; set to -5")
end

# CAL_INCP_CAP caps the CDE expansion parameter INCP (a calibration test).
if haskey(ENV, "CAL_INCP_CAP")
    cap = parse(Float64, ENV["CAL_INCP_CAP"])
    note("INCP capped at ", cap, ": ", count(>(cap), Array(hPar0["incp"])), " cells")
    hPar0["incp"] .= min.(hPar0["incp"], cap)
end

# A script can set REGION_GROUPS (label => GTAP codes) before including this
# file; unlisted countries go to "rest". The default is the nine regions listed below.
if !@isdefined(REGION_GROUPS)
    REGION_GROUPS = [
        # GTAP 10 has no Iraq: it is in xws (rest of Western Asia), whose oil
        # exports are almost all Iraq's, so xws joins the Gulf there.
        "gulf" => ["bhr", "irn", "irq", "kwt", "omn", "qat", "sau", "are", ("xws" in reg_codes && !("irq" in reg_codes) ? ["xws"] : String[])...],
        "east_asia" => ["chn", "hkg", "jpn", "kor", "mng", "twn", "xea"],
        "se_asia" => ["brn", "khm", "idn", "lao", "mys", "phl", "sgp", "tha", "vnm", "xse"],
        "south_asia" => ["afg", "bgd", "ind", "npl", "pak", "lka", "xsa"],
        "eu" => ["aut", "bel", "bgr", "hrv", "cyp", "cze", "dnk", "est", "fin", "fra", "deu", "grc", "hun", "irl", "ita", "lva", "ltu", "lux", "mlt", "nld", "pol", "prt", "rou", "svk", "svn", "esp", "swe"],
        "americas" => ["can", "usa", "mex", "xna", "arg", "bol", "bra", "chl", "col", "ecu", "pry", "per", "ury", "ven", "xsm", "cri", "gtm", "hnd", "nic", "pan", "slv", "xca", "dom", "hti", "jam", "pri", "tto", "xcb"],
        "oceania" => ["aus", "nzl", "xoc"],
        "russia" => ["rus"],
    ]
end
regMap = NamedArray(fill("rest", length(reg_codes)), (reg_codes,))
for (label, codes) in REGION_GROUPS
    assign_map!(regMap, codes, label)
end
# A script can also set COMMODITY_GROUPS (label => GTAP codes); unlisted
# commodities go to "manuf". The default is the seven-sector split below.
if !@isdefined(COMMODITY_GROUPS)
    COMMODITY_GROUPS = [
        "oil" => ["oil"], "gas" => ["gas"], "petro" => ["p_c"],
        "oth_extract" => ["coa", "oxt", "frs", "fsh"],
        "agrfood" => ["pdr", "wht", "gro", "v_f", "osd", "c_b", "pfb", "ocr", "ctl", "oap", "rmk", "wol", "cmt", "omt", "vol", "mil", "pcr", "sgr", "ofd", "b_t"],
        "svces" => ["ely", "gdt", "wtr", "cns", "trd", "afs", "otp", "wtp", "atp", "whs", "cmn", "ofi", "ins", "rsa", "obs", "ros", "osg", "edu", "hht", "dwe"],
    ]
end
comMap = NamedArray(fill("manuf", length(com_codes)), (com_codes,))
for (label, codes) in COMMODITY_GROUPS
    assign_map!(comMap, codes, label)
end
endMap = NamedArray(fill("natres", length(end_codes)), (end_codes,))
assign_map!(endMap, ["land"], "land")
assign_map!(endMap, ["capital"], "capital")
if GTAP10
    assign_map!(endMap, ["sklab"], "skilled labor")
    assign_map!(endMap, ["unsklab"], "unskilled labor")
elseif @isdefined(KEEP_OCCUPATIONS) && KEEP_OCCUPATIONS
    # A script that needs GTAP's five occupations (the AI-task checks) keeps them.
    for e in ["tech_aspros", "off_mgr_pros", "clerks", "service_shop", "ag_othlowsk"]
        assign_map!(endMap, [e], e)
    end
else
    assign_map!(endMap, ["tech_aspros", "off_mgr_pros"], "skilled labor")
    assign_map!(endMap, ["clerks", "service_shop", "ag_othlowsk"], "unskilled labor")
end

# The SSP index tables use GTAP 11 country codes. A GTAP 11 code that GTAP 10
# folds into a composite region counts towards that region.
const GTAP11_IN_GTAP10 = Dict("afg" => "xsa", "hti" => "xcb", "srb" => "xer", "uzb" => "xsu",
    "irq" => "xws", "lbn" => "xws", "pse" => "xws", "syr" => "xws", "dza" => "xnf",
    "mli" => "xwf", "ner" => "xwf", "caf" => "xcf", "tcd" => "xcf", "cog" => "xcf", "gnq" => "xcf",
    "gab" => "xcf", "cod" => "xac", "com" => "xec", "sdn" => "xec", "swz" => "xsc")
"""The model region that an SSP table's (GTAP 11) country code belongs to."""
ssp_region(code) = regMap[haskey(regMap.dicts[1], code) ? code : GTAP11_IN_GTAP10[code]]

(; hData, hParameters, hSets) = aggregate_data(; hData=hData0, hParameters=hPar0, hSets=hSets0, comMap=comMap, regMap=regMap, endMap=endMap)
# GTAP 10's RDLT comes through aggregation as a scalar or one-element array;
# the model wants a zero-dimensional array.
if GTAP10
    rd = hParameters["rdlt"]
    rd isa Number ? (hParameters["rdlt"] = fill(Float64(rd))) :
        length(vec(Array(rd))) == 1 && (hParameters["rdlt"] = fill(Float64(only(vec(Array(rd))))))
end
valid = hData["vxsb"] .> 1e-4
for k in ["vcif", "vmsb", "vfob", "vxsb"]; hData[k][.!valid] .= 0; end
for m in hSets["marg"], c in hSets["comm"], s in hSets["reg"], d in hSets["reg"]
    valid[c, s, d] || (hData["vtwr"][m, c, s, d] = 0)
end

# Calibration tests on the aggregated data, each balance-neutral (activity
# costs, sales and regional income unchanged):
# CAL_TRIM_LAND=<acts> moves land outside the listed activities into capital;
# CAL_TRIM_WEDGE=1 sets purchase-tax powers outside [0.2, 5] on intermediate
# cells below USD 1 m (CAL_TRIM_WEDGE_MAX) to 1, moving the tax into the activity's capital payment
# (skipped where that capital would turn negative).
if haskey(ENV, "CAL_TRIM_LAND") let
    keep = split(ENV["CAL_TRIM_LAND"], ","); n = 0
    for a in string.(hSets["acts"]), r in string.(hSets["reg"])
        a in keep && continue
        for k in ("evfb", "evfp", "evos")
            v = hData[k]["land", a, r]; v > 0 || continue
            hData[k]["capital", a, r] += v; hData[k]["land", a, r] = 0; k == "evfb" && (n += 1)
        end
    end
    note("CAL_TRIM_LAND: ", n, " land cells moved to capital")
end end
if get(ENV, "CAL_TRIM_WEDGE", "0") == "1" let
    n = 0
    for (b, p) in (("vdfb", "vdfp"), ("vmfb", "vmfp")), c in string.(hSets["comm"]), a in string.(hSets["acts"]), r in string.(hSets["reg"])
        vb, vp = hData[b][c, a, r], hData[p][c, a, r]
        (vb > 0 && vb < parse(Float64, get(ENV, "CAL_TRIM_WEDGE_MAX", "1")) && !(0.2 <= vp / vb <= 5)) || continue
        d = vp - vb
        hData["evfp"]["capital", a, r] + d > 0 || continue
        for k in ("evfb", "evfp", "evos"); hData[k]["capital", a, r] += d; end
        hData[p][c, a, r] = vb; n += 1
    end
    note("CAL_TRIM_WEDGE: ", n, " cells set to power 1")
end end

# A script can define DATA_HOOK!(hData, hParameters, hSets) before including
# this file to change the aggregated data before calibration (the rare-earth
# block's in-memory split, GTAP-modules/rare_earths_data.jl). It returns the
# three, which may be new dictionaries. A no-op when not defined.
if @isdefined(DATA_HOOK!)
    (hData, hParameters, hSets) = DATA_HOOK!(hData, hParameters, hSets)
end

# The OCGE data base has one-sided Armington agents (domestic or imported
# purchases only), which the levels model cannot take (log of 0): give them a
# tiny swapped amount on the aggregated copy. A no-op where every agent buys
# both sides, as on GTAP 10A.
if @isdefined(armington_swap!)
    n_swap, v_swap = armington_swap!(hData)
    note("armington_swap!: ", n_swap, " cells, ", v_swap, " moved")
end

if haskey(ENV, "DATA_DUMP")   # local diagnostic: the model data as calibration sees it
    using Serialization; serialize(ENV["DATA_DUMP"], (hData, hParameters, hSets)); note("DATA_DUMP written: ", ENV["DATA_DUMP"]); exit(0)
end
note("Calibrating...")

mc = generate_initial_model(; hSets, hData, hParameters)
# Small trade and margin flows shrink along a long baseline. With the default
# 1e-8 floor on quantities (data are in $ million) a flow such as a $0.002
# margin flow reaches the floor by 2030 on the SSP2 path and the solve becomes
# infeasible. Lower the floor on quantities to 1e-14; prices keep theirs.
for k in collect(keys(mc.lower))
    startswith(k, "q") && mc.lower[k] == 1e-8 && (mc.lower[k] = 1e-14)
end
note("model sets: ", [k => mc.sets[k] for k in ("endw","endwc","endws","endwm","endwf")])
set_attribute(mc.model, "print_level", 0)
start = deepcopy(mc.data)
(; fixed_calibration, data_calibration) = generate_calibration_inputs(mc, start)
fixed_default = deepcopy(mc.fixed)
mc.data = data_calibration; mc.fixed = fixed_calibration
# CAL_DIAG=1 prints the starting gaps by equation block and Ipopt's iteration log.
if get(ENV, "CAL_DIAG", "0") == "1"
    initialize_model!(mc)
    point = Dict(v => (is_fixed(v) ? fix_value(v) : start_value(v)) for v in all_variables(mc.model))
    gaps = Dict{String,Tuple{Float64,Int,String}}()
    for (c, g) in primal_feasibility_report(mc.model, point; atol=1e-9)
        n = name(c); blk = isempty(n) ? "(unnamed)" : first(split(n, '['))
        worst, k, at = get(gaps, blk, (0.0, 0, ""))
        gaps[blk] = (max(worst, g), k + 1, g > worst ? n : at)
    end
    below = [(name(v), start_value(v), lower_bound(v)) for v in all_variables(mc.model) if !is_fixed(v) && has_lower_bound(v) && start_value(v) !== nothing && start_value(v) < lower_bound(v)]
    note("start values below their lower bound: ", length(below))
    for (n, s0, lb) in first(sort(below, by = x -> x[2]), 25); note("  ", n, " start ", s0, " lower ", lb); end
    note("starting gaps, block: worst, count, worst cell")
    for (b, (w, k, at)) in sort(collect(gaps), by=x -> -x[2][1])
        note("  ", b, ": ", round(w, sigdigits=3), ", ", k, ", ", at)
    end
    set_attribute(mc.model, "print_level", 5)
end
zero_hessian!(mc.model)
_t_cal = time()
run_model!(mc; max_iter=parse(Int, get(ENV, "CAL_MAX_ITER", "500")))
note("calibration: ", termination_status(mc.model), ", ", barrier_iterations(mc.model), " iterations, ",
    round(time() - _t_cal, digits=1), " s; ", length(mc.sets["reg"]), " regions x ", length(mc.sets["comm"]), " commodities")
cal = deepcopy(mc.data)
rebuild_model!(mc); set_attribute(mc.model, "print_level", 0)
mc.fixed = deepcopy(fixed_default); mc.data = deepcopy(cal)

