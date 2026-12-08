# GTAP-RD for the Julia GTAP v7 levels model.
#
# This is the between-period layer. It does not replace the static model.
# Each period is a standard GTAP solve with the capital stock predetermined.
# After the solve, the next period's beginning capital is the capital left by
# this period's investment, which is the GTAP-RD accumulation identity.
#
# For a one-year step that identity is the static model's end-of-period stock:
#     ke = qinv + (1 - δ) * kb
# and next year's beginning stock is that ke. For a step of n years, investment
# grows at a constant rate g across the step, as in GTAP-RD and ENVISAGE:
#     kb' = kb * (1-δ)^n + qinv * ((1+g)^n - (1-δ)^n) / (g + δ)
# run_path! takes g from the investment solved at the end of the step and
# re-solves until the stock is consistent with it. With g = 0 this is the
# constant-investment formula.
# The capital endowment qe["capital"] is scaled by kb'/kb. The static equation
# e_kb then keeps the beginning stock equal to that endowment.
#
# Labour endowments, population, and productivity are exogenous baselines.
# endowment_growth applies to labour only. Land and natural resources are not
# grown with labour: as in GTAP-RD they move along iso-elastic supply curves
# in their real price (elasticity 0.5, GTAP-RD's ESPF and ESMS).
# Productivity is labour-augmenting, as GTAP-RD's afelabreg: it scales the
# model's afe for every labour endowment, uniformly across activities in a
# region. afe for capital, land and natural resources stays at 1.
# Capital is never grown by the exogenous endowment rate.
#
# run_path! uses the static investment closure. A GDyn investment rule, where
# investment shares follow expected returns, is not part of this package.

using GlobalTradeAnalysisProjectModelV7
using JuMP
using NamedArrays
include(joinpath(@__DIR__, "zero_hessian.jl"))

struct BaselineDrivers
    step::Int
    population_growth::Float64
    endowment_growth::Float64
    productivity_growth::Float64
end

BaselineDrivers(; step=1, population_growth=0.0, endowment_growth=0.0, productivity_growth=0.0) =
    BaselineDrivers(Int(step), Float64(population_growth), Float64(endowment_growth), Float64(productivity_growth))

"""
Capital stock after `step` years of depreciation and investment.

`qinv` is the investment flow in the first year of the step. It grows at
`investment_growth` a year across the step; 0 holds it constant.
"""
function accumulate_capital(kb, qinv, depr, step; investment_growth=0.0)
    step >= 1 || error("step must be at least 1")
    (isfinite(kb) && isfinite(qinv) && kb > 0) || return kb
    g = Float64(investment_growth)
    isfinite(g) && g > -1 || error("investment growth must be above -1")
    if !(isfinite(depr) && depr > 1e-10)
        return kb + qinv * (abs(g) < 1e-12 ? step : ((1 + g)^step - 1) / g)
    end
    depr < 1 || error("depreciation rate must be below 1")
    survived = (1 - depr)^step
    abs(g + depr) < 1e-12 && return kb * survived + qinv * step * survived / (1 - depr)
    return kb * survived + qinv * ((1 + g)^step - survived) / (g + depr)
end

"""
Declare which endowments are land, stored with the model's sets as `endwl` (so
it travels with `mc` into every run). Use it when an aggregation has more than
one sluggish factor, or land that is not sluggish.
"""
set_land_endowments!(mc, names) = (mc.sets["endwl"] = string.(collect(names)))

"""
Land endowments: `endwl` if set (see `set_land_endowments!`), else the
sluggish endowments other than capital, which is where GTAP's standard
aggregations put land. With more than one such factor the choice is ambiguous
and the call stops: declare land with `set_land_endowments!`.
"""
function land_endowments(mc)
    haskey(mc.sets, "endwl") && return string.(mc.sets["endwl"])
    land = setdiff(string.(get(mc.sets, "endws", String[])), string.(mc.sets["endwc"]))
    length(land) <= 1 || error("more than one sluggish factor ($(join(land, ", "))): declare land with set_land_endowments!(mc, names)")
    return land
end

"""
Labour endowments: every endowment that is not capital, not a fixed factor
(natural resources), and not land.
"""
function labour_endowments(mc)
    other = union(Set(string.(get(mc.sets, "endwf", String[]))), Set(string.(mc.sets["endwc"])), Set(land_endowments(mc)))
    return [e for e in string.(mc.sets["endw"]) if !(e in other)]
end

"""
Update beginning capital from the current solution, then grow population,
labour, and labour efficiency. Land and natural resources are not shifted
here; `solve_period!` moves them along their supply curves.
The current rate-of-return closure is left unchanged: capital stays exogenous
inside the period.

`investment_growth` maps a region to the annual growth of investment across
the step. It only matters when `drivers.step > 1`; leave it out for 0.
"""
function advance_period!(mc, drivers::BaselineDrivers; investment_growth=nothing, depreciation=nothing)
    drivers.step >= 1 || error("step must be at least 1")
    regs = mc.sets["reg"]
    # Savings-price weights for the coming solve, from last year's solution, before
    # capital and investment move (GEMPACK updates coefficients between periods)
    mc.data["w_psave"] = psave_weights(mc.data)
    for r in regs
        g = investment_growth === nothing ? 0.0 : get(investment_growth, r, 0.0)
        _set_capital!(mc, r, Float64(mc.data["kb"][r]), Float64(mc.data["qinv"][r]), Float64(mc.data["qe"]["capital", r]), drivers.step, g; depreciation=depreciation)
        gpop = drivers.population_growth
        mc.data["pop"][r] = Float64(mc.data["pop"][r]) * (1 + gpop)^drivers.step
    end
    gend = drivers.endowment_growth
    if gend != 0
        factor = (1 + gend)^drivers.step
        qe_names = Set(string.(names(mc.data["qe"])[1]))
        for e in labour_endowments(mc)
            e in qe_names || continue
            for r in regs
                v = mc.data["qe"][e, r]
                (v isa Number && isfinite(Float64(v))) || continue
                mc.data["qe"][e, r] = Float64(v) * factor
            end
        end
    end
    if drivers.productivity_growth != 0
        for r in regs
            scale_labour_efficiency!(mc, r, (1 + drivers.productivity_growth)^drivers.step)
        end
    end
    return mc
