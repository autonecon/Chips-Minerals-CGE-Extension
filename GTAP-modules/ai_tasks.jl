# Tasks done by people or by AI, after Acemoglu and Restrepo (2018, AER
# 108(6); 2019, JEP 33(2)).
#
# Each occupation's work in each activity is a bundle of tasks. A share Γ of
# them is done by AI, the rest by people. The occupation's input qfe(o,a,r),
# which the value-added nest (core or GTAP-E) buys at pfe(o,a,r), becomes a
# CES of the two:
#
#   qfe = [Γ^(1/σ) (A_K K)^((σ-1)/σ) + (1-Γ)^(1/σ) (A_L L)^((σ-1)/σ)]^(σ/(σ-1))
#   pfe = [Γ pk^(1-σ) + (1-Γ) (w/A_L)^(1-σ)]^(1/(1-σ))       (pk^Γ (w/A_L)^(1-Γ) at σ = 1)
#   L   = qfe/A_L (1-Γ) (A_L pfe / w)^σ                        human labour (hours)
#   K   = qfe Γ (pfe / pk)^σ                                   AI tasks
#
# w = peb tfe is the tax-inclusive wage, pk the cost of an AI task. An AI
# task uses capital and, if `electricity` is given, electricity in fixed
# proportions:
#
#   pk = (pfe(cap,a,r) kc + pfa(ely,a,r) ec) / A_K
#
# kc and ec are set at the base so that an AI task first costs (1 - c) of the
# human cost of the task, c = `saving` (Acemoglu 2025: about 27% on affected
# tasks), with electricity a share `electricity_share` of that cost. They are
# fixed from the prices in mc.data when the module is first attached, so
# attach it to the calibrated base. Along a baseline, wages rise against the
# capital rental, so at A_K = 1 the saving drifts up (27% in 2022, about 34%
# by 2025 with default drivers). A
# scenario therefore anchors A_K on its first adoption year with
# ai_cost_anchor (saving exactly c there) and applies its cost path on top;
# ai_tasks_report gives the saving in every year.
#
# Levers, by occupation, activity and region (held fixed; set them in a
# scenario's apply_shock):
#   at_gamma  Γ, share of the occupation's tasks done by AI     (0 in the base)
#   at_ak     A_K, AI efficiency: AI's cost per task falls as it rises  (1)
#   at_al     A_L, augmentation of the human tasks left          (1)
#
# With Γ = 0 the model is the core model: L = qfe, pfe = w. GTAP-RD's labour
# efficiency (afe) still applies to the occupation's whole task bundle.
#
# Cost-driven adoption (adoption = :cost, off by default).
# AI keeps a task only while it is cheaper than a person (the cut-off of
# Acemoglu and Restrepo 2018), so Γ is solved with prices, not set:
#
#   Γ = Γmax F(ρ) / F(ρc),   ρ = pk A_L / w,   F(ρ) = 1 / (1 + ρ^θ),   ρc = 1 - c
#   (with selection, ρc solves ρc S_1(F(ρc)) = 1 - c: "Task selection" below)
#
# ρ is AI's cost relative to a person's per task (1 - saving). F is the share
# of exposed tasks on which AI is cheaper when task-level cost ratios are
# log-logistic around ρ with shape θ = `theta` (assumed 10, sensitivities 5
# and 20; the standard deviation of the log cost ratio is π/(θ√3): 0.36,
# 0.18, 0.09). Γmax (at_gmax) is the data path, which is already screened for
# cost (exposure × substitutable share × intensity × adoption), so the ratio
# F(ρ)/F(ρc) is one where AI saves c: the data path is reproduced exactly at
# the anchor. AI's share retreats when AI loses its edge (wages fall, capital
# or electricity get dearer) and can rise above the data path by at most
# 1/F(ρc) - 1 (4.3% at θ = 10) when AI gets cheaper. Γmax = 0 gives Γ = 0
# exactly, so the base and baseline are unchanged. Limits: the CES charges
# every AI task the cell's average cost (no selection of the cheapest tasks),
# and Γ adjusts fully within the year (see "Task selection" below for the
# switch that removes the first limit).
#
# Task selection (selection = true, off by default in the module, but
# scenarios/ai_economy/ai_model.jl turns it on with adoption = :cost unless
# AI_SELECTION=0; needs adoption = :cost). With task cost ratios
# R = ρ X, X log-logistic (median 1, shape θ), AI takes the cheapest share q of
# the exposed tasks, q = F(ρ) (or the larger share lock-in keeps). Their
# arithmetic mean cost is S_1(q) ρ, and the task CES aggregates them with the
# power mean of order 1 - σ, S(q) = S_(1-σ)(q) (geometric at σ = 1; formulas at
# _at_sel3), so it charges AI tasks S pk instead of pk: pfe uses S pk, and AI
# tasks at_qk (in units of the median task, cost pk) are qfe Γ (pfe/(S pk))^σ S
# = qfe Γ (pfe/pk)^σ S^(1-σ), exactly the sum over the selected tasks. Spending
# pk at_qk, capital and power per unit, and the import channel are unchanged.
# The calibration point becomes ρc with ρc S_1(F(ρc)) = 1 - c (the tasks AI
# takes save c on average, as Acemoglu's estimate is read), used in Γmax/F(ρc),
# in the base coefficients and in ai_cost_anchor (0.7346 at θ = 10, 0.843 at
# θ = 5: a ratio exists only for θ > (1 - c)/c). S_1 is 0.88 at ρ = 1, θ = 10,
# and slightly above 1 when nearly all tasks are taken (1.017 at q = 1, the
# mean of X over its median); S_0 is at most 1. With lock-in q can exceed 1 if
# the ceiling falls; S is then held at q = 1. Off, the code is the rule above exactly.
#
# Cost-driven adoption within a technical ceiling (adoption = :expand, off by
# default). The same cut-off, but the ceiling is technical and the
# calibration point is the scenario's intensity:
#
#   Γ = Γtech / (1 + κ (ρ/ρref)^θ),   κ = (1 - ι)/ι,   ρ = pk A_L / w
#
# solved as Γ (ι + (1 - ι) (ρ/ρref)^θ) = ι Γtech. Γtech (at_gmax) is exposure
# x firm adoption, the tasks AI could do in firms that use it (the data path
# divided by its intensity: the fast_broad path for central). ι (at_iota, in
# (0, 1]) is the scenario's intensity, the share of those tasks firms move to
# AI along the calibration run's own cost path (not at today's costs: ρref
# follows that run year by year, so its own cost changes are absorbed). ρref
# (at_rref) is the cost ratio solved in the data-driven run that the
# scenario is calibrated on, by cell and year, so at ρ = ρref Γ = ι Γtech,
# the data path, and that run is reproduced. Cheaper AI
# raises Γ towards Γtech (never past it), dearer AI lowers it; θ (assumed 5,
# sensitivities 3 and 10) sets only how fast: at ρref the elasticity of Γ in
# ρ is -θ(1 - ι). ι = 1 gives Γ = Γtech whatever the cost. The :cost rule is
# the special case ι = 1/(1 + (1 - c)^θ), ρref = 1 - c, Γtech = Γmax/F(1 - c).
# Γtech = 0 gives Γ = 0 exactly. Needs σ = 1: with σ > 1 cheaper AI already
# raises AI's cost share at a fixed Γ, so a cost cut-off on Γ on top counts
# the same price fall twice; AiTasks refuses :expand with sigma != 1. Limits: A_L (the
# augmentation lever) does not follow the solved Γ / Γtech; the CES charges
# every AI task the cell's average cost, and the newly adopted tasks are by
# the cut-off logic dearer than the average adopted one, so under expansion
# the cost saving (the ΔΓ ln ρ term) is most likely overstated (an upper
# bound), and under retreat the gain on the tasks kept is understated; Γ
# adjusts fully within the year.
#
# Capital per AI task (`capital_price` = true, off by default): a lever
# at_kmark (1 in the base) multiplies the capital an AI task uses, so a rise in
# AI's price can fall on its capital part only, leaving its electricity per
# task as it was:
#
#   pk = (pfe(cap,a,r) kc at_kmark + pfa(ely,a,r) ec) / A_K
#
# With price_mode = :capital (the default) the extra capital is bought like any
# other (a real cost, no markup income); with :markup at_kmark is instead a
# wedge whose revenue is income (AiTasks docstring).
# Off, the equations are exactly those above.
#
# Firm lock-in (`lock_down` < 1, off by default at 1; a loss-leader extension).
# With :cost or :expand, the share above is the cost-best share Γ*(ρ) for this year's prices. Once firms have rebuilt processes, software and
# data around AI, going back is costly (switching costs, Klemperer 1995;
# lock-in, Arthur 1989), so the share rises to Γ* at once but falls towards it
# only slowly:
#
#   Γ_t = Γ*_t                                       when Γ*_t >= G
#   Γ_t = G + λ (Γ*_t - G)                           when Γ*_t <  G
#
# G = Γ_t-1, the cell's solved share last year in the same run (at_gprev), and
# λ = `lock_down`, the share of the gap closed in a year (1: no lock-in, the
# rule above; 0: AI tasks are never given back). In one equation,
# Γ = Γ* + (1 - λ) max(G - Γ*, 0), solved with the smooth
# max(x, 0) ≈ (x + sqrt(x^2 + (s G)^2)) / 2, s = `lock_smooth` (1e-3), which
# overstates Γ by at most (1 - λ) s G / 2 (0.05% of last year's share at the
# default) where Γ* is close to G, and by far less elsewhere (assumed; the exact
# max has no derivative where Γ* = G). The bound is per year: the excess passes
# into next year's G, so where Γ* stays near G it builds up, to about 0.1% of
# the share after 15 years at λ 0.2 and 0.3% at λ 0 - still small against the effects reported. The weight 1 - λ is the lever at_lockw,
# set before each solve: 1 - λ in a policy run from `lock_from` (a year) on, in
# cells where G > 1e-12 (smaller is solver noise, taken as 0); 0 in a baseline and before `lock_from`, where the rule is
# then exactly the one above. Needs annual steps. Limits: the speed is the
# same for every cell and does not depend on how long AI has been used or on
# how far the cost has moved (assumed); the cost saving the CES charges is the
# cell's average, so on tasks AI keeps only because of lock-in the CES still
# counts AI as doing them at its average cost (the loss from keeping dear AI is
# in the price of the task bundle, not in a separate switching cost).
#
# AI import channel (`import_to` non-empty, off by default). Off, every region
# makes all its own AI, as above. On, an AI task in a buyer region r (in
# `import_to`) is a CES of a home task and an imported one, with prices at
# A_K = 1:
#
#   pk A_K = [ aH pH^(1-σh) + m ion pI^(1-σh) ]^(1/(1-σh))        (log form at σh = 1)
#   pH = π (μH + t) (pfe(cap,a,r) kc + pfa(ely,a,r) ec)          home task
#   pI = ikap PI_r                                               imported task
#   PI_r^(1-σs) = ion Σ_j ŵ_rj P_rj^(1-σs) + (1 - ion)           import bundle (log form at σs = 1)
#   aH = (1-m) + m (1-ion) hfill,   ŵ_rj = w_rj b_rj / (1 - ifill (1 - Σ_j w_rj b_rj))
#   P_rj = c_j (μ_rj + τ_rj + t_j),   c_j = (ikc pfe(cap,h,j) + iec pfa(ely,h,j)) / E_j
#
# m (at_ishare) is r's import share and w_rj (at_sshare) the supplier shares
# of imports, both at the calibration point; ion (at_ion) 1 turns the import
# nest on, 0 makes r home-only (PI = 1, nothing infinite evaluated); b_rj
# (at_iblock, 1) blocks supplier j for r at 0, on the weight, so the CES
# variety loss raises PI (needs σs > 1; going home-only with m > 0 needs
# σh > 1). Two levers (by buyer, 0 by default) say whether a cut is
# a variety loss or not: at_hfill moves that share of the import weight onto
# home AI when the nest is off, so the home weight is (1-m) + m (1-ion) hfill
# (hfill 1: home AI replaces imports one for one and pk A_K = pH); at_ifill,
# 0 or 1: at 1 the remaining suppliers' weights are renormalised to sum to 1,
# w b / Σ w b, so they replace the blocked one (in the code, w b / (1 - ion
# ifill (1 - Σ w b))). With fill 1 a cut is allowed at σ <= 1 too. A
# value of hfill between 0 and 1 (allowed at σh > 1) is a sensitivity on how far
# home AI makes up for the lost imports. Which
# one fits is a modelling choice to state with each run: with 0 the CES
# says varieties are distinct (losing one costs, the standard trade result);
# with 1 they are the same product from another source. π (at_hprem, 1) is a real cost of home AI (each home
# task uses π times the capital and power); μH (at_hmark) and μ_rj
# (at_imark) are markups (>= 1), τ_rj (at_iwedge) a policy wedge on imports
# (>= 0), t (at_hrent) the rent of a capacity hold, E_j (at_ieff) supplier j's
# efficiency (saves resources, unlike a markup). h = `import_host`, the
# activity that makes AI in supplier regions (`import_from`). ikap (at_ikap,
# by cell), ikc and iec (by supplier) are the reference levers: ai_import_anchor!
# sets them at a calibration state (normally the anchor-year baseline) so that there pI = pH and c_j = 1 with π = μ = b = E = 1, τ = t = 0, and
# the task price equals the home cost. Home and imported tasks follow by
# Shephard's lemma, in levels (0 when AI is not used):
#
#   qH = qk aH (pk A_K / pH)^σh,      qI = qk m ion (pk A_K / pI)^σh
#   Q_r = Σ_cells ikap qI / A_K,      q_rj = Q_r ion ŵ_rj (PI_r / P_rj)^σs
#
# so pk qk = pH qH / A_K + pI qI / A_K and PI Q = Σ_j P_rj q_rj. Home tasks use
# r's capital and power, π kc qH / A_K and π ec qH / A_K; supplier j's host
# activity h supplies ikc X_j / E_j capital and iec X_j / E_j power for its
# exports X_j = Σ_r q_rj (added to its capital row and electricity split), so
# j earns the capital rent and its power prices respond. The buyer pays the
# full price inside pfe; the markups and rents create income without inputs,
# as with markup_to: r gets (μH - 1) and t on home tasks and τ on its imports,
# j gets (μ_rj - 1) c_j q_rj and, if held, t_j c_j q_rj (extra terms in e_y,
# at_import_income). No domestic income backs r's imports, so r's goods trade
# balance moves to pay for them; world Walras is unchanged.
#
# Capacity hold (`hold`, region => (from, to)): in those years of a policy run
# the AI capital located in r, home tasks plus exports hosted in r
# (at_hcap), is fixed at its level in the year before, and a rent t is
# solved instead (a quota rent, paid to r, not a loss of technology); the rent also enters r's export prices. A negative rent (the
# hold props up capital demand would shed) is warned about after the solve.
# Needs annual steps and AI in use the year before.
#
# Limits: one host activity per supplier; a supplier with share 0 at the
# calibration point can never enter (CES weights; give it a small share);
# the reported GDP counts goods trade only, so ai_import_report gives AI
# imports and exports at current and anchor-year prices for GDP adjusted for
# AI services trade; capital and power used for AI exports belong to no
# activity's output, so the host's output and value added exclude them.
# Refused with capital_price (one markup instrument): μH and μ_rj apply to
# the whole task cost, while capital_price's at_kmark applies to its capital
# part only, so a "x2" markup here is a larger wedge than a "x2" at_kmark, by
# about 1/(1 - electricity_share). A region that only supplies (not
# in import_to) cannot be held; to hold it, list it in import_to as a
# home-only buyer (no import share).
#
# The module rewrites the core equations that tie a firm's purchase of an
# endowment to its market: purchase = supply and the tax wedge (e_peb, e_pfe)
# for labour and capital, mobile-factor market clearing (e_pe1), the factor
# price indices (e_pfactor, e_rorg) and regional income (e_y), whose factor
# tax and factor quantities are on qes, the endowment supplied: human
# hours for labour, all capital used (AI included) for capital. With
# electricity, the domestic-import split of the activity's electricity
# purchases (e_qfdqfm, e_pfa) covers AI's electricity too. None of these is
# rewritten by GTAP-E or industry-specific capital.
#
# AI hardware (`hardware`, off by default; used by scenarios/ai_ci_link/run_link.jl). AI tasks also buy chips: a share
# `hardware_share` of an AI task's base cost for each chip commodity in `hardware`,
#
#   pk = (pfe(cap,a,r) kc + pfa(ely,a,r) ec + Σ_g pfa(g,host,r) hc_g) / A_K,
#
# with kc taking 1 - electricity_share - Σ hardware_share. The chips are bought
# through one activity of the region, `hardware_host` (the sector that buys chips for
# data centres in the input-output data), at its price: its domestic-import split of
# each chip good covers its own purchases plus Σ hc_g K / A_K over the region's AI
# tasks (e_qfdqfm, e_pfa replaced for those cells), as electricity above. The host's
# own costs are unchanged; the chips are paid for in the AI user's task price, so a
# dearer chip raises the cost of AI where it is used and, with cost-driven adoption,
# slows it. Chips bought each year stand for the hardware's yearly cost (its
# depreciation). Where the host buys no such chip in a region, that share stays with
# capital (logged). Not with the import channel.
#
# Compute as a stock (`hardware_life` L > 0 years).
# Above, the chips bought in a year are the year's AI tasks times the chips per task: a
# running cost, so a chip shortage hits all of a region's AI at once. With L > 0 AI's
# chips are an installed stock that wears out at δ = 1/L a year. With X the region's AI
# tasks at base cost (Σ p0 K / A_K over its task cells), the chips of good g it buys are
#
#     I_g = c_g (X_t − (1 − δ) X_{t−1}) / δ,     c_g = hardware_share_g / base price,
#
# what the stock needs to grow and to replace wear (equal to the running-cost form when
# X is constant), X_{t−1} from the year before (this run's, else the baseline's; 0 at
# the start). Users pay a rental φ_r x the chip price per task (pk above, each hc term
# times φ), and
#
#     X_t ≥ (1 − δ) X_{t−1},   φ ≤ 1,   one of them holds with equality:
#
# while the stock grows, compute rents at the price of new chips (φ = 1); when chips are
# so dear that AI use would fall faster than the stock wears out, no chips are bought,
# the installed stock keeps running and its rental falls (φ < 1) until it is all used.
# A chip restriction therefore stops new capacity first. The owners' net receipts
# (rentals less chip purchases; negative while the stock is built) go to the region's
# income. For dynamic runs with annual steps (a static run has no year before: its
# AI would buy the whole stock at once).
#
# Own lives (`hardware_lives`, one per hardware good, first = hardware_life): AI's other
# equipment (power, cooling, network gear, buildings) rides on the same stock X, each good
# with its own wear δ_g:
#
#     I_g = c_g max(0, X_t − (1 − δ_g) X_{t−1}) / δ_g,
#
# the purchases that keep a stock c_g X / δ_g of good g (exact while X grows faster than
# −δ_g; the max, smoothed, stops a long-lived good being sold back when X shrinks faster
# than it wears out, and its idle part then simply stands). hardware_share_g is the
# good's yearly cost per task, as for chips, so it is taken out of capital (kc) one for
# one. The rental rule (φ) stays on the first good's wear (the chips'). Empty = every
# good at hardware_life.
#
# Efficiency per chip (`hardware_eff`, region => (E, start, phase-in years), on the goods in
# `hardware_eff_goods`, the chips; an upper-bound range): the
# region's AI gets E_t times more tasks out of each chip, E_t rising in a straight line from 1
# to E over the phase-in from the start year. The chips' stock is held in chip units, X / E_t,
# so a rise in E does not resize the chips already installed:
#
#     I_g = c_g (X_t / E_t − (1 − δ) X_{t−1} / E_{t−1}) / δ,
#
# and the chip terms of the task price (pk) and the owners' rentals are over E_t (the rule
# for φ in chip units too). AI's other equipment is unchanged. Empty = none.
#
# Hardware financing (`hardware_finance`, :income or :saving). The stock's owners get the
# rentals and the region's income carries what they pay for hardware. :income (default)
# charges the year's purchases c_g I_g, so a shock that cuts chip buying raises income, and
# with it consumption, in the year it bites. :saving charges only the wear of last year's
# stock, c_g P_g (P_g = X_{t−1}, or X_{t−1}/E_{t−1}, in the units of I_g, so I_g = P_g on a
# flat stock), as GTAP charges income with capital's depreciation (δ pinv kb in fincome).
# The net purchases c_g (I_g − P_g) are then investment met from saving: the chips are still
# bought through the host, so the model's market clearing makes world saving exceed ordinary
# net investment by their value (at_hw_netinv, by region), which rorg crowds out. The core
# Walras check (walras_sup against walras_dem) then differs by Σ at_hw_netinv. The designer
# margin stays charged on the purchases (a payment between regions, not investment).
#
# AI's own sourcing (`hardware_home`, good => region => home share): by default AI's purchases of a hardware good join the host's own and are
# split home/import by the host's CES (pooled). For a listed good AI's part has its own
# home/import split, with base value shares θ_d = the region's share (θ_m = 1 − θ_d) and
# the host's elasticity σ = esubd:
#
#     x_d = A p̄ θ_d / p_d0 (p̂_d / P̂)^(−σ),   x_m likewise,   P̂ = (Σ θ_i p̂_i^(1−σ))^(1/(1−σ)),
#
# A = AI's composite purchase (base units), p̄ its base price (pfa0), p̂ = p / p0 at the
# calibrated base. The host's own purchases keep their CES; qfd and qfm are the sums, and
# qfa and pfa are the host's own quantity and price (not an average over both). AI itself pays its own price index p̄ P̂ (aip: the
# host's average would charge AI for memory it does not buy), in its rental price and its
# hardware income; the host's purchases are charged pfa net of AI's spend. Used for memory:
# AI's high-bandwidth memory comes from the regions that make it (θ_d = the region's share
# of world HBM output), not from the host's ordinary memory makers. Imports keep the
# region's import mix (sourcing by origin is region-wide in GTAP). A region not listed
# keeps the pooled split.

