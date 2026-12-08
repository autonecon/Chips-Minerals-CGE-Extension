# Split gate.
#
# ree_split places the split file's rows into the base, and where a base cell cannot hold a
# row it clips it or moves it to other buyers. REE_SPLIT_LOG records this but is not
# printed in a run, so an error in the split file (e.g. wrong buyer weights) could pass unseen.
# This gate prints, in every run log, each item above the threshold and stops
# the run unless the item is in the accepted list with a written reason.
#
# Items checked:
#   (swap  see below)
#   clip   every ree_split note whose text says "clipped", value (USD m short) above CLIP_MIN
#          ("cost" for the chip and tools cost groups, whose buyer field is the cost group);
#   gap    each good x buyer x region (and each good x region total, buyer "ALL"): the base's
#          purchases after the split against the file's, gap above GAP_PCT of the file value
#          and above GAP_MIN USD m. ree_split sets a region's imports of the good from the
#          file's trade rows, theta = trade / parent vxsb (exporter's prices) times the parent's
#          vmsb (importer's prices, with margins and tariffs), and spreads them by the use rows.
#          The file's use rows only weight that total over buyers (tools' use rows are at the
#          exporter's prices, advanced logic's carve moved equal amounts of use and fob trade),
#          so the file's imports are scaled to the trade-based total before the comparison, and
#          the valuation difference is not an item. The base's values are the ones to use: they
#          are at the importer's prices, as GTAP values every purchase.
#   imp    each good x region: the file's use-row imports against its own trade rows (see below).
# The accepted list is a CSV (check,good,buyer,region,reason), one per split file:
# split_accepted/ beside the split file: split_accepted/<split file name>.accepted.csv. Reasons must be non-empty.
# An accepted item not above the threshold is printed as stale (not an error).

const SPLIT_GATE_CLIP_MIN = 50.0
const SPLIT_GATE_GAP_MIN = 50.0
const SPLIT_GATE_GAP_PCT = 0.01
const SPLIT_GATE_IMP_TOL = 0.05

const _SG_AGENTS = Dict("priv" => ("vdpb", "vmpb"), "gov" => ("vdgb", "vmgb"), "inv" => ("vdib", "vmib"))

