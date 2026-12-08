# Sticky real wages, after Dixon and Rimmer (2002, section 24) as used in
# GTAP-MVH (Dixon, Rimmer and Tran, 2019, section 2.5).
#
# In a policy run the real wage of each labour type deviates from its
# baseline path, and that deviation grows with the employment deviation:
#
#     W_t / W_t^F - 1 = (W_t-1 / W_t-1^F - 1) + alpha * (E_t / E_t^F - L_t / L_t^F) + SHIFT
#
# W is the real wage (the factor market price pe over the private consumption price ppriv),
# E employment (qe), L labour supply, and ^F the baseline. SHIFT is
# endogenous in the baseline, where employment is fixed at the SSP labour
# force, and zero in a policy run, where employment is endogenous. A shock
# first moves employment; the wage then adjusts until employment is back on
# its labour-supply path. Dixon and Rimmer choose alpha so that the employment
# effect has largely gone after about five years.
#
# Labour supply follows its baseline (L_t / L_t^F = 1) unless `switching` is
# above 0. Then workers move slowly between labour types (occupations), a
# simplified form of Dixon and Rimmer's (2003) labour-supply specification for
# MONASH: each year a share q (`switching`: entrants, leavers and job
# changers) chooses an occupation, leaning towards those whose real wage was
# above its baseline last year, with response eta:
#
#     L_t / L_t^F - 1 = (1 - q) (L_t-1 / L_t-1^F - 1) + q ((W_t-1 / W_t-1^F)^eta / M_t - 1)
#
# M_t makes the occupations of each region add up to its labour force (the
# baseline's, sum_o L_o^F). Choosing on last year's wages is a modelling
# assumption, so the supply deviation is set before each year's solve. With
# q = 0 the module is the plain sticky-wage rule.
#
# Two optional extensions (both 0 by default, which leaves the rule above as is)
# let the labour force itself move, for structural unemployment:
#
# Participation (`participation` = epsilon): the labour force of each
# occupation responds to that occupation's real-wage deviation last year (the
# real wage W of the rule, the factor market price pe over ppriv, before
# factor income tax tinc; the same as after tax while tinc is not shocked):
#
#     P_t = (1 + W_t-1 / W_t-1^F - 1)^epsilon - 1
#
# By occupation, so a fall in low-wage pay is not hidden by a rise in
# high-wage pay. It responds to wages only (no separate income or wealth
# effect; assumed). Chetty et al. (2011) put steady-state extensive-margin
# (participation) elasticities at about 0.25; the central value is assumed.
#
# Hysteresis (`hysteresis` = h, a yearly share between 0 and 1; `hysteresis_decay`
# = delta, default 0): when employment is below the supply path, the path
# drifts towards employment, so part of a lasting job loss becomes a lasting
# loss of workers (Blanchard and Summers, 1986). One way only (a job gain does
# not raise the labour force), with optional decay back
# to the SSP path:
#
#     H_t = (1 - delta) H_t-1 + h min(0, E_t-1 / E_t-1^F - L_t-1 / L_t-1^F)
#
# With `hysteresis_rejoin` = true, a recovery in jobs pulls those who left
# back in at the same rate, but never above the SSP path:
#
#     H_t = min(0, (1 - delta) H_t-1 + h (E_t-1 / E_t-1^F - L_t-1 / L_t-1^F))
#
# Both move wages, and so any result that depends on them. With either on,
# the run stops if an occupation's supply falls more than 30% below its
# baseline or is not finite (a guard, assumed; not applied to switching alone).
#
# Wage curve (`wage_curve` = beta > 0, off at 0; `natural_rate` = each
# region's normal unemployment rate in %; scenarios/ai_economy sets the 2015-19
# average): structural unemployment. In the long run lower pay goes with a
# higher jobless rate, ln w = -beta ln u (Blanchflower and Oswald, 1994; beta
# about 0.1; the meta-analysis value 0.07, Nijkamp and Poot, 2005, gives MORE
# unemployment per wage fall, the high case; 0.2 is a low case, assumed). In
# levels a 1% lower wage adds about u0/beta points (0.44 points in the US at
# u0 4.4% and beta 0.1). The curve is estimated across regions and years, so
# reading it as a causal response is an identifying assumption (Card, 1995;
# Blanchard and Katz, 1997). From last year's real-wage deviation (the
# region's average, occupations weighted by base-year wage units, as qe; or
# each occupation's own with `wage_curve_by_occupation`, an exploratory
# option: large occupational wage falls hit the cap) the region's
# jobless rate the wage rule steers to is
#
#     u*_t = min(0.3, max(lo, u0 (1 + w_t-1)^(-1/beta))),  lo = min(u0, max(u0/2, 0.02))
#
# (the cap and floor are assumed; the report flags the years they bind). In
# regional mode the extra jobless are spread evenly across occupations (every
# occupation gets the same J). The effect lasts as long as pay stays lower:
# there is no fading of the reference wage or productivity adjustment, so this
# is an upper bound on persistence (Ball and Moffitt, 2001).
#
# and the rule steers employment to L (1 - u*) / (1 - u0) instead of L:
#
#     W_t / W_t^F - 1 = (W_t-1 / W_t-1^F - 1)
#                       + alpha (E_t / E_t^F - (1 + S_t)(1 + J_t)) + SHIFT,
#     J_t = (1 - u*_t) / (1 - u0) - 1
#
# so where AI lowers pay a jobless gap above the normal rate lasts as long as
# pay stays lower (it can also fall below normal where pay rises). The
# baseline keeps u0 (J = 0). Labour supply (below) is unchanged by J: the
# extra jobless are unemployed, not out of the labour force. Hysteresis
# (below) measures its gap against the wage rule's target (1 + S)(1 + J), so
# the structural gap is not also turned into labour-force exit.
#
# Skill loss (`skill_return` = r in (0, 1], default 1; `skill_decay` = d, a
# yearly share, default 0; both need switching).
# Two parts, each off at its default:
#
# Slow return (r < 1): moving back into an occupation is slower than leaving
# it. This year's switching step of an occupation, D = q (target - S_t-1), is
# cut to r D when it is a rise (D > 0) and the occupation is below its
# baseline (S_t-1 < 0): retraining, lost networks and employers' doubts about
# returners (assumed form). So that switching still only moves people between
# occupations, the falls elsewhere in the region are cut in proportion by the
# amount the rises were cut (people who do not move back stay where they are).
#
# Skills decay while unused (d > 0): each occupation keeps a pool B of people
# who left it (share of its baseline supply; raised by each fall D < 0) and
# the skill they still hold, K (the same units at full skill, 1 per person on
# leaving). Each year away the pool's skill falls by a share d, K_t = (1 - d)
# K_t-1. When the occupation's supply rises (D > 0), returners come from the
# pool first, each bringing its average skill K / B; the shortfall
# D_ret (1 - K / B) is a lasting loss of the occupation's effective labour,
# Z_t = Z_t-1 + D_ret (1 - K/B). Entrants beyond the pool come at full skill.
# The labour supplied to the model (qe, in efficiency units, as in the core)
# is then S_t - Z_t: returners' hours still leave the occupation they came
# from, but they bring fewer efficiency units back (an earnings-loss view of
# returners: Jacobson, LaLonde and Sullivan, 1993; skill depreciation out of
# work: Edin and Gustavsson, 2008). Two optional settings,
# both 0 by default: the loss
# fades as returners relearn and are replaced, Z_t = (1 - z) Z_t-1 + ..., at
# `skill_recovery` = z a year; and the pool shrinks as its members retire or
# settle for good, B and K both fall by `pool_exit` = x a year. `pool_exit_by`
# (occupation => x) sets x for named occupations, for example from BLS
# labour-force exit rates (built outside the model); the rest
# use `pool_exit`. With z = 0 the
# loss does not recover over the horizon (an upper bound on persistence). The
# guard below (-30%) applies when skill loss is on.
#
# The labour supply of each occupation is then
#
#     L_t / L_t^F = (1 + P_t) (1 + S_t - Z_t) (1 + H_t)
#
# (Z = 0 without skill decay) where S_t is the switching deviation above (which adds to zero across
# occupations against the baseline weights, so with P or H on it reshuffles
# the moved labour force only approximately). With both off this is the
# plain or switching rule. Both use last year's values, so supply is set before each
# year's solve.