end

"""
Multiply labour efficiency (afe for every labour endowment, all activities)
in region r by `factor`. This is GTAP-RD's afelabreg with LABMULT = 1.
"""
function scale_labour_efficiency!(mc, r, factor)
    afe = mc.data["afe"]
    n = 0
    for e in labour_endowments(mc), a in names(afe)[2]
        v = afe[e, a, r]
        if v isa Number && isfinite(Float64(v)) && Float64(v) > 0
            afe[e, a, r] = Float64(v) * factor
            n += 1
        end
    end
    return n
end

"""Set region r's capital from the stock, investment and endowment at the start of a step. Returns the relative change in kb."""
function _set_capital!(mc, r, kb, qinv, qe0, step, g; depreciation=nothing)
    (isfinite(qe0) && isfinite(kb) && kb > 0) || return 0.0
    depr = depreciation === nothing ? Float64(mc.data["δ"][r]) : Float64(depreciation)
    kb_next = accumulate_capital(kb, qinv, depr, step; investment_growth=g)
    isfinite(kb_next) || return 0.0
    old = Float64(mc.data["kb"][r])
    mc.data["qe"]["capital", r] = qe0 * (kb_next / kb)
    mc.data["kb"][r] = kb_next
    return abs(kb_next / old - 1)
end

# calculate_gdp multiplies quantities by prices; flows the model dropped are
# NaN in the data and would make every region NaN. Treat them as zero.
const _GDP_KEYS = ("qga", "qpa", "qia", "qst", "qxs", "pga", "ppa", "pia", "pds", "pfob", "pcif")

function _gdp_data(data)
    out = copy(data)
    for k in _GDP_KEYS
        haskey(out, k) || continue
        a = copy(out[k])
        for i in eachindex(a)
            v = a[i]
            (v isa Number && isfinite(v)) || (a[i] = 0.0)
        end
        out[k] = a
    end
    return out
end

function _gdp_index(mc, base_data)
    d0 = _gdp_data(base_data)
    q1 = calculate_gdp(sets=mc.sets, data0=d0, data1=_gdp_data(mc.data))
    q0 = calculate_gdp(sets=mc.sets, data0=d0, data1=d0)
    return q1 ./ q0
end

function _snapshot_rows(mc, year, gdp_index)
    rows = NamedTuple[]
    for r in mc.sets["reg"]
        push!(rows, (
            year=year,
            region=String(r),
            kb=Float64(mc.data["kb"][r]),
            ke=Float64(mc.data["ke"][r]),
            qinv=Float64(mc.data["qinv"][r]),
            qe_capital=Float64(mc.data["qe"]["capital", r]),
            pop=Float64(mc.data["pop"][r]),
            income=Float64(mc.data["y"][r]),
            real_gdp_index=Float64(gdp_index[r]),
            labour_efficiency=labour_efficiency(mc, r),
        ))
    end
    return rows
end

"""Labour efficiency (afe) in region r. It is uniform across labour types and activities when only scale_labour_efficiency! moves it."""
function labour_efficiency(mc, r)
    afe = mc.data["afe"]
    vals = [Float64(afe[e, a, r]) for e in labour_endowments(mc), a in names(afe)[2] if isfinite(Float64(afe[e, a, r])) && Float64(afe[e, a, r]) > 0]
    return isempty(vals) ? NaN : maximum(vals)
end

"""
Solve once, retrying with four times the iteration limit before giving up.
Returns false when both attempts fail; mc.data is then left as it was.
`retry=false` makes a single attempt.
"""
# Diagnostics: SOLVE_MAX_ITER overrides the first
# attempt's iteration limit, and IPOPT_OPTS ("name=value;...") sets extra
# Ipopt options, e.g. "mu_strategy=adaptive". Unset, nothing changes.
function _ipopt_opts!(model)
    for kv in split(get(ENV, "IPOPT_OPTS", ""), ";", keepempty=false)
        k, v = strip.(split(kv, "=", limit=2))
        x = tryparse(Int, v)
        x === nothing && (x = tryparse(Float64, v))
        set_attribute(model, String(k), x === nothing ? String(v) : x)
    end
end

