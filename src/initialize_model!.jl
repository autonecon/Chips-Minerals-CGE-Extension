"""
    initialize_model!(model_container)
"""
# quantities that enter logs or fractional powers in the trade and demand blocks (DYN_REL_LB)
const REL_LB_ORIG = Dict{VariableRef,Union{Nothing,Float64}}()   # own lower bounds before DYN_REL_LB
const REL_LB_KEYS = ["qint", "qva", "qo", "qfa", "qfe", "qfd", "qfm", "qca", "qc", "qes", "qpa", "qpd", "qpm", "qga", "qgd", "qgm",
                     "qia", "qid", "qim", "qms", "qxs", "qtmfsd", "qtm", "qst", "qds", "qe", "qesf"]
function initialize_model!(model_container)

    # If the data have no savings-price weights, compute them from the data.
    if haskey(model_container.fixed, "w_psave") && !haskey(model_container.data, "w_psave")
        model_container.data["w_psave"] = psave_weights(model_container.data)
    end

    free_variables = filter(f -> !is_fixed(f), all_variables(model_container.model))
    set_start_value.(free_variables, 1.01)


    # First set the starting values and report if anything is missing
    for k ∈ names(object_dictionary(model_container.model))
        if model_container.model[k] isa VariableRef
            if String(k) ∈ names(model_container.data)
                set_start_value(model_container.model[k], model_container.data[String(k)])
            else
                printstyled("Values for $k are not provided in the data\n", color=:yellow)
            end
        elseif model_container.model[k] isa ConstraintRef
        elseif eltype(model_container.model[k]) <: ConstraintRef
        elseif eltype(model_container.model[k]) <: VariableRef
            if String(k) ∈ names(model_container.data)
                set_start_value.(Array(model_container.model[k])[Array(is_valid.(model_container.model, model_container.model[k]))], model_container.data[String(k)][Array(is_valid.(model_container.model, model_container.model[k]))])
            else
                printstyled("Values for $k are not provided in the data\n", color=:yellow)
            end
        else
        end
    end
    # Second unfix all variables 
    unfix.(JuMP.all_variables(model_container.model)[is_fixed.(JuMP.all_variables(model_container.model))])

    # Set bounds bounds
    for (k,v) ∈ model_container.lower
        if Symbol(k) ∈ names(object_dictionary(model_container.model))
            if  model_container.model[Symbol(k)] isa VariableRef
                if is_valid(model_container.model, model_container.model[Symbol(k)])
                    set_lower_bound.(model_container.model[Symbol(k)], v)
                end
            elseif typeof(Array(model_container.model[Symbol(k)])) ∈ [Array{VariableRef,1}, Array{VariableRef,2}, Array{VariableRef,3}, Array{VariableRef,4}, Array{VariableRef,5}]
                set_lower_bound.(Array(model_container.model[Symbol(k)])[Array(is_valid.(model_container.model, model_container.model[Symbol(k)]))], v)
            end
        end
    end
    for (k,v) ∈ model_container.upper
        if Symbol(k) ∈ names(object_dictionary(model_container.model))
            if  model_container.model[Symbol(k)] isa VariableRef
                if is_valid(model_container.model, model_container.model[Symbol(k)])
                    set_upper_bound.(model_container.model[Symbol(k)], v)
                end
            elseif typeof(Array(model_container.model[Symbol(k)])) ∈ [Array{VariableRef,1}, Array{VariableRef,2}, Array{VariableRef,3}, Array{VariableRef,4}, Array{VariableRef,5}]
                set_upper_bound.(Array(model_container.model[Symbol(k)])[Array(is_valid.(model_container.model, model_container.model[Symbol(k)]))], v)
            end
        end
    end
    

    # DYN_REL_LB=<r>: quantities get the lower bound max(1e-16, r x their start value)
    # in place of the flat 1e-8. Near-zero cells (dust, 1e-9 to 1e-15) then start inside their bounds instead of being
    # pushed up to 1e-8, and no quantity that enters a log can reach 0 (with IPOPT_OPTS bound_relax_factor=0). Where the
    # solution is interior the result is unchanged. Unset or 0: the flat bounds.
    # With DYN_TIGHT_FROM set, run_path! switches DYN_REL_LB on and off by year; years without it get each variable's
    # own lower bound back (recorded the first time it is tightened), so those years solve with their own bounds.
    rel_lb = parse(Float64, get(ENV, "DYN_REL_LB", "0"))
    if rel_lb <= 0 && !isempty(REL_LB_ORIG)
        for (v, lb) in REL_LB_ORIG
            (owner_model(v) === model_container.model && is_valid(model_container.model, v)) || continue
            lb === nothing ? (has_lower_bound(v) && delete_lower_bound(v)) : set_lower_bound(v, lb)
        end
    end
    if rel_lb > 0
        for k in REL_LB_KEYS
            (Symbol(k) in keys(object_dictionary(model_container.model)) && haskey(model_container.data, k)) || continue
            V = model_container.model[Symbol(k)]
            V isa VariableRef && continue
            eltype(V) <: VariableRef || continue
            ok = Array(is_valid.(model_container.model, V))
            vs = Array(V)[ok]; xs = Array(model_container.data[k])[ok]
            for (v, x) in zip(vs, xs)
                (x isa Real && isfinite(x) && x > 0) || continue
                haskey(REL_LB_ORIG, v) || (REL_LB_ORIG[v] = has_lower_bound(v) ? lower_bound(v) : nothing)
                set_lower_bound(v, max(1e-16, rel_lb * Float64(x)))
            end
        end
    end

    # Third fix variables that need to be fixed
    for fv ∈ keys(model_container.fixed)
        if size(model_container.fixed[fv]) == ()
            if model_container.fixed[fv] && is_valid(model_container.model, model_container.model[Symbol(fv)])
                if !isnan(model_container.data[fv])
                    fix(model_container.model[Symbol(fv)], model_container.data[fv]; force=true)
                else
                    fix(model_container.model[Symbol(fv)], 0; force=true)
                end
            end
        else
            for fvi ∈ CartesianIndices(model_container.fixed[fv])
                if model_container.fixed[fv][fvi] && is_valid(model_container.model, model_container.model[Symbol(fv)][fvi])
                    if !isnan(model_container.data[fv][fvi])
                        fix(model_container.model[Symbol(fv)][fvi], model_container.data[fv][fvi]; force=true)
                    else
                        fix(model_container.model[Symbol(fv)][fvi], 0; force=true)
                    end
                end
            end
        end
    end
    return nothing
end