local U={}
function U.menu(title,items,marked,start)
 if #items==0 then return nil end local i=start or 1
 while true do local w,h=term.getSize() term.clear() term.setCursorPos(1,1) print(title:sub(1,w)) local first=math.max(1,i-h+3)
 for j=first,math.min(#items,first+h-3) do
  term.setCursorPos(1,j-first+2)
  local rank=marked and marked[items[j]]
  if term.isColor() then
   term.setTextColor(rank and colors.lime or (j==i and colors.yellow or colors.white))
  end
  local prefix=(j==i and "> " or "  ")..(rank and "["..rank.."] " or "")
  term.write((prefix..tostring(items[j])):sub(1,w))
  term.setTextColor(colors.white)
 end
 term.setCursorPos(1,h) term.write(('Tap title: back / here: page'):sub(1,w))
 local event,k,x,y=os.pullEvent()
 local tap=(event=='mouse_click' and k==1 and not U.monitor) or (event=='monitor_touch' and k==U.monitor)
 if tap then
  if y==1 then return nil end
  if y==h then i=i==#items and 1 or math.min(#items,i+math.max(1,h-2))
  elseif y>=2 and first+y-2<=#items then return first+y-2 end
 elseif event=='key' then if k==keys.up then i=math.max(1,i-1) elseif k==keys.down then i=math.min(#items,i+1) elseif k==keys.enter then return i elseif k==keys.backspace or k==keys.q then return nil end end end
end
function U.pick(title,a) local i=U.menu(title,a) return i and a[i] end
function U.ask(s) term.clear() term.setCursorPos(1,1) print(s) return read() end
function U.msg(s)
 term.clear() term.setCursorPos(1,1) print(tostring(s)) print('Press a key or tap')
 while true do
  local event,source=os.pullEvent()
  if event=='key' or (event=='monitor_touch' and source==U.monitor)
   or (event=='mouse_click' and source==1 and not U.monitor) then return end
 end
end
return U
