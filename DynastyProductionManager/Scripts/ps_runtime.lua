-- Composition root. Integration modules share a private context for the native
-- callback graph; pure modules have explicit inputs and no engine dependencies.
local Runtime={}
function Runtime.new(root)
    local context=setmetatable({modRoot=root}, {__index=_ENV})
    context.Config=require('ps_config')
    context.Planner=require('core/planner')
    context.Json=require('utils/json')
    context.log=require('utils/logger').new(context.Config)
    local modules={
        'core/registry','game/adapter','core/persistence','core/events','core/production',
        'ui/management','ui/status','ui/footer','ui/clipboard','ui/clipboard_widgets',
        'core/scheduler',
    }
    for _,name in ipairs(modules) do require(name)(context) end
    return context
end
return Runtime
