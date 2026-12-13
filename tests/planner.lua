-- Pure planner regression tests. No game stubs or UE4SS needed.
local Planner = require('core/planner')
local checks=0
local function check(actual,expected)
    checks=checks+1
    assert(actual==expected, 'planner check '..checks..': '..tostring(actual)..' ~= '..tostring(expected))
end
local function groups() return {{},{},{},{}} end
local function slot(id,active,power,blocked,noAnimals)
    return {recipe=id,active=active or {true,true,true,true},power=power or {0,0,0,0},base={},blocked=blocked,noAnimals=noAnimals}
end
local function state()
    return {priorities=groups(),seasonPriorities={groups(),groups(),groups(),groups()}}
end
local function run(x,slots,counts,season,seasonal,market,now)
    return Planner.calculate(x,slots,counts,season or 1,seasonal or false,market or false,now or 100,60)
end
local x=state(); x.priorities[1]={{recipe='A',target=10},{recipe='B',target=10},{recipe='C',target=10}}; x.priorities[3]={{recipe='D',target=20}}
local slots={slot('A'),slot('B'),slot('C'),slot('D')}
local plan,tier=run(x,slots,{0,0,0,0}); check(tier,1)
check(plan[1].power[1],34);check(plan[2].power[1],33);check(plan[3].power[1],33);check(plan[4].power[1],0)
plan,tier=run(x,slots,{10,9,10,0});check(tier,1);check(plan[2].power[1],100)
plan,tier=run(x,slots,{10,10,10,0});check(tier,3);check(plan[4].power[1],100)
plan,tier=run(x,slots,{10,10,10,20});check(tier,nil);check(plan[4].power[1],0)
plan,tier=run(x,slots,{10,10,10,21},1,false,true);check(tier,3);check(plan[4].power[1],100)
plan,tier=run(x,slots,{9,10,9,20},1,false,true);check(tier,nil)
x.priorities[1][1].target=0;plan,tier=run(x,slots,{1,0,0,0},1,false,true);check(tier,1);check(plan[1].power[1],100)
local y=state();y.priorities[1]={{recipe='A',target=10}};y.priorities[2]={{recipe='D',target=10}}
local blocked={slot('A',nil,nil,true),slot('D')}
plan,tier=run(y,blocked,{0,0},1,false,false,100);check(tier,2);check(y.retry.A,160);check(y.blockReasons.A,'Missing resources')
blocked[1].blocked=false;plan,tier=run(y,blocked,{0,0},1,false,false,159);check(tier,2)
plan,tier=run(y,blocked,{0,0},1,false,false,160);check(tier,1);check(plan[1].power[1],100)
blocked[1].power[1]=100;plan,tier=run(y,blocked,{0,0},1,false,false,161);check(y.retry.A,nil);check(y.blockReasons.A,nil)
blocked[1].noAnimals=true;plan,tier=run(y,blocked,{0,0},1,false,false,162);check(tier,2);check(y.blockReasons.A,'No animals')
local z=state();z.seasonPriorities[1][1]={{recipe='A',target=10}};z.seasonPriorities[2][2]={{recipe='D',target=10}}
local ss={slot('A',{true,false,false,false}),slot('D',{false,true,false,false})}
plan,tier=run(z,ss,{0,0},1,true);check(tier,1);check(plan[1].power[1],100);check(plan[1].power[2],0);check(plan[2].power[2],100);check(plan[2].power[3],0)
ss[1].base[1]=0;plan,tier=run(z,ss,{0,0},1,true);check(tier,nil);check(plan[1].power[1],0)
-- Planning A never changes B's configuration/retry state.
local other=state();other.priorities[4]={{recipe='A',target=1}};run(other,{slot('A')},{0});check(other.priorities[4][1].target,1);check(y.retry.A,222)
-- Randomized allocation invariants for different seasons, modes and target levels.
math.randomseed(1600)
for i=1,250 do
    local profile=state();local items,counts={},{}
    local market=math.random(0,1)==1;local seasonal=math.random(0,1)==1;local season=math.random(1,4)
    for j=1,math.random(1,16) do
        local recipe='Recipe'..j
        local active={};for k=1,4 do active[k]=math.random(0,1)==1 end
        items[j]=slot(recipe,active)
        counts[j]=math.random(0,50)
        local t=math.random(1,4);table.insert(profile.priorities[t],{recipe=recipe,target=math.random(1,50)})
        for k=1,4 do local q=math.random(1,4);table.insert(profile.seasonPriorities[k][q],{recipe=recipe,target=math.random(1,50)}) end
    end
    local result=run(profile,items,counts,season,seasonal,market)
    for k=1,4 do
        local total,best=0,nil
        for t,g in ipairs(seasonal and profile.seasonPriorities[k] or profile.priorities) do
            for _,e in ipairs(g) do
                local j=tonumber(e.recipe:match('%d+$'))
                local needs=Planner.needs(market,counts[j],e.target)
                local allowed=seasonal or items[j].active[season]
                if needs and items[j].active[k] and allowed then best=best or t end
            end
        end
        for j,s in ipairs(result) do
            total=total+s.power[k]
            check(s.active[k],items[j].active[k])
            if s.power[k]>0 then
                check(items[j].active[k],true)
                local actualTier
                for t,g in ipairs(seasonal and profile.seasonPriorities[k] or profile.priorities) do for _,e in ipairs(g) do if e.recipe==s.recipe then actualTier=t end end end
                check(actualTier,best)
            end
        end
        -- Non-seasonal mode reuses current-season eligibility. An item inactive
        -- this season cannot claim power in another season until recalculation.
        check(total==0 or total==100,true)
        check(total>0,best~=nil)
    end
end
print('PASS planner '..checks..' assertions (250 randomized scenarios)')
