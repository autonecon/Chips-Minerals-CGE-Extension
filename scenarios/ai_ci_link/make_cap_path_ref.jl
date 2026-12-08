# The paired run's output outside China of the minerals, for REE_CAP_PATH_REF (the output
# path's ceiling must be slack in the pair). From a runs file written by scenarios/ai_ci_link/run_link.jl:
# the policy states of RUNS (default central) where present, else the baseline's (years before
# the policy's first).
#   julia --project=. scenarios/ai_ci_link/make_cap_path_ref.jl RUNS.jls PAIR_ID OUT.csv [RUN [SPLIT.csv]]
# SPLIT.csv: the pair's split file; the first line is then its reference tag
# "# split <digest>[ dep= catch=]" (ref_tag.jl, with the pair's REE_DEP and CHIP_CATCHUP in the
# environment), which run_link.jl checks against the run's layer.
using Serialization, NamedArrays
include(joinpath(pwd(), "GTAP-modules", "GTAPModules.jl"))
include(joinpath(@__DIR__, "ref_tag.jl"))
path, pair, out = ARGS[1:3]; run = Symbol(length(ARGS) >= 4 ? ARGS[4] : "central")
split_file = length(ARGS) >= 5 ? ARGS[5] : ""
s = deserialize(path); B = s[:baseline].states; P = s[run].policy
n = 0
open(out, "w") do io
    isempty(split_file) || println(io, link_ref_tag(split_file))
    println(io, "# pair $pair (", basename(path), ", run $run): output qca of each good by region outside China")
    println(io, "year,good,region,qca")
    for y in 2023:2040
        d = haskey(P, y) ? P[y] : haskey(B, y) ? B[y] : continue
        for g in ("ree", "mag", "ga", "ge", "sb", "yt", "w"), r in names(d["qca"])[3]
            g in string.(names(d["qca"])[1]) || continue          # yt, w: CHIP_YW runs only
            r == "chn" && continue
            v = Float64(d["qca"][g, g, r]); (isfinite(v) && v > 0) || continue
            println(io, join((y, g, r, v), ",")); global n += 1
        end
    end
end
println("wrote ", out, " (", n, " rows)")