# SOLVE_DIAG=1: after a failed attempt, print the
# constraints most violated at the start point and at the last iterate (JuMP primal_feasibility_report),
# the non-finite and the most-moved variables. Diagnostics only; off by default, results unchanged.
function _solve_diag(model)
    try
        vs = all_variables(model)
        x0 = Dict(v => (s = start_value(v); s === nothing ? 0.0 : Float64(s)) for v in vs)
        top(rep, n) = first(sort(collect(rep), by = kv -> -(isfinite(kv[2]) ? abs(kv[2]) : Inf)), n)
        # SOLVE_DIAG_TOP=n rows per list (default 15)
        ntop = something(tryparse(Int, get(ENV, "SOLVE_DIAG_TOP", "15")), 15)
        sk = get(ENV, "SOLVE_DIAG_SKIP", ""); skip = isempty(sk) ? nothing : Regex(sk)
        for (lab, pt) in (("start", x0), ("last iterate", nothing))
            rep = pt === nothing ? primal_feasibility_report(model; atol=1e-6) : primal_feasibility_report(v -> pt[v], model; atol=1e-6)
            println(stderr, "SOLVE_DIAG $lab: $(length(rep)) constraints violated > 1e-6; worst:")
            for (c, v) in top(rep, ntop); println(stderr, "   ", v, "  ", c); end
            # SOLVE_DIAG_SKIP=regex: also list the worst rows whose name does NOT match (e.g. at_xfer)
            if skip !== nothing
                rest = Dict(c => v for (c, v) in rep if !occursin(skip, string(c)))
                println(stderr, "SOLVE_DIAG $lab, excluding /", skip.pattern, "/: $(length(rest)) violated; worst:")
                for (c, v) in top(rest, ntop); println(stderr, "   ", v, "  ", c); end
            end
        end
        xs = [(v, Float64(value(v)), x0[v]) for v in vs]
        bad = [t for t in xs if !isfinite(t[2])]
        println(stderr, "SOLVE_DIAG non-finite variables at last iterate: ", length(bad), " ", first(bad, 10))
        mv = sort(xs, by = t -> -abs(t[2] - t[3]) / max(abs(t[3]), 1e-6))
        println(stderr, "SOLVE_DIAG most-moved variables (name, last, start):")
        for t in first(mv, 20); println(stderr, "   ", t[1], "  ", t[2], "  ", t[3]); end
        # variables on a bound at the last iterate: a binding bound makes the
        # problem infeasible, which looks just like a failed step. Counts by variable name, then examples.
        onb = Tuple{VariableRef,Float64,String,Float64}[]
        for (v, x, _) in xs
            isfinite(x) || continue
            if has_lower_bound(v)
                lb = lower_bound(v); x <= lb + 1e-6 * max(abs(lb), 1e-12) && push!(onb, (v, x, "lower", lb))
            end
            if has_upper_bound(v)
                ub = upper_bound(v); x >= ub - 1e-6 * max(abs(ub), 1e-12) && push!(onb, (v, x, "upper", ub))
            end
        end
        cnt = Dict{String,Int}()
        for t in onb
            k = split(string(t[1]), "[")[1] * " " * t[3]; cnt[k] = get(cnt, k, 0) + 1
        end
        println(stderr, "SOLVE_DIAG variables on a bound at last iterate: ", length(onb), " ", sort(collect(cnt), by = kv -> -kv[2]))
        for t in first(sort(onb, by = t -> t[3] == "upper" ? 0 : 1), 30); println(stderr, "   ", t[1], "  ", t[2], "  ", t[3], " bound ", t[4]); end
    catch err
        println(stderr, "SOLVE_DIAG failed: ", sprint(showerror, err))
    end
    flush(stderr)
end

# PRICE_DIAG="g:s:d,...": after every solve attempt (each step too), the wedges, prices and
# flow of these routes at the solver's point (txs and its bound, tms, pms[g,d], pmds, qxs against its start value),
# and the output (qo, against its start) of the 5 largest buyers of each named good in each named destination.
# Diagnostics only; unset, nothing printed.
function _price_diag(mc, tag)
    spec = get(ENV, "PRICE_DIAG", ""); isempty(spec) && return nothing
    try
        m = mc.model
        function val(k, idx...)
            Symbol(k) in keys(object_dictionary(m)) || return NaN
            v = m[Symbol(k)][idx...]
            is_valid(m, v) || return NaN
            x = value(v); x === nothing ? NaN : Float64(x)
        end
        dat(k, idx...) = (try Float64(mc.data[k][idx...]) catch; NaN end)
        r4(x) = round(x; sigdigits=4)
        io = IOBuffer(); gd = Set{Tuple{String,String}}()
        for e in split(spec, ",", keepempty=false)
            g, s, d = String.(split(strip(e), ":"))
            push!(gd, (g, d))
            ub = (try v = m[:txs][g, s, d]; has_upper_bound(v) ? upper_bound(v) : Inf catch; NaN end)
            print(io, "  $g:$s>$d txs=", r4(val("txs", g, s, d)), " (ub ", r4(ub), ") tms=", r4(val("tms", g, s, d)),
                  " pms=", r4(val("pms", g, d)), " pmds=", r4(val("pmds", g, s, d)), " qxs=", r4(val("qxs", g, s, d)), "/", r4(dat("qxs", g, s, d)))
        end
        println(stderr, "PRICE_DIAG $tag:", String(take!(io)))
        acts = string.(collect(mc.sets["acts"]))
        for (g, d) in sort(collect(gd))
            use = sort([(a, dat("qfa", g, a, d)) for a in acts if isfinite(dat("qfa", g, a, d))], by = t -> -t[2])
            println(stderr, "PRICE_DIAG $tag buyers of $g in $d (qo now/start): ",
                    join(["$a $(r4(val("qo", a, d)))/$(r4(dat("qo", a, d)))" for (a, _) in first(use, 5)], "; "))
        end
    catch err
        println(stderr, "PRICE_DIAG failed: ", sprint(showerror, err))
    end
    flush(stderr)
    return nothing
end