function split_gate_items(hData0, D, S, file, lg, goods)
    items = Tuple{String,String,String,String,Float64,String}[]   # check, good, buyer, region, value, text
    for x in lg
        (occursin("clipped", x.what) && !occursin("rerouted", x.what)) || continue   # a rerouted excess is kept, not lost
        v = Float64(x.value)
        v > SPLIT_GATE_CLIP_MIN || continue
        w = split(String(x.where))
        push!(items, (occursin("cost: group clipped", x.what) ? "cost" : "clip", String(x.good), length(w) == 2 ? w[1] : String(x.where), length(w) == 2 ? w[2] : "", v, String(x.what)))
    end
    # swap   every cell swap (ree_split cell_swap, CHIP_CELL_SWAP) above CLIP_MIN: the donor's
    #        imported parent that went to the short buyer, against the same value of home parent;
    #        buyer is "receiver<-donor"
    for x in lg
        startswith(x.what, "cell swap: imported") || continue
        v = Float64(x.value); v > SPLIT_GATE_CLIP_MIN || continue
        w = split(String(x.where))
        push!(items, ("swap", String(x.good), w[3], w[2], v, String(x.what)))
    end
    parent = Dict(String(g) => String(p) for (g, p) in goods)
    A = string.(collect(S["acts"]))
    lines = collect(eachline(file)); h = split(lines[1], ",")
    ix(k) = findfirst(==(k), h)
    ik, ig, ib, is, id, idom, iimp = ix("kind"), ix("good"), ix("buyer"), ix("src"), ix("dst"), ix("dom"), ix("imp")
    num(s) = isempty(s) ? 0.0 : parse(Float64, s)
    fu = Dict{Tuple{String,String,String},Vector{Float64}}()
    tw = Dict{Tuple{String,String},Vector{Float64}}()   # (good, dst) => [file imports at fob, at the importer's prices]
    for l in lines[2:end]
        isempty(strip(l)) && continue
        q = split(l, ","; keepempty=true)
        if q[ik] == "use"
            v = get!(fu, (String(q[ig]), String(q[ib]), String(q[is])), [0.0, 0.0]); v[1] += num(q[idom]); v[2] += num(q[iimp])
        elseif q[ik] == "trade" && haskey(parent, q[ig])   # own rows too: a bloc's internal trade is imports (vxsb[p, r, r] > 0), as in ree_split
            p = parent[q[ig]]; s, d = String(q[is]), String(q[id])
            x = num(q[idom]); vx = hData0["vxsb"][p, s, d]
            vx > 0 || continue   # ree_split: no parent flow, no imports
            r_ = min(hData0["vmsb"][p, s, d] / vx, Inf)
            t = get!(tw, (String(q[ig]), d), [0.0, 0.0]); t[1] += x; t[2] += x * r_
        end
    end
    function based(g, u, r, imp)
        if u == "fd"
            return sum(D[ks[imp ? 2 : 1]][g, r] for ks in values(_SG_AGENTS))
        elseif haskey(_SG_AGENTS, u)
            return D[_SG_AGENTS[u][imp ? 2 : 1]][g, r]
        end
        u in A || return NaN
        x = D[imp ? "vmfb" : "vdfb"][g, u, r]
        for t in A   # every dependent part of u: u_re, or u_re_<grp>
            (t == u * "_re" || startswith(t, u * "_re_")) && (x += D[imp ? "vmfb" : "vdfb"][g, t, r])
        end
        # a good carved out of u (tools out of machinery) that has no row of its own for g in the
        # file inherits a share of u's purchases of g: count it with u
        for (c, pc) in goods
            (String(pc) == u && String(c) in A && !haskey(fu, (g, String(c), r))) || continue
            x += D[imp ? "vmfb" : "vdfb"][g, String(c), r]
            for t in A
                (t == String(c) * "_re" || startswith(t, String(c) * "_re_")) && (x += D[imp ? "vmfb" : "vdfb"][g, t, r])
            end
        end
        return x
    end
    # the file's imports by buyer, scaled to the region's imports as ree_split sets them (trade x vmsb / vxsb)
    ui = Dict{Tuple{String,String},Float64}()
    for ((g, u, r), v) in fu
        ui[(g, r)] = get(ui, (g, r), 0.0) + v[2]
    end
    kimp = Dict(k => t[2] / ui[k] for (k, t) in tw if get(ui, k, 0.0) > 0)
    tot = Dict{Tuple{String,String},Vector{Float64}}()
    flag!(g, u, r, f, b, ex="") = (abs(b - f) > SPLIT_GATE_GAP_MIN && abs(b - f) > SPLIT_GATE_GAP_PCT * max(f, 1e-9)) &&
        push!(items, ("gap", g, u, r, b - f, "file $(round(f, digits=1)), base $(round(b, digits=1)) USD m ($(round(100 * (b - f) / max(f, 1e-9), digits=1))%)$ex"))
    for ((g, u, r), v) in sort(collect(fu))
        bd = based(g, u, r, false); bi = based(g, u, r, true)
        isfinite(bd) || continue
        f = v[1] + v[2] * get(kimp, (g, r), 1.0)
        a = get!(tot, (g, r), zeros(2)); a .+= [f, bd + bi]
        flag!(g, u, r, f, bd + bi, "; home file $(round(v[1], digits=1)) base $(round(bd, digits=1)), imported file $(round(v[2] * get(kimp, (g, r), 1.0), digits=1)) base $(round(bi, digits=1))")
    end
    for ((g, r), a) in sort(collect(tot))
        flag!(g, "ALL", r, a[1], a[2])
    end
    # imp: the file's own consistency, use-row imports against its trade rows.
    # The gap check above scales use-row imports to the trade total, so a file whose use rows
    # import more than its trade (e.g. use rows importing three times the trade) passes it;
    # this item catches that. Use rows may be at the exporter's or the importer's prices (tools
    # and advanced logic at fob), so the band runs from trade at the exporter's prices to trade
    # at the importer's (parent vmsb / vxsb), widened by IMP_TOL because the builder values chip use
    # rows with the region's average electronics markup, not route by route (in the split files
    # up to 2.5% above, e.g. Vietnam icl 30.9bn against 30.4bn); outside it by more than GAP_PCT
    # and GAP_MIN is an item.
    for k in sort(collect(union(keys(ui), keys(tw))))
        g, r = k; u = get(ui, k, 0.0); lo, hi = haskey(tw, k) ? (tw[k][1], tw[k][2]) : (0.0, 0.0)
        dev = u > hi * (1 + SPLIT_GATE_IMP_TOL) ? u - hi : u < lo * (1 - SPLIT_GATE_IMP_TOL) ? u - lo : 0.0
        (abs(dev) > SPLIT_GATE_GAP_MIN && abs(dev) > SPLIT_GATE_GAP_PCT * max(lo, 1e-9)) &&
            push!(items, ("imp", g, "ALL", r, dev, "use-row imports $(round(u, digits=1)) against trade $(round(lo, digits=1)) (exporter's prices) to $(round(hi, digits=1)) (importer's) USD m"))
    end
    return items