struct StickyWages <: ModelModule
    alpha::Float64
    switching::Float64
    eta::Float64
    participation::Float64
    hysteresis::Float64
    hysteresis_decay::Float64
    hysteresis_rejoin::Bool
    wage_curve::Float64
    natural_rate::Dict{String,Float64}
    wage_curve_by_occupation::Bool
    skill_return::Float64
    skill_decay::Float64
    skill_recovery::Float64
    pool_exit::Float64
    pool_exit_by::Dict{String,Float64}
end
function StickyWages(; alpha=0.5, switching=0.0, eta=1.0, participation=0.0, hysteresis=0.0, hysteresis_decay=0.0, hysteresis_rejoin=false,
        wage_curve=0.0, natural_rate=Dict{String,Float64}(), wage_curve_by_occupation=false, skill_return=1.0, skill_decay=0.0,
        skill_recovery=0.0, pool_exit=0.0, pool_exit_by=Dict{String,Float64}())
    0 <= switching <= 1 || error("switching is a yearly share between 0 and 1")
    eta >= 0 || error("eta must not be negative")
    participation >= 0 || error("participation (elasticity of the labour force to the real wage) must not be negative")
    0 <= hysteresis <= 1 || error("hysteresis is a yearly share between 0 and 1")
    0 <= hysteresis_decay <= 1 || error("hysteresis_decay is a yearly share between 0 and 1")
    0 < skill_return <= 1 || error("skill_return (speed of moving back into an occupation, relative to leaving) must be in (0, 1]")
    0 <= skill_decay < 1 || error("skill_decay is a yearly share in [0, 1)")
    0 <= skill_recovery < 1 || error("skill_recovery is a yearly share in [0, 1)")
    0 <= pool_exit < 1 || error("pool_exit is a yearly share in [0, 1)")
    all(x -> 0 <= x < 1, values(pool_exit_by)) || error("pool_exit_by values are yearly shares in [0, 1)")
    (skill_recovery > 0 || pool_exit > 0 || any(>(0), values(pool_exit_by))) && skill_decay == 0 && error("skill_recovery, pool_exit and pool_exit_by act on the skill-decay pool: set skill_decay above 0")
    (skill_return < 1 || skill_decay > 0) && switching == 0 && error("skill_return and skill_decay act on occupational switching: set switching above 0")
    StickyWages(Float64(alpha), Float64(switching), Float64(eta), Float64(participation), Float64(hysteresis), Float64(hysteresis_decay), Bool(hysteresis_rejoin),
        _sw_check_wage_curve(Float64(wage_curve), natural_rate)..., Bool(wage_curve_by_occupation), Float64(skill_return), Float64(skill_decay),
        Float64(skill_recovery), Float64(pool_exit), Dict{String,Float64}(string(k) => Float64(v) for (k, v) in pool_exit_by))
