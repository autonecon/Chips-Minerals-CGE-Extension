# Cap reference for "today's controls": the chip controls already in force are put
# into the starting path, and tightening and loosening are measured from there:
#   julia --project=. scenarios/ai_ci_link/make_capref_blend.jl AI_ALONE_RUNS.jls "SPEC" OUT.csv [SPLIT.csv]
# AI_ALONE_RUNS.jls: the runs file scenarios/ai_ci_link/run_link.jl writes for a run with the AI
# rollout and no caps (its :central policy path; its :baseline is the no-AI baseline). The reference
# capref_*.csv files in inputs/scenarios/references/ were built from runs files made this way.
# SPLIT.csv: the split layer the runs used; its digest heads the file and
# run_link.jl checks it (required with CHIP_SPLIT set). Set REE_DEP and CHIP_CATCHUP in the
# environment as for the runs (ref_tag.jl). Not a CHIP_TOOLS_REF file (no tools or output
# rows: that reference is the pair itself, extract_cap_flows.jl).
# SPEC = "good:k:c;good:k:c", e.g. "ica:0:0.7;icm:0:0.7". For each listed good the reference
# flow on every route is
#     (1 - k) x no-AI flow + (1 - c) x max(0, AI-path flow - no-AI flow)
# so c is the share of the AI-driven extra trade that is blocked (today's rules stop AI
# accelerators and their high-bandwidth memory, not the ordinary advanced chips that go
# into phones and PCs) and k the share of ordinary trade that is blocked as well (0 for
# today's rules; > 0 only in a tightening that reaches ordinary chips). Goods not listed
# keep the AI-path flow. Use with LINK_CAPS cuts of 0.001 on those goods (the cap is then
# this reference) and LINK_CAP_REF=OUT.csv. Same columns as extract_cap_flows.jl.
#
# BUYER mode (caps on AI's hardware host only, LINK_CAPS sixth field
# ":ict"): a 5th argument "buyer=SOURCES" (a dash list of regions or US_BLOC, CN_BLOC, ALL, as
# in LINK_CAPS; the caps' sources) changes only the qfm:<activity> rows of the blended goods:
#     qfm_ref = qfm_AI - (k x sh0 x qfm_noAI + c x max(0, sh x qfm_AI - sh0 x qfm_noAI))   (floored at 0)
# the same blend applied to each buyer's OWN purchases from the caps' sources: sh (sh0) = the
# destination's imports of g from SOURCES (other regions) over all its imports of g (inside
# the region included) on the AI path (no-AI baseline), the denominator RareEarthNest's
# _re_buyer_parts uses (GTAP sources imports by destination, not by buyer).
# The file holds the cut, so buyer caps on its goods take LINK_CAPS cuts of 0.001 (run_link
# refuses more). A plain extract (extract_cap_flows.jl) is not accepted for chip buyer caps:
# build it here with c = 0 and k = 0 (rows = the AI path's) instead. Without it the qfm rows are scaled by the destination's blended
# over AI-path TOTAL imports, which spreads the blocked AI trade over every buyer: almost all
# of the AI-driven trade is AI's own hardware purchases (ict), so an ict-only cap on those
# rows lets AI keep about twice the chips.
# The qxs rows are the same as without it. The first line gets " buyer=<sorted regions>:<goods>"
# and run_link.jl requires it for any buyer cap on a chip good (and the same sources).
using Serialization, NamedArrays, SHA
include(joinpath(@__DIR__, "..", "..", "GTAP-modules", "GTAPModules.jl"))
include(joinpath(@__DIR__, "ref_tag.jl"))
path, spec, out = ARGS[1:3]
split_file = length(ARGS) >= 4 ? ARGS[4] : ""
buyer_arg = length(ARGS) >= 5 ? ARGS[5] : ""
length(ARGS) <= 5 || error("too many arguments")
isempty(buyer_arg) || startswith(buyer_arg, "buyer=") || error("5th argument must be buyer=SOURCES, got $buyer_arg")
isempty(buyer_arg) || !isempty(split_file) || error("buyer mode needs the split file (4th argument)")
blend = Dict{String,Tuple{Float64,Float64}}()
for x in filter(!isempty, strip.(split(spec, ";")))
    q = strip.(split(x, ":")); length(q) == 3 || error("SPEC: $x is not good:k:c")
    k, c = parse(Float64, q[2]), parse(Float64, q[3])
    (0 <= k < 1 && 0 <= c <= 1) || error("SPEC: k in [0,1), c in [0,1] ($x)")
    blend[String(q[1])] = (k, c)
end
s = deserialize(path)
B = s[:baseline].states; P = s[:central].policy
# buyer mode: the caps' source regions (resolved as run_link.jl's LINK_CAPS does)
buyer_src = if isempty(buyer_arg)
    String[]
