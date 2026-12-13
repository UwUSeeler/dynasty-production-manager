local ctx=require('ps_runtime').new();local _ENV=ctx
local n=0
local function check(a,b) n=n+1;assert(a==b,'event check '..n..': '..tostring(a)..' ~= '..tostring(b)) end
local calls=0;local value=10
stock=function(_,_,items,_) calls=calls+1;check(items[1],'A');return value end
local function watch(address,market,target,stockValue)
    local x={address=address,market=market,watchRecipes={{recipe='A',ids={'A'},targets={[target]=true},minimum=stockValue}},stockSnapshot={A={stock=stockValue}}}
    buildingsByAddress[address]=x;ev.watch.A=ev.watch.A or {};ev.watch.A[x]=true;return x
end
local a=watch(1,false,10,10);local b=watch(2,true,10,10)
local inv={IsValid=function() return true end,GetAddress=function() return 7 end};ev.storage[7]=true;enabled=true
local object={get=function() return inv end};local item={get=function() return 'A' end}
inventoryEvent(object,item);inventoryEvent(object,item);check(calls,0);check(ev.items.A,true)
value=9;updateWatchedItem({},'A');check(calls,1);check(a.dirty,true);check(b.dirty,nil);check(a.stockSnapshot.A.stock,9)
a.dirty=false;value=8;updateWatchedItem({},'A');check(a.dirty,false);check(b.dirty,nil);check(a.uiDirty,true)
value=11;updateWatchedItem({},'A');check(a.dirty,true);check(b.dirty,true);check(b.urgentStop,nil)
b.dirty=false;value=10;updateWatchedItem({},'A');check(b.dirty,true);check(b.urgentStop,true)
local unrelated={get=function() return 'Unused' end};inventoryEvent(object,unrelated);check(ev.items.Unused,nil)
-- A reserve crossing is an ordinary event, not an unexplained inventory failure.
local messages={}
log=function(level,message) messages[#messages+1]={level=level,message=message} end
b.id='MockMarket';b.dirty=false;b.urgentStop=nil
value=12;updateWatchedItem({},'A')
b.dirty=false;value=9;updateWatchedItem({},'A')
check(b.dirty,true);check(b.urgentStop,true);check(#messages,1)
check(messages[1].level,'DEBUG');check(messages[1].message:find('inventory source not identified',1,true),nil)
check(messages[1].message:find('scheduling urgent stop',1,true)~=nil,true)
print('PASS event threshold and coalescing '..n..' assertions')
