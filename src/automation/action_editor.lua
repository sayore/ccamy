-- Fields supply a label, a displayed value, and choices for the right pane.
return function(U, title, fields, commit, creating)
 local field, option, left, right, focus = 1, 1, 1, 1, false
 local function selectField(index)
  field, option, right, focus = index, 1, 1, false
 end
 local function activate(choice)
  if choice then choice.apply() end
 end
 while true do
  local w,h=term.getSize()
  local split=math.min(18,math.floor(w/2))
  local rows=math.max(1,h-3)
  local current=fields[field]
  local choices=current.choices()
  option=math.max(1,math.min(option,#choices))
  left=math.min(left,field)
  left=math.max(left,field-rows+1)
  right=math.min(right,option)
  right=math.max(right,option-rows+1)
  local function draw(x,y,value,width,selected)
   term.setBackgroundColor(selected and colors.white or colors.black)
   term.setTextColor(selected and colors.black or colors.white)
   term.setCursorPos(x,y)
   term.write(tostring(value):sub(1,width))
  end
  term.setBackgroundColor(colors.black)
  term.clear()
  draw(1,1,title,w)
  draw(1,2,'Field v',split-1)
  draw(split+1,2,current.value()..' v',w-split)
  for row=1,rows do
   local i,j=left+row-1,right+row-1
   if fields[i] then draw(1,row+2,fields[i].label,split-1,i==field) end
   if choices[j] then draw(split+1,row+2,choices[j].label,w-split,focus and j==option) end
  end
  local save=creating and 'Enqueue' or 'Save'
  draw(1,h,save..(U.monitor and '' or ' F2'),split-1)
  draw(split+1,h,creating and (U.monitor and 'Run | Cancel' or 'Run | Cancel F3') or 'Cancel',w-split)
  local event,key,x,y=os.pullEvent()
  local tap=(event=='mouse_click' and key==1 and not U.monitor)
    or (event=='monitor_touch' and key==U.monitor)
  local command
  if tap and y==h then
   if x<=split then command='save'
   elseif creating and x<=split+5 then command='run'
   else return end
  elseif tap and y>=3 and y<h then
   if x<=split and fields[left+y-3] then selectField(left+y-3)
   elseif x>split and choices[right+y-3] then
    option,focus=right+y-3,true
    activate(choices[option])
   end
  elseif tap and y==2 then
   if x<=split then selectField(field==#fields and 1 or math.min(#fields,field+rows))
   elseif #choices>0 then option,focus=option==#choices and 1 or math.min(#choices,option+rows),true end
  elseif event=='mouse_scroll' and not U.monitor and y>=2 and y<h then
   if x<=split then selectField(math.max(1,math.min(#fields,field+key)))
   elseif #choices>0 then option,focus=math.max(1,math.min(#choices,option+key)),true end
  elseif event=='key' then
   if key==keys.escape or key==keys.backspace then return
   elseif key==keys.f2 then command='save'
   elseif key==keys.f3 and creating then command='run'
   elseif key==keys.right or key==keys.left then focus=key==keys.right
   elseif key==keys.enter then
    if focus then activate(choices[option]) else focus=true end
   elseif key==keys.up or key==keys.down or key==keys.pageUp or key==keys.pageDown then
    local delta=({[keys.up]=-1,[keys.down]=1,[keys.pageUp]=-rows,[keys.pageDown]=rows})[key]
    if focus then option=math.max(1,math.min(#choices,option+delta))
    else selectField(math.max(1,math.min(#fields,field+delta))) end
   end
  end
  if command then
   local message=commit(command)
   if not message then return end
   U.msg(message)
  end
 end
end