end
_sw_pool_exit(sw::StickyWages, e) = get(sw.pool_exit_by, e, sw.pool_exit)
function _sw_check_wage_curve(beta, u0)
    beta >= 0 || error("wage_curve (beta) must not be negative")
    beta > 0 && isempty(u0) && error("wage_curve needs natural_rate: each region's unemployment rate in %")
    all(v -> 0 < v < 30, values(u0)) || error("natural_rate must be between 0 and 30 (%) in every region")
    beta, Dict{String,Float64}(string(k) => Float64(v) for (k, v) in u0)
end
_sw_moves_supply(sw::StickyWages) = sw.switching > 0 || sw.participation > 0 || sw.hysteresis > 0
_sw_skill(sw::StickyWages) = sw.skill_return < 1 || sw.skill_decay > 0

# Variables, by labour type and region:
#   sw_wreal  real wage, pe / ppriv
#   sw_wF     baseline real wage this year        (held fixed)
#   sw_eF     baseline employment this year       (held fixed)
#   sw_dlag   last year's real-wage deviation     (held fixed)
#   sw_shift  SHIFT: endogenous in the baseline, 0 in a policy run
#   sw_sdev   labour-supply deviation L_t / L_t^F - 1 (held fixed; 0 unless
#             switching, participation or hysteresis is on)
#   sw_jdev   wage curve only: J_t, the employment target's gap below supply
#             (held fixed; 0 in the baseline)
const _SW_PARAMS = ("sw_wF", "sw_eF", "sw_dlag", "sw_sdev")

_sw_real_wage(d, e, r) = Float64(d["pe"][e, r]) / Float64(d["ppriv"][r])

