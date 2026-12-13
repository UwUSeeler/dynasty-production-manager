-- Integration test for the real scheduler and its event intake, with a fake game.
local ctx=require('ps_runtime').new()
local _ENV=ctx
local checks=0
local function check(actual,expected)
    checks=checks+1;assert(actual==expected,'scheduler check '..checks..': '..tostring(actual)..' ~= '..tostring(expected))
end
local keys,callbacks={},{}
RegisterKeyBind=function(key,callback) keys[key]=callback end
Key=setmetatable({},{__index=function(_,k) return k end})
LoopInGameThreadWithDelay=function(ms,callback) check(ms,250);return callback end
ExecuteInGameThread=function(f) f() end
launch();check(type(keys.P),'function');for k in pairs(keys) do check(k,'P') end
check(type(monitor),'function')
local now=os.time();nextUIInspection=now+1000;nextCalendarCheck=now+1000
local managerCalls,selectionCalls,cycleCalls,stockCalls,calendarCalls=0,0,0,0,0
local vm={};function vm:GetFullName() return 'world' end;function vm:GetAddress() return 1 end
manager=function() managerCalls=managerCalls+1;return vm end
selectUI=function() selectionCalls=selectionCalls+1;return nil,nil end
cycle=function(_,x) cycleCalls=cycleCalls+1;x.dirty=false end
updateWatchedItem=function(_,item) stockCalls=stockCalls+1;check(item,'StoneAxe') end
refreshStorage=function() end
calendar=function() calendarCalls=calendarCalls+1;ev.dayHint=false end
worldName='world';worldAddress=1;enabled=true;discoveryActive=false;productionPending=false;autoStart=false
uiEvents.installed=true;inputHooksInstalled=true;uiEvents.inspect=false;uiEvents.dirty=false
for _=1,40 do runScheduler() end
check(managerCalls,0);check(selectionCalls,0);check(cycleCalls,0);check(stockCalls,0)
local x={address=9,id='Player_Test',ready=true,dirty=false,probeSlots={},retry={}}
buildingsByAddress[9]=x
for _=1,20 do runScheduler() end;check(managerCalls,0)
x.dirty=true;runScheduler();check(cycleCalls,1);check(x.dirty,false);check(managerCalls,1)
for _=1,20 do runScheduler() end;check(managerCalls,1)
ev.items.StoneAxe=true;runScheduler();check(stockCalls,1);check(next(ev.items),nil)
x.retry.StoneAxe=now-1;runScheduler();check(cycleCalls,2);x.retry={}
ev.dayHint=true;runScheduler();check(calendarCalls,1);check(ev.dayHint,false)
-- Missing events retry without duplicating installed callbacks.
RegisterHook=function(path,callback) callbacks[path]=callback;return 1,2 end
installEvents()
local rpc='/Game/Blueprints/Characters/PC_Player.PC_Player_C:Server_UpdateProductionActiveSeasons'
local obj={IsValid=function() return true end,GetAddress=function() return 9 end}
callbacks[rpc](nil,{get=function() return obj end});check(x.dirty,true);check(uiEvents.verifyRequested,true)
x.dirty=false;busy=true;callbacks[rpc](nil,{get=function() return obj end});check(x.dirty,false);busy=false
-- An urgent market stop outranks a normal job, but not an open native edit dialog.
local first={address=10};local urgent={address=11,urgentStop=true};buildingsByAddress[10]=first;buildingsByAddress[11]=urgent
enqueue(first);enqueue(urgent);check(popJob(false,nil),urgent);check(popJob(false,nil),first)
enqueue(urgent);enqueue(first);check(popJob(true,urgent),first);check(popJob(true,urgent),nil);check(popJob(false,nil),urgent)
print('PASS scheduler '..checks..' assertions')
