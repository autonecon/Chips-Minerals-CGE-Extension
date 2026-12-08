# Data side of the rare-earth block: a satellite with a nest for each buyer.
#
# `ree_split(hData, hParameters, hSets; ...)` takes the aggregated GTAP data (on a
# 16-sector map) and, in memory only, carves out
#   ree  rare earths (compounds and metals), out of chemicals (chm)
#   mag  NdFeB permanent magnets, out of metal products (fmp)
# as their own commodities and activities, and splits each main buyer `a` into a
# rare-earth-dependent part `a_re` and the rest `a`. The data files are not touched.
# The values come from the 23-region split base (inputs/derived/gtaprd_split_r23.csv,
# built outside the model), read from the split file (REE_SPLIT_FILE).
#
# Rows (who sells what to whom). Each moved value is taken out of the parent's cell
# for the same buyer or flow, at basic and purchaser prices in the same proportion,
# so taxes and margins keep the parent cell's ratios.
#   trade   the share of each chm (fmp) flow that is rare earths (magnets) in the
#           split base, on vxsb, vfob, vcif, vmsb and the margins vtwr
#   imports each region's rare-earth imports (the sum of the moved flows) shared
#           over its buyers in proportion to their imports in the split base
#   home    each buyer's home purchases from the split base
#   No move takes more than `cap` (0.98) of a parent cell; what does not fit is
#   logged (and for imports taken off the trade flows into that region, so imports
#   by source and by buyer still agree).
#   Buyers: the split base's 16-sector buyers; its magnet activity buys
#   inside fmp, its rare-earth activity inside chm; final demand is shared over
#   household, government and investment by their purchases of the parent.
# Columns (what each new activity buys).
#   ree, mag  the parent's cost structure, scaled to the good's output (each good's
#             output = its home sales + exports), on the assumption that the new
#             activity has its parent's cost structure; magnets then get the rare
#             earths the split base gives its magnet activity (rare-earth content), the rest of their
#             costs scaled so the column still balances, and fmp keeps the remainder.
#   fixed factor  natural resources (the activity's capacity) take the share
#             θ = σ / (σ + eta s) of value added, from the other factors in
#             proportion, so that supply responds to its price, other input prices
#             held, with elasticity `eta` at the parent's value-added elasticity σ
#             (rare earths 0.175: one-year 0.15-0.2 for neodymium and praseodymium,
#             Shojaeddini et al. 2025; magnets 0.3, assumed). With a Leontief top nest
#             (ESUBT = 0) that elasticity is σ (1 - θ) / (θ s), s value added's share of cost.
#   dependent split  for each buyer in `dep` (share φ, assumed), `a_re` takes all of
#             a's rare earths and magnets and φ of everything else; `a` keeps 1 - φ
#             of everything else. Both make a's commodity; the commodity is a CES of
#             the two with elasticity `sigma_out` (1 central). The core reads ESUBQ
#             inverted (e_pca and the calibration use 1/esubq), so esubq = 1/sigma_out.
#   feedstock (`feed`, good => k; empty by default)  each maker of a good in `feed`
#             buys that good itself as the material it starts from, worth
#             k × min(1, imports / output) of its output, taken from the region's
#             other firm buyers of the good; see the block before the capacity step.
# Parameters: ree and mag take σD 0.38 and σM 0.76 (year-one values, set with the
# split base; RareEarthNest moves σM over time) and the parent's other
# parameters; new activities take their parent activity's.
#
# Returns (hData, hParameters, hSets, log), new dictionaries; `log` holds the clips and
# the balance checks (largest change in any accounting identity, USD million).

const REE_SPLIT_FILE = "inputs/derived/gtaprd_split_r23.csv"
# dependent shares φ by buyer (assumed): the share of the
# sector's output whose making needs rare earths or magnets. Motor vehicles near one
# (motors and catalysts in almost every vehicle); electronics and electrical
# equipment half; refining half (cracking catalysts); machinery 0.3; the broad
# sectors 0.1. Alonso et al. (2023) give the uses; the shares are assumed.
const REE_DEP_DEFAULT = Dict("mvh" => 0.9, "elc" => 0.5, "eeq" => 0.5, "petro" => 0.5, "mach" => 0.3, "eint" => 0.1, "manuf" => 0.1)

_rs_num(x) = (x isa Number && isfinite(Float64(x))) ? Float64(x) : 0.0

function _rs_csv(path)
    lines = collect(eachline(path)); h = split(lines[1], ",")
    [Dict(zip(h, split(l, ","; keepempty=true))) for l in lines[2:end] if !isempty(strip(l))]
end

# Two-parent goods (concordance check: antimony oxides 2825.80, germanium
# oxide 2825.60 and tungstates/APT 2841.80 map to chemicals, the rest of those goods to nfm). A
# trade row whose buyer field names a sector other than the good's parent says that part of the
# flow comes out of that sector (e.g. "trade,w,chm,chn,kor,..."). The good is then carved in two
# parts, <g>__<P2> out of P2 and <g> out of its parent, and merged back into one good at the end
# of ree_split. Each region's use rows are shared between the parts by the region's import mix
# (imports) and by its exports' mix (home purchases and output). For files without such rows
# this step does nothing.
function _rs_twoparent(rows, goods)
    par = Dict(goods)
    extra = Pair{String,String}[]; merge = Dict{String,String}()
    out = rows
    for (g, P) in goods
        tr = [r for r in out if r["kind"] == "trade" && r["good"] == g]
        p2 = unique([r["buyer"] for r in tr if !(r["buyer"] in ("", P))])
        isempty(p2) && continue
        length(p2) == 1 || error("ree_split: $g's trade rows name more than one second parent: $(join(p2, ", "))")
        P2 = String(p2[1]); g2 = g * "__" * P2
        num(x) = isempty(x) ? 0.0 : parse(Float64, x)
        vin = Dict{String,Vector{Float64}}(); vout = Dict{String,Vector{Float64}}()
        for r in tr
            i = r["buyer"] == P2 ? 2 : 1; v = num(r["dom"])
            get!(vin, r["dst"], [0.0, 0.0])[i] += v; get!(vout, r["src"], [0.0, 0.0])[i] += v
        end
        ai(d) = haskey(vin, d) && sum(vin[d]) > 0 ? vin[d][2] / sum(vin[d]) : 0.0
        ad(d) = haskey(vout, d) && sum(vout[d]) > 0 ? vout[d][2] / sum(vout[d]) : 0.0
        new = empty(out)
        for r in out
            if r["good"] != g
                push!(new, r)
            elseif r["kind"] == "trade"
                q = copy(r)
                if r["buyer"] == P2
                    q["good"] = g2; q["buyer"] = ""
                end
                push!(new, q)
            elseif r["kind"] == "use"
                d = r["src"]; a = ai(d); h = ad(d)
                q1 = copy(r); q2 = copy(r); q2["good"] = g2
                q1["dom"] = string(num(r["dom"]) * (1 - h)); q2["dom"] = string(num(r["dom"]) * h)
                q1["imp"] = string(num(r["imp"]) * (1 - a)); q2["imp"] = string(num(r["imp"]) * a)
                push!(new, q1); push!(new, q2)
            elseif r["kind"] == "out"
                h = ad(r["src"])
                q1 = copy(r); q2 = copy(r); q2["good"] = g2
                q1["dom"] = string(num(r["dom"]) * (1 - h)); q2["dom"] = string(num(r["dom"]) * h)
                push!(new, q1); push!(new, q2)
            else
                push!(new, r)
            end
        end
        out = new
        push!(extra, g2 => P2); merge[g2] = g
    end
    out, extra, merge
end

# merge the part g2 of a two-parent good into g (all cells added), then drop g2
function _rs_merge!(D, C, A, g2, g, M)
    for k in _RS_CAR
        for e in names(D[k], 1), r in names(D[k], 3)
            D[k][e, g, r] += D[k][e, g2, r]
        end
    end
    for k in (_RS_MAKE..., _RS_FIRM...)
        x = D[k]
        for a in A, r in names(x, 3)
            x[g, a, r] += x[g2, a, r]
        end
        for c in C, r in names(x, 3)
            c == g2 && continue
            x[c, g, r] += x[c, g2, r]
        end
    end
    for k in _RS_FINAL, r in names(D[k], 2)
        D[k][g, r] += D[k][g2, r]
    end
    for k in _RS_TRADE, s in names(D[k], 2), d in names(D[k], 3)
        D[k][g, s, d] += D[k][g2, s, d]
    end
    for m in M, s in names(D["vtwr"], 3), d in names(D["vtwr"], 4)
        D["vtwr"][m, g, s, d] += D["vtwr"][m, g2, s, d]
    end
    Cn = [c for c in C if c != g2]; An = [a for a in A if a != g2]
    for k in _RS_CAR; D[k] = D[k][:, An, :]; end
    for k in (_RS_MAKE..., _RS_FIRM...); D[k] = D[k][Cn, An, :]; end
    for k in _RS_FINAL; D[k] = D[k][Cn, :]; end
    for k in _RS_TRADE; D[k] = D[k][Cn, :, :]; end
    D["vtwr"] = D["vtwr"][:, Cn, :, :]
    Cn, An
end

# a copy of `x` on new axes (missing cells 0)
function _rs_grow(x::NamedArray, axes::Vector{Vector{String}})
    y = NamedArray(zeros(Float64, length.(axes)...), Tuple(axes), Tuple(dimnames(x)))
    old = [string.(names(x, i)) for i in 1:ndims(x)]
    pos = [Dict(n => findfirst(==(n), axes[i]) for n in old[i]) for i in 1:ndims(x)]
    for I in CartesianIndices(x)
        J = CartesianIndex(ntuple(i -> pos[i][old[i][I[i]]], ndims(x)))
        y[J] = Float64(x[I])
    end
    y
