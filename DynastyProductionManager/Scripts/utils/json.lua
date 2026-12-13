-- Strict JSON sidecar codec. Does not execute data or access UE4SS.
local MAX=16*1024*1024
local function quote(s)
    return '"'..s:gsub('[%z\1-\31\\"]',function(c)
        if c=='"' or c=='\\' then return '\\'..c end
        return string.format('\\u%04x',c:byte())
    end)..'"'
end
local function encode(v)
    local t=type(v)
    if t=='string' then return quote(v) end
    if t=='boolean' then return tostring(v) end
    if t=='number' then assert(v==v and math.abs(v)<math.huge,'Invalid number'); return tostring(v) end
    assert(t=='table','Unsupported JSON value: '..t)
    local a={}; local n=#v; local array=n>0
    if array then for k in pairs(v) do if type(k)~='number' or k%1~=0 or k<1 or k>n then array=false; break end end end
    if array then for i=1,n do a[i]=encode(v[i]) end; return '['..table.concat(a,',')..']' end
    local keys={}; for k in pairs(v) do assert(type(k)=='string','Invalid object key'); keys[#keys+1]=k end
    table.sort(keys); for _,k in ipairs(keys) do a[#a+1]=quote(k)..':'..encode(v[k]) end
    return '{'..table.concat(a,',')..'}'
end
-- Strict decoder for the JSON subset this mod writes. No load()/dofile().
local function decode(s)
    assert(type(s)=='string' and #s<=MAX,'JSON size invalid')
    local i=1
    local function ws() local _,j=s:find('^[ \r\n\t]*',i); i=j+1 end
    local function str()
        assert(s:sub(i,i)=='"','Expected string'); i=i+1
        local out={}
        while i<=#s do
            local c=s:sub(i,i); i=i+1
            if c=='"' then return table.concat(out) end
            if c=='\\' then
                c=s:sub(i,i); i=i+1
                local esc={['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'}
                if c=='u' then
                    local h=s:sub(i,i+3); assert(h:match('^%x%x%x%x$'),'Invalid Unicode escape'); i=i+4
                    local cp=tonumber(h,16); assert(cp<0xD800 or cp>0xDFFF,'Surrogate unsupported'); c=utf8.char(cp)
                else c=assert(esc[c],'Invalid escape') end
            else assert(c:byte()>=32,'Control in string') end
            out[#out+1]=c
        end
        error('Unterminated string')
    end
    local value
    value=function(depth)
        assert(depth<32,'JSON nesting limit'); ws(); local c=s:sub(i,i)
        if c=='"' then return str() end
        if c=='{' or c=='[' then
            local obj=c=='{'; local close=obj and '}' or ']'; i=i+1; ws(); local a={}
            if s:sub(i,i)==close then i=i+1; return a end
            while true do
                ws(); local key
                if obj then key=str(); assert(a[key]==nil,'Duplicate JSON key'); ws(); assert(s:sub(i,i)==':','Expected colon'); i=i+1 else key=#a+1 end
                a[key]=value(depth+1); ws(); c=s:sub(i,i); i=i+1
                if c==close then return a end
                assert(c==',','Expected comma')
            end
        end
        if s:sub(i,i+3)=='true' then i=i+4; return true end
        if s:sub(i,i+4)=='false' then i=i+5; return false end
        local n=s:match('^-?%d+%.?%d*[eE]?[+-]?%d*',i)
        assert(n and tonumber(n),'Invalid JSON number/value'); i=i+#n; return tonumber(n)
    end
    local v=value(0); ws(); assert(i>#s,'Trailing JSON data'); return v
end

return {encode=encode,decode=decode}
