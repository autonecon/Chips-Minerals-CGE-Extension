# Chip and AI measures from a run_link.jl runs file, every year, every region:
#   julia --project=. scenarios/ai_ci_link/extract_link.jl RUNS.jls OUT.csv
# Rows: scenario, year, region, measure, baseline, value (the scenario's), pct_gap
# (100 x (value / baseline - 1), the scenario against the baseline of the same year).
# Measures
#   ai_tasks          AI tasks done (Σ at_qk over occupations and activities; in units
#                     of the median task), 0 in the no-AI baseline (pct_gap blank)
#   ai_spend          what those tasks cost (Σ at_qk at_pk / A_K), USD m at base prices
#   ai_cost_per_task  ai_spend / ai_tasks
#   ai_tasks_home, ai_tasks_imp, ai_imp_bundle, ai_imp_price  (AI import channel buyers) home and
#                     imported tasks, the import bundle and its price; ai_exp_bundle (suppliers) AI exports
#   ai_hw_buy         the chips AI buys in the year, USD m at first-year prices (add to the GDP gap)
#   ai_hw_ica, ai_hw_icl, ai_hw_icm  the same by chip good (a hardware quantity to
#                     set against compute data in H100e; quantities at first-year prices, so a cap's
#                     wedge in the purchase price is not counted as more hardware)
#   pms_<g>           price of imports of g (ree, mag, ga, icl, icm), pds_<g> home price
#   qo_<a>            output of activity a (icl, icm, icmb, elc, ict, mvh); qc_icm with CHIP_ICMB (memory made by both)
#   ai_eq_buy         AI's other equipment bought in the year through ICT (AI_EQUIP_MIX: eeq, mach,
#                     elc, con), USD m at first-year prices (investment in national accounts, as ai_hw_buy)
#   income            regional income y (current prices), for EV-scale comparisons
#   gdp_fy            real GDP, USD m at first-year prices (calculate_gdp; leaves out AI's hardware)
#   gdp_ai_fy         gdp_fy + ai_hw_buy + ai_eq_buy: real GDP with AI's hardware and equipment as investment
#                     (the GDP measure for runs with AI hardware)
#   qo_petro_all, va_petro_all  refining (petro + petro_re, its magnet-dependent part): output
#                     and value added at first-year prices (to report the refining share
#                     of a rare-earth loss separately; its GDP contribution = change in va / GDP)
#   cap_rent_imp      the importer's cap rent: Σ over critical goods (ree, mag, ga, ge, sb, ica, icl,
#                     icm, tol) and sources of (tms − baseline tms) × pcif × qxs, USD m current prices
#                     (rent_importer caps put their wedge on tms; compare it with EV,
#                     with the bound where the rent is wasted, EV minus the rent)
#   deny_rev          the price-form denial's premium on the named buyers (tfm), USD m current prices
#   deny_rev_transferred  on LINK_RENT_EXPORTER runs: the same premium, already paid to the capped sellers
#                     through at_xfer in the solve (in the importer's EV already: do not net it again)
#   at_xfer           income transfer received (+) / paid (−) in the solve, USD m current prices; on
#                     LINK_RENT_EXPORTER runs it must sum to zero over regions (the script errors otherwise)
#   cap_rent_exp      the exporter's cap rent (the mineral caps without
#                     LINK_RENT_IMPORTER put their wedge on the exporter's txs): Σ over critical goods
#                     and destinations of qxs × pfob × (1 − baseline txs / txs), USD m current prices
#                     (the form RareEarthNest uses for routed fees). Flows of a LINK_TAX fee are left out
#                     when LINK_TAX is set in the environment as in the run (else they count here).
#   fee_rev           the LINK_TAX fee revenue (same form, the fee's flows only), booked to the regions
#                     that receive it: LINK_TAX_TO in equal shares, else the exporter. Blank without LINK_TAX.
#                     Set LINK_TAX, LINK_TAX_TO (and REGIONS_CSV if not the default) as in the run; the run's
#                     file name carries both, and a mismatch is an error.
#   fee_paid          with LINK_TAX_TO: the exporter's gross fee, paid over to the receivers (at_xfer)
#   cap_floor_owner_loss  with CHIP_CAPFLOOR: chip makers' held capital's loss, Σ (1 − λk) pe qes + pe idle,
#                     USD m current prices (part of the rent split: wasted / kept / to China)
# AI's own measures compare to the AI-alone run (another file), not to this baseline.
using Serialization, NamedArrays, SHA
include(joinpath(@__DIR__, "..", "..", "GTAP-modules", "GTAPModules.jl"))
f(x) = (v = Float64(x); isfinite(v) ? v : NaN)
path, out = ARGS
s = deserialize(path)
# a static runs file (SPEC=static): the baseline is the 2022 data base, each
# scenario its STATIC_YEAR solve, reported under that year (as report_runs.jl)
if !haskey(s, :baseline)
    st = [k for k in keys(s) if s[k] isa NamedTuple && hasproperty(s[k], :static)]
    isempty(st) && error("no baseline and no static scenarios in $path")
    sy = only(unique(s[k].year for k in st))
    s[:baseline] = (; states=Dict(sy => s[:cal]))
    foreach(k -> (s[k] = (; policy=Dict(sy => s[k].static))), st)
