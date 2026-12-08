# The first line of a file built from a reference run (capref, tools reference, pace base):
# names what the reference's baseline depends on beyond the code, so a run cannot read a file
# built on another: the split layer's digest, plus REE_DEP and the CHIP_CATCHUP
# file when set (from the environment: set them as for the reference run when extracting).
#   "# split <sha256[1:16]>[ dep=<REE_DEP>][ catch=<sha256(file)[1:8]>]"
# With none of the settings below set the line is just "# split <digest>".
using SHA
# extract=true (the extractors): a reference run with a tools cut (CHIP_TOOLS_CUT set) adds
# " tcut", which no run accepts: references are taken from runs without the tools shock
# (a pair that already holds the controls counts them twice).
function link_ref_tag(split_file::AbstractString; extract::Bool=false, path::Bool=true, alloc::Bool=false)
    t = "# split " * bytes2hex(SHA.sha256(read(split_file)))[1:16]
    dep = strip(get(ENV, "REE_DEP", ""))
    isempty(dep) || (t *= " dep=" * dep)
    isempty(get(ENV, "CHIP_CATCHUP", "")) || (t *= " catch=" * bytes2hex(SHA.sha256(read(ENV["CHIP_CATCHUP"])))[1:8])
    # CHIP_ICMB=1: China's memory in two activities changes the baseline, so files from runs without
    # it (pace base, tools reference, capref) do not fit runs with it, and the reverse
    get(ENV, "CHIP_ICMB", "0") == "1" && (t *= " icmb=" * get(ENV, "CHIP_ICMB_SIGMA", "10"))
    # REE_ALLOC: the rule sharing a short mineral between chip types; the REE_ALLOC_REF file
    # (alloc=true: written by extract_cap_flows.jl, read by run_link.jl) is refused under another rule (" alloc=prorata";
    # market adds nothing). Other reference files (pace base, capref, tools reference) come from runs with no mineral
    # cut, which the rule does not touch, so they carry no alloc and serve either rule (with the tag on every file, a prorata
    # row would refuse the pace base).
    al = get(ENV, "REE_ALLOC", "market"); (alloc && al != "market") && (t *= " alloc=" * al)
    # CHIP_PACE_PATH: the capacity path changes the AI path, so files from runs with another path (or the
    # flat pace) do not fit. path=false for the pace base itself, which is built from the ceiling-free reference run.
    path && !isempty(get(ENV, "CHIP_PACE_PATH", "")) && (t *= " ppath=" * bytes2hex(SHA.sha256(read(ENV["CHIP_PACE_PATH"])))[1:8])
    # the elasticity set: CHIP_HOME_SIGMA, REE_SIGM_GOODS and REE_EPS_GOODS change the
    # baseline, so a file from a run on another set does not fit (" sig=<sha256 of the three values>[1:8]" when any is set)
    sg = join([get(ENV, k, "") for k in ("CHIP_HOME_SIGMA", "REE_SIGM_GOODS", "REE_EPS_GOODS")], "|")
    sg == "||" || (t *= " sig=" * bytes2hex(SHA.sha256(sg))[1:8])
    # REE_EPS_SHAPE=geometric: the ε path changes the baseline as REE_EPS_GOODS does
    (haskey(ENV, "REE_EPS_SHAPE") && ENV["REE_EPS_SHAPE"] != "linear") && (t *= " epsshape=" * ENV["REE_EPS_SHAPE"])
    # REE_SUPPLY_ETA: the makers' supply elasticities are calibrated into the base
    isempty(get(ENV, "REE_SUPPLY_ETA", "")) || (t *= " seta=" * bytes2hex(SHA.sha256(ENV["REE_SUPPLY_ETA"]))[1:8])
    # REE_DEP_SIGMA_OUT: calibrated into the base as well
    get(ENV, "REE_DEP_SIGMA_OUT", "1") in ("1", "1.0") || (t *= " sigout=" * ENV["REE_DEP_SIGMA_OUT"])
    # AUG_ENDOGENOUS / AK_PATH: both change the AI path of every AI-on run, so
    # a file from a run without them (pace base, capref, tools reference) does not fit a run with them, and the reverse
    get(ENV, "AUG_ENDOGENOUS", "0") == "1" && (t *= " aug=1")
    isempty(get(ENV, "AK_PATH", "")) || (t *= " akp=" * ENV["AK_PATH"])
    # AI_HW_FINANCE=saving: AI hardware paid from saving changes every AI-on path
    get(ENV, "AI_HW_FINANCE", "income") == "saving" && (t *= " hwfin=saving")
    # AI settings: electricity share, AI vs people σ, chip share
    # of AI hardware and θ change every AI-on path, so a file from a run on other values does not fit. Added only when
    # one differs from the reference values here (ELY_SHARE 0.04, AI_SIGMA 1, AI_CHIP_SHARE 0.576, AI_THETA 10), so files
    # built on these values carry the short tag. Set them as for the reference run when extracting.
    # g(key, value): the setting from the environment, else the tag's reference value for that key. The reference
    # values are what the short tag stands for, not the model's defaults (ELY_SHARE has none; the code_default
    # column of the PARAM_FROZEN file records the defaults). They are read here to decide whether the tag gets " ai=".
    let g = (k, d) -> haskey(ENV, k) ? ENV[k] : d
        el = g("ELY_SHARE", "0.04"); sg = g("AI_SIGMA", "1.0"); cs = g("AI_CHIP_SHARE", "0.576"); th = g("AI_THETA", "10")
        f(x) = (v = tryparse(Float64, x); v === nothing ? x : string(v))
        (f(el), f(sg), f(cs), f(th)) == ("0.04", "1.0", "0.576", "10.0") || (t *= " ai=el$(f(el)),s$(f(sg)),cs$(f(cs)),th$(f(th))")
    end
    extract && !isempty(get(ENV, "CHIP_TOOLS_CUT", "")) && (t *= " tcut")
    t
end
