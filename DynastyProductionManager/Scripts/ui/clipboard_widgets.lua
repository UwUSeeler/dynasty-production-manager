-- Native compact copy/paste buttons and click-only routing.
return function(context)
    local _ENV=context
    function clipboard.hide()
        for _,v in pairs(clipboard.buttons) do
            pcall(function() if valid(v.widget) and v.widget:GetVisibility()~=2 then v.widget:SetVisibility(2) end end)
        end
    end
    uiEvents.hideClipboard=clipboard.hide
    -- Bind only the private button's OnClicked to a harmless, parameterless
    -- reflected UWidget method. MakeActive is also called by native hover logic
    -- and is therefore NOT a click signal. The normal Slate hover visuals stay.
    -- ForceLayoutPrepass is an explicit UWidget operation, not Slate's automatic
    -- layout pass; never call it ourselves on these buttons.
    function clipboard.install()
        if clipboard.hooked then return true end
        local path='/Script/UMG.Widget:ForceLayoutPrepass'
        local ok,err=pcall(RegisterHook,path,function(ctx)
            local good,why=pcall(function()
                if not enabled or busy or uiEvents.rendering or uiEvents.painting then return end
                local button=ctx:get()
                for action,v in pairs(clipboard.buttons) do
                    local w=v.widget
                    if sameWidget(button,v.clickTarget) and valid(w) and w:IsVisible() and w:GetIsEnabled() and button:GetIsEnabled() then
                        clipboard.queue(action); return
                    end
                end
            end)
            if not good then log('WARN','COPY PASTE click warning '..tostring(why)) end
        end)
        if ok then clipboard.hooked=true else log('WARN','COPY PASTE button hook unavailable '..tostring(err)) end
        return clipboard.hooked
    end
    function clipboard.label(action)
        return action=='copy' and 'Copy Settings' or 'Paste Settings'
    end
    -- The edit-assignment template contains a wide SizeBox for the native page
    -- header. Remove its horizontal constraints only in our own instances.
    -- Auto-size the inner text branch AND the outer footer slot to the caption.
    -- Preserve vertical sizing, native font, style and mouse hit geometry.
    function clipboard.compact(w)
        local node=w.txt_Name
        local sizeBoxes=0
        for _=1,12 do
            if not valid(node) or sameWidget(node,w) then break end
            local class=node:GetFullName():match('^([^ ]+) ')
            if class=='SizeBox' then
                node:ClearWidthOverride(); node:ClearMinDesiredWidth(); node:ClearMaxDesiredWidth()
                node:ClearMinAspectRatio(); node:ClearMaxAspectRatio()
                sizeBoxes=sizeBoxes+1
            end
            uiEvents.hintAuto(node.Slot)
            uiEvents.hintPadding(node.Slot,0,0)
            uiEvents.hintAlign(node.Slot,2)
            node=node:GetParent()
        end
        -- Keep native height and put a small margin around the actual caption.
        local content=w.Button_118:GetChildAt(0)
        if valid(content) then uiEvents.hintPadding(content.Slot,12,12) end
        uiEvents.hintAuto(w.Slot); uiEvents.hintPadding(w.Slot,8,8); uiEvents.hintAlign(w.Slot,0)
        pcall(function() w.txt_Name:SetJustification(1) end)
        log('DEBUG','COPY PASTE compact layout sizeboxes='..tostring(sizeBoxes))
    end
    function clipboard.button(parent,source,action)
        local label=clipboard.label(action)
        local r=clipboard.buttons[action]
        if r and (not valid(r.widget) or not sameWidget(r.widget:GetParent(),parent)) then
            if valid(r.widget) then r.widget:SetVisibility(2) end
            clipboard.buttons[action]=nil; r=nil
        end
        if not r then
            local w
            -- This class is not used by the native footer. Re-adopt our existing
            -- instance after a hot reload; no duplicate interactive controls.
            for _,child in ipairs(children(parent)) do
                if valid(child) and child:GetFullName():find('UI_EditAssigments_Button_C ',1,true)==1 and valid(child.txt_Name) and (child.txt_Name:GetText():ToString()==label or child.txt_Name:GetText():ToString()==(action=='copy' and 'Copy' or 'Paste')) then
                    if not w then w=child else
                        child:SetVisibility(2)
                        if valid(child.Button_118) then child.Button_118.OnClicked:Clear() end
                    end
                end
            end
            if not w then
                local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
                assert(valid(lib),'Widget factory unavailable')
                local pc=controller(); w=lib:Create(pc,source:GetClass(),pc)
                assert(valid(w),'Copy/Paste widget creation failed')
                w:SetVisibility(2)
                assert(valid(parent:AddChildToHorizontalBox(w)),'Copy/Paste footer attach failed')
            end
            assert(valid(w.Button_118) and valid(w.txt_Name),'Copy/Paste button children unavailable')
            w:SetVisibility(2)
            w:MakeActive() -- initialize the native button's enabled visual state
            w.txt_Name:SetText(FText(label))
            pcall(function() w:SetToolTipText(FText(action=='copy' and 'Copy all assignments, targets and priorities (all seasons)' or 'Replace this building’s assignments with the copied configuration')) end)
            -- Only this new instance's delegate is modified, never the actual
            -- Edit Assignments widget. Rebind old instances on reload as well.
            local button=w.Button_118
            local click=button.OnClicked
            click:Clear(); click:Add(button,FName('ForceLayoutPrepass'))
            -- DownAndUp: the action requires an actual click, not mouse enter.
            button:SetClickMethod(0)
            if valid(w.UI_InputButtonAcceptation) then w.UI_InputButtonAcceptation:SetVisibility(2) end
            pcall(function() w.Button_118.IsFocusable=false end)
            pcall(function() uiEvents.copyVisual(w.txt_Name,source.txt_Name,'Font') end)
            clipboard.compact(w)
            r={widget=w,parent=parent,clickTarget=button}; clipboard.buttons[action]=r
            log('DEBUG','COPY PASTE button created '..label)
        end
        return r.widget
    end
    function clipboard.paint(panel,x)
        if not x or not enabled or not valid(panel) or nativeEditMode(panel) or not onProductionPage(panel) then clipboard.hide(); return end
        local m=panel.BookManagementReference
        local parent=valid(m) and m.ActionDescriptionButtonsRight_1 or nil
        local source=x.market and panel.UI_EditAssigments_Button_Trading or panel.UI_EditAssigments_Button_Production
        if not valid(parent) or not valid(source) then clipboard.hide(); return end
        if clipboard.failedFor==parent:GetAddress() then return end
        -- Widget insertion only during a full render, not inside native callbacks.
        if not uiEvents.rendering then
            for _,action in ipairs({'copy','paste'}) do
                local r=clipboard.buttons[action]
                if not r or not valid(r.widget) or not sameWidget(r.widget:GetParent(),parent) then uiEvents.dirty=true; return end
            end
        end
        local ok,err=pcall(function()
            assert(clipboard.install(),'Click callback unavailable')
            for _,action in ipairs({'copy','paste'}) do
                local w=clipboard.button(parent,source,action)
                local label=clipboard.label(action)
                if w.txt_Name:GetText():ToString()~=label then w.txt_Name:SetText(FText(label)) end
                if valid(w.UI_InputButtonAcceptation) then w.UI_InputButtonAcceptation:SetVisibility(2) end
                local usable=(action=='copy' and clipboard.hasAssignments(x)) or (action=='paste' and clipboard.canPaste(clipboard.data,x))
                if w:GetIsEnabled()~=usable then w:SetIsEnabled(usable) end
                if w:GetVisibility()~=0 then w:SetVisibility(0) end
            end
        end)
        if not ok then clipboard.hide(); clipboard.failedFor=parent:GetAddress(); log('WARN','COPY PASTE button unavailable '..tostring(err)..'; no keyboard fallback') end
    end


end