end
B = s[:baseline].states
# LINK_TAX fee flows (good, source, destination) and receivers, as run_link.jl reads them (cap_rent_exp, fee_rev)
const RCSV = get(ENV, "REGIONS_CSV", "inputs/regions.csv")
blocx(b) = [String(f[1]) for f in (split(l, ",") for l in Iterators.drop(eachline(RCSV), 1)) if f[2] == b]
regx(x) = x == "US_BLOC" ? blocx("us_bloc") : x == "CN_BLOC" ? blocx("cn_bloc") : x == "ALL" ? [String(split(l, ",")[1]) for l in Iterators.drop(eachline(RCSV), 1)] : String.(split(x, "-"))
const FEE = Set{Tuple{String,String,String}}()
for x in filter(!isempty, strip.(split(get(ENV, "LINK_TAX", ""), ";")))
    q = strip.(split(x, ":")); length(q) == 4 || error("LINK_TAX: $x is not good:sources:destinations:t")
    for a in regx(q[2]), b in regx(q[3]); a != b && push!(FEE, (String(q[1]), a, b)); end
end
const FEE_TO = filter(!isempty, String.(split(get(ENV, "LINK_TAX_TO", ""), "-")))
isempty(FEE_TO) || !isempty(FEE) || error("LINK_TAX_TO needs LINK_TAX")
# the runs file does not store LINK_TAX. Its name does only when the settings tag is short
# (run_link.jl OUT_TAG _tax<sha8>, _taxto<regions>; long tags become _cfg<digest>): check it then, and
# otherwise take the environment as given (set LINK_TAX and LINK_TAX_TO as in the run;
# a missing LINK_TAX would book the fee as cap rent)
let bn = basename(path), m = match(r"_tax([0-9a-f]{8})", bn), mt = match(r"_taxto([A-Za-z_\-]+?)(_ree|_cfg|_to[0-9]|$)", bn)
    want = haskey(ENV, "LINK_TAX") ? bytes2hex(sha256(ENV["LINK_TAX"]))[1:8] : nothing
    if occursin("_cfg", bn)
        println("note: settings tag is a digest in $(bn); fee flows taken from the environment: LINK_TAX=", get(ENV, "LINK_TAX", "(unset)"), " LINK_TAX_TO=", get(ENV, "LINK_TAX_TO", "(unset)"))
    else
        (m === nothing ? nothing : m.captures[1]) == want || error("LINK_TAX in the environment does not match the run ($(bn)): set it exactly as in the run")
        (mt === nothing ? String[] : String.(split(mt.captures[1], "-"))) == FEE_TO || error("LINK_TAX_TO in the environment does not match the run ($(bn))")
    end
