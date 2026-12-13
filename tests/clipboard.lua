
Key=setmetatable({},{__index=function(t,k) return k end})
ModifierKey={CONTROL=1}; local keyBindings={}; local hookCallbacks={}
function RegisterKeyBind(k,a,b) keyBindings[k]=b or a end
function RegisterHook(path,f) hookCallbacks[path]=f; return 1,2 end
function ExecuteInGameThread(f) f() end
function LoopInGameThreadWithDelay(n,f) return {} end
function FName(n) return n end
function FText(n) return n end

local Runtime=require('ps_runtime')
local context=Runtime.new()
context.launch()
local _ENV=context

;(function()
local checks=0
local function check(a,b)
    checks=checks+1; assert(a==b,'check '..checks..': '..tostring(a)..' ~= '..tostring(b))
end
local function throws(f,contains)
    local ok,err=pcall(f); check(ok,false); if contains then check(tostring(err):find(contains,1,true)~=nil,true) end
end
local cls='BlueprintGeneratedClass /Game/Blueprints/Buildings/Buildings/BP_Building_Smithy.BP_Building_Smithy_C'
local mcls='BlueprintGeneratedClass /Game/Blueprints/Buildings/Buildings/BP_Building_MarketStall.BP_Building_MarketStall_C'
local function sl(recipe,active,power,acquired)
    return {recipe=recipe,active=active or copy(OFF),power=power or copy(ZERO),acquired=acquired==true}
end
local function xmake(id,class,market)
    return {class=class or cls,market=market==true,id=id,worldAddress=1,address=id,priorities=newGroups(),seasonPriorities={newGroups(),newGroups(),newGroups(),newGroups()},original={sl('StoneAxe')},originalSeasonal=false,expectedTotal=copy(ZERO),ready=true}
end
local source=xmake('A')
source.priorities[1]={{recipe='StoneAxe',target=15}}; source.priorities[3]={{recipe='IronBar',target=200}}
source.seasonPriorities[1][2]={{recipe='StoneAxe',target=22}}
source.seasonPriorities[2][4]={{recipe='StoneAxe',target=35},{recipe='IronBar',target=7}}
source.seasonPriorities[4][1]={{recipe='IronBar',target=99}}
local sourceSlots={sl('StoneAxe',{true,true,false,false},{100,30,0,0}),sl('IronBar',{false,true,false,true},{0,70,0,100}),sl('Unused')}
local c=clipboard.capture(source,sourceSlots,true)
check(c.source,'A'); check(c.seasonal,true); check(c.active.StoneAxe[3],false); check(c.priorities[1][1].target,15); check(c.seasonPriorities[2][4][2].target,7); check(c.original,nil); check(c.expected,nil); check(c.active.Unused,nil)
source.priorities[1][1].target=666; sourceSlots[1].active[1]=false; check(c.priorities[1][1].target,15); check(c.active.StoneAxe[1],true)
local dst=xmake('B'); local destSlots={sl('IronBar'),sl('StoneAxe'),sl('Old',{true,true,true,true},{50,50,50,50}),sl('None')}
local noLock=function() return false end
check(clipboard.compatible(c,dst),true); check(clipboard.compatible(c,xmake('M',mcls,true)),false)
local wrong=xmake('W'); wrong.worldAddress=2; check(clipboard.compatible(c,wrong),false)
local plan=clipboard.build(c,dst,destSlots,noLock,false)
check(plan.count,2); check(#plan.skipped,0); check(plan.desired[1].active[2],true); check(plan.desired[1].active[4],true); check(plan.desired[2].active[1],true); check(plan.desired[2].active[3],false); check(plan.desired[3].active[1],false); check(plan.desired[3].power[1],0); check(plan.desired[2].power[1],0)
check(plan.priorities[1][1].target,15); check(plan.seasonPriorities[1][2][1].target,22); check(plan.seasonPriorities[2][4][2].target,7); check(plan.seasonPriorities[4][1][1].target,99); check(#plan.seasonPriorities[3][1],0)
plan.priorities[1][1].target=1; check(c.priorities[1][1].target,15)
local partial=clipboard.build(c,dst,{sl('StoneAxe'),sl('Old')},noLock,false)
check(partial.count,1); check(partial.skipped[1],'IronBar'); check(#partial.priorities[3],0)
local locked=clipboard.build(c,dst,destSlots,function(r) return r=='IronBar' end,false)
check(locked.count,1); check(locked.skipped[1],'IronBar'); check(locked.desired[1].active[2],false)
throws(function() clipboard.build(c,dst,{sl('OnlyOther')},noLock,false) end,'No compatible')
throws(function() clipboard.build(c,wrong,destSlots,noLock,false) end,'compatible')
throws(function() clipboard.build(c,dst,{sl('StoneAxe'),sl('StoneAxe')},noLock,false) end,'Duplicate destination')
throws(function() clipboard.build(c,dst,{sl('StoneAxe'),sl('Old',{true,true,true,true},{50,50,50,50},true)},noLock,true) end,'Finish in-progress')
throws(function() clipboard.build(c,dst,{sl('StoneAxe',{true,true,false,false},{100,30,0,0},true)},noLock,false) end,'Finish in-progress')
local running=clipboard.build(c,dst,{sl('StoneAxe',{true,true,false,false},{100,30,0,0},true)},noLock,true)
check(running.desired[1].power[1],100)
throws(function() clipboard.capture(source,{sl('StoneAxe')},false) end,'No assignments')
local market=xmake('M',mcls,true); market.priorities[1]={{recipe='StoneAxe',target=0}}
for k=1,4 do market.seasonPriorities[k][2]={{recipe='StoneAxe',target=k-1}} end
local mc=clipboard.capture(market,{sl('StoneAxe',{true,true,true,true},{0,0,0,0})},false)
local md=xmake('N',mcls,true); local mp=clipboard.build(mc,md,{sl('StoneAxe'),sl('Log')},noLock,false)
check(mp.priorities[1][1].target,0); check(mp.seasonPriorities[4][2][1].target,3)
-- Verify the actual transaction routine with native RPCs mocked; keep the
-- production transition/reconcile algorithm itself unmodified.
local function native(slots,mode,market)
    local b={SeasonalManagement=mode,SeasonalProductionPower=sum(slots),market=market==true,native={}}
    for i,s in ipairs(slots) do
        b.native[i]=sl(s.recipe,copy(s.active),copy(s.power),s.acquired)
        local n=b.native[i]; n[POWER]=n.power; n[ACTIVE]=n.active; n[trade.POWER]=n.power; n[trade.ACTIVE]=n.active
    end
    return b
end
trade.isBuilding=function(b) return b.market end
trade.slots=function(b) return b.native end
readSlots=function(b)
    local result={}; for i,s in ipairs(b.native) do result[i]=sl(s.recipe,copy(s.active),copy(s.power),s.acquired) end; return result
end
local failRecipe; local rpcCalls=0; local pc={}
function pc:Server_UpdateProductionOnSeasonalManagementChanged(b,mode) rpcCalls=rpcCalls+1; b.SeasonalManagement=mode end
function pc:Server_IncreaseSeasonalProductionPowerInBuilding(b,d,k) rpcCalls=rpcCalls+1; b.SeasonalProductionPower[k+1]=b.SeasonalProductionPower[k+1]+d end
function pc:Server_DecreaseSeasonalProductionPowerInBuilding(b,d,k) rpcCalls=rpcCalls+1; b.SeasonalProductionPower[k+1]=b.SeasonalProductionPower[k+1]-d end
function pc:Server_UpdateProductionActiveSeasons(b,i,active)
    rpcCalls=rpcCalls+1; local s=b.native[i+1]; if failRecipe==s.recipe then failRecipe=nil; error('mock native failure') end
    s.active=copy(active); s[ACTIVE]=s.active; s[trade.ACTIVE]=s.active
end
pc.Server_UpdateTradeActiveSeasons=pc.Server_UpdateProductionActiveSeasons
controller=function() return pc end
apply=function(b,i,recipe,power)
    rpcCalls=rpcCalls+1; local s=b.native[i]; assert(s.recipe==recipe); s.power=copy(power); s[POWER]=s.power; s[trade.POWER]=s.power
end
local saves=0; local saved
persistence.flush=function() return true end
persistence.remember=function(x) saves=saves+1; saved=persistence._clean(x) end
local vm={Technology_CraftingRecipes_Locked={Contains=function() return false end}}
local b=native(destSlots,false,false); local oldBase=dst.original; local oldMode=dst.originalSeasonal
local result=clipboard.apply(c,dst,b,vm,readSlots(b))
check(result.count,2); check(b.SeasonalManagement,true); check(dst.original,oldBase); check(dst.originalSeasonal,oldMode); check(dst.seasonal,true); check(dst.dirty,true); check(dst.uiDirty,true); check(dst.priorities[1][1].target,15); check(dst.seasonPriorities[4][1][1].target,99); check(b.native[3].active[1],false); check(b.native[2].active[1],true); check(b.SeasonalProductionPower[1],0); check(saved.original,nil); check(saved.priorities[1][1].target,15); check(saves,1)
-- Verify independent copies on multiple targets and failure rollback.
local other=xmake('C'); local b2=native(destSlots,false,false); clipboard.apply(c,other,b2,vm,readSlots(b2)); dst.priorities[1][1].target=88; check(other.priorities[1][1].target,15); check(c.priorities[1][1].target,15)
local failing=xmake('Fail'); local bf=native(destSlots,false,false); local pre=readSlots(bf); local gp=failing.priorities; failRecipe='StoneAxe'
throws(function() clipboard.apply(c,failing,bf,vm,pre) end,'mock native failure')
check(bf.SeasonalManagement,false); check(failing.priorities,gp); check(failing.failed,nil); check(equal(bf.native[1].active,pre[1].active),true); check(equal(bf.native[3].power,pre[3].power),true); check(equal(bf.SeasonalProductionPower,sum(pre)),true)
local preCalls=rpcCalls; local b3=native({sl('OnlyOther')},false,false)
throws(function() clipboard.apply(c,xmake('No'),b3,vm,readSlots(b3)) end,'No compatible'); check(rpcCalls,preCalls)
local b4=native({sl('StoneAxe'),sl('Old',{true,true,true,true},{30,30,30,30},true)},true,false)
throws(function() clipboard.apply(c,xmake('Busy'),b4,vm,readSlots(b4)) end,'Finish in-progress'); check(rpcCalls,preCalls)
local bm=native({sl('StoneAxe'),sl('Log',{true,true,true,true},{100,100,100,100})},false,true)
clipboard.apply(mc,md,bm,vm,readSlots(bm)); check(md.urgentStop,true); check(md.priorities[1][1].target,0); check(bm.native[2].active[1],false); check(saved.priorities[1][1].target,0)
-- Basic click routing and identity validation (actual UMG requires the game).
local addr=100
local function wmake(cls,t)
    addr=addr+1; local w={name=cls,addr=addr,vis=0,t=t,enabled=true,kids={}}
    function w:IsValid() return true end; function w:GetAddress() return self.addr end; function w:GetFullName() return self.name..' Mock.'..self.addr end
    function w:GetVisibility() return self.vis end; function w:SetVisibility(v) self.vis=v end; function w:IsVisible() return self.vis==0 or self.vis==3 end
    function w:GetIsEnabled() return self.enabled end; function w:SetIsEnabled(v) self.enabled=v end
    function w:GetParent() return self.parent end; function w:GetClass() return self.name end
    function w:GetText() local v=self.t; return {ToString=function() return v end} end; function w:SetText(v) self.t=v end
    function w:GetChildrenCount() return #self.kids end; function w:GetChildAt(i) return self.kids[i+1] end
    function w:SetHorizontalAlignment(v) self.align=v end
    function w:SetSize(v) self.size=v end
    function w:SetPadding(v) self.Padding=v end
    function w:AddChildToHorizontalBox(child)
        child.parent=self; self.kids[#self.kids+1]=child; child.Slot=wmake('HorizontalBoxSlot'); child.Slot.Padding={Left=90,Right=90,Top=3,Bottom=3}; return child.Slot
    end
    return w
end
local function mkbutton()
    local w=wmake('UI_EditAssigments_Button_C'); w.txt_Name=wmake('TextBlock','Edit Assignments'); w.UI_InputButtonAcceptation=wmake('UserWidget'); w.Button_118=wmake('Button'); w.Button_118.OnClicked={}
    local size=wmake('SizeBox'); size.width=true; size.minwidth=true; size.maxwidth=true; size.minaspect=true; size.maxaspect=true; size.height=42
    function size:ClearWidthOverride() self.width=false end
    function size:ClearMinDesiredWidth() self.minwidth=false end
    function size:ClearMaxDesiredWidth() self.maxwidth=false end
    function size:ClearMinAspectRatio() self.minaspect=false end
    function size:ClearMaxAspectRatio() self.maxaspect=false end
    local h=wmake('HorizontalBox'); h:AddChildToHorizontalBox(size); size:AddChildToHorizontalBox(w.txt_Name)
    w.Button_118:AddChildToHorizontalBox(h); w:AddChildToHorizontalBox(w.Button_118)
    w.testSize=size
    function w.txt_Name:SetJustification(v) self.justification=v end
    function w.Button_118:SetClickMethod(v) self.clickMethod=v end
    function w:MakeActive() local cb=hookCallbacks['/Game/Blueprints/UI/Book/Management/UI_EditAssigments_Button.UI_EditAssigments_Button_C:MakeActive']; if cb then cb({get=function() return self end}) end end
    function w.Button_118.OnClicked:Clear() self.target=nil end; function w.Button_118.OnClicked:Add(obj,fn) self.target=obj; self.fn=fn end
    function w.Button_118:click() local d=self.OnClicked; if d.target and d.fn=='ForceLayoutPrepass' then hookCallbacks['/Script/UMG.Widget:ForceLayoutPrepass']({get=function() return d.target end}) end end
    return w
end
local parent=wmake('HorizontalBox'); local m=wmake('UserWidget'); m.ActionDescriptionButtonsRight_1=parent
local panel=wmake('UserWidget'); panel.BookManagementReference=m; panel.UI_EditAssigments_Button_Production=mkbutton(); panel.IsFocused=true; panel.BuildingReference=b
function b:IsValid() return true end; function b:GetAddress() return dst.address end
buildingsByAddress[dst.address]=dst; dst.building=b; dst.worldAddress=1; dst.failed=false; dst.ready=true
getPanel=function() return panel end; onProductionPage=function(p) return p==panel and panel.pageActive~=false end
nativeEditMode=function(p) return p.AssignmentsEditMode==true end
StaticFindObject=function() return {IsValid=function() return true end,Create=function() return mkbutton() end} end
enabled=true; persistence.active=true; persistence.invalid=false; uiEvents.rendering=true
clipboard.data=nil; clipboard.paint(panel,dst); check(#parent.kids,2); local cw,pw=parent.kids[1],parent.kids[2]; check(cw.txt_Name.t,'Copy Settings'); check(pw.txt_Name.t,'Paste Settings'); check(cw:GetIsEnabled(),true); check(pw:GetIsEnabled(),false); check(cw.Button_118.OnClicked.target,cw.Button_118); check(cw.Button_118.OnClicked.fn,'ForceLayoutPrepass'); check(cw.Button_118.clickMethod,0); check(cw.testSize.width,false); check(cw.testSize.minwidth,false); check(cw.testSize.maxwidth,false); check(cw.testSize.height,42); check(cw.Slot.size.SizeRule,0); check(cw.testSize.Slot.size.SizeRule,0); check(cw.txt_Name.justification,1); check(cw.UI_InputButtonAcceptation.vis,2)
clipboard.paint(panel,dst); check(#parent.kids,2); clipboard.data=c; clipboard.paint(panel,dst); check(pw:GetIsEnabled(),true)
uiEvents.rendering=false
local clickhook=hookCallbacks['/Script/UMG.Widget:ForceLayoutPrepass']; check(hookCallbacks['/Game/Blueprints/UI/Book/Management/UI_EditAssigments_Button.UI_EditAssigments_Button_C:MakeActive'],nil); cw:MakeActive(); pw:MakeActive(); check(clipboard.pending,nil); clickhook({get=function() return cw end}); check(clipboard.pending,nil)
clickhook({get=function() return panel.UI_EditAssigments_Button_Production end}); check(clipboard.pending,nil)
cw.Button_118:click(); check(clipboard.pending.action,'copy'); check(clipboard.pending.id,dst.id); clipboard.pending=nil
pw.Button_118:click(); check(clipboard.pending.action,'paste'); check(clipboard.pending.data,c); clipboard.pending=nil
panel.AssignmentsEditMode=true; clipboard.paint(panel,dst); check(cw.vis,2); check(pw.vis,2); cw.Button_118:click(); check(clipboard.pending,nil)
panel.AssignmentsEditMode=false; uiEvents.rendering=true; clipboard.paint(panel,dst); check(cw.vis,0)
-- Re-adopt existing controls on reload, no duplicated native delegates.
cw.txt_Name.t='Copy'; pw.txt_Name.t='Paste'; cw.Button_118.OnClicked:Add(cw,'MakeActive'); clipboard.buttons={}; clipboard.paint(panel,dst); check(#parent.kids,2); check(clipboard.buttons.copy.widget,cw); check(cw.Button_118.OnClicked.target,cw.Button_118); check(cw.txt_Name.t,'Copy Settings'); check(pw.txt_Name.t,'Paste Settings'); check(cw.Button_118.OnClicked.fn,'ForceLayoutPrepass')
uiEvents.rendering=false; panel.pageActive=false; clipboard.paint(panel,dst); check(cw.vis,2)
panel.pageActive=true; uiEvents.rendering=true; clipboard.paint(panel,dst); uiEvents.rendering=false
check(keyBindings.C,nil); check(keyBindings.V,nil); clipboard.data=nil; clipboard.paint(panel,dst); pw.Button_118:click(); check(clipboard.pending,nil); check(pw:GetIsEnabled(),false); cw.Button_118:click(); check(clipboard.pending.action,'copy'); clipboard.pending=nil; check(panel.UI_EditAssigments_Button_Production.Button_118.OnClicked.target,nil)
print('PASS clipboard '..checks..' assertions')
end)()