else
    rf = get(ENV, "REGIONS_CSV", "inputs/regions.csv")
    rows = [split(l, ",") for l in Iterators.drop(eachline(rf), 1)]
    allr = [String(f[1]) for f in rows]
    reg1(x) = x == "US_BLOC" ? [String(f[1]) for f in rows if f[2] == "us_bloc"] :
              x == "CN_BLOC" ? [String(f[1]) for f in rows if f[2] == "cn_bloc"] :
              x == "ALL" ? allr : (x in allr ? [String(x)] : error("buyer=: unknown region $x"))
    v = sort(unique(reduce(vcat, [reg1(String(y)) for y in split(buyer_arg[7:end], "-")])))
    isempty(v) && error("buyer=: no source regions")
    v
end
isempty(buyer_arg) || isempty(blend) && error("buyer mode needs at least one blended good in SPEC")
# buyer mode, years before the cut: rows before REE_START (required in buyer mode) keep the AI
# path's value, so a buyer cap cannot bind before the cut starts; the first line says " from=<REE_START>".
buyer_from = isempty(buyer_arg) ? 0 : parse(Int, haskey(ENV, "REE_START") ? ENV["REE_START"] : error("buyer mode needs REE_START (the runs' first year of the cut)"))
goods = ("ree", "mag", "ica", "icl", "icm", "ga", "ge", "sb", "tol", "yt", "w")   # yt, w: CHIP_YW split files only
n = 0
open(out, "w") do io
    isempty(split_file) || println(io, link_ref_tag(split_file; extract=true) *
        (isempty(buyer_src) ? "" : " from=$buyer_from buyer=" * join(buyer_src, "-") * ":" * join(sort(collect(keys(blend))), ",")))
    println(io, "year,good,src,dst,qxs")
    for y in sort(collect(keys(P)))
        q = P[y]["qxs"]; comm = string.(names(q)[1]); regs = string.(names(q)[2])
        q0 = haskey(B, y) ? B[y]["qxs"] : nothing
        # total imports of each blended good by destination, AI path and blended (for qfm rows)
        imp = Dict{Tuple{String,String},Vector{Float64}}()
        for g in goods, a in regs, b in regs
            g in comm || continue      # trade inside a region too
            v = Float64(q[g, a, b])
            isfinite(v) || (a == b ? (v = 0.0) : continue)   # inside a region: a 0 row
            vai = v
            if haskey(blend, g) && a != b      # trade inside a region is not blended
                q0 === nothing && error("no baseline year $y for $g")
                v0 = Float64(q0[g, a, b]); isfinite(v0) || error("baseline flow $g $a $b $y not finite")
                k, c = blend[g]
                v = (1 - k) * v0 + (1 - c) * max(0.0, v - v0)
                global n += 1
            end
            if haskey(blend, g)
                t = get!(imp, (g, b), [0.0, 0.0]); t[1] += vai; t[2] += v
            end
            println(io, join((y, g, a, b, v), ","))
        end
        # the buyers' imports of each good (qfm by activity, rows "qfm:<activity>"), for
        # buyer-specific caps (LINK_CAPS sixth field): the AI path's values, for a
        # blended good scaled by the destination's blended over AI-path imports
        if haskey(P[y], "qfm")
            qf = P[y]["qfm"]; acts = string.(names(qf)[2])
            qf0 = nothing
            if !isempty(buyer_src)
                (haskey(B, y) && haskey(B[y], "qfm")) || error("buyer mode: the baseline has no qfm in $y")
                qf0 = B[y]["qfm"]
            end
            for g in goods, a in acts, b in regs
                g in string.(names(qf)[1]) || continue
                v = Float64(qf[g, a, b]); (isfinite(v) && v > 0) || continue
                if haskey(blend, g) && !isempty(buyer_src)
                    # the blend on the buyer's own purchases, from the caps' sources (header)
                    v0 = Float64(qf0[g, a, b]); isfinite(v0) || (v0 = 0.0)   # no base imports: all AI-driven
                    v0 >= 0 || error("buyer mode: negative baseline qfm $g $a $b $y")
                    # the sources' share of the destination's imports, AI path (sh) and no-AI (sh0)
                    shr(x) = (all_ = sum((z for z in (Float64(x[g, sr, b]) for sr in regs) if isfinite(z)); init=0.0);
                              fs = sum((z for z in (Float64(x[g, sr, b]) for sr in buyer_src if sr != b) if isfinite(z)); init=0.0);
                              all_ > 0 ? fs / all_ : 0.0)
                    sh, sh0 = shr(q), shr(q0)
                    k, c = blend[g]
                    # the buyer's purchases from the sources: sh v (AI path), sh0 v0 (no AI)
                    y < buyer_from || (v = max(0.0, v - (k * sh0 * v0 + c * max(0.0, sh * v - sh0 * v0))))
                elseif haskey(blend, g)
                    t = get(imp, (g, b), [0.0, 0.0]); v *= t[1] > 0 ? t[2] / t[1] : 1.0
                end
                println(io, join((y, g, "qfm:" * a, b, v), ","))
            end
        end
    end
end
println("wrote ", out, " (", n, " blended rows)")
