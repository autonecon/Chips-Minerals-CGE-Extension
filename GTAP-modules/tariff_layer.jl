# Tariff layer: puts route tariffs (such as the US-China tariffs in force in 2025) under a scenario's
# other shocks, in the policy run and, if asked, in the baseline. Off unless attached.
#
# Adds import tariffs on routes from a year on: for each route (source regions S, destination
# regions D) and each of its target rows (first year y, target rate T), every covered good g
# gets the same extra rate a_y, set so that the route's trade-weighted tariff at base trade
# equals T,
#
#     a_y = T_y − Σ_{g,s∈S,d∈D} (tms0 − 1) vcif0 / Σ vcif0,      tms[g,s,d] = tms0[g,s,d] + a_y,
#
# one extra rate for all covered goods, set so the trade-weighted average meets the
# target: weights are base-year imports at world prices (vcif) on the route's covered goods; tms0 the calibrated
# power. A route's rate in a year is that of its latest row at or before the year (rows let
# an annual model take each year's average). The revenue is the importer's
# tariff income (core GTAP: no closure change). Goods in `exclude` keep tms0: the services
# (the targets are merchandise rates) and the critical
# goods, whose routes the caps and fees of RareEarthNest govern (a cap's or fee's wedge sits
# on the same tms/txs, so the two cannot share a flow).
#
# Policy runs from `from`; with `base` = true also the baseline (then the tariffs are part of
# the reference path and must be in the run's BASELINE_KEY). Every year sets tms to tms0 or
# tms0 + a_y on its routes, so a year off restores the data. No equations of its own.

Base.@kwdef struct TariffLayer <: ModelModule
    # (S, D, target, first year); first year 0 = from `from`
    routes::Vector{Tuple{Vector{String},Vector{String},Float64,Int}} = Tuple{Vector{String},Vector{String},Float64,Int}[]
    exclude::Vector{String} = String[]
    from::Int = 2025
    base::Bool = false
end

same_equations(a::TariffLayer, b::TariffLayer) = true   # data only

"""Routes file of TariffLayer: src,dst,target,asof,source[,year] (src/dst: dash lists of regions;
target: the route's trade-weighted tariff as a fraction; year: the first year the row applies,
blank or absent = from the layer's `from`). Returns the routes."""
function tariff_layer_routes(file)
    out = Tuple{Vector{String},Vector{String},Float64,Int}[]
    hdr = true; iy = 0
    for l in eachline(file)
        isempty(strip(l)) && continue
        startswith(l, "#") && continue
        f = strip.(split(l, ","))
        if hdr
            f[1:3] == ["src", "dst", "target"] || error("TariffLayer: $file must start with src,dst,target")
            iy = something(findfirst(==("year"), f), 0)
            hdr = false; continue
        end
        t = parse(Float64, f[3]); 0 <= t < 5 || error("TariffLayer: target $t not a fraction in [0, 5)")
        y = (iy > 0 && length(f) >= iy && !isempty(f[iy])) ? parse(Int, f[iy]) : 0
        push!(out, (String.(split(f[1], "-")), String.(split(f[2], "-")), t, y))
    end
    isempty(out) && error("TariffLayer: no routes in $file")
    out
end

_tl_num(x) = (x isa Number && isfinite(x)) ? Float64(x) : NaN