function extend_model!(sw::StickyWages, mc)
    m = mc.model
    haskey(object_dictionary(m), :sw_wreal) && error("the model already has sticky-wage equations")
    labour = labour_endowments(mc)
    regs = string.(collect(mc.sets["reg"]))
    pe, ppriv, qe = m[:pe], m[:ppriv], m[:qe]
    alpha = sw.alpha
    @variables(m, begin
        sw_wreal[labour, regs]
        sw_wF[labour, regs]
        sw_eF[labour, regs]
        sw_dlag[labour, regs]
        sw_shift[labour, regs]
        sw_sdev[labour, regs]
    end)
    @constraint(m, e_sw_wreal[e=labour, r=regs], log(sw_wreal[e, r]) == log(pe[e, r]) - log(ppriv[r]))
    if sw.wage_curve > 0
        missing_r = setdiff(regs, keys(sw.natural_rate))
        isempty(missing_r) || error("wage_curve: no natural_rate for ", join(missing_r, ", "))
        @variable(m, sw_jdev[labour, regs])
        @constraint(m, e_sw_rule[e=labour, r=regs], sw_wreal[e, r] == sw_wF[e, r] * (1 + sw_dlag[e, r] +
            alpha * (qe[e, r] / sw_eF[e, r] - (1 + sw_sdev[e, r]) * (1 + sw_jdev[e, r])) + sw_shift[e, r]))
    else
        @constraint(m, e_sw_rule[e=labour, r=regs], sw_wreal[e, r] == sw_wF[e, r] * (1 + sw_dlag[e, r] + alpha * (qe[e, r] / sw_eF[e, r] - 1 - sw_sdev[e, r]) + sw_shift[e, r]))
    end
    ensure_data!(sw, mc)
    mc.lower["sw_wreal"] = 1e-8
    mc.lower["sw_wF"] = 1e-8
    mc.lower["sw_eF"] = 1e-14
    for k in ("sw_wreal", "sw_wF", "sw_eF", "sw_dlag", "sw_shift", "sw_sdev", (sw.wage_curve > 0 ? ("sw_jdev",) : ())...)
        mc.fixed[k] = NamedArray(falses(length(labour), length(regs)), (labour, regs))
    end
    set_closure!(sw, mc, :baseline)
    return nothing
end

# Starting values from the current solution for any sticky-wage data missing,
# for example after mc.data was reset to data saved before the module was attached.
function ensure_data!(sw::StickyWages, mc)
    if sw.wage_curve > 0 && haskey(mc.data, "sw_shift") && !haskey(mc.data, "sw_jdev")
        mc.data["sw_jdev"] = zero(mc.data["sw_shift"])
    end
    if haskey(mc.data, "sw_wreal") && haskey(mc.data, "sw_shift")
        # Data with no supply deviation (sw_sdev): start it at zero.
        haskey(mc.data, "sw_sdev") || (mc.data["sw_sdev"] = zero(mc.data["sw_shift"]))
        return nothing
    end
    labour = labour_endowments(mc)
    regs = string.(collect(mc.sets["reg"]))
    blank() = NamedArray(zeros(length(labour), length(regs)), (labour, regs))
    w, en = blank(), blank()
    for e in labour, r in regs
        q = Float64(mc.data["qe"][e, r])
        (isfinite(q) && q > 0) || error("labour $e in $r has no employment; sticky wages need every labour type in every region")
        w[e, r] = _sw_real_wage(mc.data, e, r)
        en[e, r] = q
    end
    mc.data["sw_wreal"] = copy(w)
    mc.data["sw_wF"] = copy(w)
    mc.data["sw_eF"] = copy(en)
    mc.data["sw_dlag"] = blank()
    mc.data["sw_shift"] = blank()
    mc.data["sw_sdev"] = blank()
    sw.wage_curve > 0 && (mc.data["sw_jdev"] = blank())
    return nothing
end

function set_closure!(sw::StickyWages, mc, phase::Symbol)
    labour = labour_endowments(mc)
    for k in _SW_PARAMS
        mc.fixed[k] .= true
    end
    sw.wage_curve > 0 && (mc.fixed["sw_jdev"] .= true)
    mc.fixed["sw_wreal"] .= false
    policy = phase == :policy
    # Baseline: employment is the SSP labour force and SHIFT absorbs the rule.
    # Policy: SHIFT is zero and employment follows labour demand.
    mc.fixed["sw_shift"] .= policy
    policy && (mc.data["sw_shift"] .= 0.0)
    for e in labour, r in names(mc.fixed["qe"])[2]
        mc.fixed["qe"][e, r] = !policy
    end
    return nothing
