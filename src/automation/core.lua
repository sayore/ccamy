local M={}
function M.names(method)
 local a={} for _,n in ipairs(peripheral.getNames()) do local p=peripheral.wrap(n) if p and type(p[method])=='function' then a[#a+1]=n end end table.sort(a) return a
end
function M.call(n,m,...) return peripheral.call(n,m,...) end
function M.list(n) return M.call(n,'list') end
function M.key(s) return s.name..'|'..(s.nbt or '') end
function M.itemLabel(key)
 local id = key:match('^[^|]+') or key
 local path = id:match(':(.+)') or id
 return (path:gsub('_', ' '):gsub('%f[%a]%a', string.upper))
end
function M.stock()
 local a={}
 for _,name in ipairs(M.names('list')) do
  for slot,stack in pairs(M.list(name)) do
   local key=M.key(stack)
   if not a[key] then
    local ok,detail=pcall(M.call,name,'getItemDetail',slot)
    local label=ok and detail and detail.name==stack.name and detail.displayName
    a[key]={key=key,name=stack.name,label=label or M.itemLabel(key),count=0}
   end
   a[key].count=a[key].count+stack.count
  end
 end
 local b={} for _,s in pairs(a) do b[#b+1]=s end table.sort(b,function(x,y)return x.key<y.key end) return b
end
function M.move(k,src,dst,count,slot)
 local moved = 0
 for _, name in ipairs(src) do
  if name ~= dst then
   for i, stack in pairs(M.list(name)) do
    if M.key(stack) == k then
     local amount = count and math.min(stack.count, count - moved) or stack.count
     moved = moved + M.call(name, 'pushItems', dst, i, amount, slot)
     if moved == count then return moved end
    end
   end
  end
 end
 return moved
end
function M.distribute(key, sources, destinations, limit)
 local moved = 0
 for _, destination in ipairs(destinations) do
  moved = moved + M.move(key, sources, destination, limit and limit - moved)
  if moved == limit then break end
 end
 return moved
end
function M.save(n,v) local f=assert(fs.open('/automation/data/'..n..'.json','w')) f.write(textutils.serializeJSON(v)) f.close() end
function M.load(n) local f=fs.open('/automation/data/'..n..'.json','r') if not f then return {} end local v=textutils.unserializeJSON(f.readAll()) f.close() return v or {} end
return M