# HARD_ONEGO_CAP=1 (solver only, off by default): in DYN_HARD_YEARS the one-go
# solve keeps its 20-iteration cap instead of being raised to SOLVE_MAX_ITER, so a hard year goes to the stepped
# solve at once (this skips a long one-go restoration phase in each hard year). Same equations; only the solve path changes.
# LANE_CLOSE="<goods>:<share>" (solver path; off by default; reproduce/runs.tsv lists the rows that set it):
# a bilateral import lane of a listed good whose solved quantity has fallen below <share> of the importer's total imports
# (qxs[c,s,d] / qms[c,d], e.g. 1e-12) is CLOSED: qxs is fixed at its last solved value and its CES share equation
# (that lane's row of e_qxs, or the rare-earth module's sourcing row that takes its place, LANE_CON) is removed, one variable and one equation, so the system stays square. The lane's price
# rows and its value in e_pms stay. Such lanes carry less than a millionth of a cent, so the economics are unchanged;
# the solver does not have to fit log-share equations at shares near 1e-19, where such qxs rows are among the
# worst-fitting rows and many flows sit at the floor. Applies only from LANE_CLOSE_FROM (default 2028) on. A closed lane
# stays closed for the rest of the run. Unset: nothing changes.
const LANE_CLOSED = Set{Tuple{String,String,String}}()
const LANE_CON = Dict{Tuple{String,String,String},Any}()   # lanes whose sourcing row a module supplies in place of e_qxs (rare_earth_nest.jl)
const LANE_CLOSE_YEAR = Ref(0)
const LANE_SHARE0 = Dict{Tuple{String,String,String},Float64}()   # each listed lane's share at the first active call (end of the year before LANE_CLOSE_FROM), for the log
function _lane_close!(mc)
    spec = get(ENV, "LANE_CLOSE", ""); isempty(spec) && return nothing
    LANE_CLOSE_YEAR[] >= parse(Int, get(ENV, "LANE_CLOSE_FROM", "2028")) || return nothing
    gs, ts = split(spec, ":"); goods = Set(strip.(split(gs, ","))); thr = parse(Float64, ts)
    m = mc.model; haskey(object_dictionary(m), :e_qxs) || return nothing
    qxs = mc.data["qxs"]; qms = mc.data["qms"]; α = mc.data["α_qxs"]
    haskey(mc.fixed, "qxs") || (mc.fixed["qxs"] = NamedArray(falses(size(qxs)), names(qxs)))
    fx = mc.fixed["qxs"]
    C = names(qxs, 1); R = names(qxs, 2); new = String[]
    for c in C
        string(c) in goods || continue
        for d in R
            act = [si for si in eachindex(R) if (a = α[c, R[si], d]; !isnan(a) && a != 0)]
            q = qms[c, d]
            for (k, si) in enumerate(act)
                s = R[si]; key = (string(c), string(s), string(d))
                (isfinite(q) && q > 0) && !haskey(LANE_SHARE0, key) && (LANE_SHARE0[key] = qxs[c, s, d] / q)
                if !(key in LANE_CLOSED)
                    v = qxs[c, s, d]
                    (isfinite(q) && q > 0 && isfinite(v) && v / q < thr) || continue
                    push!(LANE_CLOSED, key); push!(new, join(key, "/") * "=" * string(round(v / q, sigdigits=2)) * "(start " * string(round(get(LANE_SHARE0, key, NaN), sigdigits=2)) * ")")
                end
                fx[c, s, d] = true
                # LANE_CLOSE_MARGINS=1 (solver aid, off by default): a closed lane's qxs is held near zero, so its
                # transport-margin rows log(qtmfsd) = log(α_qtmfsd*qxs) would ask qtmfsd to go below its 1e-14 floor
                # and cannot hold. With the switch, each closed lane's qtmfsd is fixed at its last solved value and its
                # e_qtmfsd rows are removed (one variable and one equation each, so the system stays square). Margins
                # on such lanes are below a millionth of a cent: no economic change. Unset: margins are not fixed.
                if get(ENV, "LANE_CLOSE_MARGINS", "0") == "1" && haskey(object_dictionary(m), :e_qtmfsd) && haskey(mc.data, "qtmfsd")
                    haskey(mc.fixed, "qtmfsd") || (mc.fixed["qtmfsd"] = NamedArray(falses(size(mc.data["qtmfsd"])), names(mc.data["qtmfsd"])))
                    aq = mc.data["α_qtmfsd"]
                    for mg in names(aq, 1)
                        a = aq[mg, c, s, d]; (isnan(a) || a == 0) && continue
                        mc.fixed["qtmfsd"][mg, c, s, d] = true
                        mref = try m[:e_qtmfsd][mg, c, s, d] catch; nothing end
                        mref !== nothing && is_valid(m, mref) && delete(m, mref)
                    end
                end
                ref = get(LANE_CON, key, nothing)
                (ref === nothing || !is_valid(m, ref)) && (ref = m[:e_qxs][c, d][k])
                is_valid(m, ref) && delete(m, ref)
            end
        end
    end
    isempty(new) || (println(stderr, "LANE_CLOSE $(LANE_CLOSE_YEAR[]): closed $(length(new)) lanes (total $(length(LANE_CLOSED))): ", join(new, " ")); flush(stderr))
    return nothing
end
function _try_solve!(mc; max_iter=80, retry=true, env_iter=true)
    env_iter && haskey(ENV, "SOLVE_MAX_ITER") && (max_iter = max(max_iter, parse(Int, ENV["SOLVE_MAX_ITER"])))
    for mi in (retry ? (max_iter, 4 * max_iter) : (max_iter,))
        try
            _lane_close!(mc)
            zero_hessian!(mc.model)
            _ipopt_opts!(mc.model)
            run_model!(mc; max_iter=mi)
            _price_diag(mc, "solved")
            return true
        catch e
            e == "Not solved!" || rethrow()
            println(stderr, "  solve did not converge in $mi iterations"); flush(stderr)
            _price_diag(mc, "not converged in $mi")
            get(ENV, "SOLVE_DIAG", "0") == "1" && _solve_diag(mc.model)
        end
    end
    return false
end

# Steps from `start` to the shocked data now in mc.data, each solve starting
# from the last, like GEMPACK's multi-step solutions (Harrison and Pearson
# 1996, Computational Economics 9, 83-127); false if a step fails. Every data
# entry that differs from `start` moves in a straight line. With
# STEP_KEEPS_ENDOGENOUS[] (set by policy runs started at the baseline), only
# fixed cells move after the first step; endogenous cells keep the last
# step's solution as their start.
const STEP_KEEPS_ENDOGENOUS = Ref(false)
# Memory between steps (a long stepped fallback can pass 14 GB and be killed for lack
# of memory): a full collection, then glibc's malloc_trim to hand the
# freed C heap (Ipopt/MUMPS work space of the failed attempts and earlier steps) back to
# the system. Neither touches the model or its data, so results are unchanged.
function _free_memory!()
    GC.gc(true)
    Sys.islinux() && ccall(:malloc_trim, Cint, (Csize_t,), 0)
    return nothing
