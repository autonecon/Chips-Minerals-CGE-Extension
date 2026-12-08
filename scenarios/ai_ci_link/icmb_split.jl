# icmb_split: China's memory made by two activities (CHIP_ICMB).
#
# China's memory commodity icm is made by two activities: icm (own fab) and icmb (back-end:
# packaging and test of imported memory dies). Buyers see one good; the two activities are
# joined through the core's make matrix (maks, makb), the commodity a CES of the two with
# elasticity `sigma` (the core reads ESUBQ inverted, so esbq = 1/sigma). China only.
#
# Data: the parts file of the base (gtaprd_split_..._rb_parts.csv, two rows: icm fab,
# icm bend, USD m at basic prices). The base data hold the back-end's dies in China icm's
# column as imported icm, worth bend x (1 - f) (f = 0.12, assumed, range 0.05-0.20).
# Rule:
#   make     icmb's share of China icm's output (makb and maks alike, so the output tax rate
#            is kept) is bend / (fab + bend), at the base the file was built from.
#   dies     icmb takes all of China icm's imported icm (basic and purchaser cells).
#   fee      the rest of icmb's cost (output less dies) is taken from icm's column in
#            proportion over the cells that are not carved goods (non-chip, non-mineral goods,
#            home and imported, and every factor), so the fee part has icm's non-chip mix (the
#            mean of the semiconductor columns of four national input-output tables, built outside
#            the model), the parent's mix as a default.
#   own fab  keeps everything else: its home icm (own use), every mineral and tool content
#            cell, the other chips. So mineral and tool content sits in icm only.
# Zero profit holds for each activity by construction; supply, imports and the family's
# profit are checked to 1e-6 (USD m) and the split stops otherwise.
# Parameters: icmb takes icm's activity parameters (esbc, esbt, esbv, etrq); esbq[icm, chn] = 1/sigma.

const ICMB_ACT_ARRAYS = ("evfb", "evfp", "evos", "makb", "maks", "vdfb", "vdfp", "vmfb", "vmfp")
const ICMB_ACT_PARAMS = ("esbc", "esbt", "esbv", "etrq")

function icmb_parts(path)
    isfile(path) || error("CHIP_ICMB: no parts file $path")
    rows = [split(l, ",") for l in Iterators.drop(eachline(path), 1) if !isempty(strip(l))]
    d = Dict((String(f[1]), String(f[2]), String(f[3])) => parse(Float64, f[4]) for f in rows)
    (length(rows) == 2 && haskey(d, ("icm", "fab", "chn")) && haskey(d, ("icm", "bend", "chn"))) ||
        error("CHIP_ICMB: the parts file must have exactly two rows, icm fab chn and icm bend chn: $path")
    d[("icm", "fab", "chn")], d[("icm", "bend", "chn")]
end

