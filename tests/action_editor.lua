local editor=dofile('src/automation/action_editor.lua')
local events={}
local function feed(values) events=values end
os.pullEvent=function()
 local event=assert(table.remove(events,1),'Editor did not exit')
 return table.unpack(event)
end
term={getSize=function() return 39,6 end, clear=function() end,
 setBackgroundColor=function() end,setTextColor=function() end,
 setCursorPos=function(x,y) assert(x>=1 and x<=39 and y>=1 and y<=6) end,write=function() end}
colors={white=1,black=2}
keys={}
for _,key in ipairs({'escape','backspace','f2','f3','left','right','enter','up','down','pageUp','pageDown'}) do keys[key]=key end
local function key(name) return {'key',name} end
local selected,committed
local fields={}
for i=1,6 do
 fields[i]={label='Field '..i,value=function() return 'Value' end,choices=function()
  local choices={}
  for j=1,8 do choices[j]={label='Choice '..j,apply=function() selected={i,j} end} end
  return choices
 end}
end
local function commit(command) committed=command end
feed({key('pageDown'),key('right'),key('pageDown'),key('enter'),key('f2')})
editor({},'Edit',fields,commit,false)
assert(selected[1]==4 and selected[2]==4 and committed=='save')
feed({{'monitor_touch','left',3,2},{'monitor_touch','left',20,2},{'monitor_touch','left',20,5},{'monitor_touch','left',20,6}})
editor({monitor='left'},'New',fields,commit,true)
assert(selected[1]==4 and selected[2]==4 and committed=='run')
committed=nil
feed({{'mouse_scroll',1,2,3},{'mouse_scroll',1,20,3},key('enter'),key('escape')})
editor({},'Edit',fields,commit,false)
assert(selected[1]==2 and selected[2]==2 and committed==nil)

-- Exercise the normal dashboard-to-controller entry points with an editor driver.
local recipe={name='Iron',relay='old',side='front',ticks=4,grid={1},palette={'iron'},
 map={['1']={name='crafter',slot=1}}}
local original={kind='craft',recipe=recipe}
local legacy={kind='move',item='iron',sources={'source'},dest='output'}
local queue={original,legacy}
local saves,errors={},{}
local C={
 load=function(name) return name=='queue' and queue or name=='recipes' and {recipe} or {} end,
 save=function(name,value) saves[#saves+1]={name,value} end,
 names=function(method)
  return method=='setOutput' and {'relay'} or {'source','output','extra','crafter'}
 end,
 stock=function() return {{key='iron',label='Iron',count=5}} end,
 itemLabel=function() return 'Iron' end,
}
local U={msg=function(message) errors[#errors+1]=message end}
local actions={'Edit marked job','Edit marked job','Craft recipe','1::n','n::1','Redstone / Create control','Delay','Exit'}
local positions={1,2}
local function dashboard(_,state)
 state.position=table.remove(positions,1) or state.position
 return table.remove(actions,1)
end
local function choose(fields,label,value)
 for _,field in ipairs(fields) do
  if field.label==label then
   for _,option in ipairs(field.choices()) do
    if option.label==value then option.apply() return end
   end
  end
 end
 error('No choice '..label..' / '..value)
end
local visits=0
local function drive(_,title,fields,save,creating)
 visits=visits+1
 if visits==1 then
  assert(title=='Edit job 1' and not creating)
  choose(fields,'Relay','relay')
  choose(fields,'Side','All sides')
  choose(fields,'Check wait ticks','+1')
 elseif visits==2 then
  assert(title=='Edit job 2' and not creating)
  choose(fields,'Destination','extra')
  return -- Cancel must leave the legacy job intact.
 elseif visits==3 then
  assert(creating and save('save')=='Select a recipe')
  choose(fields,'Recipe','Iron')
 elseif visits==4 or visits==5 then
  choose(fields,'Item','5 Iron')
  choose(fields,'Destination','output')
  if visits==4 then
   choose(fields,'Destination','extra')
   choose(fields,'Source','source')
  end
 elseif visits==6 then
  choose(fields,'Mode','On')
  choose(fields,'Relay','relay')
  choose(fields,'Side','front')
 elseif visits==7 then choose(fields,'Seconds','+1') end
 assert(save('save')==nil)
end
local files={core=C,ui=U,dashboard=dashboard,action_editor=drive,recipe_editor=function() end}
local env=setmetatable({dofile=function(path) return assert(files[path:match('([^/]+)%.lua$')]) end},{__index=_G})
assert(loadfile('src/automation/main.lua','t',env))()
assert(#errors==0 and #saves==6 and #queue==7)
assert(original.recipe==recipe and recipe.side=='front' and recipe.waitTicks==nil)
assert(queue[1].recipe.side=='All sides' and queue[1].recipe.waitTicks==5)
assert(queue[2]==legacy and legacy.dest=='output' and not legacy.destinations)
assert(queue[3].recipe~=recipe and queue[3].recipe.relay=='old')
assert(table.concat(queue[4].destinations,',')=='output,extra' and queue[4].sources[1]=='source')
assert(table.concat(queue[5].sources,',')=='source,extra,crafter')
assert(queue[6].kind=='set' and queue[6].value and queue[6].side=='front')
assert(queue[7].kind=='delay' and queue[7].seconds==2)
print('Action editor: scrolling, touch, keyboard, creation, in-place updates and cancel passed')

-- Run the queue worker with a preloaded crafter, then simulate both check outcomes.
for _,empties in ipairs({true,false}) do
 local craft=queue[1]
 local inventory={[1]={key='iron',count=1}}
 local jobs={{kind='craft',recipe=craft.recipe},{kind='delay',seconds=3}}
 local phase,sides,report=0,{},nil
 local entered=false
 local runtime={
  load=function(name) return name=='queue' and jobs or {} end,
  list=function(name) assert(name=='crafter') return inventory end,
  key=function(stack) return stack.key end,
  call=function(name,method,side,high)
   assert(name=='relay' and method=='setOutput')
   if phase==0 or phase==2 then assert(not high)
   else assert(phase==1 and high) sides[side]=true end
  end,
 }
 local runtimeFiles={core=runtime,ui={msg=function(message) report=message end},
  recipe_editor=function() end,action_editor=drive,
  dashboard=function(_,state)
   if not entered then entered=true return 'Start queue' end
   assert(state.position==(empties and 2 or 1))
   return 'Exit'
  end,
 }
 local nextRan=false
 local runtimeEnv=setmetatable({
  dofile=function(path) return assert(runtimeFiles[path:match('([^/]+)%.lua$')]) end,
  os={queueEvent=function(name) assert(name=='queue_progress') end},
  parallel={waitForAny=function(worker) worker() end},
  sleep=function(duration)
   if phase==0 then assert(duration==0.1) phase=1
   elseif phase==1 then assert(duration==0.2) phase=2
   elseif phase==2 then
    assert(duration==0.25) phase=3
    if empties then inventory={} end
   elseif duration==3 then
    nextRan=true
    error('Test worker stop')
   else assert(duration==0) end
  end,
 },{__index=_G})
 assert(loadfile('src/automation/main.lua','t',runtimeEnv))()
 for _,side in ipairs({'top','bottom','left','right','front','back'}) do assert(sides[side]) end
 assert(phase==3 and nextRan==empties)
 assert(report:find(empties and 'Test worker stop' or 'Crafter still contains items',1,true))
end
print('Craft queue: all sides, check delay, advancement and failure position passed')