end

function split_gate!(hData0, D, S, file, lg, goods; accepted_dir=joinpath(dirname(file), "split_accepted"), strict=true)
    items = split_gate_items(hData0, D, S, file, lg, goods)
    af = joinpath(accepted_dir, basename(file) * ".accepted.csv")
    acc = Dict{NTuple{4,String},String}()
    if isfile(af)
        ls = collect(eachline(af)); h = split(ls[1], ",")
        h[1:5] == ["check", "good", "buyer", "region", "reason"] || error("split gate: bad header in $af")
        for l in ls[2:end]
            isempty(strip(l)) && continue
            q = split(l, ","; limit=5)
            length(q) == 5 && !isempty(strip(q[5])) || error("split gate: an accepted item without a reason in $af: $l")
            acc[(String(q[1]), String(q[2]), String(q[3]), String(q[4]))] = String(q[5])
        end
    end
    bad = 0; seen = Set{NTuple{4,String}}()
    println("SPLIT GATE ($(basename(file))): $(length(items)) items above the thresholds (clip > $(SPLIT_GATE_CLIP_MIN), gap > $(100 * SPLIT_GATE_GAP_PCT)% and $(SPLIT_GATE_GAP_MIN) USD m); accepted list $(isfile(af) ? af : "(none)")")
    for (c, g, u, r, v, t) in items
        k = (c, g, u, r); push!(seen, k)
        if haskey(acc, k)
            println("  accepted  $c $g $u $r $(round(v, digits=1)): $t | $(acc[k])")
        else
            bad += 1
            println("  NOT ACCEPTED  $c $g $u $r $(round(v, digits=1)): $t")
        end
    end
    for k in keys(acc)
        k in seen || k[1] == "feed" || println("  stale accepted item (not above the thresholds): ", join(k, " "))   # feed items belong to feed_gate!
    end
    bad == 0 || !strict || error("split gate: $bad items above the thresholds are not in the accepted list ($af); fix the file or accept each with a reason")
    bad == 0 || println("SPLIT GATE: not strict, not stopped: $bad items above the thresholds are not accepted (the run goes on; the gate stops a run only with CHIP_ADV_NORM=1)")
    return items
end

