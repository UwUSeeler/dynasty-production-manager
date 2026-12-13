
Key=setmetatable({},{__index=function(t,k) return k end})
function RegisterKeyBind(k,f) end
function LoopInGameThreadWithDelay(n,f) return {} end
function FName(n) return n end
function FText(n) return n end

local Runtime=require('ps_runtime')
local context=Runtime.new()
context.launch()
local _ENV=context

local checks=0
local function check(a,b)
    checks=checks+1; assert(a==b,'check '..checks..': '..tostring(a)..' ~= '..tostring(b))
end
-- Native input edge + modifier mapping, including both left/right keys.
local pc={keys={}}; function pc:IsInputKeyDown(k) return self.keys[k.KeyName]==true end
check(uiEvents.stepAmount(pc),1)
pc.keys.LeftShift=true; check(uiEvents.stepAmount(pc),10)
pc.keys.RightControl=true; check(uiEvents.stepAmount(pc),100)
pc.keys={RightShift=true}; check(uiEvents.stepAmount(pc),10)
pc.keys={LeftControl=true}; check(uiEvents.stepAmount(pc),100)
check(uiEvents.stepAmount({IsInputKeyDown=function() error('binding unavailable') end}),1)
check(inputEdge('Left',true),true); check(inputEdge('Left',true),false); check(inputEdge('Left',false),false); check(inputEdge('Left',true),true)
local nextAddr=0
local function widget(cls,text,children)
    nextAddr=nextAddr+1; local w={cls=cls,t=text,kids=children or {},addr=nextAddr}
    function w:IsValid() return true end
    function w:GetAddress() return self.addr end
    function w:GetFullName() return self.cls..' Mock.'..self.addr end
    function w:GetText() local v=self.t; return {ToString=function() return v end} end
    function w:SetText(t) self.t=t end
    function w:GetChildrenCount() return #self.kids end
    function w:GetChildAt(i) return self.kids[i+1] end
    return w
end
local hash=widget('TextBlock','#'); local sale=widget('TextBlock','Sale (1d)'); local coin=widget('TextBlock','(1d)'); local day=widget('TextBlock','(1d)'); local root=widget('HorizontalBox','',{sale,hash,coin,day}); local labels=widget('UserWidget',''); labels.WidgetTree=widget('WidgetTree',''); labels.WidgetTree.RootWidget=root; labels.txt_PerDay=day
trade.paintLabels({UI_BuildingDetails_TradeLabels=labels}); check(hash.t,'Stock'); check(sale.t,'Reserve'); check(coin.t,'(1d)'); check(day.t,'')

local pri=widget('TextBlock','Intensity'); local craft=widget('UserWidget',''); craft.WidgetTree=widget('WidgetTree',''); craft.WidgetTree.RootWidget=widget('HorizontalBox','',{pri}); uiEvents.headerLabels(craft,false); check(pri.t,'Priority')
local p2=widget('TextBlock','Intensity'); local m=widget('UserWidget',''); m.WidgetTree=widget('WidgetTree',''); m.WidgetTree.RootWidget=widget('HorizontalBox','',{p2,widget('TextBlock','#'),widget('TextBlock','Sale (1d)')}); uiEvents.headerLabels(m,true); check(p2.t,'Priority'); check(m.WidgetTree.RootWidget.kids[2].t,'Stock'); p2.t='Intensity'; uiEvents.headerLabels(m,true); check(p2.t,'Priority')

local function state(overrides,native)
    local e={stock=10,target=10,power=0,tier=4,currentSeason=true,market=false}
    for k,v in pairs(overrides) do e[k]=v end
    return uiEvents.statusText(native or 'Paused',e)
end
check(state({}),'Target reached')
check(state({stock=11}),'Target reached')
check(state({market=true}),'Reserve reached')
check(state({market=true,stock=9}),'Reserve reached')
check(state({market=true,stock=1,target=0,power=100},'Working'),'Selling')
check(state({market=true,stock=0,target=0}),'Reserve reached')
check(state({market=true,stock=0,target=0,noResources=true}),'Reserve reached')
check(state({noTool=true}),'Target reached')
check(state({noWorkers=true,power=100,stock=5},'Working'),'Producing')
check(state({stock=5,power=100},'Working'),'Producing')
check(state({stock=5,power=100}),'Paused')
check(state({stock=5,chosen=1}),'Waiting for P1')
check(state({market=true,stock=20,chosen=2}),'Waiting for P2')
check(state({stock=5,chosen=4}),'Paused')
check(state({stock=5,chosen=1,blockReason='Missing tools'}),'Missing tools')
check(state({stock=5,noTool=true}),'Missing tools')
check(state({stock=5,noResources=true}),'Missing resources')
check(state({stock=5,noAnimals=true}),'No animals')
check(state({stock=5,noWorkers=true}),'No workers')
check(state({stock=5,noTool=true},'Missing resources'),'Missing resources')
check(state({stock=5},'Unknown native error'),'Unknown native error')
check(state({stock='?'}),'Paused')
check(state({currentSeason=false}),'Paused')
check(state({stock=10,power=100},'Working'),'Producing')
check(state({market=true,stock=9,power=100},'Working'),'Selling')
local function parented(w)
    function w:GetParent() return self.parent end
    for _,c in ipairs(w.kids) do c.parent=w; parented(c) end
    return w
end
local caption1=widget('TextBlock','Total Work Intensity:'); local value1=widget('TextBlock','Shift x10 | Ctrl x100')
local caption2=widget('TextBlock','Total Work Intensity:'); local value2=widget('TextBlock','Shift x10 | Ctrl x100')
local root1=widget('HorizontalBox','',{caption1,value1}); local root2=widget('HorizontalBox','',{caption2,value2}); local panel=widget('UserWidget','',{root1,root2}); parented(panel)
uiEvents.stepLabel(panel,value1,false); check(caption1.t,'Step Size:'); check(caption2.t,'Total Work Intensity:')
uiEvents.stepLabel(panel,value2,true); check(caption2.t,'Step Size:'); check(value2.t,'Shift x10 | Ctrl x100')
caption2.t='Total Work Intensity:'; uiEvents.stepLabel(panel,value2,true); check(caption2.t,'Step Size:')
local status=widget('TextBlock','Paused'); local w={txt_Status=status}
local slot={[POWER]={0,0,0,0},[SETTINGS]={}}
local x={market=false,statusSeason=1,building={NoWorkersForProduction=false},chosen=1,retry={},blockReasons={}}
local function paint(target,stock) uiEvents.paintStatus(w,{recipe='StoneAxe',target=target,stock=stock,tier=4},x,slot,nil) end
paint(10,10); check(status.t,'Target reached')
paint(15,10); check(status.t,'Waiting for P1')
x.chosen=nil; paint(15,10); check(status.t,'Paused')
slot[POWER][1]=100; status.t='Working'; paint(15,10); check(status.t,'Producing')
status.t='No tool'; paint(15,10); check(status.t,'No tool')
status.t='Paused'; slot[POWER][1]=0; x.retry.StoneAxe=123; x.blockReasons.StoneAxe='Missing tools'; paint(15,10); check(status.t,'Missing tools')
x.retry.StoneAxe=nil; paint(15,10); check(status.t,'Paused')
restoreNativeUI(); check(caption1.t,'Total Work Intensity:'); check(caption2.t,'Total Work Intensity:'); check(status.t,'Paused')

print('PASS input/status '..checks..' assertions')
