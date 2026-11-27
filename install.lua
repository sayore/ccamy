local files = {}
files["/automation/core.lua"] = [====[local M={}
function M.names(method)
 local a={} for _,n in ipairs(peripheral.getNames()) do local p=peripheral.wrap(n) if p and type(p[method])=='function' then a[#a+1]=n end end table.sort(a) return a
end
function M.call(n,m,...) return peripheral.call(n,m,...) end
function M.list(n) return M.call(n,'list') end
function M.key(s) return s.name..'|'..(s.nbt or '') end
function M.stock()
 local a={} for _,n in ipairs(M.names('list')) do for _,s in pairs(M.list(n)) do local k=M.key(s) a[k]=a[k] or {key=k,name=s.name,count=0} a[k].count=a[k].count+s.count end end
 local b={} for _,s in pairs(a) do b[#b+1]=s end table.sort(b,function(x,y)return x.key<y.key end) return b
end
function M.move(k,src,dst,count,slot)
 local moved=0 for _,n in ipairs(src) do if n~=dst then for i,s in pairs(M.list(n)) do if M.key(s)==k and moved<count then moved=moved+M.call(n,'pushItems',dst,i,count-moved,slot) end end end end return moved
end
function M.save(n,v) local f=assert(fs.open('/automation/data/'..n..'.json','w')) f.write(textutils.serializeJSON(v)) f.close() end
function M.load(n) local f=fs.open('/automation/data/'..n..'.json','r') if not f then return {} end local v=textutils.unserializeJSON(f.readAll()) f.close() return v or {} end
return M]====]
files["/automation/ui.lua"] = [====[local U={}
function U.menu(title,items)
 if #items==0 then return nil end local i=1
 while true do local w,h=term.getSize() term.clear() term.setCursorPos(1,1) print(title:sub(1,w)) local first=math.max(1,i-h+3)
 for j=first,math.min(#items,first+h-3) do term.setCursorPos(1,j-first+2) if j==i then term.setTextColor(colors.yellow) end term.write(((j==i and '> ' or '  ')..tostring(items[j])):sub(1,w)) term.setTextColor(colors.white) end
 term.setCursorPos(1,h) term.write('Up/Down Enter Backspace':sub(1,w))
 local _,k=os.pullEvent('key') if k==keys.up then i=math.max(1,i-1) elseif k==keys.down then i=math.min(#items,i+1) elseif k==keys.enter then return i elseif k==keys.backspace or k==keys.q then return nil end end
end
function U.pick(title,a) local i=U.menu(title,a) return i and a[i] end
function U.ask(s) term.clear() term.setCursorPos(1,1) print(s) return read() end
function U.msg(s) term.clear() term.setCursorPos(1,1) print(tostring(s)) print('Press any key') os.pullEvent('key') end
function U.grid(w,h,p)
 local g={} for i=1,w*h do g[i]=0 end local x,y=1,1
 while true do term.clear() term.setCursorPos(1,1) print('Grid: digits 0-9, Enter saves') for j=1,h do for i=1,w do term.setCursorPos(i*2-1,j+1) if i==x and j==y then term.setTextColor(colors.yellow) end term.write(tostring(g[(j-1)*w+i])) term.setTextColor(colors.white) end end
 local e,k=os.pullEvent() if e=='char' and tonumber(k) and tonumber(k)<=#p then g[(y-1)*w+x]=tonumber(k) elseif e=='key' then if k==keys.left then x=math.max(1,x-1) elseif k==keys.right then x=math.min(w,x+1) elseif k==keys.up then y=math.max(1,y-1) elseif k==keys.down then y=math.min(h,y+1) elseif k==keys.enter then return g elseif k==keys.backspace then return nil end end end
end
return U]====]
files["/automation/main.lua"] = [====[local C=dofile('/automation/core.lua') local U=dofile('/automation/ui.lua')
local recipes=C.load('recipes') local queue=C.load('queue')
local sides={'top','bottom','left','right','front','back'}
local function item() local a=C.stock() local labels={} for i,s in ipairs(a) do labels[i]=s.count..' '..s.key end local i=U.menu('Select item',labels) return i and a[i].key end
local function inv() return U.pick('Inventory',C.names('list')) end
local function relay() local a=C.names('setOutput') table.insert(a,1,'@local') local n=U.pick('Redstone device',a) if not n then return end local s=U.pick('Side',sides) if s then return n,s end end
local function output(n,m,s,v) if n=='@local' then return redstone[m](s,v) end return C.call(n,m,s,v) end
local function pulse(n,s,t) output(n,'setOutput',s,true) local ok,e=pcall(sleep,t) output(n,'setOutput',s,false) if not ok then error(e) end end
local function number(s,min,max) local n=tonumber(U.ask(s)) if n and n>=min and n<=max and n%1==0 then return n end end
local function recipe()
 local r={name=U.ask('Recipe name'),palette={},map={}} if r.name=='' then return end
 local w=number('Width (1-9)',1,9) local h=number('Height (1-9)',1,9) if not w or not h then return end r.w=w r.h=h
 for i=1,9 do local k=item() if not k then break end r.palette[i]=k end if #r.palette==0 then return end
 r.grid=U.grid(w,h,r.palette) if not r.grid then return end local used={} local any=false
 for i,v in ipairs(r.grid) do if v~=0 then any=true local n=U.pick('Crafter cell '..i,C.names('list')) if not n then return end local slot=number('Target slot (usually 1)',1,C.call(n,'size')) if not slot then return end local key=n..':'..slot if used[key] then error('Duplicate target slot') end used[key]=true r.map[tostring(i)]={name=n,slot=slot} end end
 if not any then return end r.relay,r.side=relay() if not r.relay then return end r.ticks=number('Pulse ticks',1,200) if not r.ticks then return end recipes[#recipes+1]=r C.save('recipes',recipes)
end
local function craft(r)
 local excluded={} local need={} local sources={}
 for i,v in ipairs(r.grid) do if v~=0 then local m=r.map[tostring(i)] excluded[m.name]=true need[r.palette[v]]=(need[r.palette[v]] or 0)+1 assert(next(C.list(m.name))==nil,'Crafter not empty: '..m.name) end end
 local stock={} for _,n in ipairs(C.names('list')) do if not excluded[n] then sources[#sources+1]=n for _,s in pairs(C.list(n)) do local k=C.key(s) stock[k]=(stock[k] or 0)+s.count end end end
 for k,v in pairs(need) do assert((stock[k] or 0)>=v,'Missing '..k) end
 for i,v in ipairs(r.grid) do if v~=0 then local m=r.map[tostring(i)] assert(C.move(r.palette[v],sources,m.name,1,m.slot)==1,'Partial fill: inspect crafter') end end
 for i,v in ipairs(r.grid) do if v~=0 then local m=r.map[tostring(i)] local s=C.list(m.name)[m.slot] assert(s and C.key(s)==r.palette[v] and s.count==1,'Verification failed') end end
 pulse(r.relay,r.side,r.ticks/20) return 'Pulse sent; output not verified'
end
local function execute(a)
 if a.kind=='move' then return 'Moved '..C.move(a.item,a.sources,a.dest,a.count) elseif a.kind=='craft' then return craft(a.recipe) elseif a.kind=='pulse' then pulse(a.relay,a.side,a.ticks/20) return 'Pulse complete' elseif a.kind=='set' then output(a.relay,'setOutput',a.side,a.value) return 'Output set' elseif a.kind=='delay' then sleep(a.seconds) return 'Delay complete' end error('Unknown action')
end
local function add(a) local choice=U.pick('Action',{'Run now','Enqueue'}) if choice=='Run now' then U.msg(execute(a)) elseif choice=='Enqueue' then queue[#queue+1]=a C.save('queue',queue) end end
local function transfer(collect) local k=item() if not k then return end local src if collect then src=C.names('list') else local n=inv() if not n then return end src={n} end local d=inv() if not d then return end local count=number('Amount (max 1000000)',1,1000000) if count then add({kind='move',item=k,sources=src,dest=d,count=count}) end end
local function red() local n,s=relay() if not n then return end local k=U.pick('Redstone',{'Pulse','On','Off'}) if k=='Pulse' then local t=number('Ticks',1,200) if t then add({kind='pulse',relay=n,side=s,ticks=t}) end elseif k then add({kind='set',relay=n,side=s,value=k=='On'}) end end
local function jobs() local a={} for i,j in ipairs(queue) do a[i]=i..' '..j.kind end local op=U.pick('Queue ('..#queue..')',{'Run all','Remove job','View jobs'}) if op=='Run all' then while #queue>0 do local result=execute(queue[1]) table.remove(queue,1) C.save('queue',queue) U.msg(result) end elseif op=='Remove job' then local i=U.menu('Remove',a) if i then table.remove(queue,i) C.save('queue',queue) end elseif op then U.menu('Jobs',a) end end
while true do local op=U.pick('AUTOMATION CONTROLLER',{'Move','Collect','Search','New recipe','Craft recipe','Redstone / Create control','Delay','Action queue','Peripherals','Exit'}) if not op or op=='Exit' then break end local ok,e=pcall(function()
 if op=='Move' then transfer(false) elseif op=='Collect' then transfer(true) elseif op=='Search' then local k=item() if k then local a={} for _,n in ipairs(C.names('list')) do local count=0 for _,s in pairs(C.list(n)) do if C.key(s)==k then count=count+s.count end end if count>0 then a[#a+1]=count..' '..n end end U.menu('Locations',a) end elseif op=='New recipe' then recipe() elseif op=='Craft recipe' then local a={} for i,r in ipairs(recipes) do a[i]=r.name end local i=U.menu('Recipes',a) if i then add({kind='craft',recipe=recipes[i]}) end elseif op=='Redstone / Create control' then red() elseif op=='Delay' then local n=number('Seconds',1,3600) if n then add({kind='delay',seconds=n}) end elseif op=='Action queue' then jobs() elseif op=='Peripherals' then U.menu('Peripherals',peripheral.getNames()) end end) if not ok then U.msg('ERROR: '..tostring(e)) end end
]====]
files["/startup.lua"] = [====[shell.run('/automation/main.lua')
]====]
fs.makeDir('/automation/data')
for path,content in pairs(files) do local fn,err=load(content,'@'..path) assert(fn,err) end
for path,content in pairs(files) do
 if fs.exists(path) then local backup=path..'.bak' if fs.exists(backup) then fs.delete(backup) end fs.copy(path,backup) end
 local f=assert(fs.open(path,'w')) f.write(content) f.close()
end
print('Installed. Run automation/main or reboot.')