function extend_model!(h::TariffLayer, mc)
    tms, vcif = mc.data["tms"], mc.data["vcif"]
    comm, regs = string.(names(tms, 1)), string.(names(tms, 2))
    all(in(comm), h.exclude) || error("TariffLayer: exclude names a good not in the model: $(join(setdiff(h.exclude, comm), ", "))")
    ref = Dict{Tuple{String,String,String},Float64}()
    groups = unique([(S, D) for (S, D, _, _) in h.routes])
    cell = Dict{Tuple{String,String,String},Int}()       # flow -> route group
    base = Float64[]
    for (k, (S, D)) in enumerate(groups)
        all(in(regs), [S; D]) || error("TariffLayer: route $(join(S, "-"))->$(join(D, "-")) names a region not in the model")
        isempty(intersect(S, D)) || error("TariffLayer: route $k has a region on both sides")
        num = den = all_ = 0.0
        for g in comm, s in S, d in D
            t0, v0 = _tl_num(tms[g, s, d]), _tl_num(vcif[g, s, d])
            (isfinite(t0) && isfinite(v0) && v0 > 0) || continue
            all_ += v0
            g in h.exclude && continue
            haskey(ref, (g, s, d)) && error("TariffLayer: flow $g $s->$d is on two routes")
            ref[(g, s, d)] = t0; cell[(g, s, d)] = k
            num += (t0 - 1) * v0; den += v0
        end
        den > 0 || error("TariffLayer: route $k has no base trade in covered goods")
        push!(base, num / den)
        println("TariffLayer route $(join(S, "-"))->$(join(D, "-")): covered goods $(round(100 * den / all_, digits=1))% of base trade, base trade-weighted rate on them $(round(100 * num / den, digits=3))%")
    end
    # (group, first year, added rate), sorted by year within a group
    steps = Dict(k => Tuple{Int,Float64}[] for k in eachindex(groups))
    for (S, D, T, y) in h.routes
        k = findfirst(==((S, D)), groups)
        yy = y == 0 ? h.from : y
        yy >= h.from || error("TariffLayer: a row starts in $yy, before the layer's from ($(h.from))")
        any(x -> x[1] == yy, steps[k]) && error("TariffLayer: route $(join(S, "-"))->$(join(D, "-")) has two rows for $yy")
        a = T - base[k]
        a > -1 || error("TariffLayer: route $k would need a negative tariff power")
        push!(steps[k], (yy, a))
        println("TariffLayer route $(join(S, "-"))->$(join(D, "-")) from $yy: target $(round(100 * T, digits=3))%, added $(round(100 * a, digits=3)) points")
    end
    foreach(sort!, values(steps))
    mc.parameters["tl_ref"] = ref
    mc.parameters["tl_cell"] = cell
    mc.parameters["tl_steps"] = steps
    return nothing
end

# the added rate of route group k in a year (0 before its first row)
function _tl_add(steps, k, year)
    st = [a for (y, a) in steps[k] if y <= year]
    isempty(st) ? 0.0 : last(st)
end

_tl_on(h::TariffLayer, year, run) = year != 0 && year >= h.from && (run.phase == :policy || h.base)

function _tl_target(h::TariffLayer, mc, year, on::Bool)
    ref, cell, steps = mc.parameters["tl_ref"], mc.parameters["tl_cell"], mc.parameters["tl_steps"]
    Dict(c => (on ? t0 + _tl_add(steps, cell[c], year) : t0) for (c, t0) in ref)
end

function before_solve!(h::TariffLayer, mc, year, run)
    tms = mc.data["tms"]
    for (c, v) in _tl_target(h, mc, year, _tl_on(h, year, run))
        tms[c...] = v
    end
    return nothing
end

function after_solve!(h::TariffLayer, mc, year, run)
    on = _tl_on(h, year, run)
    tgt = _tl_target(h, mc, year, on)
    gap = maximum(abs(_tl_num(mc.data["tms"][c...]) - v) for (c, v) in tgt)
    # a report row (not a cap: flow = largest gap of tms from its set path, wedge = 1 when on)
    push!(run.reports, (module_name="TariffLayer", year=year, good="tms_gap", flow=gap, cap=NaN, wedge=on ? 1.0 : 0.0, binding=false, eps=NaN, sigm=NaN))
    gap < 1e-9 || error("TariffLayer: tms off the set path by $gap in $year (is tms free in the closure?)")
    return nothing
end

set_closure!(h::TariffLayer, mc, phase::Symbol) = nothing
function detach!(h::TariffLayer, mc)
    haskey(mc.parameters, "tl_ref") || return nothing
    tms = mc.data["tms"]
    for (c, t0) in mc.parameters["tl_ref"]
        tms[c...] = t0
    end
    return nothing
end
