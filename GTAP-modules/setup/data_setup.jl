# Data setup with GTAP-E: reads the base data, aggregates it to the regions and sectors
# of the calling script (REGION_GROUPS and COMMODITY_GROUPS; the runs set both from their
# map, scenarios/ai_ci_link/model_map_link.csv), calibrates the model
# (GTAP-RD-revised/setup/model_setup.jl) and builds the GTAP-E module. Leaves `mc` in the
# standard closure with `cal` the calibrated solution. The groups below are defaults for
# a script that sets none: Gulf, China, US, EU and rest of world; ten sectors with the
# energy commodities separate.
using HeaderArrayFile, NamedArrays
# The base data are read from the folder GTAP_BENCHMARK points to (the OCGE Data Base,
# see README). Without it the folder Data/GTAP10 is tried: a licensed GTAP Data Base
# that the user provides, not included.
const _BENCH = get(ENV, "GTAP_BENCHMARK", joinpath(@__DIR__, "..", "..", "Data", "GTAP10"))
const PROJECT_DB = "pet" in string.(collect(NamedArray(HeaderArrayFile.File(joinpath(_BENCH, "gsdfset.har"))["comm"])))
# A script can set its own REGION_GROUPS before including this file.
@isdefined(REGION_GROUPS) || (REGION_GROUPS = [
    "gulf" => ["bhr", "irn", "irq", "kwt", "omn", "qat", "sau", "are"],
    "chn" => ["chn"], "usa" => ["usa"],
    "eu" => ["aut", "bel", "bgr", "hrv", "cyp", "cze", "dnk", "est", "fin", "fra", "deu", "grc", "hun", "irl", "ita", "lva", "ltu", "lux", "mlt", "nld", "pol", "prt", "rou", "svk", "svn", "esp", "swe"],
])
# The model's data base (the OCGE data base, 51 sectors, read from GTAP_BENCHMARK) has its own
# sector codes; the groups below give the same ten sectors on it.
# A script can set its own COMMODITY_GROUPS (keep coal, oil, gas, petro, ely and agri for GTAP-E).
@isdefined(COMMODITY_GROUPS) || (COMMODITY_GROUPS = PROJECT_DB ? [
    "coal" => ["coa"], "oil" => ["oil"], "gas" => ["gas"], "petro" => ["pet"], "ely" => ["ely"],
    "agri" => ["crp", "for", "fsh"],
    "eint" => ["chm", "pha", "rpl", "nmm", "stl", "nfm", "pap", "ore", "min", "msp"],
    "svces" => ["wat", "con", "trd", "rdt", "sea", "air", "whs", "pst", "hos", "pub", "tel", "its", "fin", "rle", "pro", "adm", "gov", "edu", "hea", "art", "ots", "hhe"],
] : [
    "coal" => ["coa"], "oil" => ["oil"], "gas" => ["gas", "gdt"], "petro" => ["p_c"], "ely" => ["ely"],
    "agri" => ["pdr", "wht", "gro", "v_f", "osd", "c_b", "pfb", "ocr", "ctl", "oap", "rmk", "wol", "frs", "fsh"],
    "eint" => ["chm", "bph", "rpp", "nmm", "i_s", "nfm", "ppp", "oxt"],
    "svces" => ["wtr", "cns", "trd", "afs", "otp", "wtp", "atp", "whs", "cmn", "ofi", "ins", "rsa", "obs", "ros", "osg", "edu", "hht", "dwe"],
])
PROJECT_DB && include(joinpath(@__DIR__, "prepare_for_solve.jl"))
include(joinpath(@__DIR__, "..", "..", "GTAP-RD-revised", "setup", "model_setup.jl"))
include(joinpath(@__DIR__, "..", "GTAPModules.jl"))
using Serialization

maxgap(a, b, keys) = maximum(maximum(abs, filter(isfinite, Array(Float64.(a[k]) ./ Float64.(b[k]) .- 1)); init=0.0) for k in keys)
const CORE = ("qo", "qfa", "qxs", "pe", "qe", "y", "ppriv", "qinv")
pct(a, b) = round(100 * (a / b - 1), digits=2)
regs = string.(collect(mc.sets["reg"]))
note("commodities: ", join(string.(collect(mc.sets["comm"])), ", "))

# GTAPE_ACT_ALIAS (child activity => parent; set by a wrapper that splits activities in
# memory, scenarios/ai_ci_link/run_link.jl): a child takes its parent's GTAP-E
# treatment (fixed energy, no capital-energy substitution), e.g. petro_re as petro.
let fixed = ["coal", "oil", "gas", "petro"], noke = ["agri"]
    if @isdefined(GTAPE_ACT_ALIAS)
        fixed = [fixed; [c for (c, p) in GTAPE_ACT_ALIAS if p in fixed]]
        noke = [noke; [c for (c, p) in GTAPE_ACT_ALIAS if p in noke]]
    end
    global gtape = GtapE(coal=["coal"], noncoal=["oil", "gas", "petro"], electricity=["ely"], no_ke=noke, fixed_energy=fixed)
end