end
# STEP_START_HOOKS: modules may replace entries of the stepping start (hook(start, target) returns a
# start dict); the final step still lands on the target data, so solutions are unchanged
const STEP_START_HOOKS = Any[]
# STEP_DIAG_REGION=<r> (diagnostics only): in a stepped solve, prints the step size of
# every changed data entry once, and for each step the terms of region r's income equation (e_y) that move most between
# the last step's solution (its data) and the next step's start (same solution, the next step's data). Results unchanged.
const _STEPDIAG_PREV = Ref{Any}(nothing)
function _stepdiag_terms(mc, r; at_solution::Bool)
    m = mc.model
    haskey(object_dictionary(m), :e_y) || return nothing
    regs = string.(collect(mc.sets["reg"])); i = findfirst(==(r), regs); i === nothing && return nothing
    f = constraint_object(m[:e_y][i]).func
    out = Tuple{Float64,Any}[]
    flat!(e, sg) = if e isa GenericNonlinearExpr && e.head === :+
            foreach(a -> flat!(a, sg), e.args)
        elseif e isa GenericNonlinearExpr && e.head === :- && length(e.args) == 2
            flat!(e.args[1], sg); flat!(e.args[2], -sg)
        else
            push!(out, (sg, e))
        end
    flat!(f, 1.0)
    val(v) = at_solution ? value(v) : (is_fixed(v) ? fix_value(v) : something(start_value(v), 0.0))
    ev(e) = e isa Real ? Float64(e) : (try Float64(value(val, e)) catch; NaN end)
    return [(sg * ev(e), e) for (sg, e) in out]
end
function _stepdiag_report(mc, j)
    r = get(ENV, "STEP_DIAG_REGION", ""); isempty(r) && return
    cur = _stepdiag_terms(mc, r; at_solution=false); prev = _STEPDIAG_PREV[]
    (cur === nothing || prev === nothing || length(prev) != length(cur)) && return
    d = [(cur[k][1] - prev[k][1], cur[k][1], k) for k in eachindex(cur)]
    println(stderr, "STEP_DIAG step $j start, e_y[$r]: residual change ", round(sum(t[1] for t in d if isfinite(t[1])), digits=3), "; terms that move most (change, value, term):")
    for t in first(sort(d, by = t -> -(isfinite(t[1]) ? abs(t[1]) : Inf)), 12)
        println(stderr, "   ", round(t[1], digits=4), "  ", round(t[2], digits=3), "  ", first(string(cur[t[3]][2]), 220))
    end
    flush(stderr)
end
function _stepdiag_keep!(mc)
    r = get(ENV, "STEP_DIAG_REGION", ""); isempty(r) && return
    _STEPDIAG_PREV[] = _stepdiag_terms(mc, r; at_solution=true)
end
function _stepdiag_sizes(start, target, changed, steps)
    isempty(get(ENV, "STEP_DIAG_REGION", "")) && return
    rows = Tuple{Float64,Float64,String}[]
    for k in changed
        a, b = start[k], target[k]
        if a isa AbstractArray{<:Real} && b isa AbstractArray{<:Real} && size(a) == size(b)
            dd = [abs(Float64(b[i]) - Float64(a[i])) for i in eachindex(a) if isfinite(a[i]) && isfinite(b[i])]
            rr = [abs(Float64(b[i]) - Float64(a[i])) / max(abs(Float64(a[i])), 1e-12) for i in eachindex(a) if isfinite(a[i]) && isfinite(b[i])]
            isempty(dd) || push!(rows, (maximum(dd), maximum(rr), k))
        elseif a isa Real && b isa Real
            push!(rows, (abs(b - a), abs(b - a) / max(abs(a), 1e-12), k))
        end
    end
    println(stderr, "STEP_DIAG changed data entries (largest absolute change over the year, largest relative change, key): ", length(rows))
    for t in first(sort(rows, by = t -> -t[1]), 40); println(stderr, "   ", t[1], "  ", t[2], "  ", t[3]); end
    flush(stderr)
end

# STEP_VARDUMP="prefix,prefix,...":
# after each step's solve (solved or not), print for each variable-name prefix the 8 variables with the largest
# |log value| and their values. Diagnostic print only; off (unset) by default, nothing else changes.
function _step_vardump(mc, j, ok)
    ps = filter(!isempty, strip.(split(get(ENV, "STEP_VARDUMP", ""), ",")))
    isempty(ps) && return
    vs = all_variables(mc.model)
    for p in ps
        rows = Tuple{Float64,Float64,String}[]
        for v in vs
            n = name(v); startswith(n, p * "[") || continue
            x = try value(v) catch; NaN end
            push!(rows, (isfinite(x) && x > 0 ? abs(log(x)) : Inf, x, n))
        end
        isempty(rows) && continue
        println(stderr, "STEP_VARDUMP step $j ($(ok ? "solved" : "failed")) $p: ", length(rows), " vars; most extreme:")
        for t in first(sort(rows, by = t -> -t[1]), 8); println(stderr, "   ", t[3], " = ", t[2]); end
    end
    flush(stderr)
end

function _solve_in_steps!(mc, start, steps; max_iter)
    target = deepcopy(mc.data)
    for h in STEP_START_HOOKS; start = h(start, target); end
    changed = [k for k in keys(target) if haskey(start, k) && !isequal(target[k], start[k])]
    _stepdiag_sizes(start, target, changed, steps)
    isempty(changed) && return false
    println(stderr, "  applying the shock in $steps steps"); flush(stderr)
    _free_memory!()
    mc.data = deepcopy(start)
    # Entries added since `start` (by a module's before_solve!, say) go in as they are.
    for k in keys(target)
        haskey(start, k) || (mc.data[k] = deepcopy(target[k]))
    end
    keep = STEP_KEEPS_ENDOGENOUS[]
    # Only model variables are written back by a solve; other entries move as usual.
    vars = keep ? Set(string.(keys(object_dictionary(mc.model)))) : Set{String}()
    for j in 1:steps
        # STEP_POWER p > 1 takes large steps first and small ones near the target:
        # w = 1 - (1 - j/steps)^p (default 1: equal steps)
        sp = parse(Float64, get(ENV, "STEP_POWER", "1"))
        sp > 0 || error("STEP_POWER must be positive")
        w = 1 - (1 - j / steps)^sp
        for k in changed
            a, b = start[k], target[k]
            if keep && j > 1 && k in vars
                # Move the fixed cells only.
                fx = get(mc.fixed, k, false)
                fx isa Bool && (fx || continue)
                if a isa AbstractArray{<:Real} && !(fx isa Bool)
                    v = mc.data[k]
                    for i in eachindex(v)
                        fx[i] || continue
                        v[i] = (j == steps || !(isfinite(a[i]) && isfinite(b[i]))) ? b[i] : a[i] + w * (b[i] - a[i])
                    end
                    continue
                end
            end
            if j == steps
                mc.data[k] = deepcopy(b)
            elseif a isa AbstractArray{<:Real}
                v = copy(b)
                for i in eachindex(v)
                    isfinite(a[i]) && isfinite(b[i]) && (v[i] = a[i] + w * (b[i] - a[i]))
                end
                mc.data[k] = v
            elseif a isa Real
                mc.data[k] = a + w * (b - a)
            else
                mc.data[k] = b
            end
        end
        if !isempty(get(ENV, "STEP_DIAG_REGION", "")) && j > 1
            initialize_model!(mc); _stepdiag_report(mc, j)
        end
        ok = _try_solve!(mc; max_iter=max_iter)
        _step_vardump(mc, j, ok)
        ok && j < steps && _stepdiag_keep!(mc)
        println(stderr, "  step $j of $steps: ", ok ? "solved" : "failed", " (max RSS ", round(Sys.maxrss() / 2^30, digits=1), " GB)"); flush(stderr)
        _free_memory!()
        ok || return false
    end
    return true