end

function before_solve!(sw::StickyWages, mc, year, run::ModelRun)
    ensure_data!(sw, mc)
    labour = labour_endowments(mc)
    regs = string.(collect(mc.sets["reg"]))
    if run.phase != :policy
        # Keep the fixed terms near the current solution so SHIFT stays small.
        for e in labour, r in regs
            mc.data["sw_wF"][e, r] = _sw_real_wage(mc.data, e, r)
            mc.data["sw_eF"][e, r] = Float64(mc.data["qe"][e, r])
            mc.data["sw_dlag"][e, r] = 0.0
            mc.data["sw_sdev"][e, r] = 0.0
            sw.wage_curve > 0 && (mc.data["sw_jdev"][e, r] = 0.0)
        end
        return
    end
    ref = reference_state(run, year)
    # The switching share q is a rate per year: refuse steps longer than one year.
    if _sw_moves_supply(sw) && run.baseline !== nothing
        earlier = filter(y -> y < year, collect(keys(run.baseline.states)))
        isempty(earlier) || year - maximum(earlier) == 1 ||
            error("StickyWages switching, participation and hysteresis need annual steps; this run steps from $(maximum(earlier)) to $year")
    end
    dev = get!(run.store, :sw_deviation, Dict{Tuple{String,String},Float64}())
    sdev = _sw_supply!(sw, run, ref, labour, regs, dev)
    jdev = _sw_wage_curve!(sw, run, ref, labour, regs, dev)
    for e in labour, r in regs
        wF = _sw_real_wage(ref, e, r)
        eF = Float64(ref["qe"][e, r])
        d = get(dev, (e, r), 0.0)
        mc.data["sw_wF"][e, r] = wF
        mc.data["sw_eF"][e, r] = eF
        mc.data["sw_dlag"][e, r] = d
        mc.data["sw_sdev"][e, r] = sdev[(e, r)]
        J = get(jdev, (e, r), 0.0)
        sw.wage_curve > 0 && (mc.data["sw_jdev"][e, r] = J)
        mc.data["sw_wreal"][e, r] = wF * (1 + d)
        mc.data["qe"][e, r] = eF * (1 + sdev[(e, r)]) * (1 + J)
    end
end