end
B0 = B[minimum(keys(B))]
# exporter-kept chip premium: the runs file name carries _rexp/_rexpchip unless the settings tag is a digest
# (_cfg), when the run's environment (LINK_RENT_EXPORTER) says it
const REXP = occursin("_rexp", basename(path)) || !isempty(strip(get(ENV, "LINK_RENT_EXPORTER", "")))
REXP && println("note: exporter keeps the chip premium (LINK_RENT_EXPORTER): deny_rev is also written as deny_rev_transferred")
# ai_hw_buy / ai_eq_buy of a state d in region r (USD m at first-year prices): the chips and other
# equipment AI buys through ICT, ICT's purchases less its own use (see the measures above)
function aihw(d, r, comm)
    hb, he, per = 0.0, 0.0, Dict{String,Float64}()
    for g in ("ica", "icl", "icm")
        g in comm || continue
        qd, qm, pd, pm = f(d["qfd"][g, "ict", r]), f(d["qfm"][g, "ict", r]), f(d["pfd"][g, "ict", r]), f(d["pfm"][g, "ict", r])
        if g == "icm"
            # memory: AI may source it apart from the host (AI_MEM_FROM=hbm), when pfa is the
            # host's own price, not the average. AI's spend is exact in value (all purchases less
            # the host's own), deflated by the price index of ICT's whole memory basket
            # (neither the host's price nor ICT's own
            # home/import substitution may leak into AI's quantity)
            v = qd * pd + qm * pm - f(d["pfa"][g, "ict", r]) * f(d["qfa"][g, "ict", r])
            ix = (qd * pd + qm * pm) / (qd * f(B0["pfd"][g, "ict", r]) + qm * f(B0["pfm"][g, "ict", r]))
            x = v / ix
        else   # pooled goods: the composite quantity less ICT's own, at the first-year price
            x = ((qd * pd + qm * pm) / f(d["pfa"][g, "ict", r]) - f(d["qfa"][g, "ict", r])) * f(B0["pfa"][g, "ict", r])
        end
        isfinite(x) && (hb += x)
        per[g] = isfinite(x) ? x : NaN
    end
    for g in ("eeq", "mach", "elc", "con")
        g in comm || continue
        tot = (f(d["qfd"][g, "ict", r]) * f(d["pfd"][g, "ict", r]) + f(d["qfm"][g, "ict", r]) * f(d["pfm"][g, "ict", r])) / f(d["pfa"][g, "ict", r])
        x = tot - f(d["qfa"][g, "ict", r])
        isfinite(x) && (he += x * f(B0["pfa"][g, "ict", r]))
    end
    hb, he, per
end
# gdp_fy / gdp_ai_fy: GDP at first-year prices (calculate_gdp,
# missing flows as zero), and the same plus AI's hardware and equipment purchases (ai_hw_buy +
# ai_eq_buy), which the model books as ICT's inputs so its GDP leaves out; national accounts count
# them as investment. gdp_ai_fy is the GDP measure for runs with AI hardware.
function gdpclean(d)
    out = copy(d)
    for k in ("qga", "qpa", "qia", "qst", "qxs", "pga", "ppa", "pia", "pds", "pfob", "pcif")
        haskey(out, k) || continue
        a = copy(out[k]); foreach(i -> (a[i] isa Number && isfinite(a[i])) || (a[i] = 0.0), eachindex(a)); out[k] = a
    end
    out
