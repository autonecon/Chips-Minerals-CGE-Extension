# China's own advanced chips under the controls:
# a floor on the output ceiling of a chip good in a region, for the RareEarthNest
# pace_floor (run_link.jl CHIP_PACE_FLOOR=OUT.csv), as a share of the region's own use
# of the good on the AI-alone path:
#   julia --project=. scenarios/ai_ci_link/make_pace_floor.jl AI_ALONE_RUNS.jls "good:region:y0:s0:y1:s1" OUT.csv [START]
# AI_ALONE_RUNS.jls: the runs file scenarios/ai_ci_link/run_link.jl writes for a run with the AI
# rollout and no caps (its :central policy path; its :baseline is the no-AI baseline). The reference
# pace floor files in inputs/scenarios/references/china_buildout/ were built from runs files made this way.
# START (default 2027): no floor rows before it.
# The share moves geometrically from s0 in y0 to s1 in y1 and is held at s1 after. Use =
# output − exports + imports (quantities at base prices). Central "ica:chn:2025:0.08:2035:0.66":
# Goldman Sachs (as reported by Gu, 2026, Caixin Global, and Kim, 2026, Financial News, both 25 Aug 2026) projects China's shortfall of
# sub-7nm wafers against its own demand to fall from 92% in 2025 to 34% in 2035 under
# today's controls (SMIC adding 30,000-50,000 advanced wafers a month each year 2026-31).
# In the model, that share of China's AI-path advanced-chip use may be made at home.
include(joinpath(@__DIR__, "..", "..", "GTAP-modules", "GTAPModules.jl"))
using Serialization
path, spec, out = ARGS[1:3]; ystart = length(ARGS) >= 4 ? parse(Int, ARGS[4]) : 2027
q = strip.(split(spec, ":")); length(q) == 6 || error("SPEC: good:region:y0:s0:y1:s1")
g, r = String(q[1]), String(q[2]); y0, y1 = parse(Int, q[3]), parse(Int, q[5]); s0, s1 = parse(Float64, q[4]), parse(Float64, q[6])
(y1 > y0 && 0 < s0 <= 1 && 0 < s1 <= 1) || error("SPEC: bad years or shares")
share(y) = y <= y0 ? s0 : y >= y1 ? s1 : s0 * (s1 / s0)^((y - y0) / (y1 - y0))
P = deserialize(path)[:central].policy
open(out, "w") do io
    println(io, "year,good,region,level")
    for y in sort(collect(keys(P)))
        y < ystart && continue
        d = P[y]; x = d["qxs"]; regs = string.(names(x)[2])
        o = Float64(d["qca"][g, g, r])
        ex = sum(Float64(x[g, r, b]) for b in regs if b != r && isfinite(x[g, r, b]); init=0.0)
        im = sum(Float64(x[g, a, r]) for a in regs if a != r && isfinite(x[g, a, r]); init=0.0)
        u = o - ex + im
        println(io, join((y, g, r, share(y) * u), ","))
        println("$y $g $r output $(round(o, digits=1)) use $(round(u, digits=1)) share $(round(share(y), digits=3)) floor $(round(share(y) * u, digits=1))")
    end
end
println("wrote ", out)