# This year's labour-supply deviation of each labour type, from last year's
# values (all 0 in the first policy year): switching S (adds to zero across a
# region's occupations against this year's baseline), participation P (by
# occupation, on its own real wage) and hysteresis H (by occupation); see the header.
function _sw_supply!(sw::StickyWages, run::ModelRun, ref, labour, regs, wdev)
    last = get!(run.store, :sw_switch, Dict{Tuple{String,String},Float64}())
    hyst = get!(run.store, :sw_hyst, Dict{Tuple{String,String},Float64}())
    edev = get(run.store, :sw_edev, Dict{Tuple{String,String},Float64}())
    slast = get(run.store, :sw_supply, Dict{Tuple{String,String},Float64}())
    jlast = get(run.store, :sw_jlast, Dict{Tuple{String,String},Float64}())
    q, η, ε, h, δ = sw.switching, sw.eta, sw.participation, sw.hysteresis, sw.hysteresis_decay
    # Skill loss (header): pool B, its skill K and the lasting loss Z, by occupation.
    pool = get!(run.store, :sw_pool, Dict{Tuple{String,String},Float64}())
    pskill = get!(run.store, :sw_pool_skill, Dict{Tuple{String,String},Float64}())
    zloss = get!(run.store, :sw_skill_loss, Dict{Tuple{String,String},Float64}())
    bad = setdiff(keys(sw.pool_exit_by), labour)
    isempty(bad) || error("pool_exit_by names labour type(s) not in the model: $(join(sort(collect(bad)), ", "))")
    S = Dict{Tuple{String,String},Float64}()
    out = Dict{Tuple{String,String},Float64}()
    part = Dict{Tuple{String,String},Float64}()
    for r in regs
        LF = Dict(e => Float64(ref["qe"][e, r]) for e in labour)
        tot = sum(values(LF))
        if q == 0
            foreach(e -> S[(e, r)] = 0.0, labour)
        else
            x = Dict(e => (1 + get(wdev, (e, r), 0.0))^η for e in labour)
            M = sum(LF[e] * x[e] for e in labour) / tot
            if !_sw_skill(sw)
                for e in labour
                    S[(e, r)] = (1 - q) * get(last, (e, r), 0.0) + q * (x[e] / M - 1)
                end
            else
                # Steps D = q (target - S_t-1), the same as (1 - q) S_t-1 + q target.
                S0 = Dict(e => get(last, (e, r), 0.0) for e in labour)
                D = Dict(e => q * (x[e] / M - 1 - S0[e]) for e in labour)
                if sw.skill_return < 1
                    cut = 0.0
                    for e in labour
                        if D[e] > 0 && S0[e] < 0
                            cut += LF[e] * (1 - sw.skill_return) * D[e]
                            D[e] *= sw.skill_return
                        end
                    end
                    fall = sum(LF[e] * -D[e] for e in labour if D[e] < 0; init=0.0)
                    if cut > 0 && fall > 0
                        k = max(0.0, 1 - cut / fall)
                        foreach(e -> D[e] < 0 && (D[e] *= k), labour)
                    end
                end
                foreach(e -> S[(e, r)] = S0[e] + D[e], labour)
            end
            # Last year's deviations were weighted by last year's baseline, so
            # when the baseline mix of occupations changes they no longer add up
            # to zero against this year's. Take the same small amount off every
            # occupation so this year's do (an implementation choice, assumed; 0
            # when the baseline mix is constant).
            drift = sum(LF[e] * S[(e, r)] for e in labour) / tot
            foreach(e -> S[(e, r)] -= drift, labour)
            # Skills decay while unused: the pool's skill falls, leavers join the
            # pool, returners draw on it at its average skill (header).
            if sw.skill_decay > 0
                for e in labour
                    c = (e, r)
                    # Pool exit (x) on B and K, skill decay (d) on K, recovery (z) on Z: last year's values first.
                    x = _sw_pool_exit(sw, e)
                    B = (1 - x) * get(pool, c, 0.0)
                    K = (1 - x) * (1 - sw.skill_decay) * get(pskill, c, 0.0)
                    Z = (1 - sw.skill_recovery) * get(zloss, c, 0.0)
                    Dc = S[c] - get(last, c, 0.0)
                    if Dc < 0
                        B += -Dc; K += -Dc
                    elseif Dc > 0 && B > 0
                        ret = min(Dc, B); k = K / B
                        Z += ret * (1 - k); B -= ret; K -= ret * k
                    end
                    pool[c], pskill[c], zloss[c] = B, max(K, 0.0), Z
                end
            end
        end
        for e in labour
            P = ε == 0 ? 0.0 : (1 + get(wdev, (e, r), 0.0))^ε - 1
            part[(e, r)] = P
            if h > 0
                # last year's gap against the wage rule's target (1 + S)(1 + J)
                # (with the wage curve off this is exactly last year's supply gap)
                tgt = sw.wage_curve > 0 ? (1 + get(slast, (e, r), 0.0)) * (1 + get(jlast, (e, r), 0.0)) - 1 : get(slast, (e, r), 0.0)
                gap = get(edev, (e, r), 0.0) - tgt
                H0 = (1 - δ) * get(hyst, (e, r), 0.0)
                hyst[(e, r)] = sw.hysteresis_rejoin ? min(0.0, H0 + h * gap) : H0 + h * min(0.0, gap)
            end
            out[(e, r)] = (1 + P) * (1 + S[(e, r)] - get(zloss, (e, r), 0.0)) * (1 + get(hyst, (e, r), 0.0)) - 1
            if ε > 0 || h > 0 || _sw_skill(sw)
                v = out[(e, r)]
                (isfinite(v) && v >= -0.3) || error("StickyWages: labour supply of $e in $r is $(round(100 * v, digits=1))% off baseline (participation/hysteresis/skill-loss guard at -30%, or not finite)")
            end
        end
    end
    run.store[:sw_switch] = S
    run.store[:sw_supply] = out
    run.store[:sw_participation] = part
    return out
end

