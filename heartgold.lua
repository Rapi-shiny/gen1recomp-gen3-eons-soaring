return function(mod)
  local Maps = require("src.core.game4.Maps")
  local Input = require("src.core.Input")
  local Sound = require("src.core.game4.field.Sound")
  local dirs = { up = {0,-1}, down = {0,1}, left = {-1,0}, right = {1,0} }
  local rows = { down = 0, right = 2, up = 4, left = 6 }
  local order = {"up", "down", "left", "right"}
  local flight
  local duration = 0.14

  local function eligible(mon)
    if type(mon) ~= "table" or mon.isEgg or mon.egg or (tonumber(mon.hp) or 0) <= 0 then return end
    local species = mon.species or mon.id
    if tonumber(species) == 380 then return "latias" end
    if tonumber(species) == 381 then return "latios" end
    local name = tostring(species or ""):lower():gsub("[^a-z]", "")
    return (name == "latios" or name == "latias") and name or nil
  end

  local function outdoor(map)
    local row = Maps[map]
    return row and row.matrix == 0 and (row.kind == 1 or row.kind == 2)
  end

  local function landing(game, map, x, z)
    if not outdoor(map) or not game.world:canStand(map, x, z) then return false end
    for _, warp in ipairs(game.world:warps(map)) do
      if warp.x == x and warp.z == z then return false end
    end
    return true
  end

  local function restore(s)
    for _, key in ipairs({"cast", "action", "roaming"}) do s.game[key] = s.methods[key] end
    flight = nil
  end

  local function finish(s, home)
    local game, p = s.game, s.game.player
    local map, x, z = s.map, s.x, s.z
    if home then map, x, z = s.homeMap, s.homeX, s.homeZ end
    if not home and not landing(game, map, x, z) then
      game:notice("Land on open ground.")
      return
    end
    restore(s)
    local changed = p.map ~= map
    p.map, p.x, p.z, p.dir = map, x, z, s.dir
    p.y = game.world:height(map, x, z, p.y)
    game.follower, game.route, game.buffer = nil, nil, nil
    if changed then
      game:place(false, "connection")
    else
      game.release = true
    end
  end

  local function start(game, species, mon)
    local p = game and game.player
    if flight or not p or game.motion or p.travel or not outdoor(p.map)
        or not landing(game, p.map, p.x, p.z) then return end
    local menu = game.menu
    game.menu = nil
    if not game:roaming() then game.menu = menu; return end
    local s = {game=game, species=species, map=p.map, x=p.x, z=p.z, dir=p.dir,
      homeMap=p.map, homeX=p.x, homeZ=p.z, altitude=p.y or 0, time=0, methods={}}
    local cast = game.cast
    for _, key in ipairs({"cast", "action", "roaming"}) do s.methods[key] = rawget(game, key) end
    flight = s
    -- Keep the field camera following the flight position, without running
    -- walking, tile events, battles or menu actions while airborne.
    game.cast = function(self, ...)
      local actors = cast(self, ...)
      local hero = actors[1]
      if hero then
        hero.x, hero.z = s.fx or s.x, s.fz or s.z
        -- The field camera follows hero.y when supplied. Keep its flight
        -- plane stable even over slopes or model boundaries. Ground height
        -- is resolved again when landing.
        hero.y, hero.floor = s.altitude, s.altitude
        hero.hidden = true
      end
      for i = #actors, 2, -1 do actors[i] = nil end
      return actors
    end
    game.roaming = function() return false end
    game.action = function(_, key)
      if key == "x" then s.land = true
      elseif key == "escape" then finish(s, true) end
    end
    pcall(Sound.cry, game, species == "latias" and 380 or 381)
  end

  local function update(game, dt)
    local s = flight
    if not s or s.game ~= game then return end
    s.time = s.time + dt
    if s.target then
      s.progress = math.min(1, s.progress + dt / duration)
      local d = dirs[s.dir]
      s.fx, s.fz = s.x + d[1]*s.progress, s.z + d[2]*s.progress
      if s.progress < 1 then return end
      s.x, s.z, s.map = s.target.x, s.target.z, s.target.map
      s.target, s.fx, s.fz = nil, nil, nil
    end
    if s.land then
      s.land = nil
      finish(s, false)
      return
    end
    local dir
    for _, d in ipairs(order) do if Input:isDown(d) then dir=d; break end end
    if not dir then return end
    s.dir = dir
    local d = dirs[dir]
    local x, z = s.x+d[1], s.z+d[2]
    local cell = game.world:cell(s.map, x, z)
    if not cell or not outdoor(cell.map) or not Maps[s.map] or Maps[cell.map].matrix ~= Maps[s.map].matrix then return end
    s.target, s.progress = {x=x, z=z, map=cell.map}, 0
  end

  mod.hooks:wrap("ui.party.submenu", function(next, game, rows, mon, ctx)
    local result = next(game, rows, mon, ctx)
    local species = eligible(mon)
    if type(result) ~= "table" or not species or not game or not game.player
        or not outdoor(game.player.map) or game.player.travel then return result end
    local out = {}
    for i, row in ipairs(result) do out[i] = row end
    table.insert(out, 1, {label="SOAR", onSelect=function(selected, current)
      if eligible(selected) == species then start(current, species, selected) end
    end})
    return out
  end)

  mod.hooks:wrap("input.step", function(next, game, dt)
    local result = next(game, dt)
    update(game, dt)
    return result
  end)

  mod.hooks:wrap("render.hud", function(next, game, viewport)
    local result = next(game, viewport)
    local s = flight
    if not s or s.game ~= game or not viewport or not love or not love.graphics then return result end
    local g = love.graphics
    if not s.image then
      local ok, image = pcall(function() return mod.assets:image(s.species .. ".png") end)
      if not ok or not image then return result end
      image:setFilter("nearest", "nearest")
      s.image, s.quads = image, {}
    end
    local cols = s.species == "latias" and 14 or 12
    local w, h = s.image:getWidth()/cols, s.image:getHeight()/8
    local frame = math.floor(s.time*6)%cols
    local row = rows[s.dir] or 0
    local key = row*cols+frame
    if not s.quads[key] then
      s.quads[key] = g.newQuad(frame*w, row*h, w, h, s.image:getWidth(), s.image:getHeight())
    end
    g.push("all")
    g.origin()
    g.translate(viewport.gameX, viewport.gameY)
    g.scale(viewport.gameWidth/256, viewport.gameHeight/192)
    g.setColor(0,0,0,.48)
    g.ellipse("fill", 128, 96, 8, 3)
    g.setColor(1,1,1,1)
    local size = 1.5
    g.draw(s.image, s.quads[key], 128, 96-20+math.sin(s.time*5)*1.5, 0,
      size, size, w/2, h/2)
    g.pop()
    return result
  end)

  mod.events:on("session.ending", function()
    if flight then restore(flight) end
  end)
end
