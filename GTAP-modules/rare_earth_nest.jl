# Critical-goods block (module RareEarthNest). It started as a nest for rare earths and
# magnets, which the numbered description below uses as its example, and it carries every
# critical good of the model: the seven minerals, the three chip goods and chipmaking
# tools. It holds the buyer nests, the caps and their price wedges, chip capacity and its
# ceiling, China's capacity path, learning, tools and targeted refusals
# (docs/EQUATIONS.md gives the equations and the function that holds each).
# Buyers' ε by year: re_eps, re_epsg (values in docs/PARAMETERS.md). Needs the data split
# of rare_earths_data.jl (commodities and activities ree and mag, dependent parts a_re).
#
# 1. Buyer nest (one per buying activity). Each activity that buys rare earths or
#    magnets gets
#        intermediates  CES(ε_t)    (qint, pint, with the core's shifter γ_qfa)
#        ├─ ree, mag
#        └─ the rest    CES(ESUBC)  (re_qrest, re_prest)
#    in place of the core's single intermediate nest. Each input still splits into
#    domestic and imported as in the core. Activities in `content` (the magnet makers)
#    have ε = 0: a magnet's rare-earth content is fixed.
# 2. Sourcing. The imports of ree and mag by source use σM_t, which rises over time
#    (Boehm, Levchenko and Pandalai-Nayar 2023), in place of the core's fixed ESUBM.
# 3. China's cap. One cap per good on the source's total exports to the destinations
#    `to`, pooled across them:
#        Σ_d qxs[g, src, d] ≤ cap_g,   λ_g ≥ 1,   (λ_g − 1)(cap_g − Σ_d qxs) = 0
#    λ_g multiplies the export tax power on those flows (txs = txs_base λ_g), so the
#    rent goes to the source as export-tax revenue, as Grant, Hertel and Rutherford
#    (2008, eqs. 4-5) treat a tariff quota with the rent paid to the exporter. The
#    complementarity is written as a smoothed Fischer-Burmeister equation in logs,
#        a + b − sqrt(a² + b² + μ²) = 0,   a = log λ, b = log cap − log Σ_d qxs,
#    so one closure covers a slack and a binding cap (Fischer 1992). With no cap the
#    cap is 1000 times the base flow and λ − 1 is below 1e-9; in the years before a
#    cut starts it is 1.65 times the flow (before_solve!).
#    Caps by destination group (`blocks`): each block (name, good, destinations,
#    cut) has its own cap, λ and complementarity over its flows, so one good can face
#    a deep cut to some buyers and a mild one to the rest (China's No. 18 controls on
#    heavy rare earths to Japan and the US, on top of a general cut). A flow sits in
#    at most one block. With no blocks there is one block per good, named after the
#    good, over `to` at `cut`.
#    A block can pool several exporters (`block_sources`, block name => sources): the
#    cap then holds their flows of the good to the block's destinations together, with
#    one λ on all of them (e.g. allied controls on chip sales to China).
#    cap_g = keep_t × the baseline flow of that year, keep_t = 1 − cut × phase(t):
#    phase-in `phase_in` years from `start` (1/3, 2/3, full for 3).
#    `cut_goods` limits the cut to some of the goods (e.g. ree
#    alone for China's 2010 quota); the others keep the open cap in every year.
# 4. Capacity. In a policy run the natural resources of ree and mag (their capacity,
#    rare_earths_data.jl) stay at the baseline's level in each year: GTAP-RD's supply
#    curves leave them out (upper-bound loss, scope). The capacity qesf of these cells
#    is endogenous and set by the module's own equation,
#        log qesf − log re_cq = re_ck (log(pes/ppriv) − re_cl),
#    which in a baseline run is GTAP-RD's natural-resource supply curve against the
#    calibrated base (re_ck = the run's GtapRD supply elasticity), solved with the model
#    because GTAP-RD's outer supply loop oscillates for these small, linked cells; in a
#    policy or static run re_ck = 0 and re_cq is the baseline's capacity of the year.
#    A shock to these cells' capacity must set re_cq: setting qesf only moves a start
#    value. Capacity can stand idle: the
#    core's qes = qesf is replaced by the complementarity
#        qes ≤ qesf,   pes ≥ idle_rent × base pes,   one of them holds with equality,
#    in the same smoothed form (a = log qesf − log qes, b = log(pes/pfactwld) − log(idle_rent p̄es/p̄factwld)).
#    Without it, a cut that squeezes a maker (magnet makers buy rare earths at fixed
#    content but compete with imported magnets) drives the rent of a fixed endowment in
#    the CES value-added nest towards zero, which the levels model cannot reach. The
#    idle rent (1% of base) is an assumption.
#
# With GTAP-E (`with_gtape = true`; GtapE listed before this module in the spec, for
# the combined minerals, chips and AI runs, scenarios/ai_ci_link/run_link.jl). GTAP-E
# takes energy out of the intermediate nest into its capital-energy nest and leaves
# qint/pint as the composite of the non-energy intermediates, CES(ESUBC). The buyer
# nest of point 1 is then built inside that composite:
#        non-energy intermediates  CES(ε_t)   (qint, pint, γ_qfa, as GTAP-E's)
#        ├─ ree, mag
#        └─ the rest of the non-energy inputs  CES(ESUBC)
# in place of GTAP-E's equations for that nest (kept by gtap_e.jl as
# gtape_nest_cons[(a, r, "int")]); the composite keeps GTAP-E's base (value Σ p̄ x̄ at
# price 1), so GTAP-E's top nest is unchanged. Energy never enters the rare-earth nest.
# Everything else in this module is as without GTAP-E.
#
# All nests are in calibrated-share form against the solution the module is first
# attached on (attach it on the calibrated base), as GtapE:
#   log x − log Q − σ (log P − log p) = log x̄ − log Q̄ + σ (log p̄ − log P̄)
#   log P − log P̄ = log(Σ s_i (p_i / p̄_i)^(1−σ)) / (1 − σ)      (σ ≠ 1)
# The elasticities are fixed variables (re_eps, re_sigm) so their paths change year
# by year without rebuilding the model; a value within 0.001 of 1 is refused.
#
# References: Boehm, C.E., Levchenko, A.A. and Pandalai-Nayar, N. (2023) 'The long and
# short (run) of trade elasticities', American Economic Review, 113(4), pp. 861-905.
# Fischer, A. (1992) 'A special Newton-type optimization method', Optimization, 24(3-4),
# pp. 269-284. Grant, J.H., Hertel, T.W. and Rutherford, T.F. (2008) 'Dairy TRQ
# liberalization: contrasting bilateral and most favored nation reform options', 11th
# Annual Conference on Global Economic Analysis. Shojaeddini, E. et al. (2025)
# 'Understanding market sensitivity: estimation of supply and demand elasticities for
# non-fuel minerals', Mineral Economics, 38, pp. 985-996.

const _RE_REF = "ree_reference"
const REE_OPEN = 1.65

"""A static run's cap, at the full cut, against the base flow: call it in the shock."""
# whether the cut applies to good g (goods outside `cut_goods` keep the open cap, 1000
# times the reference flow, in every year and in the static shock)
_re_cuts(rn, g) = isempty(rn.cut_goods) || g in rn.cut_goods
_re_check_cut_goods(rn) = all(in(rn.goods), rn.cut_goods) ||
    error("RareEarthNest: cut_goods $(rn.cut_goods) not in goods $(rn.goods)")

function re_static_cap!(rn, mc, base)
    # a negative cut sets the cap above the base flow (the slack-to-binding test)
    _re_check_cut_goods(rn)
    bl = _re_blocks(rn)
    all(b -> b[4] == 0, bl) && return nothing
    for (k, g, _, c) in bl
        mc.data["re_cap"][k] = c == 0 ? _re_open_cap(rn, mc, k) :
            haskey(rn.block_buyers, k) ? (p = _re_buyer_parts(rn, base, nothing, 0, k, mc.parameters["ree_capped"]); k in rn.buyer_cut_total ? (1 - c) * p[1] : p[1] - c * p[2]) :
            haskey(rn.exempt_makers, k) ? (1 - c) * _re_flow(rn, base, k, mc.parameters["ree_capped"]) + c * _re_exempt_part(rn, base, nothing, 0, k, mc.parameters["ree_capped"]) :
            (1 - c) * _re_flow(rn, base, k, mc.parameters["ree_capped"])
    end
    return nothing
end
# the base yearly growth ceiling of pace good g in region r (pace_goods_reg overrides pace_goods)
_re_pace_rate(rn, g, r) = get(rn.pace_goods_reg, (g, r), rn.pace_goods[g])
const _RE_VARS = ("re_qrest", "re_prest", "re_eps", "re_sigm", "re_lam", "re_cap", "re_cq", "re_cl", "re_ck")