using ComputableGeneralEquilibriumHelpers: ces

struct AiTasks <: ModelModule
    sigma::Float64
    saving::Dict{String,Float64}
    electricity::String
    electricity_share::Float64
    adoption::Symbol
    theta::Float64
    lock_down::Float64
    lock_from::Int
    lock_smooth::Float64
    capital_price::Bool
    price_mode::Symbol
    markup_to::Dict{String,Float64}
    # AI import channel (header, "AI import channel"); off when import_to is empty.
    import_to::Vector{String}
    import_from::Vector{String}
    import_host::String
    sigma_h::Float64
    sigma_s::Float64
    hold::Dict{String,Tuple{Int,Int}}
    selection::Bool
    # AI hardware (header, "AI hardware"); off when hardware is empty.
    hardware::Vector{String}
    hardware_share::Vector{Float64}
    hardware_host::String
    hardware_life::Float64      # years; 0 = chips as a running cost
    hardware_inherit::Float64   # stock form: growth rate g0 of the stock into the AI start year (0 = starts from nothing)
    transfer::Bool              # adds at_xfer[reg], an income transfer another module may define (fixed at 0 otherwise)
    hardware_inherit_reg::Dict{String,Float64}   # region => its own g0 (others hardware_inherit)
    # designer margin (header, "Designer margin"): μ, the receivers (region => weight) and
    # the regions whose home-made chips pay no margin abroad
    margin::Float64
    margin_to::Dict{String,Float64}
    margin_keep::Vector{String}
    hardware_lives::Vector{Float64}   # stock form: a life per hardware good (empty = hardware_life for all; header, "Own lives")
    hardware_home::Dict{String,Dict{String,Float64}}   # good => region => AI's home share (header, "AI's own sourcing"; empty = pooled)
    hardware_eff::Dict{String,Tuple{Float64,Int,Int}}   # region => (E, start year, phase-in years): efficiency per chip (header, "Efficiency per chip"; empty = none)
    hardware_eff_goods::Vector{String}   # the hardware goods it applies to (the chips)
    # augmentation follows adoption (header of the docstring below): at_al solved, lever at_almax
    aug_follows_adoption::Bool
    # how the owners of the compute stock pay for new hardware (header, "Hardware financing"):
    # :income (default) charges region income with the purchases
    # hw_new; :saving charges it with the wear of last year's stock only, so the net
    # purchases (hw_new less wear) are investment paid for out of saving
    hardware_finance::Symbol
end

"""
    AiTasks(; sigma=1.0, saving=0.27, electricity="", electricity_share=0.0, adoption=:data, theta=nothing,
            lock_down=1.0, lock_from=0, lock_smooth=1e-3, capital_price=false,
            price_mode=:capital, markup_to=Dict{String,Float64}(), import_to=String[], import_from=String[],
            import_host="", sigma_h=2.0, sigma_s=5.0, hold=Dict{String,Tuple{Int,Int}}(), selection=false,
            ..., aug_follows_adoption=false)

`sigma`: elasticity of substitution between tasks (1.0, with
sensitivities 0.5 and 1.5; assumed). `saving`: AI's starting cost saving per
task, a number or a Dict by occupation (missing occupations take "*").
`electricity`: the dataset's electricity commodity code, or "" for AI tasks
that use capital only. `electricity_share`: electricity's share
of an AI task's cost, needed when `electricity` is given. `adoption`: `:data`
(the scenario sets Γ, at_gamma) or `:cost` (the scenario sets the ceiling
Γmax, at_gmax, and Γ = Γmax F(ρ)/F(ρc) is solved, ρc = 1 - saving, or the
selection ratio with `selection`; see the header)
or `:expand` (the scenario sets the technical ceiling Γtech, at_gmax, its
intensity ι, at_iota, and the reference cost ratio ρref, at_rref, and
Γ = Γtech / (1 + (1 - ι)/ι (ρ/ρref)^θ) is solved; see the header).
`selection`: with `:cost`, charge AI tasks the mean cost of the tasks AI
actually takes, not the median task's (header, "Task selection"; off by default).
`theta`: the shape θ of the cut-off, used with `:cost` (default 10) and
`:expand` (default 5). `:expand` needs `sigma = 1` (refused otherwise).
`lock_down`: firm lock-in (header), the yearly share λ of the gap to a lower
cost-best share that firms close (1 = off, the default; 0 = AI tasks never
given back); needs `:cost` or `:expand`. `lock_from`: first year lock-in
applies in a policy run (0 = every year). `lock_smooth`: s of the smooth max.
`capital_price`: adds the lever at_kmark, capital per AI task relative to the
base (header), held fixed like the other levers. `price_mode` (needs
`capital_price`): `:capital` (default) makes at_kmark more capital used up per
AI task; `:markup` makes it a wedge on the capital part of the AI task price
(the task buys kc capital, the buyer pays kc at_kmark), whose revenue
(at_kmark - 1) pfe(cap) kc qk / A_K is income: the user region's own (like a
tax) when `markup_to` is empty; else the regions in `markup_to` (region =>
share, shares summing to 1) keep the markup on their own purchases and receive
the markup paid by every other region by share (a region listed with share
0 keeps its own and receives nothing else), in the spirit of the
foreign-income receipts of Dynamic GTAP (Ianchovichina and McDougall, 2000)
and of quota rents paid to exporters (Walmsley and Hertel, 2001). The rent
pays for no inputs and backs no asset. World income gains the same revenue
either way; the trade balance adjusts.

`aug_follows_adoption` (off by default; needs `:cost` or `:expand`): augmentation (A_L,
the boost to the human tasks left) follows AI's cost-adjusted adoption in the
same year. `at_al` becomes solved and the fixed lever `at_almax` (the task
file's A_L) is added, with `at_al = 1 + (at_almax - 1) s`, where `s` is the
cell's adoption ratio: `F(ρ)/F(ρc)` with `:cost` (= Γ/Γmax), `1 / (ι + (1 - ι)
(ρ/ρref)^θ)` with `:expand` (= Γ/(ι Γtech)), or Γ/Γmax (Γ/(ι Γtech)) with
lock-in. When dearer AI makes firms give back AI tasks, the boost fades with
them. Off, at_al is a fixed lever.

The AI import channel (header): `import_to` (buyer regions), `import_from`
(supplier regions), `import_host` (the activity that makes AI in supplier
regions), `sigma_h` (home vs imported AI, default 2, assumed), `sigma_s`
(across suppliers, default 5, assumed), `hold` (region => (from, to), capacity
hold years; regions must be in `import_to`). Its levers are set like the
others in a scenario's apply_shock; call ai_import_anchor! on the calibration
state before ai_cost_anchor. Not with `capital_price`.
"""
function AiTasks(; sigma=1.0, saving=0.27, electricity="", electricity_share=0.0, adoption=:data, theta=nothing,
        lock_down=1.0, lock_from=0, lock_smooth=1e-3, capital_price=false, price_mode=:capital, markup_to=Dict{String,Float64}(),
        import_to=String[], import_from=String[], import_host="", sigma_h=2.0, sigma_s=5.0, hold=Dict{String,Tuple{Int,Int}}(), selection=false,
        hardware=String[], hardware_share=Float64[], hardware_host="", hardware_life=0.0, hardware_inherit=0.0, transfer=false,
        hardware_inherit_reg=Dict{String,Float64}(), margin=0.0, margin_to=Dict{String,Float64}(), margin_keep=String[], hardware_lives=Float64[], hardware_home=Dict{String,Dict{String,Float64}}(),
        hardware_eff=Dict{String,Tuple{Float64,Int,Int}}(), hardware_eff_goods=String[], aug_follows_adoption=false, hardware_finance=:income)
    sigma > 0 || error("sigma must be positive")
    sv = saving isa AbstractDict ? Dict{String,Float64}(string(k) => Float64(v) for (k, v) in saving) : Dict("*" => Float64(saving))
    haskey(sv, "*") || error("a saving Dict needs a \"*\" entry for the occupations it does not list")
    all(v -> 0 <= v < 1, values(sv)) || error("saving must be in [0, 1)")
    el = string(electricity)
    if isempty(el)
        electricity_share == 0 || error("electricity_share needs an electricity commodity")
    else
        0 < electricity_share < 1 || error("electricity_share must be in (0, 1) when electricity is given")
    end
    adoption in (:data, :cost, :expand) || error("adoption must be :data, :cost or :expand")
    adoption == :expand && sigma != 1 && error("adoption = :expand needs sigma = 1, not $sigma: with sigma > 1 cheaper AI already raises AI's cost share " *
        "at a fixed Γ, so the cost cut-off counts the same price fall twice. " *
        "Run sigma sensitivities with adoption = :data")
    theta === nothing && (theta = adoption == :expand ? 5.0 : 10.0)
    theta > 0 || error("theta must be positive")
    0 <= lock_down <= 1 || error("lock_down (the yearly share of the gap to a lower cost-best AI share that firms close) must be in [0, 1], not $lock_down")
    lock_down < 1 && adoption == :data && error("lock_down < 1 (firm lock-in) needs adoption = :cost or :expand: with :data the task share is set, not chosen")
    0 < lock_smooth <= 0.01 || error("lock_smooth must be in (0, 0.01], not $lock_smooth")
    price_mode in (:capital, :markup) || error("price_mode must be :capital or :markup, not $price_mode")
    selection && adoption != :cost && error("selection (the cost of the AI tasks firms pick, header) needs adoption = :cost, not $adoption")
    selection && abs(1 - sigma) >= theta && error("selection needs |1 - sigma| < theta (the CES mean of the selected tasks' costs exists), not sigma $sigma, theta $theta")
    selection && _at_rhoc_val(minimum(values(sv)), theta, true)   # refuses theta <= (1 - c)/c with a message
    aug_follows_adoption && !(adoption in (:cost, :expand)) && error("aug_follows_adoption needs adoption = :cost or :expand, not $adoption")
    price_mode == :markup && !capital_price && error("price_mode = :markup needs capital_price = true (the markup is the lever at_kmark)")
    mt = Dict{String,Float64}(string(k) => Float64(v) for (k, v) in markup_to)
    !isempty(mt) && price_mode != :markup && error("markup_to needs price_mode = :markup")
    all(v -> v >= 0 && isfinite(v), values(mt)) || error("markup_to shares must be non-negative")
    isempty(mt) || abs(sum(values(mt)) - 1) <= 1e-9 || error("markup_to shares must sum to 1, not $(sum(values(mt)))")
    ito, ifrom = unique(string.(collect(import_to))), unique(string.(collect(import_from)))
    hd = Dict{String,Tuple{Int,Int}}(string(k) => (Int(v[1]), Int(v[2])) for (k, v) in hold)
    if isempty(ito)
        isempty(ifrom) && isempty(import_host) && isempty(hd) || error("import_from, import_host and hold need import_to (the AI import channel's buyer regions)")
    else
        isempty(ifrom) && error("the AI import channel needs import_from (supplier regions)")
        isempty(import_host) && error("the AI import channel needs import_host (the activity that makes AI in supplier regions)")
        capital_price && error("the AI import channel cannot be combined with capital_price / price_mode (one markup instrument: the channel's at_hmark and at_imark)")
        (sigma_h > 0 && sigma_s > 0) || error("sigma_h and sigma_s must be positive")
        all(r -> r in ito, keys(hd)) || error("hold names region(s) not in import_to: $(join(setdiff(keys(hd), ito), ", "))")
        all(v -> v[1] <= v[2], values(hd)) || error("hold years must be (from, to) with from <= to")
    end
    hw, hs = string.(collect(hardware)), Float64.(collect(hardware_share))
    if isempty(hw)
        isempty(hs) && isempty(hardware_host) || error("hardware_share and hardware_host need hardware (the chip commodities AI tasks buy)")
    else
        (allunique(hw) && length(hs) == length(hw)) || error("hardware: distinct commodities, one hardware_share each")
        all(x -> 0 < x < 1, hs) || error("hardware_share must be in (0, 1)")
        electricity_share + sum(hs) < 1 || error("electricity_share plus hardware shares must be below 1 (the rest is capital)")
        isempty(hardware_host) && error("hardware needs hardware_host (the activity that buys AI's chips in each region)")
        string(electricity) in hw && error("electricity cannot also be hardware")
        # with the AI import channel (e.g. China renting compute abroad, BIS rule
        # RIN 0694-AK50): a buyer's chips serve its home tasks only (hq: qh, as its capital and power);
        # an imported task's price is the supplier's cost index c_j (capital and power at the supplier's
        # host), anchored so that pI = pH with the chips in pH (_at_home_raw). The supplier's chips for
        # exported tasks are not bought as chips: they are inside the capital ikc (an approximation).
        # the price lever (at_kmark) moves the capital part only
        (capital_price || !isempty(mt)) && error("hardware with capital_price or a markup is not supported: the lever would move only AI's capital part")
    end
    hardware_life >= 0 || error("hardware_life must be 0 (chips as a running cost) or a positive number of years")
    hardware_life > 0 && isempty(hw) && error("hardware_life needs hardware")
    hardware_life > 0 && hardware_life < 1 && error("hardware_life below one year is not supported (annual steps)")
    hardware_inherit >= 0 || error("hardware_inherit must be 0 or a positive growth rate")
    hardware_inherit > 0 && hardware_life == 0 && error("hardware_inherit needs hardware_life > 0")
    hl = Float64.(collect(hardware_lives))
    if !isempty(hl)
        hardware_life > 0 || error("hardware_lives needs hardware_life > 0 (the stock form)")
        length(hl) == length(hw) || error("hardware_lives: one life per hardware good ($(length(hw))), not $(length(hl))")
        all(x -> x >= 1, hl) || error("hardware_lives below one year are not supported (annual steps)")
        hl[1] == hardware_life || error("hardware_lives: the first good's life is hardware_life (the stock's own wear, which sets the rental rule)")
    end
    hh = Dict{String,Dict{String,Float64}}(string(g) => Dict{String,Float64}(string(r) => Float64(s) for (r, s) in d) for (g, d) in hardware_home)
    for (g, d) in hh
        g in hw || error("hardware_home: $g is not a hardware good ($(join(hw, ", ")))")
        all(s -> 0 <= s <= 1, values(d)) || error("hardware_home: shares of $g must lie in [0, 1]")
    end
    hir = Dict{String,Float64}(string(k) => Float64(v) for (k, v) in hardware_inherit_reg)
    isempty(hir) || (hardware_inherit > 0 && all(>(0), values(hir))) || error("hardware_inherit_reg needs hardware_inherit > 0 and positive rates")
    mto = Dict{String,Float64}(string(k) => Float64(v) for (k, v) in margin_to)
    margin >= 0 || error("margin must be non-negative")
    if margin > 0
        hardware_life > 0 || error("margin (designer margin on AI's chip purchases) needs hardware_life > 0")
        (!isempty(mto) && all(>=(0), values(mto)) && abs(sum(values(mto)) - 1) <= 1e-9) || error("margin_to: receivers' weights must sum to 1")
    else
        isempty(mto) || error("margin_to needs margin > 0")
    end
    he = Dict{String,Tuple{Float64,Int,Int}}(string(k) => (Float64(v[1]), Int(v[2]), Int(v[3])) for (k, v) in hardware_eff)
    heg = string.(collect(hardware_eff_goods))
    if !isempty(he)
        hardware_life > 0 || error("hardware_eff (efficiency per chip) needs hardware_life > 0 (the stock form)")
        all(v -> v[1] > 0 && v[3] >= 1, values(he)) || error("hardware_eff: E must be positive and the phase-in at least one year")
        (!isempty(heg) && all(in(hw), heg)) || error("hardware_eff_goods: name the hardware goods (chips) it applies to")
        all(g -> (isempty(hl) ? hardware_life : hl[findfirst(==(g), hw)]) == hardware_life, heg) || error("hardware_eff_goods: only goods on the stock's own wear (the chips)")
        # the rule for φ is then in chip units: every good on the chips' own wear must be in it
        all(g -> g in heg, [g for (i, g) in enumerate(hw) if (isempty(hl) ? hardware_life : hl[i]) == hardware_life]) || error("hardware_eff_goods: every hardware good on the stock's own wear (hardware_life) must be listed")
    else
        isempty(heg) || error("hardware_eff_goods needs hardware_eff")
    end
    hardware_finance in (:income, :saving) || error("hardware_finance must be :income or :saving, not $hardware_finance")
    hardware_finance == :saving && hardware_life == 0 && error("hardware_finance = :saving needs hardware_life > 0 (the stock form: with chips as a running cost there is no investment)")
    AiTasks(Float64(sigma), sv, el, Float64(electricity_share), adoption, Float64(theta), Float64(lock_down), Int(lock_from), Float64(lock_smooth), Bool(capital_price),
            price_mode, mt, ito, ifrom, string(import_host), Float64(sigma_h), Float64(sigma_s), hd, Bool(selection), hw, hs, string(hardware_host), Float64(hardware_life), Float64(hardware_inherit), Bool(transfer), hir, Float64(margin), mto, string.(collect(margin_keep)), hl, hh, he, heg, Bool(aug_follows_adoption), Symbol(hardware_finance))