# Wage curve: this year's employment-target gap J by labour type, from last
# year's real-wage deviation (0 in the first policy year); see the header.
function _sw_wage_curve!(sw::StickyWages, run::ModelRun, ref, labour, regs, wdev)
    out = Dict{Tuple{String,String},Float64}()
    sw.wage_curve > 0 || return out
    ustar = Dict{Tuple{String,String},Float64}()
    bound = Dict{Tuple{String,String},Int}()
    for r in regs
        u0 = sw.natural_rate[r] / 100
        LF = Dict(e => Float64(ref["qe"][e, r]) for e in labour)
        wbar = sum(LF[e] * get(wdev, (e, r), 0.0) for e in labour) / sum(values(LF))
        for e in labour
            w = sw.wage_curve_by_occupation ? get(wdev, (e, r), 0.0) : wbar
            (isfinite(w) && w > -1) || error("StickyWages wage curve: real-wage deviation of $e in $r is $w; not a valid solve")
            lo = min(u0, max(u0 / 2, 0.02))
            raw = u0 * (1 + w)^(-1 / sw.wage_curve)
            u = min(0.3, max(lo, raw))
            ustar[(e, r)] = u
            bound[(e, r)] = raw > 0.3 ? 1 : raw < lo ? -1 : 0
            out[(e, r)] = (1 - u) / (1 - u0) - 1
        end
    end
    run.store[:sw_ustar] = ustar
    run.store[:sw_ubound] = bound
    run.store[:sw_jlast] = out
    return out
end

function after_solve!(::StickyWages, mc, year, run::ModelRun)
    run.phase == :policy || return
    ref = reference_state(run, year)
    dev = run.store[:sw_deviation]
    edevs = get!(run.store, :sw_edev, Dict{Tuple{String,String},Float64}())
    part = get(run.store, :sw_participation, Dict{Tuple{String,String},Float64}())
    hyst = get(run.store, :sw_hyst, Dict{Tuple{String,String},Float64}())
    ustar = get(run.store, :sw_ustar, Dict{Tuple{String,String},Float64}())
    ubound = get(run.store, :sw_ubound, Dict{Tuple{String,String},Int}())
    for e in labour_endowments(mc), r in string.(collect(mc.sets["reg"]))
        wdev = Float64(mc.data["sw_wreal"][e, r]) / _sw_real_wage(ref, e, r) - 1
        edev = Float64(mc.data["qe"][e, r]) / Float64(ref["qe"][e, r]) - 1
        dev[(e, r)] = wdev
        edevs[(e, r)] = edev
        sdev = Float64(mc.data["sw_sdev"][e, r])
        push!(run.reports, (year=year, region=r, labour=e, real_wage_dev=wdev, employment_dev=edev, supply_dev=sdev,
            participation_dev=get(part, (e, r), 0.0), hysteresis_dev=get(hyst, (e, r), 0.0),
            natural_rate_target=get(ustar, (e, r), NaN), wage_curve_bound=get(ubound, (e, r), 0),
            switching_dev=get(get(run.store, :sw_switch, Dict()), (e, r), 0.0), skill_loss=get(get(run.store, :sw_skill_loss, Dict()), (e, r), 0.0),
            return_pool=get(get(run.store, :sw_pool, Dict()), (e, r), 0.0), pool_skill=get(get(run.store, :sw_pool_skill, Dict()), (e, r), 0.0)))
    end
end

"""Write the sticky-wage report of a policy run: real wage and employment, % off baseline."""
function write_labour_report(path, run::ModelRun)
    open(path, "w") do io
        println(io, "year,region,labour,real_wage_pct,employment_pct,supply_pct,participation_pct,hysteresis_pct,target_jobless_rate_level_pct,wage_curve_bound,skill_loss_pct,return_pool_pct")
        for x in run.reports
            haskey(x, :employment_dev) || continue
            println(io, x.year, ",", x.region, ",", x.labour, ",", round(100 * x.real_wage_dev, digits=4), ",", round(100 * x.employment_dev, digits=4), ",", round(100 * get(x, :supply_dev, 0.0), digits=4), ",",
                round(100 * get(x, :participation_dev, 0.0), digits=4), ",", round(100 * get(x, :hysteresis_dev, 0.0), digits=4), ",",
                (isfinite(get(x, :natural_rate_target, NaN)) ? round(100 * x.natural_rate_target, digits=4) : ""), ",",
                (isfinite(get(x, :natural_rate_target, NaN)) ? get(x, :wage_curve_bound, 0) : ""), ",",
                round(100 * get(x, :skill_loss, 0.0), digits=4), ",", round(100 * get(x, :return_pool, 0.0), digits=4))
        end
    end
    return path
end
