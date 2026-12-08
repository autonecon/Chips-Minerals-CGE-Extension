# PARAM_FROZEN=<file.csv>: one parameter set for every scenario; a row (one run, as in reproduce/runs.tsv)
# differs from it only by its shock or by ONE named sensitivity. Off when unset.
# The file: key,class,central,sensitivities,item,basis,code_default (an unset key takes the code's default). Classes:
#   frozen  the row's value (unset = "") must equal central, or the one sensitivity PARAM_SENS names ("tag=value;...",
#           value * = any; "tag@fam|fam=value" scopes a tag to families); a named sensitivity must depart somewhere,
#           and only one tag per row
#   rule    "KEY+n": the key must equal another key's value + n (REE_EPS_YEAR = REE_START+5: epsilon timed from the cut);
#           a named sensitivity may give its own rule, "tag@fam=KEY+n", or a literal
#   ifset   if set, must equal central (rules that come with a shock, e.g. the tools rule)
#   family  central "family:value;..." by PARAM_FAMILY (chip | mineral | chipref | mineralref | chipfree | mineralfree):
#           the ...ref families are the AI-free reference rows and the ...free families the ceiling-free reference rows
#           (no pace start); together they form the reference chain whose outputs the other rows read; sensitivities as for frozen
#   open    no value set: a row with PARAM_FROZEN stops while any key is open
#   case, shock, ref  printed, not checked (rent cases, the shock itself, reference files keyed by ref_tag.jl)
# Every set environment key with a model prefix (CHIP_, LINK_, REE_, AI_, TOOLS_, CI_ and the run keys) must be in the
# file: a switch cannot enter a run unclassified. Prints the file's sha and the hash of the checked set.
using SHA
function _pf_fields(l)
    out = String[]; buf = IOBuffer(); q = false
    for ch in l
        if ch == '"'
            q = !q
        elseif ch == ',' && !q
            push!(out, String(take!(buf)))
        else
            print(buf, ch)
        end
    end
    push!(out, String(take!(buf)))
    out
end
# a sensitivity entry is "tag=value" (any family) or "tag@fam|fam=value" (only rows of those families; e.g.
# tag@mineral, so a tag meant for one family cannot pass on another row). value * = any.
const _PF_FAMS = ("chip", "mineral", "chipref", "mineralref", "chipfree", "mineralfree")
function _pf_sens_ok(sl, sens, fam, v)
    for s in filter(!isempty, strip.(split(sl, ";")))
        occursin("=", s) || error("PARAM_FROZEN: bad sensitivity entry $s")
        t, w = strip.(split(s, "="; limit=2))
        fams = nothing
        if occursin("@", t)
            t, fs = strip.(split(t, "@"; limit=2)); fams = strip.(split(fs, "|"))
            all(in(_PF_FAMS), fams) || error("PARAM_FROZEN: unknown family in sensitivity $s")
        end
        t == sens && (fams === nothing || fam in fams) && (w == "*" || w == v) && return true
    end
    false