Base.@kwdef struct RareEarthNest <: ModelModule
    goods::Vector{String} = ["ree", "mag"]
    source::String = "chn"
    to::Vector{String} = String[]
    content::Vector{String} = ["mag"]
    # goods with no fixed capacity (their makers expand like the parent industry)
    free::Vector{String} = String[]
    # ε path: eps0 up to `start`, then a straight line to eps_long in eps_year, flat after
    eps0::Float64 = 0.1
    eps_long::Float64 = 0.5
    eps_year::Int = 2032
    # σM path, the same way
    sigm0::Float64 = 0.76
    sigm_long::Float64 = 2.0
    sigm_year::Int = 2033
    # a flat σM in every year for the goods named here (e.g. gallium, germanium and
    # antimony, homogeneous metals that buyers switch between sources readily); the
    # other goods follow the path above
    sigm_goods::Dict{String,Float64} = Dict{String,Float64}()
    # eps_goods: a buyers' ε per good, good => (first
    # year, long run), on the ε path's years (eps0 up to `start`, a straight line to the long
    # run in eps_year, flat after); central = Shojaeddini et al. (2025) ESM1 demand elasticities
    # (2S-DOLS short run, 2S-ARDL long run). With any good named, the buyer nest of every buyer
    # that is not a fixed-content maker is CRESH (Hanoch 1971; Dixon et al. 1982, ORANI) in
    # place of CES: each input i has its own σ_i (the named goods theirs, the rest and the
    # unnamed goods the ε path), x_i/Q = (Λ/p_i)^σ_i in calibrated-share form, with the
    # isoquant Σ S_i σ_i/(σ_i-1) ((Λ̃/p̃_i)^(σ_i-1) - 1) = 0 and the unit cost P̃ = Σ S_i p̃_i z_i.
    # With every σ_i equal it is the CES nest. The fixed-content makers keep ε = 0 (CES).
    # Empty (default) = the CES nest.
    eps_goods::Dict{String,Tuple{Float64,Float64}} = Dict{String,Tuple{Float64,Float64}}()
    # eps_goods_start (a per-mineral adaptation clock): good =>
    # first year of that good's ε ramp. The good holds its short-run ε up to that year, then rises in a straight line to its
    # long run over the same number of years as the common clock (eps_year - start), flat after; ramp_delay adds to it.
    # Goods not named keep the common clock (start -> eps_year). Empty (default) = off.
    eps_goods_start::Dict{String,Int} = Dict{String,Int}()
    # eps_goods_geometric (uses the adjustment speeds of Shojaeddini et al. 2025): the named goods' ε moves from short to long run by partial adjustment, ε(y) = LR - (LR - SR) ρ^(y - s) with
    # ρ = 1 - SR/LR, the adjustment speed that the short- and long-run estimates of Shojaeddini et al. (2025) imply
    # (SR = LR(1 - ρ) in a partial-adjustment model): SR in the good's first year s, approaching LR without reaching it.
    # Before s and with ramp_delay as the straight line. false (default) = the straight line.
    eps_goods_geometric::Bool = false
    # thrift (TOCALO, a Japanese maker of yttrium coatings, 2026: thrift and recycling cover "30% to 50%" of its
    # materials): (content good, fixed-content maker) => (saving s, first year, years to full).
    # In a policy run the maker's input of the good per unit of its intermediates falls to
    # 1 - s x phase, phase = (year - first + 1) / years capped at 1 (0 before the first year), as
    # input-saving technical change θ on that input: quantity x/θ and price p θ in its nest.
    # The baseline phase keeps θ = 1. Empty (default) = no shifter.
    thrift::Dict{Tuple{String,String},Tuple{Float64,Int,Int}} = Dict{Tuple{String,String},Tuple{Float64,Int,Int}}()
    # thrift_eta: price-responsive thrift, good => η. Every buyer's input of the good per unit of its intermediates is
    # scaled by θ = (p / P_rest over the same ratio in the year's baseline)^(-η_t), as input-saving
    # technical change on that input (quantity x/θ and price p θ in its nest, as `thrift`). η_t is 0
    # in a baseline run and in a policy run before `start`; from `start` it is η for fixed-content
    # buyers and max(0, η - ε_t) for the others, whose ε_t already gives a response, so every
    # buyer's elasticity of use to the good's price relative to the rest is about max(ε_t, η) at
    # small cost shares. Anchored on the same year's baseline prices: θ = 1 at baseline prices (the
    # no-shock check is exact). Not with `thrift` on the same good. Empty (default) = off.
    thrift_eta::Dict{String,Float64} = Dict{String,Float64}()
    # thrift_cap (capped form): good => sbar, θ = 1 - sbar (1 - (p/P / ref)^(-η/sbar))
    # in place of (p/P / ref)^(-η): elasticity η at the anchor, saving levelling off at sbar. thrift_eta_buyers: good =>
    # the only buyers that get the good's thrift_eta (e.g. chip plants, never the makers' own feed); absent = every buyer.
    thrift_cap::Dict{String,Float64} = Dict{String,Float64}()
    thrift_eta_buyers::Dict{String,Vector{String}} = Dict{String,Vector{String}}()
    # sub_cap (diagnostic option, off by default; a capped level of thrift): good => sbar, a ceiling on how much
    # EVERY buyer can save of the good per unit. Each listed good must also be a thrift_eta good (run_link.jl adds
    # it with η 0 when it is not). In policy years with sub_cap_active, for
    # buyers outside `content` the good's own price response moves out of the CRESH nest (its ε_g set to 0 that year) into the
    # capped thrift form θ = 1 - s_t (1 - (p/P / ref)^(-η/s_t)) with η = max(ε_g of the year, thrift_eta[g]): the same
    # elasticity at the anchor (small cost shares), saving levelling off at s_t. Fixed-content buyers keep η = thrift_eta[g]
    # (0 unless listed, so chip plants still save no tungsten, rare earths, magnets or gallium), capped at s_t too.
    # The allowed saving rises over sub_cap_years from sub_cap_start: s_t = sbar x clamp((y - sub_cap_start + 1) / sub_cap_years,
    # 0, 1), floored at 1e-3. s_t = 1 gives exactly the uncapped form (1 - (1 - r^-η) = r^-η); it is used when sub_cap_active
    # is false (the no-shock check) and in baseline runs, where η is 0 anyway. Empty (default) = off.
    sub_cap::Dict{String,Float64} = Dict{String,Float64}()
    sub_cap_start::Int = 2025
    sub_cap_years::Int = 3
    sub_cap_active::Bool = true
    # sub_cap_k (the initial path is the same, but then the long-run path differs): 0 (default)
    # = the form above. k > 0 = the sharp form S = S_u / (1 + (S_u / s_t)^k)^(1/k), S_u = 1 - (p/P / ref)^(-η) the uncapped
    # saving, θ = 1 - S: the saving follows the uncapped path until close to s_t, then levels off at s_t (k = 8: within 2% of
    # the uncapped saving up to 60% of the ceiling, 0.392 at 80% of it). Smooth, no kink. Inactive cells carry s = 1000 (exact).
    sub_cap_k::Float64 = 0.0
    # sub_cap_onesided (diagnostic option, off by default): with sub_cap_k 0, the floor form applies only where the price ratio is
    # above its reference (saving side). Below it (a price FALL, e.g. China's own buyers when its exports are cut) θ = r^(-η),
    # the plain Shojaeddini response, instead of 1 - s + s r^(-η/s), whose elasticity η/s (up to ~4.7 for gallium) makes use per
    # unit explode as the price falls. Same value (1) and slope (-η) at r = 1. false (default) = off.
    sub_cap_onesided::Bool = false
    # sub_cap_onesided_log (diagnostic option; needs sub_cap_onesided): the same one-sided curve written in logs with no
    # overflow-prone branch: log θ = log(1 - s + s exp(-(η/s) max(z, 0))) - η min(z, 0), z = log(p/P) - ref. Both pieces
    # stay finite for any trial point (the op_ifelse form can evaluate exp(+(η/s)|z|) on the unused branch). C1 at z = 0.
    sub_cap_onesided_log::Bool = false
    # sub_cap_minshare (diagnostic option, for "dust" cells): a buyer cell whose base spending on a
    # sub_cap good is below this share of the region's total base spending on that good (all buyers in the nest) keeps the
    # plain uncapped thrift log θ = -η z instead of the capped/floor form. 0 (default) = every cell capped.
    sub_cap_minshare::Float64 = 0.0
    # pmax_all (diagnostic option, off by default; LINK_PMAX=1): the USGS OFR 2025-1047 (p.14) price
    # maximum for EVERY buyer of the capped goods (sub_cap goods, or all goods if sub_cap is empty): "The price maximum (Pmax)
    # was based on the maximum willingness to pay for each consuming industry, which was assumed to take place when an
    # industry's entire value added was reduced to zero owing to the price increase of the mineral commodity consumed".
    # Per buyer cell (g, a, d) a wedge W >= 1: log W = softplus_k(u - log λmax), u = log pfa - log pfa(baseline, same year)
    # + log W (the price rise the buyer would face without the maximum), λmax = 1 + VA(a, d) / cost of g to a in d (base
    # data). The buyer's tfd and tfm on g are divided by W (so its price rise stops near λmax) and every output tax power
    # to[c, a, d] of the buyer is multiplied by the product of its W's (the rest of the scarcity becomes lost output, as the
    # chip makers' cap_hybrid). W = 1 outside policy years and in the no-shock check. Skips fixed-content buyers, pace /
    # out_path makers (their own output taxes are endogenous already) and cells that already carry a buyer wedge.
    pmax_all::Bool = false
    pmax_k::Float64 = 8.0
    start::Int = 2025
    # build-up delay (years): the ε and σM paths hold their year-one values this many
    # years longer, then follow the same straight lines, so each level is reached this
    # many years later (slower build-up of supply outside China; 0 = no delay)
    ramp_delay::Int = 0
    # the cap: cut of the baseline flow at full phase-in (0: no cap)
    cut::Float64 = 0.0
    # the goods the cut applies to (empty: all of `goods`); the others keep an open cap
    cut_goods::Vector{String} = String[]
    phase_in::Int = 3
    stop::Int = 10_000          # last year of the cap
    mu::Float64 = 1e-5
    # `mu_step` and `mu_step_blocks` (default 0.0 / empty = off): in a stepped solve, the smoothing of each named buyer
    # block that closes this year starts at mu_step and is held at mu_step until the last 2% of the stepped path (a cap
    # with a small cut first binds late; STEP_POWER=3), then falls geometrically to mu by the last step (a homotopy: the last step's equations are the
    # usual ones). For fixed-content buyers on a capacity ceiling, whose imports do not move with the wedge until
    # their margin is used up: with mu = 1e-5 the wedge must jump between steps; a wide mu lets it rise smoothly.
    mu_step::Float64 = 0.0
    mu_step_blocks::Vector{String} = String[]
    # `mu_step_pace` (without it the solve can fail part-way through a large cut, whatever the buyer-cap mu): with mu
    # continuation on (mu_step > 0, some mu_step_blocks), the output-ceiling and capital-floor
    # complementarities of the buyer blocks' own cells (pace goods bought by the blocks' buyers, in the blocks'
    # destinations) take the same stepped weight, starting at mu_step_pace and falling to mu by the last step: a
    # chip plant pushed off its capacity ceiling by the mineral wedge otherwise crosses a mu = 1e-5 kink there.
    # Used only when mu continuation is on; the last step's equations are the usual ones.
    mu_step_pace::Float64 = 0.05
    # `mu_step_thrift`: with mu continuation on, the blocks' buyers (in the blocks' destinations) get a TEMPORARY price-responsive thrift on
    # the block's good during the stepped year: log θ = -η (log p - log P_rest - the start-of-year ratio), η starting at
    # mu_step_thrift and falling linearly to 0 by the last step. At the last step η = 0, so θ = 1 and the equations are
    # the usual ones (a homotopy, like mu). It gives fixed-content plants on their ceiling a slope to follow, where the
    # wedge must otherwise jump by several times within one step. Goods with thrift or thrift_eta already are left out.
    mu_step_thrift::Float64 = 0.25
    # `mu_step_thrift_hold` (a fallback for mu_step_thrift): 0 = η falls linearly over the steps
    # (as above). h in (0, 1): η is held at mu_step_thrift until the stepped weight has fallen to h of it, then falls
    # linearly to 0 (η_eff = min(η0, η_t / h)), so most of the cap moves with full thrift and the hand-back comes late.
    mu_step_thrift_hold::Float64 = 0.0
    # `mu_step_tighten` (phased targeted refusals can solve in the year their caps close but stall in the next year when
    # the same closed caps tighten, because the step aids above fire only in the year a cap closes). 0 (default) = off.
    # 1: the temporary thrift (mu_step_thrift) also fires for a mu block whose cap is already closed and tightens
    # this year by more than 2%. 2: as 1, plus the buyer-cap and pace mu continuation for those blocks. Solver path only:
    # the last step's equations are the usual ones, so the solution is unchanged (a homotopy, as for closing caps).
    mu_step_tighten::Int = 0
    # `fb_noncancel`: false (default) = the standard form. true: the pace-ceiling, output-floor, capital-floor and idle-capital complementarities use the same non-cancelling form
    # (2ab - mu^2)/(a + b + r) where a + b > 0 as the buyer caps already do. Same equation, same solution: numerics only.
    fb_noncancel::Bool = false
    # `cap_floor_lmin` (diagnostic option): the capital floor's lowest capital-price multiplier, at which held capital
    # may stand idle (default 1e-6). A larger value (e.g. 1e-3) shortens the path to idle capital; idle capital
    # still earns almost nothing, but this is a modelling setting, not solver-only.
    cap_floor_lmin::Float64 = 1e-6
    # `mu_step_bump` (diagnostic option): false (default) = off. true: the stepped
    # smoothing follows a bump in the continuation weight z (1 at the start of the steps, 0 at the end),
    # mu(z) = exp(log mu + log(mu_step / mu) 4 z (1 - z)): mu at both ends (no jump in the equations at step 1, which the
    # held mu_step otherwise adds to the year's first step), widest half-way. Solver path only: the last step's equations
    # are the usual ones. Applies to the buyer-cap mu (mu_step) and the ceiling / capital-floor mu (mu_step_pace).
    mu_step_bump::Bool = false
    # `cap_on_output` (off by default; on in the targeted-refusal scenarios, LINK_CAP_ON_OUTPUT=2): false = off.
    # true: a buyer block's wedge λ on chip makers (ica, icl, icm) that are pace cells sits on their OUTPUT
    # tax power to[a, a, d] (log to += Σ log λ of the blocks that cap them) instead of on their import tax power tfm[g, a, d]
    # (which stays at its reference value); other buyers (tool makers) keep the tfm wedge. The cap Σ qfm <= cap is unchanged,
    # so a binding refusal is met by lower chip output with λ of order 1 rather than 10^3-10^5 on a tiny-cost input.
    # Economics differ (no import-vs-domestic switch for the chip makers' mineral, yttrium thrift not driven by the
    # wedge).
    cap_on_output::Bool = false
    # `cap_hybrid` (diagnostic option, off by default; LINK_CAP_ON_OUTPUT=3): price cap with
    # rationing, the USGS OFR 2025-1047 (p.14) treatment: "The price maximum (Pmax) was based on the maximum willingness to pay
    # for each consuming industry, which was assumed to take place when an industry's entire value added was reduced to zero
    # owing to the price increase of the mineral commodity consumed". For the same chip-maker cells as cap_on_output, the
    # block's shadow price λ goes on the maker's import tax power up to λmax = 1 + VA / (pfa qfa) of the good (base data), as
    # in the price form, and the rest, λ / λmax, on its output tax, as with cap_on_output (smooth: log λ_imp =
    # log λ - softplus_k(log λ - log λmax), the output part softplus_k). The cap is unchanged. Not with cap_on_output.
    cap_hybrid::Bool = false
    cap_hybrid_k::Float64 = 8.0
    # `cap_out_weighted` (diagnostic option, off by default; LINK_CAP_ON_OUTPUT=2): the output wedge of a cap on mineral g is shared over the
    # makers by their reference intensity in g (pfa qfa / qca, relative to the most intensive maker in the region):
    # log to += log(1 + (λ - 1) w_a), w_a = intensity_a / max intensity, so a maker with no g gets no wedge and the quota's
    # shadow price per unit of the mineral is the same for every maker (as with the import-price wedge), with λ rescaled
    cap_out_weighted::Bool = false
    # `cap_out_waste` (diagnostic option, the scarcity money is lost; LINK_CAP_OUT_WASTE=1): the
    # revenue of the cap_on_output wedge on chip makers' output (the part of to above pref, ol and oflam:
    # qca ps to (1 - exp(-ow))) is spent on real resources in the maker's region, through rent_waste's
    # Hicks-neutral productivity loss z, instead of being the region's income. The wedge still shows as tax
    # revenue, so income is about what it would be if the scarcity money went to no one, and the accounts close.
    # Import premia are only wasted with rent_waste as well. Policy runs only (baseline z = 1). Off by default.
    cap_out_waste::Bool = false
    # capacity can stand idle: below capacity the natural-resource rent of the rare-earth
    # and magnet makers sits at this share of its base level (an assumption)
    idle_rent::Float64 = 0.01
    # caps by destination group: (name, good, destinations, cut); empty: one per good
    # over `to` at `cut` (cut_goods respected). `to` and `cut` are then unused.
    blocks::Vector{Tuple{String,String,Vector{String},Float64}} = Tuple{String,String,Vector{String},Float64}[]
    # cut paths by block name: (first year, cut) steps, sorted by year; the block's cut in
    # a year is that of the last step at or before it (0 before the first step), with no
    # phase-in, up to `stop`. For layered scenarios: a cut in force, then a further one on top
    # from a later year. A block without a path follows `start` and `phase_in`. A static
    # run takes the block's own cut (the 4th field).
    paths::Dict{String,Vector{Tuple{Int,Float64}}} = Dict{String,Vector{Tuple{Int,Float64}}}()
    # grow_paths (LINK_REROUTE_GROW): block name => (year, m) steps, m >= 1;
    # in a year where the block cuts, its cap is m x the cap the cut gives (the step at or before the year; 1 before the
    # first). For a re-routing twin of a producing region: its exports to the bloc may grow with its own capacity path.
    # Empty (default) = off.
    grow_paths::Dict{String,Vector{Tuple{Int,Float64}}} = Dict{String,Vector{Tuple{Int,Float64}}}()
    # with GTAP-E (GtapE listed before this module in the spec): the buyer nest is built
    # inside GTAP-E's non-energy intermediate nest instead of the core's single one, so
    # the rest holds the non-energy inputs only and energy stays in GTAP-E's
    # capital-energy nest (see "With GTAP-E" in the header)
    with_gtape::Bool = false
    # exporters by block name (combined minerals, chips and AI runs,
    # scenarios/ai_ci_link/run_link.jl: chip controls by
    # several allied suppliers on one pooled cap): a block listed here caps the pooled
    # flows of its good from all these sources to its destinations, with one λ; a block
    # not listed caps `source` alone
    block_sources::Dict{String,Vector{String}} = Dict{String,Vector{String}}()
    # goods whose capacity follows the supply curve in policy runs too (as in
    # a baseline run: against the calibrated base, at GtapRD's natural-resource supply
    # elasticity), so it grows with a lasting rise in its rent, e.g. chips, whose
    # capacity the AI rollout itself expands (the combined minerals, chips and AI runs,
    # scenarios/ai_ci_link/run_link.jl); the other
    # goods hold the baseline's capacity
    curve_goods::Vector{String} = String[]
    # `curve_from`: in a policy run the curve_goods join their curve only from
    # this year (before it they hold the baseline's capacity, as goods off the curve): a delay
    # in building capacity. 0 = from the start (default). Data only.
    curve_from::Int = 0
    # `curve_from_goods`: good => year, a curve good's own first year (others curve_from)
    curve_from_goods::Dict{String,Int} = Dict{String,Int}()
    # `out_path` (capacity build-out outside China): good => [(year, index)].
    # Holding the endowment does not hold output: makers add capital, labour and inputs around
    # it, so output outside the cut source can grow well beyond its capacity index. In a policy
    # run, from `start`, an output ceiling for the good's makers outside `source`:
    #     qca <= C λ^κ,   λ >= 1,   one of them with equality (smoothed as the pace ceiling),
    # C = max(index(year) x the baseline's output in `out_path_base`, the baseline's output of
    # the year): the index linear between the points, its first value before the first point,
    # its last after the last. λ is a premium on the makers' output tax `to` (revenue to the
    # region), so output above the path costs a steep rising rent: κ = out_path_k, and for a
    # curve good from its curve year (curve_goods, curve_from(_goods)) out_path_k2, the supply
    # curve's response on top of the path after the lead time. Baseline runs: out of reach.
    # Not for goods in `free` or `pace_goods` (their `to` is the pace ceiling's). Empty = off.
    out_path::Dict{String,Vector{Tuple{Int,Float64}}} = Dict{String,Vector{Tuple{Int,Float64}}}()
    out_path_base::Int = 2025
    # out_path_reg: (good, region) => index points, in
    # place of out_path[good] for that region; (good, "*") => the points for every region of that good not named. So a
    # build-out can sit where its projects are (gallium: Kazakhstan, Greece, Korea, the US) and not be spread by each
    # region's 2025 output. Every good named must have an out_path. Empty (default) = off.
    out_path_reg::Dict{Tuple{String,String},Vector{Tuple{Int,Float64}}} = Dict{Tuple{String,String},Vector{Tuple{Int,Float64}}}()
    # out_path_reg_real: the
    # regional path is also real capacity: the makers' natural-resource capacity anchor (re_cq, read from the calibrated
    # base in a baseline run and on the supply curve) is scaled by the (g, r) index of out_path_reg in every year, so a
    # project region's makers can supply that much more at base prices. Regions on the "*" row keep their capacity.
    # false (default) = off.
    out_path_reg_real::Bool = false
    # `out_path_ref`: (year, good, region) => output, the paired run's (e.g. the chip
    # controls in force without the cut): C is then max(index x the pair's output in out_path_base, the
    # pair's output of the year), so the ceiling is slack in the pair by construction (the paired
    # run's output can sit above the baseline's, so a ceiling set on the baseline could bind there). Empty:
    # the run's baseline. Every path cell needs its rows from out_path_base and from `start`.
    out_path_ref::Dict{Tuple{Int,String,String},Float64} = Dict{Tuple{Int,String,String},Float64}()
    out_path_k::Float64 = 0.01
    out_path_k2::Float64 = 0.5
    # out_path_k by good (0.1 is justified for gallium's idle capacity
    # outside China only): good => κ in place of out_path_k for that good; empty = out_path_k
    out_path_k_goods::Dict{String,Float64} = Dict{String,Float64}()
    # out_path_hard: good => κ that overrides
    # out_path_k, out_path_k2 and out_path_k_goods for that good in policy years (hon) only; empty = off
    out_path_hard::Dict{String,Float64} = Dict{String,Float64}()
    # out_path_k2_goods (κ by mineral from Shojaeddini et al. 2025, short run to
    # the curve year, long run after): good => κ in place of out_path_k2 from the good's curve year; empty = out_path_k2.
    # out_path_hard_to_curve: true = out_path_hard holds only before the good's curve year (ree, mag: no idle capacity
    # outside China), the long-run κ after it; false (default) = in every policy year.
    out_path_k2_goods::Dict{String,Float64} = Dict{String,Float64}()
    out_path_hard_to_curve::Bool = false
    # the flows the caps are measured against, (year, good, source, destination) => qxs,
    # in place of the run's own baseline flows of the year (empty: the baseline's).
    # For a restriction on top of another shock whose own path moves the capped
    # trade, e.g. chip controls on top of the AI rollout: with the AI-alone run's flows
    # here, a 30% cut is 30% of the trade there would be with AI, not of the smaller
    # no-AI trade. Every capped flow of every policy year must
    # be listed; not for static runs.
    cap_flows::Dict{Tuple{Int,String,String,String},Float64} = Dict{Tuple{Int,String,String,String},Float64}()
    # capacity that takes time to build, good => (a, κL): in every dynamic run (baseline
    # and policy) the good's capacity closes a share a of the gap to its long-run supply
    # curve each year,
    #     log q_t = (1 − a) log q_{t−1} + a [log q̄ + κL (log(pes/ppriv)_t − l̄)],
    # q_{t−1} the run's own capacity of the year before (the baseline's in a policy
    # run's first year, the calibrated base q̄ in the first year of all), κL the long-run
    # supply elasticity. A demand surge first raises the price (same-year response a κL),
    # then capacity catches up and the price falls back (mean lag (1 − a)/a years).
    # a = 1 with κL = GTAP-RD's elasticity is `curve_goods`. Not with `free` or
    # `curve_goods` for the same good.
    lag_goods::Dict{String,Tuple{Float64,Float64}} = Dict{String,Tuple{Float64,Float64}}()
    # slower expansion of the lagged goods' capacity in some regions of a policy run,
    # region => (first year, s): from that year the region closes only a share s a of
    # the gap each year (0 < s <= 1), e.g. chip makers cut off from imported chipmaking
    # equipment, who can expand only as fast as home-made tools allow (s = the home
    # share of their equipment). Needs lag_goods. The baseline is not affected.
    lag_limit::Dict{String,Tuple{Int,Float64}} = Dict{String,Tuple{Int,Float64}}()
    # a ceiling on how fast output can grow, good => γ, for goods in `free` (made with
    # capital and labour like any industry, so expansion costs real resources; no fixed
    # capacity): in a policy run a region's output of the good can be at most (1 + γ)
    # times the highest of its own output in the run's earlier years and the baseline's
    # of the year before (and never below the baseline's output of the year). When the ceiling binds, a scarcity premium opens between the
    # makers' price and the market price (the output tax `to`, its revenue to the
    # region), so a demand surge first raises the price and output then catches up at
    # γ a year. Fab building takes time: this is the real-resource form of `lag_goods`
    # (whose capacity is an endowment that grows without an investment cost). Baseline runs
    # have no ceiling. `pace_limit`: region => (first year, s) scales γ to s γ from that
    # year in a policy run (chipmaking-equipment controls, as `lag_limit`).
    pace_goods::Dict{String,Float64} = Dict{String,Float64}()
    # `pace_goods_reg` (sensitivity; empty = off): (good, region) => γ in place
    # of pace_goods[good] for that region alone (e.g. China's mature logic at SEMI's China
    # rate). Every use of the base rate goes through _re_pace_rate.
    pace_goods_reg::Dict{Tuple{String,String},Float64} = Dict{Tuple{String,String},Float64}()
    pace_limit::Dict{String,Tuple{Int,Float64}} = Dict{String,Tuple{Int,Float64}}()
    # `pace_limit_goods`: good => w, the share of a limited region's capacity of the good
    # that the pace_limit reaches (default 1); γ becomes (w s + 1 − w) γ. For memory in
    # China: about half of China's memory output is made in Korean-owned
    # fabs (SK hynix Wuxi and Dalian, Samsung Xi'an). Since 2026 these run on annual US
    # licences that bar expansion there, but their owners can build the growth at home;
    # w < 1 lets that share of the growth go on (here, as the model has no fab ownership).
    pace_limit_goods::Dict{String,Float64} = Dict{String,Float64}()
    # `pace_capacity`: the ceiling grows from the previous year's ceiling (capacity
    # built), not only from the highest output so far. Without it a year of output below
    # the ceiling (a demand dip, a loss elsewhere) loses that year's capacity growth for
    # good (this ratchet can be about half of the long-run
    # effect). Fabs are planned years ahead, so capacity keeps growing at the pace.
    pace_capacity::Bool = false
    # `pace_floor`: (year, good, region) => level: in a policy run the output ceiling is
    # at least this level (capacity built whatever the pace, e.g. China's own advanced
    # chips, which the controls push it to build). Data only.
    pace_floor::Dict{Tuple{Int,String,String},Float64} = Dict{Tuple{Int,String,String},Float64}()
    # `pace_floor_free`: where a pace_floor is set, the pace_limit (equipment controls)
    # does not slow that good there: capacity grows at the full pace γ from its highest
    # output so far, and the floor is a minimum only (without it, with the tools limit
    # China's advanced output sits on the floor path every year, so cheaper
    # home chips from learning become makers' premium, not more chips). The case where
    # China also makes its own chipmaking tools.
    pace_floor_free::Bool = false
    # `pace_mult_cap` (an upper limit on how far a region's home node can grow): (good, region) => m;
    # in a policy year with the ceiling on, the pace good's output
    # ceiling is at most m x the baseline's output that year (Carey (2026), p. 31: China's advanced node
    # has room to grow tenfold). Data only; empty = off.
    pace_mult_cap::Dict{Tuple{String,String},Float64} = Dict{Tuple{String,String},Float64}()
    # `home_shift`: (year, good, region) => M: in a policy run the region's buyers shift
    # towards home-made units of the good: the home-import distribution parameters of
    # every activity buying it there are reweighted so that, at unchanged prices, the
    # home-to-import quantity ratio is M times the baseline's (home weight x M^(1/σD),
    # weights' sum kept). The data's China makes 0.007% of
    # the advanced chips it buys, so even at six times the import price buyers barely
    # switch; China's state push to buy home chips is this shift. Data only.
    home_shift::Dict{Tuple{Int,String,String},Float64} = Dict{Tuple{Int,String,String},Float64}()
    # `home_learn`: (year, activity, region) => A: in a policy run the activity's output
    # productivity there (γ_qintva) is A times the baseline's in that year (China
    # building its chip industry gets cheaper as it scales, a learning curve; the
    # home_shift alone forces buyers onto home chips at 2-3x the price). Data only.
    home_learn::Dict{Tuple{Int,String,String},Float64} = Dict{Tuple{Int,String,String},Float64}()
    # `home_learn_endo`: (activity, region) => (b, start, s): learning by doing from the run's
    # own output (market-led China build). In a policy run from `start` the
    # activity's output productivity there is A x the baseline's, A = max(1, ((E + own) /
    # (E + pair))^b), own and pair the cumulative output from `start` to the year before
    # (the pair's from pace_tools_ref rows "qo"), E the pair's cumulative output before
    # `start` (experience). A pace_floor on the good is scaled by A^s (yield: more good
    # chips from the same fabs). No forgetting (A >= 1): the pair has no learning in it.
    home_learn_endo::Dict{Tuple{String,String},NTuple{3,Float64}} = Dict{Tuple{String,String},NTuple{3,Float64}}()
    # `pace_loss`: region => (year, share): a loss of chipmaking capacity in a policy
    # run. In that year the region's ceiling on each pace good is (1 - share) x its
    # output of the year before; afterwards capacity is rebuilt at the pace γ from the
    # run's own output since the loss (the baseline does not prop the ceiling up after the loss).
    pace_loss::Dict{String,Tuple{Int,Float64}} = Dict{String,Tuple{Int,Float64}}()
    # `pace_loss_years` (temporary Taiwan losses; CHIP_LOSS's 4th field, off by default): region => n, the loss lasts n years. The loss ceiling holds in years
    # y0 .. y0 + n - 1; from y0 + n the region's ceiling is the usual pace rule again (grown from its best
    # output so far, its pre-loss output included), so the held capacity comes back into use. Only the
    # ceiling changes: the capital floor, the tools ratio and the loss-year rules are as for a lasting
    # loss. Not with pace_decay on the region. Empty: every loss lasts.
    pace_loss_years::Dict{String,Int} = Dict{String,Int}()
    # `pace_loss_kill` (CHIP_LOSS_KILL=1, off by default): the loss also
    # destroys capital. In the loss year the region's capital stock (qe and kb) loses `share` x the
    # chipmakers' held capital of the year before (Σ over its cap_floor cells), and the capital floor
    # holds in that year at (1 - share) x the usual floor, so the surviving makers keep their capital
    # and the lost fabs' capital is gone rather than freed for other industries. It is rebuilt only
    # through investment; the ceiling path is unchanged. Needs cap_floor. Off: nothing changes.
    pace_loss_kill::Bool = false
    # `pace_loss_idle` (CHIP_LOSS_KILL=idle, off by default): the
    # lost fabs' capital is idle, not destroyed: in the loss year the capital floor holds on the makers'
    # full held capital ((1 - δ) x the year before, as in every other year), so the capital stays in the
    # chip sector (sector-specific: it cannot move to other industries) and earns little while the
    # ceiling holds output at (1 - share); it is used again as capacity is rebuilt. The regional stock is
    # unchanged. Needs cap_floor. Not with pace_loss_kill. Off: nothing changes.
    pace_loss_idle::Bool = false
    # `pace_decay` (a lasting loss of a region's capacity, e.g. CHIP_LOSS; CHIP_DECAY, off by default): (region, good) => (year, rate, floor): from `year` the region's output ceiling on
    # the good is also held below D(t) = Q0 x S x (1 - rate)^(t - year), never below floor x Q0, where
    # Q0 is the region's output of the good in year - 1 and S = 1 - share of a pace_loss in force by t
    # (else 1). It is a min on the ceiling after every other rule, so with a pace_loss the loss applies
    # first and the decay on top. Policy runs only. Capital follows cap_floor as in any capped year.
    pace_decay::Dict{Tuple{String,String},Tuple{Int,Float64,Float64}} = Dict{Tuple{String,String},Tuple{Int,Float64,Float64}}()
    # `pace_keep_from` (a lasting loss of a region's capacity, e.g. CHIP_LOSS; CHIP_PREMIUM_KEEP, off by default):
    # region => year: from that year the region keeps its whole scarcity premium on the pace goods:
    # no pace_rent share to the designers and no pace_own share to foreign owners (also for the
    # exporter-kept cap rents credited by rent_exporter). A fixed variable re_rpay (1 pays, 0 keeps)
    # carries the switch; empty: no variable and nothing changes.
    pace_keep_from::Dict{String,Int} = Dict{String,Int}()
    # first year of the output ceiling (0: `start`). 2026 in the runs of scenarios/ai_ci_link
    # (with the ceiling from 2027 the 2026 step in AI chip demand goes uncapped, so output
    # can jump in one year and capacity moves between chip types)
    pace_start::Int = 0
    # `taxes`: (good, sources, destinations, t): an export tax at rate t on the good's
    # flows from each source to each destination, in a policy run only, phased in like
    # a cut (re_phase: start, phase_in) and lifted after `stop`. The tax power is set
    # to the baseline's of the year times (1 + t x phase); the quantity adjusts (the
    # price-based counterpart of a cap; revenue to the exporting region as for a cap's
    # rent). The flows must not also be capped.
    taxes::Vector{Tuple{String,Vector{String},Vector{String},Float64}} = Tuple{String,Vector{String},Vector{String},Float64}[]
    # blocks (by name) whose scarcity rent stays with the IMPORTER: the wedge λ sits on the
    # import tariff power tms of the capped flows instead of the export tax txs, so the
    # exporters sell less at the world price and earn no rent (an export ban, as the US
    # chip controls, pays the exporters nothing; with the rent on txs the controlling
    # countries would gain from their own controls). The dearer price in
    # the importing region is income there (the holders of the scarce goods). Blocks not
    # listed keep the rent with the exporter (a quota the exporter sells, as China's).
    rent_importer::Vector{String} = String[]
    # `rent_waste` (a second case beside the premium kept by the importer; both are
    # reported): the premium on capped or denied IMPORTS, the wedge on the import tax
    # powers (block_buyers on tfm, rent_importer blocks on tms, buyer_taxes on tfm), is spent
    # on real resources (rent seeking, re-routing, smuggling) instead of being income: in
    # each importing region a Hicks-neutral productivity loss z (γ_qintva of every activity
    # x z) takes resources worth the premium, (1 - z) Σ po qo = z R. The premium still shows
    # as the region's tax revenue, so its income is about what it would be if the premium
    # went to no one, and the accounts close (a premium paid to no one would break Walras).
    # Rent kept by exporters (txs blocks: a quota the exporter sells) and the makers'
    # output-ceiling premium (pace_rent, pace_own) are not touched. Policy runs only: in a
    # baseline z is fixed at 1 and a slack takes the (zero) premium.
    # Its equations depend on buyer_taxes (re_wtb cells), which same_equations does not compare:
    # the no-shock check's zero module (no buyer taxes) must keep reusing the full module's model.
    rent_waste::Bool = false
    # `rent_exporter` (the core rent case is "exporter keeps" on both sides): blocks whose import-side premium (the wedge of a buyer
    # block on tfm, of a rent_importer block on tms, net of its exempt makers' offset) is paid
    # by the importing region to the selling regions through the transfer at_xfer (AiTasks
    # transfer=true), so the sellers earn the scarcity rent as income, as an exporter selling
    # licences would; the importer pays the dearer price either way. On a pace good (chips) a
    # seller's premium is split as the good's ceiling premium is (pace_rent to the designers,
    # then pace_own to the seller's foreign owners; see credit! below). The wedge stays where it
    # is (the buyers' and exempt makers' prices are unchanged); only who earns the revenue moves.
    # A buyer block's premium is shared among its sources by their value in the destination's
    # capped imports (qxs x pmds); a route block's by route. Not with rent_waste. A buyer block's
    # wedge on tfm also falls on the buyers' imports from uncapped sources; that part goes to the
    # capped sellers too (the whole block premium is theirs, as the whole premium is the importer's
    # when kept; for China's advanced chips the uncapped sources are a few per cent).
    rent_exporter::Vector{String} = String[]
    # `pace_rent`: good => (share, receivers, keep): who earns the output ceiling's premium.
    # Without it the whole premium is the maker region's income (the output tax `to`).
    # With it, `share` of each maker region's premium on the good is paid to the
    # `receivers` (region => weight, weights sum to 1), except from makers in `keep`.
    # For advanced logic chips the scarce chip is sold by its designer (Nvidia, AMD,
    # Broadcom, the cloud firms' own designs), who sets the price; the foundry is paid a
    # contract price. With the premium all paid to the maker region, the maker region's
    # income windfall can cut its other chip output.
    # Needs AiTasks(transfer=true) (the income equation's at_xfer).
    pace_rent::Dict{String,Tuple{Float64,Dict{String,Float64},Vector{String}}} = Dict{String,Tuple{Float64,Dict{String,Float64},Vector{String}}}()
    # `tax_to`: region => weight (sum 1): who earns the revenue of `taxes` above the
    # baseline's export tax. Without it the fee is the exporting region's income (the
    # export tax txs); with a 25% fee, Taiwan's GDP would rise from the fee
    # revenue on its own chip exports. A fee the controlling country charges is paid to
    # it: the exporters pay the revenue to the receivers through the income equation's
    # at_xfer (needs AiTasks(transfer=true)). The baseline export tax powers of the taxed
    # flows must not change over the years (checked each policy year).
    tax_to::Dict{String,Float64} = Dict{String,Float64}()
    # --- output floor, capital floor and capacity ownership ---
    # `pace_shrink`: good => δ: a floor on how fast a region's output of a pace good can
    # shrink in a policy run, output >= (1 - δ) x its output the year before (from the
    # ceiling's first year; never above 0.999 x the year's ceiling). A fab's equipment
    # cannot make another chip type, so capacity wears out rather than moving between chip
    # types within the year. When the floor binds the makers' output tax power falls,
    # λf <= 1 (a wedge mirroring the ceiling's λo: to = base x λo x λf): the fab keeps
    # running and sells below cost, the loss borne at home. δ = 1/L, L the life of fab
    # equipment (5 years: TSMC Annual Report 2022, machinery and equipment).
    pace_shrink::Dict{String,Float64} = Dict{String,Float64}()
    # `cap_floor` (an alternative to pace_shrink's output subsidy): good => δ, a one-sided
    # floor on the capital a pace good's makers hold, from the ceiling's first year in a
    # policy run. Upward their capital moves freely at the regional rental (e_qes1 holds while
    # the floor is slack). Downward the capital they hold, H = used + idle, cannot fall below
    # F = (1 - δ) x last year's H (never tighter than the baseline's own fall): where it binds
    # the makers' own rental falls, pes = λk x pe (λk in [λmin, 1], owners take the lower
    # return as factor income; no tax instrument, `to` untouched), and at λmin the capital they
    # cannot use sits idle, earns nothing, and still counts in the regional stock (qe = Σ qfe
    # + Σ idle). After a spell on the floor the ceiling grows from the held capital's output,
    # not from the pre-spell peak. Not with pace_shrink on the same good.
    cap_floor::Dict{String,Float64} = Dict{String,Float64}()
    # `pace_base`: (year, good, region) => capacity installed in that year, counted into
    # the highest-so-far level the ceiling of the next year grows from (e.g. 2025 capacity
    # that made the 2023-25 AI chips, which the no-AI baseline does not hold). Data only.
    pace_base::Dict{Tuple{Int,String,String},Float64} = Dict{Tuple{Int,String,String},Float64}()
    # `pace_limit_s`: good => s: under a pace_limit, this good's growth share s in place of
    # the region's one s (equipment controls bind through different tools for each chip
    # type, e.g. lithography for advanced logic). Data only.
    pace_limit_s::Dict{String,Float64} = Dict{String,Float64}()
    # `pace_move`: (good, from, to, o): under a pace_limit in `from`, the share o of its
    # capacity of the good owned by firms of `to` does not grow there (licences allow
    # upkeep, not expansion); that growth, γ x o x from's level, is added to `to`'s ceiling
    # (the owners build it at home). The rest, (1 - o), grows at the limited pace. Data only.
    pace_move::Vector{Tuple{String,String,String,Float64}} = Tuple{String,String,String,Float64}[]
    # `pace_own`: (good, maker, share, receivers): after any pace_rent, `share` of the rest
    # of maker's premium on the good is paid to the receivers (region => weight, sum 1):
    # the makers' foreign owners. Needs AiTasks(transfer=true).
    pace_own::Vector{Tuple{String,String,Float64,Dict{String,Float64}}} = Tuple{String,String,Float64,Dict{String,Float64}}[]
    # --- caps on named buyers ---
    # `block_buyers`: block name => activities. Such a block caps only what the named
    # activities in its destinations buy of the good from its sources (a licence denial
    # aimed at, e.g., toolmakers, chip plants and the AI hardware host), not the whole
    # flow. Bilateral sourcing in GTAP is by region, not by buyer, so a buyer's imports
    # come from each source in the destination's mix of imports from other regions: the
    # capped quantity is
    #     Q_k = Σ_d Σ_{a in buyers} qfm[g, a, d] x Σ_{s in sources, s != d} qxs[g, s, d] / Σ_{s'} qxs[g, s', d],
    # (the denominator over every source, the destination's own trade inside the region
    # included, as qfm includes it),
    # and the wedge λ sits on those buyers' import tax power tfm[g, a, d] (they can still
    # turn to home supply; they cannot pick a non-capped source within their imports, so
    # the wedge also taxes their non-capped imports: an upper bound on the bite where the
    # capped sources supply little). The wedge revenue is the importing region's tax income
    # (as `rent_importer`: a denied licence is not sold by the exporter). The cap is
    # measured against the reference of the year: the baseline's Q_k, or with `cap_flows`
    # the reference path's (rows (year, good, "qfm:<activity>", destination) for the
    # buyers' imports; extract_cap_flows.jl, make_capref_blend.jl). A block's flows may not
    # also be in another block or taxed. Without it, blocks cap whole flows.
    block_buyers::Dict{String,Vector{String}} = Dict{String,Vector{String}}()
    # `stack_buyers` (default false = the rule above): a buyer block may share its (good, source, destination) flows with ONE whole-flow block, so
    # a refusal aimed at named buyers (e.g. chip plants) can sit on top of a cut on the whole route (e.g.
    # the yttrium and tungsten caps in force). The two limits are separate: the whole-flow block's wedge is on
    # the route's txs (or tms), the buyer block's on the buyers' tfm, so where both bind the buyers pay
    # both. Buyer blocks still may not share a (good, destination, buyer) cell with each other, and two
    # whole-flow blocks still may not share a flow. Not with exempt_makers or alloc_acts (not checked).
    stack_buyers::Bool = false
    # `buyer_cut_total` (default empty = the rule above): buyer blocks named here cut the buyers' TOTAL reference
    # imports, cap = (1 - cut) x f, instead of the capped sources' part only (f - cut x fsrc). For a targeted refusal
    # whose cut is already stated as a share of the buyers' total use, so China's share is not applied twice. Buyer blocks only.
    buyer_cut_total::Vector{String} = String[]
    # `exempt_makers`: block name
    # => activities exempt from a whole-flow (route) block. The block caps its capped routes
    # (sources to destinations) with the wedge on those routes' tms (it must be in
    # `rent_importer`), so third countries can fill in, unlike a buyer block, whose wedge is on
    # the buyers' whole imports. The named activities (the chip makers) are exempt: (1) the cap
    # is cut only on the others' part of each route, cap = (1 - c) x flow + c x the makers'
    # part, the makers' part being the route flow x the makers' share of the destination's
    # imports of the good (Σ_a qfm / Σ_s qxs, as for buyer blocks); (2) each maker's import tax
    # power tfm takes the route wedge off its import price: tfm = tfm0 x Σ_s pmds qxs (tms0/tms)
    # / Σ_s pmds qxs over all sources s of the destination (the wedge-free value of its
    # current import bundle over the actual; first order in the wedge's cost share). The
    # makers' tax revenue loss is the importing region's (with rent_waste it nets the premium).
    exempt_makers::Dict{String,Vector{String}} = Dict{String,Vector{String}}()
    # --- chipmaking-tools controls ---
    # `pace_tools_cut`: region => [(year, c), ...] steps: from `year` the region receives a
    # share c fewer of the chipmaking tools it would buy from the controlling sources
    # (equipment controls; the latest step at or before t - 1 applies in year t, a one-year
    # lag). `pace_tools_recv` (the tools good, e.g. "tol"; "" = off): in every region, also
    # the tools it receives (qds + qms) over the paired run's, counted only where the run's
    # tools price is above the pair's (a supply shortfall; tools are bought only by
    # investment, so less received at a lower price is weaker demand).
    # By chip good, the share of normal capacity additions that can be made:
    #     f_g = min(s_g + (1 - s_g)(1 - c), received / pair's received)
    # (s_g = `pace_tools_s`: the share of g's additions the controls do not reach, on the cut
    # only). Capacity lost, a perpetual inventory on the paired run's own
    # additions (measured on the pair's output, not on the ceiling's headroom):
    #     L_t = (1 - d) L_{t-1} + (1 - f_g,t) max(0, Q̄_t - (1 - d) Q̄_{t-1}),   L = 0 before,
    # Q̄ the pair's output of the chip (`pace_tools_ref`, rows (year, good, "qo", region)),
    # d = `pace_tools_d` (tool wear). The ceiling becomes
    #     min(normal ceiling, Q̄_t - L_t + f_g,t max(0, normal ceiling - Q̄_t)),
    # continuous in f (L = 0, f = 1 give the normal ceiling). Owners elsewhere
    # (pace_move, share o): with `pace_move_all` (default), under an active cut (c > 0 that
    # year) their share o of the pair's NET expansion max(0, Q̄_t - Q̄_{t-1}) is built at home
    # instead: a loss in the region that does not wear away (their fabs there are kept up,
    # not expanded) and a stock M in theirs, also kept up; the region's other (1 - o) gross
    # additions are made at f_g as above. Without it, o (1 - f_g) of the gross
    # additions move and both stocks wear at d. The owners' ceiling is max(c - (1 + γ)
    # M_{t-1}, Q̄_owner) + M_t (the moved stock once, not compounding in its top);
    # exact with pace_capacity. The owned loss stays after a cut is lifted; with
    # pace_move_all the move jumps on at any c > 0. A region with a pace_loss takes no received-tools ratio from its
    # loss year (its own loss is not a tools shortage) and may not have a cut. An alternative
    # to pace_limit (CHIP_TOOLS); both = error. The controls work on capacity only: the tools'
    # trade is not capped (a cap would cut whole investment, GTAP's Leontief investment nest).
    pace_tools_cut::Dict{String,Vector{Tuple{Int,Float64}}} = Dict{String,Vector{Tuple{Int,Float64}}}()   # region => sorted (year, c) steps
    pace_tools_d::Float64 = 0.12
    # `pace_move_all`: under a cut, owners elsewhere build all of their share of the region's
    # expansion at home (licences bar expansion of their fabs there); false: o (1 - f_g) of the
    # gross additions
    pace_move_all::Bool = true
    pace_tools_s::Dict{String,Float64} = Dict{String,Float64}()
    # `pace_tools_s_reg` (empty = off): (good, region) => s, which wins
    # over `pace_tools_s` for that region (a stoppage of the region's own toolmakers: s = 0)
    pace_tools_s_reg::Dict{Tuple{String,String},Float64} = Dict{Tuple{String,String},Float64}()
    pace_tools_recv::String = ""
    # `buyer_taxes`: (good, sources, destinations,
    # buyers, rate, first year): a licence denial in price form. From the first year of a
    # policy run, each named buyer in each destination pays an import tax power on the good of
    # baseline x (1 + rate x the sources' share of the destination's imports that year in the
    # baseline, inside-region trade counted), rate = p x c with p the ex-China price premium
    # (West/China price ratio - 1) and c the share of the buyers' Chinese supply denied. The
    # buyers re-source outside China at the premium instead of cutting output; the tax
    # revenue is the importing region's (a tax-equivalent; the premium is in fact paid to
    # the other suppliers, so report it with the wasted-rent bound). Data only.
    buyer_taxes::Vector{Tuple{String,Vector{String},Vector{String},Vector{String},Float64,Int}} = Tuple{String,Vector{String},Vector{String},Vector{String},Float64,Int}[]
    # `pace_tools_ref`: the paired run's (year, good, kind, region) => value: kind "recv" (tools
    # received), "precv" (their unit price) for the tools good, "qo" (output) for the pace
    # goods. Needed with pace_tools_cut or pace_tools_recv; a missing row is an error.
    pace_tools_ref::Dict{Tuple{Int,String,String,String},Float64} = Dict{Tuple{Int,String,String,String},Float64}()
    # `alloc_acts` (REE_ALLOC=prorata): the fixed-content makers (the chip
    # types) among whom short goods are shared pro rata. In a policy year in which a cut reaches region r
    # (a block with r among its destinations and a cut above 0 that year), every listed maker buying the
    # region's anchor good g* in r uses the same share ρ[r] of its reference use (the paired run's, `alloc_ref`):
    #     qfa[g*, a, r] = ρ[r] x ref[g*, a, r]   for each listed a,
    # through one purchase-tax wedge ω[a, r] on its home and imported purchases of every good a block can
    # cut in r (tfd, tfm = the year's no-wedge power x ω). The anchor g* is the first of those goods (in
    # `goods` order) that two or more listed makers buy. With fixed content each maker's use of every such
    # good moves with its intermediates, so a common ratio on g* is a common ratio on all of them, and one
    # constraint set per region avoids the duplicate equations a ratio per good would give when two cut goods
    # are bought by the same makers. The wedges are a transfer among the makers of the region: their net
    # revenue is zero,
    #     Σ_(g, a) (qfd pfd + qfm pfm)[g, a, r] (1 - 1/ω[a, r]) = 0,
    # so the makers together pay the market price for what they buy and the total they buy is set by the
    # market, as under `market`; only its split between chip types is pro rata. A type that would outbid
    # the others (a high-margin fab) pays above the market price (ω > 1), a type that would drop out
    # (mature logic) below it (ω < 1). With a net of zero there is no rent to waste or to route, so the
    # three rent cases of the premium itself (wasted / kept / to the exporter) apply unchanged and the
    # wedges add nothing to them. Off (ω = 1, ρ = 1) in baseline runs, in years with no cut reaching r,
    # and where fewer than two listed makers buy a cut good. The cells are fixed when the model is built
    # (destinations of every block, whatever its cut), so the no-shock check's zero module keeps the same
    # equations. Empty (default) = market: one price for every buyer.
    alloc_acts::Vector{String} = String[]
    # `alloc_ref`: (year, good, activity, region) => qfa in the paired run (the same shocks without the
    # mineral cut); the anchor's rows are needed in every policy year with a cut reaching the region. A
    # missing cell is an error.
    alloc_ref::Dict{Tuple{Int,String,String,String},Float64} = Dict{Tuple{Int,String,String,String},Float64}()
