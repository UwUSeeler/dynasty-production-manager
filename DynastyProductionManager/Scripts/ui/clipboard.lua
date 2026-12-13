-- Configuration clipboard: plain snapshots, recipe matching and rollback.
return function(context)
    local _ENV=context
    -- Copy/paste uses plain Lua data and native assignment APIs.  No clipboard
    -- action is executed from a nested UI hook; the existing monitor consumes it.
    clipboard={buttons={},pending=nil,hooked=false}
    function clipboard.groups(groups,allowed)
        local result=newGroups()
        for tier,g in ipairs(groups) do
            for _,e in ipairs(g) do
                if not allowed or allowed[e.recipe] then
                    result[tier][#result[tier]+1]={recipe=e.recipe,target=e.target}
                end
            end
        end
        return result
    end
    function clipboard.capture(x,slots,seasonal)
        local out={class=x.class,market=x.market==true,source=x.id,world=x.worldAddress,seasonal=seasonal==true,active={},priorities=clipboard.groups(x.priorities),seasonPriorities={}}
        for k=1,4 do out.seasonPriorities[k]=clipboard.groups(x.seasonPriorities[k]) end
        for _,slot in ipairs(slots) do
            if slot.recipe~='None' and assigned(slot) then
                assert(not out.active[slot.recipe],'Duplicate source recipe')
                out.active[slot.recipe]=copy(slot.active)
            end
        end
        assert(next(out.active),'No assignments to copy')
        return out
    end
    function clipboard.compatible(c,x)
        return c~=nil and x~=nil and c.world==x.worldAddress and c.class==x.class and c.market==(x.market==true)
    end
    function clipboard.hasAssignments(x)
        if not x then return false end
        for _,g in ipairs(x.priorities or {}) do if #g>0 then return true end end
        return false
    end
    function clipboard.canPaste(c,x)
        if not clipboard.compatible(c,x) then return false end
        -- Use cached, verified native slot identities; do not read inventories or
        -- the live native array on a UI repaint. An empty destination still has
        -- native recipe slots, while a different shop type may share none.
        if not x.expected then return false end
        if clipboard.matchData==c and clipboard.matchSlots==x.expected then return clipboard.matchResult end
        local found=false
        for _,s in ipairs(x.expected) do if c.active[s.recipe] then found=true; break end end
        clipboard.matchData=c; clipboard.matchSlots=x.expected; clipboard.matchResult=found
        return found
    end
    -- Construct a complete replacement plan by recipe name, never by slot index.
    -- Destination-only assignments are removed; absent/locked source recipes are
    -- skipped. Refuse an entirely incompatible profile before touching anything.
    function clipboard.build(c,x,slots,locked,mode)
        assert(clipboard.compatible(c,x),'Copy a compatible building first')
        local allowed,seen,desired,skipped={}, {}, {}, {}
        for _,slot in ipairs(slots) do
            local recipe=slot.recipe
            if recipe~='None' then
                assert(not seen[recipe],'Duplicate destination recipe: '..recipe); seen[recipe]=true
                if c.active[recipe] and (assigned(slot) or not locked(recipe)) then allowed[recipe]=true end
            end
            local active=allowed[recipe] and copy(c.active[recipe]) or copy(OFF)
            local power=copy(slot.power)
            for k=1,4 do if not active[k] then power[k]=0 end end
            -- An in-progress recipe may have already consumed resources. No
            -- forced removal or season toggle while that work is in flight.
            assert(not slot.acquired or (mode==c.seasonal and equal(slot.active,active) and equal(slot.power,power)), 'Finish in-progress recipe first: '..recipe)
            desired[#desired+1]={recipe=recipe,power=power,active=active}
        end
        assert(next(allowed),'No compatible unlocked assignments; nothing changed')
        for recipe in pairs(c.active) do if not allowed[recipe] then skipped[#skipped+1]=recipe end end
        table.sort(skipped)
        local priorities=clipboard.groups(c.priorities,allowed); local seasons={}
        -- Source groups normally already match native assignment membership.
        -- Reconcile with the filtered destination flags without copying power.
        syncGroups(priorities,desired,nil,nil,x.defaultTarget)
        for k=1,4 do
            seasons[k]=clipboard.groups(c.seasonPriorities[k],allowed)
            syncGroups(seasons[k],desired,k,priorities,x.defaultTarget)
        end
        local count=0; for _ in pairs(allowed) do count=count+1 end
        return {desired=desired,priorities=priorities,seasonPriorities=seasons,count=count,skipped=skipped}
    end
    function clipboard.context()
        if not enabled or not persistence.active or persistence.invalid then return end
        local panel=getPanel(nil)
        if not valid(panel) or not onProductionPage(panel) or nativeEditMode(panel) then return end
        local b=panel.BuildingReference
        if not valid(b) then return end
        local x=buildingsByAddress[b:GetAddress()]
        if not x or x.failed or not x.ready then return end
        return panel,x
    end
    function clipboard.queue(action)
        if busy or uiEvents.rendering or uiEvents.painting then return end
        local panel,x=clipboard.context()
        if not x then return end
        if action=='copy' and not clipboard.hasAssignments(x) then log('WARN','COPY PASTE rejected: no assignments to copy'); return end
        if action=='paste' and not clipboard.canPaste(clipboard.data,x) then log('WARN','COPY PASTE rejected: incompatible or empty clipboard'); return end
        clipboard.pending={action=action,address=x.address,id=x.id,panel=panel:GetAddress(),world=x.worldAddress,data=action=='paste' and clipboard.data or nil}
    end
    function clipboard.isLocked(vm,recipe)
        local m=vm.Technology_CraftingRecipes_Locked
        local key=FName(recipe)
        if not m:Contains(key) then return false end
        local value=m:Find(key)
        if type(value)~='boolean' then value=value:get() end
        assert(type(value)=='boolean','Cannot verify recipe unlock: '..recipe)
        return value
    end
    function clipboard.apply(c,x,b,vm,slots)
        local oldMode=b.SeasonalManagement==true
        local oldGroups,oldSeasons=x.priorities,x.seasonPriorities
        local function locked(recipe) return not x.market and clipboard.isLocked(vm,recipe) end
        local proposed=clipboard.build(c,x,slots,locked,oldMode)
        assert(persistence.flush(true),'Cannot flush previous settings')
        local changedNative=false
        local ok,err=pcall(function()
            changedNative=true
            if oldMode~=c.seasonal then
                controller():Server_UpdateProductionOnSeasonalManagementChanged(b,c.seasonal)
                assert(b.SeasonalManagement==c.seasonal,'Seasonal mode change not verified')
                -- The native mode switch can recalculate power/active flags. Build
                -- from the new snapshot, while retaining the preflight recipe set.
                local fresh=readSlots(b)
                assert(#fresh==#slots,'Slot count changed during mode switch')
                for i,slot in ipairs(fresh) do assert(slot.recipe==slots[i].recipe,'Recipe changed during mode switch') end
                local want={}
                for i,slot in ipairs(fresh) do
                    local active=proposed.desired[i].active
                    local power=copy(slot.power)
                    for k=1,4 do if not active[k] then power[k]=0 end end
                    want[i]={recipe=slot.recipe,active=copy(active),power=power}
                end
                proposed.desired=want
            end
            local done,final=transition(b,proposed.desired,false)
            assert(done,'Wait for acquired resources before pasting')
            x.priorities=proposed.priorities; x.seasonPriorities=proposed.seasonPriorities
            x.seasonal=c.seasonal; x.expected=final; x.expectedTotal=copy(b.SeasonalProductionPower)
            persistence.remember(x)
        end)
        if not ok then
            x.priorities=oldGroups; x.seasonPriorities=oldSeasons
            local restored,why=pcall(function()
                if changedNative then
                    if b.SeasonalManagement~=oldMode then
                        controller():Server_UpdateProductionOnSeasonalManagementChanged(b,oldMode)
                        assert(b.SeasonalManagement==oldMode,'Rollback seasonal mode failed')
                    end
                    local done,final=transition(b,slots,true); assert(done,'Rollback failed')
                    x.expected=final; x.expectedTotal=copy(b.SeasonalProductionPower); x.seasonal=oldMode
                end
                persistence.remember(x)
            end)
            if not restored then
                x.failed=true; x.ready=false; trade.emergencyStop(x)
                log('ERROR','COPY PASTE rollback FAILED '..x.id..': '..tostring(why)..'; inspect assignments and restart game')
            end
            error(err)
        end
        unwatch(x); x.watchRecipes={}; x.probeSlots={}; x.stockSnapshot={}; x.retry={}; x.blockReasons={}; x.chosen=nil; x.deferredAt=nil
        x.dirty=true; x.uiDirty=true; x.lastRunTick=nil; x.urgentStop=x.market==true
        log('INFO','COPY PASTE applied '..x.id..' assignments='..proposed.count..' skipped='..table.concat(proposed.skipped,','))
        return proposed
    end
    function clipboard.run(vm)
        local req=clipboard.pending; clipboard.pending=nil
        if not req then return end
        local panel,x=clipboard.context()
        if not x or x.address~=req.address or x.id~=req.id or x.worldAddress~=req.world or panel:GetAddress()~=req.panel then return end
        local ok,err=pcall(function()
            local b=resolve(vm,x); local slots=verifyNoNativeWrite(b,x)
            if req.action=='copy' then
                clipboard.data=clipboard.capture(x,slots,b.SeasonalManagement)
                log('INFO','COPY PASTE copied '..x.id)
            else
                assert(req.data and clipboard.compatible(req.data,x),'Clipboard no longer compatible')
                -- Restore UI overrides before the native assignment list rebuild.
                closeManagementUI(); clipboard.apply(req.data,x,b,vm,slots)
                -- Native page rebuild is deliberately isolated from the successful
                -- paste. If unavailable, reopening the page shows native changes.
                local good,why=pcall(function()
                    if valid(panel) and sameWidget(panel.BuildingReference,b) and onProductionPage(panel) then
                        panel:UpdateManagementDetails()
                    end
                end)
                if not good then log('WARN','COPY PASTE UI refresh warning: '..tostring(why)..'; reopen building') end
            end
            uiEvents.dirty=true
        end)
        if not ok then log('WARN','COPY PASTE rejected: '..tostring(err)); uiEvents.dirty=true end
    end


end