# feed_gate!: the feedstock step (ree_split feed, CHIP_FEED_V2) must leave each
# mineral maker's value-added share at its feed-off value and its own-good share at or below k.
# Reads ree_split's "feedstock check" log entries; prints every failure and, when strict, stops.
function feed_gate!(lg; strict=true, tol=1e-9, file="", variant="", accepted_dir=isempty(file) ? "" : joinpath(dirname(file), "split_accepted"))
    bad = String[]; n = 0
    # wanted against achieved feed share of output, by good and region
    want = Dict{Tuple{String,String},Float64}(); got = Dict{Tuple{String,String},Float64}()
    # two-parent goods: the parts (e.g. sb, sb__chm) are fed at one share and merged;
    # wanted, achieved and clips are reported on the merged good
    base(g) = String(split(String(g), "__")[1])
    for x in lg
        x.what == "feedstock share wanted (k min(1; M/X))" && (want[(base(x.good), String(x.where))] = Float64(x.value))
        x.what == "feedstock share of output at the end (after any merge)" && (got[(String(x.good), String(x.where))] = Float64(x.value))
    end
    println("feed gate: feedstock share of output, wanted -> achieved on the final data (good region):")
    for k in sort(collect(keys(want)))
        println("  ", k[1], " ", k[2], " ", round(want[k], digits=3), " -> ", round(get(got, k, 0.0), digits=3))
    end
    # every feedstock clip is an item that must be in the file's accepted list
    acc = Set{NTuple{4,String}}()
    # a variant has its own list of feed items, whose reasons quote its shares
    af = isempty(file) ? "" : joinpath(accepted_dir, basename(file) * (isempty(variant) ? "" : "." * variant) * ".accepted.csv")
    !isempty(variant) && !isfile(af) && error("feed gate: no accepted list for variant $variant ($af)")
    if !isempty(af) && isfile(af)
        for l in Iterators.drop(eachline(af), 1)
            q = split(l, ","; limit=5); length(q) == 5 && push!(acc, (String(q[1]), String(q[2]), String(q[3]), String(q[4])))
        end
    end
    short = Dict{Tuple{String,String},Float64}()
    for x in lg
        x.what == "feedstock clipped (USD m short)" || continue
        kk = (base(x.good), String(x.where)); short[kk] = get(short, kk, 0.0) + Float64(x.value)
    end
    for ((g, r), v) in sort(collect(short))
        if ("feed", g, "", r) in acc
            println("  accepted  feed $g $r $v")
        else
            push!(bad, "feedstock clip not accepted: $g $r (USD m short $v; wanted $(round(get(want, (g, r), NaN), digits=3)), achieved $(round(get(got, (g, r), NaN), digits=3)))")
        end
    end
    for x in lg
        if x.what == "feedstock check: value-added share before, after"
            n += 1; (b, a) = x.value
            a < b * (1 - tol) && push!(bad, "value-added share fell: $(x.good) $(x.where) $(round(b, sigdigits=4)) -> $(round(a, sigdigits=4))")
        elseif x.what == "feedstock check: own-good share, k"
            (o, k) = x.value
            o > k * (1 + tol) && push!(bad, "own-good share above k: $(x.good) $(x.where) $(round(o, sigdigits=4)) > $k")
        end
    end
    for x in lg
        startswith(x.what, "feedstock capped") && println("feed gate: cap binds, $(x.good) $(x.where): $(x.what) $(x.value)")
    end
    println("feed gate: ", n, " maker columns checked, ", length(bad), " failures")
    foreach(b -> println("  FEED GATE ", strict ? "FAIL " : "NOT STRICT ", b), bad)
    strict && !isempty(bad) && error("feed gate: $(length(bad)) mineral makers' columns break the feed rule (see above)")
    return bad
end

# floor_gate!: no firm cell of a carved good (its row, or its maker's
# column) may be positive and below the floor after ree_split (firm_floor); final-demand and trade
# cells below it are printed only (such cells also occur in data that calibrate normally).
function floor_gate!(D, goods; floor=1e-9, strict=true)
    carved = Set(first.(goods)); bad = String[]; other = Dict{String,Int}()
    for k in ("vdfb", "vmfb")
        A = names(D[k], 2); C = names(D[k], 1); R = names(D[k], 3)
        for r in R, a in A, c in C
            (c in carved || a in carved) || continue
            x = D[k][c, a, r]; 0 < x < floor && push!(bad, "$k $c $a $r $x")
        end
    end
    for k in ("vdpb", "vmpb", "vdgb", "vmgb", "vdib", "vmib", "vxsb")
        haskey(D, k) || continue
        v = D[k]; nm = names(v)
        other[k] = count(I -> 0 < v.array[I] < floor && nm[1][I[1]] in carved, CartesianIndices(v.array))
    end
    println("floor gate: ", length(bad), " firm cells of carved goods in (0, $floor); final demand and trade, printed only: ", other)
    foreach(b -> println("  FLOOR GATE ", strict ? "FAIL " : "NOT STRICT ", b), first(bad, 30))
    strict && !isempty(bad) && error("floor gate: $(length(bad)) firm cells of carved goods below $floor")
    return bad
end