end

# the flow block b's cap is measured against in a policy year: the baseline's of that
# year, or `cap_flows` when given
function _re_cap_ref(rn, run, year, b, capped)
    isempty(rn.cap_flows) && return _re_flow(rn, reference_state(run, year), b, capped)
    haskey(rn.block_buyers, b) && return _re_buyer_parts(rn, nothing, rn.cap_flows, year, b, capped)[1]
    year == 0 && error("RareEarthNest: cap_flows is not built for static runs")
    g = Dict(k[1] => k[2] for k in _re_blocks(rn))[b]
    sum(capped[b]) do (s, d)
        get(rn.cap_flows, (year, g, s, d)) do
            error("RareEarthNest: cap_flows has no flow of $g from $s to $d in $year")
        end
    end
end

# a block's exporters
_re_src(rn, k) = get(rn.block_sources, k, [rn.source])

# the caps as (name, good, destinations, cut)
_re_blocks(rn) = isempty(rn.blocks) ? [(g, g, rn.to, _re_cuts(rn, g) ? rn.cut : 0.0) for g in rn.goods] : rn.blocks
_re_block_names(rn) = [b[1] for b in _re_blocks(rn)]
_re_eqkey(rn) = [(k, g, d) for (k, g, d, _) in _re_blocks(rn)]
_re_thrift_keys(rn) = sort(["$(g)|$(a)" for (g, a) in keys(rn.thrift)])
_re_teta_keys(rn, acts) = sort(["$(g)|$(a)" for g in keys(rn.thrift_eta) for a in acts if !haskey(rn.thrift_eta_buyers, g) || a in rn.thrift_eta_buyers[g]])

structural(::RareEarthNest) = true
# With GTAP-E, GtapE replaces the core's e_qfa and e_pint and this module rewrites
# GTAP-E's own intermediate-nest equations of each buyer instead.
# cap_floor also rewrites e_pe1's capital rows (owned by AiTasks in the runs of scenarios/ai_ci_link, so not listed)
function replaces(rn::RareEarthNest)
    base = rn.with_gtape ? (:e_qxs, :e_pms, :e_qes3) : (:e_qfa, :e_pint, :e_qxs, :e_pms, :e_qes3)
    isempty(rn.cap_floor) ? base : (base..., :e_qes1)
end
conflicts(rn::RareEarthNest) = rn.with_gtape ? () : (GtapE,)
requires(rn::RareEarthNest) = rn.with_gtape ? (GtapE,) : ()
# The equations depend on the goods, the capped flows and the fixed-content buyers;
# the paths and the cut are data, set each year.
# the taxed flows whose revenue is routed (tax_to): part of the equations, the rates are data
_re_taxflows(rn) = isempty(rn.tax_to) ? Tuple{String,String,String}[] : sort(unique([(g, s, d) for (g, src, dst, _) in rn.taxes for s in src for d in dst if s != d]))
same_equations(a::RareEarthNest, b::RareEarthNest) = (a.goods, a.source, _re_eqkey(a), a.content, a.free, a.mu, a.idle_rent, a.with_gtape, a.block_sources, a.rent_importer, a.pace_rent, a.tax_to, _re_taxflows(a), sort(collect(keys(a.pace_shrink))), sort(collect(keys(a.cap_floor))), a.pace_own, a.block_buyers, a.rent_waste, a.cap_out_waste, sort(collect(keys(a.thrift))), sort(collect(keys(a.thrift_eta))), sort(collect(keys(a.thrift_cap))), sort(collect(a.thrift_eta_buyers)), a.exempt_makers, a.alloc_acts, a.rent_exporter, _re_epg_keys(a), _re_mub_names(a), _re_tm_keys(a)) == (b.goods, b.source, _re_eqkey(b), b.content, b.free, b.mu, b.idle_rent, b.with_gtape, b.block_sources, b.rent_importer, b.pace_rent, b.tax_to, _re_taxflows(b), sort(collect(keys(b.pace_shrink))), sort(collect(keys(b.cap_floor))), b.pace_own, b.block_buyers, b.rent_waste, b.cap_out_waste, sort(collect(keys(b.thrift))), sort(collect(keys(b.thrift_eta))), sort(collect(keys(b.thrift_cap))), sort(collect(b.thrift_eta_buyers)), b.exempt_makers, b.alloc_acts, b.rent_exporter, _re_epg_keys(b), _re_mub_names(b), _re_tm_keys(b))

_re_num(x) = (x isa Number && isfinite(Float64(x))) ? Float64(x) : NaN
_re_line(y, y0, v0, y1, v1) = y <= y0 ? v0 : y >= y1 ? v1 : v0 + (v1 - v0) * (y - y0) / (y1 - y0)
re_eps(rn::RareEarthNest, year) = _re_line(year, rn.start + rn.ramp_delay, rn.eps0, rn.eps_year + rn.ramp_delay, rn.eps_long)
re_sigm(rn::RareEarthNest, year) = _re_line(year, rn.start + rn.ramp_delay, rn.sigm0, rn.sigm_year + rn.ramp_delay, rn.sigm_long)
function re_epsg(rn::RareEarthNest, g, year)
    haskey(rn.eps_goods, g) || return re_eps(rn, year)
    s = get(rn.eps_goods_start, g, rn.start)   # the good's own clock (eps_goods_start), else the common one
    if rn.eps_goods_geometric
        sr, lr = rn.eps_goods[g]; y0 = s + rn.ramp_delay
        (lr > 0 && sr <= lr) || return _re_line(year, y0, sr, rn.eps_year + (s - rn.start) + rn.ramp_delay, lr)   # no speed implied: straight line
        return year <= y0 ? sr : lr - (lr - sr) * (1 - sr / lr)^(year - y0)
    end
    _re_line(year, s + rn.ramp_delay, rn.eps_goods[g][1], rn.eps_year + (s - rn.start) + rn.ramp_delay, rn.eps_goods[g][2])
end
_re_epg_keys(rn) = sort(collect(keys(rn.eps_goods)))
# sub_cap_minshare: buyer a's share of region r's base spending on good g (reference state)
function _re_subcap_share(ref, acts, g, a, r)
    v(x) = (q = _re_num(ref["qfa"][g, x, r]); p = _re_num(ref["pfa"][g, x, r]); (isfinite(q) && isfinite(p) && q > 0) ? p * q : 0.0)
    tot = sum(v(x) for x in acts); tot > 0 ? v(a) / tot : 0.0
end
re_phase(rn::RareEarthNest, year) = (year < rn.start || year > rn.stop) ? 0.0 : min(1.0, (year - rn.start + 1) / rn.phase_in)
# a block's cut in a dynamic year: its path's step, or cut × phase-in
# learning-by-doing factor A of activity a in region r this year (`home_learn_endo`)
function _re_learn_endo_A(rn, run, year::Int, a::String, r::String)
    haskey(rn.home_learn_endo, (a, r)) || return 1.0
    (run.phase == :policy && year != 0) || return 1.0
    b, st, _ = rn.home_learn_endo[(a, r)]; start = Int(st)
    year <= start && return 1.0
    tr(y) = get(rn.pace_tools_ref, (y, a, "qo", r)) do
        error("RareEarthNest: home_learn_endo needs pace_tools_ref qo rows for $a in $r in $y")
    end
    y0 = minimum(y for (y, g, k, r2) in keys(rn.pace_tools_ref) if g == a && k == "qo" && r2 == r)
    E = sum(tr(y) for y in y0:start-1; init=0.0)
    own = 0.0; pair = 0.0
    for y in start:year-1
        haskey(run.states, y) || error("RareEarthNest: home_learn_endo: no solved state for $y")
        own += _re_num(run.states[y]["qca"][a, a, r]); pair += tr(y)
    end
    A = ((E + own) / (E + pair))^b
    isfinite(A) || error("RareEarthNest: home_learn_endo: A not finite for $a in $r in $year")
    max(1.0, A)
end

# a block's cap multiplier this year (grow_paths): the step at or before the year, 1 before the first or with no path
function _re_grow(rn::RareEarthNest, b, year)
    haskey(rn.grow_paths, b) || return 1.0
    st = [x for x in rn.grow_paths[b] if x[1] <= year]
    isempty(st) ? 1.0 : st[end][2]
end
function re_block_cut(rn::RareEarthNest, b, c, year)
    haskey(rn.paths, b) || return c * re_phase(rn, year)
    year > rn.stop && return 0.0
    st = [x for x in rn.paths[b] if x[1] <= year]
    isempty(st) ? 0.0 : last(st)[2]
end

function _re_delete!(m, c)
    if c isa ConstraintRef
        is_valid(m, c) && delete(m, c)
    else
        foreach(x -> _re_delete!(m, x), c isa AbstractDict ? values(c) : c)
    end
end

# The capital-clearing row of region r, wherever it is kept: the core's container
# e_pe1[e, r] (on qfe), or AiTasks' flat list (ai_tasks.jl, "Factor markets and
# indices on qes": e in endwm, r in reg, rows with a valid qes cell, on qes).
# Checked against the row's own text, so a different row order in AiTasks fails here.
function _re_pe1_row(m, mc, cap, r)
    e1 = m[:e_pe1]
    e1 isa AbstractVector || return (e1[cap, r], false)
    qes = m[:qes]; acts = string.(collect(mc.sets["acts"])); i = 0
    for e in string.(collect(mc.sets["endwm"])), s in string.(collect(mc.sets["reg"]))
        any(a -> is_valid(m, qes[e, a, s]), acts) || continue
        i += 1
        (e, s) == (cap, r) || continue
        c = e1[i]
        occursin("qe[$cap,$r]", string(c)) || error("RareEarthNest: cap_floor: AiTasks' e_pe1 row $i is not capital in $r")
        return (c, true)
    end
    error("RareEarthNest: cap_floor: no capital-clearing row for $r")
end

# The CES unit-cost equation in calibrated-share form: log P − log P̄ against the
# components' prices relative to base (constant σ or a fixed variable)
function _re_price(m, lP, lPb, parts, sh, σ)
    rel = [p / pb for (p, pb) in parts]
    if σ isa Number && σ == 1
        return @constraint(m, lP - lPb == sum(sh[i] * log(rel[i]) for i in eachindex(rel)))
    end
    return @constraint(m, lP - lPb == log(sum(sh[i] * rel[i]^(1 - σ) for i in eachindex(rel))) / (1 - σ))
end