end
# efficiency per chip (header): E_t of region r in year y, a straight line from 1 to E over
# the phase-in years from the start year; 1 elsewhere and in a static run (year 0)
function _at_eff(at::AiTasks, r, y)
    haskey(at.hardware_eff, r) || return 1.0
    E, y0, ph = at.hardware_eff[r]
    (y == 0 || y < y0) && return 1.0
    return 1 + (E - 1) * min(1.0, (y - y0 + 1) / ph)
end

_at_channel(at::AiTasks) = !isempty(at.import_to)
# the chips among AI's hardware: with own lives, the goods on the stock's own wear
# (hardware_life); AI's other equipment has lives of its own (header, "Own lives")
_at_chips(at::AiTasks) = isempty(at.hardware_lives) ? at.hardware : [g for (g, l) in zip(at.hardware, at.hardware_lives) if l == at.hardware_life]
# Channel variables: name => index kind (:cell = labour x acts x reg, :reg = buyer
# regions, :rs = buyer x supplier, :sup = supplier). Fixed levers, then solved.
const _AT_CH_FIXED = ("at_ikap" => :cell, "at_ishare" => :reg, "at_ion" => :reg, "at_hfill" => :reg, "at_ifill" => :reg, "at_hprem" => :reg, "at_hmark" => :reg, "at_hrent" => :reg,
                      "at_sshare" => :rs, "at_imark" => :rs, "at_iwedge" => :rs, "at_iblock" => :rs,
                      "at_ieff" => :sup, "at_ikc" => :sup, "at_iec" => :sup)
const _AT_CH_INCOME = ("home_markup", "hold_rent", "import_wedge", "markup_received")
const _AT_CH_FREE = ("at_qh" => :cell, "at_qi" => :cell, "at_pim" => :reg, "at_qim" => :reg, "at_hcap" => :reg, "at_qij" => :rs)

structural(::AiTasks) = true
replaces(at::AiTasks) = isempty(at.electricity) && isempty(at.hardware) ? (:e_peb, :e_pfe, :e_pe1, :e_pfactor, :e_rorg, :e_y) :
                        (:e_peb, :e_pfe, :e_pe1, :e_pfactor, :e_rorg, :e_y, :e_qfdqfm, :e_pfa)

const _AT_REF = "ai_tasks_reference"
# compute as a stock: the smoothing of its fully-used-or-growing rule, and a floor
# (in X's units, USD m at base cost) that keeps the rule defined where AI is not used
const _AT_HW_MU = 1e-4
_AT_HBM_LOG() = get(ENV, "AI_HBM_LOG", "0") == "1"   # hbm sourcing rows in logs (AI_HBM_LOG=1, off by default)
const _AT_HW_EPS = 1e-3
const _AT_HW_FLOOR = 1e-6   # own lives: smoothing of the zero floor on a long-lived good's purchases, relative to the stock
const _AT_LEVERS = ("at_gamma", "at_ak", "at_al")
const _AT_FREE = ("at_ql", "at_qk", "at_pk")
# Fixed (set by the scenario) and solved variables in each adoption mode.
# Firm lock-in adds two fixed variables, set by the module before each solve:
# at_gprev (G, last year's solved share) and at_lockw (the weight 1 - λ, or 0).
_at_locked(at::AiTasks) = at.lock_down < 1
const _AT_LOCK = ("at_gprev", "at_lockw")
_at_lock(at::AiTasks) = ((_at_locked(at) ? _AT_LOCK : ())..., (at.capital_price ? ("at_kmark",) : ())...)
# aug_follows_adoption makes at_al solved and adds the fixed lever at_almax.
_at_al_lever(at::AiTasks) = at.aug_follows_adoption ? "at_almax" : "at_al"
_at_aug(at::AiTasks) = at.aug_follows_adoption ? ("at_almax",) : ()
_at_levers(at::AiTasks) = at.adoption == :cost ? ("at_gmax", "at_ak", _at_al_lever(at), _at_lock(at)...) :
                          at.adoption == :expand ? ("at_gmax", "at_ak", _at_al_lever(at), "at_iota", "at_rref", _at_lock(at)...) : (_AT_LEVERS..., _at_lock(at)...)
_at_free(at::AiTasks) = at.adoption == :data ? _AT_FREE : at.aug_follows_adoption ? ("at_gamma", "at_al", _AT_FREE...) : ("at_gamma", _AT_FREE...)
_at_all(at::AiTasks) = at.adoption == :cost ? (_AT_LEVERS..., _AT_FREE..., "at_gmax", _at_aug(at)..., _at_lock(at)...) :
                       at.adoption == :expand ? (_AT_LEVERS..., _AT_FREE..., "at_gmax", _at_aug(at)..., "at_iota", "at_rref", _at_lock(at)...) : (_AT_LEVERS..., _AT_FREE..., _at_lock(at)...)

_at_num(x) = (x isa Number && isfinite(Float64(x))) ? Float64(x) : NaN
_at_saving(at::AiTasks, o) = get(at.saving, o, at.saving["*"])
# ρc, AI's cost ratio at the calibration point: 1 - c, or with selection the
# ratio at which the tasks AI takes save c on average, ρc S(F(ρc)) = 1 - c.
_at_rhoc(at::AiTasks, o) = _at_rhoc_val(_at_saving(at, o), at.theta, at.selection)
# 1 / F(ρc) for cost-driven adoption: Γ = Γmax F(ρ) / F(ρc).
_at_norm(at::AiTasks, o) = 1 + _at_rhoc(at, o)^at.theta

# Task selection (selection = true, header). Task cost ratios R = ρ X, X
# log-logistic with median 1 and shape θ; AI takes the cheapest share q of the
# exposed tasks (q = F(ρ) without lock-in). For a power p, the p-mean of X over
# those tasks, relative to ρ, is
#   S_p(q) = (E[X^p | X below its q quantile])^(1/p),   E[X^p | ...] = B(q; 1 + p/θ, 1 - p/θ) / q,
# B the incomplete beta function (needs |p| < θ), and the geometric mean at p = 0:
#   S_0(q) = exp((q ln q + (1 - q) ln(1 - q)) / (θ q)).
# The task CES aggregates the AI tasks' costs with p = 1 - σ: S_0 at σ = 1. The mean cost saving
# (calibration and reports) is the arithmetic mean, p = 1.
# Series: B(x; a, b) = x^a Σ_k (1-b)_k/k! x^k/(a+k); above x = 1/2 through
# B(a, b) - B(1 - x; b, a), B(a, b) = Γ(1 + p/θ) Γ(1 - p/θ) = (πp/θ) / sin(πp/θ).
function _at_ibeta(x, a, b)
    s, c, xk = 0.0, 1.0, 1.0
    for k in 0:400
        k > 0 && (c *= (k - b) / k; xk *= x)
        t = c * xk / (a + k)
        s += t
        abs(t) < 1e-17 * abs(s) && k > 2 && break
    end
    return x^a * s
end
const _AT_QMIN = 1e-200
const _AT_QMAX = 1 - 1e-15
# M(q) = E[X^p | cheapest q], p != 0, and its first two derivatives in q:
# M' = (g - M)/q, M'' = (g' - 2M')/q, g = (q/(1-q))^(p/θ) (the marginal task's X^p),
# g' = g p / (θ q (1 - q)).
function _at_pm(q, θ, p)
    a, b = 1 + p / θ, 1 - p / θ
    B = q <= 0.5 ? _at_ibeta(q, a, b) : (π * p / θ) / sin(π * p / θ) - _at_ibeta(1 - q, b, a)
    M = B / q
    g = (q / (1 - q))^(p / θ)
    M1 = (g - M) / q
    M2 = (g * p / (θ * q * (1 - q)) - 2 * M1) / q
    return M, M1, M2
end
# S_p(q) with dS/dq and d2S/dq2 (0 outside the clamp, where S is flat).
function _at_sel3(q, θ, p)
    inside = _AT_QMIN < q < _AT_QMAX
    q = clamp(q, _AT_QMIN, _AT_QMAX)
    if p == 0
        L = (q * log(q) + (1 - q) * log1p(-q)) / (θ * q)
        f = -log1p(-q)
        L1 = f / (θ * q^2)
        L2 = (q / (1 - q) - 2 * f) / (θ * q^3)
        S = exp(L)
        return inside ? (S, S * L1, S * (L1^2 + L2)) : (S, 0.0, 0.0)
    end
    M, M1, M2 = _at_pm(q, θ, p)
    S = M^(1 / p)
    S1 = M^(1 / p - 1) * M1 / p
    S2 = ((1 / p - 1) * M^(1 / p - 2) * M1^2 + M^(1 / p - 1) * M2) / p
    return inside ? (S, S1, S2) : (S, 0.0, 0.0)
end
# The arithmetic mean (p = 1): calibration and the reported saving.
_at_sel(q, θ) = _at_sel3(q, θ, 1.0)[1]
_at_sel_d1(q, θ) = _at_sel3(q, θ, 1.0)[2]
_at_sel_d2(q, θ) = _at_sel3(q, θ, 1.0)[3]
# ρc with selection: ρ S_1(F(ρ)) = E[R | R < 1] rises in ρ towards θ/(θ + 1)
# (the mean of X below 1/ρ as ρ grows), so a ratio exists only for 1 - c < θ/(θ + 1),
# i.e. θ > (1 - c)/c (2.70 at c = 0.27). Bisect.
function _at_rhoc_val(c, θ, sel)
    sel || return 1 - c
    1 - c < θ / (θ + 1) || error("selection: with theta $θ the tasks AI takes save at least $(round(1 / (θ + 1), digits=4)) on average, " *
        "so a saving of $c cannot be calibrated; theta must exceed (1 - c)/c = $(round((1 - c) / c, digits=4))")
    f(ρ) = ρ * _at_sel(1 / (1 + ρ^θ), θ) - (1 - c)
    lo, hi = 1e-6, 1.0
    while f(hi) < 0
        hi *= 2
        hi > 1e6 && error("selection: no calibration ratio for saving $c")
    end
    for _ in 1:200
        mid = (lo + hi) / 2
        f(mid) < 0 ? (lo = mid) : (hi = mid)
        hi - lo < 1e-15 * hi && break
    end
    return (lo + hi) / 2
end
# The share of exposed tasks AI does in state d, cell (o, a, r): Γ / (Γmax / F(ρc)),
# or F(ρ) where Γmax = 0.
function _at_selq(at::AiTasks, d, o, a, r)
    gmax, Γ = _at_num(d["at_gmax"][o, a, r]), _at_num(d["at_gamma"][o, a, r])
    ρ = _at_num(d["at_pk"][o, a, r]) * _at_num(d["at_al"][o, a, r]) / (_at_num(d["peb"][o, a, r]) * _at_num(d["tfe"][o, a, r]))
    return gmax > 0 ? Γ / (gmax * _at_norm(at, o)) : 1 / (1 + ρ^at.theta)
end
# Selected-cost factor in state d: p = 1 - σ (the CES's mean, default) or p = 1
# (arithmetic: the mean saving). 1 without selection.
_at_selfac(at::AiTasks, d, o, a, r; p=1 - at.sigma) = at.selection ? _at_sel3(_at_selq(at, d, o, a, r), at.theta, p)[1] : 1.0

function _at_delete!(m, c)
    if c isa ConstraintRef
        is_valid(m, c) && delete(m, c)
    else
        for x in (c isa AbstractDict ? values(c) : c)
            _at_delete!(m, x)
        end
    end
end

# The occupation-activity-region cells that get a task nest: the activity
# buys the occupation and capital.
function _at_cells(mc)
    m = mc.model
    cap = only(string.(mc.sets["endwc"]))
    qfe = m[:qfe]
    [(o, a, r) for o in labour_endowments(mc), a in string.(collect(mc.sets["acts"])), r in string.(collect(mc.sets["reg"]))
     if is_valid(m, qfe[o, a, r]) && is_valid(m, qfe[cap, a, r])] |> vec
end

