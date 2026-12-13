-- Production orchestration and bounded building discovery.
return function(context)
    local _ENV=context
    function plan(vm,b,slots,buildingState)
        slots=slots or readSlots(b)
        local stockSnapshot,stockCache={},{}
        local market=trade.isBuilding(b); local native=trade.slots(b,market)
        local counts={}
        local season=vm.WorkingSeason+1
        assert(season>=1 and season<=4,'Unexpected working season')
        for i,s in ipairs(slots) do
            if s.recipe~='None' and assigned(s) then
                local p=native[i]
                local ids=outputs(p,market)
                local n=stock(vm,p,ids,stockCache); counts[i]=n
                stockSnapshot[s.recipe]={stock=n,multi=#ids>1}
            end
        end
        local desired,chosen=Planner.calculate(buildingState,slots,counts,season,b.SeasonalManagement,market,os.time(),Config.BLOCK_RETRY)
        buildingState.planCounts=stockCache
        return desired,chosen,season,stockSnapshot
    end
    function cycle(vm,buildingState)
        if not enabled then return end
        local b=resolve(vm,buildingState)
        if buildingState.initialSavePending or persistence.lastError then
            assert(persistence.flush(true),'Persistence unavailable; production paused')
            buildingState.initialSavePending=false
        end
        local slots=buildingState.expected and verifyNoNativeWrite(b,buildingState) or readSlots(b)
        local desired,tier,season,stockSnapshot=plan(vm,b,slots,buildingState)
        local unchanged=equal(sum(desired),copy(b.SeasonalProductionPower))
        if unchanged then
            for i,s in ipairs(slots) do
                if not equal(s.power,desired[i].power) or not equal(s.active,desired[i].active) then unchanged=false; break end
            end
        end
        local changed,final
        if unchanged then changed,final=true,slots -- fresh verified read; no second full scan
        else changed,final=transition(b,desired,false) end
        buildingState.stockSnapshot=stockSnapshot; buildingState.uiDirty=true; buildingState.statusSeason=season
        if changed then buildingState.chosen=tier end
        if changed then
            for i,s in ipairs(final or slots) do
                if buildingState.retry[s.recipe] and os.time()>=buildingState.retry[s.recipe] then
                    if s.power[season]>0 then
                        -- Give the trial time to be evaluated by the native production system.
                        buildingState.retry[s.recipe]=nil
                    else
                        -- Still behind another priority or no longer needed: do not spin every tick.
                        buildingState.retry[s.recipe]=os.time()+Config.BLOCK_RETRY
                    end
                end
            end
        end
        buildingState.expected=final or slots
        buildingState.deferredAt=not changed and (os.time()+Config.TRANSITION_RETRY) or nil
        if not changed then
            for recipe,due in pairs(buildingState.retry or {}) do if due<=os.time() then buildingState.retry[recipe]=os.time()+Config.BLOCK_RETRY end end
        end
        indexWatch(vm,b,buildingState,buildingState.expected,stockSnapshot)
        buildingState.expectedTotal=copy(b.SeasonalProductionPower)
        local message='Priority='..tostring(tier or 'complete')..' total=['..text(buildingState.expectedTotal)..']'..(changed and '' or ' (waiting for acquired resources)')
        -- Stock counts change often; avoid console/file output for every inventory movement.
        local state=tostring(tier)..'|'..text(buildingState.expectedTotal)..'|'..tostring(changed)
        if buildingState.lastReport~=state then log('DEBUG',buildingState.id..' '..message); buildingState.lastReport=state end
    end
    function guarded(label,fn)
        if busy then return end
        busy=true
        local ok,err=pcall(fn)
        busy=false
        if not ok then enabled=false; log('ERROR',label..' ERROR: '..tostring(err)..'; scheduler stopped; restart game after resolving the error') end
    end
    function hook()
        if registered then return end
        -- No hook on the frequent native production tick: stock/calendar events drive planning.
        installEvents()
        registered=true
    end
    discoveryIndex=1
    discoveryActive=true
    discoverySeen={}
    initialDiscovery=true
    function discoverStep(vm)
        local kind=CLASSES[discoveryIndex]
        local seen=discoverySeen
        do
            for _,b in ipairs(FindAllOf('BP_Building_'..kind..'_C') or {}) do
                local ok,err=pcall(function()
                    if not eligible(b) then
                        if kind=='MarketStall' and live(b) and b:HasAuthority() and #b.CurrentTrade==0 then
                            local old=buildingsByAddress[b:GetAddress()]
                            if old then unwatch(old); buildingsByAddress[b:GetAddress()]=nil; log('INFO','MARKET waiting for shop type '..old.id) end
                        end
                        return
                    end
                    local addr=b:GetAddress(); seen[addr]=true
                    local old=buildingsByAddress[addr]
                    if old and old.name==b:GetFullName() and old.id==buildingId(b) then return end
                    local initialSlots=readSlots(b)
                    assert(equal(sum(initialSlots),copy(b.SeasonalProductionPower)),'Native total differs from slot sum')
                    local x={world=vm:GetFullName(),worldAddress=vm:GetAddress(),name=b:GetFullName(),address=addr,id=buildingId(b),class=b:GetClass():GetFullName(),building=b,
                        expected=initialSlots,expectedTotal=copy(b.SeasonalProductionPower),priorities=newGroups(),seasonPriorities={newGroups(),newGroups(),newGroups(),newGroups()},seasonal=b.SeasonalManagement,dirty=true,initialSavePending=true}
                    if old then unwatch(old) end
                    for otherAddr,other in pairs(buildingsByAddress) do
                        if otherAddr~=addr and other.id==x.id and valid(other.building) and other.building.Destructed~=true then
                            other.failed=true; error('Duplicate persistent building ID: '..x.id)
                        end
                    end
                    x.market=trade.isBuilding(b)
                    if x.market then
                        x.defaultTarget=function(item)
                            local n=stock(manager(),nil,{item},{})
                            local reserve=math.min(Config.MAX_TARGET,math.max(1,n))
                            log('DEBUG','MARKET default reserve '..item..'='..reserve)
                            return reserve
                        end
                    end
                    persistence.restore(x)
                    updateMembership(x,initialSlots)
                    persistence.remember(x)
                    buildingsByAddress[addr]=x
                    log(initialDiscovery and 'DEBUG' or 'INFO','BUILDING registered '..x.id..' recipes='..#initialSlots)
                end)
                if not ok then log('WARN','BUILDING discovery rejected '..kind..': '..tostring(err)) end
            end
        end
        discoveryIndex=discoveryIndex+1
        if discoveryIndex>#CLASSES then
            for addr,x in pairs(buildingsByAddress) do
                if not seen[addr] and (not valid(x.building) or x.building.Destructed==true) then if valid(x.building) and x.building.Destructed==true then
                    local reused=false; for otherAddr,other in pairs(buildingsByAddress) do if otherAddr~=addr and other.id==x.id then reused=true; break end end
                    if not reused then persistence.remove(x) end
                end; unwatch(x); buildingsByAddress[addr]=nil; log('INFO','BUILDING removed '..x.id) end
            end
            local wasInitial=initialDiscovery
            discoveryIndex=1; discoverySeen={}; initialDiscovery=false; discoveryActive=false
            if wasInitial then
                local count=0; for _ in pairs(buildingsByAddress) do count=count+1 end
                log('INFO','Discovered '..count..' managed buildings')
            end
        end
    end
    worldName,worldAddress = nil
    function start()
        if enabled then log('INFO','Already running'); return end
        assert(not next(buildingsByAddress),'Previous world still registered; restart game')
        local vm=manager(true); controller(true); hook(); persistence.install()
        persistence.start(vm)
        worldName,worldAddress=vm:GetFullName(),vm:GetAddress()
        discoveryIndex=1; discoverySeen={}; initialDiscovery=true; discoveryActive=true
        ev.items={}; ev.watch={}; ev.values={}; ev.storage={}; ev.day=nil; ev.season=nil; ev.timeManager=nil; ev.nextTimeSearch=0; ev.dayHint=false; ev.discover=false; ev.allItems=false
        refreshStorage(vm); local ok,why=pcall(calendar,vm); if not ok then log('WARN','CALENDAR warning '..tostring(why)) end
        enabled=true; productionPending=true
        log('INFO','Scheduler enabled (worker production and market stalls)')
    end

end
