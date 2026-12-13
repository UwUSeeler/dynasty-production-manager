-- The test runner supplies a temporary mod root; no live game saves are touched.
local root=assert(os.getenv('PS_TEST_ROOT'),'Run with tests/run_tests.py or set PS_TEST_ROOT to a temporary mod root')
local ctx=require('ps_runtime').new(root)
local _ENV=ctx
local checks=0
local function check(actual,expected)
    checks=checks+1;assert(actual==expected,'persistence check '..checks..': '..tostring(actual)..' ~= '..tostring(expected))
end
local map='/Game/Maps/MP_Map/Map_Persistent_Multi.Map_Persistent_Multi'
local key='20250102-030422-888';local key2='20250102-030522-888'
local file=root..'/Saves/Map_Persistent_Multi_Map_Persistent_Multi_'..key..'.json'
local file2=root..'/Saves/Map_Persistent_Multi_Map_Persistent_Multi_'..key2..'.json'
local function write(path,s) local f=assert(io.open(path,'wb'));assert(f:write(s));assert(f:close()) end
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local class='BlueprintGeneratedClass /Game/Blueprints/Buildings/Buildings/BP_Building_Smithy.BP_Building_Smithy_C'
local record={class=class,original={{recipe='StoneAxe',power={0,0,0,0},active={true,true,true,true}}},originalSeasonal=false,priorities=newGroups(),seasonPriorities={newGroups(),newGroups(),newGroups(),newGroups()}}
record.priorities[4]={{recipe='StoneAxe',target=3}};record.seasonPriorities[2][1]={{recipe='StoneAxe',target=7}}
local legacy=Json.encode({version=1,map=map,save=key,buildings={Player_Smithy=record}})
write(file,legacy)
local shared='';ModRef={SetSharedVariable=function(_,_,v) shared=v end,GetSharedVariable=function() return shared end}
local vm={GetAddress=function() return 3 end};local save={SaveTime=4,IsValid=function() return true end,GetFullName=function() return 'SAVE_Game_C mock' end}
local gm={SaveGameReference=save,IsValid=function() return true end,HasAuthority=function() return true end,GetFullName=function() return 'GM_C '..map..':PersistentLevel.GM' end,GetAddress=function() return 4 end}
local dates={GetYear=function() return 2025 end,GetMonth=function() return 1 end,GetDay=function() return 2 end,GetHour=function() return 3 end,GetMinute=function(_,d) return d end,GetSecond=function() return 22 end,GetMillisecond=function() return 888 end,IsValid=function() return true end}
StaticFindObject=function(path)
    if path:find('GameplayStatics',1,true) then return {IsValid=function() return true end,GetGameMode=function() return gm end} end
    return dates
end
local hooks={};RegisterHook=function(path,pre,post) hooks[path]={pre,post};return 1,2 end;RegisterLoadMapPreHook=function(f) hooks.map=f end
persistence.install();persistence.start(vm)
check(persistence.key,key);check(persistence.records.Player_Smithy.priorities[4][1].target,3);check(persistence.records.Player_Smithy.seasonPriorities[2][1][1].target,7);check(persistence.records.Player_Smithy.original,nil)
check(persistence.flush(true),true);local migrated=Json.decode(read(file));check(migrated.version,2);check(migrated.buildings.Player_Smithy.original,nil);check(read(file..'.bak'),legacy)
local x={id='Player_Smithy',class=class};persistence.restore(x);check(x.priorities[4][1].target,3);check(x.original,nil);x.priorities[4][1].target=42;persistence.remember(x)
check(persistence.dirty,true);check(persistence.flush(false),true);check(Json.decode(read(file)).buildings.Player_Smithy.priorities[4][1].target,3)
-- Hot reload uses the latest plain shared state and writes it durably.
local fresh=require('ps_runtime').new(root);fresh.ModRef=ModRef;fresh.StaticFindObject=StaticFindObject
fresh.persistence.start(vm);check(fresh.persistence.records.Player_Smithy.priorities[4][1].target,42);check(Json.decode(read(file)).buildings.Player_Smithy.priorities[4][1].target,42)
-- Simulate native save in another slot, linking a new sidecar only on success.
local hook=hooks['/Script/Engine.GameplayStatics:SaveGameToSlot'];save.SaveTime=5
hook[1](nil,{get=function() return save end},'Slot2');hook[2](nil,true)
check(persistence.key,key2);check(Json.decode(read(file2)).save,key2);check(Json.decode(read(file2)).buildings.Player_Smithy.priorities[4][1].target,42)
-- Recovery: a corrupted main is never preferred to a valid backup.
shared='';save.SaveTime=4;write(file,'broken');local recovery=require('ps_runtime').new(root);recovery.ModRef=ModRef;recovery.StaticFindObject=StaticFindObject
recovery.persistence.start(vm);check(recovery.persistence.records.Player_Smithy.priorities[4][1].target,3);check(recovery.persistence.flush(true),true);check(Json.decode(read(file)).version,2)
local marketClass='BlueprintGeneratedClass /Game/Blueprints/Buildings/Buildings/BP_Building_MarketStall.BP_Building_MarketStall_C'
local market={class=marketClass,priorities=newGroups(),seasonPriorities={newGroups(),newGroups(),newGroups(),newGroups()}};market.priorities[1]={{recipe='StoneAxe',target=0}}
check(persistence._clean(market).priorities[1][1].target,0)
record.priorities[4][1].target=0;check(pcall(persistence._clean,record),false)
check(pcall(persistence._payload,legacy,'wrong',key),false)
-- A clean installation has no matching sidecar and starts with empty records.
shared='';save.SaveTime=6
local cleanInstall=require('ps_runtime').new(root);cleanInstall.ModRef=ModRef;cleanInstall.StaticFindObject=StaticFindObject
check(cleanInstall.persistence.start(vm),true)
check(next(cleanInstall.persistence.records),nil)
check(cleanInstall.persistence.key,'20250102-030622-888')
-- A schema-2 sidecar is read without losing targets or priorities.
local migratedReload=Json.decode(read(file))
check(migratedReload.version,2)
local restoredV2=persistence._payload(Json.encode(migratedReload),map,key)
check(restoredV2.Player_Smithy.priorities[4][1].target,3)
print('PASS persistence '..checks..' assertions')