function extend_model!(at::AiTasks, mc)
    m = mc.model
    haskey(object_dictionary(m), :at_gamma) && error("the model already has AI-task equations")
    cap = only(string.(mc.sets["endwc"]))
    labour = labour_endowments(mc)
    acts = string.(collect(mc.sets["acts"]))
    regs = string.(collect(mc.sets["reg"]))
    # Checked before anything is added, so a refused build leaves the model as it was.
    bad = setdiff(keys(at.markup_to), regs)
    isempty(bad) || error("markup_to names region(s) not in the model: $(join(sort(collect(bad)), ", "))")
    channel = _at_channel(at)
    if channel
        bad = setdiff(vcat(at.import_to, at.import_from), regs)
        isempty(bad) || error("the AI import channel names region(s) not in the model: $(join(sort(bad), ", "))")
        at.import_host in acts || error("import_host $(at.import_host) is not an activity in the model: $(join(acts, ", "))")
        # Supplier cells need capital (and power, if AI uses it) in the host activity.
        for j in at.import_from
            is_valid(m, m[:qfe][cap, at.import_host, j]) || error("supplier $j has no capital in import_host $(at.import_host)")
            isempty(at.electricity) || is_valid(m, m[:qfa][at.electricity, at.import_host, j]) ||
                error("supplier $j's import_host $(at.import_host) buys no $(at.electricity)")
        end
    end
    comm = string.(collect(mc.sets["comm"]))
    endw = string.(collect(mc.sets["endw"]))
    ely = at.electricity
    isempty(ely) || ely in comm || error("electricity commodity $ely is not in the model's commodities: $(join(comm, ", "))")
    cells = _at_cells(mc)
    isempty(cells) && error("no activity buys both labour and capital")

    # Base prices the AI-task coefficients are set from: the solution in
    # mc.data when the module is first attached (attach it to the calibrated base).
    ref = get!(mc.parameters, _AT_REF) do
        d = mc.data
        out = Dict{String,Any}("pfe" => Dict((e, a, r) => _at_num(d["pfe"][e, a, r]) for (o, a, r) in cells for e in (o, cap)))
        out
    end
    # The electricity price is added on the first attach that uses it (still
    # at the base, as run_static! and run_baseline! attach there).
    pkey = "pfa:" * ely
    isempty(ely) || haskey(ref, pkey) || (ref[pkey] = Dict((a, r) => _at_num(mc.data["pfa"][ely, a, r])
        for (_, a, r) in cells if is_valid(m, m[:qfa][ely, a, r])))
    pref = isempty(ely) ? Dict{Tuple{String,String},Float64}() : ref[pkey]
    # AI hardware (header): the host activity's base price of each chip good, by
    # region, where the host buys it.
    hwhost = at.hardware_host
    if !isempty(at.hardware)
        hwhost in acts || error("hardware_host $hwhost is not an activity in the model: $(join(acts, ", "))")
        for g in at.hardware
            g in comm || error("hardware commodity $g is not in the model's commodities")
            hk = "pfa:" * hwhost * ":" * g
            haskey(ref, hk) || (ref[hk] = Dict(r => _at_num(mc.data["pfa"][g, hwhost, r]) for r in regs if is_valid(m, m[:qfa][g, hwhost, r])))
        end
    end
    hwp(g) = ref["pfa:" * hwhost * ":" * g]
    # Capital, electricity and hardware per AI task (at A_K = 1), from the base prices.
    # Where the host buys no such chip in a region, that share stays with capital (logged).
    kc, ec = Dict{Tuple{String,String,String},Float64}(), Dict{Tuple{String,String,String},Float64}()
    hc = Dict{Tuple{String,String,String,String},Float64}()   # (chip, o, a, r)
    hw_missing = Set{Tuple{String,String}}()
    hx = Dict{Tuple{String,String,String},Float64}()          # a task's base cost p0 (compute as a stock)
    for (o, a, r) in cells
        p0 = _at_rhoc(at, o) * ref["pfe"][(o, a, r)]
        hx[(o, a, r)] = p0
        has_el = haskey(pref, (a, r))
        se = has_el ? at.electricity_share : 0.0
        sh = 0.0
        for (g, s) in zip(at.hardware, at.hardware_share)
            if haskey(hwp(g), r)
                hc[(g, o, a, r)] = s * p0 / hwp(g)[r]; sh += s
            else
                push!(hw_missing, (g, r))
            end
        end
        kc[(o, a, r)] = (1 - se - sh) * p0 / ref["pfe"][(cap, a, r)]
        ec[(o, a, r)] = has_el ? se * p0 / pref[(a, r)] : 0.0
    end
    isempty(hw_missing) || @warn "AiTasks: $hwhost buys no $(join(sort(unique(first.(hw_missing))), "/")) in $(join(sort(unique(last.(hw_missing))), ", ")); there AI's hardware share stays with capital"
    # compute as a stock: the regions whose AI buys chips, and c_g by (chip, region)
    stock = at.hardware_life > 0
    hwregs = stock ? [r for r in regs if any(haskey(hwp(g), r) for g in at.hardware) && any(c -> c[3] == r, cells)] : String[]
    hcg = Dict((g, r) => s / hwp(g)[r] for (g, s) in zip(at.hardware, at.hardware_share) for r in hwregs if haskey(hwp(g), r))
    mc.parameters["ai_tasks_coefficients"] = (kc=kc, ec=ec, hc=hc, hx=hx, hwregs=hwregs)
    if channel
        # Default reference levers of the import channel (ai_import_anchor! replaces
        # them with the anchor-year baseline's): an imported task costs what a home
        # task costs at base prices, p0 at A_K = 1, times the import price index;
        # a supplier's cost index is 1 at its host's base capital and power prices.
        hkey = "import_host:" * at.import_host
        href = get!(ref, hkey, Dict{String,Tuple{Float64,Float64}}())
        for j in at.import_from
            haskey(href, j) || (href[j] = (_at_num(mc.data["pfe"][cap, at.import_host, j]),
                                           isempty(ely) ? NaN : _at_num(mc.data["pfa"][ely, at.import_host, j])))
        end
        se = isempty(ely) ? 0.0 : at.electricity_share
        ikap = Dict(c => _at_rhoc(at, c[1]) * ref["pfe"][c] for c in cells if c[3] in at.import_to)
        ikc = Dict(j => (1 - se) / href[j][1] for j in at.import_from)
        iec = Dict(j => se == 0 ? 0.0 : se / href[j][2] for j in at.import_from)
        mc.parameters["ai_import_coefficients"] = (ikap=ikap, ikc=ikc, iec=iec)
    end
    if !isempty(ely)
        n_skip = count(c -> ec[c] == 0, cells)
        n_skip > 0 && @warn "AiTasks: $n_skip occupation-activity cells buy no $ely, so their AI tasks use capital only"
    end

    @variables(m, begin
        at_gamma[labour, acts, regs]
        at_ak[labour, acts, regs]
        at_al[labour, acts, regs]
        at_ql[labour, acts, regs]
        at_qk[labour, acts, regs]
        at_pk[labour, acts, regs]
    end)
    cost_mode = at.adoption == :cost
    expand_mode = at.adoption == :expand
    (cost_mode || expand_mode) && @variable(m, at_gmax[labour, acts, regs])
    expand_mode && @variables(m, begin
        at_iota[labour, acts, regs]
        at_rref[labour, acts, regs]
    end)
    locked = _at_locked(at)
    locked && @variables(m, begin
        at_gprev[labour, acts, regs]
        at_lockw[labour, acts, regs]
    end)
    kmark = at.capital_price
    kmark && @variable(m, at_kmark[labour, acts, regs])
    aug_endog = at.aug_follows_adoption
    aug_endog && @variable(m, at_almax[labour, acts, regs])
    stock && @variables(m, begin
        at_hwphi[hwregs]      # rental of installed chips relative to the price of new ones
        at_hwprev[hwregs]     # X of the year before (data, before_solve!)
        at_hwinit[hwregs]     # the AI start year: last year's stock as a share of this year's, 1/(1 + g0); else 0
    end)
    effregs = stock ? [r for r in hwregs if haskey(at.hardware_eff, r)] : String[]
    isempty(effregs) || @variables(m, begin
        at_hweff[effregs]     # efficiency per chip E_t (data, before_solve!)
        at_hweffp[effregs]    # E of the year before
    end)
    iseff(g, r) = g in at.hardware_eff_goods && r in effregs
    at.transfer && @variable(m, at_xfer[regs])   # income transfer received (net), defined by another module; 0 when fixed
    have = Set(cells)
    for o in labour, a in acts, r in regs
        (o, a, r) in have && continue
        for v in (at_gamma, at_ak, at_al, at_ql, at_qk, at_pk)
            delete(m, v[o, a, r])
        end
        (cost_mode || expand_mode) && delete(m, m[:at_gmax][o, a, r])
        expand_mode && (delete(m, m[:at_iota][o, a, r]); delete(m, m[:at_rref][o, a, r]))
        locked && (delete(m, m[:at_gprev][o, a, r]); delete(m, m[:at_lockw][o, a, r]))
        kmark && delete(m, m[:at_kmark][o, a, r])
        aug_endog && delete(m, m[:at_almax][o, a, r])
    end
    # AI import channel (header): buyer cells in import_to get a home/import
    # split of their AI tasks; the import side is one bundle per buyer region.
    ito, ifrom, host = at.import_to, at.import_from, at.import_host
    chcell = channel ? Set(c for c in cells if c[3] in ito) : Set{Tuple{String,String,String}}()
    if channel
        @variables(m, begin
            at_ikap[labour, acts, regs]
            at_qh[labour, acts, regs]
            at_qi[labour, acts, regs]
            at_ishare[ito]
            at_ion[ito]
            at_hfill[ito]
            at_ifill[ito]
            at_hprem[ito]
            at_hmark[ito]
            at_hrent[ito]
            at_pim[ito]
            at_qim[ito]
            at_hcap[ito]
            at_sshare[ito, ifrom]
            at_imark[ito, ifrom]
            at_iwedge[ito, ifrom]
            at_iblock[ito, ifrom]
            at_qij[ito, ifrom]
            at_ieff[ifrom]
            at_ikc[ifrom]
            at_iec[ifrom]
        end)
        # one delete call for all cells outside the channel (one delete per variable scans
        # every constraint, which is quadratic in the model size)
        delete(m, VariableRef[m[k][o, a, r] for o in labour, a in acts, r in regs if !((o, a, r) in chcell) for k in (:at_ikap, :at_qh, :at_qi)])
    end

    v(k) = m[Symbol(k)]
    qfe, pfe, qes, peb, tfe, qe = v(:qfe), v(:pfe), v(:qes), v(:peb), v(:tfe), v(:qe)
    pfa, qfa = v(:pfa), v(:qfa)
    # AI's price of a hardware good (header, "AI's own sourcing"): the host's pfa, or, where AI
    # has its own home/import split, its own CES price index p̄ P̂
    _hh(g, r) = haskey(at.hardware_home, g) && haskey(at.hardware_home[g], r)
    ai_P = Dict{Tuple{String,String},Any}()
    function ai_hat(g, r)
        # every name here is `local`: a closure that assigns a name the enclosing function also
        # assigns (σ, the AI task elasticity, below) would otherwise rebind the function's own
        # variable, and the AI task rows built after the first call would use the good's esubd
        local θd, θm, σe, hk0, pd0, pm0, pfd_, pfm_, ph_d, ph_m, P
        haskey(ai_P, (g, r)) && return ai_P[(g, r)]
        θd = at.hardware_home[g][r]; θm = 1 - θd; σe = mc.parameters["esubd"][g, r]
        abs(σe - 1) > 1e-6 || error("AiTasks hardware_home: esubd of $g in $r is 1 (the Cobb-Douglas form is not supported)")
        hk0 = "p0:" * hwhost * ":" * g
        haskey(ref, hk0) || (ref[hk0] = Dict(s => (_at_num(mc.data["pfd"][g, hwhost, s]), _at_num(mc.data["pfm"][g, hwhost, s])) for s in regs if is_valid(m, m[:qfa][g, hwhost, s])))
        pd0, pm0 = ref[hk0][r]
        (isfinite(pd0) && isfinite(pm0) && pd0 > 0 && pm0 > 0) || error("AiTasks hardware_home: no base prices of $g in $hwhost, $r")
        pfd_, pfm_ = v(:pfd), v(:pfm)
        ph_d = @expression(m, pfd_[g, hwhost, r] / pd0); ph_m = @expression(m, pfm_[g, hwhost, r] / pm0)
        P = @expression(m, (θd * ph_d^(1 - σe) + θm * ph_m^(1 - σe))^(1 / (1 - σe)))
        ai_P[(g, r)] = (; θd, θm, σ=σe, pd0, pm0, ph_d, ph_m, P)
    end
    aip(g, r) = _hh(g, r) ? @expression(m, hwp(g)[r] * ai_hat(g, r).P) : pfa[g, hwhost, r]
    ok(x) = is_valid(m, x)
    σ = at.sigma
    by_ar = Dict{Tuple{String,String},Vector{String}}()
    for (o, a, r) in cells
        push!(get!(by_ar, (a, r), String[]), o)
    end
    # AI capital and electricity bought by activity a in region r.
    # Capital per AI task relative to the base (capital_price); with a markup the
    # task uses base capital and at_kmark is a price wedge only.
    kfac(o, a, r) = kmark && at.price_mode == :capital ? m[:at_kmark][o, a, r] : 1.0
    # With the import channel, a buyer cell's own capital and power serve its home
    # tasks only: π kc qh / A_K (qh home tasks, π the home premium, a real cost).
    hq(o, a, r) = (o, a, r) in chcell ? m[:at_hprem][r] * m[:at_qh][o, a, r] : at_qk[o, a, r]
    ai_capital(a, r) = sum(kc[(o, a, r)] * kfac(o, a, r) * hq(o, a, r) / at_ak[o, a, r] for o in by_ar[(a, r)])
    ai_power(a, r) = sum(ec[(o, a, r)] * hq(o, a, r) / at_ak[o, a, r] for o in by_ar[(a, r)])
    # Import channel, supplier side (header): j's cost index per imported task
    # c_j = (ikc pfe(cap,h,j) + iec pfa(ely,h,j)) / E_j, the price buyer r pays
    # P_rj = c_j (μ_rj + τ_rj + t_j), j's exports X_j and the capital and power they use.
    cj, Prj, expcap, exppow = Dict{String,Any}(), Dict{Tuple{String,String},Any}(), Dict{String,Any}(), Dict{String,Any}()
    if channel
        for j in ifrom
            ik, ie, E = m[:at_ikc][j], m[:at_iec][j], m[:at_ieff][j]
            cj[j] = isempty(ely) ? @expression(m, ik * pfe[cap, host, j] / E) : @expression(m, (ik * pfe[cap, host, j] + ie * pfa[ely, host, j]) / E)
            X = @expression(m, sum(m[:at_qij][r, j] for r in ito))
            expcap[j] = @expression(m, ik * X / E)
            exppow[j] = @expression(m, ie * X / E)
        end
        for r in ito, j in ifrom
            # A held supplier's rent is paid on its exports too.
            Prj[(r, j)] = j in ito ? @expression(m, cj[j] * (m[:at_imark][r, j] + m[:at_iwedge][r, j] + m[:at_hrent][j])) :
                                     @expression(m, cj[j] * (m[:at_imark][r, j] + m[:at_iwedge][r, j]))
        end
    end

    # The core rows rewritten here.
    for k in (:e_peb, :e_pfe, :e_pe1, :e_pfactor, :e_rorg, :e_y)
        _at_delete!(m, m[k])
        unregister(m, k)
    end
    el_ar = isempty(ely) ? Tuple{String,String}[] : [(a, r) for (a, r) in keys(by_ar) if haskey(pref, (a, r))]
    # Host cells of AI exports buy their power through the same split.
    if channel && !isempty(ely)
        foreach(j -> (host, j) in el_ar || push!(el_ar, (host, j)), ifrom)
    end
    for (a, r) in el_ar
        _at_delete!(m, m[:e_qfdqfm][ely, a, r])
        _at_delete!(m, m[:e_pfa][ely, a, r])
    end

    cons = ConstraintRef[]
    adopt = ConstraintRef[]
    # The CES's mean of the selected tasks' costs: power p = 1 - σ (geometric at σ = 1).
    psel = 1 - at.sigma
    selop = at.selection ? add_nonlinear_operator(m, 1, q -> _at_sel3(q, at.theta, psel)[1], q -> _at_sel3(q, at.theta, psel)[2],
                                                  q -> _at_sel3(q, at.theta, psel)[3]; name=:at_selection) : nothing
    hraw = Dict{Tuple{String,String,String},Any}()   # home cost per task at A_K = 1, channel cells
    peb_cons, pfe_cons = ConstraintRef[], ConstraintRef[]
    labour_set, cap_set = Set(labour), Set([cap])
    for e in endw, a in acts, r in regs
        ok(qfe[e, a, r]) || continue
        if (e, a, r) in have
            # Purchase = supply: the occupation's market supplies human hours.
            push!(peb_cons, @constraint(m, log(qes[e, a, r]) == log(at_ql[e, a, r])))
            # The occupation's task bundle: unit cost, human hours, AI tasks, AI cost.
            Γ, AK, AL = at_gamma[e, a, r], at_ak[e, a, r], at_al[e, a, r]
            w = @expression(m, peb[e, a, r] * tfe[e, a, r])
            # Task selection (header): the AI tasks firms pick cost S pk each, S = S(q),
            # q = (Γ + δ F(ρ)) / (Γmax / F(ρc) + δ): exactly F(ρ) without lock-in, the
            # share kept with it, and F(ρ) where Γmax = 0 (δ keeps the ratio defined).
            # at_qk counts AI tasks in units of the median task (cost pk), S per task.
            if at.selection
                Fρ = @expression(m, 1 / (1 + exp(at.theta * (log(at_pk[e, a, r]) + log(AL) - log(w)))))
                qsel = @expression(m, (Γ + 1e-10 * Fρ) / (m[:at_gmax][e, a, r] * _at_norm(at, e) + 1e-10))
                Ssel = @expression(m, selop(qsel))
                pks = @expression(m, at_pk[e, a, r] * Ssel)
            else
                pks = at_pk[e, a, r]
            end
            if σ == 1
                push!(pfe_cons, @constraint(m, log(pfe[e, a, r]) == Γ * log(pks) + (1 - Γ) * (log(w) - log(AL))))
            else
                push!(pfe_cons, @constraint(m, (1 - σ) * log(pfe[e, a, r]) == log(Γ * pks^(1 - σ) + (1 - Γ) * (w / AL)^(1 - σ))))
            end
            push!(cons, @constraint(m, log(at_ql[e, a, r]) + log(AL) == log(qfe[e, a, r]) + log(1 - Γ) + σ * (log(pfe[e, a, r]) + log(AL) - log(w))))
            if at.selection
                push!(cons, @constraint(m, at_qk[e, a, r] == qfe[e, a, r] * Γ * (pfe[e, a, r] / pks)^σ * Ssel))
            else
                push!(cons, @constraint(m, at_qk[e, a, r] == qfe[e, a, r] * Γ * (pfe[e, a, r] / at_pk[e, a, r])^σ))
            end
            kce = kmark ? @expression(m, kc[(e, a, r)] * m[:at_kmark][e, a, r]) : kc[(e, a, r)]
            pk = isempty(ely) || !haskey(pref, (a, r)) ? @expression(m, pfe[cap, a, r] * kce) :
                 @expression(m, pfe[cap, a, r] * kce + pfa[ely, a, r] * ec[(e, a, r)])
            # AI hardware: the chips each task uses, at the host's price in the region
            for g in at.hardware
                haskey(hc, (g, e, a, r)) || continue
                pk = iseff(g, r) ? @expression(m, pk + m[:at_hwphi][r] * aip(g, r) * hc[(g, e, a, r)] / m[:at_hweff][r]) :
                     (stock && r in hwregs) ? @expression(m, pk + m[:at_hwphi][r] * aip(g, r) * hc[(g, e, a, r)]) :
                     @expression(m, pk + aip(g, r) * hc[(g, e, a, r)])
            end
            if (e, a, r) in chcell
                # Import channel: AI task price (at A_K = 1) is a CES of home and imported
                # tasks; home pH = π (μH + t) pk, import pI = ikap PI_r (header).
                hraw[(e, a, r)] = pk
                prem, mI, on = m[:at_hprem][r], m[:at_ishare][r], m[:at_ion][r]
                pHk = @expression(m, prem * (m[:at_hmark][r] + m[:at_hrent][r]) * pk)
                pIk = @expression(m, m[:at_ikap][e, a, r] * m[:at_pim][r])
                # Home weight: 1 - m, plus the share hfill of the import weight when
                # the nest is off (hfill 1: home AI replaces imports one for one).
                aH = @expression(m, (1 - mI) + mI * (1 - on) * m[:at_hfill][r])
                σh = at.sigma_h
                if σh == 1
                    push!(cons, @constraint(m, log(at_pk[e, a, r]) + log(AK) == aH * log(pHk) + mI * on * log(pIk)))
                else
                    push!(cons, @constraint(m, (1 - σh) * (log(at_pk[e, a, r]) + log(AK)) == log(aH * pHk^(1 - σh) + mI * on * pIk^(1 - σh))))
                end
                # Home and imported tasks (Shephard's lemma), in levels: 0 when AI is not used.
                pkk = @expression(m, at_pk[e, a, r] * AK)
                push!(cons, @constraint(m, m[:at_qh][e, a, r] == at_qk[e, a, r] * aH * (pkk / pHk)^σh))
                push!(cons, @constraint(m, m[:at_qi][e, a, r] == at_qk[e, a, r] * mI * on * (pkk / pIk)^σh))
            else
                push!(cons, @constraint(m, log(at_pk[e, a, r]) + log(AK) == log(pk)))
            end
            # Cost-driven adoption: AI's share follows its cost saving, up to the ceiling.
            # Γ (1 + ρ^θ) = Γmax (1 + ρc^θ), ρ = pk A_L / w.
            if cost_mode && !locked
                push!(adopt, @constraint(m, Γ * (1 + exp(at.theta * (log(at_pk[e, a, r]) + log(AL) - log(w)))) ==
                                            m[:at_gmax][e, a, r] * _at_norm(at, e)))
            end
            # Within a technical ceiling: Γ (ι + (1 - ι) (ρ/ρref)^θ) = ι Γtech.
            if expand_mode && !locked
                ι = m[:at_iota][e, a, r]
                push!(adopt, @constraint(m, Γ * (ι + (1 - ι) * exp(at.theta * (log(at_pk[e, a, r]) + log(AL) - log(w) - log(m[:at_rref][e, a, r])))) ==
                                            ι * m[:at_gmax][e, a, r]))
            end
            # Firm lock-in (header): the same rule written as Γ D = N with Γ* = N / D,
            # plus (1 - λ) max(G - Γ*, 0), smoothed: Γ D = N + W D (x + sqrt(x^2 + (s G)^2)) / 2,
            # x = G - N / D. With W = 0 this is the rule above exactly.
            if locked
                ι = expand_mode ? m[:at_iota][e, a, r] : nothing
                lρ = expand_mode ? @expression(m, log(at_pk[e, a, r]) + log(AL) - log(w) - log(m[:at_rref][e, a, r])) :
                                   @expression(m, log(at_pk[e, a, r]) + log(AL) - log(w))
                D = expand_mode ? @expression(m, ι + (1 - ι) * exp(at.theta * lρ)) : @expression(m, 1 + exp(at.theta * lρ))
                N = expand_mode ? @expression(m, ι * m[:at_gmax][e, a, r]) : @expression(m, m[:at_gmax][e, a, r] * _at_norm(at, e))
                G, W = m[:at_gprev][e, a, r], m[:at_lockw][e, a, r]
                x = @expression(m, G - N / D)
                push!(adopt, @constraint(m, Γ * D == N + W * D * (x + sqrt(x^2 + (at.lock_smooth * G)^2 + 1e-300)) / 2))
            end
            # Augmentation follows adoption (aug_follows_adoption): A_L = 1 + (A_L,max - 1) s,
            # s the cell's adoption ratio in this year, as the rules above (Γ/Γmax with :cost,
            # Γ/(ι Γtech) with :expand; with lock-in the share kept, δ keeps it defined where
            # the ceiling is 0).
            if aug_endog
                if cost_mode
                    s_cost = @expression(m, _at_norm(at, e) / (1 + exp(at.theta * (log(at_pk[e, a, r]) + log(AL) - log(w)))))
                    s_aug = locked ? @expression(m, (Γ + 1e-12 * s_cost) / (m[:at_gmax][e, a, r] + 1e-12)) : s_cost
                else
                    ι_a = m[:at_iota][e, a, r]
                    s_exp = @expression(m, 1 / (ι_a + (1 - ι_a) * exp(at.theta * (log(at_pk[e, a, r]) + log(AL) - log(w) - log(m[:at_rref][e, a, r])))))
                    s_aug = locked ? @expression(m, (Γ + 1e-12 * s_exp) / (ι_a * m[:at_gmax][e, a, r] + 1e-12)) : s_exp
                end
                push!(adopt, @constraint(m, AL == 1 + (m[:at_almax][e, a, r] - 1) * s_aug))
            end
        else
            # Capital also serves the activity's AI tasks; other rows as in the core.
            q = (e in cap_set && haskey(by_ar, (a, r))) ? @expression(m, qfe[e, a, r] + ai_capital(a, r)) : qfe[e, a, r]
            # A supplier's host activity also supplies the capital of its AI exports.
            e in cap_set && channel && a == host && r in ifrom && (q = @expression(m, q + expcap[r]))
            push!(peb_cons, @constraint(m, log(q) == log(qes[e, a, r])))
            push!(pfe_cons, @constraint(m, log(pfe[e, a, r]) == log(peb[e, a, r] * tfe[e, a, r])))
        end
    end
    m[:e_peb] = peb_cons
    m[:e_pfe] = pfe_cons
    m[:e_ai_tasks] = cons
    # Import channel, buyer regions: the import bundle Q_r (in units priced PI_r),
    # its price index over suppliers, purchases from each supplier, and the AI
    # capital located in r (its home tasks and its AI exports) that a hold caps.
    if channel
        ch = ConstraintRef[]
        σs = at.sigma_s
        for r in ito
            rc = [c for c in chcell if c[3] == r]
            Q = isempty(rc) ? 0.0 : @expression(m, sum(m[:at_ikap][c...] * m[:at_qi][c...] / at_ak[c...] for c in rc))
            push!(ch, @constraint(m, m[:at_qim][r] == Q))
            on = m[:at_ion][r]
            # Supplier weights; with ifill a blocked supplier's weight moves to the
            # others pro rata (ifill 1: the remaining suppliers replace it one for one).
            # (times ion, so the nest switched off never divides by 0)
            Dw = @expression(m, 1 - on * m[:at_ifill][r] * (1 - sum(m[:at_sshare][r, j] * m[:at_iblock][r, j] for j in ifrom)))
            w = j -> m[:at_sshare][r, j] * m[:at_iblock][r, j] / Dw
            if σs == 1
                push!(ch, @constraint(m, log(m[:at_pim][r]) == on * sum(w(j) * log(Prj[(r, j)]) for j in ifrom)))
            else
                # With the nest off (ion = 0) PI_r = 1, so nothing infinite is evaluated.
                push!(ch, @constraint(m, (1 - σs) * log(m[:at_pim][r]) == log(on * sum(w(j) * Prj[(r, j)]^(1 - σs) for j in ifrom) + (1 - on))))
            end
            for j in ifrom
                push!(ch, @constraint(m, m[:at_qij][r, j] == m[:at_qim][r] * on * w(j) * (m[:at_pim][r] / Prj[(r, j)])^σs))
            end
            # loop-local names: `hc` and `home` are also names of this
            # function (the hardware coefficients, the markup's home set); a loop assignment would
            # rebind them, and the hardware rows below would then fail on hc
            local homecap = [ai_capital(a, s) for (a, s) in keys(by_ar) if s == r]
            local hcap = @expression(m, (isempty(homecap) ? 0.0 : sum(homecap)) + (r in ifrom ? expcap[r] : 0.0))
            push!(ch, @constraint(m, m[:at_hcap][r] == hcap))
        end
        m[:e_ai_imports] = ch
    end
    (cost_mode || expand_mode) && (m[:e_ai_adoption] = adopt)

    # Electricity: the activity's domestic-import split covers AI's power too.
    el_cons = ConstraintRef[]
    if !isempty(el_ar)
        α, γ, pfd, pfm, qfd, qfm = v(:α_qfdqfm), v(:γ_qfdqfm), v(:pfd), v(:pfm), v(:qfd), v(:qfm)
        esubd = mc.parameters["esubd"]
        for (a, r) in el_ar
            total = haskey(by_ar, (a, r)) && haskey(pref, (a, r)) ? @expression(m, qfa[ely, a, r] + ai_power(a, r)) : qfa[ely, a, r]
            channel && a == host && r in ifrom && (total = @expression(m, total + exppow[r]))
            dm = ces(total, [pfd[ely, a, r], pfm[ely, a, r]], α[:, ely, a, r], esubd[ely, r], γ[ely, a, r])
            push!(el_cons, @constraint(m, log(qfd[ely, a, r]) == log(dm[1])))
            push!(el_cons, @constraint(m, log(qfm[ely, a, r]) == log(dm[2])))
            push!(el_cons, @constraint(m, log(pfa[ely, a, r] * total) == log(qfd[ely, a, r] * pfd[ely, a, r] + qfm[ely, a, r] * pfm[ely, a, r])))
        end
    end
    m[:e_ai_electricity] = el_cons

    # AI hardware: the host activity's domestic-import split of each chip good
    # covers the chips of every AI task in its region (header).
    hw_cons = ConstraintRef[]
    # compute as a stock (header): X, the chips bought per unit of c_g, and the rule
    # that the stock is fully used or still growing
    δh = stock ? 1 / at.hardware_life : 1.0
    hw_x(r) = sum(hx[(o, a, r)] * hq(o, a, r) / at_ak[o, a, r] for ((a, s), os) in by_ar if s == r for o in os)
    # with at_hwinit > 0 (the AI start year) the year before held that share of this year's stock
    hw_new(r) = @expression(m, (hw_x(r) - (1 - δh) * (m[:at_hwprev][r] + m[:at_hwinit][r] * hw_x(r))) / δh)
    # Own lives (header): good g's purchases at its own wear δ_g, floored smoothly at 0
    # (a long-lived good is not sold back when the stock shrinks faster than it wears out)
    δg = Dict(g => (stock && !isempty(at.hardware_lives)) ? 1 / l : δh for (g, l) in zip(at.hardware, isempty(at.hardware_lives) ? fill(at.hardware_life, length(at.hardware)) : at.hardware_lives))
    function hw_new_g(r, g)
        local δ, x, pv, y   # closure: never rebind the function's own names (see ai_hat)
        δ = δg[g]; δ == δh && return hw_new(r)
        x = hw_x(r); pv = @expression(m, m[:at_hwprev][r] + m[:at_hwinit][r] * x)
        y = @expression(m, (x - (1 - δ) * pv) / δ)
        return @expression(m, 0.5 * (y + sqrt(y^2 + (_AT_HW_FLOOR * (x + pv + _AT_HW_EPS))^2)))
    end
    # efficiency per chip (header): the chips' stock in chip units, X / E_t this year and
    # X_{t−1} / E_{t−1} last year, so a rise in E does not resize the chips already installed
    function hw_new_e(r, g)
        local δ, x, pv, y
        iseff(g, r) || return hw_new_g(r, g)
        δ = δg[g]
        x = @expression(m, hw_x(r) / m[:at_hweff][r])
        pv = @expression(m, m[:at_hwprev][r] / m[:at_hweffp][r] + m[:at_hwinit][r] * x)
        y = @expression(m, (x - (1 - δ) * pv) / δ)
        δ == δh && return y
        return @expression(m, 0.5 * (y + sqrt(y^2 + (_AT_HW_FLOOR * (x + pv + _AT_HW_EPS))^2)))
    end
    for r in hwregs
        x = r in effregs ? @expression(m, hw_x(r) / m[:at_hweff][r]) : hw_x(r)
        pv = r in effregs ? @expression(m, m[:at_hwprev][r] / m[:at_hweffp][r] + m[:at_hwinit][r] * x) : @expression(m, m[:at_hwprev][r] + m[:at_hwinit][r] * x)
        a = @expression(m, (x - (1 - δh) * pv + _AT_HW_EPS) / (x + pv + _AT_HW_EPS))
        b = @expression(m, 1 - m[:at_hwphi][r])
        push!(hw_cons, @constraint(m, a + b - sqrt(a^2 + b^2 + _AT_HW_MU^2) == 0))
    end
    if !isempty(at.hardware)
        α, γ, pfd, pfm, qfd, qfm = v(:α_qfdqfm), v(:γ_qfdqfm), v(:pfd), v(:pfm), v(:qfd), v(:qfm)
        esubd = mc.parameters["esubd"]
        for g in at.hardware, r in regs
            haskey(hwp(g), r) || continue
            us = [(o, a) for ((a, s), os) in by_ar if s == r for o in os if haskey(hc, (g, o, a, r))]
            isempty(us) && continue
            _at_delete!(m, m[:e_qfdqfm][g, hwhost, r])
            _at_delete!(m, m[:e_pfa][g, hwhost, r])
            total = (stock && r in hwregs) ? @expression(m, qfa[g, hwhost, r] + hcg[(g, r)] * hw_new_e(r, g)) :
                    @expression(m, qfa[g, hwhost, r] + sum(hc[(g, o, a, r)] * hq(o, a, r) / at_ak[o, a, r] for (o, a) in us))
            if _hh(g, r)
                # AI's own sourcing (header): the host's purchases by its CES, AI's by its own shares
                h = ai_hat(g, r)
                A = (stock && r in hwregs) ? @expression(m, hcg[(g, r)] * hw_new_e(r, g)) :
                    @expression(m, sum(hc[(g, o, a, r)] * hq(o, a, r) / at_ak[o, a, r] for (o, a) in us))
                v0 = hwp(g)[r]
                dm = ces(qfa[g, hwhost, r], [pfd[g, hwhost, r], pfm[g, hwhost, r]], α[:, g, hwhost, r], esubd[g, r], γ[g, hwhost, r])
                if _AT_HBM_LOG()
                    # AI_HBM_LOG=1 (off by default): the same three equations in logs, as the
                    # pooled branch below writes its own. In levels, AI's memory bill (tens of
                    # USD bn in a large region) dwarfs the host's own, so these rows weigh thousands
                    # of times more than the rest and can stall the solve. Logs make every row relative.
                    push!(hw_cons, @constraint(m, log(qfd[g, hwhost, r]) == log(dm[1] + A * v0 * h.θd / h.pd0 * (h.ph_d / h.P)^(-h.σ))))
                    push!(hw_cons, @constraint(m, log(qfm[g, hwhost, r]) == log(dm[2] + A * v0 * h.θm / h.pm0 * (h.ph_m / h.P)^(-h.σ))))
                    push!(hw_cons, @constraint(m, log(pfa[g, hwhost, r] * qfa[g, hwhost, r] + v0 * h.P * A) == log(qfd[g, hwhost, r] * pfd[g, hwhost, r] + qfm[g, hwhost, r] * pfm[g, hwhost, r])))
                else
                push!(hw_cons, @constraint(m, qfd[g, hwhost, r] == dm[1] + A * v0 * h.θd / h.pd0 * (h.ph_d / h.P)^(-h.σ)))
                push!(hw_cons, @constraint(m, qfm[g, hwhost, r] == dm[2] + A * v0 * h.θm / h.pm0 * (h.ph_m / h.P)^(-h.σ)))
                # the host pays its own CES price on its own purchases, AI pays v0 P̂ on its part
                # (duality: x_d pfd + x_m pfm = A v0 P̂), so pfa is the host's price
                push!(hw_cons, @constraint(m, pfa[g, hwhost, r] * qfa[g, hwhost, r] + v0 * h.P * A == qfd[g, hwhost, r] * pfd[g, hwhost, r] + qfm[g, hwhost, r] * pfm[g, hwhost, r]))
                end
            else
                dm = ces(total, [pfd[g, hwhost, r], pfm[g, hwhost, r]], α[:, g, hwhost, r], esubd[g, r], γ[g, hwhost, r])
                push!(hw_cons, @constraint(m, log(qfd[g, hwhost, r]) == log(dm[1])))
                push!(hw_cons, @constraint(m, log(qfm[g, hwhost, r]) == log(dm[2])))
                push!(hw_cons, @constraint(m, log(pfa[g, hwhost, r] * total) == log(qfd[g, hwhost, r] * pfd[g, hwhost, r] + qfm[g, hwhost, r] * pfm[g, hwhost, r])))
            end
        end
    end
    m[:e_ai_hardware] = hw_cons

    # Factor markets and indices on qes, the endowment supplied.
    supplied(r) = [(e, a) for e in endw, a in acts if ok(qes[e, a, r])] |> vec
    pe1 = ConstraintRef[]
    for e in string.(mc.sets["endwm"]), r in regs
        as = [a for a in acts if ok(qes[e, a, r])]
        isempty(as) && continue
        push!(pe1, @constraint(m, log(qe[e, r]) == log(sum(qes[e, a, r] for a in as))))
    end
    m[:e_pe1] = pe1
    pfactor, pfactwld = v(:pfactor), v(:pfactwld)
    m[:e_pfactor] = [@constraint(m, log(pfactor[r] * sum(qes[e, a, r] for (e, a) in supplied(r))) ==
                                    log(sum(qes[e, a, r] * peb[e, a, r] for (e, a) in supplied(r)))) for r in regs]
    allcells = [(e, a, r) for r in regs for (e, a) in supplied(r)]
    m[:e_rorg] = @constraint(m, log(pfactwld * sum(qes[e, a, r] for (e, a, r) in allcells)) ==
                                 log(sum(peb[e, a, r] * qes[e, a, r] for (e, a, r) in allcells)))
    # price_mode = :markup: the wedge's revenue by user region, and where it goes.
    markup_terms = Dict{String,Any}(r => 0.0 for r in regs)
    if kmark && at.price_mode == :markup
        rev = Dict(r => Any[] for r in regs)
        for ((a, r), os) in by_ar, o in os
            push!(rev[r], @expression(m, kc[(o, a, r)] * (m[:at_kmark][o, a, r] - 1) * pfe[cap, a, r] * at_qk[o, a, r] / at_ak[o, a, r]))
        end
        mrev = Dict(r => (isempty(rev[r]) ? 0.0 : @expression(m, sum(rev[r]))) for r in regs)
        if isempty(at.markup_to)
            markup_terms = mrev
        else
            # A home region keeps the markup on its own purchases (China pays
            # itself for Chinese AI); every other buyer's markup is pooled and
            # paid to the home regions by share. The revenue never was the
            # buyer's income (it is paid on top of the capital used), so the
            # receivers simply gain it.
            home = Set(keys(at.markup_to))
            pool = @expression(m, sum(mrev[s] for s in regs if !(s in home); init=0.0))
            markup_terms = Dict{String,Any}(r => @expression(m, (r in home ? mrev[r] : 0.0) + get(at.markup_to, r, 0.0) * pool) for r in regs)
        end
    end
    # compute as a stock: the owners' rentals less their chip purchases, to the region
    # (hardware_finance :income); with :saving (header, "Hardware financing") less the wear
    # of last year's stock only, pv in the units of hw_new (hw_new = pv on a flat stock), so
    # the net purchases hw_new - pv are investment met from saving: the chips are still
    # bought through the host (header, "AI hardware"), so world saving then exceeds ordinary
    # net investment by their value (at_hw_netinv) and the Walras check must add it
    if stock
        hw_pv(r, g) = iseff(g, r) ? @expression(m, m[:at_hwprev][r] / m[:at_hweffp][r] + m[:at_hwinit][r] * hw_x(r) / m[:at_hweff][r]) :
                                    @expression(m, m[:at_hwprev][r] + m[:at_hwinit][r] * hw_x(r))
        hw_buy(r, g) = iseff(g, r) ? hw_new_e(r, g) : hw_new_g(r, g)
        hw_charge(r, g) = at.hardware_finance == :saving ? hw_pv(r, g) : hw_buy(r, g)
        hwinc = Dict(r => @expression(m, sum(aip(g, r) * hcg[(g, r)] * ((iseff(g, r) ? m[:at_hwphi][r] * hw_x(r) / m[:at_hweff][r] : m[:at_hwphi][r] * hw_x(r)) - hw_charge(r, g))
                                             for g in at.hardware if haskey(hcg, (g, r)))) for r in hwregs)
        # the owners' net investment in AI hardware (0 with :income, where income pays it all)
        m[:at_hw_netinv] = Dict(r => (at.hardware_finance == :saving ?
            @expression(m, sum(aip(g, r) * hcg[(g, r)] * (hw_buy(r, g) - hw_pv(r, g)) for g in at.hardware if haskey(hcg, (g, r)))) : 0.0) for r in hwregs)
        markup_terms = Dict{String,Any}(r => (haskey(hwinc, r) ? @expression(m, markup_terms[r] + hwinc[r]) : markup_terms[r]) for r in regs)
        # designer margin (header): each region pays μ x its AI chip purchases (at the
        # makers' base price; μ is defined on the whole accelerator bill, HBM included)
        # to the receivers; a `margin_keep` region pays it on its
        # imported logic only
        if at.margin > 0
            all(in(regs), keys(at.margin_to)) || error("AiTasks: margin_to names a region not in the model: $(join(setdiff(keys(at.margin_to), regs), ", "))")
            qfm_, pfm_ = v(:qfm), v(:pfm)
            function paid_(r)
                terms = Any[]
                for g in _at_chips(at)   # own lives: the margin is on the chips only, not AI's other equipment
                    haskey(hcg, (g, r)) || continue
                    # at the makers' BASE price (hcg x hw_new is the base value bought), so the
                    # margin does not also scale up the scarcity premium, a cap's rent or a fee;
                    # a keep region pays on its imports of the
                    # first hardware good (the accelerators' logic) only
                    if r in at.margin_keep
                        # China-bloc buyers pay the US margin on imported
                        # logic only (the first hardware good), not on memory
                        g == first(at.hardware) || continue
                        tot = @expression(m, qfa[g, hwhost, r] + hcg[(g, r)] * (iseff(g, r) ? hw_new_e(r, g) : hw_new(r)))
                        push!(terms, @expression(m, hcg[(g, r)] * (iseff(g, r) ? hw_new_e(r, g) : hw_new(r)) * hwp(g)[r] * qfm_[g, hwhost, r] / tot))
                    else
                        push!(terms, @expression(m, hcg[(g, r)] * (iseff(g, r) ? hw_new_e(r, g) : hw_new(r)) * hwp(g)[r]))
                    end
                end
                isempty(terms) ? 0.0 : @expression(m, at.margin * sum(terms))
            end
            mpaid = Dict(r => paid_(r) for r in hwregs)
            pool = @expression(m, sum(mpaid[r] for r in hwregs))
            markup_terms = Dict{String,Any}(r => @expression(m, markup_terms[r] + get(at.margin_to, r, 0.0) * pool - (haskey(mpaid, r) ? mpaid[r] : 0.0)) for r in regs)
        end
    end
    # Import channel income (header), by region and source: the home markup and
    # the hold rent on home tasks, the wedge on imports (to the buyer), the markup
    # on imports (to the supplier) and a held supplier's rent on its exports.
    if channel
        parts = Dict(k => Dict(r => Any[] for r in regs) for k in _AT_CH_INCOME)
        for c in chcell
            r = c[3]
            res = @expression(m, m[:at_hprem][r] * hraw[c] * m[:at_qh][c...] / at_ak[c...])
            push!(parts["home_markup"][r], @expression(m, (m[:at_hmark][r] - 1) * res))
            push!(parts["hold_rent"][r], @expression(m, m[:at_hrent][r] * res))
        end
        for r in ito, j in ifrom
            val = @expression(m, cj[j] * m[:at_qij][r, j])
            push!(parts["import_wedge"][r], @expression(m, m[:at_iwedge][r, j] * val))
            push!(parts["markup_received"][j], @expression(m, (m[:at_imark][r, j] - 1) * val))
            j in ito && push!(parts["hold_rent"][j], @expression(m, m[:at_hrent][j] * val))
        end
        inc = Dict(k => Dict{String,Any}(r => (isempty(v[r]) ? 0.0 : @expression(m, sum(v[r]))) for r in regs) for (k, v) in parts)
        # added to the terms above, never in their place: replacing them would drop the compute
        # stock's owner income (hwinc) and the designer margin from every region's income once
        # the channel is on. (kmark's revenue cannot be among them: price_mode :markup needs
        # capital_price, which ai_model.jl refuses with the channel.)
        markup_terms = Dict{String,Any}(r => @expression(m, markup_terms[r] + sum(inc[k][r] for k in _AT_CH_INCOME)) for r in regs)
        m[:at_import_income] = inc
    end
    at.transfer && (markup_terms = Dict{String,Any}(r => @expression(m, markup_terms[r] + m[:at_xfer][r]) for r in regs))
    # Kept on the model so checks can read the markup income each region got.
    m[:at_markup_income] = [markup_terms[r] for r in regs]
    m[:e_y] = [_at_income_constraint(mc, r, supplied(r); extra=markup_terms[r]) for r in regs]

    for k in _at_levers(at)
        mc.fixed[k] = NamedArray(trues(length(labour), length(acts), length(regs)), (labour, acts, regs))
    end
    for k in _at_free(at)
        mc.fixed[k] = NamedArray(falses(length(labour), length(acts), length(regs)), (labour, acts, regs))
    end
    if channel
        dims = Dict(:cell => (labour, acts, regs), :reg => (ito,), :rs => (ito, ifrom), :sup => (ifrom,))
        for (k, d) in _AT_CH_FIXED
            mc.fixed[k] = NamedArray(trues(length.(dims[d])...), dims[d])
        end
        for (k, d) in _AT_CH_FREE
            mc.fixed[k] = NamedArray(falses(length.(dims[d])...), dims[d])
        end
        mc.lower["at_pim"] = 1e-8
        # A hold rent below -0.9 would push the home price towards 0 (μH >= 1); the
        # bound keeps the solve finite so after_solve! can warn about a negative rent.
        mc.lower["at_hrent"] = -0.9
    end
    if stock
        mc.fixed["at_hwphi"] = NamedArray(falses(length(hwregs)), (hwregs,))
        mc.fixed["at_hwprev"] = NamedArray(trues(length(hwregs)), (hwregs,))
        mc.fixed["at_hwinit"] = NamedArray(trues(length(hwregs)), (hwregs,))
        mc.lower["at_hwphi"] = 1e-8
        if !isempty(effregs)
            mc.fixed["at_hweff"] = NamedArray(trues(length(effregs)), (effregs,))
            mc.fixed["at_hweffp"] = NamedArray(trues(length(effregs)), (effregs,))
        end
    end
    at.transfer && (mc.fixed["at_xfer"] = NamedArray(trues(length(regs)), (regs,)))
    mc.lower["at_ql"] = 1e-14
    mc.lower["at_pk"] = 1e-8
    mc.lower["at_ak"] = 1e-8
    mc.lower["at_al"] = 1e-8
    # at_gamma and at_qk have no bound: both are 0 when AI is not used.
    delete!(mc.data, "at_gamma")
    delete!(mc.data, "at_gmax")
    delete!(mc.data, "at_iota")
    delete!(mc.data, "at_rref")
    delete!(mc.data, "at_gprev")
    delete!(mc.data, "at_lockw")
    delete!(mc.data, "at_kmark")
    delete!(mc.data, "at_almax")
    foreach(k -> delete!(mc.data, first(k)), (_AT_CH_FIXED..., _AT_CH_FREE...))
    ensure_data!(at, mc)
    return nothing