end

const _RS_CAR = ("evfb", "evfp", "evos")                         # (endw, acts, reg)
const _RS_MAKE = ("makb", "maks")                                # (comm, acts, reg)
const _RS_FIRM = ("vdfb", "vdfp", "vmfb", "vmfp")                # (comm, acts, reg)
const _RS_FINAL = ("vdpb", "vdpp", "vmpb", "vmpp", "vdgb", "vdgp", "vmgb", "vmgp", "vdib", "vdip", "vmib", "vmip")   # (comm, reg)
const _RS_TRADE = ("vxsb", "vfob", "vcif", "vmsb")               # (comm, reg, reg)
const _RS_PAR_ACTS = ("esbc", "esbt", "esbv", "etrq")            # (acts, reg)
const _RS_PAR_COMM = ("esbd", "esbm", "esbq", "incp", "subp")    # (comm, reg)
# final agents: (home basic, home purchaser, import basic, import purchaser)
const _RS_AGENTS = Dict("priv" => ("vdpb", "vdpp", "vmpb", "vmpp"), "gov" => ("vdgb", "vdgp", "vmgb", "vmgp"), "inv" => ("vdib", "vdip", "vmib", "vmip"))

# The accounting identities, by cell, for the balance checks. Zero profit is summed
# over each family (a parent and the activities carved out of it), since a split
# shares any small imbalance the data already have between its parts.
_rs_family(a, par) = haskey(par, a) ? par[a] : replace(a, r"_re(_[a-z]+)?$" => "")
# dependent-part keys: "a" (one part a_re) or "a@grp" (optional: one of several
# parts of a, named a_re_grp, e.g. mvh@w -> mvh_re_w); _rs_twin gives the activity, _rs_depbase the parent
_rs_depbase(k) = String(first(split(k, "@")))
_rs_twin(k) = occursin("@", k) ? _rs_depbase(k) * "_re_" * String(last(split(k, "@"))) : k * "_re"
function _rs_identities(D, C, A, R, M, par)
    out = Dict{String,Float64}()
    for c in C, r in R
        sales = sum(D["vdfb"][c, a, r] for a in A) + D["vdpb"][c, r] + D["vdgb"][c, r] + D["vdib"][c, r] +
                sum(D["vxsb"][c, r, d] for d in R) + (c in M ? D["vst"][c, r] : 0.0)
        out["supply $c $r"] = sum(D["makb"][c, a, r] for a in A) - sales
        imp = sum(D["vmfb"][c, a, r] for a in A) + D["vmpb"][c, r] + D["vmgb"][c, r] + D["vmib"][c, r]
        out["imports $c $r"] = imp - sum(D["vmsb"][c, s, r] for s in R)
    end
    for a in A, r in R
        cost = sum(D["vdfp"][c, a, r] + D["vmfp"][c, a, r] for c in C) + sum(D["evfp"][:, a, r])
        k = "profit $(_rs_family(a, par)) $r"
        out[k] = get(out, k, 0.0) + cost - sum(D["maks"][c, a, r] for c in C)
    end
    out
end

# The goods carved out, as good => parent sector, in the order they are carved. Any
# list works: each good's rows in `file` are its own (kind, good, ...); a good whose
# parent is chm counts as a rare earth (its magnet makers' purchases set the magnet
# rare-earth content); "mag" is the magnet good. The default is the two goods above.
const REE_GOODS_DEFAULT = ["ree" => "chm", "mag" => "fmp"]
# supply elasticity of each good's capacity: magnets 0.3, any rare earth 0.175; chips
# 0.175 too (assumed: chips take the rare-earth value)
_rs_eta(g) = g == "mag" ? 0.3 : 0.175

