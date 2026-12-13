-- Event intake: reverse item index, native hooks and calendar reconciliation.
return function(context)
    local _ENV=context
    productionPending=false -- explicit full sync only, not every native production update
    ev={items={},watch={},values={},storage={},hooks={},missing={},discover=false,dayHint=false,day=nil,season=nil,timeManager=nil,nextTimeSearch=0,allItems=false}
    function unwatch(x)
        for item in pairs(x.watched or {}) do
            local w=ev.watch[item]
            if w then w[x]=nil; if not next(w) then ev.watch[item]=nil; ev.values[item]=nil end end
        end
        x.watched={}
    end
    function indexWatch(vm,b,x,slots,snapshot)
        unwatch(x); x.watchRecipes={}; x.probeSlots={}
        local targets={}
        for k=1,4 do
            local groups=b.SeasonalManagement and x.seasonPriorities[k] or x.priorities
            for _,g in ipairs(groups) do for _,e in ipairs(g) do
                targets[e.recipe]=targets[e.recipe] or {}; targets[e.recipe][e.target]=true
            end end
        end
        local season=vm.WorkingSeason+1
        for i,slot in ipairs(slots) do
            if targets[slot.recipe] and assigned(slot) then
                local ids=outputs(trade.slots(b,x.market)[i],x.market); local snap=snapshot[slot.recipe]
                local r={recipe=slot.recipe,ids=ids,targets=targets[slot.recipe],minimum=snap and snap.stock}
                x.watchRecipes[#x.watchRecipes+1]=r
                for _,item in ipairs(ids) do
                    x.watched[item]=true; ev.watch[item]=ev.watch[item] or {}; ev.watch[item][x]=true
                end
            end
            if slot.power[season]>0 then x.probeSlots[#x.probeSlots+1]={index=i,recipe=slot.recipe} end
        end
        -- Values from the very same planning snapshot, not another native read.
        for item,n in pairs(x.planCounts or {}) do ev.values[item]=n end
        x.planCounts=nil
    end
    function updateWatchedItem(vm,item)
        local watchers=ev.watch[item]; if not watchers then return end
        local n=stock(vm,nil,{item},{}); ev.values[item]=n
        for x in pairs(watchers) do
            if buildingsByAddress[x.address]==x and not x.failed then
                for _,r in ipairs(x.watchRecipes or {}) do
                    local relevant=false; local minimum=nil; local complete=true
                    for _,id in ipairs(r.ids) do
                        if id==item then relevant=true end
                        local v=ev.values[id]; if v==nil then complete=false; break end
                        minimum=minimum and math.min(minimum,v) or v
                    end
                    if relevant and complete then
                        for target in pairs(r.targets) do
                            if r.minimum==nil or trade.needs(x.market,r.minimum,target)~=trade.needs(x.market,minimum,target) then
                                x.dirty=true
                                if x.market and minimum<=target then
                                    x.urgentStop=true
                                    if minimum<target and r.minimum and r.minimum>target then log('DEBUG','MARKET stock below reserve; scheduling urgent stop: '..tostring(x.id)..' '..r.recipe..' stock='..minimum..' reserve='..target) end
                                end
                                break
                            end
                        end
                        r.minimum=minimum
                        if x.stockSnapshot and x.stockSnapshot[r.recipe] and x.stockSnapshot[r.recipe].stock~=minimum then x.stockSnapshot[r.recipe].stock=minimum; x.uiDirty=true end
                    end
                end
            end
        end
    end
    function refreshStorage(vm)
        local current={}
        for _,field in ipairs({'ResourceStorageInventory','FoodStorageInventory'}) do
            local inv=vm[field]; if valid(inv) then current[inv:GetAddress()]=true end
        end
        for addr in pairs(current) do if not ev.storage[addr] then ev.allItems=true end end
        for addr in pairs(ev.storage) do if not current[addr] then ev.allItems=true end end
        ev.storage=current
    end
    function inventoryEvent(ctx,item)
        if not enabled then return end
        local inv=ctx:get(); if not valid(inv) or not ev.storage[inv:GetAddress()] then return end
        if not item then ev.allItems=true; return end
        local value=item:get(); local id=type(value)=='string' and value or value:ToString()
        if ev.watch[id] then ev.items[id]=true end
    end
    function eventHook(path,fn)
        if ev.hooks[path] then return end
        local ok,err=pcall(RegisterHook,path,function(...)
            local success,why=pcall(fn,...)
            if not success then if not ev.hookError then ev.hookError=true; log('WARN','EVENT callback warning '..tostring(why)) end end
        end)
        if ok then ev.hooks[path]=true; ev.missing[path]=nil; log('DEBUG','EVENT HOOK '..path)
        elseif not ev.missing[path] then ev.missing[path]=true; log('WARN','EVENT HOOK unavailable '..path..': '..tostring(err)) end
    end
    function installEvents()
        local inv='/Game/Blueprints/Components/InventoryComponent.InventoryComponent_C:'
        for _,def in ipairs({{'AddItemToInventory',1},{'AddItemToInventory_BPI',2},{'RemoveItemFromInventory',8},{'RemoveItemFromInventory_BPI',8},{'RemoveItemFromInventory_ByName',1},{'RemoveItemFromInventory_ByName_BPI',1},{'RemoveCraftingResourceWithLowestCondition_ByName',1},{'RemoveCraftingResourceWithLowestCondition_ByName_BPI',1},{'ConsumeItem',2},{'RemoveItemFromInventory_ForTransfer',6},{'ClearInventory',0},{'ClearInventory_BPI',0},{'ExecuteFoodDecreaseOnSeasonChange',0}}) do
            local index=def[2]
            eventHook(inv..def[1],function(ctx,...) inventoryEvent(ctx,index>0 and select(index,...) or nil) end)
        end
        local vm='/Game/Blueprints/Systems/BP_VillageManager.BP_VillageManager_C:'
        eventHook(vm..'UpdateOnBuildingsChange',function(ctx)
            if enabled and valid(cachedManager) and ctx:get():GetAddress()==cachedManager:GetAddress() then ev.discover=true end
        end)
        eventHook('/Game/Blueprints/Buildings/Buildings/BP_Building_MarketStall.BP_Building_MarketStall_C:SetShopType',function(ctx)
            if enabled and valid(ctx:get()) then ev.discover=true; local x=buildingsByAddress[ctx:get():GetAddress()]; if x then x.dirty=true; x.failed=false end end
        end)
        -- All three RPCs carry BuildingReference as their first argument (UE4.27 dump).
        -- Record only the affected building; verify membership after native code returns.
        -- Do not enqueue our own writes made while the central scheduler is busy.
        local pc='/Game/Blueprints/Characters/PC_Player.PC_Player_C:'
        for _,name in ipairs({'Server_UpdateProductionActiveSeasons','Server_UpdateTradeActiveSeasons','Server_UpdateProductionOnSeasonalManagementChanged'}) do
            eventHook(pc..name,function(ctx,param)
                if not enabled or busy then return end
                local b=param:get()
                if not valid(b) then return end
                local x=buildingsByAddress[b:GetAddress()]
                if x then x.dirty=true; x.uiDirty=true else ev.discover=true end
                uiEvents.inspect=true; uiEvents.verifyRequested=true
            end)
        end
        local tm='/Game/Blueprints/Systems/Time/BP_TimeManager.BP_TimeManager_C:'
        for _,name in ipairs({'OnTimeUpdate_Days__DelegateSignature','OnDaySkip__DelegateSignature','OnSeasonChanged_End__DelegateSignature'}) do
            eventHook(tm..name,function(ctx) if enabled and live(ctx:get()) and ctx:get():HasAuthority() then ev.dayHint=true end end)
        end
    end
    function calendar(vm)
        if not live(ev.timeManager) and os.time()>=ev.nextTimeSearch then
            ev.nextTimeSearch=os.time()+Config.TIME_SEARCH_RETRY
            for _,t in ipairs(FindAllOf('BP_TimeManager_C') or {}) do if live(t) and t:HasAuthority() then ev.timeManager=t; break end end
        end
        local day
        if live(ev.timeManager) then
            local t=ev.timeManager.Time
            local y,k,d=t.Year_8_C97E49BB4A9CAC21AC2ECCB01DC6D696,t.Season_10_5643FCE54418815148B2EE90E9C14694,t.Day_12_6478762240A19089B364A5901DC8BE7A
            if type(y)=='number' and type(k)=='number' and type(d)=='number' then day=y..':'..k..':'..d end
        end
        if (day and ev.day and day~=ev.day) or (ev.season~=nil and ev.season~=vm.WorkingSeason) or (not day and ev.dayHint) then
            productionPending=true; ev.discover=true; log('DEBUG','SYNC day/season '..tostring(day))
        end
        ev.day=day or ev.day; ev.season=vm.WorkingSeason; ev.dayHint=false
    end

end
