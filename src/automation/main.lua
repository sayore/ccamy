local C=dofile('/automation/core.lua') local U=dofile('/automation/ui.lua')
local dashboard=dofile('/automation/dashboard.lua')
local recipes=C.load('recipes') local queue=C.load('queue')
local state={position=1,running=false,stopping=false}
local monitorName = ...
if monitorName then
 local screen = assert(peripheral.wrap(monitorName), "Monitor unavailable")
 assert(peripheral.getType(monitorName)=="monitor", "Expected a monitor name")
 term.redirect(screen)
 state.monitor, U.monitor = monitorName, monitorName
end
local sides={'top','bottom','left','right','front','back'}
local function item() local a=C.stock() local labels={} for i,s in ipairs(a) do labels[i]=s.count..' '..s.label end local i=U.menu('Select item',labels) if i then return a[i].key, a[i].label end end
local function inv() return U.pick('Inventory',C.names('list')) end
local function relay() local a=C.names('setOutput') table.insert(a,1,'@local') local n=U.pick('Redstone device',a) if not n then return end local s=U.pick('Side',sides) if s then return n,s end end
local function output(n,m,s,v) if n=='@local' then return redstone[m](s,v) end return C.call(n,m,s,v) end
local function pulse(n,s,t) output(n,'setOutput',s,true) local ok,e=pcall(sleep,t) output(n,'setOutput',s,false) if not ok then error(e) end end
local function number(s,min,max) local n=tonumber(U.ask(s)) if n and n>=min and n<=max and n%1==0 then return n end end
local editRecipe=dofile('/automation/recipe_editor.lua')
local function recipe()
 local r=editRecipe(C,U,item,relay,number)
 if not r then return end
 recipes[#recipes+1]=r
 C.save('recipes',recipes)
 if U.pick('Recipe saved',{'Done','Enqueue'})=='Enqueue' then
  queue[#queue+1]={kind='craft',recipe=r}
  C.save('queue',queue)
 end
end
local function craft(r)
 local excluded={} local need={} local sources={}
 for _,target in pairs(r.map) do
  if not excluded[target.name] then
   assert(next(C.list(target.name))==nil,'Crafter not empty: '..target.name)
   excluded[target.name]=true
  end
 end
 for _,v in ipairs(r.grid) do
  if v~=0 then need[r.palette[v]]=(need[r.palette[v]] or 0)+1 end
 end
 local stock={} for _,n in ipairs(C.names('list')) do if not excluded[n] then sources[#sources+1]=n for _,s in pairs(C.list(n)) do local k=C.key(s) stock[k]=(stock[k] or 0)+s.count end end end
 for key,count in pairs(need) do
  if (stock[key] or 0)<count then return 'Craft skipped: missing '..C.itemLabel(key) end
 end
 for i,v in ipairs(r.grid) do if v~=0 then local m=r.map[tostring(i)] assert(C.move(r.palette[v],sources,m.name,1,m.slot)==1,'Partial fill: inspect crafter') end end
 for i,v in ipairs(r.grid) do if v~=0 then local m=r.map[tostring(i)] local s=C.list(m.name)[m.slot] assert(s and C.key(s)==r.palette[v] and s.count==1,'Verification failed') end end
 pulse(r.relay,r.side,r.ticks/20) return 'Pulse sent; output not verified'
end
local function execute(a)
 if a.kind=='move' then return 'Moved '..C.distribute(a.item, a.sources, a.destinations or {a.dest}, a.count) elseif a.kind=='craft' then return craft(a.recipe) elseif a.kind=='pulse' then pulse(a.relay,a.side,a.ticks/20) return 'Pulse complete' elseif a.kind=='set' then output(a.relay,'setOutput',a.side,a.value) return 'Output set' elseif a.kind=='delay' then sleep(a.seconds) return 'Delay complete' end error('Unknown action')
end
local function add(a) local choice=U.pick('Action',{'Run now','Enqueue'}) if choice=='Run now' then U.msg(execute(a)) elseif choice=='Enqueue' then queue[#queue+1]=a C.save('queue',queue) end end
local modes = {["1::1"]=true, ["1::n"]=true, ["n::1"]=true, ["n::m"]=true}

local function selectInventories(title, available, multiple)
 local selected, marked, options = {}, {}, {}
 for i,name in ipairs(available) do options[i]=name end
 if #options==0 then return end
 if multiple then options[#options+1]="Done" end
 local cursor=1
 while true do
  cursor=U.menu(title,options,marked,cursor)
  if not cursor then return end
  if multiple and cursor==#options then
   if #selected>0 then break end
  else
   local name=options[cursor]
   if marked[name] then
    table.remove(selected,marked[name])
    marked[name]=nil
    for i,value in ipairs(selected) do marked[value]=i end
   else
    selected[#selected+1]=name
    marked[name]=#selected
   end
   if not multiple then break end
  end
 end
 for i=#available,1,-1 do
  if marked[available[i]] then table.remove(available,i) end
 end
 return selected
end

local function transfer(mode)
 local key, label = item()
 if not key then return end
 local available = C.names('list')
 local destinations = selectInventories("Destination (fill order)", available, mode == "1::n" or mode == "n::m")
 if not destinations or #destinations == 0 then return end
 if #available == 0 then U.msg("No source inventories left") return end
 local sources
 if mode == "n::1" then
  sources = available
 else
  sources = selectInventories("Source", available, mode == "n::m")
 end
 if not sources then return end
 local limited = U.pick("Limit total to 64 items?", {"No", "Yes"})
 if limited then
  add({kind="move", item=key, label=label, sources=sources, destinations=destinations, count=limited=="Yes" and 64 or nil})
 end
end
local function red() local n,s=relay() if not n then return end local k=U.pick('Redstone',{'Pulse','On','Off'}) if k=='Pulse' then local t=number('Ticks',1,200) if t then add({kind='pulse',relay=n,side=s,ticks=t}) end elseif k then add({kind='set',relay=n,side=s,value=k=='On'}) end end
local function removeJob(i)
 table.remove(queue,i)
 if i<state.position then state.position=state.position-1 end
 state.position=math.max(1,math.min(state.position,#queue))
 C.save('queue',queue)
end
local function jobs()
 local labels={}
 for i,job in ipairs(queue) do
  labels[i]=(i==state.position and "> " or "  ")..i.." "..job.kind
 end
 local op=U.pick("Queue", {"Set next job","Save queue as","Load saved queue","Remove job"})
 if not op then return end
 if op=="Save queue as" then
  local name=U.ask("Queue name"):match("^%s*(.-)%s*$")
  if name=="" then return end
  local saved=C.load("saved-queues")
  if saved[name] and U.pick("Replace "..name.."?", {"Cancel","Replace"})~="Replace" then return end
  saved[name]=queue
  C.save("saved-queues",saved)
  U.msg("Saved "..name)
  return
 end
 if op=="Load saved queue" then
  local saved=C.load("saved-queues")
  local names={}
  for name in pairs(saved) do names[#names+1]=name end
  table.sort(names)
  if #names==0 then U.msg("No saved queues") return end
  local name=U.pick("Load queue",names)
  if not name then return end
  if #queue>0 and U.pick("Replace current queue?", {"Cancel","Load"})~="Load" then return end
  C.save("queue",saved[name])
  queue=saved[name]
  state.position=1
  return
 end
 local i=U.menu(op,labels)
 if not i then return end
 if op=="Set next job" then state.position=i return end
 removeJob(i)
end

local function runQueue()
 if #queue==0 then U.msg('Queue empty') return end
 state.running,state.stopping=true,false
 local function worker()
  while not state.stopping and queue[state.position] do
   execute(queue[state.position])
   state.position=state.position % #queue + 1
   os.queueEvent('queue_progress')
   sleep(0)
  end
 end
 local function controls()
  dashboard(queue,state)
  state.stopping=true
  while true do dashboard(queue,state) end
 end
 local ok,err=pcall(parallel.waitForAny,worker,controls)
 state.running,state.stopping=false,false
 if state.position>#queue then state.position=1 end
 if not ok then error(err,0) end
end
while true do local op=dashboard(queue,state) if not op or op=='Exit' then break end local ok,e=pcall(function()
 if op=='Remove marked job' then removeJob(state.position) return end
 if op=='Start queue' then runQueue() return end
 if modes[op] then transfer(op) elseif op=='Search' then local k=item() if k then local a={} for _,n in ipairs(C.names('list')) do local count=0 for _,s in pairs(C.list(n)) do if C.key(s)==k then count=count+s.count end end if count>0 then a[#a+1]=count..' '..n end end U.menu('Locations',a) end elseif op=='New recipe' then recipe() elseif op=='Craft recipe' then local a={} for i,r in ipairs(recipes) do a[i]=r.name end local i=U.menu('Recipes',a) if i then add({kind='craft',recipe=recipes[i]}) end elseif op=='Redstone / Create control' then red() elseif op=='Delay' then local n=number('Seconds',1,3600) if n then add({kind='delay',seconds=n}) end elseif op=='Action queue' then jobs() elseif op=='Peripherals' then U.menu('Peripherals',peripheral.getNames()) end end) if not ok then U.msg('ERROR: '..tostring(e)) end end
