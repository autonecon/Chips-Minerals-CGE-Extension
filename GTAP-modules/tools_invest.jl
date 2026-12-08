# Chipmaking tools out of the Leontief investment bundle.
#
# The core buys every good for investment in fixed shares of real investment (e_qia,
# Leontief): a fall in the tools' supply would cut the whole region's investment. This
# module replaces e_qia, in the regions that buy the tools good, with a two-level nest:
#
#   qia[c, r]  = qinv[r] a[c, r] (ρR / P)^(-σ)      c ≠ tools   (Leontief below, as the core)
#   qia[t, r]  = qinv[r] a[t, r] (ρT / P)^(-σ)      the tools
#   ρT = pia[t, r] / p̄T,   ρR = pR / p̄R,   pR = Σ_{c≠t} α[c, r] pia[c, r] / Σ_{c≠t} α[c, r]
#   P^(1−σ) = θ ρT^(1−σ) + (1 − θ) ρR^(1−σ)       (σ = 1: log P = θ log ρT + (1 − θ) log ρR)
#
# with a = α / γ the core's coefficients, and p̄T, p̄R, θ (the tools' share of investment
# value) the reference's of the same year: the baseline's state in a policy run. In the
# baseline phase σ is 0 (Leontief: the baseline is the core's), and a policy run whose
# prices equal its reference is Leontief too. The core's e_pinv (pinv Σ qia = Σ pia qia)
# holds pinv qinv = spending only while Σ qia = qinv Σα/γ (Leontief); with the nest it is
# replaced by pinv qinv Σα/γ = Σ pia qia (the same equation under
# Leontief), so the savings side (pinv qinv) still matches spending on the goods. The use
# of qinv for the capital stock is the core's: tools bought below
# their Leontief share do not lower the generic stock (the chip-capacity rule carries
# that loss through tools received, RareEarthNest pace_tools_recv).
struct ToolsInvest <: ModelModule
    good::String
    sigma::Float64
end
function ToolsInvest(; good="tol", sigma)
    (isfinite(sigma) && sigma > 0) || error("ToolsInvest: σ must be positive (σ = 0 is the core's Leontief: leave the module out)")
    ToolsInvest(String(good), Float64(sigma))
end

structural(::ToolsInvest) = true
replaces(::ToolsInvest) = (:e_qia, :e_pinv)

const _TI_VARS = ("ti_pr", "ti_pt0", "ti_pr0", "ti_th", "ti_sig")
_ti_num(x) = (x isa Number && isfinite(Float64(x))) ? Float64(x) : NaN

# regions whose investment buys the tools good, and the other goods of their bundle
function _ti_cells(ti, mc)
    m = mc.model; qia = m[:qia]
    comm = string.(collect(mc.sets["comm"])); regs = string.(collect(mc.sets["reg"]))
    ti.good in comm || error("ToolsInvest: $(ti.good) is not a commodity of the model")
    out = Dict{String,Vector{String}}()
    for r in regs
        is_valid(m, qia[ti.good, r]) || continue
        _ti_num(mc.data["qia"][ti.good, r]) > 0 || continue
        rest = [c for c in comm if c != ti.good && is_valid(m, qia[c, r])]
        isempty(rest) && error("ToolsInvest: investment in $r buys only $(ti.good)")
        out[r] = rest
    end
    isempty(out) && error("ToolsInvest: no region's investment buys $(ti.good)")
    out
end

function extend_model!(ti::ToolsInvest, mc)
    m = mc.model
    haskey(object_dictionary(m), :ti_pr) && error("the model already has the tools-investment nest")
    regs = string.(collect(mc.sets["reg"]))
    cells = _ti_cells(ti, mc)
    mc.parameters["ti_cells"] = cells
    qia, pia, qinv, α, γ = m[:qia], m[:pia], m[:qinv], m[:α_qia], m[:γ_qia]
    @variables(m, begin
        ti_pr[regs]
        ti_pt0[regs]
        ti_pr0[regs]
        ti_th[regs]
        ti_sig[regs]
    end)
    delete(m, VariableRef[v[r] for r in regs if !haskey(cells, r) for v in (ti_pr, ti_pt0, ti_pr0, ti_th, ti_sig)])
    t = ti.good
    cons = ConstraintRef[]
    for (r, rest) in cells
        for c in m[:e_qia][r]
            is_valid(m, c) && delete(m, c)
        end
        is_valid(m, m[:e_pinv][r]) && delete(m, m[:e_pinv][r])
        push!(cons, @constraint(m, log(m[:pinv][r] * qinv[r] * sum(α[c, r] for c in [rest; t]) / γ[r]) == log(sum(pia[c, r] * qia[c, r] for c in [rest; t]))))
        σ = ti_sig[r]
        lρT = @expression(m, log(pia[t, r]) - log(ti_pt0[r]))
        lρR = @expression(m, log(ti_pr[r]) - log(ti_pr0[r]))
        # the rest's price: α-weighted mean of its goods' prices
        push!(cons, @constraint(m, log(ti_pr[r] * sum(α[c, r] for c in rest)) == log(sum(α[c, r] * pia[c, r] for c in rest))))
        # the nest's price index P (relative to the reference)
        lP = if ti.sigma == 1
            @expression(m, ti_th[r] * lρT + (1 - ti_th[r]) * lρR)
        else
            @expression(m, log(ti_th[r] * exp((1 - σ) * lρT) + (1 - ti_th[r]) * exp((1 - σ) * lρR)) / (1 - σ))
        end
        for c in rest
            push!(cons, @constraint(m, log(qia[c, r]) == log(qinv[r] * α[c, r] / γ[r]) - σ * (lρR - lP)))
        end
        push!(cons, @constraint(m, log(qia[t, r]) == log(qinv[r] * α[t, r] / γ[r]) - σ * (lρT - lP)))
    end
    m[:e_tools_invest] = cons
    mc.lower["ti_pr"] = 1e-14
    delete!(mc.data, "ti_pr")
    ensure_data!(ti, mc)
    set_closure!(ti, mc, :baseline)
    return nothing