function ree_split(hData, hParameters, hSets; file=REE_SPLIT_FILE, dep=REE_DEP_DEFAULT, cap=0.98,
                   goods=REE_GOODS_DEFAULT, eta=Dict(g => _rs_eta(g) for (g, _) in goods), sigma_out=1.0, sigmaD=0.38, sigmaM=0.76,
                   feed=Dict{String,Float64}(), feed_pool=0.5, feed_floor=0.03, feed_v2=false, firm_floor=0.0, free=String[], chip_own=false, reroute=false, tools_cost=false, cell_swap=false, cost_v2=false, cost_fill="table", dep_take=Dict{String,Vector{String}}())
    C0 = string.(collect(hSets["comm"])); A0 = string.(collect(hSets["acts"])); R = string.(collect(hSets["reg"]))
    M = string.(collect(hSets["marg"])); E = string.(collect(hSets["endw"]))
    C0 == A0 || error("ree_split expects one activity per commodity, with the same names")
    goods = Pair{String,String}[String(g) => String(P) for (g, P) in goods]
    par = Dict(goods)
    (all(in(C0), last.(goods)) && all(in(A0), _rs_depbase.(keys(dep)))) || error("ree_split needs $(join(unique(last.(goods)), ", ")) and the dependent buyers $(join(keys(dep), ", ")) as sectors (the 16-sector map of the split file)")
    (allunique(first.(goods)) && !any(in(C0), first.(goods))) || error("ree_split: the new goods must be distinct and new")
    all(in(keys(eta)), first.(goods)) || error("ree_split: eta needs a value for each good")
    # two-parent goods (see _rs_twoparent): their second part is carved as its own good, merged at the end
    rows_all, tp_extra, tp_merge = _rs_twoparent(_rs_csv(file), goods)
    if !isempty(tp_extra)
        all(p -> last(p) in C0, tp_extra) || error("ree_split: a second parent is not a sector: $(join(last.(tp_extra), ", "))")
        eta = merge(Dict(eta), Dict(g2 => eta[g] for (g2, g) in tp_merge))
        free = [free; [g2 for (g2, g) in tp_merge if g in free]]
        goods = reduce(vcat, [[gp; [e for e in tp_extra if tp_merge[first(e)] == first(gp)]] for gp in goods])
        par = Dict(goods)
    end
    # the rare earths (magnet content); cathode materials (cam, REE_SPLIT=crit) also come
    # out of chm but are not magnet content
    reg = [g for (g, P) in goods if P == "chm" && startswith(g, "ree")]
    # measured content: maker => the carved-out materials whose purchases by it the
    # split file gives (use rows with that maker as buyer); its column takes them and is
    # rescaled, as for magnets. Magnets buy rare earths; lithium-ion cells of 300 Wh/kg
    # or more (bat, REE_SPLIT=crit) buy graphite anode material (their nickel cathode
    # comes from chemicals, which buy the precursors in cam).
    cmap = Dict{String,Vector{String}}()
    "mag" in first.(goods) && !isempty(reg) && (cmap["mag"] = reg)
    "bat" in first.(goods) && "gra" in first.(goods) && (cmap["bat"] = ["gra"])
    # chips (icl logic, icm memory, ica advanced logic with CHIP_ADV, out of elc; used by the combined minerals, chips and AI runs, scenarios/ai_ci_link/run_link.jl):
    # a chip maker's content is every other carved-out good the split file has it buy
    # (rare earths, magnets, gallium, the other chip), so what chip makers buy is the
    # data's, not the electronics average
    let carved = Set(first.(goods)), rows0 = rows_all
        for (g, P) in goods
            g in ("icl", "icm", "ica") || continue
            P == "elc" || error("ree_split: chips ($g) come out of elc, not $P")
            # chip_own=true (CHIP_OWNUSE): the maker's own type counts too, so
            # its own-type purchases are the file's, not the electronics average (default
            # false: own type at the parent's average)
            cmap[g] = sort(unique([r["good"] for r in rows0 if r["kind"] == "use" && r["buyer"] == g && (chip_own || r["good"] != g) && r["good"] in carved]))
        end
        # toolmakers (tol, TOOLS_SPLIT; CHIP_YW): when the split file has use rows with
        # tol as buyer (yttrium, in split files that carry it), those goods are tol's measured
        # content; with no such rows tol keeps machinery's average
        if "tol" in carved
            tc = sort(unique([r["good"] for r in rows0 if r["kind"] == "use" && r["buyer"] == "tol" && r["good"] in carved && r["good"] != "tol"]))
            isempty(tc) || (cmap["tol"] = tc)
        end
    end
    iscontent(a, c) = c in get(cmap, a, String[])
    "natres" in E || error("ree_split needs a natres endowment")
    all(in(first.(goods)), keys(feed)) || error("ree_split: feed names goods not carved out: $(join(setdiff(keys(feed), first.(goods)), ", "))")
    all(0 <= k < 1 for k in values(feed)) || error("ree_split: feedstock shares k must be in [0, 1)")
    (0 < feed_pool < 1 && 0 < feed_floor < 1) || error("ree_split: feed_pool and feed_floor must be in (0, 1)")
    sigma_out > 0 || error("sigma_out must be positive")
    all(0 < φ < 1 for φ in values(dep)) || error("dependent shares must be between 0 and 1")
    depacts = sort(collect(keys(dep)))
    all(k -> occursin(r"^[a-z_]+(@[a-z]+)?$", k), depacts) || error("ree_split: dependent keys are a or a@grp (lower case)")
    for b in unique(_rs_depbase.(depacts))
        sum(dep[k] for k in depacts if _rs_depbase(k) == b) < 1 || error("ree_split: the dependent shares of $b sum to 1 or more")
    end
    C = [C0; first.(goods)]
    A = [A0; first.(goods); _rs_twin.(depacts)]
    D = Dict{String,Any}()
    for (k, x) in hData
        D[k] = if k in _RS_CAR
            _rs_grow(x, [E, A, R])
        elseif k in _RS_MAKE || k in _RS_FIRM
            _rs_grow(x, [C, A, R])
        elseif k in _RS_FINAL
            _rs_grow(x, [C, R])
        elseif k in _RS_TRADE
            _rs_grow(x, [C, R, R])
        elseif k == "vtwr"
            _rs_grow(x, [M, C, R, R])
        else
            deepcopy(x)
        end
    end
    before = _rs_identities(D, C, A, R, M, par)
    rows = rows_all
    log = NamedTuple[]
    note!(what, good, where, value) = push!(log, (; what, good, where, value))
    magpart = Dict{Tuple{String,String,Bool,String},Float64}()  # (maker, region, imported, good) => basic value of a content material the maker buys
    # ---- rows ----
    for (g, P) in goods
        use = [r for r in rows if r["kind"] == "use" && r["good"] == g]
        T = Dict((r["src"], r["dst"]) => parse(Float64, r["dom"]) for r in rows if r["kind"] == "trade" && r["good"] == g)
        for (s, d) in keys(T)
            (s in R && d in R) || error("$file: unknown region in trade row $s, $d")
        end
        # trade shares θ of each parent flow
        θ = Dict{Tuple{String,String},Float64}()
        excess = Dict{String,Float64}()
        for ((s, d), v) in T
            p = D["vxsb"][P, s, d]
            if p > 0
                θ[(s, d)] = min(cap, v / p)
                v / p > cap && note!("trade share clipped", g, "$s>$d", v / p)
                v / p > cap && (excess[d] = get(excess, d, 0.0) + v - cap * p)
            else
                note!("trade with no parent flow", g, "$s>$d", v)
            end
        end
        # reroute (off by default): a route clipped at `cap` of
        # its parent flow (a hub's re-exports above the parent's flow, e.g. tools Singapore >
        # Taiwan) sends its excess to the importer's other routes of the good in proportion to
        # their file trade, each again at most `cap` of its parent flow, so the importer's total
        # imports of the good are kept; what no route can take is logged
        if reroute
            for (d, E) in sort(collect(excess))
                left = E
                for _ in 1:20
                    left > 1e-9 * E || break
                    open_ = [(s, d_) for ((s, d_), t) in θ if d_ == d && s != d && t < cap - 1e-12 && T[(s, d_)] > 0]
                    isempty(open_) && break
                    W = sum(T[k] for k in open_); pass = left
                    for k in open_
                        p = D["vxsb"][P, k...]
                        add = min(pass * T[k] / W, (cap - θ[k]) * p)
                        θ[k] += add / p; left -= add
                    end
                end
                note!("trade share clipped: excess rerouted to the importer's other routes (USD m)", g, d, E - left)
                left > 1e-9 * E && note!("trade share clipped: excess no route could take (USD m short)", g, d, left)
            end
        end
        # buyer cells: (agent kind, name) => list of (b key, p key, index) for home and imports
        function cells(u, r, imported)
            if u == "fd"
                return [(imported ? ks[3] : ks[1], imported ? ks[4] : ks[2], (P, r)) for (_, ks) in sort(collect(_RS_AGENTS))]
            end
            # one final agent alone (chipmaking tools: capital goods bought by
            # investment, "inv"; buyer names "priv", "gov", "inv")
            if haskey(_RS_AGENTS, u)
                ks = _RS_AGENTS[u]
                return [(imported ? ks[3] : ks[1], imported ? ks[4] : ks[2], (P, r))]
            end
            # the split base's own activities buy inside their parents
            a = haskey(par, u) ? par[u] : u == "mag" ? "fmp" : u == "ree" ? "chm" : u
            a in A0 || error("$file: unknown buyer $u")
            return [(imported ? "vmfb" : "vdfb", imported ? "vmfp" : "vdfp", (P, a, r))]
        end
        moved = Dict{Tuple{String,Tuple},Float64}()       # (b key, index) => basic value moved so far
        room(bk, idx) = cap * D[bk][idx...] - get(moved, (bk, idx), 0.0)
        function place!(u, r, imported, x)
            cs = cells(u, r, imported)
            tot = sum(D[bk][idx...] for (bk, _, idx) in cs)
            got = 0.0
            for (bk, pk, idx) in cs
                share = tot > 0 ? D[bk][idx...] / tot : 1 / length(cs)
                y = min(x * share, max(room(bk, idx), 0.0))
                moved[(bk, idx)] = get(moved, (bk, idx), 0.0) + y; got += y
            end
            iscontent(u, g) && (magpart[(u, r, imported, g)] = get(magpart, (u, r, imported, g), 0.0) + got)
            return got
        end
        # cell_swap (off by default): a firm buyer whose
        # imported-parent cell cannot hold the file's imports of g (Japan's magnet makers' rare
        # earths inside fabricated metals' imported chemicals) gets imported parent from another
        # buyer of the region, in exchange for the same basic value of its home parent. Donors are
        # the region's other buyers of imported P with room to spare after their own share of g,
        # most spare first, each giving at most 10% of what is left of its imported cell (after
        # earlier goods' carving). Basic values move 1:1, so every
        # market total is kept. The receiver's slice carries its home purchaser/basic ratio and the
        # donor's its import ratio, so both columns at purchaser prices and the region's total tax
        # are kept to rounding; only the cells' tax rates blend (logged). The receiver's home cell
        # keeps room for the home purchases already placed.
        function swap!(u, r, need, spare)
            (u == "fd" || haskey(_RS_AGENTS, u)) && return 0.0
            a = cells(u, r, true)[1][3][2]
            S = need / cap; done_ = 0.0
            hfree = D["vdfb"][P, a, r] - get(moved, ("vdfb", (P, a, r)), 0.0) / cap
            S < hfree || note!("cell swap: the buyer's home cell has no more room (USD m basic short)", g, "$u $r", S - max(hfree, 0.0))
            S = min(S, max(hfree, 0.0))
            S > 1e-9 || return 0.0
            dn = sort([d for d in A0 if d != a && D["vmfb"][P, d, r] > 0 && get(spare, d, 0.0) > 1e-9]; by=d -> -spare[d])
            for d in dn
                left = S - done_; left > 1e-9 || break
                y = min(left, 0.1 * D["vmfb"][P, d, r], spare[d]); spare[d] -= y
                ra = D["vdfb"][P, a, r] > 0 ? D["vdfp"][P, a, r] / D["vdfb"][P, a, r] : 1.0
                rd = D["vmfp"][P, d, r] / D["vmfb"][P, d, r]
                ta0 = D["vmfp"][P, a, r] / max(D["vmfb"][P, a, r], 1e-12); td0 = D["vdfb"][P, d, r] > 0 ? D["vdfp"][P, d, r] / D["vdfb"][P, d, r] : NaN
                chk() = (sum(D["vdfb"][P, x, r] for x in A), sum(D["vmfb"][P, x, r] for x in A),
                         sum(D[k][c, a, r] for k in ("vdfp", "vmfp") for c in C), sum(D[k][c, d, r] for k in ("vdfp", "vmfp") for c in C),
                         sum(D[kp][P, x, r] - D[kb][P, x, r] for x in A for (kb, kp) in (("vdfb", "vdfp"), ("vmfb", "vmfp"))))
                c0 = chk()
                D["vmfb"][P, a, r] += y; D["vmfp"][P, a, r] += y * ra; D["vdfb"][P, a, r] -= y; D["vdfp"][P, a, r] -= y * ra
                D["vdfb"][P, d, r] += y; D["vdfp"][P, d, r] += y * rd; D["vmfb"][P, d, r] -= y; D["vmfp"][P, d, r] -= y * rd
                note!("cell swap: imported $P moved to the buyer for home $P (USD m basic; the donor's $P purchases $(round(D["vdfb"][P, d, r] + D["vmfb"][P, d, r], digits=1)), the buyer's imported $P cell before $(round(D["vmfb"][P, a, r] - y, digits=1)))", g, "$u $r $a<-$d", y)
                note!("cell swap check: largest change in $P home market, import market, $a and $d columns at purchaser prices, $P tax (USD m; 0 = kept): " * join((string(round(x1 - x0; sigdigits=3)) for (x0, x1) in zip(c0, chk())), ", "), g, "$u $r $a<-$d", maximum(abs.(collect(chk()) .- collect(c0))))
                note!("cell swap: purchaser/basic of $a imported $P, before $(round(ta0, digits=4)) after $(round(D["vmfp"][P, a, r] / D["vmfb"][P, a, r], digits=4)); $d home $P before $(round(td0, digits=4)) after $(round(D["vdfp"][P, d, r] / D["vdfb"][P, d, r], digits=4))", g, "$u $r $a<-$d", y)
                done_ += y
            end
            done_ < S * (1 - 1e-9) && note!("cell swap: short of donors or home room (USD m basic)", g, "$u $r", S - done_)
            return done_ * cap
        end
        for r in R
            ur = [x for x in use if x["src"] == r]
            # home purchases (chip_own: the chip makers' measured purchases first, so that where
            # the parent's cell cannot hold the file's home purchases the clip falls on the
            # parent's own row, which shares the cell, not on the measured content)
            for x in (chip_own ? sort(ur; by=x -> !(x["buyer"] in ("icl", "icm", "ica") && iscontent(x["buyer"], g)), alg=MergeSort) : ur)
                v = parse(Float64, x["dom"]); v > 0 || continue
                got = place!(x["buyer"], r, false, v)
                got < v * (1 - 1e-9) && note!("home purchase clipped", g, "$(x["buyer"]) $r", v - got)
            end
            # households must buy a little of every good (the CDE calibration takes logs):
            # where the base has none, a token 1e-6 of their home purchases of the parent
            # (USD m; logged)
            if get(moved, ("vdpb", (P, r)), 0.0) <= 0 && D["vdpb"][P, r] > 0
                moved[("vdpb", (P, r))] = 1e-6 * D["vdpb"][P, r]
                note!("token household purchase", g, r, 1e-6 * D["vdpb"][P, r])
            end
            # imports: what the moved flows bring in, shared by the base's import weights
            Mr = sum((θ[(s, r)] * D["vmsb"][P, s, r] for s in R if haskey(θ, (s, r))); init=0.0)
            Mr > 0 || continue
            w = Dict(x["buyer"] => parse(Float64, x["imp"]) for x in ur if parse(Float64, x["imp"]) > 0)
            if isempty(w)
                note!("imports with no buyer in the base: spread by parent imports", g, r, Mr)
                w = Dict(a => D["vmfb"][P, a, r] for a in A0 if D["vmfb"][P, a, r] > 0)
                fd = sum(D[ks[3]][P, r] for ks in values(_RS_AGENTS)); fd > 0 && (w["fd"] = fd)
            end
            left = Mr; open_ = Set(keys(w))
            # cell_swap: before placing, each firm cell's share of Mr (by the file's weights) against
            # its room; a short cell gets imported parent from cells with room to spare after their
            # own share (spare = cap x cell - their share - what earlier goods already moved)
            if cell_swap
                wsum = sum(values(w)); tg = Dict{String,Float64}()
                for (u_, x_) in w
                    (u_ == "fd" || haskey(_RS_AGENTS, u_)) && continue
                    a_ = cells(u_, r, true)[1][3][2]; tg[a_] = get(tg, a_, 0.0) + Mr * x_ / wsum
                end
                spare = Dict(d => room("vmfb", (P, d, r)) - get(tg, d, 0.0) for d in A0 if D["vmfb"][P, d, r] > 0)
                for (a_, t_) in sort(collect(tg); by=x -> x[2] - room("vmfb", (P, x[1], r)), rev=true)
                    sh = t_ - room("vmfb", (P, a_, r))
                    sh > 1e-9 * Mr || continue
                    spare[a_] = 0.0
                    swap!(a_, r, sh, spare)
                end
            end
            for _ in 1:10
                (left > 1e-9 * Mr && !isempty(open_)) || break
                ws = sum(w[u] for u in open_); pass = left
                for u in collect(open_)
                    want = pass * w[u] / ws
                    got = place!(u, r, true, want)
                    got < want * (1 - 1e-9) && delete!(open_, u)
                    left -= got
                end
            end
            if left > 1e-9 * Mr
                # imports that do not fit their buyers come off the flows into r
                f = 1 - left / Mr
                note!("imports clipped: flows into the region scaled", g, r, left)
                for s in R
                    haskey(θ, (s, r)) && (θ[(s, r)] *= f)
                end
            end
        end
        # apply the moves: buyers' cells, at basic and purchaser prices in proportion
        for ((bk, idx), x) in moved
            x > 0 || continue
            pk = replace(bk, r"b$" => "p")
            f = x / D[bk][idx...]
            gi = (g, idx[2:end]...)
            for k in (bk, pk)
                v = f * D[k][idx...]
                D[k][gi...] += v; D[k][idx...] -= v
            end
        end
        # trade flows and their margins
        for ((s, d), t) in θ
            for k in _RS_TRADE
                v = t * D[k][P, s, d]; D[k][g, s, d] += v; D[k][P, s, d] -= v
            end
            for m in M
                v = t * D["vtwr"][m, P, s, d]; D["vtwr"][m, g, s, d] += v; D["vtwr"][m, P, s, d] -= v
            end
        end
        # output = home sales + exports; out of the parent activity's make
        for r in R
            O = sum(D["vdfb"][g, a, r] for a in A) + D["vdpb"][g, r] + D["vdgb"][g, r] + D["vdib"][g, r] + sum(D["vxsb"][g, r, d] for d in R)
            O > 0 || continue
            Pa = P
            O < cap * D["makb"][P, Pa, r] || error("ree_split: $g output above $cap of $P output in $r")
            sh = O / D["makb"][P, Pa, r]
            # column: the parent's cost structure scaled by sh (the new activity has its parent's cost structure)
            for k in (_RS_FIRM..., _RS_CAR..., _RS_MAKE...)
                for i in (k in _RS_CAR ? E : C)
                    v = sh * D[k][i, Pa, r]; D[k][i, g, r] += v; D[k][i, Pa, r] -= v
                end
            end
            # the activity makes its own good, not the parent's
            for k in _RS_MAKE
                D[k][g, g, r] = D[k][P, g, r]; D[k][P, g, r] = 0.0
            end
        end
    end
    # measured content (magnets' rare earths; with crit, cells' anode and cathode
    # material): the maker's column takes the materials its makers bought in the base
    # (inside the parent's purchases, now shared between parent and maker by the
    # column split); the rest of its costs are scaled so it still balances, and the
    # parent keeps the remainder of both
    for (m, mats) in sort(collect(cmap)), r in R
        pm = par[m]
        D["makb"][m, m, r] > 0 || continue
        target = sum(D["maks"][c, m, r] for c in C)
        Xp = 0.0
        for e in mats, (imported, bk, pk) in ((false, "vdfb", "vdfp"), (true, "vmfb", "vmfp"))
            tb = D[bk][e, pm, r] + D[bk][e, m, r]
            tb > 0 || continue
            ρ = (D[pk][e, pm, r] + D[pk][e, m, r]) / tb
            X = min(get(magpart, (m, r, imported, e), 0.0), tb)
            D[bk][e, m, r] = X; D[bk][e, pm, r] = tb - X
            D[pk][e, m, r] = X * ρ; D[pk][e, pm, r] = (tb - X) * ρ
            Xp += X * ρ
        end
        other = sum(D["vdfp"][c, m, r] + D["vmfp"][c, m, r] for c in C if !(c in mats)) + sum(D["evfp"][:, m, r])
        f = (target - Xp) / other
        sh = D["makb"][m, m, r] / (D["makb"][m, m, r] + D["makb"][pm, pm, r])
        (0 < f < 1 / sh) || error("ree_split: $m column cannot balance in $r (factor $f)")
        note!(m == "mag" ? "magnet rare-earth share of cost" : "content share of cost", m, r, Xp / target)
        if chip_own && f > 1
            # chip_own (CHIP_OWNUSE): with the cross-type chips gone the measured
            # content is small, so the maker's other costs grow (f > 1) and come out of the
            # parent's cells; where the parent's cell is thin (Korea's electronics buys
            # little imported electronics once chips are carved out) a uniform factor would
            # leave it negative. Each cell group (a good bought at home, the same imported,
            # a factor) gives at most 97% of the parent's purchaser value; what a clipped
            # group cannot give is taken from the others in proportion to the maker's
            # cells. The same as the uniform factor wherever no group clips.
            grps = [[(("vdfb", "vdfp"), c) for c in C if !(c in mats)]; [(("vmfb", "vmfp"), c) for c in C if !(c in mats)]; [(("evfb", "evfp", "evos"), e) for e in E]]
            pval(ks, i, a) = D[ks[2]][i, a, r]
            need = (f - 1) * other
            φ = Dict{Any,Float64}(); open_ = Set(gi for gi in grps if pval(gi[1], gi[2], m) > 0)
            for _ in 1:100
                left = need - sum((φ[gi] * pval(gi[1], gi[2], m) for gi in keys(φ) if !(gi in open_)); init=0.0)
                base = sum((pval(gi[1], gi[2], m) for gi in open_); init=0.0)
                base > 0 || error("ree_split: $m column cannot take its other costs from $pm in $r")
                φo = left / base; clipped = false
                for gi in collect(open_)
                    lim = 0.97 * pval(gi[1], gi[2], pm) / pval(gi[1], gi[2], m)
                    if φo > lim
                        φ[gi] = max(lim, 0.0); delete!(open_, gi); clipped = true
                    else
                        φ[gi] = φo
                    end
                end
                clipped || break
            end
            got = sum((φ[gi] * pval(gi[1], gi[2], m) for gi in keys(φ)); init=0.0)
            abs(got - need) <= 1e-9 * max(need, 1.0) || error("ree_split: $m column cannot take its other costs from $pm in $r")
            any(φ[gi] < f - 1 - 1e-12 for gi in keys(φ)) && note!("own use: parent cells clipped at 97%", m, "$pm $r", need)
            for (gi, φg) in φ, k in gi[1]
                v = φg * D[k][gi[2], m, r]; D[k][gi[2], m, r] += v; D[k][gi[2], pm, r] -= v
            end
        else
        for k in (_RS_FIRM..., _RS_CAR...)
            for i in (k in _RS_CAR ? E : C)
                (k in _RS_FIRM && i in mats) && continue
                v = (1 - f) * D[k][i, m, r]; D[k][i, m, r] -= v; D[k][i, pm, r] += v
            end
        end
        end
    end
    # chip makers' cost structure. The step above gives each chip maker (icl, icm, ica) its
    # parent's (elc) column scaled down (the new activity has its parent's cost structure)
    # and rescaled around its measured content, so it buys home electronics at
    # electronics' own rate (38-39% of cost) with electronics' value added (17.5%). A split
    # file with "cost" rows (kind=cost, good=__chipcost, buyer=<group>, src=<region>,
    # dom=<share>; built outside the model from national input-output tables) gives, by region, the shares of
    # a semiconductor industry's costs outside its own commodity, from national tables, in nine
    # groups: elc, chm, bas (metals, minerals, glass, paper), mac (machinery, electrical
    # equipment, vehicles), nrg, oth (other goods), svc, lab, cap. Each maker's cells outside its
    # measured content and the carved goods are re-mixed to those shares, keeping the column's
    # total at purchaser prices. Within a group the cells take the mix of the maker and parent
    # combined (home and imported, each labour type); basic and purchaser values (evos for
    # factors) move together at the combined cell's ratio, and the parent takes what the maker
    # gives up or gets, so every cell's total over maker and parent, every column's total and
    # every market keep their totals. The maker holds at most 97% of a group over maker and parent,
    # and the parent keeps at least half of what it had in each group (assumed); what a
    # clipped group cannot take goes to the others in proportion (logged). Land and natural
    # resources stay as they are. Files without cost rows skip this step.
    # Toolmakers (tools_cost=true, setting TOOLS_COST=1, off
    # by default): rows good=__tolcost re-mix the toolmakers' (tol) column, carved from machinery,
    # the same way, from semiconductor-machinery columns (BEA 2017 333242, Japan 2015 3017-01; other
    # regions the mean of the two, assumed). Without tools_cost the __tolcost rows are ignored.
    for (tag, makers, what) in (("__chipcost", ("icl", "icm", "ica"), "chip cost"), ("__tolcost", ("tol",), "tools cost"))
    tag == "__tolcost" && !tools_cost && continue
    let costrows = [x for x in rows if x["kind"] == "cost" && x["good"] == tag]
        if !isempty(costrows)
            CG = ("elc", "chm", "bas", "mac", "nrg", "oth", "svc", "lab", "cap")
            shr = Dict{String,Dict{String,Float64}}()
            for x in costrows
                x["buyer"] in CG || error("$file: unknown cost group $(x["buyer"])")
                get!(shr, x["src"], Dict{String,Float64}())[x["buyer"]] = parse(Float64, x["dom"])
            end
            for r in R
                haskey(shr, r) || error("$file: no cost rows for $r")
                s = shr[r]; length(s) == length(CG) || error("$file: $r needs all nine cost groups")
                (all(v -> v >= 0, values(s)) && abs(sum(values(s)) - 1) < 1e-6) || error("$file: $r cost shares must be >= 0 and sum to 1")
            end
            gmap = Dict("elc" => "elc", "ict" => "svc", "chm" => "chm", "nfm" => "bas", "fmp" => "bas", "eint" => "bas",
                        "mach" => "mac", "eeq" => "mac", "mvh" => "mac", "ely" => "nrg", "gas" => "nrg", "oil" => "nrg",
                        "petro" => "nrg", "coal" => "nrg", "agri" => "oth", "manuf" => "oth", "con" => "svc", "trd" => "svc",
                        "transport" => "svc", "fin" => "svc", "prof_bus" => "svc", "realestate" => "svc", "oth_svc" => "svc",
                        "public" => "svc")
            carvedset = Set(first.(goods))
            efix = Set(["land", "natres"])
            egrp(e) = startswith(e, "cap") ? "cap" : "lab"
            # the parent's group values before any maker is re-mixed (its floor is half of these)
            cgrp(c) = (b = replace(c, r"_re(_[a-z]+)?$" => ""); haskey(gmap, b) ? gmap[b] : error("ree_split $what: no group for commodity $c"))
            p0 = Dict{Tuple{String,String},Float64}()
            for pm0 in unique([par[m] for m in makers if haskey(par, m)]), r in R, g in CG
                p0[(pm0 * " " * r, g)] = (g in ("lab", "cap") ? sum((D["evfp"][e, pm0, r] for e in E if !(e in efix) && egrp(e) == g); init=0.0) :
                    sum((D["vdfp"][c, pm0, r] + D["vmfp"][c, pm0, r] for c in C if !(c in carvedset) && cgrp(c) == g); init=0.0))
            end
            # cost_v2 (setting CHIP_COST_V2=1, off by default): the chip makers are placed jointly.
            # The default loop further below places icl, icm, ica one after another, so the first
            # maker can take all the capital the parent-keeps-half rule leaves, and a clipped group's
            # shortfall spills into the other groups, labour included. The joint placement, per
            # region: every maker m wants its table column, tgt[m][g] = T_m s_g; the makers together
            # may hold at most
            # L_g = min(97% of the group over parent and makers, the group less half the parent's own)
            # (never less than they hold now). A short group (summed wants above L_g) sits at L_g, shared
            # in proportion to the wants; the shortfall goes to the non-factor groups with room in the
            # table's proportions, electronics last, each up to its limit (cost_fill); labour and capital
            # are never lifted above the table unless no other group has room (printed). Within a group
            # the cells take the combined mix of parent and makers, as in the default loop, so every
            # cell's total over parent and makers, every column total and every market keep their
            # totals. Toolmakers (one maker) always use the default loop. cost_gate! (split_gate.jl)
            # checks the result.
            if cost_v2 && tag == "__chipcost"
                for r in R
                    cvms = [m for m in makers if m in carvedset && haskey(par, m) && D["makb"][m, m, r] > 0]
                    isempty(cvms) && continue
                    cvpm = par[cvms[1]]; all(par[m] == cvpm for m in cvms) || error("ree_split $what v2: makers with different parents in $r")
                    cvcells = Tuple{Tuple,String,String}[]
                    for c in C
                        c in carvedset && continue
                        any(c in Set(get(cmap, m, String[])) for m in cvms) && error("ree_split $what v2: measured content $c outside the carved goods")
                        cvb = replace(c, r"_re(_[a-z]+)?$" => "")
                        haskey(gmap, cvb) || error("ree_split $what: no group for commodity $c")
                        push!(cvcells, (("vdfb", "vdfp"), c, gmap[cvb])); push!(cvcells, (("vmfb", "vmfp"), c, gmap[cvb]))
                    end
                    for e in E
                        e in efix && continue
                        push!(cvcells, (("evfb", "evfp", "evos"), e, egrp(e)))
                    end
                    cvpv(ks, i, a) = D[ks[2]][i, a, r]
                    cvT = Dict(m => sum(cvpv(ks, i, m) for (ks, i, _) in cvcells) for m in cvms)
                    cvcur = Dict(m => Dict(g => sum((cvpv(ks, i, m) for (ks, i, gg) in cvcells if gg == g); init=0.0) for g in CG) for m in cvms)
                    cvcomb = Dict((ks, i) => cvpv(ks, i, cvpm) + sum(cvpv(ks, i, m) for m in cvms) for (ks, i, _) in cvcells)
                    cvA = Dict(g => sum((cvcomb[(ks, i)] for (ks, i, gg) in cvcells if gg == g); init=0.0) for g in CG)
                    cvlive = [g for g in CG if cvA[g] > 0 && shr[r][g] > 0]
                    cvsl = sum(shr[r][g] for g in cvlive)
                    cvtgt = Dict(m => Dict(g => (g in cvlive ? cvT[m] * shr[r][g] / cvsl : 0.0) for g in CG) for m in cvms)
                    cvscur = Dict(g => sum(cvcur[m][g] for m in cvms) for g in CG); cvstgt = Dict(g => sum(cvtgt[m][g] for m in cvms) for g in CG)
                    cvL = Dict(g => max(cvscur[g], max(0.0, min(0.97 * cvA[g], cvA[g] - 0.5 * p0[(cvpm * " " * r, g)]))) for g in CG)
                    # a short group sits at its limit, shared between the makers in
                    # proportion to their table wants; the makers' shortfall is spread over the non-factor
                    # groups with room, in the table's proportions, electronics last (cost_fill), each capped at its limit; labour and capital are never lifted above the table
                    # unless no non-factor group has room left (then the rest goes to the factors with room,
                    # in the same way, and is printed). Every group stays within its limit.
                    cvshort = [g for g in CG if cvstgt[g] > cvL[g] * (1 + 1e-12)]
                    for g in cvshort
                        note!("$what v2: group short (makers' table want, limit, pool over parent and makers, makers now, parent before; USD m)", g, r, (cvstgt[g], cvL[g], cvA[g], cvscur[g], p0[(cvpm * " " * r, g)]))
                    end
                    cvx = Dict(m => Dict(g => (g in cvshort ? cvtgt[m][g] * cvL[g] / cvstgt[g] : cvtgt[m][g]) for g in CG) for m in cvms)
                    cvS = Dict(m => cvT[m] - sum(values(cvx[m])) for m in cvms)
                    cvleft = sum(values(cvS))
                    cvroom = Dict(g => max(0.0, cvL[g] - sum(cvx[m][g] for m in cvms)) for g in CG)
                    cvadd = Dict(g => 0.0 for g in CG)
                    # cost_fill "table" (default): weights = the table
                    # shares, electronics only after the other non-factor groups are full, then the factors.
                    # "parent" (option): weights = the parent's own group values, non-factor then factors;
                    # this puts more of a shortfall into electronics (about 40%).
                    cost_fill in ("parent", "table") || error("ree_split: cost_fill must be parent or table")
                    cvwt(g) = cost_fill == "table" ? shr[r][g] : p0[(cvpm * " " * r, g)]
                    cvtiers = cost_fill == "table" ? (("chm", "bas", "mac", "nrg", "oth", "svc"), ("elc",), ("lab", "cap")) : (("elc", "chm", "bas", "mac", "nrg", "oth", "svc"), ("lab", "cap"))
                    for tier in cvtiers
                        cvopen = Set(g for g in tier if !(g in cvshort) && cvroom[g] > 0 && cvwt(g) > 0)
                        for _ in 1:20
                            (cvleft > 1e-9 * max(1.0, sum(values(cvT))) && !isempty(cvopen)) || break
                            cvpw = sum(cvwt(g) for g in cvopen); cvclip = false
                            for g in collect(cvopen)
                                cvwant = cvleft * cvwt(g) / cvpw
                                if cvwant >= cvroom[g] - cvadd[g]
                                    cvleft -= cvroom[g] - cvadd[g]; cvadd[g] = cvroom[g]; delete!(cvopen, g); cvclip = true
                                end
                            end
                            if !cvclip
                                for g in cvopen
                                    cvadd[g] += cvleft * cvwt(g) / cvpw
                                end
                                cvleft = 0.0
                            end
                        end
                        tier[1] == "lab" && sum(cvadd[g] for g in tier) > 0 && note!("$what v2: shortfall placed in the factors (no non-factor room left; USD m)", join(cvshort, "+"), r, sum(cvadd[g] for g in tier))
                    end
                    cvleft <= 1e-6 * max(1.0, sum(values(cvT))) || error("ree_split $what v2: $r cannot place USD $(cvleft)m of the makers' costs within the limits")
                    cvSt = sum(values(cvS))
                    for m in cvms, g in CG
                        cvSt > 0 && (cvx[m][g] += cvadd[g] * cvS[m] / cvSt)
                    end
                    for g in CG
                        cvadd[g] > 0 && note!("$what v2: shortfall of the short groups placed here (USD m; short groups)", g, r, (cvadd[g], join(cvshort, "+")))
                        g in cvshort && note!("$what v2: group at its limit", g, r, cvL[g])
                    end
                    for g in CG
                        sum(cvx[m][g] for m in cvms) <= cvL[g] * (1 + 1e-9) + 1e-9 || error("ree_split $what v2: group $g in $r over its limit")
                        cvA[g] > 0 || all(cvx[m][g] <= 1e-12 for m in cvms) || error("ree_split $what v2: $g in $r has no cells")
                    end
                    for m in cvms
                        abs(sum(values(cvx[m])) - cvT[m]) <= 1e-9 * cvT[m] || error("ree_split $what v2: $m in $r column total not kept")
                    end
                    for (ks, i, g) in cvcells
                        cvcb = cvcomb[(ks, i)]; cvcb > 0 || continue
                        for k in ks
                            cvtk = D[k][i, cvpm, r] + sum(D[k][i, m, r] for m in cvms); cvρ = cvtk / cvcb; cvgiven = 0.0
                            for m in cvms
                                cvv = cvA[g] > 0 ? cvx[m][g] * cvcb / cvA[g] * cvρ : 0.0
                                D[k][i, m, r] = cvv; cvgiven += cvv
                            end
                            D[k][i, cvpm, r] = cvtk - cvgiven
                            D[k][i, cvpm, r] < -1e-9 * max(abs(cvtk), 1.0) && error("ree_split $what v2: parent cell $k $i $cvpm $r negative")
                        end
                    end
                    for m in cvms
                        cvmc = sum((cvpv(ks, c, m) for ks in (("vdfb", "vdfp"), ("vmfb", "vmfp")) for c in C if c in carvedset); init=0.0)
                        for g in CG
                            note!("cost check: group share of the re-mixed column, table, new, before", m, "$g $r",
                                  (g in cvlive ? shr[r][g] / cvsl : 0.0, cvx[m][g] / cvT[m], cvcur[m][g] / cvT[m]))
                        end
                        note!("$what: value-added share of the maker's cost (lab+cap, purchaser)", m, r, (cvx[m]["lab"] + cvx[m]["cap"]) / (cvT[m] + cvmc))
                        note!("$what: home+imported electronics share of the maker's cost", m, r, cvx[m]["elc"] / (cvT[m] + cvmc))
                    end
                end
                continue
            end
            for m in makers
                (m in carvedset && haskey(par, m)) || continue
                pm = par[m]; mats = Set(get(cmap, m, String[]))
                for r in R
                    D["makb"][m, m, r] > 0 || continue
                    # the cells to re-mix: (keys, index, group)
                    cells = Tuple{Tuple,String,String}[]
                    for c in C
                        (c in carvedset || c in mats) && continue
                        b = replace(c, r"_re(_[a-z]+)?$" => "")
                        haskey(gmap, b) || error("ree_split $what: no group for commodity $c")
                        push!(cells, (("vdfb", "vdfp"), c, gmap[b])); push!(cells, (("vmfb", "vmfp"), c, gmap[b]))
                    end
                    for e in E
                        e in efix && continue
                        push!(cells, (("evfb", "evfp", "evos"), e, egrp(e)))
                    end
                    pv(ks, i, a) = D[ks[2]][i, a, r]
                    T = sum(pv(ks, i, m) for (ks, i, _) in cells)
                    T > 0 || continue
                    curv1 = Dict(g => sum((pv(ks, i, m) for (ks, i, gg) in cells if gg == g); init=0.0) for g in CG)
                    comb = Dict((ks, i) => pv(ks, i, m) + pv(ks, i, pm) for (ks, i, _) in cells)
                    gtot = Dict(g => sum((comb[(ks, i)] for (ks, i, gg) in cells if gg == g); init=0.0) for g in CG)
                    # the most the maker can hold of a group: 97% of maker and parent combined, and
                    # the parent keeps at least half of what it had in the group before any maker
                    # was re-mixed (assumed;
                    # where electronics is mostly chips, as in asia_cn, the tables' value-added
                    # shares would otherwise leave the parent almost no factors)
                    lim = Dict(g => max(0.0, min(0.97 * gtot[g], gtot[g] - 0.5 * p0[(pm * " " * r, g)])) for g in CG)
                    # target purchaser value by group; groups the region's maker and parent do not buy drop out
                    live = [g for g in CG if gtot[g] > 0 && shr[r][g] > 0]
                    sl = sum(shr[r][g] for g in live)
                    tgt = Dict(g => (g in live ? T * shr[r][g] / sl : 0.0) for g in CG)
                    open_ = Set(live); fixed = Dict{String,Float64}()
                    for _ in 1:20
                        clipped = false
                        left = T - sum(values(fixed); init=0.0); ws = sum(shr[r][g] for g in open_; init=0.0)
                        ws > 0 || error("ree_split $what: $m in $r cannot place its costs")
                        for g in collect(open_)
                            want = left * shr[r][g] / ws
                            if want > lim[g]
                                fixed[g] = lim[g]; delete!(open_, g); clipped = true
                            end
                        end
                        if !clipped
                            for g in open_
                                fixed[g] = left * shr[r][g] / ws
                            end
                            break
                        end
                    end
                    abs(sum(values(fixed)) - T) <= 1e-9 * T || error("ree_split $what: $m in $r cannot place its costs ($(sum(values(fixed))) of $T)")
                    for g in live
                        fixed[g] < tgt[g] * (1 - 1e-9) && note!("$what: group clipped (97% of maker+parent, parent keeps half) (USD m short)", m, "$g $r", tgt[g] - fixed[g])
                    end
                    for (ks, i, g) in cells
                        cb = comb[(ks, i)]
                        x = gtot[g] > 0 ? get(fixed, g, 0.0) * cb / gtot[g] : 0.0
                        for k in ks
                            tk = D[k][i, m, r] + D[k][i, pm, r]
                            ρ = cb > 0 ? tk / cb : 0.0
                            D[k][i, m, r] = x * ρ; D[k][i, pm, r] = tk - x * ρ
                        end
                    end
                    for g in CG
                        note!("cost check: group share of the re-mixed column, table, new, before", m, "$g $r", (g in live ? shr[r][g] / sl : 0.0, get(fixed, g, 0.0) / T, curv1[g] / T))
                    end
                    note!("$what: value-added share of the maker's cost (lab+cap, purchaser)", m, r,
                          (get(fixed, "lab", 0.0) + get(fixed, "cap", 0.0)) / (T + sum((pv(ks, c, m) for ks in (("vdfb", "vdfp"), ("vmfb", "vmfp")) for c in C if c in carvedset || c in mats); init=0.0)))
                    note!("$what: home+imported electronics share of the maker's cost", m, r,
                          get(fixed, "elc", 0.0) / (T + sum((pv(ks, c, m) for ks in (("vdfb", "vdfp"), ("vmfb", "vmfp")) for c in C if c in carvedset || c in mats); init=0.0)))
                end
            end
        end
    end
    end
    for x in rows
        x["kind"] == "cost" && !(x["good"] in ("__chipcost", "__tolcost")) && error("$file: cost row with good $(x["good"]) (want __chipcost or __tolcost)")
    end
    # own-chain feedstock (one rule for every carved-out good). Each region's maker
    # of good g buys g itself as the material it starts from (oxide bought to make
    # metal), worth the share
    #     f = k_g × min(1, M / X)
    # of its output X at basic prices, M the region's imports of g. k_g (`feed`, the
    # material's share of a processor's output value) is assumed; the trade data say
    # how much of the output is processing of bought-in material: a region importing
    # more than it makes is mostly a processor, one mining its own ore imports little.
    # The same rule for every good in `feed` and every region, China included.
    # The feedstock is taken from the region's other firms' imports of g, in
    # proportion (the base's end-use buyers hold all of the region's imports,
    # including what processors bought; home purchases are left alone, since they
    # are the maker's own output), at their basic and purchaser values, so g's sales
    # and imports are unchanged. At most `feed_pool` (0.5, assumed) of those imports
    # goes to the maker, so end users keep at least half of their imports; where
    # this binds the share is lower and logged. The maker keeps at least
    # `feed_floor` (0.03, assumed) of its other costs. Magnet makers' rare-earth
    # content (measured, above) is left alone. The maker's column keeps its total:
    # its other inputs and factors (not its capacity, natres) shrink in proportion by
    # the feedstock's purchaser value, and the buyers that gave up the feedstock take
    # those inputs and factors over in proportion to what each gave, so every column
    # keeps its total too. The rare-earth nest holds the feedstock at fixed content
    # (RareEarthNest `content`). The step is skipped when `feed` is empty (default).
    # feed_v2 (setting CHIP_FEED_V2, off by default; the key input is sourced on its own and the
    # rest of the column comes from the parent): the feedstock never touches value added. It is
    # paid for out of the maker's other intermediate inputs only, scaled down in proportion,
    # and the donors take over those intermediates only; the maker's factor cells stay exactly
    # as without feed. The own-good share of the column (purchaser prices) is capped at
    # min(k, 1 - value-added share - 0.02): k applied to output at basic prices alone could let
    # the share pass k, since the column also holds the maker's existing own-good purchases and
    # the feedstock comes in at the donors' purchaser prices. Cells of the
    # columns the step touched that end below 1e-9 (USD m) are set to zero, each column
    # re-closed on its largest cell of the same array. Checks are logged for feed_gate!
    # (split_gate.jl).
    feedcols = Set{Tuple{String,String}}()
    # two-parent goods (feed_v2): both parts are fed, each from imports of its own part,
    # at the share F computed on the merged good's output and imports, so that after the merge the
    # good's feedstock is F of its whole output (feeding only the first part would dilute the share
    # in the merge: antimony EU 0.05 of output against 0.84 wanted)
    parts_of = Dict(g => [g; [g2 for (g2, b) in tp_merge if b == g]] for (g, _) in goods if !haskey(tp_merge, g))
    base_of(g) = get(tp_merge, g, g)
    kfeed(g) = feed_v2 ? get(feed, base_of(g), 0.0) : get(feed, g, 0.0)
    own_prefeed = Dict((g, r) => sum(D[bk][p, q, r] for bk in ("vdfb", "vmfb"), p in parts_of[g], q in parts_of[g]) for (g, _) in goods for r in R if !haskey(tp_merge, g) && get(feed, g, 0.0) > 0)
    for (g, _) in goods
        k = kfeed(g); k > 0 || continue
        noncontent = a -> !iscontent(a, g) && !iscontent(a, base_of(g))
        pts = feed_v2 ? parts_of[base_of(g)] : [g]
        for r in R
            X = D["makb"][g, g, r]; X > 0 || continue
            Xall = sum(D["makb"][p, p, r] for p in pts)
            Mr = sum(D["vmsb"][p, s, r] for p in pts, s in R)
            F = k * min(1.0, Mr / Xall)
            F > 0 || continue
            donors = [(bk, a) for bk in ("vmfb",) for a in A if a != g && !(a in pts) && noncontent(a) && D[bk][g, a, r] > 0]
            pool = sum((D[bk][g, a, r] for (bk, a) in donors); init=0.0)
            pool > 0 || (note!("feedstock: no other firm buyers", g, r, F * X); continue)
            # the column's other costs, which pay for the feedstock (natres stays)
            other = sum(D["vdfp"][c, g, r] + D["vmfp"][c, g, r] for c in C if !(c in pts) && c != g && !iscontent(g, c)) +
                    (feed_v2 ? 0.0 : sum(D["evfp"][e, g, r] for e in E if e != "natres"))
            other > 0 || (note!("feedstock: maker has no other costs to give up", g, r, F * X); continue)
            want = F * X
            take = min(want, feed_pool * pool)
            # purchaser value of `take`, at the donors' average price ratio
            ρ = sum(D[replace(bk, r"b$" => "p")][g, a, r] for (bk, a) in donors) / pool
            take * ρ > (1 - feed_floor) * other && (take = (1 - feed_floor) * other / ρ)
            take < want * (1 - 1e-9) && note!("feedstock clipped (USD m short)", g, r, want - take)
            colp = sum(D["vdfp"][c, g, r] + D["vmfp"][c, g, r] for c in C) + sum(D["evfp"][e, g, r] for e in E)
            vash0 = sum(D["evfp"][e, g, r] for e in E) / colp
            if feed_v2
                ownp0 = sum(D["vdfp"][p, g, r] + D["vmfp"][p, g, r] for p in pts)
                room = min(k, 1 - vash0 - 0.02) * colp - ownp0
                room <= 0 && (note!("feedstock capped: no room under min(k, 1 - VA share - 0.02)", g, r, take); continue)
                take * ρ > room && (note!("feedstock capped at min(k, 1 - VA share - 0.02) (USD m basic cut)", g, r, take - room / ρ); take = room / ρ)
            end
            note!("feedstock share wanted (k min(1; M/X))", g, r, F)
            lost = Dict{String,Float64}()          # purchaser value each donor activity gives up
            newcells = 0; newmin = Inf
            XP = 0.0
            for (bk, a) in donors
                pk = replace(bk, r"b$" => "p")
                x = take * D[bk][g, a, r] / pool; xp = x * D[pk][g, a, r] / D[bk][g, a, r]
                D[bk][g, a, r] -= x; D[pk][g, a, r] -= xp
                D[bk][g, g, r] += x; D[pk][g, g, r] += xp
                lost[a] = get(lost, a, 0.0) + xp; XP += xp
            end
            fac = XP / other
            push!(feedcols, (g, r)); for a in keys(lost); push!(feedcols, (a, r)); end
            for kk in (feed_v2 ? _RS_FIRM : (_RS_FIRM..., _RS_CAR...))
                for i in (kk in _RS_CAR ? E : C)
                    if kk in _RS_CAR
                        i == "natres" && continue
                    else
                        (i == g || i in pts || iscontent(g, i)) && continue
                    end
                    v = fac * D[kk][i, g, r]; v == 0 && continue
                    D[kk][i, g, r] -= v
                    for (a, l) in lost
                        (D[kk][i, a, r] == 0 && endswith(kk, "b") || kk == "evos" && D[kk][i, a, r] == 0) && (newcells += 1; newmin = min(newmin, v * l / XP))
                        D[kk][i, a, r] += v * l / XP
                    end
                end
            end
            note!("feedstock share of output after any clip", g, r, take / X)
            colp1 = sum(D["vdfp"][c, g, r] + D["vmfp"][c, g, r] for c in C) + sum(D["evfp"][e, g, r] for e in E)
            vash1 = sum(D["evfp"][e, g, r] for e in E) / colp1
            own1 = sum(D["vdfp"][p, g, r] + D["vmfp"][p, g, r] for p in pts) / colp1
            note!("feedstock check: value-added share before, after", g, r, (vash0, vash1))
            note!("feedstock check: own-good share, k", g, r, (own1, k))
            newcells > 0 && note!("feedstock: new nonzero donor cells (count; smallest USD m in the next entry)", g, r, newcells)
            newcells > 0 && note!("feedstock: smallest new donor cell (USD m)", g, r, newmin)
        end
    end
    if feed_v2
        nz = 0
        for (a, r) in feedcols, (bk, pk) in (("vdfb", "vdfp"), ("vmfb", "vmfp"))
            for c in C
                b = D[bk][c, a, r]
                (0 < b < 1e-9) || continue
                big = argmax(c2 -> D[bk][c2, a, r], C); big == c && continue
                D[bk][big, a, r] += b; D[pk][big, a, r] += D[pk][c, a, r]
                D[bk][c, a, r] = 0.0; D[pk][c, a, r] = 0.0; nz += 1
            end
        end
        note!("feedstock: cells below 1e-9 set to zero (count)", "all", "all", nz)
        println("ree_split feed_v2: ", nz, " cells below 1e-9 set to zero in ", length(feedcols), " columns")
    end
    # fixed factor: natural resources (the capacity) take the share θ of value added
    # that gives supply elasticity eta at the parent's value-added elasticity σ,
    # θ = σ / (σ + eta s), taken from every other factor in proportion. (Keeping
    # the factor shares and lowering σ instead breaks the core's CES calibration,
    # which raises values to the power 1/σ.)
    # goods in `free` (with crit: anode, cathode, diamond powder, cells) get
    # no capacity: their makers keep the parent's factor mix and expand as the parent
    # industry does
    for (g, P) in goods, r in R
        g in free && continue
        va = sum(D["evfp"][:, g, r]); va > 0 || continue
        cost = sum(D["vdfp"][c, g, r] + D["vmfp"][c, g, r] for c in C) + va
        # a fed good's feedstock is its own good, whose price moves with its output
        # price: the supply elasticity is set on cost net of it (else it falls to
        # eta (1 - feedstock share)), in every region (a region where nothing was
        # fed only nets out its maker's small existing own purchase); unfed goods use the
        # full cost. New donor cells can be tiny (down to ~1e-12 USD m, below the core's
        # 1e-8 quantity bound): accepted, as the base already holds such cells and the
        # calibration reproduces; counted in the log.
        if feed_v2
            kfeed(g) > 0 && (cost -= sum(D["vdfp"][p, g, r] + D["vmfp"][p, g, r] for p in parts_of[base_of(g)]))
        else
            get(feed, g, 0.0) > 0 && (cost -= D["vdfp"][g, g, r] + D["vmfp"][g, g, r])
        end
        σ = Float64(hParameters["esbv"][P, r]); sv = va / cost
        θ = σ / (σ + eta[g] * sv)
        f = (1 - θ) / (1 - D["evfp"]["natres", g, r] / va)     # what the other factors keep
        for k in _RS_CAR, e in E
            e == "natres" && continue
            v = (1 - f) * D[k][e, g, r]; D[k][e, g, r] -= v; D[k]["natres", g, r] += v
        end
        note!("natural resources' share of value added (supply elasticity $(eta[g]))", g, r, θ)
    end
    # ---- dependent split of the main buyers ----
    # a_re takes all of a's critical materials; chips (icl, icm) are not what makes a
    # buyer rare-earth dependent, so they are shared by φ like any other input (taking them
    # all would leave chip-free twins)
    takeall = [g for (g, _) in goods if !(g in ("icl", "icm", "ica"))]
    # dep_take (diagnostic option; off by default): activity => goods ("*" = every dependent
    # activity not named); a_re takes all of a's purchases of only those goods (e.g. "*" => ["ree", "mag"],
    # "petro" => ["ree"]); the other critical materials are shared by φ like any other input. Empty (the default) =
    # every critical material for every activity.
    for (a, gs) in dep_take
        (a == "*" || a in keys(dep)) || error("ree_split: dep_take names $a, which is not a dependent activity")
        all(in(first.(goods)), gs) || error("ree_split: dep_take goods $(join(gs, ",")) must be split goods")
    end
    takeall_all = takeall
    # several parts of one parent ("a@grp" keys, optional): carved one after another, each φ a share of the parent's
    # ORIGINAL shared cells (φ / what is left); a part's critical materials outside its own list stay with the parent
    # (not shared), so each mineral sits in the part that names it. Plain keys: one part, as described above.
    # (named deprest, not left: a function-level `left` would be shared with the closures and loops above that use their own)
    deprest = Dict{Tuple{String,String},Float64}()
    for key in depacts, r in R
        a = _rs_depbase(key); ar = _rs_twin(key); multi = occursin("@", key)
        lf = get(deprest, (a, r), 1.0); φ = dep[key] / lf; deprest[(a, r)] = lf - dep[key]
        0 < φ < 1 || error("ree_split: dependent part $ar in $r takes $φ of what is left of $a")
        takeall = if multi   # "a@grp": the part takes its group's goods only (grp "mag" = rare earths and magnets; else the good grp)
            grp = String(last(split(key, "@"))); tg = [g for g in takeall_all if g in (grp == "mag" ? ("ree", "mag") : (grp,))]
            isempty(tg) && error("ree_split: dependent part $key names no critical good of $a"); tg
        else
            isempty(dep_take) ? takeall_all : (tk = get(dep_take, key, get(dep_take, "*", nothing)); tk === nothing ? takeall_all : [g for g in takeall_all if g in tk])
        end
        keep = multi ? [g for g in takeall_all if !(g in takeall)] : String[]
        cost = sum(D["vdfp"][c, a, r] + D["vmfp"][c, a, r] for c in C) + sum(D["evfp"][:, a, r])
        cost > 0 || continue
        rm = sum(D["vdfp"][g, a, r] + D["vmfp"][g, a, r] for g in takeall; init=0.0)
        rk = sum(D["vdfp"][g, a, r] + D["vmfp"][g, a, r] for g in keep; init=0.0)
        for k in (_RS_FIRM..., _RS_CAR...)
            for i in (k in _RS_CAR ? E : C)
                if k in _RS_FIRM && i in takeall
                    D[k][i, ar, r] = D[k][i, a, r]; D[k][i, a, r] = 0.0
                elseif k in _RS_FIRM && i in keep
                    D[k][i, ar, r] = 0.0
                else
                    v = φ * D[k][i, a, r]; D[k][i, ar, r] = v; D[k][i, a, r] -= v
                end
            end
        end
        s = (φ * (cost - rm - rk) + rm) / cost
        for k in _RS_MAKE, c in C
            v = s * D[k][c, a, r]; D[k][c, ar, r] = v; D[k][c, a, r] -= v
        end
        note!("dependent part's share of output", multi ? ar : a, r, s)
        note!("critical-material share of the dependent part's cost", multi ? ar : a, r, rm / (s * cost))
    end
    # ---- balance checks ----
    after = _rs_identities(D, C, A, R, M, par)
    worst = maximum(abs(after[k] - get(before, k, 0.0)) for k in keys(after))
    note!("largest change in an accounting identity (USD m)", "", "", worst)
    if !(isfinite(worst) && worst < 1e-6)
        bad = sort([(abs(after[k] - get(before, k, 0.0)), k) for k in keys(after)]; rev=true)[1:min(8, end)]
        error("ree_split: accounts out of balance by $worst: " * join(["$k $(round(v, sigdigits=3))" for (v, k) in bad], "; "))
    end
    # ---- two-parent goods: merge the second part back ----
    for (g2, g) in tp_merge
        C, A = _rs_merge!(D, C, A, g2, g, M)
        note!("two-parent good: part out of $(par[g2]) merged (output USD m)", g, "", 0.0)
        filter!(p -> first(p) != g2, goods); delete!(par, g2)
    end
    if !isempty(tp_merge)
        # g2's column carried its share of its second parent's small zero-profit gap (the
        # split shares a family's gap between its parts); merged into g, that share moves
        # from P2's family to g's. So zero profit is compared over P2's and g's families
        # together; supply and imports cell by cell.
        grp = Dict{String,String}()
        for (g2, P2) in tp_extra
            grp[P2] = par[tp_merge[g2]]
        end
        pk(k) = (m = match(r"^profit (\S+) (\S+)$", k); m === nothing ? k : "profit " * get(grp, m[1], m[1]) * " " * m[2])
        regroup(d) = (o = Dict{String,Float64}(); for (k, v) in d; o[pk(k)] = get(o, pk(k), 0.0) + v; end; o)
        a2 = regroup(_rs_identities(D, C, A, R, M, par)); b2 = regroup(before)
        worst2 = maximum(abs(a2[k] - get(b2, k, 0.0)) for k in keys(a2))
        note!("largest change in an accounting identity after the two-parent merge (USD m)", "", "", worst2)
        if !(isfinite(worst2) && worst2 < 1e-6)
            bad = sort([(abs(a2[k] - get(b2, k, 0.0)), k) for k in keys(a2)]; rev=true)[1:min(8, end)]
            error("ree_split: accounts out of balance after merging two-parent goods by $worst2: " * join(["$k $(round(v, sigdigits=3))" for (v, k) in bad], "; "))
        end
    end
    # ---- parameters ----
    Pm = Dict{String,Any}()
    parent_act(a) = a in A0 ? a : _rs_family(a, par)
    parent_comm(c) = c in C0 ? c : par[c]
    for (k, x) in hParameters
        if k in _RS_PAR_ACTS
            y = NamedArray(zeros(length(A), length(R)), (A, R), Tuple(dimnames(x)))
            for a in A, r in R
                y[a, r] = Float64(x[parent_act(a), r])
            end
            Pm[k] = y
        elseif k in _RS_PAR_COMM
            y = NamedArray(zeros(length(C), length(R)), (C, R), Tuple(dimnames(x)))
            for c in C, r in R
                y[c, r] = Float64(x[parent_comm(c), r])
            end
            Pm[k] = y
        else
            Pm[k] = deepcopy(x)
        end
    end
    for r in R
        for (g, _) in goods
            Pm["esbd"][g, r] = sigmaD
            Pm["esbm"][g, r] = sigmaM
        end
        for a in unique(_rs_depbase.(depacts))
            Pm["esbq"][a, r] = 1 / sigma_out
        end
    end
    # the feedstock share actually reached, measured on the final data (after the two-parent merge)
    for ((g, r), o0) in own_prefeed
        X = D["makb"][g, g, r]; X > 0 || continue
        note!("feedstock share of output at the end (after any merge)", g, r, (D["vdfb"][g, g, r] + D["vmfb"][g, g, r] - o0) / X)
    end
    # firm_floor (set with the setting CHIP_ADV_NORM; 0, off, by default): firms' cells of a
    # carved good below the floor (USD m basic; the chip split can leave residues near 1e-32 in
    # hub chip makers' imported advanced chips) are set to zero. A cell in a carved good's row goes
    # to the region's largest firm buyer of the same good and source (markets kept); a cell in a
    # carved maker's column goes to that column's largest cell of the same array (cost kept). Counted.
    if firm_floor > 0
        carved = Set(first.(goods)); nz = 0
        for r in R, (bk, pk) in (("vdfb", "vdfp"), ("vmfb", "vmfp")), g in carved, a in A
            b = D[bk][g, a, r]; 0 < b < firm_floor || continue
            big = argmax(a2 -> D[bk][g, a2, r], A); big == a && continue
            D[bk][g, big, r] += b; D[pk][g, big, r] += D[pk][g, a, r]; D[bk][g, a, r] = 0.0; D[pk][g, a, r] = 0.0; nz += 1
        end
        for r in R, (bk, pk) in (("vdfb", "vdfp"), ("vmfb", "vmfp")), a in carved, c in C
            a in A || continue
            b = D[bk][c, a, r]; 0 < b < firm_floor || continue
            big = argmax(c2 -> D[bk][c2, a, r], C); big == c && continue
            D[bk][big, a, r] += b; D[pk][big, a, r] += D[pk][c, a, r]; D[bk][c, a, r] = 0.0; D[pk][c, a, r] = 0.0; nz += 1
        end
        note!("firm cells of carved goods below the floor set to zero (count)", "all", "all", nz)
        println("ree_split firm_floor $(firm_floor): ", nz, " firm cells of carved goods set to zero")
    end
    S = deepcopy(hSets)
    S["comm"] = C; S["acts"] = A
    return D, Pm, S, log
end
