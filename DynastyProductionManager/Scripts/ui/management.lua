-- Native management UI: verified widget overrides, input, status, footer and clipboard.
return function(context)
    local _ENV=context
    -- Native management UI overrides are reversible when leaving the page.
    uiOverrides = {}
    overrideIndex = {}
    uiActive = false
    -- Preserve native recipe indices while reordering visual children.
    sortMode=true -- Automatically sort; disable only if native layout verification fails.
    editSelected = nil
    shownPanel = nil
    shownBuilding = nil
    shownSeason = nil
    shownRows = nil
    pending={}
    held={Left=false,Right=false}
    lastUIError = nil
    lastSortKey = nil
    refreshManagementUI = nil
    uiEvents={hooks={},missing={},rows={},dirty=true,rendering=false,painting=false,scheduled=false}
    inputHooks={}
    inputHooksMissing={}
    layout=nil
    function children(list)
        local a={}
        for i=0,list:GetChildrenCount()-1 do a[#a+1]=list:GetChildAt(i) end
        return a
    end
    function sameWidget(a,b)
        return valid(a) and valid(b) and a:GetAddress()==b:GetAddress()
    end
    function sameOrder(a,b)
        if #a~=#b then return false end
        for i,w in ipairs(a) do if not sameWidget(w,b[i]) then return false end end
        return true
    end
    function contains(a,w)
        for _,v in ipairs(a) do if sameWidget(v,w) then return true end end
        return false
    end
    function attach(list,w,style)
        local slot=list:AddChild(w)
        assert(valid(slot),'AddChild failed')
        if style then
            local ok,err=pcall(function()
                slot:SetPadding(style.padding)
                slot:SetHorizontalAlignment(style.h)
                slot:SetVerticalAlignment(style.v)
            end)
            if not ok then log('WARN','SORT scroll slot style fallback: '..tostring(err)) end
        end
    end
    function remove(list,w)
        assert(list:RemoveChild(w),'RemoveChild failed')
    end
    function trade.panelMarket(panel) return valid(panel) and trade.isBuilding(panel.BuildingReference) end
    function trade.list(panel) if trade.panelMarket(panel) then return panel.MarketTradeSlots end; return panel.CraftingRecipesSlots end
    function trade.navArray(panel) if trade.panelMarket(panel) then return panel.MarketTradeSlotsArray end; return panel.CraftingSlotsArray end
    function trade.navField(panel) return trade.panelMarket(panel) and 'SelectedTradeSlotIndex' or 'SelectedCraftingSlotIndex' end
    function trade.isRow(w,market)
        return valid(w) and w:GetFullName():find(market and 'UI_BuildingDetails_TradeSlot_C ' or 'UI_BuildingDetails_CraftingSlot_C ',1,true)==1
    end
    function trade.rowIndex(w,market) if market then return w.ItemTradeIndex end; return w.ItemProductionIndex end
    function trade.rowProgress(w,market) if market then return w.ItemTradeProgress end; return w.ItemProductionProgress end
    function syncNavigation(panel,order)
        assert(valid(panel),'Missing native panel')
        local array=trade.navArray(panel)
        local indexField=trade.navField(panel)
        assert(#array==#order,'Native crafting array count differs')
        local before={}; local selected
        for i=1,#array do
            before[i]=array[i]
            assert(valid(before[i]) and contains(order,before[i]),'Native array membership differs')
            assert(before[i].Index==i-1,'Unexpected native navigation index')
            if before[i].IsActive then assert(not selected,'Multiple active native rows'); selected=before[i] end
        end
        local previousIndex=panel[indexField]
        if selected then assert(selected.Index==previousIndex,'Native selection mismatch before sort') end
        local indices={}; for i,w in ipairs(before) do indices[i]=w.Index end
        local ok,err=pcall(function()
            for i,w in ipairs(order) do array[i]=w end
            for i,w in ipairs(order) do
                w.Index=i-1
                assert(sameWidget(array[i],w) and w.Index==i-1,'Native navigation write not verified')
                if selected and sameWidget(selected,w) then panel[indexField]=i-1 end
            end
            if selected then assert(panel[indexField]==selected.Index,'Native selected index not verified') end
        end)
        if not ok then
            local restored,why=pcall(function()
                for i,w in ipairs(before) do array[i]=w; w.Index=indices[i] end
                panel[indexField]=previousIndex
            end)
            if not restored then log('WARN','SORT navigation rollback warning: '..tostring(why)) end
            error(err)
        end
        if selected then
            log('DEBUG','SORT selection index '..previousIndex..' -> '..panel[indexField])
        end
    end
    function restoreLayout()
        local l=layout
        if not l then return end
        layout=nil
        local ok,err=pcall(function()
            if not valid(l.list) or l.list:GetAddress()~=l.address then return end
            if not valid(l.panel) or not valid(l.panel.BuildingReference) or l.panel.BuildingReference:GetAddress()~=l.building then return end
            local now=children(l.list)
            -- If the game rebuilt/reordered the list, only remove our own headers.
            -- During a failed transaction restore all originals if no unknown row appeared.
            local own= sameOrder(now,l.expected)
            if l.mutating then
                own=true
                for _,w in ipairs(now) do
                    if not contains(l.original,w) and not contains(l.headers,w) then own=false end
                end
            end
            if own then
                for _,w in ipairs(l.original) do
                    assert(valid(w),'Original row no longer valid')
                    local parent=w:GetParent()
                    assert(not valid(parent) or sameWidget(parent,l.list),'Original row moved to a different panel')
                end
                for _,w in ipairs(now) do remove(l.list,w) end
                for i,w in ipairs(l.original) do attach(l.list,w,l.styles[i]) end
                assert(sameOrder(children(l.list),l.original),'Original order not restored')
                if l.navigationSynced then syncNavigation(l.panel,l.original) end
                log('DEBUG','SORT original order restored')
            else
                for _,w in ipairs(now) do if contains(l.headers,w) then remove(l.list,w) end end
                log('DEBUG','SORT game rebuilt list; leaving native order untouched')
            end
        end)
        if not ok then log('WARN','SORT restore warning: '..tostring(err)..'; close and reopen management') end
    end
    function sortRows(panel,list,rows)
        local original=children(list)
        assert(#original==#rows,'Only configured recipe rows may be sorted')
        local l={panel=panel,list=list,address=list:GetAddress(),building=panel.BuildingReference:GetAddress(),original=original,styles={},headers={},expected={},mutating=false,navigationSynced=false}
        local ordered={}
        for i,r in ipairs(rows) do
            assert(sameWidget(original[i],r.w),'Unexpected row order')
            local slot=r.w.Slot
            assert(valid(slot),'Missing scroll slot')
            local p=slot.Padding
            l.styles[i]={padding={Left=p.Left,Top=p.Top,Right=p.Right,Bottom=p.Bottom},h=slot.HorizontalAlignment,v=slot.VerticalAlignment}
            ordered[i]={w=r.w,tier=r.e.tier,idx=i}
        end
        table.sort(ordered,function(a,b) if a.tier~=b.tier then return a.tier<b.tier end return a.idx<b.idx end)
        for _,r in ipairs(ordered) do l.expected[#l.expected+1]=r.w end
        if sameOrder(original,l.expected) then log('DEBUG','SORT already ordered rows='..#rows); return end
        layout=l; l.mutating=true
        for _,w in ipairs(original) do remove(list,w) end
        for _,r in ipairs(ordered) do attach(list,r.w,l.styles[r.idx]) end
        assert(sameOrder(children(list),l.expected),'Sorted order not verified')
        syncNavigation(panel,l.expected)
        l.navigationSynced=true
        l.mutating=false
        log('DEBUG','SORT VERIFIED rows='..#rows)
    end
    -- Keep one restoration entry per widget/property. If the game rewrites a
    -- value, capture that new native value before applying the mod again.
    function override(widget,kind,value,field)
        assert(valid(widget),'Missing UI widget')
        local address=widget:GetAddress()
        local k=tostring(address)..':'..kind..':'..tostring(field or '')
        local function read()
            if kind=='visibility' then return widget:GetVisibility() end
            if kind=='field' then return widget[field] end
            return widget:GetText():ToString()
        end
        local current=read()
        local e=overrideIndex[k]
        if not e then
            e={widget=widget,address=address,original=current,kind=kind,field=field,written=value}
            overrideIndex[k]=e; uiOverrides[#uiOverrides+1]=e
        elseif current~=e.written then
            e.original=current
        end
        e.written=value
        if current==value then return end
        if kind=='visibility' then widget:SetVisibility(value)
        elseif kind=='field' then widget[field]=value
        else widget:SetText(FText(value)) end
        assert(read()==value,'UI override not verified: '..kind)
    end
    function hide(widget) override(widget,'visibility',2) end
    function changeText(widget,value) override(widget,'text',value) end
    function restoreNativeUI()
        if uiEvents.restoreFooter then uiEvents.restoreFooter() end
        if uiEvents.hideClipboard then uiEvents.hideClipboard() end
        restoreLayout()
        lastSortKey=nil
        for i=#uiOverrides,1,-1 do
            local e=uiOverrides[i]
            local ok,err=pcall(function()
                if not valid(e.widget) or e.widget:GetAddress()~=e.address then return end
                if e.kind=='visibility' then
                    if e.widget:GetVisibility()==e.written then e.widget:SetVisibility(e.original) end
                elseif e.kind=='field' then
                    if e.widget[e.field]==e.written then e.widget[e.field]=e.original end
                elseif e.widget:GetText():ToString()==e.written then
                    e.widget:SetText(FText(e.original))
                end
            end)
            if not ok then log('WARN','UI restore warning: '..tostring(err)) end
        end
        uiOverrides={}; overrideIndex={}
    end
    fallbackPanel, fallbackScanAt=nil,0
    function panelMatches(w,b)
        if not valid(w) or not w:IsVisible() or not w:GetFullName():find('UI_ManagementDetails_Building_C ',1,true) then return false end
        if not valid(w.BuildingReference) or (b and w.BuildingReference:GetAddress()~=b:GetAddress()) then return false end
        local m=w.BookManagementReference
        local book=valid(m) and m.BookReference or nil
        return valid(m) and m:IsVisible() and sameWidget(m.ManagementDetails,w) and valid(book) and book:IsVisible()
            and sameWidget(book.ManagementTabReference,m) and valid(book.TabSlot) and sameWidget(book.TabSlot:GetContent(),m)
            and valid(trade.list(w)) and (trade.list(w):IsVisible() or (valid(w.ChildPanel) and w.ChildPanel:IsVisible())
                or (trade.list(w):GetChildrenCount()==0 and valid(trade.panelMarket(w) and w.UI_EditAssigments_Button_Trading or w.UI_EditAssigments_Button_Production)
                    and (trade.panelMarket(w) and w.UI_EditAssigments_Button_Trading or w.UI_EditAssigments_Button_Production):IsVisible()))
    end
    function getPanel(b)
        local pc=controller()
        local hud=pc.UI_PlayerHUDReference
        if valid(hud) then
            local book=hud.UI_Book
            if not valid(book) or not book:IsVisible() then return nil end
            local m=book.ManagementTabReference
            if not valid(m) or not m:IsVisible() then return nil end
            local w=m.ManagementDetails
            if panelMatches(w,b) then return w end
            return nil
        end
        -- Some loading states have no HUD reference. Avoid scanning every UI tick.
        if panelMatches(fallbackPanel,b) then return fallbackPanel end
        if os.time()<fallbackScanAt then return nil end
        fallbackScanAt=os.time()+Config.UI_CLOSED_CHECK; fallbackPanel=nil
        for _,w in ipairs(FindAllOf('UI_ManagementDetails_Building_C') or {}) do
            if panelMatches(w,b) then
                if fallbackPanel then fallbackPanel=nil; return nil end
                fallbackPanel=w
            end
        end
        return fallbackPanel
    end
    -- AssignmentsEditMode and BookVisibility are native mode state, not proof
    -- that the crafting list is closed. Use the actual widget hierarchy instead.
    function onProductionPage(panel)
        if not valid(panel) then return false,'no matching panel' end
        if not panel:IsVisible() then return false,'panel hidden' end
        local management=panel.BookManagementReference
        if not valid(management) or not sameWidget(management.ManagementDetails,panel) or not management:IsVisible() then return false,'management inactive' end
        local book=management.BookReference
        if not valid(book) or not book:IsVisible() or not sameWidget(book.ManagementTabReference,management) then return false,'book inactive' end
        if not valid(book.TabSlot) or not sameWidget(book.TabSlot:GetContent(),management) then return false,'other book tab' end
        -- Keep native assignment creation dialogs untouched.
        if valid(panel.ChildPanel) and panel.ChildPanel:IsVisible() then return false,'child dialog visible' end
        local child=trade.list(panel)
        -- An empty assignments list may be collapsed by the native UI. Its
        -- Edit Assignments control identifies the same page without requiring
        -- a dummy recipe just to paste into an empty building.
        if valid(child) and not child:IsVisible() and child:GetChildrenCount()==0 then
            child=trade.panelMarket(panel) and panel.UI_EditAssigments_Button_Trading or panel.UI_EditAssigments_Button_Production
        end
        for i=1,30 do
            if not valid(child) or not child:IsVisible() then return false,'crafting hierarchy hidden' end
            local parent=child:GetParent()
            if not valid(parent) then break end
            if parent:GetFullName():find('WidgetSwitcher ',1,true)==1 and not sameWidget(parent:GetActiveWidget(),child) then return false,'inactive widget switcher' end
            child=parent
        end
        return true,trade.panelMarket(panel) and 'trade page visible' or 'crafting page visible'
    end
    function captureOutputIds(panel,b)
        if trade.isBuilding(b) then return end
        if not valid(panel) or not valid(panel.ChildPanel) or not panel.ChildPanel:IsVisible() then return end
        local orders=panel.AssignmentOrdersPanel
        if not valid(orders) then return end
        for i=1,#orders.Assignments do
            local slot=orders.Assignments[i]
            if valid(slot) and slot.IsCraftingSlot then
                pcall(function()
                    local p=b.CurrentWorkersProduction[slot['Production Progress Index']+1]
                    local r=slot['Crafting Recipe']
                    if row(p)==r.RecipeID_14_7201BEC448BA425AC71BF3AB797F91D0:ToString() then rememberOutputs(p,r) end
                end)
            end
        end
    end
    function nativeEditMode(panel)
        return valid(panel) and panel.AssignmentsEditMode==true
    end
    function neutralize(w)
        assert(type(w.ProductionPowerPerClick)=='number','ProductionPowerPerClick not readable')
        override(w,'field',0,'ProductionPowerPerClick')
    end
    function selectedRecipe(panel,b)
        local selected; local market=trade.isBuilding(b)
        for _,w in ipairs(children(trade.list(panel))) do
            if trade.isRow(w,market) and w:IsVisible() and w.IsActive then
                assert(not selected,'Multiple selected rows'); selected=w
            end
        end
        assert(selected,'Select a recipe row first')
        assert(selected.Index==panel[trade.navField(panel)],'Selection index mismatch')
        local recipe=row(trade.slots(b)[trade.rowIndex(selected,market)+1],market)
        assert(recipe==row(trade.rowProgress(selected,market),market),'Selected recipe mismatch')
        return recipe,selected
    end
    function findEntry(buildingState,recipe)
        for t,g in ipairs(groupsFor(buildingState,buildingState.uiSeason)) do for j,e in ipairs(g) do
            if e.recipe==recipe then return e,t,j end
        end end
    end
    function editRecipe(buildingState,recipe,action,amount)
        local entry,tier,index=findEntry(buildingState,recipe)
        assert(entry,'Recipe not managed: '..recipe)
        local groups=groupsFor(buildingState,buildingState.uiSeason)
        amount=amount or 1
        if action=='up' then entry.target=math.min(Config.MAX_TARGET,entry.target+amount)
        elseif action=='down' then entry.target=math.max(buildingState.market and 0 or 1,entry.target-amount)
        elseif action=='tier' then
            table.remove(groups[tier],index); tier=tier%4+1; table.insert(groups[tier],entry)
            lastSortKey=nil
        else error('Unknown action') end
        buildingState.dirty=true; buildingState.uiDirty=true -- queue changes even when native production is idle
        if buildingState.market and action=='up' then
            local snap=(buildingState.stockSnapshot or {})[recipe]
            if snap and type(snap.stock)=='number' and snap.stock<=entry.target then buildingState.urgentStop=true end
        end
        persistence.remember(buildingState)
        log('DEBUG','UI EDIT '..buildingState.id..' '..recipe..' tier='..tier..' target='..entry.target..'; queued event')
    end
    function closeManagementUI()
        uiActive=false; shownPanel=nil; shownRows=nil; shownBuilding=nil; shownSeason=nil; pending={}
        uiEvents.rows={}; uiEvents.dirty=true
        restoreNativeUI()
    end
    -- Only controller press/release state is authoritative. Both generated
    -- callbacks can report the same state. Never count them independently.
    function inputEdge(direction,pressed)
        if pressed~=true then held[direction]=false; return false end
        if held[direction] then return false end
        held[direction]=true
        return true
    end
    function selectUI(allowFailed)
        local panel=getPanel(nil)
        local x=valid(panel) and buildingsByAddress[panel.BuildingReference:GetAddress()] or nil
        if x and (x.failed or not x.ready) and not allowFailed then x=nil end
        local season=nil
        if x and x.building.SeasonalManagement==true then
            -- AssignmentSeason comes from native crafting rows, not guessed page numbers.
            for _,w in ipairs(children(trade.list(panel))) do
                if trade.isRow(w,x.market) then
                    local k=w.AssignmentSeason+1
                    if k<1 or k>4 or (season and season~=k) then return nil,nil end
                    season=k
                end
            end
            if not season and not (valid(panel.ChildPanel) and panel.ChildPanel:IsVisible()) and #children(trade.list(panel))>0 then x=nil end
        end
        if x then x.uiSeason=season end
        return x and panel or nil,x
    end

    function uiEvents.stepAmount(pc)
        local ok,amount=pcall(function()
            local function down(name) return pc:IsInputKeyDown({KeyName=FName(name)})==true end
            if down('LeftControl') or down('RightControl') then return 100 end
            if down('LeftShift') or down('RightShift') then return 10 end
            return 1
        end)
        if not ok then
            if not uiEvents.modifierWarned then uiEvents.modifierWarned=true; log('WARN','UI MODIFIER unavailable: '..tostring(amount)) end
            return 1
        end
        return amount
    end
    function queueController(pc,direction,action)
        if not valid(pc) or not pc:IsLocalController() then return end
        local pressed=pc['UI_'..direction..'_Pressed']
        -- Latch even outside the production page, so navigation cannot carry
        -- a held key into edit mode. Release is observed regardless of UI state.
        if not inputEdge(direction,pressed) then return end
        if not enabled or busy then return end
        local ok,err=pcall(function()
            local panel,buildingState=selectUI(); if not buildingState then return end
            local b=resolve(manager(),buildingState)
            if not onProductionPage(panel) or not nativeEditMode(panel) or panel.IsFocused~=true then
                log('DEBUG','INPUT ignored '..direction..' outside target edit mode'); return
            end
            if not sameWidget(panel.BookManagementReference.BookReference.PlayerControllerReference,pc) then return end
            local recipe=selectedRecipe(panel,b)
            if not findEntry(buildingState,recipe) then return end
            pending[#pending+1]={recipe=recipe,action=action,amount=uiEvents.stepAmount(pc),address=buildingState.address,panel=panel:GetAddress(),season=buildingState.uiSeason}
            log('DEBUG','NATIVE INPUT edge '..action..' '..recipe)
            if uiEvents.flushNow then uiEvents.flushNow(panel,buildingState) end
        end)
        if not ok then log('WARN','INPUT rejected: '..tostring(err)) end
    end
    function installInputHooks()
        local base='/Game/Blueprints/Characters/PC_Player.PC_Player_C:'
        for _,def in ipairs({{'Left',67,'down'},{'Left',68,'down'},{'Right',69,'up'},{'Right',70,'up'}}) do
            local direction,action=def[1],def[3]
            local path=base..'InpActEvt_UI_'..direction..'_K2Node_InputActionEvent_'..def[2]
            if not inputHooks[path] then
                local ok,err=pcall(RegisterHook,path,function(ctx) queueController(ctx:get(),direction,action) end)
                if ok then
                    inputHooks[path]=true; inputHooksMissing[path]=nil
                    log('DEBUG','HOOK '..path)
                elseif not inputHooksMissing[path] then
                    inputHooksMissing[path]=true
                    log('WARN','INPUT hook unavailable '..path..': '..tostring(err))
                end
            end
        end
    end
    -- UI event callbacks only repaint verified widgets; no stock reads, native
    -- production writes, or list sorting inside nested Blueprint calls.
    -- Only scan the local header tree when its identity changes (or a cached
    -- label is no longer valid). No extra loops or global UObject searches.
    function uiEvents.headerLabels(labels,market)
        if not valid(labels) then return end
        local key=market and 'tradeHeaderCache' or 'craftHeaderCache'
        local cache=uiEvents[key]
        if not cache or not sameWidget(cache.labels,labels) or (cache.priority and not valid(cache.priority)) or (cache.stock and not valid(cache.stock)) or (cache.sale and not valid(cache.sale)) then
            cache={labels=labels}
            local function walk(w,depth)
                if depth>12 or not valid(w) then return end
                if w:GetFullName():find('TextBlock ',1,true)==1 then
                    local v=w:GetText():ToString():lower():match('^%s*(.-)%s*$')
                    if v=='intensity' or v=='priority' or v=='intensität' or v=='priorität' then cache.priority=w end
                    if market then
                        if v=='#' or v=='stock' then cache.stock=w end
                        if v=='sale' or v=='sales' or v=='verkauf' or v=='reserve' or v:match('^sales?%s*%(') then cache.sale=w end
                    end
                    return
                end
                local ok,n=pcall(function() return w:GetChildrenCount() end)
                if ok and type(n)=='number' and n<=64 then for i=0,n-1 do walk(w:GetChildAt(i),depth+1) end end
            end
            pcall(function() if valid(labels.WidgetTree) then walk(labels.WidgetTree.RootWidget,0) end end)
            if market and not cache.sale and valid(labels.txt_PerDay) then cache.sale=labels.txt_PerDay end
            uiEvents[key]=cache
            log('DEBUG','UI HEADER '..(market and 'trade' or 'craft')..' priority='..tostring(valid(cache.priority))..(market and (' stock='..tostring(valid(cache.stock))) or ''))
        end
        if valid(cache.priority) then changeText(cache.priority,'Priority') end
        if market then
            if valid(cache.stock) then changeText(cache.stock,'Stock') end
            if valid(cache.sale) then changeText(cache.sale,'Reserve') end
            local day=labels.txt_PerDay
            if valid(day) and valid(cache.sale) and not sameWidget(day,cache.sale) then changeText(day,'') end
        end
    end
    function trade.paintLabels(panel)
        uiEvents.headerLabels(panel.UI_BuildingDetails_TradeLabels,true)
    end
    function uiEvents.stepLabel(panel,value,market)
        local key=market and 'tradeStepCache' or 'craftStepCache'
        local cache=uiEvents[key]
        if not cache or not sameWidget(cache.panel,panel) or not sameWidget(cache.value,value) or (cache.label and not valid(cache.label)) then
            cache={panel=panel,value=value}; uiEvents[key]=cache
            local function walk(w,depth,found)
                if depth>9 or not valid(w) then return end
                if w:GetFullName():find('TextBlock ',1,true)==1 then
                    local t=w:GetText():ToString():lower():match('^%s*(.-)%s*$'):gsub('%s*:%s*$','')
                    if t=='total work intensity' or t=='step size' or t=='gesamtarbeitsintensität' or t=='gesamte arbeitsintensität' or t=='gesamtarbeitsleistung' then found[#found+1]=w end
                    return
                end
                local ok,n=pcall(function() return w:GetChildrenCount() end)
                if ok and type(n)=='number' and n<=64 then for i=0,n-1 do walk(w:GetChildAt(i),depth+1,found) end end
            end
            local ok,err=pcall(function()
                local parent=value
                for i=1,5 do
                    parent=parent:GetParent(); if not valid(parent) then break end
                    local found={}; walk(parent,0,found)
                    if #found==1 then cache.label=found[1]; break elseif #found>1 then break end
                end
                if not cache.label and valid(panel.WidgetTree) then
                    local found={}; walk(panel.WidgetTree.RootWidget,0,found)
                    if #found==1 then cache.label=found[1] end
                end
            end)
            log('DEBUG','UI STEP LABEL '..(market and 'trade' or 'craft')..' found='..tostring(valid(cache.label))..(ok and '' or (' '..tostring(err))))
        end
        if valid(cache.label) then
            local ok,err=pcall(changeText,cache.label,'Step Size:')
            if not ok and not cache.warned then cache.warned=true; log('WARN','UI STEP LABEL fallback '..tostring(err)) end
        end
    end

    function uiEvents.paintHeader(panel,x,season)
        local suffix=season and (' - '..({'Spring','Summer','Autumn','Winter'})[season]) or ''
        local targetLabel=x.market and 'Reserve' or 'Target'
        local heading=panel.GoodProductionLabel
        if x.market and valid(panel.txt_SellingGoodsWithType) then
            local current=panel.txt_SellingGoodsWithType:GetText():ToString():lower()
            if current:find('goods trading',1,true) or current:find('sales priorities',1,true) or current:find('warenhandel',1,true) then heading=panel.txt_SellingGoodsWithType end
        end
        changeText(heading,(x.market and 'Sales Priorities' or 'Priorities')..suffix..(not season and x.chosen and (' - P'..x.chosen) or ''))
        if x.market then
            changeText(panel.txt_UsedPower_Trading,'Shift x10 | Ctrl x100')
            uiEvents.stepLabel(panel,panel.txt_UsedPower_Trading,true)
            hide(panel.TradingBar); hide(panel.TradingBarArrow)
            trade.paintLabels(panel)
        else
            changeText(panel.txt_UsedPower_Production,'Shift x10 | Ctrl x100')
            uiEvents.stepLabel(panel,panel.txt_UsedPower_Production,false)
            hide(panel.ProductionBar); hide(panel.ProductionBarArrow)
            local labels=panel.UI_BuildingDetails_CraftingLabels
            if valid(labels) and valid(labels.txt_OneDay) then changeText(labels.txt_OneDay,'Stock / Target') end
            uiEvents.headerLabels(labels,false)
        end
        local confirm=panel.BookManagementReference.InputButtonConfirm
        if valid(confirm) and valid(confirm.Txt_InputText) then
            local label=confirm.Txt_InputText:GetText():ToString()
            if label:lower()=='change intensity' then changeText(confirm.Txt_InputText,'Change '..targetLabel)
            elseif label:lower()=='confirm intensity' then changeText(confirm.Txt_InputText,'Confirm '..targetLabel) end
        end
        uiEvents.safeFooter(panel)
        clipboard.paint(panel,x)
    end
    function uiEvents.request()
        uiEvents.dirty=true; uiEvents.inspect=true
        if uiEvents.scheduled or not enabled then return end
        -- Defer structural work to a later game frame, not inside native list edits.
        if type(ExecuteInGameThreadAfterFrames)~='function' then return end
        uiEvents.scheduled=true
        local ok,err=pcall(ExecuteInGameThreadAfterFrames,1,function()
            uiEvents.scheduled=false
            if enabled and uiEvents.dirty and not busy and not uiEvents.rendering and not uiEvents.painting then
                refreshManagementUI()
            end
        end)
        if not ok then uiEvents.scheduled=false end
    end
    function uiEvents.context()
        if not uiActive or not valid(shownPanel) or not valid(shownPanel.BuildingReference) then return end
        if shownPanel.BuildingReference:GetAddress()~=shownBuilding then return end
        local x=buildingsByAddress[shownBuilding]
        if not x or x.failed or not x.ready or not onProductionPage(shownPanel) then return end
        if (x.building.SeasonalManagement==true)~=(shownSeason~=nil) then return end
        return x
    end
    function uiEvents.repaintRow(w,x)
        if not valid(w) then return false end
        local r=uiEvents.rows[w:GetAddress()]
        if not r or not sameWidget(w,r.w) or not sameWidget(w:GetParent(),trade.list(shownPanel)) then return false end
        if shownSeason and w.AssignmentSeason+1~=shownSeason then return false end
        if not trade.isRow(w,x.market) or row(trade.rowProgress(w,x.market),x.market)~=r.recipe then return false end
        local slot=trade.slots(x.building,x.market)[trade.rowIndex(w,x.market)+1]
        if not slot or row(slot,x.market)~=r.recipe then return false end
        local groups=shownSeason and x.seasonPriorities[shownSeason] or x.priorities
        for tier,g in ipairs(groups) do for _,e in ipairs(g) do
            if e.recipe==r.recipe then
                local n=(x.stockSnapshot or {})[r.recipe]
                uiEvents.paintRow(w,{recipe=r.recipe,tier=tier,target=e.target,stock=n and n.stock or '?',multi=n and n.multi},x,slot,shownSeason)
    return true
            end
        end end
        return false
    end
    function uiEvents.dispatch(kind,ctx)
        if not enabled or uiEvents.rendering or uiEvents.painting then return end
        local w=ctx:get(); if not valid(w) then return end
        if kind=='assignment' then
            uiEvents.verifyRequested=true; uiEvents.inspect=true; kind='structure'
        end
        if kind=='priority' then
            local f=uiEvents.priorityFooter
            if not f or not sameWidget(w,f.widget) then return end
            uiEvents.painting=true
            local ok,err=pcall(function()
                f.styled=false
                if uiEvents.context() then uiEvents.safeFooter(shownPanel) else uiEvents.hidePriority() end
            end)
            uiEvents.painting=false
            if not ok then uiEvents.hidePriority(); uiEvents.request() end
            return
        end
        if kind=='footer' then
            if not valid(shownPanel) or not sameWidget(w,shownPanel.BookManagementReference) then return end
            uiEvents.painting=true
            local ok,err=pcall(function()
                local x=uiEvents.context()
                if x then uiEvents.safeFooter(shownPanel); clipboard.paint(shownPanel,x) else uiEvents.restoreFooter(); clipboard.hide() end
            end)
            uiEvents.painting=false
            if not ok then uiEvents.restoreFooter(); if not uiEvents.footerWarned then uiEvents.footerWarned=true; log('WARN','UI FOOTER warning '..tostring(err)) end end
            return
        end
        -- Row hooks for unrelated widgets are ignored without walking the UI tree.
        if kind=='row' and not uiEvents.rows[w:GetAddress()] then return end
        if kind~='row' and not sameWidget(w,shownPanel) then
            if kind=='structure' then uiEvents.request() end
            return
        end
        uiEvents.painting=true
        local ok,err=pcall(function()
            local x=uiEvents.context()
            if not x then uiEvents.request(); return end
            if kind=='row' then
                if not uiEvents.repaintRow(w,x) then uiEvents.request() end
            else
                uiEvents.paintHeader(shownPanel,x,shownSeason)
                if kind=='rows' or kind=='structure' then
                    for _,r in pairs(uiEvents.rows) do if not uiEvents.repaintRow(r.w,x) then uiEvents.request() end end
                end
                if kind=='structure' then uiEvents.request() end
            end
        end)
        uiEvents.painting=false
        if not ok then if not uiEvents.warned then uiEvents.warned=true; log('WARN','UI EVENT warning '..tostring(err)) end; uiEvents.request() end
    end
    function uiEvents.hasMissingFor(x)
        for path in pairs(uiEvents.missing) do
            if (x and x.market) or not path:find('UI_BuildingDetails_TradeSlot',1,true) then return true end
        end
        return false
    end
    function uiEvents.install()
        local base='/Game/Blueprints/UI/Book/Management/DetailsWindows/'
        local defs={
            {'/Game/Blueprints/UI/Book/UI_Book_InputButton.UI_Book_InputButton_C:',{priority={'Update','ChangeInputSwitcher','Construct','SetKeyboardIcon'}}},
            {'/Game/Blueprints/UI/Book/Management/UI_Book_Management.UI_Book_Management_C:',{footer={'UpdateInputButtons','UpdateInputInManagementPage'}}},
            {base..'Slots/UI_BuildingDetails_CraftingSlot.UI_BuildingDetails_CraftingSlot_C:',{
                row={'UpdatePower','UpdateInitPower','IncreasePower','DecreasePower','ToggleIntensityArrows','CheckToHideArrows','MakeActive','MakeUnactive'}}},
            {base..'Slots/UI_BuildingDetails_TradeSlot.UI_BuildingDetails_TradeSlot_C:',{
                row={'UpdateTradeLimit','UpdateInitTradeLimit','IncreaseLimit','DecreaseLimit','ToggleIntensityArrows','CheckToHideArrows','MakeActive','MakeUnactive'}}},
            {base..'UI_ManagementDetails_Building.UI_ManagementDetails_Building_C:',{
                header={'Update Total Power'}, rows={'UpdateAllArrowsInCraftingSlots','UpdateAllArrowsInTradingSlots','InputLeft','InputRight'},
                structure={'Toggle Assignments Edit Mode','ChangeSelectedTradeSlot','UpdateTradingGoods','ChangeSelectedCraftingSlot','Production Page','AssignmentPage','SetWidgetSwitcher','OpenAssignmentCreationWindow','InputConfirm','InputCancel','Construct'},
                assignment={'Save Assignment','RemoveAssignment','Switch Seasonal Management','UpdateManagementDetails'}}}
        }
        for _,def in ipairs(defs) do for kind,names in pairs(def[2]) do for _,name in ipairs(names) do
            local path=def[1]..name
            if not uiEvents.hooks[path] then
                -- Blueprint /Game hooks use the first callback as post-hook.
                local ok,err=pcall(RegisterHook,path,function(ctx)
                    local good,why=pcall(uiEvents.dispatch,kind,ctx)
                    if not good then uiEvents.painting=false; if not uiEvents.warned then uiEvents.warned=true; log('WARN','UI EVENT warning '..tostring(why)) end; uiEvents.request() end
                end)
                if ok then uiEvents.hooks[path]=true; uiEvents.missing[path]=nil; log('DEBUG','UI EVENT HOOK '..path)
                elseif not uiEvents.missing[path] then uiEvents.missing[path]=true; log('DEBUG','UI EVENT HOOK unavailable '..path..': '..tostring(err)) end
            end
        end end end
    end
    refreshManagementUI=function()
        if not enabled then if uiActive then closeManagementUI() end; return end
        if uiEvents.rendering or uiEvents.painting then return end
        uiEvents.rendering=true; uiEvents.dirty=false
        local ok,err=pcall(function()
            local panel,buildingState=selectUI()
            if not buildingState then if uiActive then closeManagementUI() end; return end
            local vm=manager(); local b=resolve(vm,buildingState)
            local active=onProductionPage(panel)
            if not active then
                if uiActive then closeManagementUI() end
                return
            end
            installInputHooks() -- UI classes may not be loaded at world startup
            if not uiActive and uiEvents.hasMissingFor(buildingState) then
                uiEvents.install()
                if uiEvents.hasMissingFor(buildingState) and not uiEvents.missingNotice then
                    uiEvents.missingNotice=true
                    log('WARN','Some native UI hooks unavailable; using timed UI reconciliation. Set LOG_LEVEL to DEBUG for hook names.')
                end
            end
            local list=trade.list(panel)
            local current=children(list)
            if shownBuilding~=buildingState.address or shownSeason~=buildingState.uiSeason or not sameWidget(panel,shownPanel) or not sameOrder(current,shownRows or {}) then
                restoreNativeUI(); current=children(list)
            end
            local entries={}
            local snapshot=buildingState.stockSnapshot or {}
            for tier,group in ipairs(groupsFor(buildingState,buildingState.uiSeason)) do
                for _,e in ipairs(group) do
                    local n=snapshot[e.recipe]
                    entries[e.recipe]={recipe=e.recipe,tier=tier,stock=n and n.stock or '?',target=e.target,multi=n and n.multi}
                end
            end
            local rows={}
            for _,w in ipairs(current) do
                if trade.isRow(w,buildingState.market) then
                    local slot=trade.slots(b)[trade.rowIndex(w,buildingState.market)+1]
                    local recipe=row(slot,buildingState.market)
                    assert(recipe==row(trade.rowProgress(w,buildingState.market),buildingState.market),'UI recipe mismatch')
                    local e=entries[recipe]
                    if e then rows[#rows+1]={w=w,e=e,recipe=recipe,slotIndex=trade.rowIndex(w,buildingState.market)+1} end
                end
            end
            if #rows~=#current then
                if uiActive then closeManagementUI() end
                uiEvents.dirty=true; uiEvents.inspect=true
                return -- Native list still rebuilding; retry through the central queue.
            end
            -- Sort only when configuration or the native list changes, not on every refresh.
            local signature={}
            for _,g in ipairs(groupsFor(buildingState,buildingState.uiSeason)) do for _,e in ipairs(g) do signature[#signature+1]=e.recipe end; signature[#signature+1]='|' end
            local sortKey=tostring(buildingState.address)..':'..tostring(buildingState.uiSeason)..':'..table.concat(signature,',')..':'..tostring(sortMode)
            if lastSortKey~=sortKey and not nativeEditMode(panel) then
                restoreLayout()
                current=children(list)
                local byAddress={}; for _,r in ipairs(rows) do byAddress[r.w:GetAddress()]=r end
                rows={}; for _,w in ipairs(current) do if byAddress[w:GetAddress()] then rows[#rows+1]=byAddress[w:GetAddress()] end end
                if sortMode and not (buildingState.market and uiEvents.tradeSortUnavailable) then
                    local sorted,why=pcall(sortRows,panel,list,rows)
                    if not sorted then
                        restoreLayout(); if buildingState.market then uiEvents.tradeSortUnavailable=true else sortMode=false end
                        log('WARN','SORT unavailable: '..tostring(why))
                    end
                end
                lastSortKey=sortKey
            end
            uiEvents.paintHeader(panel,buildingState,buildingState.uiSeason)
            local cache={}
            for _,r in ipairs(rows) do
                local slot=trade.slots(b,buildingState.market)[r.slotIndex]
                if slot and row(slot,buildingState.market)==r.recipe then uiEvents.paintRow(r.w,r.e,buildingState,slot,buildingState.uiSeason) else uiEvents.paintRow(r.w,r.e) end
                cache[r.w:GetAddress()]={w=r.w,recipe=r.recipe}
            end
            uiEvents.rows=cache; buildingState.uiDirty=false
            if not uiActive or not sameWidget(panel,shownPanel) then log('DEBUG','UI automatically applied rows='..#rows) end
            shownPanel=panel; shownRows=children(list); shownBuilding=buildingState.address; shownSeason=buildingState.uiSeason; uiActive=true
            lastUIError=nil
        end)
        if not ok then
            closeManagementUI()
            if err~=lastUIError then log('WARN','UI unavailable: '..tostring(err)); lastUIError=err end
        end
            uiEvents.rendering=false
    end
    editSelected=function(action)
        if not enabled then return end
        local ok,err=pcall(function()
            local panel,buildingState=selectUI(); if not buildingState then return end
            local b=resolve(manager(),buildingState); verifyNoNativeWrite(b,buildingState)
            local originalBuilding=buildingState
            panel,buildingState=selectUI(); assert(buildingState==originalBuilding,'Management selection changed')
            assert(onProductionPage(panel) and panel.IsFocused==true,'Production page not focused')
            if action~='tier' or buildingState.market then assert(nativeEditMode(panel),'F: enter target edit mode first') end
            local recipe=selectedRecipe(panel,b)
            editRecipe(buildingState,recipe,action,action~='tier' and uiEvents.stepAmount(controller()) or 1); refreshManagementUI()
        end)
        if not ok then log('WARN','UI EDIT rejected: '..tostring(err)) end
    end
    function flushInput(panel,buildingState)
        if not next(pending) then return end
        local queued=pending; pending={}
        if not buildingState or not onProductionPage(panel) or not nativeEditMode(panel) or panel.IsFocused~=true then return end
        for _,e in ipairs(queued) do
            if e.address==buildingState.address and e.panel==panel:GetAddress() and e.season==buildingState.uiSeason and findEntry(buildingState,e.recipe) then
                editRecipe(buildingState,e.recipe,e.action,e.amount or 1)
            end
        end
    end
    function uiEvents.flushNow(panel,buildingState)
        if not buildingState or not next(pending) then return end
        local x=buildingState
        -- The outer controller Blueprint has returned. Verify no native power
        -- change before committing targets, exactly as the old monitor did.
        local ok,err=pcall(function()
            verifyNoNativeWrite(resolve(manager(),buildingState),buildingState)
            local edits=pending
            local selected; panel,selected=selectUI(true); flushInput(panel,selected)
            -- Repaint only the affected rows when the current UI cache is valid.
            -- A rebuilt panel is reconciled on the next game frame instead.
            if selected==x and uiEvents.context()==x and sameWidget(panel,shownPanel) and x.uiSeason==shownSeason then
                uiEvents.painting=true
                local good,why=pcall(function()
                    for _,edit in ipairs(edits) do
                        local matched=false
                        for _,r in pairs(uiEvents.rows) do
                            if r.recipe==edit.recipe then matched=uiEvents.repaintRow(r.w,x) or matched end
                        end
                        if not matched then uiEvents.request() end
                    end
                    uiEvents.paintHeader(panel,x,shownSeason)
                end)
                uiEvents.painting=false
                if not good then log('WARN','UI EVENT input repaint warning '..tostring(why)); uiEvents.request() end
            else uiEvents.request() end
        end)
        if not ok then
            x.failed=true; x.ready=false; trade.emergencyStop(x); log('ERROR','BUILDING paused '..x.id..': '..tostring(err)); closeManagementUI()
        end
    end

end
