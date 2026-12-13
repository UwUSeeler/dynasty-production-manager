-- Display status and individual recipe rows.
return function(context)
    local _ENV=context
    -- Keep the native status and colour authoritative for errors and actual work.
    -- Never infer "Producing" from demand or from planned intensity alone.
    function uiEvents.statusText(native,e)
        local label=native:lower():match('^%s*(.-)%s*$')
        local idle=label=='paused' or label=='pausiert'
        local working=label=='working' or label=='producing' or label=='selling' or label=='arbeitet' or label=='produktion' or label=='verkauft'
        -- Explicit native errors (including unrecognized/localized errors) win.
        if not idle and not working then return native end
        if not e.currentSeason then return native end
        -- A reached threshold is not an input shortage when the game is idle.
        if e.power==0 and type(e.stock)=='number' and not trade.needs(e.market,e.stock,e.target) then
            return e.market and 'Reserve reached' or 'Target reached'
        end
        if idle and e.noWorkers then return 'No workers' end
        if e.noAnimals then return 'No animals' end
        if e.noTool then return 'Missing tools' end
        if e.noResources then return 'Missing resources' end
        if type(e.stock)~='number' then return native end
        local needs=trade.needs(e.market,e.stock,e.target)
        if e.power>0 then
            -- Work may continue until the next verified transition. Do not claim
            -- a stop or a new start until native power/status agree.
            if working then return e.market and 'Selling' or 'Producing' end
            return native
        end
        if not needs then return e.market and 'Reserve reached' or 'Target reached' end
        if e.blockReason then return e.blockReason end
        if e.chosen and e.chosen<e.tier then return 'Waiting for P'..e.chosen end
        return 'Paused'
    end
    function uiEvents.paintStatus(w,e,x,slot,season)
        if not x or not slot or not valid(w.txt_Status) or not x.statusSeason then return end
        local ok,err=pcall(function()
            local k=season or x.statusSeason
            e.currentSeason=k==x.statusSeason
            e.market=x.market
            e.power=slot[x.market and trade.POWER or POWER][k]
            e.chosen=x.chosen
            e.noWorkers=x.building.NoWorkersForProduction==true
            e.noResources=slot.NoResources_51_E20433714FDCA6DC2FF15E9C92764AF6==true
            if not x.market then
                e.noTool=slot.NoTool_61_D17F06EF45D3CDE6615043B2B5BD35==true
                e.noAnimals=slot[SETTINGS].CheckAnimals_15_2B59E223419A5B2FED9CB9A5B59C3830==true and slot.HasAnimals_80_FFD0472A4F9E6393527487A989515447==false
            end
            e.blockReason=x.retry and x.retry[e.recipe] and x.blockReasons and x.blockReasons[e.recipe] or nil
            local widget=w.txt_Status
            local current=widget:GetText():ToString()
            local prev=overrideIndex[tostring(widget:GetAddress())..':text:']
            local native=prev and current==prev.written and prev.original or current
            local value=uiEvents.statusText(native,e)
            if value~=current then changeText(widget,value) end
        end)
        -- A missing status property must never disable the rest of the UI.
        if not ok and not uiEvents.statusWarned then uiEvents.statusWarned=true; log('WARN','UI STATUS fallback '..tostring(err)) end
    end
    function uiEvents.paintRow(w,e,x,slot,season)
        neutralize(w)
        local market=trade.isRow(w,true)
        if market then
            hide(w.Overlay_Left_Arrow); hide(w.Overlay_Right_Arrow)
            changeText(w.txt_Power,'P'..e.tier)
            -- Native # is stock; sale/day column becomes the reserve, coins/day stays native.
            changeText(w.txt_Storage,tostring(e.stock))
            changeText(w.txt_TotalProduction,tostring(e.target))
        else
            hide(w.LeftArrow_Overlay); hide(w.RightArrow_Overlay)
            changeText(w.txt_Power,'P'..e.tier)
            changeText(w.txt_TotalProduction,e.stock..' / '..e.target..(e.multi and ' (min)' or ''))
        end
        uiEvents.paintStatus(w,e,x,slot,season)
    end

end