function extend_model!(rn::RareEarthNest, mc)
    m = mc.model
    haskey(object_dictionary(m), :re_qrest) && error("the model already has rare-earth equations")
    comm = string.(collect(mc.sets["comm"])); acts = string.(collect(mc.sets["acts"])); regs = string.(collect(mc.sets["reg"]))
    all(in(comm), rn.goods) || error("RareEarthNest needs the commodities $(join(rn.goods, ", ")) (rare_earths_data.jl)")
    bl = _re_blocks(rn)
    (rn.source in regs && all(b -> all(in(regs), b[3]) && all(in(regs), _re_src(rn, b[1])), bl)) || error("RareEarthNest: unknown source or destination region")
    all(b -> b[2] in rn.goods, bl) || error("RareEarthNest: a block's good is not in goods")
    allunique(_re_block_names(rn)) || error("RareEarthNest: block names must be distinct")
    all(in(_re_block_names(rn)), keys(rn.block_sources)) || error("RareEarthNest: block_sources names no block")
    all(v -> !isempty(v) && allunique(v), values(rn.block_sources)) || error("RareEarthNest: a block's sources must be distinct and not empty")
    # stack_buyers: buyer blocks leave this check (whole-flow blocks still may not share a flow); they are
    # checked against each other by (good, destination, buyer) cell instead
    flows = [(g, s, d) for (k, g, ds, _) in bl if !(rn.stack_buyers && haskey(rn.block_buyers, k)) for s in _re_src(rn, k) for d in ds if d != s]
    allunique(flows) || error("RareEarthNest: a flow is in more than one block")
    all(k -> haskey(rn.block_buyers, k), rn.buyer_cut_total) || error("RareEarthNest: buyer_cut_total names a block that is not a buyer block")
    if rn.stack_buyers
        (isempty(rn.exempt_makers) && isempty(rn.alloc_acts)) || error("RareEarthNest: stack_buyers is not built for exempt_makers or alloc_acts")
        bcell = [(g, d, a) for (k, g, ds, _) in bl if haskey(rn.block_buyers, k) for d in ds for a in rn.block_buyers[k]]
        allunique(bcell) || error("RareEarthNest: stack_buyers: two buyer blocks cap the same buyer's imports of a good in one destination")
    end
    all(in(_re_block_names(rn)), keys(rn.paths)) || error("RareEarthNest: a cut path names no block")
    all(in(_re_block_names(rn)), keys(rn.grow_paths)) || error("RareEarthNest: a grow path names no block")
    all(p -> issorted(first.(p)) && allunique(first.(p)) && all(x -> isfinite(x[2]) && x[2] >= 1, p), values(rn.grow_paths)) ||
        error("RareEarthNest: grow paths need years in order, once each, and multipliers >= 1")
    all(in(keys(rn.paths)), keys(rn.grow_paths)) || error("RareEarthNest: a grow path needs the block's cut path")
    all(p -> issorted(first.(p)) && allunique(first.(p)) && all(x -> 0 <= x[2] < 1, p), values(rn.paths)) ||
        error("RareEarthNest: a cut path must have distinct, sorted years and cuts in [0, 1)")
    ref = get!(mc.parameters, _RE_REF) do
        Dict(k => deepcopy(mc.data[k]) for k in ("qfa", "pfa", "qint", "pint", "γ_qfa", "qxs", "pmds", "qms", "pms", "txs", "tms", "pes", "pfactwld", "qesf", "ppriv", "tfm", "qfm", "qca"))
    end
    all(in(keys(ref)), ("pes", "pfactwld", "qesf", "ppriv")) || error("RareEarthNest: the reference state lacks pes, pfactwld, qesf or ppriv; attach the module afresh on the calibrated base")
    qfa, pfa, qint, pint, γ = m[:qfa], m[:pfa], m[:qint], m[:pint], m[:γ_qfa]
    has(v) = is_valid(m, v)
    if rn.with_gtape
        haskey(mc.parameters, "gtape_nest_cons") && any(x -> x isa GtapE, get(mc.parameters, _MODULES_KEY, ModelModule[])) ||
            error("RareEarthNest(with_gtape=true) needs GtapE attached first: list GtapE before RareEarthNest in the spec")
        trees, gcons = mc.parameters["gtape_trees"], mc.parameters["gtape_nest_cons"]
    else
        haskey(object_dictionary(m), :e_gtape) && error("RareEarthNest: GTAP-E is attached; use RareEarthNest(with_gtape=true)")
    end
    vars = Dict{String,Any}(k => @variable(m, [acts, regs], base_name = k) for k in ("re_qrest", "re_prest", "re_eps"))
    vars["re_sigm"] = @variable(m, [rn.goods, regs], base_name = "re_sigm")
    # eps_goods: the named goods' ε (fixed) and each CRESH nest's price multiplier log Λ̃ (free)
    epk = _re_epg_keys(rn)
    all(in(rn.goods), epk) || error("RareEarthNest: eps_goods names $(join(setdiff(epk, rn.goods), ", ")), not among the goods")
    if !isempty(epk)
        vars["re_epg"] = @variable(m, [epk, regs], base_name = "re_epg")
        vars["re_crl"] = @variable(m, [acts, regs], base_name = "re_crl")
    end
    names_ = _re_block_names(rn)
    vars["re_lam"] = @variable(m, [names_], base_name = "re_lam")
    vars["re_cap"] = @variable(m, [names_], base_name = "re_cap")
    mbn = _re_mub_names(rn)
    isempty(mbn) || (vars["re_lmub"] = @variable(m, [mbn], base_name = "re_lmub"))   # the continuation weight z: 1 at the start of the steps, 0 at the end
    isempty(mbn) || (vars["re_lmuo"] = @variable(m, [["all"]], base_name = "re_lmuo"))   # the same weight for the blocks' ceiling and capital-floor cells (mu_step_pace)
    # thrift shifters (fixed variables, set each year), one per (good, maker) and region
    tkeys = _re_thrift_keys(rn)
    for ((g, a), (sv, y0, n)) in rn.thrift
        (g in rn.goods && a in rn.content) || error("RareEarthNest: thrift on $g by $a: the good must be one of the goods and the maker a fixed-content buyer")
        (0 <= sv < 1 && n >= 1) || error("RareEarthNest: thrift on $g by $a: saving in [0, 1) and at least one year to full")
    end
    isempty(tkeys) || (vars["re_thr"] = @variable(m, [tkeys, regs], base_name = "re_thr"))
    # price-responsive thrift (thrift_eta): θ free, η_t and the baseline's log price ratio fixed
    for (g, η) in rn.thrift_eta
        g in rn.goods || error("RareEarthNest: thrift_eta on $g: not one of the goods")
        0 <= η < 1 || error("RareEarthNest: thrift_eta on $g: η must be in [0, 1)")
        any(((g2, _),) -> g2 == g, keys(rn.thrift)) && error("RareEarthNest: thrift and thrift_eta both on $g")
    end
    for (g, sv) in rn.sub_cap
        haskey(rn.thrift_eta, g) || error("RareEarthNest: sub_cap on $g needs a thrift_eta entry (η 0 is fine)")
        haskey(rn.thrift_cap, g) && error("RareEarthNest: sub_cap and thrift_cap both on $g")
        haskey(rn.eps_goods, g) || error("RareEarthNest: sub_cap on $g needs eps_goods for $g")
        0 < sv <= 1 || error("RareEarthNest: sub_cap on $g: sbar in (0, 1]")
    end
    (isempty(rn.sub_cap) || rn.sub_cap_years >= 1) || error("RareEarthNest: sub_cap_years must be >= 1")
    (rn.cap_hybrid && rn.cap_on_output) && error("RareEarthNest: cap_hybrid and cap_on_output are alternatives")
    (!rn.cap_hybrid || rn.cap_hybrid_k >= 1) || error("RareEarthNest: cap_hybrid_k must be >= 1")
    (!rn.pmax_all || rn.pmax_k >= 1) || error("RareEarthNest: pmax_k must be >= 1")
    (!rn.pmax_all || !rn.cap_on_output) || error("RareEarthNest: pmax_all and cap_on_output are alternatives")
    (!rn.sub_cap_onesided_log || rn.sub_cap_onesided) || error("RareEarthNest: sub_cap_onesided_log needs sub_cap_onesided")
    (!rn.sub_cap_onesided || (rn.sub_cap_k == 0 && !isempty(rn.sub_cap))) || error("RareEarthNest: sub_cap_onesided needs sub_cap with sub_cap_k 0")
    (rn.sub_cap_k == 0 || (2 <= rn.sub_cap_k <= 32 && iseven(Int(rn.sub_cap_k)) && isinteger(rn.sub_cap_k))) || error("RareEarthNest: sub_cap_k is 0 or an even whole number in 2-32 (even, so a price fall stays smooth)")
    tekeys = _re_teta_keys(rn, acts); tused = Set{Tuple{String,String}}()
    tmkeys = _re_tm_keys(rn); tmused = Set{String}()   # temporary thrift of the mu blocks' buyers (mu_step_thrift)
    if !isempty(tmkeys)
        for k in ("re_thm", "re_tetm", "re_trefm"); vars[k] = @variable(m, [tmkeys], base_name = k); end
    end
    for k in ("re_tht", "re_teta", "re_tref")
        isempty(tekeys) || (vars[k] = @variable(m, [tekeys, regs], base_name = k))
    end
    (isempty(rn.sub_cap) || isempty(tekeys)) || (vars["re_tsb"] = @variable(m, [tekeys, regs], base_name = "re_tsb"))
    foreach(((k, v),) -> (m[Symbol(k)] = v), vars)
    cons = ConstraintRef[]
    nests = Dict{Tuple{String,String},Vector{String}}()      # (a, r) => the rest's commodities
    for a in acts, r in regs
        has(qint[a, r]) || continue
        any(g -> has(qfa[g, a, r]), rn.goods) || continue
        xb(c) = _re_num(ref["qfa"][c, a, r]); pb(c) = _re_num(ref["pfa"][c, a, r])
        if rn.with_gtape
            # GTAP-E's non-energy intermediate nest of this buyer: its components (all
            # commodities) and σ (ESUBC); the rare-earth goods are in it, as non-energy
            haskey(trees, (a, r)) && haskey(trees[(a, r)], "int") || continue
            icomps, σc = trees[(a, r)]["int"]
            all(k == :comm for (k, _) in icomps) || error("RareEarthNest: GTAP-E's intermediate nest of $a in $r has a non-commodity part")
            any(g -> (:comm, g) in icomps, rn.goods) || continue
            rest = [c for (_, c) in icomps if !(c in rn.goods)]
            isempty(rest) && error("RareEarthNest: $a in $r buys only rare earths and magnets")
            nests[(a, r)] = rest
            _re_delete!(m, gcons[(a, r, "int")])
            # GTAP-E's composite: base value Σ p̄ x̄ at price 1 (gtap_e.jl outvars); both
            # modules must have taken their reference on the same state
            gref = mc.parameters["gtape_reference"]
            all(isapprox(xb(c) * pb(c), _re_num(gref["qfa"][c, a, r]) * _re_num(gref["pfa"][c, a, r]); rtol=1e-9) for (_, c) in icomps) ||
                error("RareEarthNest: its reference state differs from GTAP-E's for $a in $r; attach both on the calibrated base")
            qintb, pintb = sum(pb(c) * xb(c) for (_, c) in icomps), 1.0
        else
            rest = [c for c in comm if !(c in rn.goods) && has(qfa[c, a, r])]
            isempty(rest) && error("RareEarthNest: $a in $r buys only rare earths and magnets")
            nests[(a, r)] = rest
            _re_delete!(m, m[:e_qfa][a, r]); _re_delete!(m, m[:e_pint][a, r])
            # the rest: CES(ESUBC), composite price 1 in the base
            σc = Float64(mc.parameters["esubc"][a, r])
            qintb, pintb = _re_num(ref["qint"][a, r]), _re_num(ref["pint"][a, r])
        end
        Qr, Pr = vars["re_qrest"][a, r], vars["re_prest"][a, r]
        Qrb = sum(pb(c) * xb(c) for c in rest)
        for c in rest
            push!(cons, @constraint(m, log(qfa[c, a, r]) - log(Qr) - σc * (log(Pr) - log(pfa[c, a, r])) ==
                                       log(xb(c)) - log(Qrb) + σc * log(pb(c))))
        end
        push!(cons, _re_price(m, log(Pr), 0.0, [(pfa[c, a, r], pb(c)) for c in rest], [pb(c) * xb(c) for c in rest] ./ Qrb, σc))
        # the top: CES(ε) of the rest and the rare-earth inputs, with the core's γ_qfa
        ε = vars["re_eps"][a, r]
        gb = _re_num(ref["γ_qfa"][a, r])
        lQ, lP = log(qint[a, r]) - log(γ[a, r]), log(pint[a, r]) + log(γ[a, r])
        lQb, lPb = log(qintb) - log(gb), log(pintb) + log(gb)
        top = [(Qr, Pr, Qrb, 1.0); [(qfa[g, a, r], pfa[g, a, r], xb(g), pb(g)) for g in rn.goods if has(qfa[g, a, r])]]
        # thrift (input-saving shifter θ, fixed): the good's quantity x/θ and price p θ
        thr = Dict{Int,Any}(i => vars["re_thr"]["$(g)|$(a)", r] for (i, g) in enumerate([nothing; [g for g in rn.goods if has(qfa[g, a, r])]])
                   if g !== nothing && haskey(rn.thrift, (g, a)))
        # price-responsive thrift: log θ = -η_t (log p - log P_rest - the baseline's ratio)
        for (i, g) in enumerate([nothing; [g for g in rn.goods if has(qfa[g, a, r])]])
            (g === nothing || !haskey(rn.thrift_eta, g)) && continue
            (haskey(rn.thrift_eta_buyers, g) && !(a in rn.thrift_eta_buyers[g])) && continue
            k = "$(g)|$(a)"; θ = vars["re_tht"][k, r]; thr[i] = θ; push!(tused, (k, r))
            if haskey(rn.sub_cap, g) && (rn.sub_cap_minshare <= 0 || _re_subcap_share(ref, acts, g, a, r) >= rn.sub_cap_minshare)
                sbv = vars["re_tsb"][k, r]   # sub_cap: the ceiling of the year, a fixed variable (1 = uncapped form)
                if rn.sub_cap_k > 0
                    su = @expression(m, 1 - exp(-vars["re_teta"][k, r] * (log(pfa[g, a, r]) - log(Pr) - vars["re_tref"][k, r])))
                    push!(cons, @constraint(m, θ == 1 - su / (1 + (su / sbv)^rn.sub_cap_k)^(1 / rn.sub_cap_k)))
                elseif rn.sub_cap_onesided && rn.sub_cap_onesided_log
                    zr = @expression(m, log(pfa[g, a, r]) - log(Pr) - vars["re_tref"][k, r]); ηv = vars["re_teta"][k, r]
                    push!(cons, @constraint(m, log(θ) == log(1 - sbv + sbv * exp(-(ηv / sbv) * JuMP.op_max(zr, 0.0))) - ηv * JuMP.op_min(zr, 0.0)))
                elseif rn.sub_cap_onesided
                    zr = @expression(m, log(pfa[g, a, r]) - log(Pr) - vars["re_tref"][k, r])
                    push!(cons, @constraint(m, θ == JuMP.op_ifelse(JuMP.op_strictly_greater_than(zr, 0.0),
                        1 - sbv * (1 - exp(-(vars["re_teta"][k, r] / sbv) * zr)), exp(-vars["re_teta"][k, r] * zr))))
                else
                    push!(cons, @constraint(m, θ == 1 - sbv * (1 - exp(-(vars["re_teta"][k, r] / sbv) * (log(pfa[g, a, r]) - log(Pr) - vars["re_tref"][k, r])))))
                end
            elseif haskey(rn.thrift_cap, g)
                sb = rn.thrift_cap[g]
                push!(cons, @constraint(m, θ == 1 - sb * (1 - exp(-(vars["re_teta"][k, r] / sb) * (log(pfa[g, a, r]) - log(Pr) - vars["re_tref"][k, r])))))
            else
                push!(cons, @constraint(m, log(θ) == -vars["re_teta"][k, r] * (log(pfa[g, a, r]) - log(Pr) - vars["re_tref"][k, r])))
            end
        end
        # temporary thrift (mu_step_thrift): the same form, η stepped to 0 by the hook
        for (i, g) in enumerate([nothing; [g for g in rn.goods if has(qfa[g, a, r])]])
            g === nothing && continue
            k = "$(g)|$(a)|$(r)"; k in tmkeys || continue
            haskey(thr, i) && continue
            θ = vars["re_thm"][k]; thr[i] = θ; push!(tmused, k)
            ηt = vars["re_tetm"][k]; h0 = rn.mu_step_thrift_hold
            ηe = h0 > 0 ? JuMP.op_ifelse(JuMP.op_strictly_greater_than(ηt, h0 * rn.mu_step_thrift), rn.mu_step_thrift, ηt / h0) : ηt
            push!(cons, @constraint(m, log(θ) == -ηe * (log(pfa[g, a, r]) - log(Pr) - vars["re_trefm"][k])))
        end
        if !isempty(epk) && !(a in rn.content)
            # CRESH (eps_goods): own σ_i per input, common multiplier L = log Λ̃ (0 in the base)
            L = vars["re_crl"][a, r]
            sg = [ε; [haskey(rn.eps_goods, g) ? vars["re_epg"][g, r] : ε for g in rn.goods if has(qfa[g, a, r])]]
            lrel = [haskey(thr, i) ? log(p) + log(thr[i]) - log(p0) : log(p) - log(p0) for (i, (_, p, _, p0)) in enumerate(top)]
            for (i, (x, p, x0, p0)) in enumerate(top)
                lx = haskey(thr, i) ? log(x) - log(thr[i]) : log(x)
                push!(cons, @constraint(m, lx - log(x0) - (lQ - lQb) - sg[i] * (L - lrel[i]) == 0))
            end
            v = [x0 * p0 for (_, _, x0, p0) in top]; S = v ./ sum(v)
            # (exp((σ-1)u) - 1)/(σ-1), smooth through σ = 1 (its limit u; second-order series within 1e-4 of 1)
            push!(cons, @constraint(m, sum(S[i] * sg[i] * ifelse(abs(sg[i] - 1) < 1e-4, (L - lrel[i]) + 0.5 * (sg[i] - 1) * (L - lrel[i])^2,
                (exp((sg[i] - 1) * (L - lrel[i])) - 1) / ifelse(abs(sg[i] - 1) < 1e-4, 1.0, sg[i] - 1)) for i in eachindex(top)) == 0))
            push!(cons, @constraint(m, lP - lPb == log(sum(S[i] * exp(lrel[i] + sg[i] * (L - lrel[i])) for i in eachindex(top)))))
            continue
        end
        for (i, (x, p, x0, p0)) in enumerate(top)
            if haskey(thr, i)
                θ = thr[i]
                push!(cons, @constraint(m, log(x) - log(θ) - lQ - ε * (lP - log(p) - log(θ)) == log(x0) - lQb + ε * (log(p0) - lPb)))
            else
                push!(cons, @constraint(m, log(x) - lQ - ε * (lP - log(p)) == log(x0) - lQb + ε * (log(p0) - lPb)))
            end
        end
        v = [x0 * p0 for (_, _, x0, p0) in top]
        push!(cons, _re_price(m, lP, lPb, [(haskey(thr, i) ? p * thr[i] : p, p0) for (i, (_, p, _, p0)) in enumerate(top)], v ./ sum(v), ε))
    end
    # sourcing of ree and mag with σM as a fixed variable
    qxs, pmds, qms, pms = m[:qxs], m[:pmds], m[:qms], m[:pms]
    for g in rn.goods, r in regs
        src = [s for s in regs if has(qxs[g, s, r])]
        isempty(src) && continue
        _re_delete!(m, m[:e_qxs][g, r]); _re_delete!(m, m[:e_pms][g, r])
        σ = vars["re_sigm"][g, r]
        Qb, Pb = _re_num(ref["qms"][g, r]), _re_num(ref["pms"][g, r])
        for s in src
            push!(cons, @constraint(m, log(qxs[g, s, r]) - log(qms[g, r]) - σ * (log(pms[g, r]) - log(pmds[g, s, r])) ==
                                       log(_re_num(ref["qxs"][g, s, r])) - log(Qb) + σ * (log(_re_num(ref["pmds"][g, s, r])) - log(Pb))))
            LANE_CON[(string(g), string(s), string(r))] = cons[end]   # LANE_CLOSE (GTAPRD.jl): this lane's sourcing row
        end
        v = [_re_num(ref["pmds"][g, s, r]) * _re_num(ref["qxs"][g, s, r]) for s in src]
        push!(cons, _re_price(m, log(pms[g, r]), log(Pb), [(pmds[g, s, r], _re_num(ref["pmds"][g, s, r])) for s in src], v ./ sum(v), σ))
    end
    # the cap: the export-tax wedge on the capped flows, and the complementarity
    txs = m[:txs]; tms = m[:tms]
    all(in(_re_block_names(rn)), rn.rent_importer) || error("RareEarthNest: rent_importer names no block")
    isempty(rn.rent_importer) || haskey(ref, "tms") || error("RareEarthNest: the reference state has no tms, which rent_importer needs; attach the module afresh")
    # capped flows of each block as (source, destination)
    capped = Dict(k => [(s, d) for s in _re_src(rn, k) for d in ds if d != s && has(qxs[g, s, d])] for (k, g, ds, _) in bl)
    all(in(_re_block_names(rn)), keys(rn.block_buyers)) || error("RareEarthNest: block_buyers names no block")
    all(v -> !isempty(v) && allunique(v) && all(in(acts), v), values(rn.block_buyers)) || error("RareEarthNest: block_buyers: each block needs distinct activities of the model")
    isempty(intersect(keys(rn.block_buyers), rn.rent_importer)) || error("RareEarthNest: a buyer block's rent is the importer's already; leave it out of rent_importer")
    isempty(rn.block_buyers) || all(in(keys(ref)), ("tfm", "qfm")) || error("RareEarthNest: the reference state has no tfm or qfm, which block_buyers needs; attach the module afresh")
    tfm, qfm = m[:tfm], m[:qfm]
    # buyer cells of each buyer block, (activity, destination)
    # (cells with base imports only: a log of a zero import is undefined)
    bcells = Dict(k => [(a, d) for d in unique(last.(capped[k])) for a in rn.block_buyers[k]
                        if has(qfm[g, a, d]) && _re_num(ref["qfm"][g, a, d]) > 0] for (k, g, _, _) in bl if haskey(rn.block_buyers, k))
    # alloc_acts (see the field): by region, the goods a block can cut there (goods order), the anchor (the first
    # of them that two or more listed makers buy) and the makers that buy it; the variables. ω enters a block
    # buyer's tfm through its block equation below, every other cell in the alloc block further on.
    acells = Set{Tuple{String,String,String}}()
    if !isempty(rn.alloc_acts)
        all(in(acts), rn.alloc_acts) && allunique(rn.alloc_acts) || error("RareEarthNest: alloc_acts must be distinct activities of the model")
        all(in(rn.content), rn.alloc_acts) || error("RareEarthNest: alloc_acts must be fixed-content buyers (content)")
        bought(g, a, r) = has(qfa[g, a, r]) && _re_num(ref["qfa"][g, a, r]) > 0
        aregs = String[]; agoods = Dict{String,Vector{String}}(); aanch = Dict{String,String}(); aacts = Dict{String,Vector{String}}()
        for r in regs
            gs = [g for g in rn.goods if any(b -> b[2] == g && r in b[3] && !(r in _re_src(rn, b[1])), bl)]
            i = findfirst(g -> count(a -> bought(g, a, r), rn.alloc_acts) >= 2, gs)
            i === nothing && continue
            push!(aregs, r); agoods[r] = gs; aanch[r] = gs[i]; aacts[r] = [a for a in rn.alloc_acts if bought(gs[i], a, r)]
        end
        isempty(aregs) && error("RareEarthNest: alloc_acts: no region where a cut reaches two or more of $(join(rn.alloc_acts, ", ")) buying the same good")
        acells = Set((g, a, r) for r in aregs for a in aacts[r] for g in agoods[r] if has(qfa[g, a, r]))
        akeys = ["$a|$r" for r in aregs for a in aacts[r]]
        aw = @variable(m, [akeys], base_name = "re_aw"); ar = @variable(m, [akeys], base_name = "re_aref")
        arho = @variable(m, [aregs], base_name = "re_arho"); aon = @variable(m, [aregs], base_name = "re_aon")
        for (k, v) in (("re_aw", aw), ("re_aref", ar), ("re_arho", arho), ("re_aon", aon))
            m[Symbol(k)] = v; vars[k] = v
        end
    end
    owprem = Dict{String,Vector{Any}}()   # cap_out_waste: region => wedge revenue terms (filled in the pace block)
    outw = Dict{Tuple{String,String},Vector{Any}}()   # cap_on_output: (chip maker, region) => [(good, λ)]
    for (k, g, ds, _) in bl
        isempty(capped[k]) && error("RareEarthNest: no $g flows from $(join(_re_src(rn, k), ", ")) to $(join(ds, ", "))")
        λ = vars["re_lam"][k]
        if haskey(rn.block_buyers, k)
            isempty(bcells[k]) && error("RareEarthNest: block $k: none of $(join(rn.block_buyers[k], ", ")) imports $g in $(join(ds, ", "))")
            for (a, d) in bcells[k]
                if rn.cap_hybrid && a in ("ica", "icl", "icm") && haskey(rn.pace_goods, a) && is_valid(m, m[:qca][a, a, d]) && !((g, a, d) in acells)
                    cst = _re_num(ref["pfa"][g, a, d]) * _re_num(ref["qfa"][g, a, d]); va = _re_num(mc.data["pva"][a, d]) * _re_num(mc.data["qva"][a, d])
                    (cst > 0 && va > 0 && isfinite(va / cst)) || error("RareEarthNest: cap_hybrid $k $a $d: no value added or no cost of $g (VA $va, cost $cst)")
                    llmax = log1p(va / cst); kk = rn.cap_hybrid_k
                    println(stderr, "RareEarthNest: cap_hybrid $k $a $d λmax $(round(exp(llmax), sigdigits=4)) (VA/cost of $g)")
                    sp = @expression(m, log(1 + exp(kk * (log(λ) - llmax))) / kk)
                    push!(get!(outw, (a, d), Any[]), (g, λ, 1.0, sp))   # the part above λmax goes on the maker's output tax
                    push!(cons, @constraint(m, log(tfm[g, a, d]) == log(_re_num(ref["tfm"][g, a, d])) + log(λ) - sp))
                    continue
                end
                if rn.cap_on_output && a in ("ica", "icl", "icm") && haskey(rn.pace_goods, a) && is_valid(m, m[:qca][a, a, d]) && !((g, a, d) in acells)
                    wgt = 1.0
                    if rn.cap_out_weighted
                        qcar = haskey(ref, "qca") ? ref["qca"] : mc.data["qca"]   # stored references without qca: fall back to the data at build
                        inten(x) = (haskey(rn.pace_goods, x) && is_valid(m, m[:qca][x, x, d]) && _re_num(qcar[x, x, d]) > 0) ?
                            _re_num(ref["pfa"][g, x, d]) * _re_num(ref["qfa"][g, x, d]) / _re_num(qcar[x, x, d]) : 0.0
                        imax = maximum(inten(x) for x in ("ica", "icl", "icm"))
                        wgt = imax > 0 && isfinite(inten(a)) ? inten(a) / imax : 0.0
                        println(stderr, "RareEarthNest: cap_out_weighted $k $a $d weight $(round(wgt, sigdigits=4))")
                    end
                    push!(get!(outw, (a, d), Any[]), (g, λ, wgt))   # the wedge goes on the maker's output tax in the pace block below
                    push!(cons, @constraint(m, log(tfm[g, a, d]) == log(_re_num(ref["tfm"][g, a, d]))))
                    continue
                end
                if (g, a, d) in acells   # alloc_acts: the maker's own wedge on top of the block's
                    push!(cons, @constraint(m, log(tfm[g, a, d]) == log(_re_num(ref["tfm"][g, a, d])) + log(λ) + log(vars["re_aw"]["$a|$d"])))
                else
                    push!(cons, @constraint(m, log(tfm[g, a, d]) == log(_re_num(ref["tfm"][g, a, d])) + log(λ)))
                end
            end
            S = _re_src(rn, k)
            # the buyers' total imports; the cap allows for re-sourcing (before_solve!)
            Q = @expression(m, sum(qfm[g, a, d] for (a, d) in bcells[k]))
            a_ = log(λ); b_ = log(vars["re_cap"][k]) - log(Q)
            # the same exact non-cancelling form as the flow caps below
            if k in mbn   # mu continuation (mu_step): the smoothing is a fixed variable, stepped by the hook
                zk = vars["re_lmub"][k]   # μ = mu_step while z > 0.02 (until the cap is within 2% of its path's end: a small cut first binds late), then geometric to mu at z = 0
                μk = rn.mu_step_bump ? exp(log(rn.mu) + log(rn.mu_step / rn.mu) * 4 * zk * (1 - zk)) :
                     exp(log(rn.mu) + log(rn.mu_step / rn.mu) * JuMP.op_ifelse(JuMP.op_strictly_greater_than(zk, 0.02), 1.0, zk / 0.02))   # op_ form: a bare variable cannot be compared with `>`
                rbk = sqrt(a_^2 + b_^2 + μk^2)
                push!(cons, @constraint(m, ifelse(a_ + b_ > 0, (2 * a_ * b_ - μk^2) / (a_ + b_ + rbk), a_ + b_ - rbk) == 0))
                continue
            end
            rb_ = sqrt(a_^2 + b_^2 + rn.mu^2)
            push!(cons, @constraint(m, ifelse(a_ + b_ > 0, (2 * a_ * b_ - rn.mu^2) / (a_ + b_ + rb_), a_ + b_ - rb_) == 0))
            continue
        end
        for (s, d) in capped[k]
            if k in rn.rent_importer
                push!(cons, @constraint(m, log(tms[g, s, d]) == log(_re_num(ref["tms"][g, s, d])) + log(λ)))
            else
                push!(cons, @constraint(m, log(txs[g, s, d]) == log(_re_num(ref["txs"][g, s, d])) + log(λ)))
            end
        end
        a = log(λ); b = log(vars["re_cap"][k]) - log(sum(qxs[g, s, d] for (s, d) in capped[k]))
        # smoothed complementarity a + b - sqrt(a^2 + b^2 + mu^2) = 0: where a + b > 0
        # it is written in the equal non-cancelling form (2ab - mu^2) / (a + b + sqrt(a^2 + b^2 + mu^2)). The plain form loses its
        # derivative in λ to rounding once λ passes ~1e3 (1 - a/sqrt(a^2 + mu^2) below machine precision); same solution, same mu
        r_ = sqrt(a^2 + b^2 + rn.mu^2)
        push!(cons, @constraint(m, ifelse(a + b > 0, (2 * a * b - rn.mu^2) / (a + b + r_), a + b - r_) == 0))
    end
    # exempt makers of route blocks: their tfm takes the route wedges off their import price
    all(in(_re_block_names(rn)), keys(rn.exempt_makers)) || error("RareEarthNest: exempt_makers names no block")
    for k in keys(rn.exempt_makers)
        haskey(rn.block_buyers, k) && error("RareEarthNest: exempt_makers block $k is a buyer block")
        k in rn.rent_importer || error("RareEarthNest: exempt_makers block $k needs rent_importer (the wedge on tms)")
        all(in(acts), rn.exempt_makers[k]) || error("RareEarthNest: exempt_makers $k: unknown activity")
    end
    isempty(rn.exempt_makers) || all(in(keys(ref)), ("tfm", "qfm", "pmds")) || error("RareEarthNest: the reference state has no tfm, qfm or pmds, which exempt_makers needs; attach the module afresh")
    eroutes = Dict{Tuple{String,String},Set{String}}()   # (good, destination) => capped sources
    emakers = Dict{Tuple{String,String},Set{String}}()   # (good, destination) => exempt activities
    for (k, g, _, _) in bl
        haskey(rn.exempt_makers, k) || continue
        for (s, d) in capped[k]
            push!(get!(eroutes, (g, d), Set{String}()), s)
            union!(get!(emakers, (g, d), Set{String}()), rn.exempt_makers[k])
        end
    end
    ecells = Tuple{String,String,String}[]
    for ((g, d), S) in sort(collect(eroutes); by=first)
        all_s = [s for s in axes(qxs, 2) if has(qxs[g, s, d]) && _re_num(ref["qxs"][g, s, d]) > 0]
        for a in sort(collect(emakers[(g, d)]))
            (has(qfm[g, a, d]) && _re_num(ref["qfm"][g, a, d]) > 0) || continue
            push!(ecells, (g, a, d))
            pm_ = m[:pmds]
            V = @expression(m, sum(pm_[g, s, d] * qxs[g, s, d] for s in all_s))
            W = @expression(m, sum(pm_[g, s, d] * qxs[g, s, d] * (s in S ? _re_num(ref["tms"][g, s, d]) / tms[g, s, d] : 1.0) for s in all_s))
            push!(cons, @constraint(m, tfm[g, a, d] * V == _re_num(ref["tfm"][g, a, d]) * W))
        end
    end
    # capacity (the natural-resource endowment of the rare-earth and magnet makers): used
    # in full while it earns more than the idle rent, otherwise partly idle. With a fixed
    # endowment the CES value-added nest would drive the rent towards zero when a cut
    # squeezes a maker, which the levels model cannot reach (the solve fails).
    (0 < rn.idle_rent < 1) || error("RareEarthNest: idle_rent must be between 0 and 1")
    # The floor is real: relative to the world factor price index pfactwld, so the
    # model stays homogeneous of degree zero in prices.
    pes0, w0 = ref["pes"], _re_num(ref["pfactwld"])
    qes, qesf, pes, pw, eq3 = m[:qes], m[:qesf], m[:pes], m[:pfactwld], m[:e_qes3]
    capcells = Tuple{String,String}[]
    for g in rn.goods, r in regs
        g in rn.free && continue
        haskey(eq3, ("natres", g, r)) && is_valid(m, eq3["natres", g, r]) &&
            !(_re_num(ref["qesf"]["natres", g, r]) > 0 && _re_num(ref["pes"]["natres", g, r]) > 0 && _re_num(ref["ppriv"][r]) > 0) &&
            error("RareEarthNest: non-positive base capacity or rent for $g in $r")
        c = haskey(eq3, ("natres", g, r)) ? eq3["natres", g, r] : nothing
        if c === nothing || !is_valid(m, c)
            has(qint[g, r]) && @warn "RareEarthNest: $g in $r has output but no capacity (natres) cell; its capacity cannot stand idle"
            continue
        end
        delete(m, c)
        a = log(qesf["natres", g, r]) - log(qes["natres", g, r])
        b = log(pes["natres", g, r]) - log(pw) - log(rn.idle_rent * _re_num(pes0["natres", g, r]) / w0)
        push!(cons, @constraint(m, a + b - sqrt(a^2 + b^2 + rn.mu^2) == 0))
        push!(capcells, (g, r))
    end
    # the capacity itself (qesf, endogenous here): along GTAP-RD's natural-resource
    # supply curve in a baseline run, log(qesf/q̄) = κ (log(pes/ppriv) − l̄) with κ the
    # supply elasticity, solved with the model rather than in GTAP-RD's outer loop
    # (which oscillates for these small, linked activities); κ = 0 and q̄ the baseline's
    # capacity in a policy or static run, so the capacity stays at the baseline's level.
    cq = @variable(m, [rn.goods, regs], base_name = "re_cq"); cl = @variable(m, [rn.goods, regs], base_name = "re_cl")
    ck = @variable(m, [rn.goods], base_name = "re_ck")
    m[:re_cq] = cq; m[:re_cl] = cl; m[:re_ck] = ck
    vars["re_cq"] = cq; vars["re_cl"] = cl; vars["re_ck"] = ck
    pp = m[:ppriv]
    # lag_limit: a regional scale on the curve's slope (1 unless before_solve! sets it)
    cs = isempty(rn.lag_limit) ? nothing : @variable(m, [rn.goods, regs], base_name = "re_cs")
    cs === nothing || (m[:re_cs] = cs; vars["re_cs"] = cs)
    for (g, r) in capcells
        k = cs === nothing ? ck[g] : @expression(m, ck[g] * cs[g, r])
        push!(cons, @constraint(m, log(qesf["natres", g, r]) - log(cq[g, r]) - k * (log(pes["natres", g, r]) - log(pp[r]) - cl[g, r]) == 0))
    end
    cs === nothing || delete(m, VariableRef[cs[g, r] for g in rn.goods, r in regs if !((g, r) in capcells)])
    delete(m, VariableRef[x for g in rn.goods, r in regs if !((g, r) in capcells) for x in (cq[g, r], cl[g, r])])
    mc.parameters["ree_capacity"] = capcells
    # drop the composites of activities without a nest (in one call: one at a time
    # is very slow on the full model)
    delete(m, VariableRef[vars[k][a, r] for a in acts, r in regs, k in ("re_qrest", "re_prest", "re_eps") if !haskey(nests, (a, r))])
    isempty(epk) || delete(m, VariableRef[vars["re_crl"][a, r] for a in acts, r in regs if !haskey(nests, (a, r)) || a in rn.content])
    isempty(tekeys) || delete(m, VariableRef[vars[k][t, r] for t in tekeys, r in regs, k in ("re_tht", "re_teta", "re_tref") if !((t, r) in tused)])
    haskey(vars, "re_tsb") && delete(m, VariableRef[vars["re_tsb"][t, r] for t in tekeys, r in regs if !((t, r) in tused)])
    mc.parameters["ree_teta_cells"] = sort(collect(tused))
    isempty(tmkeys) || delete(m, VariableRef[vars[k][t] for t in tmkeys, k in ("re_thm", "re_tetm", "re_trefm") if !(t in tmused)])
    mc.parameters["ree_tm_cells"] = sort(collect(tmused))
    # the output ceiling (pace_goods): premium λo on the makers' output tax, and
    # λo >= 1, output <= ceiling, one of them with equality
    paid = Dict(r => Any[] for r in regs); got = Dict(r => Any[] for r in regs)   # at_xfer: pace_rent, tax_to
    if !isempty(rn.pace_goods)
        all(g -> g in rn.goods && g in rn.free, keys(rn.pace_goods)) || error("RareEarthNest: pace_goods must be goods listed in free")
        all(γ -> γ > 0, values(rn.pace_goods)) || error("RareEarthNest: pace_goods needs γ > 0")
        all(haskey(rn.pace_goods, g) && r in regs && γ > 0 for ((g, r), γ) in rn.pace_goods_reg) ||
            error("RareEarthNest: pace_goods_reg needs pace goods, known regions and γ > 0: $(rn.pace_goods_reg)")
        to, qca = m[:to], m[:qca]
        pcells = [(g, r) for g in sort(collect(keys(rn.pace_goods))) for r in regs if is_valid(m, qca[g, g, r])]
        isempty(pcells) && error("RareEarthNest: pace_goods: no region makes $(join(keys(rn.pace_goods), ", "))")
        pg = sort(collect(keys(rn.pace_goods)))
        ol = @variable(m, [pg, regs], base_name = "re_olam"); oc = @variable(m, [pg, regs], base_name = "re_ocap")
        m[:re_olam] = ol; m[:re_ocap] = oc; vars["re_olam"] = ol; vars["re_ocap"] = oc
        kregs = sort(collect(keys(rn.pace_keep_from)))
        all(in(regs), kregs) || error("RareEarthNest: pace_keep_from names a region not in the model")
        if !isempty(kregs)
            rpv = @variable(m, [pg, kregs], base_name = "re_rpay"); m[:re_rpay] = rpv; vars["re_rpay"] = rpv
        end
        pref = get!(mc.parameters, "ree_pace_ref") do
            Dict((g, r) => (_re_num(mc.data["to"][g, g, r]), _re_num(mc.data["qca"][g, g, r])) for (g, r) in pcells)
        end
        # the shrink floor (pace_shrink): λf <= 1 on the same tax power, and λf <= 1,
        # output >= floor, one of them with equality
        all(g -> g in pg, keys(rn.pace_shrink)) || error("RareEarthNest: pace_shrink names a good that is not a pace good")
        all(d -> 0 < d < 1, values(rn.pace_shrink)) || error("RareEarthNest: pace_shrink δ must be in (0, 1)")
        sg = sort(collect(keys(rn.pace_shrink)))
        if !isempty(sg)
            fl = @variable(m, [sg, regs], base_name = "re_oflam"); ff = @variable(m, [sg, regs], base_name = "re_ofloor")
            m[:re_oflam] = fl; m[:re_ofloor] = ff; vars["re_oflam"] = fl; vars["re_ofloor"] = ff
        end
        # mu continuation on the blocks' own ceiling / capital-floor cells (mu_step_pace)
        mucells = isempty(mbn) ? Set{Tuple{String,String}}() : Set((a, d) for k in mbn if haskey(bcells, k) for (a, d) in bcells[k] if a in pg)
        μo = if isempty(mucells)
            nothing
        else
            zo = vars["re_lmuo"]["all"]
            rn.mu_step_bump ? exp(log(rn.mu) + log(rn.mu_step_pace / rn.mu) * 4 * zo * (1 - zo)) :
            exp(log(rn.mu) + log(rn.mu_step_pace / rn.mu) * JuMP.op_ifelse(JuMP.op_strictly_greater_than(zo, 0.02), 1.0, zo / 0.02))
        end
        μc(g, r) = (g, r) in mucells ? μo : rn.mu
        # smoothed FB, optionally in the non-cancelling form (fb_noncancel; same equation)
        # (op_ forms: these are built outside the @constraint macro, where `>` and `ifelse` are not rewritten)
        _fb(a, b, μ) = rn.fb_noncancel ? JuMP.op_ifelse(JuMP.op_strictly_greater_than(a + b, 0.0), (2 * a * b - μ^2) / (a + b + sqrt(a^2 + b^2 + μ^2)), a + b - sqrt(a^2 + b^2 + μ^2)) : a + b - sqrt(a^2 + b^2 + μ^2)
        ow(g, r) = sum((length(x) == 4 ? x[4] : rn.cap_out_weighted ? log(1 + (x[2] - 1) * x[3]) : log(x[2])) for x in outw[(g, r)])   # cap_hybrid: x[4] = the output part   # cap_on_output wedges (only called where outw has the cell)
        for (g, r) in pcells
            if g in sg
                if haskey(outw, (g, r))
                    push!(cons, @constraint(m, log(to[g, g, r]) == log(pref[(g, r)][1]) + log(ol[g, r]) + log(m[:re_oflam][g, r]) + ow(g, r)))
                    rn.cap_out_waste && push!(get!(owprem, r, Any[]), @expression(m, qca[g, g, r] * m[:ps][g, g, r] * to[g, g, r] * (1 - exp(-ow(g, r)))))
                else
                    push!(cons, @constraint(m, log(to[g, g, r]) == log(pref[(g, r)][1]) + log(ol[g, r]) + log(m[:re_oflam][g, r])))
                end
                a = -log(m[:re_oflam][g, r]); b = log(qca[g, g, r]) - log(m[:re_ofloor][g, r])
                push!(cons, @constraint(m, _fb(a, b, rn.mu) == 0))
            else
                if haskey(outw, (g, r))
                    push!(cons, @constraint(m, log(to[g, g, r]) == log(pref[(g, r)][1]) + log(ol[g, r]) + ow(g, r)))
                    rn.cap_out_waste && push!(get!(owprem, r, Any[]), @expression(m, qca[g, g, r] * m[:ps][g, g, r] * to[g, g, r] * (1 - exp(-ow(g, r)))))
                else
                    push!(cons, @constraint(m, log(to[g, g, r]) == log(pref[(g, r)][1]) + log(ol[g, r])))
                end
            end
            a = log(ol[g, r]); b = log(oc[g, r]) - log(qca[g, g, r])
            push!(cons, @constraint(m, _fb(a, b, μc(g, r)) == 0))
        end
        delete(m, VariableRef[x for g in pg, r in regs if !((g, r) in pcells) for x in (ol[g, r], oc[g, r])])
        isempty(sg) || delete(m, VariableRef[x for g in sg, r in regs if !((g, r) in pcells) for x in (m[:re_oflam][g, r], m[:re_ofloor][g, r])])
        isempty(sg) || (mc.lower["re_oflam"] = 1e-8; mc.lower["re_ofloor"] = 1e-14)
        # the capital floor (cap_floor): the makers' capital price pes = λk pe, with
        # λk in [λmin, 1]; held capital H = qes + idle >= F; λk < 1 only where H = F; idle > 0
        # only where λk = λmin. Idle capital stays in the region's capital market (it is part
        # of qe) but cannot be hired by anyone, so it earns nothing.
        kg = sort(collect(keys(rn.cap_floor)))
        if !isempty(kg)
            all(in(pg), kg) || error("RareEarthNest: cap_floor names a good that is not a pace good")
            isempty(intersect(kg, sg)) || error("RareEarthNest: cap_floor and pace_shrink on the same good: $(intersect(kg, sg))")
            all(d -> 0 < d < 1, values(rn.cap_floor)) || error("RareEarthNest: cap_floor δ must be in (0, 1)")
            cap = only(string.(collect(mc.sets["endwc"])))
            qes_, pes_, pe_, qe_, qfe_ = m[:qes], m[:pes], m[:pe], m[:qe], m[:qfe]
            acts_ = string.(collect(mc.sets["acts"]))
            kcells = [(g, r) for (g, r) in pcells if g in kg && g in acts_ && is_valid(m, qes_[cap, g, r])]
            isempty(kcells) && error("RareEarthNest: cap_floor: no listed good uses capital in any region")
            kl = @variable(m, [kg, regs], base_name = "re_kflam"); kf = @variable(m, [kg, regs], base_name = "re_kfloor")
            ki = @variable(m, [kg, regs], base_name = "re_kidle")
            m[:re_kflam] = kl; m[:re_kfloor] = kf; m[:re_kidle] = ki
            vars["re_kflam"] = kl; vars["re_kfloor"] = kf; vars["re_kidle"] = ki
            lmin = rn.cap_floor_lmin
            1e-8 < lmin < 1 || error("RareEarthNest: cap_floor_lmin must be in (1e-8, 1): re_kflam is bounded below at 1e-8")
            for (g, r) in kcells
                _re_delete!(m, m[:e_qes1][cap, g, r])
                push!(cons, @constraint(m, log(pes_[cap, g, r]) == log(pe_[cap, r]) + log(kl[g, r])))
                a = -log(kl[g, r]); b = log(qes_[cap, g, r] + ki[g, r]) - log(kf[g, r])
                push!(cons, @constraint(m, _fb(a, b, μc(g, r)) == 0))
                a = log(kl[g, r]) - log(lmin); b = ki[g, r] / kf[g, r]
                push!(cons, @constraint(m, _fb(a, b, μc(g, r)) == 0))
            end
            # clearing with idle capital: qe = Σ qfe + Σ idle (in place of e_pe1's capital row)
            # (AiTasks owns e_pe1 in the runs of scenarios/ai_ci_link and clears on qes; the core clears on qfe)
            for r in unique(last.(kcells))
                row, onqes = _re_pe1_row(m, mc, cap, r)
                _re_delete!(m, row)
                αq = mc.data["α_qfe"]   # the core row's cells (build_model!: δ_evfp)
                used = onqes ? [a for a in acts_ if is_valid(m, qes_[cap, a, r])] :
                               [a for a in acts_ if !isnan(αq[cap, a, r]) && αq[cap, a, r] != 0]
                q = onqes ? qes_ : qfe_
                idle = [ki[g, r] for (g, s) in kcells if s == r]
                push!(cons, @constraint(m, log(qe_[cap, r]) == log(sum(q[cap, a, r] for a in used) + sum(idle))))
            end
            delete(m, VariableRef[x for g in kg, r in regs if !((g, r) in kcells) for x in (kl[g, r], kf[g, r], ki[g, r])])
            mc.lower["re_kflam"] = 1e-8; mc.lower["re_kfloor"] = 1e-14; mc.lower["re_kidle"] = 0.0
            mc.parameters["ree_kfloor"] = kcells
            get!(mc.parameters, "ree_kfloor_ref") do
                Dict((g, r) => _re_num(mc.data["qes"][cap, g, r]) for (g, r) in kcells)
            end
        end
        if !isempty(rn.pace_rent)
            haskey(object_dictionary(m), :at_xfer) || error("RareEarthNest: pace_rent needs AiTasks(transfer=true)")
            ps = m[:ps]
            for (g, (sh, rec, keep)) in rn.pace_rent
                g in pg || error("RareEarthNest: pace_rent names $g, not a pace good")
                0 < sh <= 1 || error("RareEarthNest: pace_rent share for $g must be in (0, 1]")
                (all(in(regs), keys(rec)) && all(in(regs), keep)) || error("RareEarthNest: pace_rent for $g names a region not in the model")
                (!isempty(rec) && isapprox(sum(values(rec)), 1; atol=1e-8) && all(>=(0), values(rec))) || error("RareEarthNest: pace_rent receivers' weights for $g must sum to 1")
            end
            # the premium's revenue in maker r: output at the makers' price x base tax power x (λo − 1)
            prem(g, r) = @expression(m, qca[g, g, r] * ps[g, g, r] * pref[(g, r)][1] * (ol[g, r] - 1))
            for g in sort(collect(keys(rn.pace_rent)))
                sh, rec, keep = rn.pace_rent[g]
                payers = [r for r in regs if (g, r) in pcells && !(r in keep)]
                isempty(payers) && error("RareEarthNest: pace_rent for $g: no maker pays")
                rpf(r) = haskey(rn.pace_keep_from, r) ? m[:re_rpay][g, r] : 1.0
                foreach(r -> push!(paid[r], @expression(m, sh * rpf(r) * prem(g, r))), payers)
                pool = @expression(m, sum(sh * rpf(r) * prem(g, r) for r in payers))
                foreach(((r, w),) -> push!(got[r], @expression(m, w * pool)), collect(rec))
            end
        end
        if !isempty(rn.pace_own)
            haskey(object_dictionary(m), :at_xfer) || error("RareEarthNest: pace_own needs AiTasks(transfer=true)")
            ps_ = m[:ps]
            premo(g, r) = @expression(m, qca[g, g, r] * ps_[g, g, r] * pref[(g, r)][1] * (ol[g, r] - 1))
            allunique([(g, mk) for (g, mk, _, _) in rn.pace_own]) || error("RareEarthNest: pace_own lists a good and maker twice")
            for (g, mk, sh, rec) in rn.pace_own
                (g in pg && (g, mk) in pcells) || error("RareEarthNest: pace_own: $mk makes no pace good $g")
                0 < sh <= 1 || error("RareEarthNest: pace_own share for $g in $mk must be in (0, 1]")
                (!isempty(rec) && all(in(regs), keys(rec)) && isapprox(sum(values(rec)), 1; atol=1e-8) && all(>=(0), values(rec))) ||
                    error("RareEarthNest: pace_own receivers for $g in $mk must be model regions with weights summing to 1")
                # what the maker region still holds after the designers' share (pace_rent)
                if haskey(rn.pace_keep_from, mk)
                    # dated keep: designers' share d = s_rent x rp, owners' = (1 - d) x sh x rp
                    rp = m[:re_rpay][g, mk]
                    srent = haskey(rn.pace_rent, g) && !(mk in rn.pace_rent[g][3]) ? rn.pace_rent[g][1] : 0.0
                    push!(paid[mk], @expression(m, (1 - srent * rp) * sh * rp * premo(g, mk)))
                    foreach(((r, w),) -> push!(got[r], @expression(m, w * (1 - srent * rp) * sh * rp * premo(g, mk))), collect(rec))
                    continue
                end
                left = haskey(rn.pace_rent, g) && !(mk in rn.pace_rent[g][3]) ? 1 - rn.pace_rent[g][1] : 1.0
                left > 0 || continue
                push!(paid[mk], @expression(m, left * sh * premo(g, mk)))
                foreach(((r, w),) -> push!(got[r], @expression(m, w * left * sh * premo(g, mk))), collect(rec))
            end
        end
        mc.parameters["ree_pace"] = pcells
        mc.lower["re_olam"] = 1e-8; mc.lower["re_ocap"] = 1e-14
    end
    # the output path ceiling outside the source (out_path): premium λh on the makers' output
    # tax, and λh >= 1, output <= C λh^κ, one of them with equality
    if !isempty(rn.out_path)
        hg = sort(collect(keys(rn.out_path)))
        all(g -> g in rn.goods && !(g in rn.free) && !haskey(rn.pace_goods, g), hg) ||
            error("RareEarthNest: out_path goods must be among the goods and not in free or pace_goods")
        for g in hg
            v = rn.out_path[g]
            (!isempty(v) && issorted(first.(v)) && allunique(first.(v)) && all(x -> isfinite(x[2]) && x[2] > 0, v)) ||
                error("RareEarthNest: out_path for $g needs years in order, once each, and positive indices")
        end
        (rn.out_path_k >= 0 && rn.out_path_k2 >= 0) || error("RareEarthNest: out_path_k and out_path_k2 must be >= 0")
        all(((g, k),) -> haskey(rn.out_path, g) && k >= 0, rn.out_path_k2_goods) || error("RareEarthNest: out_path_k2_goods needs goods with an out_path and κ >= 0")
        rn.out_path_hard_to_curve && !all(g -> g in rn.curve_goods, keys(rn.out_path_hard)) && error("RareEarthNest: out_path_hard_to_curve needs every hard good to be a curve good")
        all(((g, k),) -> haskey(rn.out_path, g) && k >= 0, rn.out_path_k_goods) || error("RareEarthNest: out_path_k_goods needs goods with an out_path and κ >= 0")
        all(((g, k),) -> haskey(rn.out_path, g) && k >= 0, rn.out_path_hard) || error("RareEarthNest: out_path_hard needs goods with an out_path and κ >= 0")
        for ((g, r), v) in rn.out_path_reg
            haskey(rn.out_path, g) || error("RareEarthNest: out_path_reg names $g, which has no out_path")
            (!isempty(v) && issorted(first.(v)) && allunique(first.(v)) && all(x -> isfinite(x[2]) && x[2] > 0, v)) ||
                error("RareEarthNest: out_path_reg for $g in $r needs years in order, once each, and positive indices")
        end
        to_, qca_ = m[:to], m[:qca]
        hcells = [(g, r) for g in hg for r in regs if r != rn.source && is_valid(m, qca_[g, g, r])]
        isempty(hcells) && error("RareEarthNest: out_path: no region outside $(rn.source) makes $(join(hg, ", "))")
        hl = @variable(m, [hg, regs], base_name = "re_hlam"); hc = @variable(m, [hg, regs], base_name = "re_hcap")
        hk = @variable(m, [hg, regs], base_name = "re_hk")
        m[:re_hlam] = hl; m[:re_hcap] = hc; m[:re_hk] = hk; vars["re_hlam"] = hl; vars["re_hcap"] = hc; vars["re_hk"] = hk
        href = get!(mc.parameters, "ree_hpath_ref") do
            Dict((g, r) => (_re_num(mc.data["to"][g, g, r]), _re_num(mc.data["qca"][g, g, r])) for (g, r) in hcells)
        end
        for (g, r) in hcells
            push!(cons, @constraint(m, log(to_[g, g, r]) == log(href[(g, r)][1]) + log(hl[g, r])))
            a = log(hl[g, r]); b = log(hc[g, r]) + hk[g, r] * log(hl[g, r]) - log(qca_[g, g, r])
            push!(cons, @constraint(m, a + b - sqrt(a^2 + b^2 + rn.mu^2) == 0))
        end
        delete(m, VariableRef[x for g in hg, r in regs if !((g, r) in hcells) for x in (hl[g, r], hc[g, r], hk[g, r])])
        mc.parameters["ree_hpath"] = hcells
        mc.lower["re_hlam"] = 1e-8; mc.lower["re_hcap"] = 1e-14
    end
    # tax_to: the exporters pay the fee revenue above the baseline's tax to the receivers
    if !isempty(rn.tax_to)
        haskey(object_dictionary(m), :at_xfer) || error("RareEarthNest: tax_to needs AiTasks(transfer=true)")
        (all(in(regs), keys(rn.tax_to)) && isapprox(sum(values(rn.tax_to)), 1; atol=1e-8) && all(>=(0), values(rn.tax_to))) ||
            error("RareEarthNest: tax_to must name model regions with weights summing to 1")
        qxs, pfob, txs = m[:qxs], m[:pfob], m[:txs]
        tflows = [(g, s, d) for (g, s, d) in _re_taxflows(rn) if s in regs && d in regs && has(qxs[g, s, d]) && has(txs[g, s, d])]
        isempty(tflows) && error("RareEarthNest: tax_to: the taxes name no flow with trade")
        t0 = Dict(f => _re_num(ref["txs"][f...]) for f in tflows)
        mc.parameters["ree_tax_ref"] = t0
        fee(g, s, d) = @expression(m, qxs[g, s, d] * pfob[g, s, d] * (1 - t0[(g, s, d)] / txs[g, s, d]))
        tot = Any[]
        for (g, s, d) in tflows
            push!(paid[s], fee(g, s, d)); push!(tot, fee(g, s, d))
        end
        foreach(((r, w),) -> push!(got[r], @expression(m, w * sum(tot))), collect(rn.tax_to))
    end
    # rent_exporter: the importer pays the premium of the listed blocks to their sellers (see the field)
    if !isempty(rn.rent_exporter)
        haskey(object_dictionary(m), :at_xfer) || error("RareEarthNest: rent_exporter needs AiTasks(transfer=true)")
        rn.rent_waste && error("RareEarthNest: rent_exporter and rent_waste together: the premium is either the sellers' or spent")
        all(in(_re_block_names(rn)), rn.rent_exporter) || error("RareEarthNest: rent_exporter names no block")
        allunique(rn.rent_exporter) || error("RareEarthNest: rent_exporter names a block twice")
        qfm_, pfm_, tfm_, tms_, pmds_, qxs_ = m[:qfm], m[:pfm], m[:tfm], m[:tms], m[:pmds], m[:qxs]
        bgood = Dict(b[1] => b[2] for b in bl)
        for k in rn.rent_exporter
            (haskey(rn.block_buyers, k) || k in rn.rent_importer) ||
                error("RareEarthNest: rent_exporter block $k is an export-tax block: its rent is the exporter's already")
        end
        # (so the cap premium does not go 100% to the seller region while the output-ceiling premium on the
        # same chip is split by ownership) A seller's share X of a premium on a pace good follows the same ownership split as that good's
        # ceiling premium: pace_rent's `share` of X to its receivers (the designers) unless the seller is
        # in its `keep`, then pace_own's `share` of the rest to the seller's foreign owners; the seller
        # region keeps what is left. For goods that are not pace goods (minerals) all of X goes to the seller.
        function credit!(s, g, X)
            if !haskey(rn.pace_goods, g)
                push!(got[s], X); return
            end
            if haskey(rn.pace_keep_from, s)
                # dated keep (pace_keep_from): the same split scaled by rp (1 pays as below, 0 all to s)
                rp = m[:re_rpay][g, s]
                srent = haskey(rn.pace_rent, g) && !(s in rn.pace_rent[g][3]) ? rn.pace_rent[g][1] : 0.0
                if srent > 0
                    _, rec, _ = rn.pace_rent[g]
                    foreach(((r, w),) -> push!(got[r], @expression(m, w * srent * rp * X)), collect(rec))
                end
                io = findfirst(o -> o[1] == g && o[2] == s, rn.pace_own)
                sown = io === nothing ? 0.0 : rn.pace_own[io][3]
                if sown > 0
                    rec2 = rn.pace_own[io][4]
                    foreach(((r, w),) -> push!(got[r], @expression(m, w * (1 - srent * rp) * sown * rp * X)), collect(rec2))
                end
                push!(got[s], @expression(m, (1 - srent * rp) * (1 - sown * rp) * X))
                return
            end
            left = 1.0
            if haskey(rn.pace_rent, g) && !(s in rn.pace_rent[g][3])
                sh, rec, _ = rn.pace_rent[g]
                foreach(((r, w),) -> push!(got[r], @expression(m, w * sh * X)), collect(rec))
                left = 1 - sh
            end
            io = findfirst(o -> o[1] == g && o[2] == s, rn.pace_own)
            if io !== nothing && left > 0
                _, _, sh2, rec2 = rn.pace_own[io]
                foreach(((r, w),) -> push!(got[r], @expression(m, w * left * sh2 * X)), collect(rec2))
                left *= 1 - sh2
            end
            left > 0 && push!(got[s], @expression(m, left * X))
            return
        end
        # the sellers' shares of a destination's capped imports of g from the sources S
        function sellers!(P, g, d, S)
            S = [s for s in S if has(qxs_[g, s, d])]
            isempty(S) && error("RareEarthNest: rent_exporter: no capped imports of $g into $d")
            push!(paid[d], P)
            if length(S) == 1
                credit!(S[1], g, P)
            else
                V = @expression(m, sum(qxs_[g, s, d] * pmds_[g, s, d] for s in S))
                foreach(s -> credit!(s, g, @expression(m, P * qxs_[g, s, d] * pmds_[g, s, d] / V)), S)
            end
        end
        xsrc = Dict{Tuple{String,String},Set{String}}()   # (good, destination) => sellers of exporter route blocks
        for k in rn.rent_exporter
            g = bgood[k]
            if haskey(rn.block_buyers, k)
                for (a, d) in bcells[k]
                    t0 = _re_num(ref["tfm"][g, a, d])
                    P = (g, a, d) in acells ? @expression(m, qfm_[g, a, d] * pfm_[g, a, d] * (1 - t0 * vars["re_aw"]["$a|$d"] / tfm_[g, a, d])) :
                                             @expression(m, qfm_[g, a, d] * pfm_[g, a, d] * (1 - t0 / tfm_[g, a, d]))
                    sellers!(P, g, d, [s for (s, d_) in capped[k] if d_ == d])
                end
            else
                for (s, d) in capped[k]
                    t0 = _re_num(ref["tms"][g, s, d])
                    P = @expression(m, qxs_[g, s, d] * pmds_[g, s, d] * (1 - t0 / tms_[g, s, d]))
                    push!(paid[d], P); credit!(s, g, P)
                    haskey(rn.exempt_makers, k) && push!(get!(xsrc, (g, d), Set{String}()), s)
                end
            end
        end
        # exempt makers' offset (a negative premium): netted from what their (good, destination)'s sellers earn
        for (g, a, d) in ecells
            ks = [k for (k, g_, _, _) in bl if g_ == g && haskey(rn.exempt_makers, k) && any(x -> x[2] == d, capped[k])]
            inx = [k in rn.rent_exporter for k in ks]
            (all(inx) || !any(inx)) || error("RareEarthNest: rent_exporter: the exempt blocks on $g into $d must all be in rent_exporter or none")
            any(inx) || continue
            t0 = _re_num(ref["tfm"][g, a, d])
            sellers!(@expression(m, qfm_[g, a, d] * pfm_[g, a, d] * (1 - t0 / tfm_[g, a, d])), g, d, sort(collect(xsrc[(g, d)])))
        end
        mc.parameters["ree_rent_exporter"] = copy(rn.rent_exporter)
    end
    if ((!isempty(rn.pace_rent) || !isempty(rn.pace_own)) && !isempty(rn.pace_goods)) || !isempty(rn.tax_to) || !isempty(rn.rent_exporter)
        xf = m[:at_xfer]
        # XFER_SCALE=1 (solver option, off by default): the same row divided by the region's base income,
        # so it is O(1) like the income row (ai_tasks _at_income_constraint). Unscaled it is in USD m
        # (large next to the other rows for a big region); same equation and solution.
        xsc = get(ENV, "XFER_SCALE", "0") == "1"
        for r in regs
            y0 = xsc ? (try Float64(mc.data["y"][r]) catch; 1.0 end) : 1.0
            (isfinite(y0) && y0 > 0) || (y0 = 1.0)
            push!(cons, @constraint(m, xf[r] / y0 == (sum(got[r]; init=0.0) - sum(paid[r]; init=0.0)) / y0))
        end
    end
    # pro rata sharing of short goods among the listed makers (alloc_acts, REE_ALLOC=prorata; see the field)
    if !isempty(rn.alloc_acts)
        tfd_, tfm_, qfd_, qfm_, pfd_, pfm_ = m[:tfd], m[:tfm], m[:qfd], m[:qfm], m[:pfd], m[:pfm]
        aw, ar, arho, aon = vars["re_aw"], vars["re_aref"], vars["re_arho"], vars["re_aon"]
        bset = Set((g, a, d) for (k, g, _, _) in bl if haskey(bcells, k) for (a, d) in bcells[k])
        taken = Set{Tuple{String,String,String}}(ecells)
        union!(taken, [(g, a, d) for (g, _, dst, buyers, _, _) in rn.buyer_taxes for d in dst for a in buyers])
        dcells = Tuple{String,String,String}[]; mcells = Tuple{String,String,String}[]; bmcells = Tuple{String,String,String}[]
        for c in sort(collect(acells))
            c in taken && error("RareEarthNest: alloc_acts: $(c[2])'s purchases of $(c[1]) in $(c[3]) already carry a buyer wedge (exempt maker or buyer tax)")
            has(qfd_[c...]) && has(tfd_[c...]) && push!(dcells, c)
            # a block buyer's imports: ω is in the block equation already
            has(qfm_[c...]) && has(tfm_[c...]) && push!(c in bset ? bmcells : mcells, c)
        end
        ckeys(cs) = ["$g|$a|$r" for (g, a, r) in cs]
        ad = @variable(m, [ckeys(dcells)], base_name = "re_at0d"); am = @variable(m, [ckeys(mcells)], base_name = "re_at0m")
        m[:re_at0d] = ad; m[:re_at0m] = am; vars["re_at0d"] = ad; vars["re_at0m"] = am
        net = Dict(r => Any[] for r in aregs); tot = Dict(r => Any[] for r in aregs)
        for (cs, t_, q_, p_, t0) in ((dcells, tfd_, qfd_, pfd_, ad), (mcells, tfm_, qfm_, pfm_, am), (bmcells, tfm_, qfm_, pfm_, nothing)), (g, a, r) in cs
            ω = aw["$a|$r"]
            t0 === nothing || push!(cons, @constraint(m, log(t_[g, a, r]) == log(t0["$g|$a|$r"]) + log(ω)))
            push!(net[r], @expression(m, q_[g, a, r] * p_[g, a, r] * (1 - 1 / ω))); push!(tot[r], @expression(m, q_[g, a, r] * p_[g, a, r]))
        end
        for r in aregs
            on = aon[r]; g = aanch[r]
            for a in aacts[r]
                # the ratio of the anchor's use to the reference when on; ω = 1 when off
                push!(cons, @constraint(m, on * (log(qfa[g, a, r]) - log(ar["$a|$r"]) - log(arho[r])) + (1 - on) * log(aw["$a|$r"]) == 0))
            end
            # the wedges' net revenue is zero when on (scaled by the makers' spending on the goods); ρ = 1 when off
            push!(cons, @constraint(m, on * sum(net[r]) / sum(tot[r]) + (1 - on) * log(arho[r]) == 0))
        end
        mc.parameters["ree_alloc"] = (aregs, agoods, aanch, aacts, dcells, mcells)
        mc.lower["re_aw"] = 1e-6; mc.lower["re_arho"] = 1e-8; mc.lower["re_aref"] = 1e-14
        mc.upper["tfd"] = max(get(mc.upper, "tfd", 100.0), 1e6); mc.upper["tfm"] = max(get(mc.upper, "tfm", 100.0), 1e8)
    end
    # pmax_all: the USGS price maximum for every buyer (see the field)
    if rn.pmax_all
        tfd_, tfm_, qfd_, qfm_, to_, qca_ = m[:tfd], m[:tfm], m[:qfd], m[:qfm], m[:to], m[:qca]
        pgs = isempty(rn.sub_cap) ? rn.goods : [g for g in rn.goods if haskey(rn.sub_cap, g)]
        skipa = Set{String}(rn.content); union!(skipa, keys(rn.pace_goods)); union!(skipa, keys(rn.out_path))
        ptaken = Set{Tuple{String,String,String}}(ecells)
        for (k, g, _, _) in bl
            haskey(bcells, k) && foreach(((a, d),) -> push!(ptaken, (g, a, d)), bcells[k])
        end
        union!(ptaken, [(g, a, d) for (g, _, dst, buyers, _, _) in rn.buyer_taxes for d in dst for a in buyers])
        if haskey(mc.parameters, "ree_alloc")
            union!(ptaken, mc.parameters["ree_alloc"][5]); union!(ptaken, mc.parameters["ree_alloc"][6])
        end
        pcl = Tuple{String,String,String}[]; llm = Dict{String,Float64}()
        for g in pgs, a in acts, d in regs
            (a in skipa || (g, a, d) in ptaken) && continue
            has(qfa[g, a, d]) || continue
            cst = _re_num(ref["pfa"][g, a, d]) * _re_num(ref["qfa"][g, a, d]); va = _re_num(mc.data["pva"][a, d]) * _re_num(mc.data["qva"][a, d])
            (cst > 0 && va > 0 && isfinite(va / cst)) || continue
            push!(pcl, (g, a, d)); llm["$g|$a|$d"] = log1p(va / cst)
        end
        isempty(pcl) && error("RareEarthNest: pmax_all: no buyer cells")
        pk = ["$g|$a|$d" for (g, a, d) in pcl]
        dk = [k for (k, (g, a, d)) in zip(pk, pcl) if has(qfd_[g, a, d]) && has(tfd_[g, a, d])]
        mk = [k for (k, (g, a, d)) in zip(pk, pcl) if has(qfm_[g, a, d]) && has(tfm_[g, a, d])]
        ad_ = sort(unique([(a, d) for (_, a, d) in pcl]))
        ok = ["$c|$a|$d" for (a, d) in ad_ for c in comm if has(qca_[c, a, d]) && has(to_[c, a, d])]
        for (k, v) in (("re_pw", @variable(m, [pk], base_name = "re_pw")), ("re_pref", @variable(m, [pk], base_name = "re_pref")),
                       ("re_p0d", @variable(m, [dk], base_name = "re_p0d")), ("re_p0m", @variable(m, [mk], base_name = "re_p0m")),
                       ("re_pto", @variable(m, [ok], base_name = "re_pto")), ("re_pon", @variable(m, [["all"]], base_name = "re_pon")))
            m[Symbol(k)] = v; vars[k] = v
        end
        PW, PR, pon_, pkk = vars["re_pw"], vars["re_pref"], vars["re_pon"]["all"], rn.pmax_k
        for (k, (g, a, d)) in zip(pk, pcl)
            px = @expression(m, log(pfa[g, a, d]) - PR[k] + log(PW[k]) - llm[k])
            # stable softplus_k(x) = max(x, 0) + log(1 + exp(-k |x|)) / k
            push!(cons, @constraint(m, log(PW[k]) == pon_ * (JuMP.op_max(px, 0.0) + log(1 + exp(-pkk * abs(px))) / pkk)))
        end
        for k in dk
            g, a, d = String.(split(k, "|")); push!(cons, @constraint(m, log(tfd_[g, a, d]) == log(vars["re_p0d"][k]) - log(PW[k])))
        end
        for k in mk
            g, a, d = String.(split(k, "|")); push!(cons, @constraint(m, log(tfm_[g, a, d]) == log(vars["re_p0m"][k]) - log(PW[k])))
        end
        pkset = Set(pk)
        for k in ok
            c, a, d = String.(split(k, "|"))
            pws = [PW["$g|$a|$d"] for g in pgs if "$g|$a|$d" in pkset]
            push!(cons, @constraint(m, log(to_[c, a, d]) == log(vars["re_pto"][k]) + sum(log(w) for w in pws)))
        end
        mc.parameters["ree_pmax"] = (pk, dk, mk, ok)
        println(stderr, "RareEarthNest: pmax_all ", length(pk), " buyer cells, ", length(ok), " output-tax cells, λmax range ",
                round(exp(minimum(values(llm))), sigdigits=3), "-", round(exp(maximum(values(llm))), sigdigits=3))
        _re_pmax_data!(rn, mc)
        mc.lower["re_pw"] = 1e-8
        mc.upper["tfd"] = max(get(mc.upper, "tfd", 100.0), 1e6); mc.upper["tfm"] = max(get(mc.upper, "tfm", 100.0), 1e8)
        mc.upper["to"] = max(get(mc.upper, "to", 100.0), 1e6)
    end
    # rent_waste: the import premium spent on real resources (see the field)
    if rn.rent_waste || (rn.cap_out_waste && !isempty(owprem))
        tfm_, qfm_, pfm_, tms_, pmds_, qxs_ = m[:tfm], m[:qfm], m[:pfm], m[:tms], m[:pmds], m[:qxs]
        γq, qo_, po_ = m[:γ_qintva], m[:qo], m[:po]
        Rt = Dict(r => Any[] for r in regs)
        for (r, v) in owprem, x in v   # cap_out_waste: the output wedge's revenue
            push!(Rt[r], x)
        end
        for (k, g, _, _) in (rn.rent_waste ? bl : eltype(bl)[])
            if haskey(rn.block_buyers, k)
                for (a, d) in bcells[k]
                    t0 = _re_num(ref["tfm"][g, a, d])
                    if (g, a, d) in acells   # alloc_acts: the block's premium only (the maker's ω nets to zero)
                        push!(Rt[d], @expression(m, qfm_[g, a, d] * pfm_[g, a, d] * (1 - t0 * vars["re_aw"]["$a|$d"] / tfm_[g, a, d])))
                    else
                        push!(Rt[d], @expression(m, qfm_[g, a, d] * pfm_[g, a, d] * (1 - t0 / tfm_[g, a, d])))
                    end
                end
            elseif k in rn.rent_importer
                for (s_, d) in capped[k]
                    t0 = _re_num(ref["tms"][g, s_, d])
                    push!(Rt[d], @expression(m, qxs_[g, s_, d] * pmds_[g, s_, d] * (1 - t0 / tms_[g, s_, d])))
                end
            end
        end
        # exempt makers' offset (a subsidy: negative premium)
        for (g, a, d) in (rn.rent_waste ? ecells : eltype(ecells)[])
            t0 = _re_num(ref["tfm"][g, a, d])
            push!(Rt[d], @expression(m, qfm_[g, a, d] * pfm_[g, a, d] * (1 - t0 / tfm_[g, a, d])))
        end
        # buyer taxes (LINK_DENY): the tax power over the baseline's of the year (re_wtb, data)
        tcells = rn.rent_waste ? sort(unique([(g, a, d) for (g, _, dst, buyers, _, _) in rn.buyer_taxes for d in dst for a in buyers if has(qfm_[g, a, d])])) : Tuple{String,String,String}[]
        if !isempty(tcells)
            tids = string.(1:length(tcells))
            wtb = @variable(m, [tids], base_name = "re_wtb"); m[:re_wtb] = wtb; vars["re_wtb"] = wtb
            for (i, (g, a, d)) in enumerate(tcells)
                push!(Rt[d], @expression(m, qfm_[g, a, d] * pfm_[g, a, d] * (1 - wtb[tids[i]] / tfm_[g, a, d])))
            end
            mc.lower["re_wtb"] = 1e-8
        end
        wregs = sort([r for r in regs if !isempty(Rt[r])])
        isempty(wregs) && error("RareEarthNest: rent_waste/cap_out_waste: no capped or denied imports and no output wedge (no premium to spend)")
        wacts = Dict(r => [a for a in acts if has(γq[a, r])] for r in wregs)
        wz = @variable(m, [wregs], base_name = "re_wz"); ws = @variable(m, [wregs], base_name = "re_ws")
        wg = @variable(m, [acts, wregs], base_name = "re_wg0")
        delete(m, VariableRef[wg[a, r] for a in acts, r in wregs if !(a in wacts[r])])
        m[:re_wz] = wz; m[:re_ws] = ws; m[:re_wg0] = wg; vars["re_wz"] = wz; vars["re_ws"] = ws; vars["re_wg0"] = wg
        for r in wregs
            for a in wacts[r]
                push!(cons, @constraint(m, log(γq[a, r]) == log(wg[a, r]) + log(wz[r])))
            end
            V = @expression(m, sum(po_[a, r] * qo_[a, r] for a in wacts[r]))
            push!(cons, @constraint(m, (1 - wz[r]) * V == wz[r] * (sum(Rt[r]) - ws[r])))
        end
        mc.parameters["ree_waste"] = (wregs, wacts, tcells)
        mc.lower["re_wz"] = 1e-3; mc.lower["re_wg0"] = 1e-12
    end
    m[:e_ree] = cons
    mc.parameters["ree_nests"] = nests
    mc.parameters["ree_capped"] = capped
    mc.parameters["ree_buyer_cells"] = bcells
    mc.parameters["ree_exempt_cells"] = ecells
    isempty(rn.block_buyers) || (mc.upper["tfm"] = max(get(mc.upper, "tfm", 100.0), 1e8))   # 1e8: a 90% cut at σ < 1 needs wedges past 1e6
    for k in ("re_qrest", "re_prest", "re_lam")
        mc.lower[k] = k == "re_qrest" ? 1e-14 : 1e-8
    end
    mc.lower["re_cap"] = 1e-14
    mc.lower["re_cq"] = 1e-14
    # the flat floor on these quantities would sit above the equilibrium of token cells (China's 1e-3 yt import
    # split over its users, oth_cn dust at 1e-9..1e-15), which a cut drives towards 1e-15 at the GTAP σ: with it
    # e_qfdqfm[yt,yt,chn] is infeasible (log gap ~35). Floor 1e-16 here.
    for k in ("qfm", "qfd", "qxs")
        mc.lower[k] = min(get(mc.lower, k, 1e-8), 1e-16)
    end
    isempty(rn.thrift_eta) || (mc.lower["re_tht"] = 1e-12)
    isempty(_re_tm_keys(rn)) || (mc.lower["re_thm"] = 1e-8)   # θ inside a log; 1 at the solution
    # the wedge can be large: the core bounds every tax power at
    # 100; the other txs cells are fixed, so a higher bound changes nothing else
    mc.upper["txs"] = max(get(mc.upper, "txs", 100.0), 1e8)
    isempty(rn.rent_importer) || (mc.upper["tms"] = max(get(mc.upper, "tms", 100.0), 1e8))
    # the elasticities sit at or above 0 (ε = 0 for fixed content)
    delete!(mc.data, "re_qrest")
    ensure_data!(rn, mc)
    return nothing
