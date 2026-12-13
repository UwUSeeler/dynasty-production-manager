-- Rate-limit repeated warnings, not user actions or state transitions.
local M={}
function M.new(config)
    local levels={DEBUG=1,INFO=2,WARN=3,ERROR=4}
    local threshold=assert(levels[config.LOG_LEVEL],'Unknown log level')
    local recent={}; local size=0
    return function(level,message)
        assert(levels[level], 'Unknown log level: '..tostring(level))
        if levels[level]<threshold then return end
        message=tostring(message)
        if level=='WARN' or level=='ERROR' then
            local now=os.time(); local key=level..message; local old=recent[key]
            if old and now-old.time<config.LOG_REPEAT_SECONDS then old.suppressed=old.suppressed+1; return end
            if old and old.suppressed>0 then message=message..' ('..old.suppressed..' repeats suppressed)' end
            if not old then size=size+1 end
            if size>256 then recent={}; size=1 end
            recent[key]={time=now,suppressed=0}
        end
        print('[DynastyProductionManager]['..level..'] '..message..'\n')
    end
end
return M
