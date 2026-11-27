-- CC:Tweaked Storage Router
-- Controls: Up/Down, Enter, Backspace, R (refresh), Q (quit)
-- All discovered inventory peripherals are scanned; transfer requires
-- the source and destination inventories to share a wired modem network.

local function itemKey(item)
  if not item or not item.name then return nil end
  return item.name .. "\0" .. tostring(item.nbt or "")
end

local function shortName(id)
  local name = id:match(":(.+)$") or id
  name = name:gsub("_", " "):gsub("(%l)(%u)", "%1 %2")
  return (name:gsub("^%l", string.upper))
end

local function scan()
  local inventories, byKey, failed = {}, {}, {}

  for _, name in ipairs(peripheral.getNames()) do
    if peripheral.hasType(name, "inventory") then
      local ok, slots = pcall(peripheral.call, name, "list")
      if ok and type(slots) == "table" then
        inventories[#inventories + 1] = { name = name, slots = slots }

        for _, stack in pairs(slots) do
          local key = itemKey(stack)
          if key and type(stack.count) == "number" then
            local entry = byKey[key]
            if not entry then
              local suffix = stack.nbt and (" [NBT:" .. tostring(stack.nbt):sub(1, 6) .. "]") or ""
              entry = {
                key = key,
                id = stack.name,
                label = shortName(stack.name) .. suffix,
                count = 0,
              }
              byKey[key] = entry
            end
            entry.count = entry.count + stack.count
          end
        end
      else
        failed[#failed + 1] = name
      end
    end
  end

  local items = {}
  for _, entry in pairs(byKey) do
    entry.text = ("%6d  %s"):format(entry.count, entry.label)
    items[#items + 1] = entry
  end

  table.sort(items, function(a, b)
    if a.label:lower() == b.label:lower() then return a.key < b.key end
    return a.label:lower() < b.label:lower()
  end)
  table.sort(inventories, function(a, b) return a.name < b.name end)
  return inventories, items, failed
end

local function paintLine(y, message, fg, bg)
  local width, height = term.getSize()
  if y < 1 or y > height then return end
  term.setBackgroundColor(bg or colors.black)
  term.setTextColor(fg or colors.white)
  term.setCursorPos(1, y)
  term.clearLine()
  term.write(tostring(message or ""):sub(1, width))
end

local function choose(title, info, entries)
  local index = 1

  while true do
    local _, height = term.getSize()
    local visible = math.max(1, height - 6)
    local start = math.max(1, math.min(index - math.floor(visible / 2),
      math.max(1, #entries - visible + 1)))

    term.setBackgroundColor(colors.black)
    term.clear()
    paintLine(1, " " .. title, colors.black, colors.white)
    paintLine(2, " " .. info, colors.lightGray)
    paintLine(3, (" %d Eintraege | Auswahl: %d"):format(#entries, #entries > 0 and index or 0), colors.gray)

    if #entries == 0 then
      paintLine(4, " Keine Eintraege gefunden.", colors.yellow)
    end

    for row = 1, visible do
      local i = start + row - 1
      if i > #entries then break end
      local selected = i == index
      paintLine(row + 3, (selected and "> " or "  ") .. entries[i].text,
        selected and colors.black or colors.white,
        selected and colors.white or colors.black)
    end

    paintLine(height - 1, " Hoch/Runter: Auswahl   Enter: OK", colors.lightGray)
    paintLine(height, " R: Neu   Backspace: Zurueck   Q: Ende", colors.lightGray)

    local event, a = os.pullEvent()
    if event == "key" then
      if a == keys.up and #entries > 0 then
        index = (index - 2) % #entries + 1
      elseif a == keys.down and #entries > 0 then
        index = index % #entries + 1
      elseif (a == keys.enter or a == keys.numPadEnter) and #entries > 0 then
        return entries[index], "selected"
      elseif a == keys.backspace then
        return nil, "back"
      elseif a == keys.r then
        return nil, "refresh"
      elseif a == keys.q then
        return nil, "quit"
      end
    elseif event == "mouse_scroll" and #entries > 0 then
      index = math.max(1, math.min(#entries, index + a))
    elseif event == "peripheral" or event == "peripheral_detach" then
      return nil, "refresh"
    end
  end
end

local function destinations(inventories, selected)
  local result = {}
  for _, inventory in ipairs(inventories) do
    local existing = 0
    for _, stack in pairs(inventory.slots) do
      if itemKey(stack) == selected.key then
        existing = existing + stack.count
      end
    end
    result[#result + 1] = {
      name = inventory.name,
      text = inventory.name .. "  (vorhanden: " .. existing .. ")",
    }
  end
  return result
end

local function transfer(inventories, selected, target)
  local wanted, moved, issues = 0, 0, {}

  for _, source in ipairs(inventories) do
    if source.name ~= target then
      -- Fetch current slots: inventories may have changed since scanning.
      local ok, slots = pcall(peripheral.call, source.name, "list")
      if not ok or type(slots) ~= "table" then
        issues[#issues + 1] = source.name .. ": nicht lesbar"
      else
        for slot, stack in pairs(slots) do
          if itemKey(stack) == selected.key then
            wanted = wanted + stack.count
            local pushed, count = pcall(peripheral.call,
              source.name, "pushItems", target, slot, stack.count)
            if pushed then
              moved = moved + (tonumber(count) or 0)
            else
              issues[#issues + 1] = source.name .. " Slot " .. slot .. ": " .. tostring(count)
            end
          end
        end
      end
    end
  end

  return wanted, moved, issues
end

local function resultScreen(selected, target, wanted, moved, issues)
  term.setBackgroundColor(colors.black)
  term.clear()
  paintLine(1, " TRANSFER ERGEBNIS", colors.black, colors.white)
  paintLine(3, "Item: " .. selected.label)
  paintLine(4, "Ziel: " .. target)
  paintLine(6, "Verschoben: " .. moved .. " / " .. wanted,
    moved == wanted and colors.lime or colors.yellow)

  if wanted > moved then
    paintLine(7, "Rest nicht verschoben (z.B. Ziel voll).", colors.yellow)
  end
  if #issues > 0 then
    paintLine(9, "Fehler: " .. #issues, colors.red)
    local _, height = term.getSize()
    for i = 1, math.min(#issues, math.max(0, height - 12)) do
      paintLine(9 + i, issues[i], colors.lightGray)
    end
  end

  local _, height = term.getSize()
  paintLine(height, " Enter: Neustart   Q: Ende", colors.lightGray)
  while true do
    local event, key = os.pullEvent()
    if event == "key" then
      if key == keys.q then return false end
      if key == keys.enter or key == keys.numPadEnter or key == keys.r then
        return true
      end
    end
  end
end

local function main()
  while true do
    local inventories, items, failed = scan()
    local selected, action = choose("ITEMS / STORAGE ROUTER",
      ("%d Inventare | %d Lesefehler"):format(#inventories, #failed), items)
    if action == "quit" then break end

    if action == "selected" then
      local target, nextAction = choose("ZIELINVENTAR",
        selected.label .. " | Gesamt: " .. selected.count,
        destinations(inventories, selected))

      if nextAction == "quit" then break end
      if nextAction == "selected" then
        local wanted, moved, issues = transfer(inventories, selected, target.name)
        if not resultScreen(selected, target.name, wanted, moved, issues) then
          break
        end
      end
    end
  end

  term.setBackgroundColor(colors.black)
  term.setTextColor(colors.white)
  term.clear()
  term.setCursorPos(1, 1)
end

main()