end

# Start values and the module's data, when missing (after mc.data is reset).
# the output ceiling's data when missing: no premium, ceiling out of reach
function _re_pace_data!(rn::RareEarthNest, mc)
    isempty(rn.pace_goods) || _re_rpay_data!(rn, mc)
    (isempty(rn.pace_goods) || haskey(mc.data, "re_olam")) && return nothing
    pg = sort(collect(keys(rn.pace_goods))); regs = string.(collect(mc.sets["reg"]))
    ol = NamedArray(fill(NaN, length(pg), length(regs)), (pg, regs)); oc = copy(ol)
    for (g, r) in mc.parameters["ree_pace"]
        ol[g, r] = 1.0; oc[g, r] = 1000 * mc.parameters["ree_pace_ref"][(g, r)][2]
    end
    mc.data["re_olam"] = ol; mc.data["re_ocap"] = oc
    return nothing
end
# pace_keep_from's switch: 1 everywhere (pays as without it) until the yearly update sets it
function _re_rpay_data!(rn::RareEarthNest, mc)
    (isempty(rn.pace_keep_from) || haskey(mc.data, "re_rpay")) && return nothing
    pg = sort(collect(keys(rn.pace_goods))); kr = sort(collect(keys(rn.pace_keep_from)))
    mc.data["re_rpay"] = NamedArray(ones(length(pg), length(kr)), (pg, kr))
    return nothing