end

"""
Upward-sloping supply for natural resources and land, as GTAP-RD
(`swap qesf = qesfsupply`, `swap qe(ENDWS) = qelsupply`): supply moves with
the real price of the factor (its price over the private consumption price),
relative to the base year, with a constant elasticity. GTAP-RD's parameter
file sets both elasticities (ESPF, ESMS) to 0.5. `nothing` in their place, or
an elasticity of 0, keeps the factor fixed.
"""
struct ResourceSupply
    natres::Float64
    land::Float64
end
const GTAPRD_SUPPLY = ResourceSupply(0.5, 0.5)
# (endowment, activity) pairs whose supply curves are skipped, so they stay at the
# values set before the solve (the rare-earth block skips rare-earth and magnet
# capacity in every run and solves its supply curve inside the model;
# GTAP-modules/rare_earth_nest.jl).
const SUPPLY_SKIP = Ref(Set{Tuple{String,String}}())

# One entry per supply curve: data key and index of the quantity, its base
# value, the price key and index, the region, and the elasticity.
function _supply_items(mc, base_data, supply::ResourceSupply)
    items = NamedTuple[]
    ok(x) = x isa Number && isfinite(Float64(x)) && Float64(x) > 0
    if supply.natres != 0
        for e in string.(get(mc.sets, "endwf", String[])), a in string.(mc.sets["acts"]), r in string.(mc.sets["reg"])
            (e, a) in SUPPLY_SKIP[] && continue
            q0 = base_data["qesf"][e, a, r]
            ok(q0) && ok(base_data["pes"][e, a, r]) || continue
            push!(items, (q="qesf", qi=(e, a, r), q0=Float64(q0), p="pes", pi=(e, a, r), r=r, eps=supply.natres))
        end
    end
    if supply.land != 0
        mobile_or_sluggish = Set(string.(get(mc.sets, "endwms", String[])))
        for e in land_endowments(mc), r in string.(mc.sets["reg"])
            e in mobile_or_sluggish || continue
            q0 = base_data["qe"][e, r]
            ok(q0) && ok(base_data["pe"][e, r]) || continue
            push!(items, (q="qe", qi=(e, r), q0=Float64(q0), p="pe", pi=(e, r), r=r, eps=supply.land))
        end
    end
    return items
end

_log_real_price(d, it) = log(Float64(d[it.p][it.pi...]) / Float64(d["ppriv"][it.r]))

# Off (false) by default. When true, every period with a `start` goes
# straight to the stepped solve.
const FORCE_STEPS = Ref(false)
# DYN_STEPS=<n> (for a year that fails in 4 steps, e.g. a cut that jumps when stocks run
# out): the stepped fallback's steps in dynamic runs (default 4)
DYN_STEPS() = (n = parse(Int, get(ENV, "DYN_STEPS", "4")); 1 <= n <= 64 || error("DYN_STEPS must be 1-64"); n)
# DYN_HARD_YEARS="year:steps,..." (for years that fail in one go and in the 4x retry, which costs
# ~30 min before the steps): in those years the one-go solve gets 20 iterations
# and no retry, then the stepped fallback runs with that year's step count. Other years unchanged; unset = no change.
function DYN_HARD_YEARS()
    out = Dict{Int,Int}()
    for x in split(get(ENV, "DYN_HARD_YEARS", ""), ",", keepempty=false)
        q = split(strip(x), ":"); length(q) == 2 || error("DYN_HARD_YEARS: entries are year:steps, got $x")
        y = parse(Int, q[1]); n = parse(Int, q[2]); 1 <= n <= 64 || error("DYN_HARD_YEARS: steps must be 1-64 in $x")
        out[y] = n
    end
    out
end

"""
Solve one period with GTAP-RD's endogenous pieces, iterating until they agree:

- labour efficiency moves region by region until real GDP matches `targets`
  (region => index on the base year) within `tol`, GTAP-RD's closure swap
  afelabreg = qgdp with population exogenous. An empty `targets` leaves
  labour efficiency as it is (the policy closure);
- natural resources and land move along their supply curves (`supply`)
  until supply and price agree within `supply_tol` (in logs).

If a solve fails after a step, the step is halved and retried, up to three
times. If the period's first solve fails and `start` (the last solved data)
is given, the period's changes are applied in `steps` equal steps from it
(`_solve_in_steps!`).
"""
# SUPPLY_WARM=1 (a cold supply loop can take 5-7 solves a year): the supply loop
# starts each period from the previous period's converged adjustment (log change of each supply quantity the
# loop made, added before the first solve) and its last observed price slope (a Newton step from the first
# iteration, where the cold loop takes half a step). Same equations and the same convergence test
# (supply_tol), so a result moves within the loop's tolerance only. Off by default; reset at each path start.
const SUPPLY_WARM_STATE = Ref(Dict{Tuple,Tuple{Float64,Float64}}())
supply_warm() = get(ENV, "SUPPLY_WARM", "0") == "1"