function icmb_split(D, P, S; parts, sigma=10.0, reg="chn", carved=String[])
    sigma > 0 || error("CHIP_ICMB: the icm/icmb elasticity must be positive")
    C = string.(collect(S["comm"])); A0 = string.(collect(S["acts"])); R = string.(collect(S["reg"])); E = string.(collect(S["endw"]))
    ("icm" in C && "icm" in A0 && reg in R) || error("CHIP_ICMB needs the icm good and activity and region $reg")
    "icmb" in A0 && error("CHIP_ICMB: icmb is already an activity")
    A = [A0; "icmb"]
    fab, bend = icmb_parts(parts)
    # every array on the activities must be one this split handles (a missed one would keep the activity list without icmb)
    for (lab, X) in (("data", D), ("parameter", P)), (k, x) in X
        x isa NamedArray || continue
        any(i -> string.(names(x, i)) == A0, 1:ndims(x)) || continue
        # with no dependent parts (REE_DEP=none) the activities and commodities are the same list, so a
        # commodity array (vmgb, ...) looks like an activity one: only the check is skipped then (the split grows the same arrays)
        (k in ICMB_ACT_ARRAYS || k in ICMB_ACT_PARAMS || A0 == C) || error("CHIP_ICMB: $lab $k is on the activities and is not handled by icmb_split")
    end
    D = Dict{String,Any}(k => (k in ICMB_ACT_ARRAYS ? _rs_grow(x, [string.(names(x, 1)), A, R]) : x) for (k, x) in D)
    ident(D) = _rs_identities(D, C, A, R, string.(collect(S["marg"])), Dict("icmb" => "icm"))
    before = ident(D)
    r = reg
    X = D["makb"]["icm", "icm", r]
    abs(X / (fab + bend) - 1) < 1e-6 || error("CHIP_ICMB: China icm output $X is not the parts file's fab + bend $(fab + bend) (wrong base file?)")
    s = bend / (fab + bend)
    for k in ("makb", "maks"), c in C
        v = s * D[k][c, "icm", r]; D[k][c, "icmb", r] = v; D[k][c, "icm", r] -= v
    end
    out_b = sum(D["maks"][c, "icmb", r] for c in C)
    # dies: all imported icm
    dies_b, dies_p = D["vmfb"]["icm", "icm", r], D["vmfp"]["icm", "icm", r]
    for k in ("vmfb", "vmfp")
        D[k]["icm", "icmb", r] = D[k]["icm", "icm", r]; D[k]["icm", "icm", r] = 0.0
    end
    # fee part from the non-carved cells, in proportion
    fee = out_b - dies_p
    pool = sum(D["vdfp"][c, "icm", r] + D["vmfp"][c, "icm", r] for c in C if !(c in carved)) + sum(D["evfp"][e, "icm", r] for e in E)
    λ = fee / pool
    0 < λ < 1 || error("CHIP_ICMB: the back-end's fee part $fee is not within icm's non-chip cost $pool")
    for (k, ks) in (("vdfb", "vdfp"), ("vmfb", "vmfp")), c in C
        c in carved && continue
        for kk in (k, ks)
            v = λ * D[kk][c, "icm", r]; D[kk][c, "icmb", r] = v; D[kk][c, "icm", r] -= v
        end
    end
    for k in ("evfb", "evfp", "evos"), e in E
        v = λ * D[k][e, "icm", r]; D[k][e, "icmb", r] = v; D[k][e, "icm", r] -= v
    end
    after = ident(D)
    worst = maximum(abs(after[k] - get(before, k, 0.0)) for k in keys(after))
    cost(a) = sum(D["vdfp"][c, a, r] + D["vmfp"][c, a, r] for c in C) + sum(D["evfp"][:, a, r])
    zp = abs(cost("icmb") - sum(D["maks"][c, "icmb", r] for c in C))   # icm's own small gap, if any, is the family check's
    (isfinite(worst) && worst < 1e-6 && zp < 1e-6) || error("CHIP_ICMB: accounts out of balance by $worst (icmb zero profit $zp)")
    content = sum(D["vdfp"][c, "icmb", r] + D["vmfp"][c, "icmb", r] for c in carved if c != "icm")
    content == 0 || error("CHIP_ICMB: the back-end bought carved content $content")
    Pm = Dict{String,Any}()
    for (k, x) in P
        if k in ICMB_ACT_PARAMS
            y = _rs_grow(x, [A, R])
            for rr in R
                y["icmb", rr] = Float64(x["icm", rr])
            end
            Pm[k] = y
        else
            Pm[k] = x
        end
    end
    Pm["esbq"] = deepcopy(P["esbq"]); Pm["esbq"]["icm", r] = 1 / sigma
    S2 = deepcopy(S); S2["acts"] = A
    lg = (; out_fab=sum(D["makb"][c, "icm", r] for c in C), out_bend=sum(D["makb"][c, "icmb", r] for c in C), dies_b, dies_p, fee, fee_share=fee / out_b, λ, worst, zp, sigma)
    println("CHIP_ICMB: China icm in two activities (makb, USD m): own fab icm $(round(lg.out_fab, digits=1)), back-end icmb $(round(lg.out_bend, digits=1)), sum $(round(lg.out_fab + lg.out_bend, digits=1)); dies (imported icm, basic) $(round(dies_b, digits=1)), fee part $(round(fee, digits=1)) ($(round(100 * lg.fee_share, digits=1))% of back-end output at supply prices), taken as $(round(100 * λ, digits=2))% of own fab's non-chip cells; esbq[icm,$r] = 1/$sigma; accounts moved by $worst, icmb zero profit $zp")
    D, Pm, S2, lg
end