end

# reference values from a state (a dict of data arrays): the tools' price, the rest's
# price and the tools' share of investment value, by region
function _ti_ref(ti, mc, d)
    cells = mc.parameters["ti_cells"]; t = ti.good
    out = Dict{String,NTuple{3,Float64}}()
    for (r, rest) in cells
        a = [_ti_num(d["α_qia"][c, r]) for c in rest]
        pr = sum(a[i] * _ti_num(d["pia"][c, r]) for (i, c) in enumerate(rest)) / sum(a)
        vt = _ti_num(d["pia"][t, r]) * _ti_num(d["qia"][t, r])
        vall = vt + sum(_ti_num(d["pia"][c, r]) * _ti_num(d["qia"][c, r]) for c in rest)
        out[r] = (_ti_num(d["pia"][t, r]), pr, vt / vall)
        all(x -> isfinite(x) && x > 0, out[r]) || error("ToolsInvest: bad reference in $r: $(out[r])")
    end
    out
end

function _ti_set!(ti, mc, refs, σ)
    regs = string.(collect(mc.sets["reg"]))
    blank() = NamedArray(fill(NaN, length(regs)), (regs,))
    pt0, pr0, th, sg = blank(), blank(), blank(), blank()
    for (r, (a, b, c)) in refs
        pt0[r] = a; pr0[r] = b; th[r] = c; sg[r] = σ
    end
    mc.data["ti_pt0"] = pt0; mc.data["ti_pr0"] = pr0; mc.data["ti_th"] = th; mc.data["ti_sig"] = sg
    return nothing
end

function ensure_data!(ti::ToolsInvest, mc)
    haskey(mc.data, "ti_pr") && return nothing
    regs = string.(collect(mc.sets["reg"]))
    refs = _ti_ref(ti, mc, mc.data)
    pr = NamedArray(fill(NaN, length(regs)), (regs,))
    for (r, x) in refs
        pr[r] = x[2]
    end
    mc.data["ti_pr"] = pr
    _ti_set!(ti, mc, refs, 0.0)   # Leontief until a policy year sets σ
    return nothing
end

function set_closure!(::ToolsInvest, mc, phase::Symbol)
    regs = string.(collect(mc.sets["reg"]))
    mc.fixed["ti_pr"] = NamedArray(falses(length(regs)), (regs,))
    for k in ("ti_pt0", "ti_pr0", "ti_th", "ti_sig")
        mc.fixed[k] = NamedArray(trues(length(regs)), (regs,))
    end
    return nothing
end

detach!(::ToolsInvest, mc) = (foreach(k -> delete!(mc.data, k), _TI_VARS); delete!(mc.parameters, "ti_cells"); nothing)

# Each year: in a policy year, the reference is the baseline's state of that year and σ the
# module's; otherwise (baseline, year 0) the nest is Leontief (σ = 0) around the current data.
function before_solve!(ti::ToolsInvest, mc, year, run)
    ensure_data!(ti, mc)
    if run.phase == :policy && year != 0 && haskey((run.baseline === nothing ? run : run.baseline).states, year)
        _ti_set!(ti, mc, _ti_ref(ti, mc, reference_state(run, year)), ti.sigma)
    else
        _ti_set!(ti, mc, _ti_ref(ti, mc, mc.data), 0.0)
    end
    # a start value for the rest's price consistent with the data
    for (r, x) in _ti_ref(ti, mc, mc.data)
        mc.data["ti_pr"][r] = x[2]
    end
    return nothing
end
