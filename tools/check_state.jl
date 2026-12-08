# Residual check of a saved run (a run can report success while a saved state misses the
# model's own equations, e.g. the AI task equations). Re-evaluates,
# from the saved state of every run (baseline and policies) and every saved year:
#   T0  qes = at_ql                                   (occupation's market supplies human hours)
#   T1  at_ql AL = qfe (1 − Γ) (pfe AL / w)^σ          (human hours in the task bundle)
#   T2  at_qk = qfe Γ pfe / pk                         (AI tasks; σ = 1, where task selection's S cancels)
#   M1  qds = Σa qfd + qpd + qgd + qid                 (home sales, every good)
#   M2  qms = Σa qfm + qpm + qgm + qim                 (imports, every good)
#   M3  qc  = qds + Σs qxs (+ qst for margin goods)    (supply of every good)
# with w = peb tfe, Γ = at_gamma, AL = at_al, on cells where AI is used (at_gamma > 0).
# Relative residual |lhs − rhs| / max(|lhs|, |rhs|, floor); floor 1e-3 (USD m or units) so
# empty cells pass. Pass: every residual ≤ TOL (default 1e-6; CHECK_TOL overrides).
#   julia --project=. tools/check_state.jl RUNS.jls [OUT.csv]
# Exit 1 on a failure. OUT.csv gets the worst residual per check, run and year.
using Serialization, NamedArrays
include(joinpath(pwd(), "GTAP-modules", "GTAPModules.jl"))
const TOL = parse(Float64, get(ENV, "CHECK_TOL", "1e-6"))
const FLOOR = 1e-3
f(x) = (v = Float64(x); isfinite(v) ? v : NaN)
z(x) = (v = f(x); isfinite(v) ? v : 0.0)   # a cell the model deleted (saved as NaN) is not in its sums: 0
# a non-finite side is a failure (a NaN must not pass silently)
rel(a, b) = (isfinite(a) && isfinite(b)) ? abs(a - b) / max(abs(a), abs(b), FLOOR) : Inf
path = ARGS[1]; out = length(ARGS) > 1 ? ARGS[2] : ""
s = deserialize(path)
runs = Pair{String,Dict}[]
haskey(s, :baseline) && push!(runs, "baseline" => s[:baseline].states)
for k in sort(collect(keys(s)))
    s[k] isa NamedTuple && hasproperty(s[k], :policy) && push!(runs, string(k) => s[k].policy)
    # a static runs file (SPEC=static): each scenario's one solve
    s[k] isa NamedTuple && hasproperty(s[k], :static) && push!(runs, string(k) => Dict(s[k].year => s[k].static))
end
# the AI task elasticity the run used (from its fingerprint). T1 holds for any σ; T2 in
# the form below needs σ = 1 (with task selection S^(1−σ) cancels only then), else it is skipped.
const SIGMA = let fp = get(s, :fingerprint, nothing)
    t = fp === nothing ? nothing : (hasproperty(fp, :tasks) ? fp.tasks : nothing)
    t !== nothing && hasproperty(t, :sigma) ? Float64(t.sigma) : (println("note: no AI sigma in the fingerprint; assuming 1"); 1.0)
end
const SEL = get(get(s, :adoption, (;)), :selection, false) == true
rows = String[]; worst = 0.0; failed = false
for (name, states) in runs, y in sort(collect(keys(states)))
    d = states[y]
    d isa AbstractDict || continue
    haskey(d, "qds") || continue
    comm = string.(names(d["qds"])[1]); regs = string.(names(d["qds"])[2]); acts = string.(names(d["qfd"])[2])
    res = Dict{String,Tuple{Float64,String}}()
    note(k, r, where) = (r > get(res, k, (0.0, ""))[1]) && (res[k] = (r, where))
    for c in comm, r in regs
        g(k, idx...) = haskey(d, k) ? z(d[k][idx...]) : 0.0
        lhs(k, idx...) = haskey(d, k) ? f(d[k][idx...]) : 0.0   # a deleted left-hand cell: skip only if its sums are 0 too
        dd = sum(g("qfd", c, a, r) for a in acts) + g("qpd", c, r) + g("qgd", c, r) + g("qid", c, r)
        okc(x, y) = isfinite(x) || abs(y) < FLOOR   # NaN on the left with nothing on the right: an empty cell
        q = lhs("qds", c, r); okc(q, dd) && note("M1", isfinite(q) ? rel(q, dd) : 0.0, "$c,$r")
        okc(q, dd) || note("M1", Inf, "$c,$r (qds NaN)")
        mm = sum(g("qfm", c, a, r) for a in acts) + g("qpm", c, r) + g("qgm", c, r) + g("qim", c, r)
        q = lhs("qms", c, r); okc(q, mm) && note("M2", isfinite(q) ? rel(q, mm) : 0.0, "$c,$r")
        okc(q, mm) || note("M2", Inf, "$c,$r (qms NaN)")
        if haskey(d, "qc")
            sup = g("qds", c, r) + sum(g("qxs", c, r, t) for t in regs)
            haskey(d, "qst") && c in string.(names(d["qst"])[1]) && (sup += g("qst", c, r))
            q = lhs("qc", c, r); okc(q, sup) && note("M3", isfinite(q) ? rel(q, sup) : 0.0, "$c,$r")
            okc(q, sup) || note("M3", Inf, "$c,$r (qc NaN)")
        end
    end
    if haskey(d, "at_qk")
        L = string.(names(d["at_qk"])[1]); A = string.(names(d["at_qk"])[2])
        for o in L, a in A, r in regs
            Γ = f(d["at_gamma"][o, a, r]); (isfinite(Γ) && Γ > 0) || continue
            AL, qfe, pfe = f(d["at_al"][o, a, r]), f(d["qfe"][o, a, r]), f(d["pfe"][o, a, r])
            w = f(d["peb"][o, a, r]) * f(d["tfe"][o, a, r]); pk = f(d["at_pk"][o, a, r])
            ql, qk = f(d["at_ql"][o, a, r]), f(d["at_qk"][o, a, r])
            note("T0", rel(f(d["qes"][o, a, r]), ql), "$o,$a,$r")
            note("T1", rel(ql * AL, qfe * (1 - Γ) * (pfe * AL / w)^SIGMA), "$o,$a,$r")
            (SIGMA == 1.0 || !SEL) && note("T2", rel(qk, qfe * Γ * (pfe / pk)^SIGMA), "$o,$a,$r")
        end
    end
    for (k, (r, where)) in sort(collect(res))
        push!(rows, "$name,$y,$k,$r,$where")
        global worst = max(worst, r)
        if r > TOL
            global failed = true
            println("FAIL $name $y $k: relative residual $(round(r, sigdigits=3)) at $where")
        end
    end
end
isempty(out) || open(out, "w") do io
    println(io, "run,year,check,worst_rel_residual,where"); foreach(l -> println(io, l), rows)
end
isempty(rows) && (println("CHECK_STATE FAILED: nothing checked in $(basename(path)) (no runs or states recognised)"); exit(1))
println(failed ? "CHECK_STATE FAILED" : "CHECK_STATE OK", ": worst relative residual $(round(worst, sigdigits=3)) (tol $TOL) over $(length(rows)) checks in $(basename(path))")
exit(failed ? 1 : 0)