end

# Regional income (the core's e_y) with the factor tax on the endowment
# supplied: human hours for labour, all capital used for capital.
function _at_income_constraint(mc, r, supplied; extra=0.0)
    m = mc.model
    v(k) = m[Symbol(k)]
    ok(x) = is_valid(m, x)
    comm = string.(collect(mc.sets["comm"]))
    acts = string.(collect(mc.sets["acts"]))
    regs = string.(collect(mc.sets["reg"]))
    y, fincome = v(:y), v(:fincome)
    qpd, qpm, pds, pms, tpd, tpm = v(:qpd), v(:qpm), v(:pds), v(:pms), v(:tpd), v(:tpm)
    qgd, qgm, tgd, tgm, qid, qim, tid, tim = v(:qgd), v(:qgm), v(:tgd), v(:tgm), v(:qid), v(:qim), v(:tid), v(:tim)
    qfd, qfm, pfd, pfm, tfd, tfm = v(:qfd), v(:qfm), v(:pfd), v(:pfm), v(:tfd), v(:tfm)
    qca, ps, to = v(:qca), v(:ps), v(:to)
    qes, peb, tfe = v(:qes), v(:peb), v(:tfe)
    qxs, pfob, txs, pcif, tms = v(:qxs), v(:pfob), v(:txs), v(:pcif), v(:tms)
    terms = Any[fincome[r], extra]
    for c in comm
        push!(terms, qpd[c, r] * pds[c, r] * (tpd[c, r] - 1), qpm[c, r] * pms[c, r] * (tpm[c, r] - 1))
        ok(qgd[c, r]) && push!(terms, qgd[c, r] * pds[c, r] * (tgd[c, r] - 1), qgm[c, r] * pms[c, r] * (tgm[c, r] - 1))
        ok(qid[c, r]) && push!(terms, qid[c, r] * pds[c, r] * (tid[c, r] - 1), qim[c, r] * pms[c, r] * (tim[c, r] - 1))
    end
    for c in comm, a in acts
        ok(qfd[c, a, r]) || continue
        push!(terms, qfd[c, a, r] * pfd[c, a, r] / tfd[c, a, r] * (tfd[c, a, r] - 1), qfm[c, a, r] * pfm[c, a, r] / tfm[c, a, r] * (tfm[c, a, r] - 1))
    end
    for c in comm, a in acts
        ok(qca[c, a, r]) && push!(terms, qca[c, a, r] * ps[c, a, r] * (to[c, a, r] - 1))
    end
    for (e, a) in supplied
        push!(terms, qes[e, a, r] * peb[e, a, r] * (tfe[e, a, r] - 1))
    end
    for c in comm, s in regs
        ok(qxs[c, r, s]) && push!(terms, qxs[c, r, s] * pfob[c, r, s] / txs[c, r, s] * (txs[c, r, s] - 1))
        ok(qxs[c, s, r]) && push!(terms, qxs[c, s, r] * pcif[c, s, r] * (tms[c, s, r] - 1))
    end
    # level form: log(sum) is undefined at trial points where the sum (free at_xfer, negative
    # wedge terms) goes non-positive ("invalid number"); y = sum is the same equation.
    # Scaled by the region's base income, so the row is O(1) like the core's log-form equations
    # (unscaled it is ~2.5e7 for the USA, and constr_viol_tol would ask for income to the cent);
    # the same equation and solution
    y0 = Float64(mc.data["y"][r]); (isfinite(y0) && y0 > 0) || (y0 = 1.0)
    return @constraint(m, y[r] / y0 == sum(terms) / y0)