function solve_period!(mc, base_data, targets; supply=GTAPRD_SUPPLY, tol=0.003, supply_tol=1e-3, iterations=parse(Int, get(ENV, "SUPPLY_ITERS", "25")), max_iter=80, start=nothing, steps=DYN_STEPS(), hard=false)
    items = supply === nothing ? NamedTuple[] : _supply_items(mc, base_data, supply)
    warm = supply_warm(); W = SUPPLY_WARM_STATE[]
    # the supply quantities as the period starts, before the loop's (or the warm start's) adjustment
    xs0 = [log(Float64(mc.data[it.q][it.qi...]) / it.q0) for it in items]
    if warm
        for (k, it) in enumerate(items)
            haskey(W, (it.q, it.qi)) && (mc.data[it.q][it.qi...] = it.q0 * exp(xs0[k] + W[(it.q, it.qi)][1]))
        end
    end
    (!FORCE_STEPS[] && _try_solve!(mc; max_iter=hard ? 20 : max_iter, retry=!hard, env_iter=!(hard && get(ENV, "HARD_ONEGO_CAP", "0") == "1"))) || (start !== nothing && _solve_in_steps!(mc, start, steps; max_iter=max_iter)) ||
        error("period did not solve")
    isempty(targets) && isempty(items) && return 0.0
    lp0 = [_log_real_price(base_data, it) for it in items]
    elas = Dict(r => 1.0 for r in keys(targets))
    prev = Dict{String,Tuple{Float64,Float64}}()
    prev_supply = Vector{Union{Nothing,Tuple{Float64,Float64}}}(nothing, length(items))
    slopes = [warm && haskey(W, (it.q, it.qi)) ? W[(it.q, it.qi)][2] : NaN for it in items]
    for it_n in 1:iterations
        gidx = _gdp_index(mc, base_data)
        gaps = Dict(r => targets[r] / Float64(gidx[r]) - 1 for r in keys(targets))
        worst = isempty(gaps) ? 0.0 : maximum(abs, values(gaps))
        worst_r = isempty(gaps) ? "" : argmax(r -> abs(gaps[r]), collect(keys(gaps)))
        x = [log(Float64(mc.data[it.q][it.qi...]) / it.q0) for it in items]
        lp = [_log_real_price(mc.data, it) for it in items]
        f = [x[k] - items[k].eps * (lp[k] - lp0[k]) for k in eachindex(items)]
        worst_supply = isempty(f) ? 0.0 : maximum(abs, f)
        worst_item = isempty(f) ? "" : join(items[argmax(abs.(f))].qi, ",")
        println(stderr, "  iteration $it_n: worst GDP gap $(round(100 * worst, digits=3))% $worst_r, worst supply gap $(round(100 * worst_supply, digits=3))% $worst_item"); flush(stderr)
        # warm: the supply loop can settle in a few iterations, so the GDP targets stop near their 0.3% tolerance;
        # ai_model.jl's gdp_check wants 1e-4, so warm loops target 5e-5
        if worst < (warm ? min(tol, 5e-5) : tol) && worst_supply < supply_tol
            warm && for (k, it) in enumerate(items)
                W[(it.q, it.qi)] = (x[k] - xs0[k], isfinite(slopes[k]) ? slopes[k] : 0.0)
            end
            return worst
        end
        it_n == iterations && error("period did not converge after $iterations iterations")
        moves = Dict{String,Float64}()
        for (r, goal) in targets
            actual = Float64(gidx[r])
            if haskey(prev, r)
                (a0, m0) = prev[r]
                obs = log(actual / a0) / log(m0)
                (abs(log(m0)) > 1e-5 && isfinite(obs) && 0.05 < obs < 5) && (elas[r] = 0.4 * elas[r] + 0.6 * obs)
            end
            moves[r] = clamp((goal / actual)^(0.9 / elas[r]), 0.8, 1.25)
        end
        # Newton step on x = eps * (log real price - base), using the observed
        # response of the price to supply; half a step until one is observed.
        steps = zeros(length(items))
        for k in eachindex(items)
            slope = 0.0
            if prev_supply[k] !== nothing
                (x1, lp1) = prev_supply[k]
                abs(x[k] - x1) > 1e-9 && (slope = min(0.0, (lp[k] - lp1) / (x[k] - x1)); slopes[k] = slope)
            end
            # warm: the last period's slope stands in for the first iteration's half step
            steps[k] = prev_supply[k] === nothing ? (isfinite(slopes[k]) ? -f[k] / (1 - items[k].eps * slopes[k]) : -0.5 * f[k]) : -f[k] / (1 - items[k].eps * slope)
            steps[k] = clamp(steps[k], -0.2, 0.2)
            prev_supply[k] = (x[k], lp[k])
        end
        saved = Dict(k => deepcopy(mc.data[k]) for k in ("afe", "qesf", "qe"))
        solved = false
        for _ in 0:3
            for (r, m) in moves
                scale_labour_efficiency!(mc, r, m)
            end
            for (k, item) in enumerate(items)
                mc.data[item.q][item.qi...] = item.q0 * exp(x[k] + steps[k])
            end
            _try_solve!(mc; max_iter=max_iter) && (solved = true; break)
            for (k, v) in saved
                mc.data[k] = deepcopy(v)
            end
            for (r, m) in moves
                moves[r] = sqrt(m)
            end
            steps ./= 2
            println(stderr, "  halving the step"); flush(stderr)
        end
        solved || error("solve failed even with smaller steps")
        for (r, m) in moves
            prev[r] = (Float64(gidx[r]), m)
        end
    end
end

"""Solve with labour efficiency hitting GDP `targets`; see `solve_period!`."""
solve_to_gdp!(mc, base_data, targets; kwargs...) = solve_period!(mc, base_data, targets; kwargs...)