end
scen = sort([k for k in keys(s) if s[k] isa NamedTuple && hasproperty(s[k], :policy)])
open(out, "w") do io
    println(io, "scenario,year,region,measure,baseline,value,pct_gap")
    for sc in scen, y in sort(collect(keys(s[sc].policy)))
        haskey(B, y) || continue
        b, d = B[y], s[sc].policy[y]
        regs = string.(names(d["pds"])[2]); comm = string.(names(d["pds"])[1]); acts = string.(names(d["qo"])[1])
        GDPOK = haskey(s, :sets)
        if GDPOK
            C0 = gdpclean(B0)
            GB = GlobalTradeAnalysisProjectModelV7.calculate_gdp(sets=s[:sets], data0=C0, data1=gdpclean(b))
            GD = GlobalTradeAnalysisProjectModelV7.calculate_gdp(sets=s[:sets], data0=C0, data1=gdpclean(d))
        end
        if haskey(d, "at_xfer")   # exporter-kept premium: China's payment = the sellers' receipts, so Σ at_xfer = 0
            xs = [f(d["at_xfer"][r]) for r in regs]; xs = xs[isfinite.(xs)]; ok = abs(sum(xs)) <= max(1e-3, 1e-6 * sum(abs, xs; init=0.0))
            ok || (REXP ? error("at_xfer of $sc $y sums to $(sum(xs)), not zero") : println("note: at_xfer of $sc $y sums to $(sum(xs))"))
        end
        for r in regs
            row(m, x0, x1) = println(io, join((sc, y, r, m, x0, x1, (isfinite(x0) && x0 != 0) ? round(100 * (x1 / x0 - 1), digits=6) : ""), ","))
            if haskey(d, "at_qk")
                oa = [(o, a) for o in string.(names(d["at_qk"])[1]) for a in string.(names(d["at_qk"])[2])]
                q = sum((f(d["at_qk"][o, a, r]) for (o, a) in oa if isfinite(f(d["at_qk"][o, a, r]))); init=0.0)
                c = sum((f(d["at_qk"][o, a, r]) * f(d["at_pk"][o, a, r]) / f(d["at_ak"][o, a, r]) for (o, a) in oa
                         if f(d["at_qk"][o, a, r]) > 0 && isfinite(f(d["at_pk"][o, a, r]))); init=0.0)
                row("ai_tasks", NaN, q); row("ai_spend", NaN, c); row("ai_cost_per_task", NaN, q > 0 ? c / q : NaN)
                # AI import channel (renting rows): a buyer's home and imported tasks
                # (Σ at_qh, Σ at_qi; task units, in the CES not additive to ai_tasks), its import
                # bundle and price (at_qim, at_pim); a supplier's AI exports (Σ over buyers of at_qij)
                if haskey(d, "at_qim")
                    rb = string.(names(d["at_qim"])[1])
                    if r in rb && isfinite(f(d["at_qim"][r]))
                        sq(k) = sum((v for v in (f(d[k][o, a, r]) for (o, a) in oa) if isfinite(v)); init=0.0)
                        row("ai_tasks_home", NaN, sq("at_qh")); row("ai_tasks_imp", NaN, sq("at_qi"))
                        row("ai_imp_bundle", NaN, f(d["at_qim"][r])); row("ai_imp_price", NaN, f(d["at_pim"][r]))
                    end
                    sj = string.(names(d["at_qij"])[2])
                    r in sj && row("ai_exp_bundle", NaN, sum((v for v in (f(d["at_qij"][x, r]) for x in rb) if isfinite(v)); init=0.0))
                end
                # ai_hw_buy: the chips AI buys in the year (through ICT), $m at the first year's
                # prices: ICT's home and imported purchases of each chip less its own use. The
                # model books them as ICT's inputs, so its GDP leaves them out; national accounts
                # count data-centre chips as investment: add this to the
                # region's GDP gap for GDP with AI hardware investment.
                if "ict" in acts
                    hb, he, per = aihw(d, r, comm)
                    for g in ("ica", "icl", "icm")
                        haskey(per, g) && row("ai_hw_" * g, NaN, per[g])
                    end
                    row("ai_hw_buy", NaN, hb)
                    row("ai_eq_buy", NaN, he)
                end
            end
            for g in ("ree", "mag", "ga", "ge", "sb", "yt", "w", "ica", "icl", "icm", "tol")
                g in comm || continue
                row("pms_" * g, f(b["pms"][g, r]), f(d["pms"][g, r])); row("pds_" * g, f(b["pds"][g, r]), f(d["pds"][g, r]))
            end
            for a in ("ica", "icl", "icm", "icmb", "elc", "ict", "mvh")   # icmb: China's memory back-end (CHIP_ICMB)
                a in acts && row("qo_" * a, f(b["qo"][a, r]), f(d["qo"][a, r]))
            end
            # CHIP_ICMB: own fab (qo_icm), back-end (qo_icmb) and the commodity they make together (qc_icm)
            if "icmb" in acts && haskey(d, "qc")
                row("qc_icm", f(b["qc"]["icm", r]), f(d["qc"]["icm", r]))
            end
            row("income", f(b["y"][r]), f(d["y"][r]))
            if GDPOK
                g0, g1 = f(GB[r]), f(GD[r])
                row("gdp_fy", g0, g1)
                if "ict" in acts && haskey(d, "at_qk")
                    hb0, he0, _ = haskey(b, "at_qk") ? aihw(b, r, comm) : (0.0, 0.0, nothing)
                    hb1, he1, _ = aihw(d, r, comm)
                    row("gdp_ai_fy", g0 + hb0 + he0, g1 + hb1 + he1)
                end
            end
            pa = [a for a in ("petro", "petro_re") if a in acts]
            if !isempty(pa)
                q(x, nm, pn) = sum((f(x[nm][a, r]) * f(B0[pn][a, r]) for a in pa if isfinite(f(x[nm][a, r])) && isfinite(f(B0[pn][a, r]))); init=0.0)
                row("qo_petro_all", q(b, "qo", "po"), q(d, "qo", "po")); # value added = factor use at first-year factor prices (Σ_e qfe pfe0; qva x pva
                # is not factor value added where GTAP-E nests energy with capital)
                va(x) = sum((f(x["qfe"][e, a, r]) * f(B0["pfe"][e, a, r]) for a in pa for e in string.(names(x["qfe"])[1])
                             if isfinite(f(x["qfe"][e, a, r])) && isfinite(f(B0["pfe"][e, a, r]))); init=0.0)
                row("va_petro_all", va(b), va(d))
            end
            rent = 0.0
            for g in ("ree", "mag", "ga", "ge", "sb", "ica", "icl", "icm", "tol", "yt", "w"), s in regs
                (g in comm && s != r) || continue
                w = f(d["tms"][g, s, r]) - f(b["tms"][g, s, r]); v = f(d["pcif"][g, s, r]) * f(d["qxs"][g, s, r])
                (isfinite(w) && isfinite(v)) && (rent += w * v)
            end
            row("cap_rent_imp", NaN, rent)
            # deny_rev: the price-form denial's premium (LINK_DENY puts it on the named buyers' import tax
            # power tfm, booked as the importer's revenue): Σ critical goods and buyers of
            # (tfm − baseline tfm) × pms × qfm, USD m current prices
            dr = 0.0
            for g in ("ree", "mag", "ga", "ge", "sb", "ica", "icl", "icm", "tol", "yt", "w"), a in string.(names(d["tfm"])[2])
                g in comm || continue
                w = f(d["tfm"][g, a, r]) - f(b["tfm"][g, a, r]); v = f(d["pms"][g, r]) * f(d["qfm"][g, a, r])
                (isfinite(w) && isfinite(v)) && (dr += w * v)
            end
            row("deny_rev", NaN, dr)
            # LINK_RENT_EXPORTER (exporter keeps the chip premium): the buyer-cap premium in deny_rev is
            # already paid on to the capped sellers through at_xfer inside the solve, so the importer's EV already
            # carries it. deny_rev_transferred = that part; never net deny_rev from the importer's EV on these runs.
            REXP && row("deny_rev_transferred", NaN, dr)
            # at_xfer: income transfer received (+) or paid (−) by the region in the solve (exporter-kept premium,
            # CHIP_PREMIUM_TO, LINK_TAX_TO), USD m current prices; on LINK_RENT_EXPORTER runs Σ over regions = 0 (checked above)
            haskey(d, "at_xfer") && row("at_xfer", haskey(b, "at_xfer") ? f(b["at_xfer"][r]) : NaN, f(d["at_xfer"][r]))
            # cap_rent_exp / fee_rev: export-tax wedges above the baseline's, qxs pfob (1 − txs_b / txs)
            all(in(regs), FEE_TO) || error("LINK_TAX_TO: $(join(FEE_TO, ", ")) not all regions of the run")
            function xrent(d, b, g, a, t)   # 0 for a deleted or empty flow; a non-finite wedge on real trade is an error
                q = f(d["qxs"][g, a, t]); (isfinite(q) && q > 0) || return 0.0
                v = q * f(d["pfob"][g, a, t]) * (1 - f(b["txs"][g, a, t]) / f(d["txs"][g, a, t]))
                isfinite(v) || error("export-tax rent of $g $a->$t not finite (pfob or txs missing on a traded flow)")
                v
            end
            ce = 0.0
            for g in ("ree", "mag", "ga", "ge", "sb", "ica", "icl", "icm", "tol", "yt", "w"), t in regs
                (g in comm && t != r && !((g, r, t) in FEE)) || continue
                ce += xrent(d, b, g, r, t)
            end
            row("cap_rent_exp", NaN, ce)
            # cap_floor_owner_loss (the owners' loss is part
            # of the rent split): with CHIP_CAPFLOOR, what the chip makers' held capital loses against the region's
            # rental, Σ over floor goods of (1 − λk) pe qes(capital) + pe idle,
            # USD m current prices; baseline column = the same in the baseline (0 where no floor binds)
            if haskey(d, "re_kflam")
                function oloss(x)
                    haskey(x, "re_kflam") || return NaN
                    kl, ki = x["re_kflam"], x["re_kidle"]; pe = f(x["pe"]["capital", r]); v = 0.0
                    for g in string.(names(kl, 1))
                        l = f(kl[g, r]); i = f(ki[g, r]); q = f(x["qes"]["capital", g, r])
                        isfinite(l) && isfinite(q) && (v += (1 - l) * pe * q)
                        isfinite(i) && (v += pe * i)
                    end
                    v
                end
                row("cap_floor_owner_loss", oloss(b), oloss(d))
            end
            if !isempty(FEE)
                fr = 0.0
                if isempty(FEE_TO)
                    fr = sum((xrent(d, b, g, a, t) for (g, a, t) in FEE if a == r && g in comm && t in regs); init=0.0)
                elseif r in FEE_TO
                    fr = sum((xrent(d, b, g, a, t) for (g, a, t) in FEE if g in comm && a in regs && t in regs); init=0.0) / length(FEE_TO)
                end
                row("fee_rev", NaN, fr)
                # with LINK_TAX_TO the exporter pays its gross fee on (at_xfer): its side of the transfer
                isempty(FEE_TO) || row("fee_paid", NaN, sum((xrent(d, b, g, a, t) for (g, a, t) in FEE if a == r && g in comm && t in regs); init=0.0))
            end
        end
    end
end
println("wrote ", out)
