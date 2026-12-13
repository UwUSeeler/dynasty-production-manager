-- Pure planning: input snapshots are plain Lua tables, never native objects.
-- The caller owns retry/block state per building; only the highest eligible
-- priority is allocated power. Separate seasons may have separate plans.
local M={}
function M.needs(market,stock,target)
    if market then return stock>target end
    return stock<target
end
function M.calculate(state,slots,counts,season,seasonal,market,now,retrySeconds)
    assert(season>=1 and season<=4,'Unexpected working season')
    local desired={}
    for i,s in ipairs(slots) do
        desired[i]={recipe=s.recipe,power={0,0,0,0},active={table.unpack(s.active)}}
    end
    local chosen
    state.retry=state.retry or {}
    state.blockReasons=state.blockReasons or {}
    local allowed={}
    local currentTargets={}
    for _,g in ipairs(seasonal and state.seasonPriorities[season] or state.priorities) do
        for _,e in ipairs(g) do currentTargets[e.recipe]=e.target end
    end
    for i,s in ipairs(slots) do
        if counts[i]~=nil and currentTargets[s.recipe] and M.needs(market,counts[i],currentTargets[s.recipe]) and s.active[season] then
            local retryAt=state.retry[s.recipe]
            local blocked=s.blocked or s.noAnimals
            if blocked then
                state.blockReasons[s.recipe]=s.noAnimals and "No animals" or s.noTool and "Missing tools" or "Missing resources"
            end
            if retryAt then
                -- An inactive recipe may lose its native error flag. Do not treat
                -- that as proof that the missing inputs have been replenished.
                if s.power[season]>0 and not blocked then
                    state.retry[s.recipe]=nil; state.blockReasons[s.recipe]=nil; allowed[i]=true
                elseif now>=retryAt then allowed[i]=true end
            elseif blocked then
                state.retry[s.recipe]=now+retrySeconds
            else allowed[i]=true; state.blockReasons[s.recipe]=nil end
        else state.retry[s.recipe]=nil; state.blockReasons[s.recipe]=nil end
    end
    for k=1,4 do
        local entries={}
        local groups=seasonal and state.seasonPriorities[k] or state.priorities
        for tier,group in ipairs(groups) do for _,e in ipairs(group) do entries[e.recipe]={tier=tier,target=e.target} end end
        local candidates,best={},nil
        for i,s in ipairs(slots) do
            local e=entries[s.recipe]
            local current=(k==season or not seasonal)
            if e and counts[i] and M.needs(market,counts[i],e.target) and s.active[k] and (s.base[k]==nil or s.base[k]>0) and (not current or allowed[i]) then
                local t=e.tier
                if not best or t<best then best=t; candidates={} end
                if t==best then candidates[#candidates+1]=i end
            end
        end
        if k==season then chosen=best end
        if #candidates>0 then
            local base=math.floor(100/#candidates)
            for j,i in ipairs(candidates) do desired[i].power[k]=base+(j<=100%#candidates and 1 or 0) end
        end
    end
    return desired,chosen
end
return M
