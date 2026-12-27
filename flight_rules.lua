local Rules = {}
Rules.directions = {
  up = { 0, -1 }, down = { 0, 1 },
  left = { -1, 0 }, right = { 1, 0 },
}

function Rules.outdoors(def)
  local t = tonumber(def and def.mapType)
  return t == 1 or t == 2 or t == 3 or t == 6
end

function Rules.eligible(mon, national)
  if type(mon) ~= "table" or mon.isEgg or mon.egg or (tonumber(mon.hp) or 0) <= 0 then return false end
  local n = national(mon.species)
  return n == 380 or n == 381
end

function Rules.direction(input)
  if not input then return nil end
  local order = { "up", "down", "left", "right" }
  for _, d in ipairs(order) do
    if input.wasPressed and input:wasPressed(d) then return d end
  end
  for _, d in ipairs(order) do
    if input.isDown and input:isDown(d) then return d end
  end
end

return Rules
