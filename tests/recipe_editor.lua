-- Run from the repository root with lua tests/recipe_editor.lua.
local edit=dofile('src/automation/recipe_editor.lua')
local C=dofile('src/automation/core.lua')
local disk={}
C.load=function(name) return disk[name] or {} end
C.save=function(name,value) disk[name]=value end
C.names=function() return {'crafter'} end
C.call=function() return 1 end
C.list=function() return {{name='minecraft:iron_ingot'}} end

term={getSize=function() return 30,12 end}
for _,method in ipairs({'clear','setCursorPos','write','setTextColor','setBackgroundColor'}) do
 term[method]=function() end
end
colors={white=1,black=2}
keys={m=1,enter=2,right=3,z=4,w=5}
local function run(events,choices,inputs)
 local U={monitor='left',msg=function() end}
 os.pullEvent=function()
  local event=assert(table.remove(events,1),'unexpected event request')
  return (table.unpack or unpack)(event)
 end
 U.pick=function(_,options)
  local answer=assert(table.remove(choices,1),'unexpected picker')
  for _,option in ipairs(options) do if answer==option then return answer end end
  error('Missing option '..answer)
 end
 U.menu=function(_,options)
  assert(options[1]=='Weiter' and options[2]=='1 x Iron Ingot')
  return 1
 end
 U.ask=function() return assert(table.remove(inputs,1)) end
 local result=edit(C,U,function() return 'minecraft:iron_ingot|','Iron Ingot' end,
  function() return '@local','top' end,function() return 4 end)
 assert(#choices==0 and #events==0 and #inputs==0)
 return result
end
local menu={'key',keys.m}
local first=run({{'monitor_touch','left',1,2},{'key',keys.right},{'key',keys.enter},
 menu,{'key',keys.enter},{'monitor_touch','left',12,1}},
 {'Radierer','Felder einzeln zuordnen','crafter','Zuordnung merken'},{'Iron','Workshop'})
assert(first.grid[1]==1 and first.grid[2]==0 and first.map['1'].slot==1)
local second=run({menu,{'key',keys.w}},{'Gespeicherte Maschine','Workshop','Zutaten aus Maschine lesen',
 'Read slots'},{'Imported'})
assert(second.grid[1]==1 and second.palette[1]==first.palette[1])
assert(second.ticks==4 and second.relay=='@local' and second.side=='top')
C.call=function() return 9 end
local vanilla=run({{'monitor_touch','left',13,4},{'key',keys.w}},
 {'Neue Maschine','Vanilla-Crafter (3x3)','crafter','Nur Rezept speichern'},{'Vanilla'})
assert(vanilla.grid[9]==1)
for cell=1,9 do
 local target=vanilla.map[tostring(cell)]
 assert(target.name=='crafter' and target.slot==cell)
end
print('Recipe editor: touch, keyboard, eraser, preview, setup reuse and import passed')
