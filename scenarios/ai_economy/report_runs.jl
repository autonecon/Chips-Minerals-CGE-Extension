# Results tables from a saved AI runs file (ai_model.jl), so
# the tables can be rebuilt without solving again:
#   julia --project=. scenarios/ai_economy/report_runs.jl RUNS.jls OUT.csv
#
# Every number is the scenario minus the baseline IN THAT YEAR (never summed
# across years). Rows: scenario, year, region, measure, baseline, scenario,
# pct_gap (100 x (scenario / baseline - 1)) and gap_musd (scenario - baseline in
# US$ million at 2022 prices, for measures that have one).
#
# Measures
#   real_gdp           real GDP: the base-year (2022) GDP in US$ million at
#                      market prices (C + G + I + exports fob + transport
#                      margin exports - imports cif, all at agents' prices,
#                      as GTAP's expenditure GDP) times the run's real GDP index
#   real_consumption   private consumption volume: each year's quantities
#                      (qpa) valued at 2022 purchaser prices (2022 spending
#                      vdpp + vmpp over the 2022 quantity, by good)
#   real_wage_<occ>    wage of the occupation over the consumer price (pe/ppriv)
#   output_<sector>    output volume of the sector (qo), % gap only
# World rows (region "world") add up regional US$ m and take % from the sums.
# On a GTAP 10 runs file (name has _gtap10) the base values are GTAP 10's own
# 2014 values, so gap_musd is left blank and only the % gaps are meant to be read.
#   welfare_per_capita per-capita real national income of the regional household
#                      (u = y/(p*pop), fixed-weight price index), % gap only: a
#                      first-order approximation of equivalent variation over
#                      income. Includes government services; no income from
#                      savings invested abroad.
#   labour_income_per_capita  real labour income per person: all five
#                      occupations' income as received by the owner (pe x qe,
#                      after factor income tax) over the consumer price
#                      relative to its 2022 level (ppriv / ppriv_2022), per
#                      person: base-year (2022) US$ per person, % gap
#   capital_income_per_capita real capital income per person, the same way
#                      (gross of depreciation; capital owned where it is
#                      located, as in GTAP-RD)
#   capital_share      capital's share of all factor income received by
#                      owners (labour, capital, land, natural resources; each
#                      pes x qes summed over activities), in %; the pct_gap
#                      column holds the gap in PERCENTAGE POINTS
#   The welfare row deflates by its own fixed-weight index, these by ppriv.
#   employment_<occ>   employment by occupation (qe, in base-year wage units,
#                      so the % gap is the % gap in persons), % gap only
#   employment_total   all five occupations, each weighted by its base-year
#                      wage (the qe units), % gap only
#   labour_supply_<occ> sticky-wage runs (zero without switching, participation
#                      or hysteresis):
#                      the occupation's labour force, % gap from the baseline
#                      (100 x sw_sdev). Employment gap minus this gap = the
#                      employment-rate gap in % of the baseline labour force
#                      (approximately; positive = fewer jobless than in the
#                      baseline)
#   labour_force_wage_weighted sticky-wage runs: all occupations' labour force
#                      (each baseline employment x (1 + sw_sdev), in base-year
#                      wage units, so occupations are weighted by base-year
#                      pay, not headcount), % gap; moves mainly with
#                      participation or hysteresis on
#   jobless_gap_wage_weighted sticky-wage runs: 100 x (1 - employment / labour
#                      force), same wage weights: the gap in the jobless rate
#                      ABOVE the baseline's (which has none by construction:
#                      employment = the SSP labour force), in PERCENTAGE
#                      POINTS (pct_gap column); negative = employment above
#                      the supply path. Not a headcount unemployment rate.
#   labour_force_headcount, jobless_gap_headcount: the same two in numbers of
#                      people. Each occupation's base-year wage units are turned
#                      into people with its share of the region's employment
#                      in ILOSTAT (HEADCOUNT, default
#                      inputs/ai-economy/headcount_shares_map2.csv, built
#                      outside the model from ILOSTAT; peer-region fills for
#                      Canada, China, Korea and Taiwan, assumed) against its
#                      share of the region's 2022 labour in the model; people
#                      per wage unit are held at that 2022 ratio. Skipped when
#                      the file or a region is missing.
#   structural_jobless_target_headcount wage-curve runs (WAGE_CURVE): the
#                      jobless gap the wage rule steers to this year, above
#                      the region's normal rate, -100 x sw_jdev = 100 (u* -
#                      u0) / (1 - u0): in % of the labour force path, the same
#                      base as jobless_gap_headcount (headcount weights as
#                      above), so the two compare directly; in points of the
#                      labour force multiply by (1 - u0). The actual gap reaches
#                      it only once real wages stop moving (gap minus target =
#                      the yearly real-wage change / alpha), so report the
#                      target as the long-run measure; the difference is the
#                      short-run (cyclical) part.
# In runs with flexible wages employment is fixed, so its gaps are 0.
# Static runs files (SPEC=static): the baseline column is the 2022 data base,
# shown under the shock year (2035 by default); labour and capital are fixed,
# so employment gaps are 0 and the results are a short-run bound.
#
# REFERENCE=<scenario> (phase-in runs, ai_model.jl PHASE_IN): the gaps are
# taken against that scenario's path instead of the baseline, and the baseline
# itself is reported as a scenario named "baseline". With REFERENCE=no_ai:
# central = the whole AI effect, baseline = the effect of AI to date (2023-2025
# adoption, held). The "baseline" column then holds the reference's values.
using Serialization, NamedArrays
const HEADCOUNT = get(ENV, "HEADCOUNT", "inputs/ai-economy/headcount_shares_map2.csv")
function headcount_shares(path)
    out = Dict{Tuple{String,String},Float64}()
    isfile(path) || return out
    lines = readlines(path); hdr = split(lines[1], ",")
    ir, io, is = findfirst(==("region"), hdr), findfirst(==("occupation"), hdr), findfirst(==("share"), hdr)
    for l in lines[2:end]
        f = split(l, ",")
        out[(String(f[io]), String(f[ir]))] = parse(Float64, f[is])
    end
    out