end

# Starting values from the current solution when the module's data are missing.
function _at_hw_data!(at::AiTasks, mc)
    at.hardware_life > 0 || return nothing
    hwregs = mc.parameters["ai_tasks_coefficients"].hwregs
    for (k, x) in ("at_hwphi" => 1.0, "at_hwprev" => 0.0, "at_hwinit" => 0.0)
        haskey(mc.data, k) && names(mc.data[k]) == [hwregs] && continue
        mc.data[k] = NamedArray(fill(x, length(hwregs)), (hwregs,))
    end
    effregs = [r for r in hwregs if haskey(at.hardware_eff, r)]
    for k in ("at_hweff", "at_hweffp")
        isempty(effregs) && break
        haskey(mc.data, k) && names(mc.data[k]) == [effregs] && continue
        mc.data[k] = NamedArray(fill(1.0, length(effregs)), (effregs,))
    end
    return nothing
end

# X (header, compute as a stock) of region r in state d: 0 where the state has no AI
function _at_hw_x(at::AiTasks, mc, d, r)
    haskey(d, "at_qk") || return 0.0
    hx = mc.parameters["ai_tasks_coefficients"].hx
    # with the AI import channel a buyer's chips serve its home tasks only, π qh (hq in extend_model!)
    home = _at_channel(at) && r in at.import_to && haskey(d, "at_qh")
    x = 0.0
    for ((o, a, s), p0) in hx
        s == r || continue
        q = home ? _at_num(d["at_hprem"][s]) * _at_num(d["at_qh"][o, a, s]) : _at_num(d["at_qk"][o, a, s])
        ak = _at_num(d["at_ak"][o, a, s])
        (isfinite(q) && isfinite(ak) && q > 0 && ak > 0) && (x += p0 * q / ak)
    end
    x
end

function ensure_data!(at::AiTasks, mc)
    _at_hw_data!(at, mc)
    if at.transfer
        regs = string.(collect(mc.sets["reg"]))
        (haskey(mc.data, "at_xfer") && names(mc.data["at_xfer"]) == [regs]) || (mc.data["at_xfer"] = NamedArray(zeros(length(regs)), (regs,)))
    end
    if haskey(mc.data, "at_gamma")
        at.adoption == :cost && !haskey(mc.data, "at_gmax") &&
            error("AiTasks(adoption=:cost) needs a baseline built with the same setting (the state has no at_gmax)")
        at.adoption == :cost && haskey(mc.data, "at_iota") &&
            error("AiTasks(adoption=:cost) needs a baseline built with the same setting (the state has at_iota from adoption=:expand)")
        at.adoption == :expand && !haskey(mc.data, "at_iota") &&
            error("AiTasks(adoption=:expand) needs a baseline built with the same setting (the state has no at_iota)")
        at.adoption == :data && haskey(mc.data, "at_gmax") &&
            error("AiTasks(adoption=:data) needs a baseline built with the same setting (the state has at_gmax from cost-driven adoption)")
        # Lock-in levers missing from a state saved without lock-in: G = this
        # state's Γ, weight 0 (no lock-in until before_solve! sets it).
        if _at_locked(at) && !haskey(mc.data, "at_gprev")
            mc.data["at_gprev"] = copy(mc.data["at_gamma"])
            w = copy(mc.data["at_gamma"])
            for i in eachindex(w)
                isfinite(_at_num(w[i])) && (w[i] = 0.0)
            end
            mc.data["at_lockw"] = w
        end
        if at.capital_price && !haskey(mc.data, "at_kmark")   # 1: capital per task as in the base
            k = copy(mc.data["at_gamma"])
            for i in eachindex(k)
                isfinite(_at_num(k[i])) && (k[i] = 1.0)
            end
            mc.data["at_kmark"] = k
        end
        # aug_follows_adoption: the lever from a state saved without it is that state's A_L
        if at.aug_follows_adoption && !haskey(mc.data, "at_almax")
            mc.data["at_almax"] = copy(mc.data["at_al"])
        end
        _at_channel(at) && _at_ch_data!(at, mc)
        return nothing
    end
    labour = labour_endowments(mc)
    acts = string.(collect(mc.sets["acts"]))
    regs = string.(collect(mc.sets["reg"]))
    blank(x) = NamedArray(fill(x, length(labour), length(acts), length(regs)), (labour, acts, regs))
    out = Dict(k => blank(NaN) for k in _at_all(at))
    cap = only(string.(mc.sets["endwc"]))
    (; kc, ec) = mc.parameters["ai_tasks_coefficients"]
    d = mc.data
    for (o, a, r) in _at_cells(mc)
        out["at_gamma"][o, a, r] = 0.0
        at.adoption == :data || (out["at_gmax"][o, a, r] = 0.0)
        if at.adoption == :expand   # ι = 1, ρref = 1: no effect while Γtech = 0
            out["at_iota"][o, a, r] = 1.0
            out["at_rref"][o, a, r] = 1.0
        end
        if _at_locked(at)   # G 0, weight 0: no lock-in
            out["at_gprev"][o, a, r] = 0.0
            out["at_lockw"][o, a, r] = 0.0
        end
        at.capital_price && (out["at_kmark"][o, a, r] = 1.0)
        at.aug_follows_adoption && (out["at_almax"][o, a, r] = 1.0)
        out["at_ak"][o, a, r] = 1.0
        out["at_al"][o, a, r] = 1.0
        out["at_ql"][o, a, r] = _at_num(d["qes"][o, a, r])
        out["at_qk"][o, a, r] = 0.0
        pk = _at_num(d["pfe"][cap, a, r]) * kc[(o, a, r)]
        ec[(o, a, r)] > 0 && (pk += _at_num(d["pfa"][at.electricity, a, r]) * ec[(o, a, r)])
        pk += _at_hw_cost(at, mc, d, o, a, r)
        out["at_pk"][o, a, r] = pk
    end
    merge!(mc.data, out)
    _at_channel(at) && _at_ch_data!(at, mc)
    return nothing
end

const _AT_CH_REF = "ai_import_reference"
_at_ch_dims(at::AiTasks, mc) = Dict(:cell => (labour_endowments(mc), string.(collect(mc.sets["acts"])), string.(collect(mc.sets["reg"]))),
                                    :reg => (at.import_to,), :rs => (at.import_to, at.import_from), :sup => (at.import_from,))
# Defaults of the channel's data (missing entries only): no imports (ishare 0,
# nest off), π = μ = b = E = 1, τ = t = 0, and the reference levers from the
# base (ai_import_coefficients).
function _at_ch_data!(at::AiTasks, mc)
    dims = _at_ch_dims(at, mc)
    (; ikap, ikc, iec) = mc.parameters["ai_import_coefficients"]
    val = Dict("at_ishare" => 0.0, "at_ion" => 0.0, "at_hfill" => 0.0, "at_ifill" => 0.0, "at_hprem" => 1.0, "at_hmark" => 1.0, "at_hrent" => 0.0, "at_pim" => 1.0,
               "at_qim" => 0.0, "at_hcap" => 0.0, "at_sshare" => 0.0, "at_imark" => 1.0, "at_iwedge" => 0.0, "at_iblock" => 1.0,
               "at_qij" => 0.0, "at_ieff" => 1.0)
    for (k, d) in (_AT_CH_FIXED..., _AT_CH_FREE...)
        if haskey(mc.data, k)
            size(mc.data[k]) == length.(dims[d]) && names(mc.data[k]) == [collect(v) for v in dims[d]] ||
                error("the state's $k has the shape of another AI import channel; start from a state built with this channel or without one")
            continue
        end
        x = NamedArray(fill(d == :cell ? NaN : get(val, k, NaN), length.(dims[d])...), dims[d])
        if d == :cell
            for (c, p) in ikap
                x[c...] = k == "at_ikap" ? p : 0.0
            end
        elseif k in ("at_ikc", "at_iec")
            for j in at.import_from
                x[j] = (k == "at_ikc" ? ikc : iec)[j]
            end
        end
        mc.data[k] = x
    end
    return nothing
end

function set_closure!(at::AiTasks, mc, phase::Symbol)
    foreach(k -> mc.fixed[k] .= true, _at_levers(at))
    foreach(k -> mc.fixed[k] .= false, _at_free(at))
    at.transfer && (mc.fixed["at_xfer"] .= true; mc.data["at_xfer"] .= 0.0)   # a module that defines it frees it afterwards
    if at.hardware_life > 0
        mc.fixed["at_hwphi"] .= false
        mc.fixed["at_hwprev"] .= true
        mc.fixed["at_hwinit"] .= true
        haskey(mc.fixed, "at_hweff") && (mc.fixed["at_hweff"] .= true; mc.fixed["at_hweffp"] .= true)
    end
    if _at_channel(at)
        foreach(k -> mc.fixed[first(k)] .= true, _AT_CH_FIXED)
        foreach(k -> mc.fixed[first(k)] .= false, _AT_CH_FREE)
    end
    return nothing
end

