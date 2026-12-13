-- Native Unreal adapter: identity, snapshots, inventories and verified writes.
return function(context)
    local _ENV=context
    function valid(o) return o ~= nil and o:IsValid() end
    function live(o)
        return valid(o) and o:GetFullName():find(':PersistentLevel.', 1, true) ~= nil
    end
    function copy(a)
        local t = {}; for i = 1, #a do t[i] = a[i] end; return t
    end
    function text(a)
        local t = {}; for i = 1, #a do t[i] = tostring(a[i]) end; return table.concat(t, ',')
    end
    function equal(a,b)
        if #a ~= #b then return false end
        for i=1,#a do if a[i] ~= b[i] then return false end end
        return true
    end
    outputIds={} -- Verified recipe output IDs, never UObject references.
    ZERO = {0,0,0,0}
    POWER = 'PowerOfProduction_81_68B9577C417A9A794ADA18B161ADE903'
    ACTIVE = 'ActiveSeasons_84_9A53AE544BC83A152C02F994CD1D1F03'
    ACQUIRED = 'AcquiredResources_58_27BD7954437D95F8494F9493D9E4A50D'
    -- Market stalls use a different reflected struct and separate native RPCs.
    -- Keep the existing production path unchanged; normalize both into slot records.
    trade={POWER='PowerOfProduction_88_68B9577C417A9A794ADA18B161ADE903',
        ACTIVE='ActiveSeasons_87_D50CF9C7449FC1010DC83EBD208450F0',
        ITEM='Item_76_81F832E3403405B7B4B76DB5CFBAB39A'}
    function trade.isBuilding(b)
        return valid(b) and b:GetClass():GetFullName():find('BP_Building_MarketStall_C',1,true)~=nil
    end
    function trade.slots(b,market) if market==nil then market=trade.isBuilding(b) end; if market then return b.CurrentTrade end; return b.CurrentWorkersProduction end
    trade.needs=Planner.needs
    function row(p,market)
        if market then return p[trade.ITEM].RowName:ToString() end
        return p.RecipeSettings_74_81F832E3403405B7B4B76DB5CFBAB39A.RecipeHandler_29_4AA9F44743C16333A1D9209168858ACD.RowName:ToString()
    end
    cachedManager,cachedController = nil
    function manager(refresh)
        if not refresh and live(cachedManager) and cachedManager:HasAuthority() and (valid(cachedManager.ResourceStorageInventory) or valid(cachedManager.FoodStorageInventory)) then return cachedManager end
        local result
        for _,v in ipairs(FindAllOf('BP_VillageManager_C') or {}) do
            if live(v) and v:HasAuthority() and (valid(v.ResourceStorageInventory) or valid(v.FoodStorageInventory)) then
                assert(not result, 'More than one authoritative village manager')
                result = v
            end
        end
        assert(result, 'No authoritative village manager in loaded world')
        cachedManager=result; return result
    end
    function controller(refresh)
        if not refresh and live(cachedController) and cachedController:HasAuthority() and cachedController:IsLocalController() then return cachedController end
        local result
        for _,p in ipairs(FindAllOf('PC_Player_C') or {}) do
            if live(p) and p:HasAuthority() and p:IsLocalController() then
                assert(not result,'More than one local authoritative controller'); result=p
            end
        end
        assert(result,'No local authoritative PC_Player_C'); cachedController=result; return result
    end
    function count(inv,item)
        assert(valid(inv),'Configured storage unavailable')
        local found,n={},{}
        inv:FindAllItemsOfID_InInventory(FName(item),false,false,false,found,n)
        assert(type(n.Count)=='number' and n.Count>=0,'Stock query failed for '..item)
        return n.Count
    end
    SETTINGS='RecipeSettings_74_81F832E3403405B7B4B76DB5CFBAB39A'
    HANDLER='RecipeHandler_29_4AA9F44743C16333A1D9209168858ACD'
    ITEMS='Items_24_302259D54D4513507A50D6AE88D4ABB3'
    ITEM='Item_2_362EB490464C23AB625CFC9BC607CAE7'
    BASE='BaseProductionPerHour_9_62B9692C47FC72EC4AF8BAAAFF49FC84'
    function outputKey(p)
        local h=p[SETTINGS][HANDLER]
        assert(valid(h.DataTable),'Recipe data table unavailable: '..row(p))
        return h.DataTable:GetFullName()..'|'..row(p)
    end
    function rememberOutputs(p,r)
        local ids,seen={},{}
        local items=r[ITEMS]
        assert(items and #items>0,'Recipe has no item outputs: '..row(p))
        for i=1,#items do
            local item=items[i][ITEM].RowName:ToString()
            assert(item~='' and item~='None','Invalid output item')
            if not seen[item] then ids[#ids+1]=item; seen[item]=true end
        end
        outputIds[outputKey(p)]=ids
        return ids
    end
    function outputs(p,market)
        if market then local id=row(p,true); assert(id~="None" and id~="", "Invalid trade item"); return {id} end
        local k=outputKey(p)
        if outputIds[k] then return outputIds[k] end
        local h=p[SETTINGS][HANDLER]
        local r=h.DataTable:FindRow(row(p))
        assert(r,'Recipe row not found: '..row(p))
        local ids=rememberOutputs(p,r)
        return ids
    end
    function stock(vm,p,ids,cache)
        local minimum=nil
        for _,item in ipairs(ids) do
            local n=cache[item]
            if n==nil then
                n=0
                local has=false; local seen={}
                for _,field in ipairs({'ResourceStorageInventory','FoodStorageInventory'}) do
                    local inv=vm[field]
                    if valid(inv) and not seen[inv:GetAddress()] then n=n+count(inv,item); has=true; seen[inv:GetAddress()]=true end
                end
                assert(has,'No village storage available')
                cache[item]=n
            end
            minimum=minimum and math.min(minimum,n) or n
        end
        return minimum
    end
    function apply(b,i,recipe,power)
        assert(live(b) and b:HasAuthority(),'Building no longer authoritative')
        local market=trade.isBuilding(b)
        assert(row(trade.slots(b)[i],market)==recipe,'Recipe changed before write')
        if market then controller():Server_UpdateTradePower(b,i-1,power) else controller():Server_UpdateProductionPower(b,i-1,power) end
        local p=trade.slots(b)[i]
        local actual=copy(p[market and trade.POWER or POWER])
        assert(equal(actual,power),'WRITE NOT VERIFIED actual=['..text(actual)..']')
    end

    OFF={false,false,false,false}
    function readSlots(b)
        local slots={}
        local market=trade.isBuilding(b); local native=trade.slots(b,market)
        for i=1,#native do
            local p=native[i]
            local power,active=copy(p[market and trade.POWER or POWER]),copy(p[market and trade.ACTIVE or ACTIVE])
            assert(#power==4 and #active==4,'Unexpected season count')
            local entry={recipe=row(p,market),power=power,active=active,acquired=false,base={}}
            if not market then entry.acquired=p[ACQUIRED] end
            -- Keep identity, power, active flags and acquired-resource protection for every slot.
            -- Recipe planning metadata is irrelevant for unassigned slots.
            if assigned(entry) and entry.recipe~='None' and market then
                entry.noResources=p.NoResources_51_E20433714FDCA6DC2FF15E9C92764AF6==true
                entry.blocked=entry.noResources
            elseif assigned(entry) and entry.recipe~='None' then
                local settings=p[SETTINGS]
                entry.base=copy(settings[BASE])
                entry.noResources=p.NoResources_51_E20433714FDCA6DC2FF15E9C92764AF6==true
                entry.noTool=p.NoTool_61_D17F06EF45D3CDE6615043B2B5BD35==true
                entry.blocked=entry.noResources or entry.noTool
                entry.noAnimals=settings.CheckAnimals_15_2B59E223419A5B2FED9CB9A5B59C3830==true and p.HasAnimals_80_FFD0472A4F9E6393527487A989515447==false
            end
            slots[i]=entry
        end
        return slots
    end
    function sum(slots)
        local t={0,0,0,0}
        for _,s in ipairs(slots) do
            for k=1,4 do t[k]=t[k]+s.power[k] end
        end
        return t
    end
    function buildingId(b)
        local id=b.ID
        return type(id)=='string' and id or id:ToString()
    end
    CLASSES={'Apiary','Barn','Cowshed','DonkeyStable','ExcavationShed','FishingHut','Fold','GooseHouse','HenHouse','HerbalistsHut','HorseStable','HuntingLodge','Kitchen','Mine','Pigsty','Sewing','Smithy','Tavern','Well','Windmill','Woodshed','Workshop','MarketStall'}
    function eligible(b)
        return live(b) and b:HasAuthority() and buildingId(b):lower():match('^player_')~=nil
            and b.UnderConstruction~=true and b.Destructed~=true and b.BuildingConstructed==true and #trade.slots(b)>0 and #b.SeasonalProductionPower==4
    end
    function resolve(vm,buildingState)
        assert(buildingState and vm:GetFullName()==buildingState.world and vm:GetAddress()==buildingState.worldAddress,'World changed')
        local b=buildingState.building
        assert(eligible(b) and b:GetFullName()==buildingState.name and b:GetAddress()==buildingState.address and buildingId(b)==buildingState.id,'Building changed')
        return b
    end
    function reconcile(b,desired)
        for k=1,4 do
            local actual=b.SeasonalProductionPower[k]
            local delta=desired[k]-actual
            if delta>0 then controller():Server_IncreaseSeasonalProductionPowerInBuilding(b,delta,k-1)
            elseif delta<0 then controller():Server_DecreaseSeasonalProductionPowerInBuilding(b,-delta,k-1) end
            assert(b.SeasonalProductionPower[k]==desired[k],'Seasonal total mismatch in season '..k)
        end
    end
    function validate(b,desired)
        local now=readSlots(b)
        assert(#now==#desired,'Slot count changed')
        for i,s in ipairs(now) do assert(s.recipe==desired[i].recipe,'Recipe changed') end
        return now
    end
    function transition(b,desired,force)
        local now=validate(b,desired)
        local finalTotal=sum(desired)
        for k=1,4 do assert(finalTotal[k]<=100,'Target exceeds 100%') end
        local unchanged=equal(finalTotal,copy(b.SeasonalProductionPower))
        if unchanged then
            for i,s in ipairs(now) do
                if not equal(s.power,desired[i].power) or not equal(s.active,desired[i].active) then unchanged=false; break end
            end
        end
        if unchanged then return true,now end -- verified no-op: no RPCs or additional full slot scans
        if not force then
            for i,s in ipairs(now) do
                if s.acquired then
                    for k=1,4 do
                        if desired[i].power[k]<s.power[k] then
                            return false -- let an existing production finish first
                        end
                    end
                end
            end
        end
        -- Decrease before increasing so actual slot sums cannot exceed 100%.
        for i,s in ipairs(now) do
            local lower={}
            for k=1,4 do lower[k]=math.min(s.power[k],desired[i].power[k]) end
            if not equal(s.power,lower) then apply(b,i,s.recipe,lower) end
        end
        reconcile(b,sum(readSlots(b)))
        now=validate(b,desired)
        for i,s in ipairs(now) do
            if not equal(s.active,desired[i].active) then
                local market=trade.isBuilding(b)
                if market then controller():Server_UpdateTradeActiveSeasons(b,i-1,desired[i].active) else controller():Server_UpdateProductionActiveSeasons(b,i-1,desired[i].active) end
                local p=trade.slots(b)[i]
                assert(equal(copy(p[market and trade.ACTIVE or ACTIVE]),desired[i].active),'Active seasons not verified: '..s.recipe)
                assert(equal(copy(p[market and trade.POWER or POWER]),s.power),'Active season change unexpectedly changed power: '..s.recipe)
            end
        end
        for i,s in ipairs(readSlots(b)) do
            if not equal(s.power,desired[i].power) then apply(b,i,s.recipe,desired[i].power) end
        end
        reconcile(b,finalTotal)
        local final=readSlots(b)
        for i,s in ipairs(final) do
            assert(equal(s.power,desired[i].power) and equal(s.active,desired[i].active),'Final verification failed: '..s.recipe)
        end
        return true,final
    end
    function trade.emergencyStop(x)
        if not x or not x.market or x.initialSavePending or not persistence.active or persistence.invalid then return end
        local ok,err=pcall(function()
            local b=x.building; local vm=manager()
            assert(vm:GetAddress()==x.worldAddress and live(b) and b:HasAuthority() and b:GetAddress()==x.address and buildingId(b)==x.id,'Stale market building')
            local desired=readSlots(b)
            for _,slot in ipairs(desired) do slot.power=copy(ZERO) end
            assert(#desired>0,'No trade slots to stop')
            local done,final=transition(b,desired,true); assert(done,'Trade stop failed')
            x.expected=final; x.expectedTotal=copy(b.SeasonalProductionPower)
            log('ERROR','MARKET safety pause verified '..x.id)
        end)
        if not ok then log('ERROR','MARKET safety pause FAILED '..x.id..': '..tostring(err)..'; check native intensity immediately') end
    end

    verifyNoNativeWrite=function(b,buildingState)
        assert(buildingState.expected and buildingState.expectedTotal,'No production snapshot')
        local now=readSlots(b); local prevBy={}; local membership=#now~=#buildingState.expected or buildingState.seasonal~=b.SeasonalManagement
        for _,p in ipairs(buildingState.expected) do if p.recipe~='None' then prevBy[p.recipe]=p end end
        for _,x in ipairs(now) do
            local prev=prevBy[x.recipe]
            if x.recipe~='None' then
                if not prev or not equal(x.active,prev.active) then membership=true end
                prevBy[x.recipe]=nil
            end
        end
        if next(prevBy) then membership=true end
        local total=copy(b.SeasonalProductionPower)
        if membership then
            assert(equal(sum(now),total),'Native assignment total differs from slots')
            for k=1,4 do assert(total[k]>=0 and total[k]<=100,'Native assignment total out of range') end
            updateMembership(buildingState,now); buildingState.expected=now; buildingState.expectedTotal=total
            buildingState.seasonal=b.SeasonalManagement; buildingState.dirty=true; buildingState.uiDirty=true
            persistence.remember(buildingState)
            log('INFO','ASSIGNMENT membership/season accepted '..buildingState.id)
        else
            for i,x in ipairs(now) do
                local prev=buildingState.expected[i]
                assert(x.recipe==prev.recipe and equal(x.power,prev.power) and equal(x.active,prev.active),'Native intensity changed: '..x.recipe)
            end
            assert(equal(total,buildingState.expectedTotal),'Native total intensity changed')
        end
        return now
    end

    -- A running slot may lose tools or resources without changing its output stock.
    -- The bounded safety probe reads only those slots; it never queries inventories.
    function probeActiveBuilding(buildingState)
        local building=buildingState.building
        if not valid(building) or building.Destructed==true then
            ev.discover=true
            return
        end
        local slots=trade.slots(building,buildingState.market)
        for _,probe in ipairs(buildingState.probeSlots) do
            local slot=slots[probe.index]
            local blocked=not slot or row(slot,buildingState.market)~=probe.recipe
                or slot.NoResources_51_E20433714FDCA6DC2FF15E9C92764AF6==true
            if not blocked and not buildingState.market then
                blocked=slot.NoTool_61_D17F06EF45D3CDE6615043B2B5BD35==true
                    or (slot[SETTINGS].CheckAnimals_15_2B59E223419A5B2FED9CB9A5B59C3830==true
                        and slot.HasAnimals_80_FFD0472A4F9E6393527487A989515447==false)
            end
            if blocked then buildingState.dirty=true; return end
        end
    end

end