end
function param_frozen_check()
    haskey(ENV, "PARAM_FROZEN") || return nothing
    path = ENV["PARAM_FROZEN"]; isfile(path) || error("PARAM_FROZEN: no file $path")
    ls = collect(eachline(path)); _pf_fields(ls[1]) == ["key", "class", "central", "sensitivities", "item", "basis", "code_default"] || error("PARAM_FROZEN: bad header in $path")
    rows = Dict{String,NTuple{4,String}}()
    for l in ls[2:end]
        isempty(strip(l)) && continue
        f = _pf_fields(l); length(f) == 7 || error("PARAM_FROZEN: bad row $l")
        haskey(rows, f[1]) && error("PARAM_FROZEN: $(f[1]) twice")
        f[2] in ("frozen", "ifset", "family", "rule", "open", "case", "shock", "ref") || error("PARAM_FROZEN: unknown class $(f[2]) for $(f[1])")
        rows[f[1]] = (f[2], f[3], f[4], f[7])
    end
    # the code_default column against the code: every literal default of the key in
    # scenarios/ai_ci_link/*.jl (get(ENV, "K", "d") and the settings table's "K" => "d"), empty ones aside, must be one
    # value and equal the column; a key with no literal default has an empty column. A default that differs from the column fails here.
    let src = join((read(f, String) for f in readdir(@__DIR__; join=true) if endswith(f, ".jl")), "\n"), dbad = String[]
        for (k, r) in rows
            ds = Set{String}()
            for m in eachmatch(Regex("get!?\\(ENV, \"" * k * "\", \"([^\"]*)\"\\)"), src); push!(ds, m[1]); end
            for m in eachmatch(Regex("\"" * k * "\" => \"([^\"]*)\""), src); push!(ds, m[1]); end
            ne = filter(d -> !isempty(d) && d != "(unset)", ds)   # "(unset)" is a print placeholder, not a default
            length(ne) > 1 && push!(dbad, "$k has two code defaults: $(join(sort(collect(ne)), " / "))")
            want = isempty(ne) ? "" : first(ne)
            r[4] == want || push!(dbad, "$k code_default $(isempty(r[4]) ? "(empty)" : r[4]) but the code's default is $(isempty(want) ? "(none)" : want)")
        end
        isempty(dbad) || error("PARAM_FROZEN: code_default column out of step with the code:\n  " * join(sort(dbad), "\n  "))
    end
    sens = strip(get(ENV, "PARAM_SENS", "")); fam = strip(get(ENV, "PARAM_FAMILY", ""))
    fam in _PF_FAMS || error("PARAM_FROZEN needs PARAM_FAMILY=$(join(_PF_FAMS, ", ")) (free: the ceiling-free reference row; ref: the AI-free reference row)")
    opens = sort([k for (k, r) in rows if r[1] == "open"])
    isempty(opens) || error("PARAM_FROZEN: the set still has open keys ($(join(opens, ", "))); no run starts until each has a value")
    # AUG_ENDOGENOUS and AK_PATH (switches read in scenarios/ai_economy/ai_model.jl, so their
    # code_default column is empty: unset = off) are run keys too: a row that sets one needs it in the frozen file
    runkeys = ("SPEC", "ADOPTION", "TASKS", "ELY_SHARE", "AK_GROWTH", "AUG_ENDOGENOUS", "AK_PATH")
    model(k) = any(p -> startswith(k, p), ("CHIP_", "LINK_", "REE_", "AI_", "TOOLS_", "CI_")) || k in runkeys
    bad = String[]; dep = String[]; checked = String[]
    for k in sort([k for k in keys(ENV) if model(k)])
        haskey(rows, k) || push!(bad, "$k is set but not in the frozen file")
    end
    for k in sort(collect(keys(rows)))
        cls, cen, sl, cd = rows[k]; v = get(ENV, k, cd)   # unset = the code's default (code_default column)
        if cls == "frozen"
            if v != cen
                ok = _pf_sens_ok(sl, sens, fam, v)
                ok ? push!(dep, "$k=$v") : push!(bad, "$k=$(isempty(v) ? "(unset)" : v), frozen $(isempty(cen) ? "(unset)" : cen)$(isempty(sens) ? "" : " (PARAM_SENS=$sens does not allow it)")")
            end
            push!(checked, "$k=$v")
        elseif cls == "rule"
            # "KEY+n": this key = that key's value (or its code default) + n, resolved per row (e.g. REE_EPS_YEAR = REE_START+5)
            m = match(r"^([A-Z_0-9]+)\+(\d+)$", cen); m === nothing && error("PARAM_FROZEN: rule $cen for $k is not KEY+n")
            base = get(ENV, m[1], haskey(rows, m[1]) ? rows[m[1]][4] : "")
            want = string(parse(Int, base) + parse(Int, m[2]))
            # a named sensitivity may depart (e.g. one that brings epsilon/sigma 2 years sooner):
            # its value is a rule of its own ("tag@fam=KEY+n"), resolved per row as the central rule is, or a literal
            if v != want
                slr = join([let mm = match(r"^(.*=)\s*([A-Z_0-9]+)\+(\d+)\s*$", strip(x))
                                mm === nothing ? x : mm[1] * string(parse(Int, get(ENV, mm[2], haskey(rows, mm[2]) ? rows[mm[2]][4] : "")) + parse(Int, mm[3]))
                            end for x in split(sl, ";")], ";")
                _pf_sens_ok(slr, sens, fam, v) ? push!(dep, "$k=$v") : push!(bad, "$k=$(v), rule $cen gives $want$(isempty(sens) ? "" : " (PARAM_SENS=$sens does not allow it)")")
            end
            println("PARAM_FROZEN rule $k = $cen = $want (row: $v)")
            push!(checked, "$k=$cen")
        elseif cls == "ifset"
            # a named sensitivity may depart (e.g. CHIP_TOOLS_MOVE), as for frozen keys
            isempty(v) || v == cen || (_pf_sens_ok(sl, sens, fam, v) ? push!(dep, "$k=$v") : push!(bad, "$k=$v, frozen $cen when set$(isempty(sens) ? "" : " (PARAM_SENS=$sens does not allow it)")"))
            push!(checked, "$k=$v")
        elseif cls == "family"
            want = Dict(String(strip(a)) => String(strip(b)) for (a, b) in (split(x, ":"; limit=2) for x in split(cen, ";")))
            haskey(want, fam) || error("PARAM_FROZEN: $k has no value for family $fam")
            if v != want[fam]
                ok = _pf_sens_ok(sl, sens, fam, v)
                ok ? push!(dep, "$k=$v") : push!(bad, "$k=$(isempty(v) ? "(unset)" : v), frozen $(isempty(want[fam]) ? "(unset)" : want[fam]) for $fam rows$(isempty(sens) ? "" : " (PARAM_SENS=$sens does not allow it)")")
            end
            push!(checked, "$k=$v")
        else
            # a ceiling-free row (chipfree / mineralfree) escapes the pace ceiling, so it carries no shock:
            # every shock-class key but the run's dates stays at its code default
            (cls == "shock" && endswith(fam, "free") && !(k in ("LAST_YEAR", "REE_START")) && haskey(ENV, k) && ENV[k] != cd) &&
                push!(bad, "$k=$v is a shock and a $fam row carries none")
            isempty(v) || println("PARAM_FROZEN $cls $k=$(length(v) > 120 ? v[1:120] * "..." : v)")
        end
    end
    isempty(sens) || !isempty(dep) || push!(bad, "PARAM_SENS=$sens names a sensitivity but no key departs from the central set")
    fh = bytes2hex(sha256(read(path)))[1:8]; sh = bytes2hex(sha256(join(checked, "\n")))[1:8]
    println("PARAM_FROZEN file=$(basename(path)) sha256[1:8]=$fh family=$fam set hash $sh sensitivity $(isempty(sens) ? "none (central)" : sens * ": " * join(dep, " "))")
    isempty(bad) || error("PARAM_FROZEN: the row departs from the frozen set:\n  " * join(bad, "\n  "))
    nothing
end
