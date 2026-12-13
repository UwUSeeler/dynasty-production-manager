-- Persistence: versioned JSON sidecars and native save hooks.
return function(context)
    local _ENV=context
    persistence=(function()
        local P={records={},dirty=false,invalid=false,installed=false}
        local SHARED='DynastyProductionManager.v1.working'
        local MAX=16*1024*1024
        local encode,decode=Json.encode,Json.decode
        local function stringOK(s) return type(s)=='string' and #s>0 and #s<=2048 end
        local function int(v,lo,hi) return type(v)=='number' and v%1==0 and v>=lo and v<=hi end
        local function array(a,n)
            assert(type(a)=='table' and #a==n,'Invalid array size')
            for k in pairs(a) do assert(int(k,1,n),'Invalid array key') end
        end
        local function groups(g,minTarget)
            array(g,4); local result=newGroups(); local seen={}
            for k,entries in ipairs(g) do
                array(entries,#entries)
                for i,e in ipairs(entries) do
                    assert(type(e)=='table' and stringOK(e.recipe) and e.recipe~='None' and int(e.target,minTarget or 1,Config.MAX_TARGET) and not seen[e.recipe],'Invalid target entry')
                    seen[e.recipe]=true; result[k][i]={recipe=e.recipe,target=e.target}
                end
            end
            return result
        end
        local function clean(r)
            assert(type(r)=='table' and stringOK(r.class),'Invalid building record')
            -- v1 native baselines are intentionally ignored; uninstall no longer restores them.
            local minTarget=r.class:find("BP_Building_MarketStall_C",1,true) and 0 or 1
            array(r.seasonPriorities,4); local seasons={}; for k=1,4 do seasons[k]=groups(r.seasonPriorities[k],minTarget) end
            return {class=r.class,priorities=groups(r.priorities,minTarget),seasonPriorities=seasons}
        end
        local function payload(raw,map,key)
            local d=decode(raw)
            assert(type(d)=='table' and (d.version==1 or d.version==2) and d.map==map and d.save==key and type(d.buildings)=='table','Wrong save identity/schema')
            local records={}; for id,r in pairs(d.buildings) do assert(stringOK(id),'Invalid building ID'); records[id]=clean(r) end
            return records,d
        end
        local function readFile(path)
            local f,err,code=io.open(path,'rb')
            if not f then if code==2 then return nil end; error(err or ('Cannot open '..path)) end
            local s=f:read(MAX+1) or ''; f:close(); return s
        end
        local function exists(path)
            local f=io.open(path,'rb'); if f then f:close(); return true end; return false
        end
        local function directory()
            local candidates={}
            if modRoot then candidates[#candidates+1]=modRoot..'/Saves/' end
            -- Standard UE4SS distributions and different working directories.
            for _,p in ipairs({'Mods/','ue4ss/Mods/','./','../Mods/'}) do candidates[#candidates+1]=p..'DynastyProductionManager/Saves/' end
            if type(IterateGameDirectories)=='function' then
                local ok,dirs=pcall(IterateGameDirectories)
                if ok then
                    for _,d in pairs(dirs) do
                        if type(d)=='table' and d.Binaries and d.Binaries.Win64 then
                            local path=d.Binaries.Win64.__absolute_path
                            if type(path)=='string' then
                                for _,p in ipairs({'/ue4ss/Mods/','/Mods/'}) do candidates[#candidates+1]=path..p..'DynastyProductionManager/Saves/' end
                            end
                        end
                    end
                end
            end
            for _,p in ipairs(candidates) do if exists(p..'README.txt') then return p end end
            error('Saves directory not found; extract complete mod including Saves/README.txt')
        end
        local function mapOf(vm)
            return assert(vm:GetFullName():match('^[^ ]+ (.-):PersistentLevel%.'),'Cannot identify map')
        end
        local function gmOf(vm)
            -- The Oxbow village manager lives in Map_Gameplay, while the actual
            -- GameMode is a subclass in Map_Persistent_Multi. Resolve by world context.
            local lib=StaticFindObject('/Script/Engine.Default__GameplayStatics')
            assert(valid(lib),'GameplayStatics not found')
            local gm=lib:GetGameMode(vm)
            assert(live(gm) and gm:HasAuthority(),'No authoritative game mode')
            return gm
        end
        local function dateKey(obj)
            assert(valid(obj) and obj:GetFullName():find('SAVE_Game_C ',1,true)==1,'Not SAVE_Game_C')
            local d=obj.SaveTime
            local mathlib=StaticFindObject('/Script/Engine.Default__KismetMathLibrary')
            assert(valid(mathlib),'KismetMathLibrary not found')
            local y=mathlib:GetYear(d)
            assert(int(y,1,9999),'Invalid save year')
            if y==1 then return nil end -- unsaved/default FDateTime
            local mo,da,h,mi,se,ms=mathlib:GetMonth(d),mathlib:GetDay(d),mathlib:GetHour(d),mathlib:GetMinute(d),mathlib:GetSecond(d),mathlib:GetMillisecond(d)
            assert(int(mo,1,12) and int(da,1,31) and int(h,0,23) and int(mi,0,59) and int(se,0,59) and int(ms,0,999),'Invalid SaveTime')
            return string.format('%04d%02d%02d-%02d%02d%02d-%03d',y,mo,da,h,mi,se,ms)
        end
        local function file(key)
            assert(type(key)=='string' and key:match('^%d%d%d%d%d%d%d%d%-%d%d%d%d%d%d%-%d%d%d$'),'Invalid save key')
            local name=P.map:match('([^/]+)$') or P.map
            return P.dir..name:gsub('[^%w_-]','_'):sub(1,48)..'_'..key..'.json'
        end
        local function serialize(key)
            return encode({version=2,map=P.map,save=key,buildings=P.records})
        end
        local function share()
            -- String only: UE4SS shared variables survive Lua hot reload, not process exit.
            local ok,err=pcall(function() ModRef:SetSharedVariable(SHARED,encode({version=2,map=P.map,save=P.key or '',world=P.world,gameMode=P.gmAddress,buildings=P.records})) end)
            if not ok then enabled=false; error('Shared persistence failed: '..tostring(err)) end
        end
        local function loadDisk(key)
            local path=file(key); local errors={}
            for _,suffix in ipairs({'','.bak','.tmp'}) do
                local ok,raw=pcall(readFile,path..suffix)
                if ok and raw then
                    local good,r=pcall(payload,raw,P.map,key)
                    if good then if suffix~='' then log('INFO','PERSIST recovered '..path..suffix) end; return r,suffix end
                    errors[#errors+1]=tostring(r)
                elseif not ok then errors[#errors+1]=tostring(raw) end
            end
            assert(#errors==0,'No valid settings copy: '..table.concat(errors,'; '))
            return {},nil
        end
        local function writeDisk(key)
            local path=file(key); local raw=serialize(key)
            assert(#raw<=MAX,'Settings file too large')
            -- Keep a valid previous generation on Windows, where rename cannot overwrite.
            -- Never rotate an invalid main over a valid backup. A valid main is preferred on read.
            local previous=readFile(path)
            if previous==raw then return end
            local backup=readFile(path..'.bak')
            local mainGood=previous and pcall(payload,previous,P.map,key)
            local backupGood=backup and pcall(payload,backup,P.map,key)
            if not mainGood and not backupGood then
                local temp=readFile(path..'.tmp')
                if temp and pcall(payload,temp,P.map,key) then
                    -- Preserve recovered temp before reusing its filename.
                    if backup then assert(os.remove(path..'.bak')) end
                    assert(os.rename(path..'.tmp',path..'.bak'))
                end
            end
            local f=assert(io.open(path..'.tmp','wb')); local ok,err=f:write(raw); local closed,why=f:close(); assert(ok and closed,err or why or 'Write failed')
            assert(readFile(path..'.tmp')==raw,'Temporary file verification failed')
            if previous then
                if mainGood then
                    if backup then assert(os.remove(path..'.bak')) end
                    assert(os.rename(path,path..'.bak'))
                else assert(os.remove(path)) end
            end
            assert(os.rename(path..'.tmp',path),'Cannot publish settings file; backup/temp retained')
            log('INFO','PERSIST settings saved; save='..key)
            log('DEBUG','PERSIST file '..path)
        end
        function P.flush(force)
            if not P.dirty or (not force and os.time()<P.due) then return true end
            if not P.key then return true end -- first native save creates a durable identity
            local ok,err=pcall(writeDisk,P.key)
            if ok then P.dirty=false; P.lastError=nil; return true end
            if err~=P.lastError then log('ERROR','PERSIST ERROR '..tostring(err)); P.lastError=err end
            P.due=os.time()+Config.SAVE_RETRY; return false
        end
        function P.start(vm)
            assert(not P.invalid,'World was unloaded; reload UE4SS or restart game')
            P.dir=directory(); P.world=tostring(vm:GetAddress())
            local gm=gmOf(vm); P.map=mapOf(gm); P.gmAddress=tostring(gm:GetAddress())
            local raw=ModRef:GetSharedVariable(SHARED); P.records={}; P.key=nil
            local restored=false
            if type(raw)=='string' and raw~='' then
                local data=decode(raw)
                if data.map==P.map and data.world==P.world and data.gameMode==P.gmAddress then
                    P.records=payload(raw,P.map,data.save); P.key=data.save~='' and data.save or nil
                    restored=true
                    log('INFO','PERSIST hot reload restored working state')
                end
            end
            if not restored then
                assert(valid(gm.SaveGameReference),'SaveGameReference not ready; restart game after loading')
                P.key=dateKey(gm.SaveGameReference)
                if not P.key then
                    local lib=StaticFindObject('/Script/Engine.Default__GameplayStatics')
                    local gi=lib:GetGameInstance(vm)
                    assert(not valid(gi) or gi.FromSave~=true,'Loaded game has no SaveTime yet; restart game after loading')
                end
                if P.key then P.records=loadDisk(P.key); log('INFO','PERSIST loaded save '..P.key) else log('INFO','PERSIST new game; first native save creates sidecar') end
            end
            -- Probe disk access even on a new game; fail closed before modifying production.
            local probe=P.dir..'.write-test'; local f=assert(io.open(probe,'wb')); assert(f:write('ok')); assert(f:close()); assert(os.remove(probe))
            P.active=true; P.dirty=restored or P.key~=nil; P.due=os.time()+Config.SAVE_DELAY; share()
            if restored then assert(P.flush(true),'Cannot persist recovered working state') end
            log('DEBUG','PERSIST identity map='..P.map..' save='..tostring(P.key))
            return true
        end
        function P.restore(x)
            local r=P.records[x.id]
            if not r then return end
            assert(r.class==x.class,'Persisted building ID has different class: '..x.id)
            r=clean(r)
            x.priorities=r.priorities; x.seasonPriorities=r.seasonPriorities
            log('DEBUG','PERSIST restored building '..x.id)
        end
        function P.remember(x)
            local r=clean(x)
            if not P.records[x.id] or encode(P.records[x.id])~=encode(r) then
                P.records[x.id]=r; P.dirty=true; P.due=os.time()+Config.SAVE_DELAY; share()
            end
        end
        function P.remove(x)
            if P.records[x.id] then P.records[x.id]=nil; P.dirty=true; P.due=os.time()+Config.SAVE_DELAY; share() end
        end
        function P.invalidate()
            if P.active then
                enabled=false
                local ok,err=pcall(P.flush,true)
                if not ok or err~=true then log('ERROR','PERSIST pending settings could not be flushed before world unload') end
                P.invalid=true; P.active=false
                log('INFO','World unloaded; restart game or reload mod after loading')
            end
            ModRef:SetSharedVariable(SHARED,'')
        end
        function P.install()
            if P.installed then return end
            assert(not P.installAttempted,'Persistence hook install incomplete; restart UE4SS')
            P.installAttempted=true
            assert(type(RegisterLoadMapPreHook)=='function','UE4SS lacks load-map hook')
            -- Pre hook stores plain data; native post hook receives original return value as second argument.
            local pendingSave={}
            RegisterHook('/Script/Engine.GameplayStatics:SaveGameToSlot',function(ctx,object,slot,user)
                local capture=false
                if P.active and not P.invalid then
                    local ok,err=pcall(function()
                        local obj=object:get()
                        if not valid(obj) or obj:GetFullName():find('SAVE_Game_C ',1,true)~=1 then return end
                        local key=dateKey(obj); assert(key,'Native save timestamp not set')
                        local name=type(slot)=='string' and slot or slot:get(); if type(name)~='string' then name=name:ToString() end
                        capture={key=key,slot=name}
                    end)
                    if not ok then log('ERROR','PERSIST save capture ERROR '..tostring(err)) end
                end
                pendingSave[#pendingSave+1]=capture
            end,function(ctx,result)
                local saved=table.remove(pendingSave)
                if not saved then return end
                local ok,err=pcall(function()
                    local success=type(result)=='boolean' and result or (type(result)~='boolean' and result:get())
                    if success~=true then log('ERROR','PERSIST native save failed; no sidecar created'); return end
                    if P.invalid or not P.active then return end
                    if P.key and P.key~=saved.key then assert(P.flush(true),'Cannot flush previous save settings') end
                    P.key=saved.key; P.dirty=true; P.due=os.time(); share()
                    assert(P.flush(true),'Native save succeeded but sidecar failed; will retry automatically')
                    log('INFO','PERSIST native save linked slot='..saved.slot..' key='..saved.key)
                end)
                if not ok then log('ERROR','PERSIST save post ERROR '..tostring(err)) end
            end)
            RegisterLoadMapPreHook(function() local ok,err=pcall(P.invalidate); if not ok then log('ERROR','PERSIST load guard ERROR '..tostring(err)) end end)
            -- Some game versions load in the same world; guard the Blueprint path too.
            local ok,err=pcall(RegisterHook,'/Game/Blueprints/GM_MedievalDynasty.GM_MedievalDynasty_C:BPI_LoadGameFromSelectedSlot',function()
                if P.active then local good,why=pcall(P.invalidate); if not good then log('ERROR','PERSIST load guard ERROR '..tostring(why)) end end
            end)
            if not ok then log('WARN','PERSIST same-world load hook unavailable '..tostring(err)) end
            P.installed=true; log('INFO','PERSIST save and load hooks registered')
        end
        -- Pure routines are used by standalone regression tests extracted from this block.
        P._encode=encode; P._decode=decode; P._clean=clean; P._payload=payload -- used by offline tests
        return P
    end)()


end
