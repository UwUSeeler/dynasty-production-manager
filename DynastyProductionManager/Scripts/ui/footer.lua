-- Native priority keycap and input hints; visual layout only.
return function(context)
    local _ENV=context
    -- One display-only native input button per management footer. The parent
    -- retains it while collapsed; no changes to native input action arrays.
    uiEvents.priorityMarker='DynastyProductionManager_PriorityFooter'
    function uiEvents.restoreFooterLabel()
        local f=uiEvents.footer; uiEvents.footer=nil
        if not f then return end
        pcall(function()
            if valid(f.widget) and f.widget:GetAddress()==f.address and f.widget:GetText():ToString()==f.written then
                f.widget:SetText(FText(f.original))
            end
        end)
    end
    function uiEvents.hidePriority()
        local f=uiEvents.priorityFooter
        if f then pcall(function()
            if valid(f.widget) and f.widget:GetVisibility()~=2 then f.widget:SetVisibility(2) end
        end) end
    end
    function uiEvents.restoreFooter()
        uiEvents.restoreFooterLabel(); uiEvents.hidePriority()
    end
    function uiEvents.footerText(w,value)
        if not valid(w) then return end
        local current=w:GetText():ToString()
        local f=uiEvents.footer
        if f and not sameWidget(f.widget,w) then uiEvents.restoreFooterLabel(); f=nil end
        if not f then
            f={widget=w,address=w:GetAddress(),original=current,written=value}; uiEvents.footer=f
        elseif current~=f.written then f.original=current end
        f.written=value
        if current~=value then w:SetText(FText(value)) end
    end
    function uiEvents.isPriorityWidget(w)
        if not valid(w) or w:GetFullName():find('UI_Book_InputButton_C ',1,true)~=1 then return false end
        local ok,marked=pcall(function() return w.InputRight:ToString()==uiEvents.priorityMarker and w.UseDoubleInputs==false end)
        return ok and marked
    end
    -- Visibility of a child alone is insufficient: the Blueprint may collapse a
    -- parent or select a different switcher branch when an action is unknown.
    function uiEvents.showKeyPath(leaf,root)
        local child=leaf
        for _=1,16 do
            if not valid(child) or sameWidget(child,root) then return end
            if child:GetVisibility()~=4 then child:SetVisibility(4) end
            if child:GetRenderOpacity()~=1 then child:SetRenderOpacity(1) end
            local parent=child:GetParent()
            if not valid(parent) or sameWidget(parent,root) then return end
            if parent:GetFullName():find('WidgetSwitcher ',1,true)==1 then
                if not sameWidget(parent:GetActiveWidget(),child) then parent:SetActiveWidget(child) end
            end
            child=parent
        end
        error('Unexpected keycap parent hierarchy')
    end
    -- Copy visual state only, never duplicate live UObject delegates, input
    -- bindings or parent references. Create() supplies a private native tree.
    function uiEvents.copyVisual(dst,src,prop,setter)
        if not valid(dst) or not valid(src) then return false end
        local ok=pcall(function()
            local v=src[prop]; assert(v~=nil,prop)
            dst[setter or ('Set'..prop)](dst,v)
        end)
        return ok
    end
    function uiEvents.copyHintSlot(dst,src)
        if not valid(dst) or not valid(src) then return end
        for _,prop in ipairs({'Padding','HorizontalAlignment','VerticalAlignment','Size'}) do
            uiEvents.copyVisual(dst,src,prop)
        end
    end
    function uiEvents.copyHintNode(dst,src)
        if not valid(dst) or not valid(src) then return end
        for _,prop in ipairs({'RenderTransform','RenderTransformPivot','Clipping'}) do uiEvents.copyVisual(dst,src,prop) end
        pcall(function() dst:SetRenderOpacity(src:GetRenderOpacity()) end)
        pcall(function() uiEvents.copyHintSlot(dst.Slot,src.Slot) end)
        local cls=src:GetFullName():match('^([^ ]+) ')
        if cls=='Border' then
            for _,prop in ipairs({'Padding','HorizontalAlignment','VerticalAlignment','DesiredSizeScale','ContentColorAndOpacity','BrushColor'}) do uiEvents.copyVisual(dst,src,prop) end
            uiEvents.copyVisual(dst,src,'Background','SetBrush')
        elseif cls=='Button' then
            uiEvents.copyVisual(dst,src,'WidgetStyle','SetStyle')
            uiEvents.copyVisual(dst,src,'ColorAndOpacity'); uiEvents.copyVisual(dst,src,'BackgroundColor')
        elseif cls=='ScaleBox' then
            for _,prop in ipairs({'Stretch','StretchDirection','UserSpecifiedScale','IgnoreInheritedScale'}) do uiEvents.copyVisual(dst,src,prop) end
        elseif cls=='SizeBox' then
            for _,prop in ipairs({'WidthOverride','HeightOverride','MinDesiredWidth','MinDesiredHeight','MaxDesiredWidth','MaxDesiredHeight','MinAspectRatio','MaxAspectRatio'}) do
                pcall(function()
                    if src['bOverride_'..prop]==true then dst['Set'..prop](dst,src[prop])
                    elseif src['bOverride_'..prop]==false then dst['Clear'..prop](dst) end
                end)
            end
        end
    end
    function uiEvents.copyHintPath(dst,src,root,template)
        for _=1,16 do
            if not valid(dst) or not valid(src) or sameWidget(dst,root) or sameWidget(src,template) then return end
            -- Only corresponding native widget classes; never walk into the footer.
            if dst:GetFullName():match('^([^ ]+) ')~=src:GetFullName():match('^([^ ]+) ') then return end
            uiEvents.copyHintNode(dst,src)
            dst=dst:GetParent(); src=src:GetParent()
        end
    end
    function uiEvents.keyGeometry(w)
        local ok,x,y=pcall(function()
            local lib=StaticFindObject('/Script/UMG.Default__SlateBlueprintLibrary')
            if valid(lib) then
                local size=lib:GetLocalSize(w:GetCachedGeometry())
                return size.X,size.Y
            end
        end)
        if ok and type(x)=='number' and type(y)=='number' and x>=16 and y>=16 then return x,y end
    end
    -- Set horizontal padding independently of vertical layout. Read only
    -- scalar members: reflected FMargin wrappers may not round-trip as structs.
    function uiEvents.hintPadding(slot,left,right)
        if not valid(slot) then return end
        pcall(function()
            local p=slot.Padding
            slot:SetPadding({Left=left or p.Left,Right=right or p.Right,Top=p.Top,Bottom=p.Bottom})
        end)
    end
    function uiEvents.hintAlign(slot,horizontal)
        if valid(slot) then pcall(function() slot:SetHorizontalAlignment(horizontal) end) end
    end
    function uiEvents.hintAuto(slot)
        if valid(slot) and slot:GetFullName():find('HorizontalBoxSlot ',1,true)==1 then
            pcall(function() slot:SetSize({SizeRule=0,Value=1.0}) end)
        end
    end
    -- Find the two branches of the internal horizontal row that contain the
    -- key and its caption. Do not touch the native footer or sibling controls.
    function uiEvents.hintGroup(w,height)
        local branch=w.SizeBox_Left
        for _=1,16 do
            if not valid(branch) or sameWidget(branch,w) then break end
            local parent=branch:GetParent()
            if not valid(parent) or sameWidget(parent,w) then break end
            if parent:GetFullName():find('HorizontalBox ',1,true)==1 then
                local label=w.Txt_InputText
                for _=1,16 do
                    if not valid(label) or sameWidget(label,w) then break end
                    local lp=label:GetParent()
                    if sameWidget(lp,parent) and not sameWidget(branch,label) then
                        uiEvents.hintAuto(branch.Slot); uiEvents.hintAuto(label.Slot)
                        uiEvents.hintAlign(branch.Slot,2) -- HAlign_Center
                        uiEvents.hintAlign(label.Slot,1) -- HAlign_Left
                        uiEvents.hintPadding(branch.Slot,0,height*0.28)
                        uiEvents.hintPadding(label.Slot,0,nil)
                        return true
                    end
                    label=lp
                end
            end
            branch=parent
        end
        return false
    end
    function uiEvents.squarePriorityKey(w,width,height,imageHeight)
        -- Explicit brush dimensions even after copying the original brush: the
        -- reflected brush can retain the glyph-width geometry (narrow P).
        w.LeftSizeboxWidth=width
        w.SizeBox_Left:SetWidthOverride(width)
        pcall(function() w.SizeBox_Left:SetMinDesiredWidth(width) end)
        pcall(function() w.SizeBox_Left:ClearMinAspectRatio(); w.SizeBox_Left:ClearMaxAspectRatio() end)
        w.Image_Left:SetBrushSize({X=imageHeight,Y=imageHeight})
        -- Fill the available horizontal space in the keyboard background, and
        -- center the glyph independently. Keep the existing vertical alignment.
        uiEvents.hintAlign(w.Image_Left.Slot,0)
        uiEvents.hintPadding(w.Image_Left.Slot,0,0)
        uiEvents.hintAlign(w.txt_InputLeft.Slot,2)
        uiEvents.hintPadding(w.txt_InputLeft.Slot,0,0)
        -- Remove horizontal squeeze in the key-only branch up to SizeBox_Left.
        local child=w.Image_Left:GetParent()
        for _=1,16 do
            if not valid(child) or sameWidget(child,w.SizeBox_Left) or sameWidget(child,w) then break end
            uiEvents.hintAlign(child.Slot,0)
            uiEvents.hintPadding(child.Slot,0,0)
            child=child:GetParent()
        end
        local grouped=uiEvents.hintGroup(w,height)
        -- Space the whole new group away from ESC / Return. Preserve vertical
        -- padding and leave the native entries untouched.
        uiEvents.hintAuto(w.Slot)
        uiEvents.hintAlign(w.Slot,1)
        uiEvents.hintPadding(w.Slot,height*0.9,nil)
        return grouped
    end
    -- Only the private caption is moved. Its layout footprint stays native;
    -- the extra blank space ends up after Priority (last footer entry).
    function uiEvents.positionPriorityCaption(f,confirm,height)
        local label=f.widget.Txt_InputText
        local bx,by=0,0
        pcall(function()
            local t=confirm.Txt_InputText.RenderTransform.Translation
            bx,by=tonumber(t.X) or 0,tonumber(t.Y) or 0
        end)
        if f.captionShift==nil or f.captionHeight~=height then
            -- Screenshot: about 70 px gap versus 12 px native at a 40 px cap.
            -- Express the initial correction in Slate units, not screen pixels.
            f.captionShift=-1.4*height; f.captionHeight=height
            f.captionMeasured=false
        end
        f.captionBaseX,f.captionBaseY=bx,by
        local ok=pcall(function() label:SetRenderTranslation({X=bx+f.captionShift,Y=by}) end)
        if not ok and not f.captionWarned then f.captionWarned=true; log('WARN','UI PRIORITY GAP translation unavailable') end
    end
    function uiEvents.measurePriorityCaption(f,confirm)
        local w=f.widget
        if not valid(w) or not valid(confirm) or w:GetVisibility()~=3 or not f.captionHeight then return end
        local ok,err=pcall(function()
            local lib=StaticFindObject('/Script/UMG.Default__SlateBlueprintLibrary')
            assert(valid(lib),'Slate geometry unavailable')
            local function bounds(widget)
                local g=widget:GetCachedGeometry(); local sz=lib:GetLocalSize(g)
                assert(sz.X>0 and sz.Y>0,'layout not ready')
                local a=lib:LocalToAbsolute(g,{X=0,Y=0}); local b=lib:LocalToAbsolute(g,{X=sz.X,Y=sz.Y})
                return a.X,a.Y,b.X,b.Y
            end
            local _,fy,fr,fb=bounds(confirm.Image_Left)
            local fl=bounds(confirm.Txt_InputText)
            local _,py,pr,pb=bounds(w.Image_Left)
            local pl,ly=bounds(w.Txt_InputText)
            local nativeH=fb-fy; local capH=pb-py
            assert(nativeH>8 and capH>8 and math.abs(ly-py)<capH*2,'stale geometry')
            local nativeGap=fl-fr; local gap=pl-pr
            assert(nativeGap>=0 and nativeGap<=nativeH and math.abs(gap)<capH*4,'unexpected gap')
            local desired=nativeGap*capH/nativeH
            local parent=w.Txt_InputText:GetParent(); assert(valid(parent),'caption parent unavailable')
            local g=parent:GetCachedGeometry()
            local a=lib:AbsoluteToLocal(g,{X=pl,Y=ly}); local b=lib:AbsoluteToLocal(g,{X=pl+desired-gap,Y=ly})
            local correction=b.X-a.X
            assert(type(correction)=='number' and math.abs(correction)<=f.captionHeight*2.5,'gap correction out of range')
            local shift=math.max(-f.captionHeight*2.5,math.min(0,f.captionShift+correction))
            w.Txt_InputText:SetRenderTranslation({X=f.captionBaseX+shift,Y=f.captionBaseY})
            f.captionShift=shift; f.captionMeasured=true
            log('DEBUG',string.format('UI PRIORITY GAP native=%.1f actual=%.1f desired=%.1f shift=%.1f',nativeGap,gap,desired,shift))
        end)
        if not ok and not f.gapWarned then f.gapWarned=true; log('WARN','UI PRIORITY GAP using relative fallback: '..tostring(err)) end
    end
    function uiEvents.schedulePriorityCaption(f,confirm)
        if f.captionScheduled or f.captionMeasured or type(ExecuteInGameThreadAfterFrames)~='function' then return end
        f.captionScheduled=true
        -- Measure once after Slate has had time to lay out the native keycap.
        local ok=pcall(ExecuteInGameThreadAfterFrames,2,function()
            f.captionScheduled=false
            if enabled and uiEvents.priorityFooter==f and uiEvents.context() and valid(shownPanel) and nativeEditMode(shownPanel) then
                uiEvents.measurePriorityCaption(f,confirm)
                -- Do not repeatedly schedule a geometry probe on every UI event.
                f.captionMeasured=true
            end
        end)
        if not ok then f.captionScheduled=false; f.captionMeasured=true end
    end
    function uiEvents.stylePriorityKey(f,confirm)
        local w=f.widget
        assert(valid(w.SizeBox_Left) and valid(confirm.SizeBox_Left),'Missing keycap size boxes')
        w.UseDoubleInputs=false; w.IsInteractive=false; w.ShowHoldRing=false
        if not f.nativeInitialized then
            w.InputLeft=confirm.InputLeft; w.InputRight=FName(uiEvents.priorityMarker); w.InputText=FText('Priority')
            w.UseWhiteBackground=confirm.UseWhiteBackground; w.UseStrongerColorForShadow=confirm.UseStrongerColorForShadow
            w.LeftSizeboxWidth=confirm.LeftSizeboxWidth
            pcall(function() w.InputButtonType=confirm.InputButtonType end)
            f.nativeInitialized=true; w:Update()
        end
        w:ChangeInputSwitcher(false)
        -- Mirror native visual state from the real F widget, including all
        -- parent slots (Overlay, SizeBox, Border, Button and HorizontalBox).
        uiEvents.copyHintNode(w,confirm)
        for _,field in ipairs({'SizeBox_Left','Image_Left','txt_InputLeft','Txt_InputText','Border_Left','Btn_Left','WidgetSwitcher_0'}) do
            uiEvents.copyHintPath(w[field],confirm[field],w,confirm)
        end
        -- Actual arranged size beats DesiredSize, which may be zero or the
        -- tiny glyph-only size before Slate completes its layout pass.
        local width,height=uiEvents.keyGeometry(confirm.SizeBox_Left)
        local imageW,imageH=uiEvents.keyGeometry(confirm.Image_Left)
        local sizeSource='geometry'
        if not width then
            sizeSource='native override'
            pcall(function()
                if confirm.SizeBox_Left.bOverride_WidthOverride then width=confirm.SizeBox_Left.WidthOverride end
                if confirm.SizeBox_Left.bOverride_HeightOverride then height=confirm.SizeBox_Left.HeightOverride end
            end)
            if type(width)~='number' or width<16 then width=imageW or confirm.LeftSizeboxWidth end
            if type(width)~='number' or width<16 then width=32; sizeSource='fallback' end
            if type(height)~='number' or height<16 then height=imageH or width end
        end
        -- F and X are single-letter square caps. The previous width could
        -- describe a glyph or the full key slot, not the visible background.
        -- Preserve the working height and derive the horizontal size from it.
        local measuredWidth=width
        width=height
        w.SizeBox_Left:SetWidthOverride(width); w.SizeBox_Left:SetHeightOverride(height)
        pcall(function() w.SizeBox_Left:ClearMaxDesiredWidth(); w.SizeBox_Left:ClearMaxDesiredHeight() end)
        local brushCopied=uiEvents.copyVisual(w.Image_Left,confirm.Image_Left,'Brush')
        if not brushCopied then
            local tex=StaticFindObject('/Game/GFX/Textures/UI/PC/Buttons_Base_White.Buttons_Base_White')
            assert(valid(tex),'Native keyboard cap texture unavailable')
            w.Image_Left:SetBrushFromTexture(tex,true)
            pcall(function() w.Image_Left:SetBrushSize({X=imageW or width,Y=imageH or height}) end)
        end
        uiEvents.copyVisual(w.Image_Left,confirm.Image_Left,'ColorAndOpacity')
        for _,field in ipairs({'txt_InputLeft','Txt_InputText'}) do
            for _,prop in ipairs({'Font','ColorAndOpacity','ShadowOffset','ShadowColorAndOpacity','Justification','MinDesiredWidth'}) do
                uiEvents.copyVisual(w[field],confirm[field],prop)
            end
        end
        uiEvents.showKeyPath(w.Image_Left,w); uiEvents.showKeyPath(w.txt_InputLeft,w); uiEvents.showKeyPath(w.SizeBox_Left,w)
        if valid(w.SizeBox_Right) then w.SizeBox_Right:SetVisibility(2) end
        if valid(w.Img_PlusIcon) then w.Img_PlusIcon:SetVisibility(2) end
        if valid(w.HoldRing) then w.HoldRing:SetVisibility(2) end
        -- Make this display-only hint non-hit-testable including all children.
        local grouped=uiEvents.squarePriorityKey(w,width,height,imageH or height)
        uiEvents.positionPriorityCaption(f,confirm,height)
        local signature=tostring(width)..'x'..tostring(height)..' nativeWidth='..tostring(measuredWidth)..' source='..sizeSource..' brush='..tostring(brushCopied)..' grouped='..tostring(grouped)
        if f.layoutSignature~=signature then
            f.layoutSignature=signature
            log('DEBUG','UI PRIORITY KEY layout '..signature)
        end
        f.styled=true
        f.geometryReady=sizeSource=='geometry'
    end
    function uiEvents.priorityWidget(m,source,allowCreate)
        local parent=m.ActionDescriptionButtonsRight_1
        local confirm=m.InputButtonConfirm
        assert(valid(parent) and valid(confirm),'Missing native footer container/template')
        assert(sameWidget(source:GetParent(),parent) and sameWidget(confirm:GetParent(),parent),'Unexpected footer layout')
        local f=uiEvents.priorityFooter
        if f and (not sameWidget(f.parent,parent) or not valid(f.widget) or not sameWidget(f.widget:GetParent(),parent)) then
            uiEvents.hidePriority(); uiEvents.priorityFooter=nil; f=nil
        end
        if not f then
            -- Re-adopt our collapsed widget after Ctrl+R rather than adding duplicates.
            local existing
            for _,w in ipairs(children(parent)) do
                if uiEvents.isPriorityWidget(w) then
                    if not existing then existing=w else w:SetVisibility(2) end
                end
            end
            if existing then f={widget=existing,parent=parent}; uiEvents.priorityFooter=f
            elseif not allowCreate then uiEvents.request(); return false
            else
                local lib=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
                assert(valid(lib),'Missing WidgetBlueprintLibrary')
                local pc=controller()
                local w=lib:Create(pc,confirm:GetClass(),pc)
                assert(valid(w),'Create Widget failed')
                f={widget=w,parent=parent}; uiEvents.priorityFooter=f
                w:SetVisibility(2)
                w.UseDoubleInputs=false; w.IsInteractive=false; w.ShowHoldRing=false
                w.InputLeft=confirm.InputLeft; w.InputRight=FName(uiEvents.priorityMarker); w.InputText=FText('Priority')
                w.UseWhiteBackground=confirm.UseWhiteBackground
                w.UseStrongerColorForShadow=confirm.UseStrongerColorForShadow
                w.LeftSizeboxWidth=confirm.LeftSizeboxWidth
                local slot=parent:AddChildToHorizontalBox(w)
                assert(valid(slot),'AddChildToHorizontalBox failed')
                -- Construct may initialize properties when Slate attaches the child.
                w.UseDoubleInputs=false; w.IsInteractive=false; w.ShowHoldRing=false
                w.InputLeft=confirm.InputLeft; w.InputRight=FName(uiEvents.priorityMarker); w.InputText=FText('Priority')
                -- Append instead of reparenting native ESC or the native navigation widgets.
                pcall(function()
                    local style=confirm.Slot
                    if valid(style) then
                        slot:SetPadding(style.Padding); slot:SetHorizontalAlignment(style.HorizontalAlignment)
                        slot:SetVerticalAlignment(style.VerticalAlignment)
                        uiEvents.copyVisual(slot,style,'Size')
                    end
                end)
    end
        end
        local w=f.widget
        assert(valid(w.Txt_InputText) and valid(w.txt_InputLeft) and valid(w.Image_Left) and valid(w.WidgetSwitcher_0),'Native hint children not ready')
        local restyled=not f.styled or (not f.geometryReady and uiEvents.keyGeometry(confirm.SizeBox_Left)~=nil)
        if restyled then uiEvents.stylePriorityKey(f,confirm) end
        -- Native callbacks can reset the glyph and label independently.
        if w.txt_InputLeft:GetText():ToString()~='P' then w.txt_InputLeft:SetText(FText('P')) end
        if w.Txt_InputText:GetText():ToString()~='Priority' then w.Txt_InputText:SetText(FText('Priority')) end
        local wasHidden=w:GetVisibility()~=3
        if wasHidden then w:SetVisibility(3); f.captionMeasured=false end
        if restyled or wasHidden then uiEvents.schedulePriorityCaption(f,confirm) end
        if restyled or wasHidden then pcall(function() w:InvalidateLayoutAndVolatility() end) end
        return true
    end
    function uiEvents.paintFooter(panel)
        if not enabled or not valid(panel) or not nativeEditMode(panel) or panel.IsFocused~=true or not onProductionPage(panel) then
            uiEvents.restoreFooter(); return
        end
        local m=panel.BookManagementReference
        if not valid(m) then uiEvents.restoreFooter(); return end
        local targetLabel=trade.panelMarket(panel) and "Reserve" or "Target"
        local f=uiEvents.footer
        local function inspect(w)
            if not valid(w) or not w:IsVisible() then return nil end
            local t=w.Txt_InputText
            if not valid(t) then return nil end
            local label=t:GetText():ToString(); local native=label:lower()
            if f and sameWidget(t,f.widget) and label==f.written then native=f.original:lower() end
            if native=='intensity' or native=='intensität' then return t,w end
        end
        local target,source
        for _,field in ipairs({'InputChangeCategory','InputSpecialAction','InputButtonAdditionalInteraction','InputSpecialAction_Hold'}) do
            target,source=inspect(m[field]); if target then break end
        end
        if not target and valid(m.ActionDescriptionButtonsRight_1) then
            for _,w in ipairs(children(m.ActionDescriptionButtonsRight_1)) do
                if valid(w) and w:GetFullName():find('UI_Book_InputButton_C ',1,true)==1 then
                    target,source=inspect(w); if target then break end
                end
            end
        end
        if target then
            local separate=false
            -- Structural insertion only during the full/deferred refresh, never
            -- inside a native footer callback; existing widgets can repaint immediately.
            if uiEvents.priorityFailedFor~=m:GetAddress() then
                local ok,result=pcall(uiEvents.priorityWidget,m,source,uiEvents.rendering)
                if ok then separate=result==true
                else
                    uiEvents.hidePriority(); uiEvents.priorityFailedFor=m:GetAddress()
                    log('WARN','UI PRIORITY FOOTER fallback '..tostring(result))
                end
            end
            uiEvents.footerText(target,separate and (targetLabel..' -/+') or (targetLabel..' -/+ | P: Priority'))
            return
        end
        uiEvents.hidePriority()
        local confirm=m.InputButtonConfirm
        if valid(confirm) and confirm:IsVisible() and valid(confirm.Txt_InputText) then
            local t=confirm.Txt_InputText; local label=t:GetText():ToString()
            if label=='Confirm Target' or label=='Confirm Reserve' or label:lower()=='confirm intensity' or (f and sameWidget(t,f.widget) and label==f.written) then
                uiEvents.footerText(t,'Confirm '..targetLabel..' | P: Priority'); return
            end
        end
        uiEvents.restoreFooter()
    end
    function uiEvents.safeFooter(panel)
        local ok,err=pcall(uiEvents.paintFooter,panel)
        if not ok then
            uiEvents.restoreFooter()
            if not uiEvents.footerWarned then uiEvents.footerWarned=true; log('WARN','UI FOOTER warning '..tostring(err)) end
        end
    end

end