end

# the output path ceiling's data when missing: no premium, ceiling out of reach
function _re_hpath_data!(rn::RareEarthNest, mc)
    (isempty(rn.out_path) || haskey(mc.data, "re_hlam")) && return nothing
    hg = sort(collect(keys(rn.out_path))); regs = string.(collect(mc.sets["reg"]))
    hl = NamedArray(fill(NaN, length(hg), length(regs)), (hg, regs)); hc = copy(hl); hk = copy(hl)
    for (g, r) in mc.parameters["ree_hpath"]
        hl[g, r] = 1.0; hc[g, r] = 1000 * mc.parameters["ree_hpath_ref"][(g, r)][2]; hk[g, r] = get(rn.out_path_k_goods, g, rn.out_path_k)
    end
    mc.data["re_hlam"] = hl; mc.data["re_hcap"] = hc; mc.data["re_hk"] = hk
    return nothing
end
# the path index of year y: linear between the points, flat outside them
# the index points of good g's output path in region r: out_path_reg (g, r), else (g, "*"), else out_path[g]
re_out_path(rn, g, r) = get(rn.out_path_reg, (g, r)) do
    get(rn.out_path_reg, (g, "*"), rn.out_path[g])
end
function re_path_index(v::Vector{Tuple{Int,Float64}}, y::Int)
    y <= v[1][1] && return v[1][2]
    y >= v[end][1] && return v[end][2]
    i = findlast(x -> x[1] <= y, v)
    (y0, a), (y1, b) = v[i], v[i+1]
    a + (b - a) * (y - y0) / (y1 - y0)
end

# the shrink floor's data when missing: no wedge, floor out of reach
function _re_shrink_data!(rn::RareEarthNest, mc)
    isempty(rn.pace_shrink) && return nothing
    sg = sort(collect(keys(rn.pace_shrink))); regs = string.(collect(mc.sets["reg"]))
    # a state solved with other shrink goods (a baseline copied by BASELINE_FROM): rebuild
    haskey(mc.data, "re_oflam") && names(mc.data["re_oflam"], 1) == sg && return nothing
    fl = NamedArray(fill(NaN, length(sg), length(regs)), (sg, regs)); ff = copy(fl)
    for (g, r) in mc.parameters["ree_pace"]
        g in sg || continue
        fl[g, r] = 1.0; ff[g, r] = 1e-6 * mc.parameters["ree_pace_ref"][(g, r)][2]
    end
    mc.data["re_oflam"] = fl; mc.data["re_ofloor"] = ff
    return nothing
end

# cap_floor's data when missing (or built for other goods): λk 1, no idle capital, floor slack
function _re_kfloor_data!(rn::RareEarthNest, mc)
    isempty(rn.cap_floor) && return nothing
    kg = sort(collect(keys(rn.cap_floor))); regs = string.(collect(mc.sets["reg"]))
    haskey(mc.data, "re_kflam") && names(mc.data["re_kflam"], 1) == kg && return nothing
    kl = NamedArray(fill(NaN, length(kg), length(regs)), (kg, regs)); kf = copy(kl); ki = copy(kl)
    for (g, r) in mc.parameters["ree_kfloor"]
        kl[g, r] = 1.0; ki[g, r] = 0.0; kf[g, r] = 1e-6 * mc.parameters["ree_kfloor_ref"][(g, r)]
    end
    mc.data["re_kflam"] = kl; mc.data["re_kfloor"] = kf; mc.data["re_kidle"] = ki
    return nothing
end

# rent_waste's data when missing (or built for other cells): z 1, no slack, γ as in the data
_re_waste_on(rn::RareEarthNest, mc) = (rn.rent_waste || rn.cap_out_waste) && haskey(mc.parameters, "ree_waste")
function _re_waste_data!(rn::RareEarthNest, mc)
    _re_waste_on(rn, mc) || return nothing
    wregs, wacts, tcells = mc.parameters["ree_waste"]
    acts = string.(collect(mc.sets["acts"]))
    ok = haskey(mc.data, "re_wz") && names(mc.data["re_wz"], 1) == wregs && haskey(mc.data, "re_wg0") &&
         (isempty(tcells) || (haskey(mc.data, "re_wtb") && length(mc.data["re_wtb"]) == length(tcells)))
    ok && return nothing
    mc.data["re_wz"] = NamedArray(ones(length(wregs)), (wregs,))
    mc.data["re_ws"] = NamedArray(zeros(length(wregs)), (wregs,))
    g0 = NamedArray(fill(NaN, length(acts), length(wregs)), (acts, wregs))
    for r in wregs, a in wacts[r]
        g0[a, r] = _re_num(mc.data["γ_qintva"][a, r])
    end
    mc.data["re_wg0"] = g0
    isempty(tcells) || (mc.data["re_wtb"] = NamedArray([_re_num(mc.data["tfm"][c...]) for c in tcells], (string.(1:length(tcells)),)))
    return nothing
end

# alloc_acts' data when missing: off (ω 1, ρ 1), the no-wedge tax powers and the reference at the state's own
function _re_alloc_data!(rn::RareEarthNest, mc)
    (isempty(rn.alloc_acts) || !haskey(mc.parameters, "ree_alloc")) && return nothing
    aregs, _, aanch, aacts, dcells, mcells = mc.parameters["ree_alloc"]
    akeys = ["$a|$r" for r in aregs for a in aacts[r]]
    haskey(mc.data, "re_aw") && names(mc.data["re_aw"], 1) == akeys && return nothing
    vec(ks, f) = NamedArray([f(k) for k in ks], (ks,))
    pos(x) = (v = _re_num(x); isfinite(v) && v > 0 ? v : 1.0)
    mc.data["re_aw"] = vec(akeys, _ -> 1.0)
    mc.data["re_aref"] = vec(akeys, k -> ((a, r) = split(k, "|"); pos(mc.data["qfa"][aanch[r], a, r])))
    mc.data["re_at0d"] = vec(["$g|$a|$r" for (g, a, r) in dcells], k -> ((g, a, r) = split(k, "|"); pos(mc.data["tfd"][g, a, r])))
    mc.data["re_at0m"] = vec(["$g|$a|$r" for (g, a, r) in mcells], k -> ((g, a, r) = split(k, "|"); pos(mc.data["tfm"][g, a, r])))
    mc.data["re_arho"] = vec(aregs, _ -> 1.0)
    mc.data["re_aon"] = vec(aregs, _ -> 0.0)
    return nothing
end

function _re_pmax_data!(rn::RareEarthNest, mc)
    (rn.pmax_all && haskey(mc.parameters, "ree_pmax")) || return nothing
    pk, dk, mk, ok = mc.parameters["ree_pmax"]
    haskey(mc.data, "re_pw") && names(mc.data["re_pw"], 1) == pk && return nothing
    vec(ks, f) = NamedArray([f(k) for k in ks], (ks,))
    pos(x) = (v = _re_num(x); isfinite(v) && v > 0 ? v : 1.0)
    t3(k) = String.(split(k, "|"))
    mc.data["re_pw"] = vec(pk, _ -> 1.0)
    mc.data["re_pref"] = vec(pk, k -> ((g, a, d) = t3(k); log(pos(mc.data["pfa"][g, a, d]))))
    mc.data["re_p0d"] = vec(dk, k -> ((g, a, d) = t3(k); pos(mc.data["tfd"][g, a, d])))
    mc.data["re_p0m"] = vec(mk, k -> ((g, a, d) = t3(k); pos(mc.data["tfm"][g, a, d])))
    mc.data["re_pto"] = vec(ok, k -> ((c, a, d) = t3(k); pos(mc.data["to"][c, a, d])))
    mc.data["re_pon"] = vec(["all"], _ -> 0.0)
    return nothing
end

function ensure_data!(rn::RareEarthNest, mc)
    _re_pace_data!(rn, mc)
    _re_alloc_data!(rn, mc)
    _re_pmax_data!(rn, mc)
    _re_hpath_data!(rn, mc)
    _re_waste_data!(rn, mc)
    _re_shrink_data!(rn, mc)
    _re_kfloor_data!(rn, mc)
    if !isempty(rn.lag_limit) && !haskey(mc.data, "re_cs")   # lag_limit's scale: 1 until before_solve! sets it
        regs_ = string.(collect(mc.sets["reg"]))
        cs = NamedArray(fill(NaN, length(rn.goods), length(regs_)), (rn.goods, regs_))
        for (g, r) in mc.parameters["ree_capacity"]
            cs[g, r] = 1.0
        end
        mc.data["re_cs"] = cs
    end
    if haskey(mc.data, "re_qrest")
        # a state solved with other caps (a baseline reused from another run, ai_model.jl
        # BASELINE_FROM) holds the cap data under other block names: start this run's blocks open, with no wedge
        # the same for thrift's data (a state solved without thrift or thrift_eta: start at no thrift)
        regs_t = string.(collect(mc.sets["reg"])); acts_t = string.(collect(mc.sets["acts"]))
        tk_ = _re_thrift_keys(rn)
        (isempty(tk_) || (haskey(mc.data, "re_thr") && names(mc.data["re_thr"], 1) == tk_)) ||
            (mc.data["re_thr"] = NamedArray(ones(length(tk_), length(regs_t)), (tk_, regs_t)))
        tek_ = _re_teta_keys(rn, acts_t)
        if !isempty(tek_) && !(haskey(mc.data, "re_teta") && names(mc.data["re_teta"], 1) == tek_)
            mc.data["re_tht"] = NamedArray(ones(length(tek_), length(regs_t)), (tek_, regs_t))
            mc.data["re_teta"] = NamedArray(zeros(length(tek_), length(regs_t)), (tek_, regs_t))
            mc.data["re_tref"] = NamedArray(zeros(length(tek_), length(regs_t)), (tek_, regs_t))
        end
        (isempty(rn.sub_cap) || isempty(tek_) || (haskey(mc.data, "re_tsb") && names(mc.data["re_tsb"], 1) == tek_)) ||
            (mc.data["re_tsb"] = NamedArray(ones(length(tek_), length(regs_t)), (tek_, regs_t)))
        _re_epg_data!(rn, mc, acts_t, regs_t)
        bn = _re_block_names(rn)
        if !haskey(mc.data, "re_cap") || names(mc.data["re_cap"]) != [bn]
            mc.data["re_lam"] = NamedArray(ones(length(bn)), (bn,))
            mc.data["re_cap"] = NamedArray([_re_open_cap(rn, mc, k) for k in bn], (bn,))
        end
        _re_mub_data!(rn, mc)
        return nothing
    end
    ref = mc.parameters[_RE_REF]
    acts = string.(collect(mc.sets["acts"])); regs = string.(collect(mc.sets["reg"]))
    blank(ax...) = NamedArray(fill(NaN, length.(ax)...), ax)
    qr, pr, ε = blank(acts, regs), blank(acts, regs), blank(acts, regs)
    for ((a, r), rest) in mc.parameters["ree_nests"]
        v = sum(_re_num(mc.data["pfa"][c, a, r]) * _re_num(mc.data["qfa"][c, a, r]) for c in rest)
        q = sum(_re_num(ref["pfa"][c, a, r]) * _re_num(mc.data["qfa"][c, a, r]) for c in rest)
        qr[a, r] = q; pr[a, r] = v / q
        ε[a, r] = a in rn.content ? 0.0 : rn.eps0
    end
    σ = blank(rn.goods, regs); σ .= rn.sigm0
    for (g, v) in rn.sigm_goods
        g in rn.goods && (σ[g, :] .= v)
    end
    mc.data["re_qrest"] = qr; mc.data["re_prest"] = pr; mc.data["re_eps"] = ε; mc.data["re_sigm"] = σ
    _re_epg_data!(rn, mc, acts, regs)
    tk = _re_thrift_keys(rn)
    isempty(tk) || (mc.data["re_thr"] = NamedArray(ones(length(tk), length(regs)), (tk, regs)))
    tek = _re_teta_keys(rn, acts)
    if !isempty(tek)
        mc.data["re_tht"] = NamedArray(ones(length(tek), length(regs)), (tek, regs))
        mc.data["re_teta"] = NamedArray(zeros(length(tek), length(regs)), (tek, regs))
        mc.data["re_tref"] = NamedArray(zeros(length(tek), length(regs)), (tek, regs))
        isempty(rn.sub_cap) || (mc.data["re_tsb"] = NamedArray(ones(length(tek), length(regs)), (tek, regs)))
    end
    bn = _re_block_names(rn)
    mc.data["re_lam"] = NamedArray(ones(length(bn)), (bn,))
    mc.data["re_cap"] = NamedArray([_re_open_cap(rn, mc, k) for k in bn], (bn,))
    _re_mub_data!(rn, mc)
    cq, cl = blank(rn.goods, regs), blank(rn.goods, regs)
    for (g, r) in mc.parameters["ree_capacity"]
        cq[g, r] = _re_num(ref["qesf"]["natres", g, r])
        cl[g, r] = log(_re_num(ref["pes"]["natres", g, r]) / _re_num(ref["ppriv"][r]))
    end
    mc.data["re_cq"] = cq; mc.data["re_cl"] = cl
    mc.data["re_ck"] = NamedArray(zeros(length(rn.goods)), (rn.goods,))
    return nothing
end

# a block's flow (block k: its good from the source to its capped destinations)
function _re_flow(rn, d, k, capped)
    g = Dict(b[1] => b[2] for b in _re_blocks(rn))[k]
    haskey(rn.block_buyers, k) && return _re_buyer_parts(rn, d, nothing, 0, k, capped)[1]
    sum(_re_num(d["qxs"][g, s, x]) for (s, x) in capped[k])
end
# a buyer block's (total, from the sources): the named buyers' imports of the good in its
# destinations, and the part of them that comes from the block's sources at the destination's
# mix of imports from other regions; from a state `d`, or from `cf` (cap_flows) in `year`
function _re_buyer_parts(rn, d, cf, year, k, capped)
    g = Dict(b[1] => b[2] for b in _re_blocks(rn))[k]; S = _re_src(rn, k)
    tot = 0.0; src = 0.0
    for x in unique(last.(capped[k]))
        if d !== nothing
            fl = Dict(s => _re_num(d["qxs"][g, s, x]) for s in names(d["qxs"], 2))
            buy = sum(v for v in (_re_num(d["qfm"][g, a, x]) for a in rn.block_buyers[k]) if isfinite(v); init=0.0)
        else
            fl = Dict(kk[3] => v for (kk, v) in cf if kk[1] == year && kk[2] == g && kk[4] == x && !startswith(kk[3], "qfm:") && !(kk[3] in ("recv", "precv", "qo")))
            # a capref may have no rows for trade inside the destination region: none in the data
            # (single-country regions)
            buy = sum(get(cf, (year, g, "qfm:" * a, x), 0.0) for a in rn.block_buyers[k])
        end
        all_ = sum(v for v in values(fl) if isfinite(v); init=0.0)
        fs = sum(v for (s, v) in fl if s in S && s != x && isfinite(v); init=0.0)
        tot += buy
        all_ > 0 && (src += fs / all_ * buy)
    end
    cf !== nothing && tot <= 0 && error("RareEarthNest: cap_flows has no imports of $g by $(join(rn.block_buyers[k], ", ")) in $year (build the capref with extract_cap_flows.jl / make_capref_blend.jl)")
    (tot, src)
end
# an exempt_makers block's makers' part of its capped flows: Σ_(s,d) flow x the makers' share
# of d's imports of the good (Σ_a qfm[g, a, d] / Σ_s' qxs[g, s', d]); from a state `d`, or from
# `cf` (cap_flows rows (year, good, "qfm:<maker>", destination) needed)
function _re_exempt_part(rn, d, cf, year, k, capped)
    g = Dict(b[1] => b[2] for b in _re_blocks(rn))[k]; A = rn.exempt_makers[k]
    out = 0.0
    for x in unique(last.(capped[k]))
        if d !== nothing
            all_ = sum(v for v in (_re_num(d["qxs"][g, s, x]) for s in names(d["qxs"], 2)) if isfinite(v); init=0.0)
            mk = sum(v for v in (_re_num(d["qfm"][g, a, x]) for a in A) if isfinite(v); init=0.0)
            fl = sum(_re_num(d["qxs"][g, s, x]) for (s, xx) in capped[k] if xx == x)
        else
            all_ = sum(v for (kk, v) in cf if kk[1] == year && kk[2] == g && kk[4] == x && !startswith(kk[3], "qfm:") && !(kk[3] in ("recv", "precv", "qo")))
            # the capref writer drops zero flows: a maker with no qfm row buys none of g there
            # (e.g. ica bought by icl/icm/icmb, zero in every region); a missing row is 0
            mk = sum(get(cf, (year, g, "qfm:" * a, x), 0.0) for a in A)
            fl = sum(get(cf, (year, g, s, x), 0.0) for (s, xx) in capped[k] if xx == x)
        end
        all_ > 0 && (out += fl * min(1.0, mk / all_))
    end
    out
end
# eps_goods data: the named goods' ε at the first year's values and the CRESH multipliers at 0
# (a state solved without them, or with other goods named: start them so)
function _re_epg_data!(rn, mc, acts, regs)
    epk = _re_epg_keys(rn)
    isempty(epk) && return nothing
    if !(haskey(mc.data, "re_epg") && names(mc.data["re_epg"], 1) == epk)
        mc.data["re_epg"] = NamedArray([rn.eps_goods[g][1] for g in epk, r in regs], (epk, regs))
    end
    haskey(mc.data, "re_crl") || (mc.data["re_crl"] = NamedArray(zeros(length(acts), length(regs)), (acts, regs)))
    return nothing
end
# the cap when there is none: 1000 times the base flow
_re_open_cap(rn, mc, k) = 1000 * _re_flow(rn, mc.parameters[_RE_REF], k, mc.parameters["ree_capped"])

function set_closure!(rn::RareEarthNest, mc, phase::Symbol)
    acts = string.(collect(mc.sets["acts"])); regs = string.(collect(mc.sets["reg"]))
    haskey(mc.parameters, "ree_capacity") || error("RareEarthNest: the model has no capacity cells (ree_capacity); attach the module afresh on the calibrated base")
    mc.fixed["re_qrest"] = NamedArray(falses(length(acts), length(regs)), (acts, regs))
    mc.fixed["re_prest"] = NamedArray(falses(length(acts), length(regs)), (acts, regs))
    mc.fixed["re_eps"] = NamedArray(trues(length(acts), length(regs)), (acts, regs))
    mc.fixed["re_sigm"] = NamedArray(trues(length(rn.goods), length(regs)), (rn.goods, regs))
    epk = _re_epg_keys(rn)
    if !isempty(epk)
        mc.fixed["re_epg"] = NamedArray(trues(length(epk), length(regs)), (epk, regs))
        mc.fixed["re_crl"] = NamedArray(falses(length(acts), length(regs)), (acts, regs))
    end
    tk = _re_thrift_keys(rn)
    isempty(tk) || (mc.fixed["re_thr"] = NamedArray(trues(length(tk), length(regs)), (tk, regs)))
    tek = _re_teta_keys(rn, acts)
    if !isempty(tek)
        mc.fixed["re_tht"] = NamedArray(falses(length(tek), length(regs)), (tek, regs))
        mc.fixed["re_teta"] = NamedArray(trues(length(tek), length(regs)), (tek, regs))
        mc.fixed["re_tref"] = NamedArray(trues(length(tek), length(regs)), (tek, regs))
        isempty(rn.sub_cap) || (mc.fixed["re_tsb"] = NamedArray(trues(length(tek), length(regs)), (tek, regs)))
    end
    bn = _re_block_names(rn)
    mc.fixed["re_lam"] = NamedArray(falses(length(bn)), (bn,))
    mc.fixed["re_cap"] = NamedArray(trues(length(bn)), (bn,))
    let mbn = _re_mub_names(rn)
        isempty(mbn) || (mc.fixed["re_lmub"] = NamedArray(trues(length(mbn)), (mbn,)))
        isempty(mbn) || (mc.fixed["re_lmuo"] = NamedArray(trues(1), (["all"],)))
        tmk = _re_tm_keys(rn)
        if !isempty(tmk)
            mc.fixed["re_thm"] = NamedArray(falses(length(tmk)), (tmk,))
            mc.fixed["re_tetm"] = NamedArray(trues(length(tmk)), (tmk,)); mc.fixed["re_trefm"] = NamedArray(trues(length(tmk)), (tmk,))
        end
    end
    # the capped flows' export taxes follow the wedge
    for (k, g, _, _) in _re_blocks(rn), (s, d) in mc.parameters["ree_capped"][k]
        haskey(rn.block_buyers, k) && continue
        mc.fixed[k in rn.rent_importer ? "tms" : "txs"][g, s, d] = false
    end
    for (k, g, _, _) in _re_blocks(rn), (a, d) in get(get(mc.parameters, "ree_buyer_cells", Dict()), k, Tuple{String,String}[])
        mc.fixed["tfm"][g, a, d] = false
    end
    for (g, a, d) in get(mc.parameters, "ree_exempt_cells", Tuple{String,String,String}[])
        mc.fixed["tfm"][g, a, d] = false
    end
    # capacity: endogenous, set by the module's own equation (GTAP-RD's outer supply
    # loop skips it): the supply curve in a baseline run, the baseline's level in a
    # policy run (before_solve!)
    for (g, r) in mc.parameters["ree_capacity"]
        mc.fixed["qesf"]["natres", g, r] = false
    end
    mc.fixed["re_cq"] = NamedArray(trues(length(rn.goods), length(regs)), (rn.goods, regs))
    mc.fixed["re_cl"] = NamedArray(trues(length(rn.goods), length(regs)), (rn.goods, regs))
    mc.fixed["re_ck"] = NamedArray(trues(length(rn.goods)), (rn.goods,))
    isempty(rn.lag_limit) || (mc.fixed["re_cs"] = NamedArray(trues(length(rn.goods), length(regs)), (rn.goods, regs)))
    if !isempty(rn.pace_goods)
        pg = sort(collect(keys(rn.pace_goods)))
        mc.fixed["re_olam"] = NamedArray(falses(length(pg), length(regs)), (pg, regs))
        mc.fixed["re_ocap"] = NamedArray(trues(length(pg), length(regs)), (pg, regs))
        isempty(rn.pace_keep_from) || (mc.fixed["re_rpay"] = NamedArray(trues(length(pg), length(rn.pace_keep_from)), (pg, sort(collect(keys(rn.pace_keep_from))))))
        for (g, r) in mc.parameters["ree_pace"]
            mc.fixed["to"][g, g, r] = false
        end
        if !isempty(rn.pace_shrink)
            sg = sort(collect(keys(rn.pace_shrink)))
            mc.fixed["re_oflam"] = NamedArray(falses(length(sg), length(regs)), (sg, regs))
            mc.fixed["re_ofloor"] = NamedArray(trues(length(sg), length(regs)), (sg, regs))
        end
        if !isempty(rn.cap_floor)
            kg = sort(collect(keys(rn.cap_floor)))
            mc.fixed["re_kflam"] = NamedArray(falses(length(kg), length(regs)), (kg, regs))
            mc.fixed["re_kidle"] = NamedArray(falses(length(kg), length(regs)), (kg, regs))
            mc.fixed["re_kfloor"] = NamedArray(trues(length(kg), length(regs)), (kg, regs))
        end
    end
    if !isempty(rn.out_path)
        hg = sort(collect(keys(rn.out_path)))
        mc.fixed["re_hlam"] = NamedArray(falses(length(hg), length(regs)), (hg, regs))
        mc.fixed["re_hcap"] = NamedArray(trues(length(hg), length(regs)), (hg, regs))
        mc.fixed["re_hk"] = NamedArray(trues(length(hg), length(regs)), (hg, regs))
        for (g, r) in mc.parameters["ree_hpath"]
            mc.fixed["to"][g, g, r] = false
        end
    end
    (isempty(rn.pace_rent) && isempty(rn.pace_own) || isempty(rn.pace_goods)) && isempty(rn.tax_to) && isempty(rn.rent_exporter) || (mc.fixed["at_xfer"] .= false)
    if _re_waste_on(rn, mc)
        # policy: γ of the importing regions' activities = g0 (data) x z, z free, no slack;
        # baseline: γ fixed (data), g0 free, z fixed at 1, the slack takes the premium
        wregs, wacts, tcells = mc.parameters["ree_waste"]
        _re_waste_data!(rn, mc)
        pol = phase == :policy
        mc.fixed["re_wz"] = NamedArray(fill(!pol, length(wregs)), (wregs,))
        mc.fixed["re_ws"] = NamedArray(fill(pol, length(wregs)), (wregs,))
        mc.fixed["re_wg0"] = NamedArray(fill(pol, length(acts), length(wregs)), (acts, wregs))
        pol || (mc.data["re_wz"] .= 1.0)
        pol && (mc.data["re_ws"] .= 0.0)
        for r in wregs, a in wacts[r]
            mc.fixed["γ_qintva"][a, r] = !pol
        end
        isempty(tcells) || (mc.fixed["re_wtb"] = NamedArray(trues(length(tcells)), (string.(1:length(tcells)),)))
    end
    if !isempty(rn.alloc_acts) && haskey(mc.parameters, "ree_alloc")
        aregs, _, _, aacts, dcells, mcells = mc.parameters["ree_alloc"]
        _re_alloc_data!(rn, mc)
        akeys = ["$a|$r" for r in aregs for a in aacts[r]]
        fx(ks, v) = NamedArray(fill(v, length(ks)), (ks,))
        mc.fixed["re_aw"] = fx(akeys, false); mc.fixed["re_arho"] = fx(aregs, false)
        mc.fixed["re_aref"] = fx(akeys, true); mc.fixed["re_aon"] = fx(aregs, true)
        mc.fixed["re_at0d"] = fx(["$g|$a|$r" for (g, a, r) in dcells], true); mc.fixed["re_at0m"] = fx(["$g|$a|$r" for (g, a, r) in mcells], true)
        foreach(c -> (mc.fixed["tfd"][c...] = false), dcells); foreach(c -> (mc.fixed["tfm"][c...] = false), mcells)
    end
    if rn.pmax_all && haskey(mc.parameters, "ree_pmax")
        pk, dk, mk, ok = mc.parameters["ree_pmax"]
        _re_pmax_data!(rn, mc)
        pfx(ks, v) = NamedArray(fill(v, length(ks)), (ks,))
        mc.fixed["re_pw"] = pfx(pk, false); mc.fixed["re_pref"] = pfx(pk, true)
        mc.fixed["re_p0d"] = pfx(dk, true); mc.fixed["re_p0m"] = pfx(mk, true); mc.fixed["re_pto"] = pfx(ok, true); mc.fixed["re_pon"] = pfx(["all"], true)
        pt3(k) = String.(split(k, "|"))
        foreach(k -> (mc.fixed["tfd"][pt3(k)...] = false), dk); foreach(k -> (mc.fixed["tfm"][pt3(k)...] = false), mk)
        foreach(k -> (mc.fixed["to"][pt3(k)...] = false), ok)
    end
    empty!(SUPPLY_SKIP[])
    foreach(g -> push!(SUPPLY_SKIP[], ("natres", g)), rn.goods)
    return nothing
end

function detach!(rn::RareEarthNest, mc)
    for (k, g, _, _) in _re_blocks(rn), (s, d) in mc.parameters["ree_capped"][k]
        haskey(rn.block_buyers, k) && continue
        v = k in rn.rent_importer ? "tms" : "txs"
        mc.fixed[v][g, s, d] = true
        mc.data[v][g, s, d] = mc.parameters[_RE_REF][v][g, s, d]
    end
    for (k, g, _, _) in _re_blocks(rn), (a, d) in get(get(mc.parameters, "ree_buyer_cells", Dict()), k, Tuple{String,String}[])
        mc.fixed["tfm"][g, a, d] = true
        mc.data["tfm"][g, a, d] = mc.parameters[_RE_REF]["tfm"][g, a, d]
    end
    for (g, a, d) in get(mc.parameters, "ree_exempt_cells", Tuple{String,String,String}[])
        mc.fixed["tfm"][g, a, d] = true
        mc.data["tfm"][g, a, d] = mc.parameters[_RE_REF]["tfm"][g, a, d]
    end
    for (g, r) in mc.parameters["ree_capacity"]
        mc.fixed["qesf"]["natres", g, r] = true
    end
    empty!(SUPPLY_SKIP[])
    for (g, r) in get(mc.parameters, "ree_pace", Tuple{String,String}[])
        mc.fixed["to"][g, g, r] = true
        mc.data["to"][g, g, r] = mc.parameters["ree_pace_ref"][(g, r)][1]
    end
    for (g, r) in get(mc.parameters, "ree_hpath", Tuple{String,String}[])
        mc.fixed["to"][g, g, r] = true
        mc.data["to"][g, g, r] = mc.parameters["ree_hpath_ref"][(g, r)][1]
    end
    isempty(rn.pace_rent) && isempty(rn.pace_own) && isempty(rn.tax_to) && isempty(rn.rent_exporter) || !haskey(mc.fixed, "at_xfer") || (mc.fixed["at_xfer"] .= true; mc.data["at_xfer"] .= 0.0)
    if _re_waste_on(rn, mc)
        wregs, wacts, _ = mc.parameters["ree_waste"]
        for r in wregs, a in wacts[r]
            mc.fixed["γ_qintva"][a, r] = true
            haskey(mc.data, "re_wg0") && (mc.data["γ_qintva"][a, r] = mc.data["re_wg0"][a, r])
        end
    end
    if !isempty(rn.alloc_acts) && haskey(mc.parameters, "ree_alloc") && haskey(mc.data, "re_at0d")
        _, _, _, _, dcells, mcells = mc.parameters["ree_alloc"]
        for (cs, v, t0) in ((dcells, "tfd", "re_at0d"), (mcells, "tfm", "re_at0m")), (g, a, r) in cs
            mc.fixed[v][g, a, r] = true; mc.data[v][g, a, r] = mc.data[t0]["$g|$a|$r"]
        end
    end
    if rn.pmax_all && haskey(mc.parameters, "ree_pmax") && haskey(mc.data, "re_p0d")
        _, dk, mk, ok = mc.parameters["ree_pmax"]; pt3(k) = String.(split(k, "|"))
        for (ks, v, t0) in ((dk, "tfd", "re_p0d"), (mk, "tfm", "re_p0m"), (ok, "to", "re_pto")), k in ks
            mc.fixed[v][pt3(k)...] = true; mc.data[v][pt3(k)...] = mc.data[t0][k]
        end
    end
    foreach(k -> delete!(mc.data, k), ("re_pw", "re_pref", "re_p0d", "re_p0m", "re_pto", "re_pon"))
    foreach(k -> delete!(mc.data, k), ("re_aw", "re_aref", "re_at0d", "re_at0m", "re_arho", "re_aon"))
    foreach(k -> delete!(mc.data, k), (_RE_VARS..., "re_lmub", "re_lmuo", "re_thm", "re_tetm", "re_trefm", "re_thr", "re_tht", "re_teta", "re_tref", "re_tsb", "re_cs", "re_olam", "re_ocap", "re_rpay", "re_oflam", "re_ofloor", "re_kflam", "re_kfloor", "re_kidle", "re_wz", "re_ws", "re_wg0", "re_wtb", "re_epg", "re_crl"))
    return nothing
