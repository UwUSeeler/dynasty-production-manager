-- Central scheduler: event queues, deadlines and bounded safety probes.
return function(context)
    local _ENV=context
    -- Bounded background work: at most one discovery class OR one building job per tick.
    tick=0
    PRODUCTION_INTERVAL_TICKS=Config.PRODUCTION_INTERVAL_TICKS -- 2 seconds minimum, only when dirty
    DISCOVERY_INTERVAL_TICKS=Config.DISCOVERY_INTERVAL_TICKS -- one class per second, only on discovery request
    queue,queued={},{}
    head,tail=1,0
    lastDiscovery=-100
    lastDialog=nil
    lastVerified=nil
    lastVerifyTick=-100
    lastCaptureTick=-100
    autoStart=true
    readinessTicks=0
    nextUIInspection=0
    nextCalendarCheck=0
    function enqueue(x)
        if x.failed or queued[x] then return end
        tail=tail+1; queue[tail]=x; queued[x]=true
    end
    function popJob(dialog,selected)
        -- Rotate a job whose native assignment dialog is open, without blocking others.
        local n=tail-head+1
        local urgent
        for i=head,tail do local x=queue[i]; if x and x.urgentStop and not x.failed and buildingsByAddress[x.address]==x and not (dialog and x==selected) then urgent=x; break end end
        for _=1,n do
            local x=queue[head]; queue[head]=nil; head=head+1; queued[x]=nil
            if buildingsByAddress[x.address]==x and not x.failed then
                if (dialog and x==selected) or (urgent and x~=urgent) or (not x.urgentStop and x.lastRunTick and tick-x.lastRunTick<PRODUCTION_INTERVAL_TICKS) then enqueue(x) else
                    if head>tail then head=1; tail=0; queue={} end
                    return x
                end
            end
        end
        if head>tail then head=1; tail=0; queue={} end
    end
    function processScheduledWork()
        if busy then return end
        tick=tick+1
        if persistence.active then persistence.flush(false) end
        if not enabled then
            if uiActive and not persistence.invalid then closeManagementUI() end
            if not autoStart or next(buildingsByAddress) or tick%Config.STARTUP_TICKS~=0 then return end
            local ready=pcall(function()
                local vm=manager(true); controller(true)
                local lib=StaticFindObject('/Script/Engine.Default__GameplayStatics'); assert(valid(lib))
                local gm=lib:GetGameMode(vm); assert(live(gm) and valid(gm.SaveGameReference))
            end)
            readinessTicks=ready and readinessTicks+1 or 0
            if readinessTicks<Config.READY_CHECKS then return end
            autoStart=false; guarded('Auto start',start); return
        end
        -- Idle ticks inspect Lua flags/deadlines only. Access UE4SS objects only
        -- when a real job, a UI reconciliation, or a safety deadline is due.
        local now=os.time()
        local calendarDue=now>=nextCalendarCheck or ev.dayHint
        local uiDue=uiEvents.inspect or uiEvents.verifyRequested or next(pending)~=nil or clipboard.pending~=nil or now>=nextUIInspection
        local work=calendarDue or uiDue or productionPending or ev.discover or ev.allItems or next(ev.items)~=nil or discoveryActive or head<=tail
        if not work then
            for _,x in pairs(buildingsByAddress) do
                if not x.failed then
                    if x.dirty or (x.deferredAt and now>=x.deferredAt) or (x.ready and #(x.probeSlots or {})>0 and (not x.nextProbe or now>=x.nextProbe)) then work=true; break end
                    for _,due in pairs(x.retry or {}) do if now>=due then work=true; break end end
                    if work then break end
                end
            end
        end
        if not work then return end
        guarded('Scheduler',function()
            local vm=manager()
            if calendarDue then
                nextCalendarCheck=now+Config.CALENDAR_CHECK
                refreshStorage(vm)
                local ok,why=pcall(calendar,vm)
                if not ok then ev.dayHint=false; if not ev.calendarError then ev.calendarError=true; log('WARN','CALENDAR warning '..tostring(why)) end end
            end
            if vm:GetFullName()~=worldName or vm:GetAddress()~=worldAddress then persistence.invalidate(); error('World changed; restart mod/game') end
            if not uiEvents.installed or (next(uiEvents.missing) and calendarDue) then uiEvents.install(); uiEvents.installed=true end
            if not inputHooksInstalled or (calendarDue and next(inputHooksMissing)) then
                installInputHooks(); inputHooksInstalled=true
            end
            if calendarDue and next(ev.missing) then installEvents() end
            if clipboard.pending then clipboard.run(vm) end
            -- Before a native production write, re-check the selected page so a
            -- newly opened assignment dialog cannot be modified by the scheduler.
            local panel,selected=selectUI(true)
            local dialog,active
            if uiDue then
                uiEvents.inspect=false
                nextUIInspection=now+(selected and Config.UI_OPEN_CHECK or Config.UI_CLOSED_CHECK)
            end
            dialog=valid(panel) and valid(panel.ChildPanel) and panel.ChildPanel:IsVisible()
            active=selected and not dialog and onProductionPage(panel)
            local leftDialog=lastDialog and lastDialog~=selected or (lastDialog and not dialog)
            if dialog and selected then
                if lastDialog~=selected or (uiDue and tick-lastCaptureTick>=Config.UI_VERIFY_TICKS) then
                    local ok,err=pcall(function() captureOutputIds(panel,resolve(vm,selected)) end)
                    if not ok then log('WARN','RECIPE capture warning '..tostring(err)) end
                    lastCaptureTick=tick
                end
                uiEvents.verifyRequested=false -- verify when the assignment dialog closes
                if uiActive then closeManagementUI() end
            elseif active and not selected.failed then
                local ok,err=pcall(function()
                    if selected~=lastVerified or leftDialog or next(pending) or uiEvents.verifyRequested or (uiDue and tick-lastVerifyTick>=Config.UI_VERIFY_TICKS) then
                        verifyNoNativeWrite(resolve(vm,selected),selected)
                        lastVerified=selected; lastVerifyTick=tick; uiEvents.verifyRequested=false
                    end
                    if next(pending) then local current; panel,current=selectUI(true); flushInput(panel,current) end
                end)
                if not ok then selected.failed=true; selected.ready=false; trade.emergencyStop(selected); log('ERROR','BUILDING paused '..selected.id..': '..tostring(err)); closeManagementUI() end
            else pending={}; uiEvents.verifyRequested=false end
            lastDialog=dialog and selected or nil
            if ev.discover and not discoveryActive then
                ev.discover=false; discoveryActive=true; discoveryIndex=1; discoverySeen={}
            end
            if productionPending then
                productionPending=false
                for _,x in pairs(buildingsByAddress) do enqueue(x) end
            end
            local now=os.time()
            for _,x in pairs(buildingsByAddress) do
                if not x.failed then
                    if x.deferredAt and now>=x.deferredAt then x.dirty=true end
                    for _,due in pairs(x.retry or {}) do if now>=due then x.dirty=true; break end end
                    if x.dirty then enqueue(x) end
                end
            end
            if ev.allItems then
                ev.allItems=false; for item in pairs(ev.watch) do ev.items[item]=true end
            end
            local scanDue=discoveryActive and tick-lastDiscovery>=(initialDiscovery and Config.INITIAL_DISCOVERY_TICKS or DISCOVERY_INTERVAL_TICKS)
            local item=next(ev.items)
            if scanDue then
                discoverStep(vm); lastDiscovery=tick
            elseif item and (tick%2==0 or head>tail) then
                ev.items[item]=nil
                local ok,why=pcall(updateWatchedItem,vm,item)
                if not ok then log('WARN','EVENT stock warning '..tostring(why)) end
            else
                local x=popJob(dialog,selected)
                if x then
                    x.lastRunTick=tick
                    local ok,err=pcall(function() cycle(vm,x); x.dirty=false; x.urgentStop=false; x.ready=true end)
                    if not ok then
                        x.failed=true; x.ready=false; trade.emergencyStop(x); log('ERROR','BUILDING paused '..x.id..': '..tostring(err)..'; inspect native settings and restart game')
                        if x==selected and uiActive then closeManagementUI() end
                    end
                else
                    -- Cheap probe only of running slots, one building per tick, never all recipes.
                    for _,candidate in pairs(buildingsByAddress) do
                        if not candidate.failed and candidate.ready and not (dialog and candidate==selected) and #(candidate.probeSlots or {})>0 and (not candidate.nextProbe or now>=candidate.nextProbe) then
                            candidate.nextProbe=now+Config.ACTIVE_PROBE
                            local ok,why=pcall(probeActiveBuilding,candidate)
                            if not ok then candidate.dirty=true; log('WARN','PROBE warning '..tostring(why)) end
                            break
                        end
                    end
                end
            end
            -- Hooks repaint immediately. The monitor renders only dirty pages or
            -- pages requiring a fallback because a native hook is unavailable.
            local pageKey=active and (tostring(selected.address)..':'..tostring(selected.uiSeason)..':'..tostring(panel:GetAddress())..':'..tostring(nativeEditMode(panel))) or nil
            if pageKey~=uiEvents.pageKey then uiEvents.pageKey=pageKey; uiEvents.dirty=true end
            if (active or uiActive) and (uiEvents.dirty or (selected and selected.uiDirty) or not uiActive or (uiDue and (uiEvents.hasMissingFor(selected) or uiEvents.warned)) or not active) then
                refreshManagementUI()
            end
            if not active and not uiActive then uiEvents.dirty=false; uiEvents.verifyRequested=false end
        end)
    end
    function runScheduler()
        local ok,err=pcall(processScheduledWork)
        if not ok then enabled=false; log('ERROR','Monitor ERROR: '..tostring(err)..'; restart game') end
    end

    function launch()
        RegisterKeyBind(Key.P,function()
            ExecuteInGameThread(function() guarded('Priority input',function() editSelected('tier') end) end)
        end)
        monitor=LoopInGameThreadWithDelay(Config.TICK_MS,runScheduler)
        log('INFO','Dynasty Production Manager '..Config.VERSION..' loaded; waiting for a world')
    end

end
