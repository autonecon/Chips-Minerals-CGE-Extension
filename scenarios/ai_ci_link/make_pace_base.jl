# The capacity installed in 2025 that the ceiling of 2026 grows from (run_link.jl
# CHIP_PACE_BASE=OUT.csv, RareEarthNest pace_base). The no-AI baseline's
# 2025 chip output leaves out the fabs that made the AI chips of 2023-25 (the inherited
# stock, AI_CHIP_INHERIT): with the ceiling from 2026 on the baseline alone, the AI path's
# first-year demand would meet capacity that never made an AI chip. AI's chip buying grew
# at g0 a year into 2026 (the inherited stock), so the AI-driven output of 2025 is the
# 2026 one over 1 + g0:
#     level(2025, g, r) = q_ref(2025) + max((q_ref(2026) − q_base(2026)) − (q_ref(2025) − q_base(2025)), 0) / (1 + g0)
# (q_ref(2025) = q_base(2025) unless the reference run changes 2023-25 itself, as CHIP_CATCHUP
# does: that change is then in the base in full, and only the AI-driven rest is scaled back)
# q_ref from a reference AI run whose 2026 is not under the ceiling (CHIP_PACE_START unset,
# same split, AI and chip settings), q_base the no-AI baseline of the same file; output at
# base prices (qca). A region whose AI-driven 2026 output is negative keeps q_base(2025).
# g0 is one rate for every good and region: the fourth argument, default 0.7. The default is
# not read from AI_CHIP_INHERIT; a build for the runs passes its own value.
#   julia --project=. scenarios/ai_ci_link/make_pace_base.jl REF_RUNS.jls OUT.csv SPLIT.csv [g0=0.7] [year=2026]
# REF_RUNS.jls: the runs file scenarios/ai_ci_link/run_link.jl writes for the ceiling-free reference
# run (its :central policy path and its :baseline, the no-AI baseline). The pace_base.csv files in
# inputs/scenarios/references/ were built from runs files made this way.
# SPLIT.csv: the split layer the reference run used (its digest heads the file; run_link
# refuses a base built on another layer).
include(joinpath(@__DIR__, "..", "..", "GTAP-modules", "GTAPModules.jl"))
include(joinpath(@__DIR__, "ref_tag.jl"))
using Serialization, SHA
path, out, split_file = ARGS[1:3]
g0 = length(ARGS) >= 4 ? parse(Float64, ARGS[4]) : 0.7
y = length(ARGS) >= 5 ? parse(Int, ARGS[5]) : 2026
S = deserialize(path)
P = S[:central].policy; B = S[:baseline].states
(haskey(P, y) && haskey(P, y - 1) && haskey(B, y) && haskey(B, y - 1)) || error("the reference file needs the policy year $y and baseline years $(y-1), $y")
# the reference run's year y must be free of the ceiling (CHIP_PACE_START unset or later)
if haskey(P[y], "re_ocap")
    for g in ("ica", "icl", "icm"), r in string.(names(P[y]["qca"], 3))
        g in names(P[y]["re_ocap"], 1) || continue
        c, q = Float64(P[y]["re_ocap"][g, r]), Float64(P[y]["qca"][g, g, r])
        (isfinite(c) && isfinite(q) && q > 0) || continue
        c < 10 * q && error("the reference run's $y ceiling for $g in $r is within reach ($c vs output $q): build the base from a run with $y free")
    end
end
goods = [g for g in ("ica", "icl", "icm") if g in names(P[y]["qca"], 1)]
regs = string.(names(P[y]["qca"], 3))
n = 0
open(out, "w") do io
    println(io, link_ref_tag(split_file; extract=true))   # set REE_DEP / CHIP_CATCHUP as for the reference run
    println(io, "year,good,region,level")
    for g in goods, r in regs
        qb0, qb1, qr0, qr = (Float64(d["qca"][g, g, r]) for d in (B[y-1], B[y], P[y-1], P[y]))
        all(isfinite, (qb0, qb1, qr0, qr)) && qb0 > 0 || continue
        lev = qr0 + max((qr - qb1) - (qr0 - qb0), 0.0) / (1 + g0)
        println(io, join((y - 1, g, r, lev), ","))
        global n += 1
    end
end
for g in goods
    W(f) = sum(f(r) for r in regs if isfinite(Float64(B[y-1]["qca"][g, g, r])); init=0.0)
    b0 = W(r -> Float64(B[y-1]["qca"][g, g, r])); b1 = W(r -> Float64(B[y]["qca"][g, g, r])); q1 = W(r -> Float64(P[y]["qca"][g, g, r]))
    println("$g world: base $(y-1) $(round(b0)), base $y $(round(b1)), reference $y $(round(q1)); installed $(y-1) $(round(b0 + max(q1 - b1, 0) / (1 + g0)))")
end
println("wrote ", out, " (", n, " rows)")