end
include(joinpath(@__DIR__, "..", "..", "GTAP-modules", "GTAPModules.jl"))

fin(x) = (x isa Number && isfinite(x)) ? Float64(x) : 0.0

function base_gdp(d, regs, comm)
    out = Dict{String,Float64}()
    for r in regs
        dom = sum(fin(d[v][c, r]) for c in comm for v in ("vdpp", "vmpp", "vdgp", "vmgp", "vdip", "vmip"))
        x = sum(fin(d["vfob"][c, r, t]) for c in comm, t in regs)
        m = sum(fin(d["vcif"][c, s, r]) for c in comm, s in regs)
        out[r] = dom + x + fin(d["vst"][:, r] |> sum) - m
    end
    out
end
# 2022 purchaser price of each private good: 2022 spending over the 2022 quantity
price0(d, regs, comm) = Dict((c, r) => (q = fin(d["qpa"][c, r]); q > 0 ? (fin(d["vdpp"][c, r]) + fin(d["vmpp"][c, r])) / q : 0.0) for c in comm, r in regs)
cons_vol(d, p0, r, comm) = sum(p0[(c, r)] * fin(d["qpa"][c, r]) for c in comm)

# Static runs file (SPEC=static): no baseline path. The baseline is the 2022
# data base (cal; ai_model.jl checks that its re-solve reproduces it) and each
# scenario is the STATIC_YEAR shocks applied to it, reported under that year.
# Real GDP index = GDP at 2022 prices (calculate_gdp, as GTAP-RD's own index,
# missing flows as zero) over the data base's GDP.
function _gdp_clean(data)
    out = copy(data)
    for k in ("qga", "qpa", "qia", "qst", "qxs", "pga", "ppa", "pia", "pds", "pfob", "pcif")
        haskey(out, k) || continue
        a = copy(out[k]); foreach(i -> fin(a[i]) == a[i] || (a[i] = 0.0), eachindex(a)); out[k] = a
    end
    out
end
function static_as_paths!(s)
    cal = s[:cal]; regs = s[:regions]; c0 = _gdp_clean(cal)
    g0 = GlobalTradeAnalysisProjectModelV7.calculate_gdp(sets=s[:sets], data0=c0, data1=c0)
    rows(d) = [(; region=r, real_gdp_index=Float64(GlobalTradeAnalysisProjectModelV7.calculate_gdp(sets=s[:sets], data0=c0, data1=_gdp_clean(d))[r] / g0[r])) for r in regs]
    stat = [k for k in keys(s) if s[k] isa NamedTuple && hasproperty(s[k], :static)]
    sy = only(unique(s[k].year for k in stat))
    s[:baseline] = (; states=Dict(0 => cal, sy => cal), rows=[(; r..., year=y) for y in (0, sy) for r in rows(cal)])
    for k in stat
        # `policy` as a dynamic file's scenarios, so the report finds the static file's
        # scenarios
        s[k] = (; policy=Dict(sy => s[k].static), states=Dict(sy => s[k].static), rows=[(; r..., year=sy) for r in rows(s[k].static)])
    end
    s
