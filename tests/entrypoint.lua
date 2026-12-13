-- Actual main.lua, not an extracted copy of the implementation.
local bound,loop={},nil
Key=setmetatable({},{__index=function(_,k) return k end})
function RegisterKeyBind(k,fn) bound[k]=fn end
function LoopInGameThreadWithDelay(ms,fn) assert(ms==250);loop=fn;return {} end
function ExecuteInGameThread(fn) fn() end
dofile('Scripts/main.lua')
assert(type(loop)=='function')
assert(type(bound.P)=='function')
for k in pairs(bound) do assert(k=='P') end
assert(_G.buildingsByAddress==nil)
assert(_G.uiEvents==nil)
assert(_G.persistence==nil)
assert(_G.Config==nil)
-- Loading the module factories more than once creates independent runtime tables.
local a=require('ps_runtime').new();local b=require('ps_runtime').new()
assert(a.buildingsByAddress~=b.buildingsByAddress)
assert(a.uiEvents~=b.uiEvents)
assert(a.persistence~=b.persistence)
print('PASS entry point, isolated runtimes and sole P key binding')