"""
Solve a baseline path.

`mc` must already be calibrated, rebuilt, and restored to the standard closure.
`base_data` is that calibrated solution and is the real-GDP reference.
The base year is recorded without a new solve. Each later period updates the
state, applies `apply_shock!(mc, year)` when given, and solves.

With `drivers.step > 1`, investment is assumed to grow at a constant rate
across the step. That rate comes from the investment solved at the end of the
step, so the step is re-solved (at most `capital_iter` more times) until the
capital stock agrees with it to `capital_tol`.

`gdp_target(region, year)` returns the real GDP index wanted for that region
and year, or `nothing`. When it is given, each period is solved with
`solve_to_gdp!`, so labour efficiency is endogenous, as in GTAP-RD.

`after_period(mc, year, rows)` runs after each period, for example to save
progress.

`supply` gives natural resources and land GTAP-RD's upward-sloping supply
(elasticity 0.5 each by default); `nothing` holds them fixed.

`depreciation` overrides the database rate in capital accumulation between
periods only (a sensitivity test); the static model keeps its own δ.
"""
function run_path!(mc, base_data; periods::Int, base_year::Int=2017, drivers::BaselineDrivers=BaselineDrivers(), apply_shock=nothing, gdp_target=nothing, after_period=nothing, depreciation=nothing, supply=GTAPRD_SUPPLY, max_iter::Int=80, capital_iter::Int=4, capital_tol::Float64=1e-6)
    periods >= 1 || error("periods must be at least 1")
    SUPPLY_WARM_STATE[] = Dict{Tuple,Tuple{Float64,Float64}}()   # SUPPLY_WARM: nothing carried from another path
    supply_warm() && println(stderr, "SUPPLY_WARM=1: supply loop warm-started from the previous period")
    rows = _snapshot_rows(mc, base_year, _gdp_index(mc, base_data))
    # DYN_TIGHT_FROM=<year>: from that year on, every period
    # solves with DYN_REL_LB=DYN_TIGHT_REL_LB (default 1e-10) and IPOPT_OPTS plus DYN_TIGHT_IPOPT (default
    # bound_relax_factor=0.0); earlier years keep the default settings. Unset: no change.
    tight_from = parse(Int, get(ENV, "DYN_TIGHT_FROM", "0"))
    env0 = Dict(k => get(ENV, k, nothing) for k in ("DYN_REL_LB", "IPOPT_OPTS"))
    _setenv(k, v) = v === nothing ? delete!(ENV, k) : (ENV[k] = v)
    tight_from > 0 && println(stderr, "DYN_TIGHT_FROM=$tight_from: DYN_REL_LB=$(get(ENV, "DYN_TIGHT_REL_LB", "1e-10")), IPOPT_OPTS+=$(get(ENV, "DYN_TIGHT_IPOPT", "bound_relax_factor=0.0")) from that year")
    try
    for s in 1:periods
        year = base_year + s * drivers.step
        LANE_CLOSE_YEAR[] = year
        if tight_from > 0
            if year >= tight_from
                ENV["DYN_REL_LB"] = get(ENV, "DYN_TIGHT_REL_LB", "1e-10")
                ENV["IPOPT_OPTS"] = join(filter(!isempty, [something(env0["IPOPT_OPTS"], ""), get(ENV, "DYN_TIGHT_IPOPT", "bound_relax_factor=0.0")]), ";")
            else
                # Ipopt keeps an option once set on the model, so the relaxation goes back to Ipopt's default
                # (1e-8) explicitly, e.g. when the policy pass starts after a tight baseline
                _setenv("DYN_REL_LB", env0["DYN_REL_LB"])
                ENV["IPOPT_OPTS"] = join(filter(!isempty, [something(env0["IPOPT_OPTS"], ""), "bound_relax_factor=1.0e-8"]), ";")
            end
        end
        start = Dict(r => (Float64(mc.data["kb"][r]), Float64(mc.data["qinv"][r]), Float64(mc.data["qe"]["capital", r])) for r in mc.sets["reg"])
        solved = deepcopy(mc.data)
        advance_period!(mc, drivers; depreciation=depreciation)
        apply_shock === nothing || apply_shock(mc, year)
        targets = Dict{String,Float64}()
        if gdp_target !== nothing
            for r in mc.sets["reg"]
                t = gdp_target(String(r), year)
                t === nothing || (targets[String(r)] = Float64(t))
            end
        end
        hy = DYN_HARD_YEARS()
        haskey(hy, year) && println(stderr, "DYN_HARD_YEARS: $year one go in 20 iterations, then $(hy[year]) steps")
        solve! = () -> solve_period!(mc, base_data, targets; supply=supply, max_iter=max_iter, start=solved,
                                     steps=get(hy, year, DYN_STEPS()), hard=haskey(hy, year))
        solve!()
        if drivers.step > 1
            for _ in 1:capital_iter
                change = 0.0
                for r in mc.sets["reg"]
                    kb0, qinv0, qe0 = start[r]
                    qinv1 = Float64(mc.data["qinv"][r])
                    g = (qinv0 > 0 && qinv1 > 0) ? (qinv1 / qinv0)^(1 / drivers.step) - 1 : 0.0
                    change = max(change, _set_capital!(mc, r, kb0, qinv0, qe0, drivers.step, g; depreciation=depreciation))
                end
                change < capital_tol && break
                solve!()
            end
        end
        append!(rows, _snapshot_rows(mc, year, _gdp_index(mc, base_data)))
        after_period === nothing || after_period(mc, year, rows)
    end
    finally
        if tight_from > 0
            for (k, v) in env0
                _setenv(k, v)
            end
        end
    end
    return rows
end

function write_path(path, rows)
    open(path, "w") do io
        println(io, "year,region,kb,ke,qinv,qe_capital,pop,income,real_gdp_index,labour_efficiency")
        for row in rows
            println(io, row.year, ",", row.region, ",",
                row.kb, ",", row.ke, ",", row.qinv, ",", row.qe_capital, ",",
                row.pop, ",", row.income, ",", row.real_gdp_index, ",", row.labour_efficiency)
        end
    end
    return path
end
