-- Returns a recipe snapshot. The controller owns recipe and queue persistence.
return function(C, U, pickItem, pickRelay, number)
 local setups = C.load("crafter-setups")
 local r = {w=3, h=3, palette={}, labels={}, grid={}, map={}}
 local active, x, y = nil, 1, 1
 local setupName
 local function resize(w,h)
  local grid={}
  for row=1,h do
   for col=1,w do
    grid[#grid+1]=(col<=r.w and row<=r.h and r.grid[(row-1)*r.w+col]) or 0
   end
  end
  r.grid,r.w,r.h=grid,w,h
  x,y=math.min(x,w),math.min(y,h)
 end
 resize(3,3)

 local function ingredient(key,label)
  for i,value in ipairs(r.palette) do if key==value then return i end end
  table.insert(r.palette,key)
  table.insert(r.labels,label or C.itemLabel(key))
  return #r.palette
 end

 local function chooseSetup()
  local names={}
  for name in pairs(setups) do table.insert(names,name) end
  table.sort(names)
  if #names==0 then U.msg("No saved setups yet") return end
  local name=U.pick("Welche Maschine?",names)
  if not name then return end
  local s=setups[name]
  if (s.w<r.w or s.h<r.h) and U.pick("Crop grid to setup?",{"Cancel","Crop"})~="Crop" then return end
  resize(s.w,s.h)
  setupName=name
  r.map={}
  for cell,target in pairs(s.map) do r.map[cell]=target end
  r.relay,r.side,r.ticks=s.relay,s.side,s.ticks
 end

 local function mapCell(i)
  local row,col=math.floor((i-1)/r.w)+1,(i-1)%r.w+1
  local devices=C.names("list")
  if #devices==0 then U.msg("Kein Inventar angeschlossen") return end
  local name=U.pick("Zeile "..row..", Spalte "..col..": Crafter?",devices)
  if not name then return end
  local size=C.call(name,"size")
  local slot=1
  if size>1 then slot=number("In welches Fach? (1-"..size..")",1,size) end
  if not slot then return end
  for _,target in pairs(r.map) do
   if target.name==name and target.slot==slot then U.msg("Slot already mapped") return end
  end
  r.map[tostring(i)]={name=name,slot=slot}
  return true
 end

 local function readSetup()
  if not next(r.map) then U.msg("Choose a mapped setup first") return end
  if U.pick("Replace grid from mapped slots?",{"Cancel","Read slots"})~="Read slots" then return end
  local grid={}
  for i=1,r.w*r.h do
   local target=r.map[tostring(i)]
   local stack=target and C.list(target.name)[target.slot]
   grid[i]=stack and ingredient(C.key(stack),C.itemLabel(C.key(stack))) or 0
  end
  r.grid=grid
 end

 local function finish()
  local totals={}
  for _,v in ipairs(r.grid) do if v~=0 then totals[v]=(totals[v] or 0)+1 end end
  if not next(totals) then U.msg("Tippe erst ein Feld an und waehle eine Zutat.") return end
  local preview={}
  for i,label in ipairs(r.labels) do
   if totals[i] then preview[#preview+1]=totals[i].." x "..label end
  end
  table.insert(preview,1,"Weiter")
  if U.menu("Zutaten pruefen",preview)~=1 then return end
  local changed=false
  if not next(r.map) and r.w<=3 and r.h<=3 then
   local mode=U.pick("Welche Maschine benutzt du?",{"Vanilla-Crafter (3x3)","Felder einzeln zuordnen"})
   if not mode then return end
   if mode=="Vanilla-Crafter (3x3)" then
    local devices=C.names("list")
    if #devices==0 then U.msg("Kein Inventar angeschlossen") return end
    local name=U.pick("Vanilla-Crafter auswaehlen",devices)
    if not name then return end
    if C.call(name,"size")~=9 then U.msg("Der Vanilla-Crafter braucht 9 Slots.") return end
    for cell=1,r.w*r.h do
     local row=math.floor((cell-1)/r.w)
     local col=(cell-1)%r.w
     r.map[tostring(cell)]={name=name,slot=row*3+col+1}
    end
    changed=true
   end
  end
  for i,v in ipairs(r.grid) do
   if v~=0 and not r.map[tostring(i)] then
    x,y=(i-1)%r.w+1,math.floor((i-1)/r.w)+1
    if not changed then U.msg("Welcher Crafter gehoert zu welchem Feld?\n\nZeile: von oben nach unten.\nSpalte: von links nach rechts.") end
    if not mapCell(i) then return end
    setupName=nil
    changed=true
   end
  end
  if not r.relay then
   U.msg("Welcher Redstone-Ausgang startet deine Maschine?")
   local relay,side=pickRelay()
   if not relay then return end
   local ticks=number("Pulse ticks (1-200)",1,200)
   if not ticks then return end
   r.relay,r.side,r.ticks=relay,side,ticks
  end
  local name=U.ask("Wie heisst das Rezept?")
  if not name:match("%S") then return end
  if changed or not setupName then
   if U.pick("Maschine wiederverwenden?",{"Zuordnung merken","Nur Rezept speichern"})=="Zuordnung merken" then
    local title=U.ask("Name der Maschine (z.B. Werkbank)")
    if not title:match("%S") then return end
    if setups[title] and U.pick("Replace "..title.."?",{"Cancel","Replace"})~="Replace" then return end
    setups[title]={w=r.w,h=r.h,map=r.map,relay=r.relay,side=r.side,ticks=r.ticks}
    C.save("crafter-setups",setups)
   end
  end
  r.name=name
  return r
 end

 if next(setups) then
  local mode=U.pick("Wo wird das Rezept gebaut?",{"Gespeicherte Maschine","Neue Maschine"})
  if not mode then return end
  if mode=="Gespeicherte Maschine" then
   chooseSetup()
   if not setupName then return end
  end
 end
 local function paint()
  if active==nil then
   local k,label=pickItem()
   if not k then return end
   active=ingredient(k,label)
  end
  r.grid[(y-1)*r.w+x]=active
 end

 while true do
  local w,h=term.getSize()
  local cw=math.max(1,math.min(6,math.floor(w/r.w)))
  local cols=math.max(1,math.floor(w/cw))
  local left=math.max(1,x-cols+1)
  local top=math.max(1,y-math.max(1,h-3)+1)
  local function draw(col,row,text)
   if col<=w and row>=1 and row<=h then
    term.setCursorPos(col,row)
    term.write(text:sub(1,w-col+1))
   end
  end
  term.clear()
  draw(1,1,"[Zutat] [Weiter] [Mehr]")
  for row=top,math.min(r.h,top+h-4) do
   for col=left,math.min(r.w,left+cols-1) do
    local v=r.grid[(row-1)*r.w+col]
    if col==x and row==y then term.setBackgroundColor(colors.white) term.setTextColor(colors.black) end
    draw((col-left)*cw+1,row-top+2,(r.labels[v] or "."):sub(1,math.max(1,cw-1)))
    term.setBackgroundColor(colors.black)
    term.setTextColor(colors.white)
   end
  end
  draw(1,h-1,active==nil and "Tippe ein Feld: Zutat waehlen" or ("Feld belegen: "..(r.labels[active] or "Radierer")))
  draw(1,h,"Z: Zutat  W: Weiter  M: Mehr")
  local event,key,px,py=os.pullEvent()
  local tap=(event=="mouse_click" and key==1 and not U.monitor) or (event=="monitor_touch" and key==U.monitor)
  local op
  if tap and py==1 then
   if px<=7 then op="Ingredient" elseif px>=9 and px<=16 then op="Preview and save" elseif px>=18 and px<=23 then op="More" end
  elseif event=="key" then
   if key==keys.z then op="Ingredient" elseif key==keys.w then op="Preview and save" elseif key==keys.m then op="More" end
  end
  if op=="More" then
   op=U.pick("Weitere Werkzeuge",{"Radierer","Maschine wechseln","Feld zuordnen","Zutaten aus Maschine lesen","Groesse aendern","Verwerfen"})
  end
  if op then
   if op=="Ingredient" then
    local k,label=pickItem()
    if k then active=ingredient(k,label) end
   elseif op=="Radierer" then active=0
   elseif op=="Maschine wechseln" then chooseSetup()
   elseif op=="Feld zuordnen" then
    local i=(y-1)*r.w+x
    if r.map[tostring(i)] then U.msg("Cell already mapped")
    elseif mapCell(i) then setupName=nil end
   elseif op=="Zutaten aus Maschine lesen" then readSetup()
   elseif op=="Groesse aendern" then
    local width=number("Width (1-9)",1,9)
    local height=width and number("Height (1-9)",1,9)
    if height and (width~=r.w or height~=r.h) and U.pick("Resize and reset mapping?",{"Cancel","Resize"})=="Resize" then
     resize(width,height)
     setupName,r.map,r.relay=nil,{},nil
    end
   elseif op=="Preview and save" then
    local result=finish()
    if result then return result end
   elseif op=="Verwerfen" then return end
  elseif tap and py>=2 and py<=h-2 then
   local col,row=left+math.floor((px-1)/cw),top+py-2
   if col<=r.w and row<=r.h then
    x,y=col,row
    paint()
   end
  elseif event=="key" then
   if key==keys.left then x=math.max(1,x-1)
   elseif key==keys.right then x=math.min(r.w,x+1)
   elseif key==keys.up then y=math.max(1,y-1)
   elseif key==keys.down then y=math.min(r.h,y+1)
   elseif key==keys.enter then paint() end
  end
 end
end