# Import channel, before each solve: the calibration point set by
# ai_import_anchor! (if any) goes into the reference levers, and the hold
# (header) swaps the closure in held years of a policy run: AI capital in the
# region (at_hcap) is fixed at last year's solved level and the rent at_hrent
# is solved; in other years the rent is 0 and at_hcap is solved.
function _at_ch_before!(at::AiTasks, mc, year, run::ModelRun)
    ensure_data!(at, mc)
    ref = _at_ch_ref(at, mc)
    if ref !== nothing
        for k in ("at_ikap", "at_ikc", "at_iec")
            x, d = ref[k], mc.data[k]
            for i in eachindex(x)
                isfinite(x[i]) && (d[i] = x[i])
            end
        end
    end
    fh, fr = mc.fixed["at_hcap"], mc.fixed["at_hrent"]
    fh .= false
    fr .= true
    earlier = filter(y -> y < year, collect(keys(run.states)))
    for r in at.import_to
        span = get(at.hold, r, nothing)
        if span !== nothing && run.phase == :policy && span[1] <= year <= span[2]
            isempty(earlier) && error("the AI capacity hold on $r in $year needs an earlier year in the run")
            py = maximum(earlier)
            year - py == 1 || error("the AI capacity hold needs annual steps; this run steps from $py to $year")
            haskey(run.states[py], "at_hcap") || error("the AI capacity hold on $r in $year needs the channel's solution in $py")
            target = _at_num(run.states[py]["at_hcap"][r])
            (isfinite(target) && target > 1e-10) ||
                error("AI capacity hold on $r in $year: AI capital in $r in $py is $target; a hold needs AI in use there (the rent is undetermined otherwise)")
            mc.data["at_hcap"][r] = target
            fh[r] = true
            fr[r] = false
        else
            mc.data["at_hrent"][r] = 0.0
        end
    end
    return nothing
end

"""
    ai_import_anchor!(at, mc, d)

Sets the AI import channel's calibration point to state `d`, normally the
baseline in the anchor year (the state ai_cost_anchor uses): the
reference cost of an imported task, at_ikap, becomes each buyer cell's home
cost per task at A_K = 1 at d's prices, and each supplier's cost index c_j
becomes 1 at d's host capital and power prices. Kept in mc.parameters and
written into the levers before every solve, so a run started from the base
uses it too. With π = μ = b = E = 1 and τ = t = 0 an imported task then costs
exactly what a home task costs in `d`, so the AI task price there equals the
home cost and ai_cost_anchor's saving holds with imports. Call
it before ai_cost_anchor. Returns the stored levers.
"""
function ai_import_anchor!(at::AiTasks, mc, d)
    _at_channel(at) || error("ai_import_anchor! needs the AI import channel (import_to)")
    att = filter(x -> x isa AiTasks, attached(mc))
    (length(att) == 1 && same_equations(only(att), at)) ||
        error("ai_import_anchor!: the model has no AiTasks attached with this channel (attached: $(length(att))); prepare the model with this spec first")
    ensure_data!(at, mc)
    cap = only(string.(mc.sets["endwc"]))
    ely, host = at.electricity, at.import_host
    se = isempty(ely) ? 0.0 : at.electricity_share
    ikap, ikc, iec = copy(mc.data["at_ikap"]), copy(mc.data["at_ikc"]), copy(mc.data["at_iec"])
    for (o, a, r) in _at_cells(mc)
        r in at.import_to || continue
        ikap[o, a, r] = _at_home_raw(at, mc, d, o, a, r)
    end
    for j in at.import_from
        ikc[j] = (1 - se) / _at_num(d["pfe"][cap, host, j])
        iec[j] = se == 0 ? 0.0 : se / _at_num(d["pfa"][ely, host, j])
    end
    all(x -> !isfinite(x) || x > 0, ikap) && all(isfinite, ikc) && all(isfinite, iec) ||
        error("ai_import_anchor!: the state has missing or non-positive prices")
    mc.parameters[_AT_CH_REF] = Dict{String,Any}("at_ikap" => ikap, "at_ikc" => ikc, "at_iec" => iec, "channel" => _at_ch_key(at))
    foreach(k -> mc.data[k] = copy(mc.parameters[_AT_CH_REF][k]), ("at_ikap", "at_ikc", "at_iec"))
    return mc.parameters[_AT_CH_REF]
end

# The calibration point is tied to the channel it was set for: a model attached
# with other buyers, suppliers or host must call ai_import_anchor! again.
_at_ch_key(at::AiTasks) = (at.import_to, at.import_from, at.import_host, at.electricity, at.electricity_share, sort(collect(at.saving)),
    (at.selection ? ((:selection, at.theta),) : ())...)
function _at_ch_ref(at::AiTasks, mc)
    ref = get(mc.parameters, _AT_CH_REF, nothing)
    ref === nothing && return nothing
    ref["channel"] == _at_ch_key(at) ||
        error("the AI import channel's calibration point (ai_import_anchor!) was set for another channel $(ref["channel"]); call ai_import_anchor! again or delete mc.parameters[\"$_AT_CH_REF\"]")
    return ref
end

# A home AI task's cost at A_K = 1 at the prices in state d (no premium or markup).
function _at_home_raw(at::AiTasks, mc, d, o, a, r)
    cap = only(string.(mc.sets["endwc"]))
    (; kc, ec) = mc.parameters["ai_tasks_coefficients"]
    raw = _at_num(d["pfe"][cap, a, r]) * kc[(o, a, r)]
    ec[(o, a, r)] > 0 && (raw += _at_num(d["pfa"][at.electricity, a, r]) * ec[(o, a, r)])
    return raw + _at_hw_cost(at, mc, d, o, a, r)
end

# AI hardware cost per task at A_K = 1 in state d (0 without hardware).
function _at_hw_cost(at::AiTasks, mc, d, o, a, r)
    isempty(at.hardware) && return 0.0
    hc = mc.parameters["ai_tasks_coefficients"].hc
    # compute as a stock: users pay the rental φ x the chip price
    φ = (at.hardware_life > 0 && haskey(d, "at_hwphi") && r in names(d["at_hwphi"], 1)) ? _at_num(d["at_hwphi"][r]) : 1.0
    # efficiency per chip (header): the chips' terms over E_t (the state's own, 1 without it)
    E = (haskey(d, "at_hweff") && r in names(d["at_hweff"], 1)) ? _at_num(d["at_hweff"][r]) : 1.0
    φ * sum((_at_num(d["pfa"][g, at.hardware_host, r]) * hc[(g, o, a, r)] / (g in at.hardware_eff_goods ? E : 1.0) for g in at.hardware if haskey(hc, (g, o, a, r))); init=0.0)
end

# Import channel prices in state d: supplier j's cost index c_j and the price
# P_rj buyer r pays, from d's prices and levers, with the reference levers
# stored by ai_import_anchor! when there are any.
function _at_ch_prices(at::AiTasks, mc, d)
    cap = only(string.(mc.sets["endwc"]))
    ref = something(_at_ch_ref(at, mc), Dict{String,Any}())
    lv(k, i...) = haskey(ref, k) ? _at_num(ref[k][i...]) : _at_num(d[k][i...])
    c = Dict{String,Float64}()
    for j in at.import_from
        x = lv("at_ikc", j) * _at_num(d["pfe"][cap, at.import_host, j])
        isempty(at.electricity) || (x += lv("at_iec", j) * _at_num(d["pfa"][at.electricity, at.import_host, j]))
        c[j] = x / _at_num(d["at_ieff"][j])
    end
    P, Px = Dict{Tuple{String,String},Float64}(), Dict{Tuple{String,String},Float64}()
    for r in at.import_to, j in at.import_from
        t = j in at.import_to ? _at_num(d["at_hrent"][j]) : 0.0
        Px[(r, j)] = c[j] * (_at_num(d["at_imark"][r, j]) + t)   # the supplier's price (no buyer wedge)
        P[(r, j)] = Px[(r, j)] + c[j] * _at_num(d["at_iwedge"][r, j])
    end
    return c, P, lv, Px
end

# The AI task price at A_K = 1 of a channel cell in state d (the composite of
# home and imported tasks), given the home cost `raw` of the cell.
function _at_ch_composite(at::AiTasks, mc, d, o, a, r, raw)
    _, P, lv, _ = _at_ch_prices(at, mc, d)
    mI, on = _at_num(d["at_ishare"][r]), _at_num(d["at_ion"][r])
    pH = _at_num(d["at_hprem"][r]) * (_at_num(d["at_hmark"][r]) + _at_num(d["at_hrent"][r])) * raw
    σh, σs = at.sigma_h, at.sigma_s
    if on == 0
        aH = (1 - mI) + mI * _at_num(d["at_hfill"][r])
        return (aH == 1 || σh == 1) ? pH : pH * aH^(1 / (1 - σh))
    end
    w0 = Dict(j => _at_num(d["at_sshare"][r, j]) * _at_num(d["at_iblock"][r, j]) for j in at.import_from)
    Dw = 1 - _at_num(d["at_ifill"][r]) * (1 - sum(values(w0)))
    w = Dict(j => v / Dw for (j, v) in w0)
    PI = σs == 1 ? exp(sum(w[j] * log(P[(r, j)]) for j in at.import_from)) :
                   sum(w[j] * P[(r, j)]^(1 - σs) for j in at.import_from)^(1 / (1 - σs))
    pI = lv("at_ikap", o, a, r) * PI
    return σh == 1 ? exp((1 - mI) * log(pH) + mI * log(pI)) : ((1 - mI) * pH^(1 - σh) + mI * pI^(1 - σh))^(1 / (1 - σh))
end

# Firm lock-in: before each solve, G = the cell's solved Γ in the run's
# previous year, and the weight 1 - λ in a policy run from lock_from on where
# G > 0 (0 otherwise, so a baseline is the plain rule). A scenario's
# apply_shock runs after this and may set at_lockw to 0 (a run without
# lock-in on the same model).
function before_solve!(at::AiTasks, mc, year, run::ModelRun)
    _at_channel(at) && _at_ch_before!(at, mc, year, run)
    if at.hardware_life > 0
        # a static run (year 0: the checks on the base, where AI is not used)
        # has no year before: X_{t−1} = 0, so any AI in it would buy its whole stock
        ensure_data!(at, mc)
        # last year's X: this run's, else the baseline's (a policy run's first year), else 0
        prev = haskey(run.states, year - 1) ? run.states[year-1] :
               (run.baseline !== nothing && haskey(run.baseline.states, year - 1)) ? run.baseline.states[year-1] : nothing
        prev === nothing && any(y -> y < year, keys(run.states)) &&
            error("AiTasks: hardware_life needs annual steps; this run has no state for $(year - 1)")
        for r in mc.parameters["ai_tasks_coefficients"].hwregs
            mc.data["at_hwprev"][r] = prev === nothing ? 0.0 : _at_hw_x(at, mc, prev, r)
        end
        # hardware_inherit = g0: the AI path's first
        # year (no region had AI the year before) does not build its compute from nothing
        # (c_g X / δ: five years of chips in one year with a 5-year life). The stock was
        # built in earlier years the model does not hold, growing at g0 a year, so last
        # year's stock was X / (1 + g0) and this year buys c_g X (1 − (1 − δ)/(1 + g0)) / δ,
        # the purchases of a stock growing at g0. Later years use the rule above.
        first = at.hardware_inherit > 0 && all(r -> mc.data["at_hwprev"][r] <= 1e-6, mc.parameters["ai_tasks_coefficients"].hwregs)   # solver noise leaves X about 1e-21 before AI starts
        all(in(string.(collect(mc.sets["reg"]))), keys(at.hardware_inherit_reg)) || error("AiTasks: hardware_inherit_reg names a region not in the model")
        for r in mc.parameters["ai_tasks_coefficients"].hwregs
            mc.data["at_hwinit"][r] = first ? 1 / (1 + get(at.hardware_inherit_reg, r, at.hardware_inherit)) : 0.0
        end
        if haskey(mc.data, "at_hweff")
            for r in names(mc.data["at_hweff"], 1)
                # policy runs only: the baseline's states feed
                # the AI cost anchor (ai_cost_anchor on the anchor year's baseline state), which
                # would otherwise take E into A_K and cancel it
                on = run.phase == :policy && year != 0
                mc.data["at_hweff"][r] = on ? _at_eff(at, r, year) : 1.0
                mc.data["at_hweffp"][r] = on ? _at_eff(at, r, year - 1) : 1.0
            end
        end
    end
    _at_locked(at) || return nothing
    ensure_data!(at, mc)
    earlier = filter(y -> y < year, collect(keys(run.states)))
    prev = isempty(earlier) ? mc.data : run.states[maximum(earlier)]
    on = run.phase == :policy && year >= at.lock_from
    on && !isempty(earlier) && year - maximum(earlier) != 1 &&
        error("AiTasks lock-in needs annual steps (lock_down is a share per year); this run steps from $(maximum(earlier)) to $year")
    for (o, a, r) in _at_cells(mc)
        # Solver noise leaves Γ about 0 (±1e-20) where AI is not used: G = 0 below
        # 1e-12, so lock-in acts only where AI does tasks.
        G = _at_num(prev["at_gamma"][o, a, r])
        (isfinite(G) && G > 1e-12) || (G = 0.0)
        mc.data["at_gprev"][o, a, r] = G
        mc.data["at_lockw"][o, a, r] = on && G > 0 ? 1 - at.lock_down : 0.0
    end
    return nothing
end

"""
    ai_lockin_status(at, mc, d)

Firm lock-in in state `d`, by (occupation, activity, region) for every task
cell: the cost-best share Γ* (the rule without lock-in at the solved prices),
the solved Γ, last year's G and the weight. `kept` = Γ - Γ*, the tasks AI keeps
only because of lock-in (0 where Γ* >= G, up to the smoothing).
"""
function ai_lockin_status(at::AiTasks, mc, d)
    _at_locked(at) || error("ai_lockin_status needs lock_down < 1")
    out = Dict{Tuple{String,String,String},NamedTuple}()
    for ((o, a, r), ρ) in ai_cost_ratio(mc, d)
        gmax = _at_num(d["at_gmax"][o, a, r])
        star = if at.adoption == :cost
            gmax * _at_norm(at, o) / (1 + ρ^at.theta)
        else
            ι, ρr = _at_num(d["at_iota"][o, a, r]), _at_num(d["at_rref"][o, a, r])
            ι * gmax / (ι + (1 - ι) * (ρ / ρr)^at.theta)
        end
        Γ = _at_num(d["at_gamma"][o, a, r])
        out[(o, a, r)] = (gamma=Γ, gamma_star=star, gprev=_at_num(d["at_gprev"][o, a, r]), weight=_at_num(d["at_lockw"][o, a, r]), kept=Γ - star)
    end
    return out
end

# Levers must stay in range: 0 <= Γ < 1, A_K > 0, A_L > 0. Out of range they
# make the solve fail with NaN, so stop with a clear message instead.
function check_shock(at::AiTasks, mc, year, run::ModelRun)
    bad = String[]
    gk = at.adoption == :data ? "at_gamma" : "at_gmax"
    alk = _at_al_lever(at)
    for (o, a, r) in _at_cells(mc)
        Γ, ak, al = (_at_num(mc.data[k][o, a, r]) for k in (gk, "at_ak", alk))
        # With cost-driven adoption Γ can reach Γmax / F(ρc), which must stay below 1;
        # within a technical ceiling (:expand) Γ stays below Γtech, which must be below 1.
        top = at.adoption == :cost ? Γ * _at_norm(at, o) : Γ
        (0 <= Γ && top < 1) || push!(bad, "$gk[$o,$a,$r] = $Γ")
        ak > 0 || push!(bad, "at_ak[$o,$a,$r] = $ak")
        al > 0 || push!(bad, "$alk[$o,$a,$r] = $al")
        # aug_follows_adoption: the boost scales with adoption, so a lever below 1 (a cut that
        # would grow with AI use) is refused
        at.aug_follows_adoption && al < 1 - 1e-12 && push!(bad, "$alk[$o,$a,$r] = $al (must be >= 1 with aug_follows_adoption)")
        if at.adoption == :expand
            ι, ρr = _at_num(mc.data["at_iota"][o, a, r]), _at_num(mc.data["at_rref"][o, a, r])
            0 < ι <= 1 || push!(bad, "at_iota[$o,$a,$r] = $ι")
            ρr > 0 || push!(bad, "at_rref[$o,$a,$r] = $ρr")
        end
        if _at_locked(at)
            G, W = _at_num(mc.data["at_gprev"][o, a, r]), _at_num(mc.data["at_lockw"][o, a, r])
            0 <= G < 1 || push!(bad, "at_gprev[$o,$a,$r] = $G")
            0 <= W <= 1 || push!(bad, "at_lockw[$o,$a,$r] = $W")
        end
        if at.capital_price
            k = _at_num(mc.data["at_kmark"][o, a, r])
            k > 0 || push!(bad, "at_kmark[$o,$a,$r] = $k")
            # A markup below 1 would be a subsidy paid by the markup's owners.
            at.price_mode == :markup && k < 1 - 1e-12 && push!(bad, "at_kmark[$o,$a,$r] = $k (a markup must be at least 1)")
        end
    end
    isempty(bad) || error("AiTasks levers out of range in $year (need 0 <= Γ < 1, or 0 <= Γmax < F(ρc) with cost-driven adoption, ρc = 1 - saving or the selection ratio, " *
                          "or 0 <= Γtech < 1, 0 < ι <= 1, ρref > 0 within a technical ceiling, A_K > 0, A_L > 0): " *
                          join(first(bad, 10), "; ") * (length(bad) > 10 ? " and $(length(bad) - 10) more" : ""))
    _at_channel(at) && _at_ch_check(at, mc, year)
    return nothing
end