end

# mu continuation (mu_step): the buyer blocks that take a stepped smoothing, and its data (mu in every year;
# the step hook sets the start of a closing block's steps to mu_step)
function _re_mub_names(rn)
    (rn.mu_step > 0 && !isempty(rn.mu_step_blocks)) || return String[]
    all(k -> haskey(rn.block_buyers, k), rn.mu_step_blocks) || error("RareEarthNest: mu_step_blocks names a block that is not a buyer block")
    rn.mu_step > rn.mu || error("RareEarthNest: mu_step must be above mu")
    [k for k in _re_block_names(rn) if k in rn.mu_step_blocks]
end
# the temporary-thrift cells (mu_step_thrift): "good|buyer|destination" for each mu block's buyers in its
# destinations, leaving out goods that already have thrift or thrift_eta for that buyer
function _re_tm_keys(rn)
    mbn = _re_mub_names(rn)
    (isempty(mbn) || rn.mu_step_thrift <= 0) && return String[]
    rn.mu_step_thrift < 1 || error("RareEarthNest: mu_step_thrift must be below 1")
    ks = Set{String}()
    for (k, g, ds, _) in _re_blocks(rn)
        k in mbn || continue
        (haskey(rn.thrift_eta, g)) && continue
        for d in ds, a in rn.block_buyers[k]
            haskey(rn.thrift, (g, a)) && continue
            push!(ks, "$(g)|$(a)|$(d)")
        end
    end
    sort(collect(ks))
end
function _re_mub_data!(rn, mc)
    mbn = _re_mub_names(rn)
    isempty(mbn) || (mc.data["re_lmub"] = NamedArray(zeros(length(mbn)), (mbn,)))
    isempty(mbn) || (mc.data["re_lmuo"] = NamedArray(zeros(1), (["all"],)))
    tmk = _re_tm_keys(rn)
    if !isempty(tmk)
        mc.data["re_thm"] = NamedArray(ones(length(tmk)), (tmk,))
        mc.data["re_tetm"] = NamedArray(zeros(length(tmk)), (tmk,)); mc.data["re_trefm"] = NamedArray(zeros(length(tmk)), (tmk,))
    end
    return nothing
end

function _re_check(x, what)
    abs(x - 1) < 1e-3 && error("RareEarthNest: $what of $x is too close to 1 (the price equation divides by 1 − σ)")
    x >= 0 || error("RareEarthNest: negative $what")
    return x
end

# Stepping start for caps opening this year: a block with no cut last year sits at
# the open cap (1000 x flow), and GTAPRD's _solve_in_steps! moves levels in a straight line, so it would stay slack until
# the last step and then jump to the full cut in one step. The hook starts such a block's stepping from just above its
# start flow, max(1.05 x flow, target); the final step (the target) is unchanged, so the solution is too.
struct _ReStepHook; rn; capped; end
function (h::_ReStepHook)(start, target)
    (haskey(start, "re_cap") && haskey(target, "re_cap") && haskey(start, "qxs")) || return start
    a = deepcopy(start["re_cap"]); bt = target["re_cap"]; moved = String[]
    for (k, _, _, _) in _re_blocks(h.rn)
        f = try _re_flow(h.rn, start, k, h.capped) catch; NaN end
        (isfinite(f) && f > 0 && isfinite(a[k]) && a[k] > 2f && isfinite(bt[k]) && bt[k] < 2f) || continue   # only caps that close this year
        a[k] = max(1.05f, bt[k]); push!(moved, k)
    end
    # mu_step_tighten: mu blocks whose cap is already closed at the start and tightens by more than 2% this year
    tight = String[]
    if h.rn.mu_step_tighten > 0 && h.rn.mu_step > 0 && haskey(start, "re_lmub")
        for (k, _, _, _) in _re_blocks(h.rn)
            (k in moved || !(k in names(start["re_lmub"], 1))) && continue
            f = try _re_flow(h.rn, start, k, h.capped) catch; NaN end
            (isfinite(f) && f > 0 && isfinite(a[k]) && a[k] <= 2f && isfinite(bt[k]) && bt[k] < 0.98 * a[k]) && push!(tight, k)
        end
        isempty(tight) || (println(stderr, "  steps: closed caps tightening this year (mu_step_tighten $(h.rn.mu_step_tighten)): ", join(tight, ", ")); flush(stderr))
    end
    isempty(moved) && isempty(tight) && return start
    isempty(moved) || (println(stderr, "  steps: open caps start just above their flow: ", join(moved, ", ")); flush(stderr))
    s2 = copy(start); s2["re_cap"] = a
    if h.rn.mu_step > 0 && haskey(start, "re_lmub") && haskey(target, "re_lmub")
        mb = deepcopy(start["re_lmub"]); wide = [k for k in moved if k in names(mb, 1)]
        h.rn.mu_step_tighten >= 2 && append!(wide, tight)
        foreach(k -> (mb[k] = 1.0), wide)
        isempty(wide) || (s2["re_lmub"] = mb; println(stderr, "  steps: mu continuation from $(h.rn.mu_step) to $(h.rn.mu) on ", join(wide, ", ")); flush(stderr))
        wth = h.rn.mu_step_tighten >= 1 ? unique(vcat(wide, tight)) : wide   # blocks whose buyers get the temporary thrift
        # a year whose caps close with temporary-thrift cells but no thrift keys in the start point (e.g. a resume from a
        # state saved without them) would silently solve without it: stop instead
        !isempty(wth) && !isempty(_re_tm_keys(h.rn)) && !(haskey(start, "re_tetm") && haskey(start, "re_trefm") && haskey(start, "re_thm")) &&
            error("RareEarthNest: temporary thrift is on but the step start has no re_tetm/re_trefm/re_thm (resumed from a state saved without them?)")
        if !isempty(wth) && haskey(start, "re_tetm")
            mt = deepcopy(start["re_tetm"]); wg = Set(g for (k, g, _, _) in _re_blocks(h.rn) if k in wth)
            # only the moved blocks' own buyers in their destinations
            wk = Set("$(g)|$(a)|$(d)" for (k, g, ds, _) in _re_blocks(h.rn) if k in wth for d in ds for a in h.rn.block_buyers[k])
            # the anchor is the step start's own price ratio (independent of when before_solve!
            # ran and of a warm start), so θ = 1 at w = 0; it is copied to the target so it is fixed along the whole path
            mr = deepcopy(start["re_trefm"]); n = 0; nbad = 0
            for t in names(mt, 1)
                t in wk || continue
                g, a, r = String.(split(t, "|"))
                x = (haskey(start, "pfa") && haskey(start, "re_prest")) ? _re_num(start["pfa"][g, a, r]) / _re_num(start["re_prest"][a, r]) : NaN
                if isfinite(x) && x > 0
                    mr[t] = log(x); mt[t] = h.rn.mu_step_thrift; n += 1
                else
                    nbad += 1; println(stderr, "  steps: temporary thrift left off on $t: no start price ratio ($x)")
                end
            end
            n > 0 && (s2["re_trefm"] = mr; haskey(target, "re_trefm") && (target["re_trefm"] = deepcopy(mr)))
            n > 0 && (s2["re_tetm"] = mt; println(stderr, "  steps: temporary thrift from $(h.rn.mu_step_thrift) to 0 on $n buyer cells of ", join(sort(collect(wg)), ", ")); flush(stderr))
        end
        if !isempty(wide) && haskey(start, "re_lmuo")
            mo = deepcopy(start["re_lmuo"]); mo["all"] = 1.0; s2["re_lmuo"] = mo
            println(stderr, "  steps: mu continuation from $(h.rn.mu_step_pace) to $(h.rn.mu) on the blocks' ceiling and capital-floor cells"); flush(stderr)
        end
    end
    return s2
end

