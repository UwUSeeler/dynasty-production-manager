-- Building registry and assignment membership.
return function(context)
    local _ENV=context
    enabled,busy,registered=false,false,false
    -- Native addresses are lookup keys only; persistence uses each stable ID.
    buildingsByAddress={}
    function newGroups() return {{},{},{},{}} end
    function assigned(s)
        for k=1,4 do if s.active[k] then return true end end
        return false
    end

    function syncGroups(groups,slots,season,seed,defaultTarget)
        local active={}
        for _,s in ipairs(slots) do
            if s.recipe~='None' and (season and s.active[season] or not season and assigned(s)) then active[s.recipe]=true end
        end
        for _,g in ipairs(groups) do
            for j=#g,1,-1 do
                if active[g[j].recipe] then active[g[j].recipe]=nil else table.remove(g,j) end
            end
        end
        for _,s in ipairs(slots) do
            if active[s.recipe] then
                local tier,target=4,nil
                if seed then
                    for t,g in ipairs(seed) do for _,e in ipairs(g) do
                        if e.recipe==s.recipe then tier=t; target=e.target end
                    end end
                end
                groups[tier][#groups[tier]+1]={recipe=s.recipe,target=target or (defaultTarget and defaultTarget(s.recipe)) or 1}
                active[s.recipe]=nil
            end
        end
    end
    function updateMembership(buildingState,slots)
        syncGroups(buildingState.priorities,slots,nil,nil,buildingState.defaultTarget)
        for k=1,4 do syncGroups(buildingState.seasonPriorities[k],slots,k,buildingState.priorities,buildingState.defaultTarget) end
    end

    -- UI selection is independent of the building currently being scheduled.
    function groupsFor(x,season) return season and x.seasonPriorities[season] or x.priorities end

end