end

function report(path, csv)
    s = deserialize(path)
    haskey(s, :baseline) || static_as_paths!(s)
    ref = get(ENV, "REFERENCE", "")
    B = s[:baseline]
    A = B   # the AI baseline: every run's sw_sdev is measured against it
    if !isempty(ref)
        haskey(s, Symbol(ref)) || error("REFERENCE=$ref: no such scenario in $path")
        R = s[Symbol(ref)]
        hasproperty(R, :policy) || error("REFERENCE=$ref is not a policy run (use no_ai)")
        get(R, :solved_to, maximum(keys(R.policy))) == maximum(keys(B.states)) || error("REFERENCE=$ref stopped early")
        # The baseline becomes a scenario; the reference takes the baseline's place.
        s[:baseline_vs_ref] = (; policy=B.states, rows=B.rows)
        B = (; states=R.policy, rows=R.rows)
    end
    y0 = minimum(keys(B.states))
    d0 = B.states[y0]
    regs = string.(names(d0["qo"])[2]); comm = string.(names(d0["qpa"])[1]); acts = string.(names(d0["qo"])[1])
    fac = string.(names(d0["qes"])[1])
    occ = filter(e -> !(e in ("land", "capital", "natres")), string.(names(d0["qe"])[1]))
    gdp0, p0 = base_gdp(d0, regs, comm), price0(d0, regs, comm)
    musd = !occursin("_gtap10", basename(path))
    hs = headcount_shares(HEADCOUNT)
    # people per base-year wage unit, by occupation and region (up to a
    # regional scale, which cancels in the % gaps)
    kpp = Dict{Tuple{String,String},Float64}()
    for r in regs
        all(e -> haskey(hs, (e, r)), occ) || continue
        q0 = sum(fin(d0["qe"][e, r]) for e in occ)
        foreach(e -> kpp[(e, r)] = hs[(e, r)] / (fin(d0["qe"][e, r]) / q0), occ)
    end
    idx(rows) = Dict((row.region, row.year) => row.real_gdp_index for row in rows)
    bidx = idx(B.rows)
    scen = sort([k for k in keys(s) if s[k] isa NamedTuple && hasproperty(s[k], :rows) && hasproperty(s[k], :policy) &&
        !(k in (:baseline, :baseline_no_ai)) && string(k) != ref])
    label(k) = k == :baseline_vs_ref ? "baseline" : string(k)
    years = sort([y for y in keys(B.states) if y > y0])
    open(csv, "w") do io
        println(io, "scenario,year,region,measure,baseline,scenario_value,pct_gap,gap_musd")
        line(sc, y, r, meas, b, v, m) = println(io, join((label(sc), y, r, meas, b, v, round(100 * (v / b - 1), digits=6), (m === nothing || !musd) ? "" : round(m, digits=3)), ","))
        for sc in scen
            S = s[sc]; P = S.policy; sidx = idx(S.rows); scn = label(sc)
            for y in years
                haskey(P, y) && haskey(sidx, (first(regs), y)) || continue
                b, d = B.states[y], P[y]
                wg = [0.0, 0.0]; wc = [0.0, 0.0]
                for r in regs
                    gb, gs = gdp0[r] * bidx[(r, y)], gdp0[r] * sidx[(r, y)]
                    line(sc, y, r, "real_gdp", gb, gs, gs - gb); wg .+= (gb, gs)
                    vb, vs = cons_vol(b, p0, r, comm), cons_vol(d, p0, r, comm)
                    line(sc, y, r, "real_consumption", vb, vs, vs - vb); wc .+= (vb, vs)
                    line(sc, y, r, "welfare_per_capita", fin(b["u"][r]), fin(d["u"][r]), nothing)
                    inc(x, es) = sum(fin(x["pe"][e, r]) * fin(x["qe"][e, r]) for e in es)
                    pc(x, es) = inc(x, es) / (fin(x["ppriv"][r]) / fin(d0["ppriv"][r])) / fin(x["pop"][r])
                    line(sc, y, r, "labour_income_per_capita", pc(b, occ), pc(d, occ), nothing)
                    line(sc, y, r, "capital_income_per_capita", pc(b, ("capital",)), pc(d, ("capital",)), nothing)
                    owned(x, e) = sum(fin(x["pes"][e, a, r]) * fin(x["qes"][e, a, r]) for a in acts)
                    ksh(x) = 100 * owned(x, "capital") / sum(owned(x, e) for e in fac)
                    println(io, join((scn, y, r, "capital_share", ksh(b), ksh(d), round(ksh(d) - ksh(b), digits=6), ""), ","))
                    line(sc, y, r, "employment_total", sum(fin(b["qe"][e, r]) for e in occ), sum(fin(d["qe"][e, r]) for e in occ), nothing)
                    if haskey(d, "sw_sdev") || haskey(b, "sw_sdev")
                        # sw_sdev is each run's labour supply against the AI baseline (A), so every
                        # path's labour force is A's employment times (1 + its own sw_sdev). The
                        # reference has its own gap (zero only when it is the AI baseline itself).
                        a = A.states[y]
                        sdv(x, e) = haskey(x, "sw_sdev") ? fin(x["sw_sdev"][e, r]) : 0.0
                        jdv(x, e) = haskey(x, "sw_jdev") ? fin(x["sw_jdev"][e, r]) : 0.0
                        lf(x, w) = sum(w(e) * fin(a["qe"][e, r]) * (1 + sdv(x, e)) for e in occ)
                        jl(x, w) = 100 * (1 - sum(w(e) * fin(x["qe"][e, r]) for e in occ) / lf(x, w))
                        unit(e) = 1.0
                        line(sc, y, r, "labour_force_wage_weighted", lf(b, unit), lf(d, unit), nothing)
                        jb, js = jl(b, unit), jl(d, unit)
                        println(io, join((scn, y, r, "jobless_gap_wage_weighted", jb, js, round(js - jb, digits=6), ""), ","))
                        if haskey(kpp, (first(occ), r))
                            kw(e) = kpp[(e, r)]
                            line(sc, y, r, "labour_force_headcount", lf(b, kw), lf(d, kw), nothing)
                            hb, hs_ = jl(b, kw), jl(d, kw)
                            println(io, join((scn, y, r, "jobless_gap_headcount", hb, hs_, round(hs_ - hb, digits=6), ""), ","))
                            if haskey(d, "sw_jdev") || haskey(b, "sw_jdev")
                                tg(x) = -100 * sum(kw(e) * fin(a["qe"][e, r]) * (1 + sdv(x, e)) * jdv(x, e) for e in occ) / lf(x, kw)
                                tb, ts = tg(b), tg(d)
                                println(io, join((scn, y, r, "structural_jobless_target_headcount", tb, ts, round(ts - tb, digits=6), ""), ","))
                            end
                        end
                    end
                    for e in occ
                        line(sc, y, r, "employment_" * e, fin(b["qe"][e, r]), fin(d["qe"][e, r]), nothing)
                        # sw_sdev is against the baseline; against a REFERENCE run, take the ratio of the two.
                        haskey(d, "sw_sdev") && (sb = haskey(b, "sw_sdev") ? fin(b["sw_sdev"][e, r]) : 0.0; sd = fin(d["sw_sdev"][e, r]);
                            println(io, join((label(sc), y, r, "labour_supply_" * e, 1 + sb, 1 + sd, round(100 * ((1 + sd) / (1 + sb) - 1), digits=6), ""), ",")))
                        line(sc, y, r, "real_wage_" * e, fin(b["pe"][e, r]) / fin(b["ppriv"][r]), fin(d["pe"][e, r]) / fin(d["ppriv"][r]), nothing)
                    end
                    for a in acts
                        line(sc, y, r, "output_" * a, fin(b["qo"][a, r]), fin(d["qo"][a, r]), nothing)
                    end
                end
                line(sc, y, "world", "real_gdp", wg[1], wg[2], wg[2] - wg[1])
                line(sc, y, "world", "real_consumption", wc[1], wc[2], wc[2] - wc[1])
            end
        end
    end
    println("wrote ", csv, " for scenarios ", join(label.(scen), " "), isempty(ref) ? "" : " (against $ref)")
end

report(ARGS[1], ARGS[2])