function before_solve!(rn::RareEarthNest, mc, year, run)
    filter!(h -> !(h isa _ReStepHook), STEP_START_HOOKS)
    haskey(mc.parameters, "ree_capped") && push!(STEP_START_HOOKS, _ReStepHook(rn, mc.parameters["ree_capped"]))
    regs = string.(collect(mc.sets["reg"]))
    if !isempty(rn.taxes) && run.phase == :policy && year != 0
        capped = mc.parameters["ree_capped"]; bgood = Dict(b[1] => b[2] for b in _re_blocks(rn))
        for (g, src, dst, t) in rn.taxes
            t > -1 || error("RareEarthNest: tax on $g must be above -100%")
            n = 0
            for s in src, d in dst
                (s == d || !(s in regs) || !(d in regs)) && continue
                any(k -> (g == bgood[k]) && ((s, d) in capped[k]), keys(capped)) &&
                    error("RareEarthNest: $g from $s to $d is both taxed and capped")
                b0 = _re_num(run.baseline.states[year]["txs"][g, s, d])
                isfinite(b0) && b0 > 0 || continue
                mc.fixed["txs"][g, s, d] || error("RareEarthNest: txs[$g, $s, $d] is not fixed, so it cannot be taxed")
                if !isempty(rn.tax_to)
                    t0 = mc.parameters["ree_tax_ref"][(g, s, d)]
                    isapprox(b0, t0; rtol=1e-9) || error("RareEarthNest: tax_to: the baseline's export tax on $g from $s to $d in $year ($b0) is not the reference's ($t0)")
                end
                mc.data["txs"][g, s, d] = b0 * (1 + t * re_phase(rn, year)); n += 1
            end
            n > 0 || error("RareEarthNest: tax on $g names no flow with trade")
        end
    end
    if !isempty(rn.buyer_taxes) && run.phase == :policy && year != 0
        acts = string.(collect(mc.sets["acts"]))
        for (g, src, dst, buyers, rate, y0) in rn.buyer_taxes
            (rate >= 0 && isfinite(rate)) || error("RareEarthNest: buyer tax on $g must be >= 0")
            all(in(regs), [src; dst]) && all(in(acts), buyers) || error("RareEarthNest: buyer tax on $g names an unknown region or activity")
            any(k -> haskey(rn.block_buyers, k) && Dict(b[1] => b[2] for b in _re_blocks(rn))[k] == g, keys(rn.block_buyers)) &&
                error("RareEarthNest: $g has both a buyer tax and a buyer cap")
            # the observed premium is the whole market's: a cap or an export tax on the same
            # good would count it twice
            any(b -> b[2] == g && b[4] > 0, _re_blocks(rn)) && error("RareEarthNest: $g has both a buyer tax (LINK_DENY) and a cap; use one")
            any(t -> t[1] == g, rn.taxes) && error("RareEarthNest: $g has both a buyer tax (LINK_DENY) and an export tax; use one")
            bs = run.baseline.states[year]
            fin(x) = isfinite(x) ? x : 0.0           # routes with no trade are NaN
            anysh = false
            for d in dst
                tot = sum(fin(_re_num(bs["qxs"][g, s, d])) for s in regs)
                sh = tot > 0 ? sum(fin(_re_num(bs["qxs"][g, s, d])) for s in src if s != d) / tot : 0.0
                anysh |= sh > 0
                for a in buyers
                    b0 = _re_num(bs["tfm"][g, a, d])
                    (isfinite(b0) && b0 > 0) || continue
                    mc.fixed["tfm"][g, a, d] || error("RareEarthNest: tfm[$g, $a, $d] is not fixed, so it cannot be taxed")
                    mc.data["tfm"][g, a, d] = year >= y0 ? b0 * (1 + rate * sh) : b0
                end
            end
            anysh || error("RareEarthNest: buyer tax on $g: no destination imports it from $(join(src, ", ")) in $year")
        end
    end
    y = year == 0 ? rn.start : year              # a static run takes the first year's values
    ε = _re_check(re_eps(rn, y), "ε"); σ = _re_check(re_sigm(rn, y), "σM")
    for (a, r) in keys(mc.parameters["ree_nests"])
        mc.data["re_eps"][a, r] = a in rn.content ? 0.0 : ε
    end
    for (g, v) in rn.sigm_goods
        g in rn.goods || error("RareEarthNest: sigm_goods names $g, not one of the goods")
        _re_check(v, "σM of $g")
    end
    for g in rn.goods, r in regs
        mc.data["re_sigm"][g, r] = haskey(rn.sigm_goods, g) ? rn.sigm_goods[g] : σ
    end
    all(in(keys(rn.eps_goods)), keys(rn.eps_goods_start)) || error("RareEarthNest: eps_goods_start names a good without eps_goods")
    all(v -> 2020 <= v <= 2040, values(rn.eps_goods_start)) || error("RareEarthNest: eps_goods_start years must be in 2020-2040")
    for g in _re_epg_keys(rn)
        εg = re_epsg(rn, g, y); εg >= 0 || error("RareEarthNest: negative ε of $g")   # CRESH is smooth through 1
        isempty(rn.eps_goods_start) || println("RareEarthNest: eps clock $g $y ε=$(round(εg; digits=4)) (start $(get(rn.eps_goods_start, g, rn.start)))")
        for r in regs
            mc.data["re_epg"][g, r] = εg
        end
    end
    for ((g, a), (sv, y0, n)) in rn.thrift, r in regs
        mc.data["re_thr"]["$(g)|$(a)", r] = (run.phase == :policy && year != 0) ? 1 - sv * clamp((year - y0 + 1) / n, 0.0, 1.0) : 1.0
    end
    # pmax_all: on in policy years (not the no-shock check), anchored on the same year's baseline buyer price
    if rn.pmax_all && haskey(mc.parameters, "ree_pmax")
        _re_pmax_data!(rn, mc)
        pk, _, _, _ = mc.parameters["ree_pmax"]
        pon = run.phase == :policy && year != 0 && rn.sub_cap_active && year >= rn.sub_cap_start
        mc.data["re_pon"]["all"] = pon ? 1.0 : 0.0
        if pon
            rsp = reference_state(run, year)
            for k in pk
                g, a, d = String.(split(k, "|")); v = _re_num(rsp["pfa"][g, a, d])
                mc.data["re_pref"][k] = isfinite(v) && v > 0 ? log(v) : mc.data["re_pref"][k]
            end
        else
            mc.data["re_pw"] .= 1.0
        end
        println("RareEarthNest: pmax_all $year ", pon ? "on" : "off")
    end
    # price-responsive thrift: η_t and the same year's baseline price ratio (re_eps is this year's)
    if !isempty(rn.thrift_eta)
        on = run.phase == :policy && year != 0 && year >= rn.start
        rs = on ? reference_state(run, year) : nothing
        for (k, r) in mc.parameters["ree_teta_cells"]
            g, a = String.(split(k, "|"))
            mc.data["re_teta"][k, r] = on ? max(0.0, rn.thrift_eta[g] - (haskey(rn.eps_goods, g) && !(a in rn.content) ? mc.data["re_epg"][g, r] : mc.data["re_eps"][a, r])) : 0.0
            mc.data["re_tref"][k, r] = on ? log(_re_num(rs["pfa"][g, a, r]) / _re_num(rs["re_prest"][a, r])) : 0.0
            if haskey(rn.sub_cap, g)
                sc = on && rn.sub_cap_active && y >= rn.sub_cap_start
                sc && (mc.data["re_teta"][k, r] = a in rn.content ? rn.thrift_eta[g] : max(re_epsg(rn, g, y), rn.thrift_eta[g]))
                mc.data["re_tsb"][k, r] = sc ? max(1e-3, rn.sub_cap[g] * clamp((y - rn.sub_cap_start + 1) / rn.sub_cap_years, 0.0, 1.0)) : (rn.sub_cap_k > 0 ? 1000.0 : 1.0)
            end
        end
        # sub_cap: the good's own CRESH response is carried by the capped thrift in those years (ε_g 0 in the nest)
        if rn.sub_cap_active && on && !isempty(rn.sub_cap)
            for g in keys(rn.sub_cap), r in regs
                y >= rn.sub_cap_start && (mc.data["re_epg"][g, r] = 0.0)
            end
            println("RareEarthNest: sub_cap $y ceilings ", join(["$g:$(round(max(1e-3, s * clamp((y - rn.sub_cap_start + 1) / rn.sub_cap_years, 0.0, 1.0)); digits=3))" for (g, s) in sort(collect(rn.sub_cap))], ","))
        end
    end
    # temporary thrift (mu_step_thrift): η 0 (the hook raises it at the start of a stepped year's path); its anchor is
    # the price ratio the year starts from, so θ = 1 at the start of the steps as well as at the end
    if haskey(mc.data, "re_tetm") && haskey(mc.parameters, "ree_tm_cells")
        for k in mc.parameters["ree_tm_cells"]
            g, a, r = String.(split(k, "|"))
            mc.data["re_tetm"][k] = 0.0
            x = _re_num(mc.data["pfa"][g, a, r]) / _re_num(mc.data["re_prest"][a, r])
            (isfinite(x) && x > 0) || println(stderr, "RareEarthNest: temporary thrift: no start price ratio for $k ($x); anchor 0, θ will not start at 1 there")
            mc.data["re_trefm"][k] = (isfinite(x) && x > 0) ? log(x) : 0.0
            mc.data["re_thm"][k] = 1.0
        end
    end
    # capacity: the supply curve against the base in a baseline run; the baseline's
    # capacity in a policy or static run
    all(in(rn.goods), rn.curve_goods) || error("RareEarthNest: curve_goods not in goods")
    curve = run.phase == :baseline && year != 0
    all(in(rn.curve_goods), keys(rn.curve_from_goods)) || error("RareEarthNest: curve_from_goods names a good not in curve_goods")
    oncurve(g) = curve || (g in rn.curve_goods && year != 0 && year >= get(rn.curve_from_goods, g, rn.curve_from))
    st = curve ? nothing : reference_state(run, year)
    # the run's own GtapRD supply setting (none: capacity held at the base)
    sup = has_module(run.spec, GtapRD) ? get_module(run.spec, GtapRD).supply : nothing
    for (g, (a, κ)) in rn.lag_goods
        g in rn.goods || error("RareEarthNest: lag_goods names $g, not one of the goods")
        (g in rn.curve_goods || g in rn.free) && error("RareEarthNest: $g is in lag_goods and in curve_goods or free")
        (0 < a <= 1 && κ > 0) || error("RareEarthNest: lag_goods $g needs 0 < a <= 1 and κL > 0")
    end
    lagged(g) = haskey(rn.lag_goods, g) && year != 0
    if !isempty(rn.lag_limit)
        isempty(rn.lag_goods) && error("RareEarthNest: lag_limit needs lag_goods")
        for (r, (y0, sc)) in rn.lag_limit
            r in regs || error("RareEarthNest: lag_limit names $r, not a region")
            0 < sc <= 1 || error("RareEarthNest: lag_limit scale for $r must be in (0, 1]")
        end
        cs = NamedArray(fill(NaN, length(rn.goods), length(regs)), (rn.goods, regs))
        for (g, r) in mc.parameters["ree_capacity"]
            cs[g, r] = 1.0
        end
        mc.data["re_cs"] = cs
    end
    # the share of the gap a lagged good closes this year in region r
    lag_a(g, r) = rn.lag_goods[g][1] * ((run.phase == :policy && haskey(rn.lag_limit, r) && year >= rn.lag_limit[r][1]) ? rn.lag_limit[r][2] : 1.0)
    for g in rn.goods
        mc.data["re_ck"][g] = lagged(g) ? prod(rn.lag_goods[g]) : (oncurve(g) && sup !== nothing) ? sup.natres : 0.0
    end
    ref = mc.parameters[_RE_REF]
    # the year before, for lagged goods: this run's own state, else the baseline's (a
    # policy run's first year), else the calibrated base
    prev = haskey(run.states, year - 1) ? run.states[year-1] :
           (run.baseline !== nothing && haskey(run.baseline.states, year - 1)) ? run.baseline.states[year-1] : ref
    # project capacity (out_path_reg_real): scales the base anchor; a policy run off the curve reads the baseline's
    # capacity, which already carries it
    real(g, r) = (rn.out_path_reg_real && year != 0 && haskey(rn.out_path_reg, (g, r))) ? re_path_index(rn.out_path_reg[(g, r)], year) : 1.0
    for (g, r) in mc.parameters["ree_capacity"]
        mc.data["re_cq"][g, r] = if lagged(g)
            a = lag_a(g, r)
            isempty(rn.lag_limit) || (mc.data["re_cs"][g, r] = a / rn.lag_goods[g][1])
            exp((1 - a) * log(_re_num(prev["qesf"]["natres", g, r])) + a * log(_re_num(ref["qesf"]["natres", g, r]) * real(g, r)))
        else
            oncurve(g) ? _re_num(ref["qesf"]["natres", g, r]) * real(g, r) : _re_num(st["qesf"]["natres", g, r])
        end
    end
    # the cap against the baseline flow of the year. Before a cut starts it sits at
    # REE_OPEN (1.65) times that flow in a policy or static run, so a solve that has to
    # be stepped moves the cap gradually from slack to binding; in a baseline run, with
    # no cut, and after the cap is lifted, at 1000 times the base flow. A static run sets its cap in its shock (re_static_cap!),
    # since the module acts before the shock that a stepped solve interpolates.
    # the output ceiling: out of reach in a baseline or static run and before `start`; in a policy run
    # (1 + γ) x the highest of the run's own earlier outputs and the baseline's of the
    # year before
    if !isempty(rn.pace_goods)
        _re_pace_data!(rn, mc)
        for (r, (y0, sc)) in rn.pace_limit
            r in regs || error("RareEarthNest: pace_limit names $r, not a region")
            0 < sc <= 1 || error("RareEarthNest: pace_limit scale for $r must be in (0, 1]")
        end
        for (r, (y0, sh)) in rn.pace_loss
            r in regs || error("RareEarthNest: pace_loss names $r, not a region")
            0 < sh < 1 || error("RareEarthNest: pace_loss share for $r must be in (0, 1)")
        end
        for (r, n) in rn.pace_loss_years
            haskey(rn.pace_loss, r) || error("RareEarthNest: pace_loss_years names $r, which has no pace_loss")
            n >= 1 || error("RareEarthNest: pace_loss_years for $r must be at least 1")
            any(k -> k[1] == r, keys(rn.pace_decay)) && error("RareEarthNest: pace_loss_years with pace_decay on $r is not built")
        end
        for ((r, g), (yd, rate, fl)) in rn.pace_decay
            (r in regs && haskey(rn.pace_goods, g) && (g, r) in mc.parameters["ree_pace"]) || error("RareEarthNest: pace_decay: $r makes no pace good $g")
            (0 < rate < 1 && 0 <= fl < 1) || error("RareEarthNest: pace_decay for $g in $r: rate must be in (0, 1), floor in [0, 1)")
            # Q0 is the output in yd - 1: with a later yd it is already post-loss and S would apply twice
            (haskey(rn.pace_loss, r) && rn.pace_loss[r][1] != yd) && error("RareEarthNest: pace_decay for $g in $r starts in $yd, its pace_loss in $(rn.pace_loss[r][1]): they must start in the same year")
        end
        q(d, g, r) = _re_num(d["qca"][g, g, r])
        ps0 = rn.pace_start > 0 ? rn.pace_start : rn.start
        on = run.phase == :policy && year != 0 && year >= ps0 && haskey(run.baseline.states, year - 1)
        # pace_keep_from: the region keeps its premium from its year (policy runs only)
        for r in keys(rn.pace_keep_from), g in keys(rn.pace_goods)
            mc.data["re_rpay"][g, r] = (run.phase == :policy && year != 0 && year >= rn.pace_keep_from[r]) ? 0.0 : 1.0
        end
        for (g, s_) in rn.pace_limit_s
            g in keys(rn.pace_goods) && 0 < s_ <= 1 || error("RareEarthNest: pace_limit_s for $g must name a pace good and s in (0, 1]")
        end
        for (g, fr, to_, o) in rn.pace_move
            (haskey(rn.pace_goods, g) && fr in regs && to_ in regs && fr != to_ && 0 < o < 1) || error("RareEarthNest: bad pace_move ($g, $fr, $to_, $o)")
            haskey(rn.pace_limit_goods, g) && error("RareEarthNest: pace_move and pace_limit_goods both name $g (ownership counted twice)")
            sum(o2 for (g2, f2, _, o2) in rn.pace_move if g2 == g && f2 == fr) < 1 || error("RareEarthNest: pace_move shares of $g from $fr sum to 1 or more")
        end
        # equipment controls on capacity (pace_tools_cut, pace_tools_recv), from the year after
        # the tools are missed
        toolsoff = isempty(rn.pace_tools_cut) && isempty(rn.pace_tools_recv)
        if !toolsoff
            isempty(rn.pace_limit) || error("RareEarthNest: pace_tools_cut / pace_tools_recv replace pace_limit (CHIP_TOOLS); set one")
            0 < rn.pace_tools_d < 1 || error("RareEarthNest: pace_tools_d must be in (0, 1)")
            all(g -> haskey(rn.pace_goods, g), keys(rn.pace_tools_s)) && all(x -> 0 <= x <= 1, values(rn.pace_tools_s)) ||
                error("RareEarthNest: pace_tools_s must name pace goods, shares in [0, 1]")
            all(((g, r),) -> haskey(rn.pace_goods, g) && r in regs, keys(rn.pace_tools_s_reg)) && all(x -> 0 <= x <= 1, values(rn.pace_tools_s_reg)) ||
                error("RareEarthNest: pace_tools_s_reg must name pace goods and known regions, shares in [0, 1]")
            all(((r, v),) -> r in regs && issorted(v) && allunique(first.(v)) && all(x -> 0 <= x[2] <= 1, v), collect(rn.pace_tools_cut)) ||
                error("RareEarthNest: pace_tools_cut: unknown region, unsorted or repeated steps, or cut outside [0, 1]")
            isempty(rn.pace_tools_ref) && error("RareEarthNest: pace_tools_cut / pace_tools_recv need pace_tools_ref (the paired run's tools and chip output)")
            for r in keys(rn.pace_tools_cut)
                haskey(rn.pace_loss, r) && error("RareEarthNest: $r has both a pace_loss and a tools cut")
            end
        end
        isempty(rn.pace_tools_recv) || rn.pace_tools_recv in string.(collect(mc.sets["comm"])) ||
            error("RareEarthNest: pace_tools_recv good $(rn.pace_tools_recv) is not in the model")
        tref(y, g, k, r) = get(rn.pace_tools_ref, (y, g, k, r)) do
            error("RareEarthNest: pace_tools_ref has no $g $k row for $r in $y (build the tools reference from the paired run)")
        end
        # the cut's f and the received-tools ratio in year y (tools of y - 1)
        function tools_fc_at(r, y)
            f = 1.0
            for (y0, c) in get(rn.pace_tools_cut, r, Tuple{Int,Float64}[])   # the latest step by y - 1
                y - 1 >= y0 && (f = 1 - c)
            end
            f
        end
        function tools_fr_at(r, y)
            isempty(rn.pace_tools_recv) && return 1.0
            haskey(rn.pace_loss, r) && y >= rn.pace_loss[r][1] && return 1.0
            sp = get(run.states, y - 1, nothing)
            sp === nothing && return 1.0          # the year before the run's first: the baseline's, no shortfall
            t = rn.pace_tools_recv
            qd = _re_num(sp["qds"][t, r]); qm = _re_num(sp["qms"][t, r])
            a = qd + qm
            ra = tref(y - 1, t, "recv", r)
            (isfinite(ra) && ra > 0) || return 1.0  # the region receives no tools in the pair
            pr = (_re_num(sp["pds"][t, r]) * qd + _re_num(sp["pms"][t, r]) * qm) / a
            x = a / ra
            (x < 1 - 1e-4 && pr > tref(y - 1, t, "precv", r) * (1 + 1e-4)) ? x : 1.0
        end
        tools_fg_at(g, r, y) = (run.phase == :policy && y != 0 && y >= ps0) ?
            (sg = get(rn.pace_tools_s_reg, (g, r), get(rn.pace_tools_s, g, 0.0)); min(sg + (1 - sg) * tools_fc_at(r, y), tools_fr_at(r, y))) : 1.0
        tools_fg(g, r) = on ? tools_fg_at(g, r, year) : 1.0
        # capacity lost to the tool shortfall (L) and the part owners build elsewhere (moved
        # in by owners of region fr's capacity), perpetual inventories on the pair's additions
        # under a cut, the share of r's additions of g that owners elsewhere build at home
        # (pace_move): with `pace_move_all` all of their share o, as the licences bar expansion
        # and upgrades of their fabs in r; otherwise o (1 - f_g), their
        # share of what the shortfall stops
        ownshare(g, r) = sum((o for (g2, fr, _, o) in rn.pace_move if g2 == g && fr == r); init=0.0)
        cuton(r, y) = tools_fc_at(r, y) < 1
        add_at(g, r, y) = max(0.0, tref(y, g, "qo", r) - (1 - rn.pace_tools_d) * tref(y - 1, g, "qo", r))   # gross
        net_at(g, r, y) = max(0.0, tref(y, g, "qo", r) - tref(y - 1, g, "qo", r))                           # expansion
        # capacity the region does not have against its pair. With pace_move_all, under an active
        # cut the owners' share o of the pair's EXPANSION is built at home instead (the licences
        # allow upkeep of their fabs in r, not expansion), a loss that does not wear
        # away; the rest of the pair's gross additions is made at f_g (a shortfall that wears
        # away at d). Without it: (1 - f_g) of all gross additions.
        function tools_lost(g, r, yr=year)
            Lu = 0.0; Lo = 0.0; d_ = rn.pace_tools_d; o = rn.pace_move_all ? ownshare(g, r) : 0.0
            for y in ps0:yr
                fg = tools_fg_at(g, r, y); on_ = cuton(r, y)
                u = on_ ? 1 - o : 1.0
                Lu = (1 - d_) * Lu + (fg < 1 - 1e-9 ? u * (1 - fg) * add_at(g, r, y) : 0.0)
                Lo += on_ ? o * net_at(g, r, y) : 0.0
            end
            Lu + Lo
        end
        # the share of the pair's additions r still makes this year (headroom scaling)
        keepfrac(g, r, y) = tools_fg_at(g, r, y) * (rn.pace_move_all && cuton(r, y) ? 1 - ownshare(g, r) : 1.0)
        # the owners' capacity built at home instead (kept up at home, no wear): o x the origin's
        # expansion under an active cut (pace_move_all), else o x (1 - f_g) x its gross additions
        function tools_moved(g, fr, o, yr=year)
            M = 0.0; d_ = rn.pace_tools_d
            for y in ps0:yr
                if rn.pace_move_all
                    M += cuton(fr, y) ? o * net_at(g, fr, y) : 0.0
                else
                    M = (1 - d_) * M + o * (1 - tools_fg_at(g, fr, y)) * add_at(g, fr, y)
                end
            end
            M
        end
        lost = (on && !toolsoff) ? Dict((g, r) => tools_lost(g, r) for (g, r) in mc.parameters["ree_pace"]) : Dict{Tuple{String,String},Float64}()
        # under a pace_limit: the limit is on in region r this year (and not lifted by a free floor)
        limited(g, r) = haskey(rn.pace_limit, r) && year >= rn.pace_limit[r][1] && !(rn.pace_floor_free && haskey(rn.pace_floor, (year, g, r)))
        # the share of r's growth of g that firms of another region own and build at home under a
        # pace_limit (under equipment controls the moved additions are counted in `lost`)
        movew(g, r) = limited(g, r) ? 1.0 : 0.0
        moved(g, r) = movew(g, r) * sum((o for (g2, fr, _, o) in rn.pace_move if g2 == g && fr == r); init=0.0)
        # the yearly growth ceiling γ of good g in region r: the ONE place it is computed
        function pace_gamma(g, r)
            lim = limited(g, r)
            w = get(rn.pace_limit_goods, g, 1.0); 0 <= w <= 1 || error("RareEarthNest: pace_limit_goods share for $g must be in [0, 1]")
            sc = lim ? get(rn.pace_limit_s, g, rn.pace_limit[r][2]) : 1.0
            _re_pace_rate(rn, g, r) * (lim ? w * sc + 1 - w : 1.0) * (1 - moved(g, r))
        end
        # the level this year's ceiling grows from: the highest of the run's own earlier
        # outputs, the baseline's of the year before, capacity installed (pace_base) and,
        # with pace_capacity, last year's ceiling
        # cap_floor: after a spell in which the capital floor bound (λk < 0.999), the ceiling
        # grows from the capital held at the spell's last year expressed as output (held
        # capital x output per unit of capital in the last year before it in which the floor
        # was slack), and from the run's outputs since: not from the pre-spell peak, nor from
        # the baseline. nothing = no spell so far.
        capn_ = haskey(mc.sets, "endwc") ? only(string.(collect(mc.sets["endwc"]))) : ""
        kfin(x) = (v = _re_num(x); isfinite(v) ? v : 0.0)
        kheld(d, g, r) = _re_num(d["qes"][capn_, g, r]) + (haskey(d, "re_kidle") ? max(kfin(d["re_kidle"][g, r]), 0.0) : 0.0)
        kbound(d, g, r) = haskey(d, "re_kflam") && kfin(d["re_kflam"][g, r]) > 0 && kfin(d["re_kflam"][g, r]) < 0.999
        function kspell_top(g, r)
            (on && haskey(rn.cap_floor, g)) || return nothing
            ys = sort([y for y in keys(run.states) if y < year && kbound(run.states[y], g, r)])
            isempty(ys) && return nothing
            yb = last(ys); y0 = yb
            while (y0 - 1) in ys
                y0 -= 1
            end
            # output per unit of capital in the year before the spell's last stretch (slack)
            ds = haskey(run.states, y0 - 1) ? run.states[y0-1] : run.baseline.states[y0-1]
            kpo = q(ds, g, r) / _re_num(ds["qes"][capn_, g, r])
            top = kheld(run.states[yb], g, r) * kpo
            for (y, d) in run.states
                yb < y < year && (top = max(top, q(d, g, r)))
            end
            top
        end
        function pace_top(g, r)
            kt = kspell_top(g, r)
            kt === nothing || return kt
            top = q(run.baseline.states[year-1], g, r)
            for (y, d) in run.states
                y < year && (top = max(top, q(d, g, r)))
            end
            top = max(top, get(rn.pace_base, (year - 1, g, r), 0.0))
            kprev = rn.pace_capacity && year - 1 >= ps0 && haskey(run.states, year - 1) ? _re_num(run.states[year-1]["re_ocap"][g, r]) : 0.0
            max(top, kprev)
        end
        tops = on ? Dict((g, r) => pace_top(g, r) for (g, r) in mc.parameters["ree_pace"]) : Dict{Tuple{String,String},Float64}()
        all(k -> k in mc.parameters["ree_pace"] && rn.pace_mult_cap[k] >= 1, keys(rn.pace_mult_cap)) ||
            error("RareEarthNest: pace_mult_cap names a cell outside the pace goods, or a multiple below 1")
        for (g, r) in mc.parameters["ree_pace"]
            mc.data["re_ocap"][g, r] = if on
                lim = limited(g, r)
                γ = pace_gamma(g, r)
                if haskey(rn.pace_loss, r) && year >= rn.pace_loss[r][1] && (!haskey(rn.pace_loss_years, r) || year < rn.pace_loss[r][1] + rn.pace_loss_years[r])
                    y0, sh = rn.pace_loss[r]
                    prev = haskey(run.states, y0 - 1) ? q(run.states[y0-1], g, r) : q(run.baseline.states[y0-1], g, r)
                    since = [q(d, g, r) for (y, d) in run.states if y0 <= y < year]
                    kprev = rn.pace_capacity && year - 1 >= ps0 && haskey(run.states, year - 1) ? _re_num(run.states[year-1]["re_ocap"][g, r]) : 0.0
                    year == y0 || isempty(since) ? (1 - sh) * prev : (1 + γ) * max(maximum(since), kprev)
                else
                    # never below the baseline's own output of the year (its growth can pass
                    # γ in regions with a tiny base), except under a pace_limit
                    top = tops[(g, r)]
                    c = (lim || kspell_top(g, r) !== nothing) ? (1 + γ) * top : max((1 + γ) * top, 1.001 * q(run.baseline.states[year], g, r))
                    # short of tools (pace_tools_cut / pace_tools_recv): the pair's output less
                    # the capacity lost, plus the share f_g of the normal headroom over it
                    L = get(lost, (g, r), 0.0)
                    if L > 0 || (on && !toolsoff && keepfrac(g, r, year) < 1 - 1e-9)
                        Qp = tref(year, g, "qo", r)
                        c = max(min(c, Qp - L + keepfrac(g, r, year) * max(0.0, c - Qp)), 0.01 * Qp)
                    end
                    # additions that owners in other regions build at home instead (pace_move)
                    for (g2, fr, to_, o) in rn.pace_move
                        (g2 == g && to_ == r) || continue
                        if movew(g, fr) > 0 && haskey(tops, (g, fr))
                            c += _re_pace_rate(rn, g, fr) * o * movew(g, fr) * tops[(g, fr)]
                        elseif on && !toolsoff
                            # the moved stock on top of the ceiling grown from the region's own
                            # capacity net of last year's moved stock (otherwise the moved stock
                            # compounds at γ in the owner's top)
                            M = tools_moved(g, fr, o); M1 = year - 1 >= ps0 ? tools_moved(g, fr, o, year - 1) : 0.0
                            M > 0 && (c = max(c - (1 + γ) * M1, tref(year, g, "qo", r)) + M)
                        end
                    end
                    c
                end
            else
                1000 * mc.parameters["ree_pace_ref"][(g, r)][2]
            end
            if run.phase == :policy && haskey(rn.pace_floor, (year, g, r))
                yA = haskey(rn.home_learn_endo, (g, r)) ? _re_learn_endo_A(rn, run, year, g, r)^rn.home_learn_endo[(g, r)][3] : 1.0
                mc.data["re_ocap"][g, r] = max(mc.data["re_ocap"][g, r], yA * rn.pace_floor[(year, g, r)])
            end
            if on && haskey(rn.pace_mult_cap, (g, r))
                mc.data["re_ocap"][g, r] = min(mc.data["re_ocap"][g, r], rn.pace_mult_cap[(g, r)] * q(run.baseline.states[year], g, r))
            end
            # pace_decay: the decaying ceiling D(t), after every other rule (loss first, then decay)
            if on && haskey(rn.pace_decay, (r, g)) && year >= rn.pace_decay[(r, g)][1]
                yd, rate, fl = rn.pace_decay[(r, g)]
                Q0 = haskey(run.states, yd - 1) ? q(run.states[yd-1], g, r) : q(run.baseline.states[yd-1], g, r)
                S = (haskey(rn.pace_loss, r) && year >= rn.pace_loss[r][1]) ? 1 - rn.pace_loss[r][2] : 1.0
                D = max(Q0 * S * (1 - rate)^(year - yd), fl * Q0)   # year yd is pure loss, decay from yd + 1
                (isfinite(D) && D > 0) || error("RareEarthNest: pace_decay: no decay ceiling for $g in $r in $year (Q0 $Q0)")
                mc.data["re_ocap"][g, r] = min(mc.data["re_ocap"][g, r], D)
            end
        end
        # the shrink floor: (1 - δ) x last year's output (this run's, else the baseline's),
        # from the ceiling's first year; never above 0.999 x the ceiling
        if !isempty(rn.pace_shrink)
            _re_shrink_data!(rn, mc)
            for (g, r) in mc.parameters["ree_pace"]
                haskey(rn.pace_shrink, g) || continue
                inloss = haskey(rn.pace_loss, r) && year == rn.pace_loss[r][1]   # the loss year: no floor
                mc.data["re_ofloor"][g, r] = if on && !inloss
                    prev = haskey(run.states, year - 1) ? q(run.states[year-1], g, r) : q(run.baseline.states[year-1], g, r)
                    # never tighter than the baseline's own fall that year (a
                    # baseline cell falling more than δ would push the run above its baseline)
                    bfall = q(run.baseline.states[year], g, r) / q(run.baseline.states[year-1], g, r)
                    k = isfinite(bfall) ? min(1 - rn.pace_shrink[g], bfall) : 1 - rn.pace_shrink[g]
                    min(k * prev, 0.999 * _re_num(mc.data["re_ocap"][g, r]))
                else
                    1e-6 * mc.parameters["ree_pace_ref"][(g, r)][2]
                end
            end
        end
        # the capital floor (cap_floor): held capital >= (1 - δ) x last year's held capital
        # (this run's, else the baseline's), from the ceiling's first year; never tighter than
        # the baseline's own fall of the makers' capital that year (as the shrink floor)
        if !isempty(rn.cap_floor)
            _re_kfloor_data!(rn, mc)
            for (g, r) in mc.parameters["ree_kfloor"]
                inloss = haskey(rn.pace_loss, r) && year == rn.pace_loss[r][1]
                # pace_loss_kill: the floor holds in the loss year too, on the surviving share
                kshare = (inloss && rn.pace_loss_kill) ? 1 - rn.pace_loss[r][2] : 1.0
                # pace_loss_idle: the floor holds in the loss year on the full held capital (kshare 1)
                mc.data["re_kfloor"][g, r] = if on && (!inloss || rn.pace_loss_kill || rn.pace_loss_idle)
                    prev = haskey(run.states, year - 1) ? kheld(run.states[year-1], g, r) : kheld(run.baseline.states[year-1], g, r)
                    bk(y) = _re_num(run.baseline.states[y]["qes"][capn_, g, r])
                    bfall = bk(year) / bk(year - 1)
                    # where the baseline itself falls faster than δ, the floor sits 0.1% below the
                    # baseline's own fall: a run on its baseline path must lie off the kink, which the
                    # smoothed complementarity (μ) cannot hold exactly (at δ 0.04 such cells
                    # move the no-shock check off zero by about 1e-5; 0.1% leaves λk within ~1e-7 of 1)
                    k = isfinite(bfall) ? min(1 - rn.cap_floor[g], (1 - 1e-3) * bfall) : 1 - rn.cap_floor[g]
                    kshare * k * prev
                else
                    1e-6 * mc.parameters["ree_kfloor_ref"][(g, r)]
                end
            end
        end
        # pace_loss_kill: the lost share of the makers' held capital leaves the regional stock in the
        # loss year (once: the shock runs once per year, after advance_period! has set the stock)
        (rn.pace_loss_idle && (rn.pace_loss_kill || isempty(rn.cap_floor))) && error("RareEarthNest: pace_loss_idle needs cap_floor (CHIP_CAPFLOOR) and not pace_loss_kill")
        if rn.pace_loss_kill && on
            isempty(rn.cap_floor) && error("RareEarthNest: pace_loss_kill needs cap_floor (CHIP_CAPFLOOR)")
            haskey(mc.data, "ic_kb") && error("RareEarthNest: pace_loss_kill does not support industry capital")
            for (r, (y0, sh)) in rn.pace_loss
                year == y0 || continue
                d0 = haskey(run.states, y0 - 1) ? run.states[y0-1] : run.baseline.states[y0-1]
                D = sh * sum((kheld(d0, g, r2) for (g, r2) in mc.parameters["ree_kfloor"] if r2 == r); init=0.0)
                qe0 = Float64(mc.data["qe"][capn_, r])
                (isfinite(D) && 0 < D < qe0) || error("RareEarthNest: pace_loss_kill: capital to destroy in $r ($D) not in (0, $qe0)")
                f = (qe0 - D) / qe0
                mc.data["qe"][capn_, r] = qe0 - D
                mc.data["kb"][r] = Float64(mc.data["kb"][r]) * f
                println(stderr, "CHIP_LOSS_KILL: $r $year: capital stock x $(round(f, digits=6)) (destroys $(round(D, sigdigits=5)), share $sh of the chipmakers' held capital in $(y0 - 1))")
            end
        end
    end
    if !isempty(rn.out_path)
        _re_hpath_data!(rn, mc)
        hon = run.phase == :policy && year != 0 && year >= rn.start
        if hon
            isempty(rn.out_path_ref) && ((run.baseline !== nothing && haskey(run.baseline.states, rn.out_path_base) && haskey(run.baseline.states, year)) ||
                error("RareEarthNest: out_path needs the baseline's states of $(rn.out_path_base) and $year"))
        end
        hq(y, g, r) = isempty(rn.out_path_ref) ? _re_num(run.baseline.states[y]["qca"][g, g, r]) :
            get(rn.out_path_ref, (y, g, r)) do
                error("RareEarthNest: out_path_ref has no output of $g in $r in $y")
            end
        for (g, r) in mc.parameters["ree_hpath"]
            if hon
                b0 = hq(rn.out_path_base, g, r); by = hq(year, g, r)
                (isfinite(b0) && isfinite(by) && b0 > 0 && by > 0) || error("RareEarthNest: out_path: no reference output of $g in $r ($(rn.out_path_base), $year)")
                mc.data["re_hcap"][g, r] = max(re_path_index(re_out_path(rn, g, r), year) * b0, by)
                onc = g in rn.curve_goods && year >= get(rn.curve_from_goods, g, rn.curve_from)
                mc.data["re_hk"][g, r] = (haskey(rn.out_path_hard, g) && !(rn.out_path_hard_to_curve && onc)) ? rn.out_path_hard[g] :
                    onc ? get(rn.out_path_k2_goods, g, rn.out_path_k2) : get(rn.out_path_k_goods, g, rn.out_path_k)
            else
                mc.data["re_hcap"][g, r] = 1000 * mc.parameters["ree_hpath_ref"][(g, r)][2]
                mc.data["re_hk"][g, r] = get(rn.out_path_k_goods, g, rn.out_path_k)
            end
        end
    end
    if !isempty(rn.home_shift) && run.phase == :policy && year != 0
        α = mc.data["α_qfdqfm"]; esubd = mc.parameters["esubd"]; acts = string.(collect(mc.sets["acts"]))
        for ((y, g, r), M) in rn.home_shift
            y == year || continue
            M > 0 || error("RareEarthNest: home_shift for $g in $r must be positive")
            α0 = run.baseline.states[year]["α_qfdqfm"]
            F = M^(1 / _re_num(esubd[g, r]))
            for a in acts
                d0, m0 = _re_num(α0["dom", g, a, r]), _re_num(α0["imp", g, a, r])
                (isfinite(d0) && isfinite(m0) && d0 > 0 && m0 > 0) || continue
                tot = d0 + m0; den = F * d0 + m0
                α["dom", g, a, r] = tot * F * d0 / den; α["imp", g, a, r] = tot * m0 / den
            end
        end
    end
    if !isempty(rn.home_learn) && run.phase == :policy && year != 0
        γ = mc.data["γ_qintva"]; γ0 = run.baseline.states[year]["γ_qintva"]
        for ((y, a, r), A) in rn.home_learn
            y == year || continue
            (isfinite(A) && A > 0) || error("RareEarthNest: home_learn for $a in $r must be positive")
            γ[a, r] = _re_num(γ0[a, r]) * A
        end
    end
    if !isempty(rn.home_learn_endo) && run.phase == :policy && year != 0
        γ = mc.data["γ_qintva"]; γ0 = run.baseline.states[year]["γ_qintva"]
        for ((a, r), (b, st, sy)) in rn.home_learn_endo
            (0 < b <= 1 && 0 <= sy <= 1) || error("RareEarthNest: home_learn_endo for $a in $r: b in (0, 1], s in [0, 1]")
            A = _re_learn_endo_A(rn, run, year, a, r)
            γ[a, r] = _re_num(γ0[a, r]) * get(rn.home_learn, (year, a, r), 1.0) * A
            A > 1 && println("RareEarthNest: home_learn_endo $a $r $year A=$(round(A; digits=5))")
        end
    end
    capped = mc.parameters["ree_capped"]
    _re_check_cut_goods(rn)
    for (b, _, _, c) in _re_blocks(rn)
        mc.data["re_cap"][b] = if run.phase == :baseline && year != 0
            _re_open_cap(rn, mc, b)
        else
            f = _re_cap_ref(rn, run, year, b, capped)
            # a buyer block cuts only the part from its sources: cap = total - cut x that part
            # (the other sources' part stays, a stand-in for re-sourcing)
            fsrc = !haskey(rn.block_buyers, b) ? f :
                   isempty(rn.cap_flows) ? _re_buyer_parts(rn, reference_state(run, year), nothing, year, b, capped)[2] :
                                           _re_buyer_parts(rn, nothing, rn.cap_flows, year, b, capped)[2]
            # whole-flow blocks: (1 - cut) x flow
            # an exempt_makers block: the makers' part, read only when a cut applies
            fex() = isempty(rn.cap_flows) ? _re_exempt_part(rn, reference_state(run, year), nothing, year, b, capped) :
                                            _re_exempt_part(rn, nothing, rn.cap_flows, year, b, capped)
            keep(cut) = haskey(rn.block_buyers, b) ? (b in rn.buyer_cut_total ? (1 - cut) * f : f - cut * fsrc) : haskey(rn.exempt_makers, b) ? (1 - cut) * f + cut * fex() : (1 - cut) * f
            # REE_OPEN only before a cut starts (the solve that turns it on may be
            # stepped); with no cut, or after the cap is lifted, the cap is out of reach
            if haskey(rn.paths, b)
                cy = year == 0 ? 0.0 : re_block_cut(rn, b, c, year)
                # a year with no cut is open (not REE_OPEN): a block waiting for a later
                # step must not bind on flows diverted to it
                cy > 0 ? keep(cy) * _re_grow(rn, b, year) : (year == 0 && c > 0) ? REE_OPEN * f : _re_open_cap(rn, mc, b)
            else
                k = year == 0 ? 0.0 : re_phase(rn, year)
                (c > 0 && k > 0) ? keep(c * k) : (c > 0 && (year == 0 || year < rn.start)) ? REE_OPEN * f : _re_open_cap(rn, mc, b)
            end
        end
    end
    _re_hold_dust!(rn, mc, year, run)
    # alloc_acts: on where this year's cut on one of the region's goods reaches it; the no-wedge tax powers
    # (the year's baseline in a policy run) and the reference use of the anchor good (alloc_ref)
    if !isempty(rn.alloc_acts) && haskey(mc.parameters, "ree_alloc")
        _re_alloc_data!(rn, mc)
        aregs, agoods, aanch, aacts, dcells, mcells = mc.parameters["ree_alloc"]
        pol = run.phase == :policy && year != 0
        src = pol ? run.baseline.states[year] : mc.data
        cutnow(b) = haskey(rn.paths, b[1]) ? re_block_cut(rn, b[1], b[4], year) : b[4] * re_phase(rn, year)
        for (cs, v, t0) in ((dcells, "tfd", "re_at0d"), (mcells, "tfm", "re_at0m")), (g, a, r) in cs
            x = _re_num(src[v][g, a, r]); mc.data[t0]["$g|$a|$r"] = isfinite(x) && x > 0 ? x : 1.0
        end
        for r in aregs
            on = pol && any(b -> b[2] in agoods[r] && r in b[3] && !(r in _re_src(rn, b[1])) && cutnow(b) > 0, _re_blocks(rn))
            mc.data["re_aon"][r] = on ? 1.0 : 0.0
            on || continue
            for a in aacts[r]
                x = get(rn.alloc_ref, (year, aanch[r], a, r), NaN)
                (isfinite(x) && x > 0) || error("RareEarthNest: alloc_ref has no positive use of $(aanch[r]) by $a in $r for $year")
                mc.data["re_aref"]["$a|$r"] = x
            end
        end
    end
    # rent_waste: g0 = this year's γ (after home_learn); the buyer taxes' no-tax powers
    if _re_waste_on(rn, mc)
        wregs, wacts, tcells = mc.parameters["ree_waste"]
        _re_waste_data!(rn, mc)
        for r in wregs, a in wacts[r]
            mc.data["re_wg0"][a, r] = _re_num(mc.data["γ_qintva"][a, r])
        end
        if !isempty(tcells)
            bs = (run.phase == :policy && year != 0) ? run.baseline.states[year] : nothing
            for (i, c) in enumerate(tcells)
                v = bs === nothing ? NaN : _re_num(bs["tfm"][c...])
                mc.data["re_wtb"][string(i)] = isfinite(v) && v > 0 ? v : _re_num(mc.data["tfm"][c...])
            end
        end
    end
    return nothing
end

# LINK_HOLD_DUST="yt,w" (solver option): in policy years from LINK_HOLD_FROM
# (default 2026), the exports of these goods from a source with (almost) no own output (below LINK_HOLD_OUT,
# default 1e-3, of world output of the good in the year's reference state) to a destination where they are a
# small part of its imports (below LINK_HOLD_SHARE, default 1e-3) are held at the reference state's (the
# no-controls baseline's) quantity; the export tax power txs of the cell is the closure partner, so the model
# stays square. A re-exporter with no mine cannot scale up exports (supply is the limit); at the flat GTAP σM
# importers otherwise turn to these near-empty cells and their prices explode. Earlier years and the
# baseline phase have the standard closure (the hold is undone). Unset (default): off.
function _re_hold_dust!(rn, mc, year, run)
    goods = String.(filter(!isempty, strip.(split(get(ENV, "LINK_HOLD_DUST", ""), ","))))
    isempty(goods) && return nothing
    hfrom = parse(Int, get(ENV, "LINK_HOLD_FROM", "2026"))
    tout = parse(Float64, get(ENV, "LINK_HOLD_OUT", "1e-3")); tsh = parse(Float64, get(ENV, "LINK_HOLD_SHARE", "1e-3"))
    haskey(mc.fixed, "qxs") || (mc.fixed["qxs"] = NamedArray(falses(size(mc.data["qxs"])), names(mc.data["qxs"])))
    prev = get(mc.parameters, "re_hold_cells", Tuple{String,String,String}[])
    on = run.phase == :policy && year != 0 && year >= hfrom
    ref = on ? reference_state(run, year) : nothing
    cells = Tuple{String,String,String}[]
    if on
        regs = string.(collect(mc.sets["reg"])); acts = string.(collect(mc.sets["acts"]))
        prevset = Set(prev)
        fin(x) = (x = _re_num(x); isfinite(x) ? x : 0.0)
        for g in goods
            g in string.(collect(mc.sets["comm"])) || error("LINK_HOLD_DUST: $g is not a commodity")
            # the capped sources of this good only (a combined run's chip caps name the US bloc as sources)
            csrc = Set(s for b in _re_blocks(rn) if b[2] == g for s in _re_src(rn, b[1]))
            out = Dict(r => sum(fin(ref["qca"][g, a, r]) for a in acts) for r in regs); world = sum(values(out))
            for d in regs
                tot = sum(fin(ref["qxs"][g, s, d]) for s in regs)
                tot > 0 || continue
                for s in regs
                    (s == d || s in csrc) && continue
                    x = fin(ref["qxs"][g, s, d])
                    (x > 0 && x / tot < tsh && out[s] < tout * world) || continue
                    (is_valid(mc.model, mc.model[:qxs][g, s, d]) && is_valid(mc.model, mc.model[:txs][g, s, d])) || continue
                    # a txs already free (a cap's rent) is left alone; one freed by last year's hold stays held
                    (mc.fixed["txs"][g, s, d] || (g, s, d) in prevset) || continue
                    push!(cells, (g, s, d))
                end
            end
        end
    end
    # undo the cells held last time and not now (an earlier year, the baseline, or a new path)
    for c in setdiff(prev, cells)
        mc.fixed["qxs"][c...] = false; mc.fixed["txs"][c...] = true
        r0 = (run.baseline !== nothing && year != 0 && haskey(run.baseline.states, year)) ? run.baseline.states[year] : nothing
        r0 === nothing && (r0 = mc.parameters[_RE_REF])
        mc.data["txs"][c...] = r0["txs"][c...]
    end
    for c in cells
        mc.fixed["qxs"][c...] = true; mc.fixed["txs"][c...] = false
        mc.data["qxs"][c...] = ref["qxs"][c...]
    end
    mc.parameters["re_hold_cells"] = cells
    if on && (isempty(prev) || year == hfrom)
        println(stderr, "LINK_HOLD_DUST $year: $(length(cells)) cells held at the no-controls quantity (goods $(join(goods, ",")), out < $tout of world, share < $tsh)")
        for g in goods, d in unique(getindex.(filter(c -> c[1] == g, cells), 3))
            tot = sum(_re_num(x) for x in ref["qxs"][g, :, d] if isfinite(_re_num(x)))
            hs = [c[2] for c in cells if c[1] == g && c[3] == d]
            sh = sum(_re_num(ref["qxs"][g, s, d]) for s in hs) / tot
            println(stderr, "  $g -> $d: $(length(hs)) sources ($(join(hs, " "))), share of imports $(round(sh; sigdigits=3))")
        end
        flush(stderr)
    end
    return nothing
end

# rent_waste: g0 again after the shock (a γ shock applied after
# before_solve!, e.g. by apply_shock, would otherwise only be a start value of the free γ)
function check_shock(rn::RareEarthNest, mc, year, run)
    _re_waste_on(rn, mc) || return nothing
    wregs, wacts, _ = mc.parameters["ree_waste"]
    for r in wregs, a in wacts[r]
        mc.data["re_wg0"][a, r] = _re_num(mc.data["γ_qintva"][a, r])
    end
    return nothing
end

_re_waste_reset!(rn::RareEarthNest, mc) = begin
    wregs, wacts, _ = mc.parameters["ree_waste"]
    for r in wregs, a in wacts[r]
        mc.data["γ_qintva"][a, r] = mc.data["re_wg0"][a, r]
    end
end
# resume: the resumed state holds γ with the last year's loss, as run.states does;
# the next year starts from γ without it, as after_solve! leaves it in an unbroken run
resume_data!(rn::RareEarthNest, mc, run) = (_re_waste_on(rn, mc) && run.phase == :policy && _re_waste_reset!(rn, mc); nothing)

function after_solve!(rn::RareEarthNest, mc, year, run)
    # temporary thrift (mu_step_thrift): at the year's solution η is 0 and θ is 1
    if haskey(mc.data, "re_thm") && haskey(mc.parameters, "ree_tm_cells") && !isempty(mc.parameters["ree_tm_cells"])
        cells = mc.parameters["ree_tm_cells"]
        me = maximum(abs(_re_num(mc.data["re_tetm"][k])) for k in cells)
        mt = maximum(abs(log(_re_num(mc.data["re_thm"][k]))) for k in cells)
        println(stderr, "RareEarthNest: temporary thrift at the $year solution: max |η| $me, max |log θ| $mt")
        (me == 0 && mt < 1e-6) || error("RareEarthNest: temporary thrift left at the solution of $year: max |η| $me, max |log θ| $mt")   # a solver-tolerance |log θ| is printed, not an error
    end
    # rent_waste: the next year starts from γ without this year's loss (run.states holds it)
    _re_waste_on(rn, mc) && run.phase == :policy && _re_waste_reset!(rn, mc)
    capped = mc.parameters["ree_capped"]
    good = Dict(k => gd for (k, gd, _, _) in _re_blocks(rn))
    for g in _re_block_names(rn)
        flow = _re_flow(rn, mc.data, g, capped)
        λ = _re_num(mc.data["re_lam"][g])
        push!(run.reports, (module_name="RareEarthNest", year=year, good=g, flow=flow, cap=_re_num(mc.data["re_cap"][g]),
            wedge=λ - 1, binding=λ - 1 > 1e-6, eps=re_eps(rn, year == 0 ? rn.start : year), sigm=get(rn.sigm_goods, good[g], re_sigm(rn, year == 0 ? rn.start : year))))
    end
    return nothing
end