# cost_gate!: every maker's re-mixed cost column (chip makers
# icl, icm, ica and toolmakers tol) against its table, all nine cost groups, both directions, every region.
# Reads ree_split's "cost check: group share of the re-mixed column, table, new, before" entries. A group whose
# share differs from the table by more than `tol` (absolute share of the re-mixed column) fails unless the
# item is in <file>.costmix.accepted.csv (check,good,buyer,region,reason with check=costmix, buyer=group).
# Prints the blend weight (share of the column left at the parent's mix) per maker and region, and labour and
# capital (table, new, before the re-mix) for every maker in the nine table_regions (the five regions with a
# national table and four hub regions).
function cost_gate!(lg; tol=0.02, strict=true, file="", accepted_dir=isempty(file) ? "" : joinpath(dirname(file), "split_accepted"),
                    table_regions=("twn", "kor", "usa", "jpn", "chn", "asia_cn", "asia_us", "oth_allies", "vnm"))
    acc = Set{NTuple{3,String}}()
    af = isempty(file) ? "" : joinpath(accepted_dir, basename(file) * ".costmix.accepted.csv")
    if !isempty(af) && isfile(af)
        for l in Iterators.drop(eachline(af), 1)
            q = split(l, ","; limit=5); length(q) == 5 && q[1] == "costmix" && push!(acc, (String(q[2]), String(q[3]), String(q[4])))
        end
    end
    chk = [(String(x.good), split(String(x.where))..., x.value) for x in lg if x.what == "cost check: group share of the re-mixed column, table, new, before"]
    isempty(chk) && (println("cost gate: no re-mixed cost columns"); return String[])
    atlim = Set{Tuple{String,String}}(); cause = Dict{Tuple{String,String},String}()
    for x in lg
        x.what == "chip cost v2: group at its limit" && push!(atlim, (String(x.good), String(x.where)))
        x.what == "chip cost v2: shortfall of the short groups placed here (USD m; short groups)" && (cause[(String(x.good), String(x.where))] = "takes USD $(round(x.value[1], digits=1))m short in $(x.value[2])")
        startswith(x.what, "chip cost v2: group short") && println("cost gate: short ", x.good, " ", x.where, ": want ", round(x.value[1], digits=1), ", limit ", round(x.value[2], digits=1), ", pool ", round(x.value[3], digits=1), ", makers now ", round(x.value[4], digits=1), ", parent before ", round(x.value[5], digits=1))
        startswith(x.what, "chip cost v2: shortfall placed in the factors") && println("cost gate: FACTOR FILL ", x.where, ": USD ", round(x.value, digits=1), "m of the short groups (", x.good, ") went to labour/capital (no non-factor room)")
    end
    println("cost gate: share of each maker's re-mixed column by group, table -> new (before), with limit or where the shortfall went, in the table regions and hubs:")
    for (m, g, r, v) in sort(chk)
        r in table_regions || continue
        tag = (g, r) in atlim ? "  at its pool limit" : haskey(cause, (g, r)) ? "  " * cause[(g, r)] : ""
        println("  ", m, " ", r, " ", rpad(g, 4), round(v[1], digits=3), " -> ", round(v[2], digits=3), " (", round(v[3], digits=3), ")", tag)
    end
    bad = String[]; nacc = 0; nlim = 0
    for (m, g, r, v) in chk
        d = v[2] - v[1]
        abs(d) <= tol && continue
        if d < 0 && (g, r) in atlim
            nlim += 1; continue
        end
        if (m, g, r) in acc
            nacc += 1
        else
            push!(bad, "$m $g $r table $(round(v[1], digits=3)) new $(round(v[2], digits=3)) (before $(round(v[3], digits=3)))" * (haskey(cause, (g, r)) ? ": " * cause[(g, r)] : ""))
        end
    end
    println("cost gate: ", length(chk), " maker-group-region shares checked (tolerance ", tol, "), ", nlim, " below table at their pool limit, ", nacc, " accepted, ", length(bad), " failures")
    foreach(b -> println("  COST GATE ", strict ? "FAIL " : "NOT STRICT ", b), bad)
    strict && !isempty(bad) && error("cost gate: $(length(bad)) cost shares off their table (see above; accept each with a reason in $af)")
    return bad
end
