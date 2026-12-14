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
local function relay()
 local devices=C.names('setOutput')
 table.insert(devices,1,'@local')
 local name=U.pick('Redstone device',devices)
 if not name then return end
 local choices={table.unpack(sides)}
 choices[#choices+1]='All sides'
 local side=U.pick('Side',choices)
 if side then return name,side end
end
local function output(n,m,s,v) if n=='@local' then return redstone[m](s,v) end return C.call(n,m,s,v) end
local function pulse(name,side,duration)
 local targets=side=='All sides' and sides or {side}
 local attempted={}
 local ok,err=pcall(function()
  for _,target in ipairs(targets) do
   attempted[#attempted+1]=target
   output(name,'setOutput',target,false)
  end
  sleep(0.1)
  for _,target in ipairs(targets) do output(name,'setOutput',target,true) end
  sleep(duration)
 end)
 local cleanupError
 for _,target in ipairs(attempted) do
  local cleared,reason=pcall(output,name,'setOutput',target,false)
  if not cleared then cleanupError=cleanupError or reason end
 end
 if not ok then error(err,0) end
 if cleanupError then error(cleanupError,0) end
end
local function number(s,min,max) local n=tonumber(U.ask(s)) if n and n>=min and n<=max and n%1==0 then return n end end
local editRecipe=dofile('/automation/recipe_editor.lua')
local actionEditor=dofile('/automation/action_editor.lua')
local editAction
local function recipe()
 local r=editRecipe(C,U,item,relay,number)
 if not r then return end
 recipes[#recipes+1]=r
 C.save('recipes',recipes)
 editAction({kind='craft',recipe=r})
end
local function selectRecipe()
 local labels={}
 for i,r in ipairs(recipes) do labels[i]=r.name end
 return U.menu('Recipes',labels)
end
local function craft(r)
 local excluded={} local need={} local sources={}
 local expected={} local required=0 local loaded=0
 for _,target in pairs(r.map) do
  excluded[target.name]=true
  expected[target.name]=expected[target.name] or {}
 end
 for i,v in ipairs(r.grid) do
  if v~=0 then
   local target=r.map[tostring(i)]
   local key=r.palette[v]
   assert(not expected[target.name][target.slot],'Recipe maps multiple ingredients to one slot')
   expected[target.name][target.slot]=key
   need[key]=(need[key] or 0)+1
   required=required+1
  end
 end
 for name,slots in pairs(expected) do
  for slot,stack in pairs(C.list(name)) do
   assert(slots[slot] and C.key(stack)==slots[slot] and stack.count==1,
    'Crafter does not match recipe: '..name..' slot '..slot)
   loaded=loaded+1
  end
 end
 if loaded==0 then
  local stock={} for _,n in ipairs(C.names('list')) do if not excluded[n] then sources[#sources+1]=n for _,s in pairs(C.list(n)) do local k=C.key(s) stock[k]=(stock[k] or 0)+s.count end end end
  for key,count in pairs(need) do
   if (stock[key] or 0)<count then return 'Craft skipped: missing '..C.itemLabel(key) end
  end
  for i,v in ipairs(r.grid) do if v~=0 then local m=r.map[tostring(i)] assert(C.move(r.palette[v],sources,m.name,1,m.slot)==1,'Partial fill: inspect crafter') end end
  for i,v in ipairs(r.grid) do if v~=0 then local m=r.map[tostring(i)] local s=C.list(m.name)[m.slot] assert(s and C.key(s)==r.palette[v] and s.count==1,'Verification failed') end end
 else
  assert(loaded==required,'Crafter contains an incomplete recipe')
 end
 pulse(r.relay,r.side,r.ticks/20)
 sleep((r.waitTicks or 4)/20)
 for name in pairs(excluded) do
  assert(next(C.list(name))==nil,'Crafter still contains items after pulse: '..name)
 end
 return 'Crafter empty after pulse'
end
local function execute(a)
 if a.kind=='move' then return 'Moved '..C.distribute(a.item, a.sources, a.destinations or {a.dest}, a.count) elseif a.kind=='craft' then return craft(a.recipe) elseif a.kind=='pulse' then pulse(a.relay,a.side,a.ticks/20) return 'Pulse complete' elseif a.kind=='set' then output(a.relay,'setOutput',a.side,a.value) return 'Output set' elseif a.kind=='delay' then sleep(a.seconds) return 'Delay complete' end error('Unknown action')
end
local modes = {["1::1"]=true, ["1::n"]=true, ["n::1"]=true, ["n::m"]=true}

local function copy(value)
 if type(value)~='table' then return value end
 local result={}
 for key,entry in pairs(value) do result[key]=copy(entry) end
 return result
end

editAction=function(original,index,recipeIndex)
 local draft=copy(original)
 local creating=not index and not recipeIndex
 local fields={}
 local automatic=false
 local function field(label,value,choices)
  fields[#fields+1]={label=label,value=value,choices=choices}
 end
 local function choice(label,apply) return {label=label,apply=apply} end
 local function selectValue(label,target,key,values)
  field(label,function() return tostring((target() or {})[key] or 'Select '..label) end,function()
   if not target() then return {} end
   local choices={}
   for _,value in ipairs(values()) do
    choices[#choices+1]=choice(value,function() target()[key]=value end)
   end
   return choices
  end)
 end
 local function editNumber(label,target,key,min,max,default,unlimited)
  field(label,function() return tostring((target() or {})[key] or default or 'Unlimited') end,function()
   if not target() then return {} end
   local choices={}
   for _,delta in ipairs({-10,-1,1,10}) do
    choices[#choices+1]=choice(string.format('%+d',delta),function()
     local config=target()
     config[key]=math.max(min,math.min(max,(config[key] or default or min)+delta))
    end)
   end
   choices[#choices+1]=choice('Enter value',function()
    local value=number(label,min,max)
    if value then target()[key]=value end
   end)
   if unlimited then choices[#choices+1]=choice('Unlimited',function() target()[key]=nil end) end
   return choices
  end)
 end
 local function job() return draft end
 local function recipeData() return draft.recipe end
 local function relayFields(target,allowAll)
  selectValue('Relay',target,'relay',function()
   local devices=C.names('setOutput')
   table.insert(devices,1,'@local')
   return devices
  end)
  selectValue('Side',target,'side',function()
   local choices={table.unpack(sides)}
   if allowAll() then choices[#choices+1]='All sides' end
   return choices
  end)
 end
 if draft.kind=='craft' then
  if not recipeIndex then
   field('Recipe',function() return draft.recipe and draft.recipe.name or 'Select recipe' end,function()
    local choices={}
    for _,saved in ipairs(recipes) do
     choices[#choices+1]=choice(saved.name,function() draft.recipe=copy(saved) end)
    end
    return choices
   end)
  end
  relayFields(recipeData,function() return true end)
  editNumber('Pulse ticks',recipeData,'ticks',1,200,4)
  editNumber('Check wait ticks',recipeData,'waitTicks',1,200,4)
 elseif draft.kind=='redstone' or draft.kind=='pulse' or draft.kind=='set' then
  field('Mode',function() return draft.kind=='set' and (draft.value and 'On' or 'Off') or 'Pulse' end,function()
   local choices={choice('Pulse',function() draft.kind='pulse' end)}
   for _,label in ipairs({'On','Off'}) do
    choices[#choices+1]=choice(label,function()
     draft.kind,draft.value='set',label=='On'
     if draft.side=='All sides' then draft.side=nil end
    end)
   end
   return choices
  end)
  if draft.kind=='redstone' then draft.kind='pulse' end
  draft.ticks=draft.ticks or 4
  relayFields(job,function() return draft.kind=='pulse' end)
  editNumber('Pulse ticks',job,'ticks',1,200,4)
 elseif draft.kind=='delay' then
  draft.seconds=draft.seconds or 1
  editNumber('Seconds',job,'seconds',1,3600,1)
 elseif draft.kind=='move' then
  draft.destinations=draft.destinations or {draft.dest}
  draft.sources=draft.sources or {}
  local mode=draft.mode or (#draft.sources>1 and (#draft.destinations>1 and 'n::m' or 'n::1')
   or (#draft.destinations>1 and '1::n' or '1::1'))
  automatic=mode=='n::1' and not index
  field('Item',function() return draft.label or (draft.item and C.itemLabel(draft.item)) or 'Select item' end,function()
   local choices={}
   for _,stack in ipairs(C.stock()) do
    choices[#choices+1]=choice(stack.count..' '..stack.label,function() draft.item,draft.label=stack.key,stack.label end)
   end
   return choices
  end)
  local function inventories(label,key,other,multiple)
   field(label,function()
    if key=='sources' and automatic then return 'All other inventories' end
    return #draft[key]>0 and table.concat(draft[key],', ') or 'Select inventories'
   end,function()
    local choices,selected,excluded={},{},{}
    for i,name in ipairs(draft[key]) do selected[name]=i end
    for _,name in ipairs(draft[other]) do excluded[name]=true end
    if key=='sources' and mode=='n::1' then
     choices[#choices+1]=choice('All other inventories',function() automatic=true end)
    end
    for _,name in ipairs(C.names('list')) do
     if not excluded[name] or (key=='destinations' and automatic) then
      local position=not (key=='sources' and automatic) and selected[name]
      choices[#choices+1]=choice((position and position..'. ' or '')..name,function()
       if key=='sources' and automatic then draft.sources={} automatic=false end
       if position then table.remove(draft[key],position)
       elseif multiple then table.insert(draft[key],name)
       else draft[key]={name} end
      end)
     end
    end
    return choices
   end)
  end
  inventories('Destination','destinations','sources',mode=='1::n' or mode=='n::m')
  inventories('Source','sources','destinations',mode=='n::m' or mode=='n::1')
  editNumber('Amount',job,'count',1,2147483647,nil,true)
 else
  U.msg('Unknown action')
  return
 end
 local title=index and ('Edit job '..index) or (recipeIndex and 'Edit recipe relay' or 'New action')
 actionEditor(U,title,fields,function(command)
  local config=draft.kind=='craft' and draft.recipe or draft
  if draft.kind=='craft' and not draft.recipe then return 'Select a recipe' end
  if (draft.kind=='craft' or draft.kind=='pulse' or draft.kind=='set') and (not config.relay or not config.side) then
   return 'Select a relay and side'
  end
  if draft.kind=='move' then
   if automatic then
    draft.sources={}
    local excluded={}
    for _,name in ipairs(draft.destinations) do excluded[name]=true end
    for _,name in ipairs(C.names('list')) do
     if not excluded[name] then draft.sources[#draft.sources+1]=name end
    end
   end
   if not draft.item or #draft.sources==0 or #draft.destinations==0 then return 'Select item, source and destination' end
  end
  if recipeIndex then
   recipes[recipeIndex]=draft.recipe
   C.save('recipes',recipes)
  elseif command=='run' then U.msg(execute(draft))
  else
   queue[index or #queue+1]=draft
   C.save('queue',queue)
  end
 end,creating)
end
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
 local op=U.pick("Queue", {"Edit job","Set next job","Save queue as","Load saved queue","Remove job"})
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
 if op=="Edit job" then editAction(queue[i],i) return end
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
 if op=='Edit marked job' then editAction(queue[state.position],state.position) return end
 if op=='Start queue' then runQueue() return end
 if modes[op] then editAction({kind='move',mode=op}) elseif op=='Search' then local k=item() if k then local a={} for _,n in ipairs(C.names('list')) do local count=0 for _,s in pairs(C.list(n)) do if C.key(s)==k then count=count+s.count end end if count>0 then a[#a+1]=count..' '..n end end U.menu('Locations',a) end elseif op=='New recipe' then recipe() elseif op=='Craft recipe' then editAction({kind='craft'}) elseif op=='Edit recipe relay' then local i=selectRecipe() if i then editAction({kind='craft',recipe=recipes[i]},nil,i) end elseif op=='Redstone / Create control' then editAction({kind='redstone'}) elseif op=='Delay' then editAction({kind='delay'}) elseif op=='Action queue' then jobs() elseif op=='Peripherals' then U.menu('Peripherals',peripheral.getNames()) end end) if not ok then U.msg('ERROR: '..tostring(e)) end end
