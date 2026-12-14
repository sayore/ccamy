local C=dofile('/automation/core.lua')
local actions = {
  {"1::1", "1::1", "Move between two inventories."}, {"1::n", "1::n", "Fill destinations in order."}, {"n::1", "n::1", "Collect into one destination."}, {"n::m", "n::m", "Move between selected inventories."}, {"Search", "FIND", "Find inventories holding an item."},
  {"New recipe", "NEW", "Record a crafting recipe."}, {"Craft recipe", "CRFT", "Run or queue a saved recipe."},
  {"Edit recipe relay", "RELY", "Change a saved recipe’s redstone output."},
  {"Redstone / Create control", "CTRL", "Set or pulse a redstone output."}, {"Delay", "WAIT", "Wait a number of seconds."},
  {"Start queue", "RUN", "Run from the marked job."}, {"Action queue", "JOBS", "Select or remove a job."}, {"Peripherals", "DEVS", "List connected devices."}, {"Exit", "EXIT", "Close the controller."},
}

local function matches(name, query)
  name = name:lower()
  local pos = 0
  for ch in query:lower():gmatch(".") do
    pos = name:find(ch, pos + 1, true)
    if not pos then return false end
  end
  return true
end

local function shortLocation(name)
  local namespace, block, suffix = name:match("^([%w_]+):([%w_]+)_([%w]+)$")
  if not namespace then return name end
  local initials = {}
  for word in block:gmatch("[^_]+") do initials[#initials+1]=word:sub(1,1) end
  return namespace:sub(1,1)..table.concat(initials)..suffix
end

local function describe(job)
  if job.kind == "move" then
    local targets = {}
    for i,name in ipairs(job.destinations or {job.dest}) do targets[i]=shortLocation(name) end
    local amount = job.count and (job.count.." ") or ""
    return amount .. (job.label or C.itemLabel(job.item)) .. " -> " .. table.concat(targets, ",")
  elseif job.kind == "craft" then
    return "Craft " .. job.recipe.name
  elseif job.kind == "delay" then
    return "Wait " .. job.seconds .. "s"
  elseif job.kind == "pulse" or job.kind == "set" then
    return job.kind .. " " .. shortLocation(job.relay) .. " " .. job.side
  end
  return tostring(job.kind)
end

return function(queue, state)
  local query, selected, queueFocus = "", 1, false
  while true do
    local choices = {}
    for _, action in ipairs(actions) do
      if state.running then
        if action[1] == "Start queue" then action = {"Stop queue", "STOP", "Finish this job, then pause."} else action = nil end
      end
      if action and matches(action[1], query) then choices[#choices + 1] = action end
    end
    local w, h = term.getSize()
    local function writeAt(x, y, value)
      if x <= w and y >= 1 and y <= h then
        term.setCursorPos(x, y)
        term.write(value:sub(1, w - x + 1))
      end
    end
    term.clear()
    local prompt = state.running and (state.stopping and "Stopping after current job" or "Running | Enter: Stop") or "> " .. query .. "_"
    writeAt(1, 1, prompt:sub(-w))
    local color = term.isColor()
    term.setTextColor(color and colors.cyan or colors.white)
    writeAt(1, 2, "Acts")
    writeAt(6, 2, "Queue")
    local canRemove = not state.running and queue[state.position] and w >= 19
    if canRemove then
      term.setTextColor(color and colors.red or colors.white)
      writeAt(w-4, 2, "[Del]")
    end
    term.setTextColor(colors.white)
    local rows = math.max(0, h - 4)
    local first = math.max(1, selected - rows + 1)
    for row = 1, rows do
      local index = first + row - 1
      if choices[index] then
        if index == selected then
          term.setBackgroundColor(color and colors.yellow or colors.white)
          term.setTextColor(colors.black)
        end
        writeAt(1, row + 2, choices[index][2])
        term.setBackgroundColor(colors.black)
        term.setTextColor(colors.white)
      end
      term.setBackgroundColor(colors.white)
      writeAt(5, row + 2, " ")
      term.setBackgroundColor(colors.black)
      local pos = math.max(1, state.position - rows + 1) + row - 1
      if queue[pos] then
        if color and pos == state.position then term.setTextColor(colors.lime) end
        writeAt(6, row + 2, (pos == state.position and "> " or "  ") .. pos .. " " .. describe(queue[pos]))
        term.setTextColor(colors.white)
      elseif row == 1 then
        writeAt(6, row + 2, "Queue empty")
      end
    end
    local choice = choices[selected]
    local focusedJob = queueFocus and queue[state.position]
    writeAt(1, h-1, focusedJob and describe(focusedJob) or (choice and choice[1] or "No matches"))
    writeAt(1, h, focusedJob and "Enter edits | Del removes" or (choice and choice[3] or "Edit the search to see actions."))
    local event, key, x, y = os.pullEvent()
    local tap = (event == "mouse_click" and key == 1 and not state.monitor)
      or (event == "monitor_touch" and key == state.monitor)
    if state.running then
      if (event == "key" and key == keys.enter) or (tap and x <= 4 and y == 3) then return "Stop queue" end
    elseif tap then
      if y == 2 and canRemove and x >= w-4 then return "Remove marked job" end
      if y >= 3 and y <= rows+2 then
        if x <= 4 then
          local index = first + y - 3
          if choices[index] then
            if selected == index and not queueFocus then return choices[index][1] end
            selected, queueFocus = index, false
          end
        elseif x >= 6 then
          local pos = math.max(1, state.position-rows+1) + y-3
          if queue[pos] then
            if queueFocus and pos==state.position then return "Edit marked job" end
            state.position, queueFocus = pos, true
          end
        end
      elseif y == 2 then
        -- Page the tapped pane. Wrap at the end for touch-only navigation.
        if x <= 4 then selected, queueFocus = selected >= #choices and 1 or math.min(#choices,selected+math.max(1,rows)), false
        elseif x >= 6 and #queue > 0 then state.position, queueFocus = state.position >= #queue and 1 or math.min(#queue,state.position+math.max(1,rows)), true end
      end
    elseif event == "char" or event == "paste" then
      queueFocus = false
      query, selected = query .. key:gsub("%c", ""), 1
    elseif event == "key" then
      if key == keys.enter and queueFocus and queue[state.position] then return "Edit marked job" end
      if key == keys.delete and queue[state.position] then return "Remove marked job" end
      queueFocus = key == keys.left or key == keys.right
      if key == keys.left or key == keys.right then
        local delta = key == keys.left and -1 or 1
        state.position = math.max(1, math.min(#queue, state.position + delta))
      elseif key == keys.backspace then query, selected = query:sub(1, -2), 1
      elseif key == keys.up then selected = math.max(1, selected - 1)
      elseif key == keys.down then selected = math.max(1, math.min(#choices, selected + 1))
      elseif key == keys.enter and choices[selected] then return choices[selected][1]
      end
    end
  end
end