# Import channel levers: shares in range and summing to 1,
# the nest on only with a supplier left, blocks only where σs > 1 and a cut
# to home only where σh > 1 unless the lost weight is moved (at_ifill /
# at_hfill 1; CES variety: with σ <= 1 losing a supplier would lower the
# price), at_hfill in [0, 1] (below 1 only at σh > 1), at_ifill 0 or 1,
# markups >= 1, wedges and rents >= 0, positive efficiency.
function _at_ch_check(at::AiTasks, mc, year)
    d, bad = mc.data, String[]
    n(k, i...) = _at_num(d[k][i...])
    for r in at.import_to
        mI, on = n("at_ishare", r), n("at_ion", r)
        0 <= mI < 1 || push!(bad, "at_ishare[$r] = $mI (need 0 <= share < 1)")
        on in (0.0, 1.0) || push!(bad, "at_ion[$r] = $on (need 0 or 1)")
        n("at_hprem", r) > 0 || push!(bad, "at_hprem[$r] = $(n("at_hprem", r))")
        n("at_hmark", r) >= 1 - 1e-12 || push!(bad, "at_hmark[$r] = $(n("at_hmark", r)) (a markup must be at least 1)")
        mc.fixed["at_hrent"][r] && !(n("at_hrent", r) >= 0) && push!(bad, "at_hrent[$r] = $(n("at_hrent", r))")
        ws = [n("at_sshare", r, j) for j in at.import_from]
        bs = [n("at_iblock", r, j) for j in at.import_from]
        all(x -> x >= 0, ws) || push!(bad, "at_sshare[$r,:] has a negative share")
        all(b -> 0 <= b <= 1, bs) || push!(bad, "at_iblock[$r,:] must be in [0, 1]")
        mI > 0 && abs(sum(ws) - 1) > 1e-6 && push!(bad, "at_sshare[$r,:] sums to $(sum(ws)), not 1")
        if on == 1
            mI > 0 || push!(bad, "at_ion[$r] = 1 with no import share (set at_ion to 0 for a home-only region)")
            sum(ws .* bs) > 0 || push!(bad, "at_ion[$r] = 1 with every supplier blocked (set at_ion to 0: home only)")
            # Without fill a block is a CES variety loss, which needs σs > 1.
            any(i -> ws[i] > 0 && bs[i] < 1, eachindex(ws)) && at.sigma_s <= 1 && n("at_ifill", r) != 1 &&
                push!(bad, "blocks for $r need sigma_s > 1 (or at_ifill 1), not $(at.sigma_s)")
        elseif mI > 0 && at.sigma_h <= 1 && n("at_hfill", r) != 1
            push!(bad, "cutting $r to home-only AI (at_ion 0 with an import share) needs sigma_h > 1 (or at_hfill 1), not $(at.sigma_h)")
        end
        0 <= n("at_hfill", r) <= 1 || push!(bad, "at_hfill[$r] = $(n("at_hfill", r)) (need [0, 1])")
        # Between 0 and 1 the renormalisation is not a pro-rata move of the lost weight.
        n("at_ifill", r) in (0.0, 1.0) || push!(bad, "at_ifill[$r] = $(n("at_ifill", r)) (need 0 or 1)")
        for (i, j) in enumerate(at.import_from)
            n("at_imark", r, j) >= 1 - 1e-12 || push!(bad, "at_imark[$r,$j] = $(n("at_imark", r, j)) (a markup must be at least 1)")
            n("at_iwedge", r, j) >= 0 || push!(bad, "at_iwedge[$r,$j] = $(n("at_iwedge", r, j)) (a wedge must be at least 0)")
        end
    end
    for j in at.import_from
        n("at_ieff", j) > 0 || push!(bad, "at_ieff[$j] = $(n("at_ieff", j))")
        n("at_ikc", j) > 0 || push!(bad, "at_ikc[$j] = $(n("at_ikc", j))")
        n("at_iec", j) >= 0 || push!(bad, "at_iec[$j] = $(n("at_iec", j))")
    end
    for (o, a, r) in _at_cells(mc)
        r in at.import_to && !(n("at_ikap", o, a, r) > 0) && push!(bad, "at_ikap[$o,$a,$r] = $(n("at_ikap", o, a, r))")
    end
    isempty(bad) || error("AI import channel levers out of range in $year: " * join(first(bad, 10), "; ") *
                          (length(bad) > 10 ? " and $(length(bad) - 10) more" : ""))
    return nothing
end

# A negative hold rent means the hold props up AI capital that demand would
# shed (a subsidy): reported, not refused.
function after_solve!(at::AiTasks, mc, year, run::ModelRun)
    _at_channel(at) || return nothing
    for r in at.import_to
        mc.fixed["at_hrent"][r] && continue
        t = _at_num(mc.data["at_hrent"][r])
        t < -1e-9 && @warn "AI capacity hold on $r in $year: the rent is negative ($t), so the hold keeps AI capital above what demand wants (a subsidy)"
    end
    return nothing
end

"""
    ai_import_report(at, mc, run; anchor=nothing)

The AI import channel by year and region (rows for every region in import_to
or import_from): AI task spending (Σ at_pk at_qk), AI imports and exports at
current supplier prices (markup and rent included, buyer wedge excluded, so
the world totals match), the import share of AI spending (imports with the
wedge over AI task spending, both at buyer prices), the markup paid on imports, the
markup received on exports, the home markup, the wedge on imports, the hold
rent, the import price index and the home premium. With `anchor` (a state,
normally the baseline in the anchor year) also imports and exports valued at
that state's supplier prices, held fixed: the constant-price volumes for
real GDP adjusted for AI services trade, model GDP - imports + exports (the
model's GDP counts goods trade only). Per year only.
"""
function ai_import_report(at::AiTasks, mc, run::ModelRun; anchor=nothing)
    _at_channel(at) || error("ai_import_report needs the AI import channel")
    rows = NamedTuple[]
    Pa = anchor === nothing ? nothing : _at_ch_prices(at, mc, anchor)[4]
    regs = unique(vcat(at.import_to, at.import_from))
    cells = _at_cells(mc)
    for y in sort(collect(keys(run.states)))
        d = run.states[y]
        haskey(d, "at_qij") || continue
        c, _, _, P = _at_ch_prices(at, mc, d)
        q(r, j) = _at_num(d["at_qij"][r, j])
        for r in regs
            buyer, sup = r in at.import_to, r in at.import_from
            spend = sum((_at_num(d["at_pk"][o, a, s]) * _at_num(d["at_qk"][o, a, s]) for (o, a, s) in cells if s == r); init=0.0)
            imp = buyer ? sum(P[(r, j)] * q(r, j) for j in at.import_from) : 0.0
            expv = sup ? sum(P[(s, r)] * q(s, r) for s in at.import_to) : 0.0
            mpaid = buyer ? sum((_at_num(d["at_imark"][r, j]) - 1) * c[j] * q(r, j) for j in at.import_from) : 0.0
            mrec = sup ? sum((_at_num(d["at_imark"][s, r]) - 1) * c[r] * q(s, r) for s in at.import_to) : 0.0
            wedge = buyer ? sum(_at_num(d["at_iwedge"][r, j]) * c[j] * q(r, j) for j in at.import_from) : 0.0
            hres = buyer ? sum((_at_num(d["at_hprem"][r]) * _at_home_raw(at, mc, d, o, a, s) * _at_num(d["at_qh"][o, a, s]) / _at_num(d["at_ak"][o, a, s])
                               for (o, a, s) in cells if s == r); init=0.0) : 0.0
            hmark = buyer ? (_at_num(d["at_hmark"][r]) - 1) * hres : 0.0
            t = buyer ? _at_num(d["at_hrent"][r]) : 0.0
            rent = t * hres + (buyer && sup ? t * sum(c[r] * q(s, r) for s in at.import_to) : 0.0)
            impa = Pa === nothing || !buyer ? NaN : sum(Pa[(r, j)] * q(r, j) for j in at.import_from)
            expa = Pa === nothing || !sup ? NaN : sum(Pa[(s, r)] * q(s, r) for s in at.import_to)
            push!(rows, (year=y, region=r, ai_spending=spend, imports=imp, exports=expv, import_share=spend > 0 ? (imp + wedge) / spend : NaN,
                markup_paid_abroad=mpaid, markup_received=mrec, home_markup=hmark, import_wedge=wedge, hold_rent=rent,
                import_price=buyer ? _at_num(d["at_pim"][r]) : NaN, home_premium=buyer ? _at_num(d["at_hprem"][r]) : NaN,
                imports_anchor_prices=impa, exports_anchor_prices=expa))
        end
    end
    return rows
end

# Cost of an AI task at A_K = 1 and the human cost per task (w / A_L), at the
# prices in state d.
function _at_costs(at::AiTasks, mc, d, o, a, r)
    cap = only(string.(mc.sets["endwc"]))
    (; kc, ec) = mc.parameters["ai_tasks_coefficients"]
    raw = _at_num(d["pfe"][cap, a, r]) * kc[(o, a, r)] * (haskey(d, "at_kmark") ? _at_num(d["at_kmark"][o, a, r]) : 1.0)
    ec[(o, a, r)] > 0 && (raw += _at_num(d["pfa"][at.electricity, a, r]) * ec[(o, a, r)])
    raw += _at_hw_cost(at, mc, d, o, a, r)
    # With the import channel the cost of an AI task is the home/import composite.
    _at_channel(at) && r in at.import_to && haskey(d, "at_ishare") && (raw = _at_ch_composite(at, mc, d, o, a, r, raw))
    human = _at_num(d["peb"][o, a, r]) * _at_num(d["tfe"][o, a, r]) / _at_num(d["at_al"][o, a, r])
    return raw, human
end

"""
    ai_cost_ratio(mc, d)

AI's cost per task relative to a person's, ρ = pk A_L / w (w = peb tfe), in
state `d`, by (occupation, activity, region) for every task cell: the ρ of
the :cost and :expand rules (1 - the saving per task). The reference ρref of
adoption = :expand is this function on the states of the data-driven run it
is calibrated on.
"""
function ai_cost_ratio(mc, d)
    out = Dict{Tuple{String,String,String},Float64}()
    for (o, a, r) in _at_cells(mc)
        out[(o, a, r)] = _at_num(d["at_pk"][o, a, r]) * _at_num(d["at_al"][o, a, r]) /
                         (_at_num(d["peb"][o, a, r]) * _at_num(d["tfe"][o, a, r]))
    end
    return out
end

"""
    ai_cost_anchor(at, mc, d; saving=at.saving)

A_K for each cell such that, at the prices in state `d` (normally the
baseline in a scenario's first adoption year), an AI task costs exactly
(1 - saving) of the human cost per task. A scenario sets
`at_ak = anchor * (cost path relative to that year)`. Returns a Dict keyed by
(occupation, activity, region). The saving is exact at that state's prices and A_L:
if the scenario also changes A_L in that year, or prices move in the
scenario's own solve, the solved saving differs a little from c, and
electricity's share of AI's cost moves with relative prices. Report the
solved saving (ai_tasks_report) with the results.
"""
function ai_cost_anchor(at::AiTasks, mc, d; saving=at.saving)
    sv = saving isa AbstractDict ? saving : Dict("*" => Float64(saving))
    all(o -> haskey(sv, o) || haskey(sv, "*"), labour_endowments(mc)) ||
        error("a saving Dict needs an entry for every occupation or a \"*\" default")
    out = Dict{Tuple{String,String,String},Float64}()
    for (o, a, r) in _at_cells(mc)
        raw, human = _at_costs(at, mc, d, o, a, r)
        out[(o, a, r)] = raw / (_at_rhoc_val(get(sv, o, sv["*"]), at.theta, at.selection) * human)
    end
    return out
end

"""
    ai_eff_neutral_adj(base_states, anchor_year, year, o, a, r; share=1.0)

Multiplier on `at_ak` (AK_PATH=eff_neutral in scenarios/ai_economy/ai_model.jl)
that takes `share` of the baseline's labour efficiency growth (afe, which multiplies the occupation's
whole task bundle) between `anchor_year` and `year` off AI's efficiency, so that a
flat AI cost path (AK_GROWTH = 0) does not hand AI the human efficiency growth of
the baseline as a falling relative cost:

    (afe_base[o, a, r, year] / afe_base[o, a, r, anchor_year])^(-share)

1 where the baseline has no finite positive afe in either year.
"""
function ai_eff_neutral_adj(base_states, anchor_year::Int, year::Int, o, a, r; share::Float64=1.0)
    share == 0.0 && return 1.0
    a0 = _at_num(base_states[anchor_year]["afe"][o, a, r])
    a1 = _at_num(base_states[year]["afe"][o, a, r])
    (isfinite(a0) && a0 > 0 && isfinite(a1) && a1 > 0) || return 1.0
    return (a1 / a0)^(-share)
end

"""
Cells where AI is used (Γ > 0) but costs more per task than a person
(pk > w / A_L). Acemoglu and Restrepo's rule that AI does a task only when it
is cheaper would not hold there. With cost-driven adoption such cells keep a
small Γ by design (the tasks still cheaper by AI), so a flag there is expected.
Compares pk, the median task's cost; with selection the tasks AI does cost S pk.
"""
function ai_cost_flags(mc, d=mc.data)
    rows = NamedTuple[]
    for (o, a, r) in _at_cells(mc)
        Γ = _at_num(d["at_gamma"][o, a, r])
        Γ > 0 || continue
        human = _at_num(d["peb"][o, a, r]) * _at_num(d["tfe"][o, a, r]) / _at_num(d["at_al"][o, a, r])
        pk = _at_num(d["at_pk"][o, a, r])
        pk > human && push!(rows, (occupation=o, activity=a, region=r, gamma=Γ, ai_cost=pk, human_cost=human))
    end
    return rows
end

"""
Each year's change in human hours against the baseline, by occupation,
activity and region, split exactly (log points) as in Acemoglu and Restrepo
(2019) from L = qfe/A_L (1-Γ) (A_L pfe/w)^σ:

  scale         log(qfe / qfe^F): the occupation's task bundle demanded (productivity and sector mix)
  displacement  log((1-Γ) / (1-Γ^F)): tasks moved to AI (negative), or new human tasks (positive)
  price         σ log((pfe/w) / (pfe^F/w^F)): substitution as AI's cost and wages move
  augmentation  (σ-1) log(A_L / A_L^F)

The four add up to log(L / L^F). Also the AI share of the occupation's cost
and AI's cost saving per task, 1 - pk A_L / w. Per year only: never add these
up across years. This is the split for one cell's hours; the wage-bill split
by occupation, closer to Acemoglu and Restrepo's (2019) industry-level
decomposition, is ai_wagebill_report. New human tasks (reinstatement) are a
fall in Γ, so they show in the displacement term with a positive sign.
For dynamic runs (run_baseline!, run_policy!): a run_static! result has no
AI-task data in its reference state.
"""
function ai_tasks_report(at::AiTasks, mc, run::ModelRun)
    rows = NamedTuple[]
    σ = at.sigma
    lg(x) = log(_at_num(x))
    for y in sort(collect(keys(run.states)))
        d = run.states[y]
        haskey(d, "at_gamma") || continue
        F = run.baseline === nothing ? d : get(run.baseline.states, y, nothing)
        F === nothing && continue
        for (o, a, r) in _at_cells(mc)
            w(s) = _at_num(s["peb"][o, a, r]) * _at_num(s["tfe"][o, a, r])
            scale = lg(d["qfe"][o, a, r]) - lg(F["qfe"][o, a, r])
            disp = log(1 - _at_num(d["at_gamma"][o, a, r])) - log(1 - _at_num(F["at_gamma"][o, a, r]))
            price = σ * (lg(d["pfe"][o, a, r]) - log(w(d)) - lg(F["pfe"][o, a, r]) + log(w(F)))
            aug = (σ - 1) * (lg(d["at_al"][o, a, r]) - lg(F["at_al"][o, a, r]))
            total = lg(d["at_ql"][o, a, r]) - lg(F["at_ql"][o, a, r])
            share = _at_num(d["at_pk"][o, a, r]) * _at_num(d["at_qk"][o, a, r]) / (_at_num(d["pfe"][o, a, r]) * _at_num(d["qfe"][o, a, r]))
            # AI's cost saving per task this year: 1 - pk / (w / A_L); with selection,
            # the mean saving on the tasks AI does, 1 - S pk / (w / A_L).
            sav = 1 - _at_selfac(at, d, o, a, r; p=1.0) * _at_num(d["at_pk"][o, a, r]) * _at_num(d["at_al"][o, a, r]) / w(d)
            push!(rows, (year=y, region=r, activity=a, occupation=o, hours_logdev=total, scale=scale,
                displacement=disp, price=price, augmentation=aug, ai_cost_share=share, ai_saving=sav,
                gamma=_at_num(d["at_gamma"][o, a, r]), gamma_max=haskey(d, "at_gmax") ? _at_num(d["at_gmax"][o, a, r]) : NaN))
        end
    end
    return rows
end

"""
Each year's change in each occupation's wage bill against the baseline, by
region, summed over activities, split exactly (log points) after Acemoglu
and Restrepo (2019, section III). With V_a = pfe qfe the value of the
occupation's task bundle in activity a and θ_a = (1-Γ)(w/(A_L pfe))^(1-σ) the
labour share of that bundle (1-Γ at σ = 1), the wage bill is W = Σ_a θ_a V_a and

  scale         log(Σ V / Σ V^F): the occupation's task bundles in total (productivity effect)
  composition   log[(Σ θ^F V / Σ V) / (Σ θ^F V^F / Σ V^F)]: shift between activities
  displacement  log[Σ (1-Γ) ρ^F V / Σ (1-Γ^F) ρ^F V]: tasks moved to AI (negative) or new human tasks (positive)
  price         the rest, log[Σ θ V / Σ (1-Γ) ρ^F V], ρ = (w/(A_L pfe))^(1-σ): substitution and augmentation (0 at σ = 1)

The four add up to log(W / W^F). Per year only: never add these up across years.
For dynamic runs (run_baseline!, run_policy!): a run_static! result has no
AI-task data in its reference state.
"""
function ai_wagebill_report(at::AiTasks, mc, run::ModelRun)
    rows = NamedTuple[]
    σ = at.sigma
    cells = _at_cells(mc)
    for y in sort(collect(keys(run.states)))
        d = run.states[y]
        haskey(d, "at_gamma") || continue
        F = run.baseline === nothing ? d : get(run.baseline.states, y, nothing)
        F === nothing && continue
        groups = Dict{Tuple{String,String},Vector{String}}()
        foreach(((o, a, r),) -> push!(get!(groups, (o, r), String[]), a), cells)
        for ((o, r), as) in sort(collect(groups))
            V(s, a) = _at_num(s["pfe"][o, a, r]) * _at_num(s["qfe"][o, a, r])
            g(s, a) = 1 - _at_num(s["at_gamma"][o, a, r])
            ρ(s, a) = (_at_num(s["peb"][o, a, r]) * _at_num(s["tfe"][o, a, r]) / (_at_num(s["at_al"][o, a, r]) * _at_num(s["pfe"][o, a, r])))^(1 - σ)
            θ(s, a) = g(s, a) * ρ(s, a)
            SV, SVF = sum(V(d, a) for a in as), sum(V(F, a) for a in as)
            WF = sum(θ(F, a) * V(F, a) for a in as)
            W = sum(θ(d, a) * V(d, a) for a in as)
            mixF = sum(θ(F, a) * V(d, a) for a in as)
            dispd = sum(g(d, a) * ρ(F, a) * V(d, a) for a in as)
            scale = log(SV / SVF)
            comp = log((mixF / SV) / (WF / SVF))
            disp = log(dispd / mixF)
            price = log(W / dispd)
            push!(rows, (year=y, region=r, occupation=o, wagebill_logdev=log(W / WF), scale=scale,
                composition=comp, displacement=disp, price=price))
        end
    end
    return rows
end
