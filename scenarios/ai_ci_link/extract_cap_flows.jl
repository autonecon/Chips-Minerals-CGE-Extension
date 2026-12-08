# Trade in the critical goods in one scenario of a run_link.jl runs file, every year:
#   julia --project=. scenarios/ai_ci_link/extract_cap_flows.jl RUNS.jls SCENARIO OUT.csv [SPLIT.csv]
# SPLIT.csv: the split layer the runs used; its digest heads the file and
# run_link.jl checks it (required with CHIP_SPLIT set). Set REE_DEP and CHIP_CATCHUP in the
# environment as for the reference run: they go into the tag on the first line (ref_tag.jl),
# which run_link.jl checks.
# Rows: year,good,src,dst,qxs (routes with no trade in the data are left out). With SCENARIO=central of an AI-alone run this is the
# file LINK_CAP_REF takes: the flows a restriction on top of the AI rollout is measured
# against (run_link.jl). The AI-alone run (a run_link.jl run with the AI rollout and no caps) must
# share the restricted run's settings. The toolsref.csv files in inputs/scenarios/references/ are
# extracts of this kind.
# Also: trade inside a region (src = dst; buyers' imports include it), the
# buyers' imports ("qfm:<activity>"), tools received and their unit price ("tol,recv",
# "tol,precv") and chip output ("qo"), for CHIP_TOOLS_REF.
using Serialization, NamedArrays, SHA
include(joinpath(@__DIR__, "..", "..", "GTAP-modules", "GTAPModules.jl"))
include(joinpath(@__DIR__, "ref_tag.jl"))
path, scen, out = ARGS[1:3]
split_file = length(ARGS) >= 4 ? ARGS[4] : ""
s = deserialize(path)
# SCENARIO=baseline: the run's own baseline path (the pair of a no_ai run, e.g. for REE_ALLOC_REF)
haskey(s, Symbol(scen)) || error("no scenario $scen in $path: $(join(sort(string.(collect(keys(s)))), ", "))")
P = scen == "baseline" ? s[:baseline].states : s[Symbol(scen)].policy
goods = ("ree", "mag", "ica", "icl", "icm", "ga", "ge", "sb", "tol", "yt", "w")   # yt, w: CHIP_YW split files only
open(out, "w") do io
    isempty(split_file) || println(io, link_ref_tag(split_file; extract=true, alloc=true))
    println(io, "year,good,src,dst,qxs")
    for y in sort(collect(keys(P)))
        q = P[y]["qxs"]; comm = string.(names(q)[1]); regs = string.(names(q)[2])
        for g in goods, a in regs, b in regs
            g in comm || continue
            v = Float64(q[g, a, b])
            isfinite(v) || (a == b ? (v = 0.0) : continue)   # no trade on this route in the data (inside a region: a 0 row)
            println(io, join((y, g, a, b, v), ","))
        end
        # the buyers' imports of each good (qfm by activity, rows "qfm:<activity>"), for
        # buyer-specific caps (LINK_CAPS sixth field): the AI path's values
        if haskey(P[y], "qfm")
            qf = P[y]["qfm"]; acts = string.(names(qf)[2])
            for g in goods, a in acts, b in regs
                g in string.(names(qf)[1]) || continue
                v = Float64(qf[g, a, b]); (isfinite(v) && v > 0) || continue
                println(io, join((y, g, "qfm:" * a, b, v), ","))
            end
        end
        # the chip types' use of each critical good (qfa, rows "qfa:<activity>"), for REE_ALLOC_REF
        # (REE_ALLOC=prorata): the reference use a short good is shared against
        if haskey(P[y], "qfa")
            qa = P[y]["qfa"]; cm = string.(names(qa)[1]); as = string.(names(qa)[2])
            for g in goods, a in ("ica", "icl", "icm", "icmb"), b in string.(names(qa)[3])
                (g in cm && a in as) || continue
                v = Float64(qa[g, a, b]); (isfinite(v) && v > 0) || continue
                println(io, join((y, g, "qfa:" * a, b, v), ","))
            end
        end
        # tools received by region (qds + qms of tol) and their unit price, for CHIP_TOOLS_REF:
        # rows "recv", "precv"
        if haskey(P[y], "qds") && "tol" in string.(names(P[y]["qds"])[1])
            for b in string.(names(P[y]["qds"])[2])
                qd, qm = Float64(P[y]["qds"]["tol", b]), Float64(P[y]["qms"]["tol", b])
                v = qd + qm; isfinite(v) || continue
                println(io, join((y, "tol", "recv", b, v), ","))
                v > 0 && println(io, join((y, "tol", "precv", b, (Float64(P[y]["pds"]["tol", b]) * qd + Float64(P[y]["pms"]["tol", b]) * qm) / v), ","))
            end
        end
        # chip output by region (qca, as RareEarthNest's pace ceiling), for CHIP_TOOLS_REF: rows "qo"
        if haskey(P[y], "qca")
            qc = P[y]["qca"]
            for g in ("ica", "icl", "icm"), b in string.(names(qc)[3])
                g in string.(names(qc)[1]) || continue
                v = Float64(qc[g, g, b]); isfinite(v) || continue
                println(io, join((y, g, "qo", b, v), ","))
            end
        end
    end
end
println("wrote ", out)
