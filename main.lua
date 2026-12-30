return function(mod)
  local gameVersion = require("src.core.GameVersion").get()
  if gameVersion == "heartgold" or gameVersion == "soulsilver" then
    return assert(load(assert(mod:read("heartgold.lua")), "@heartgold.lua"))()(mod)
  end
  if gameVersion == "black" or gameVersion == "white" then
    return assert(load(assert(mod:read("unova.lua")), "@unova.lua"))()(mod)
  end
  local Rules = assert(load(assert(mod:read("flight_rules.lua")), "@flight_rules.lua"))()
  local Version = require("src.core.GameVersion")
  local Native = require("src.mods.Runtime")
  local Runtime = require("src.core.game3.runtime")
  local Player = require("src.core.game3.player")
  local Field = require("src.core.game3.field")
  local Effects = require("src.core.game3.field_effects")
  local Audio = require("src.core.game3.audio")
  local TrainerSight = require("src.core.game3.trainer_sight")
  local Collision = require("src.core.game3.collision")
  local Connections = require("src.core.game3.connections")
  local Map = require("src.core.game3.map")
  local Pokemon = require("src.core.game3.pokemon")
  local OwSprites = require("src.core.game3.ow_sprites")
  local versions = { ruby = true, sapphire = true, emerald = true, firered = true, leafgreen = true }
  local mountGraphics = { [380] = 187, [381] = 188 }
  local mountSheets = { [380] = { "latias", 14 }, [381] = { "latios", 12 } }
  local directionRow = { down = 0, right = 2, up = 4, left = 6 }
  local hasPmdSprite, PmdSprite = pcall(require, "src.import.pmd.Sprite")
  local PartyMenu = require("src.ui.game3.party_menu")
  local StartMenu = require("src.ui.game3.start_menu")
  local Forced = require("src.core.game3.forced_movement")
  local Pipelines = require("src.render.Pipelines")
  local Renderer = require("src.render.Renderer")
  local FieldView = require("src.core.game3.field_view")

  if Player._hoennSoaring and Player._hoennSoaring.active then
    Player._hoennSoaring.abort(Runtime._game)
  end
  local state = {
    owner = Native.events, active = false, mod = mod, clock = 0,
  }
  Player._hoennSoaring = state

  local function eligible(mon)
    return Rules.eligible(mon, function(species)
      return Pokemon.national(Pokemon.speciesOf({ species = species }))
    end)
  end

  local function outdoors()
    return versions[Version.get()] and Rules.outdoors(Map.currentDef())
  end

  local function canLand(game, x, y)
    if not outdoors() or not Collision.inBounds(x, y)
        or Collision.isWater(x, y) or Collision.warpAt(x, y) then return false end
    local behavior = Collision.behavior(x, y)
    if behavior == nil or Collision.isWarpMetatileBehavior(behavior)
        or Forced.isForcedMovementTile(behavior) then return false end
    return Collision.canEnter(game, x, y, { surfing = false }) == true
  end

  local function rememberSafe(game)
    if canLand(game, Player.cellX, Player.cellY) then
      state.safe = { map = Runtime.getSession().map, x = Player.cellX,
        y = Player.cellY, facing = Player.facing }
    end
  end

  local function land(game, returnToSafe)
    local safe = returnToSafe and state.safe or nil
    state.active = false
    if safe then
      local session = Runtime.getSession()
      if session and session.map ~= safe.map then
        Map.load(Runtime._mod, game, safe.map, {
          x = safe.x, y = safe.y, facing = safe.facing, seamless = true,
        })
      end
      Player.reset(safe.x, safe.y, safe.facing)
    else
      Player.reset(Player.cellX, Player.cellY, Player.facing)
    end
    Player.setVisible(true)
    Player.syncToHost(game)
    state.mon, state.safe, state.hint, state.step = nil, nil, nil, nil
  end

  local function start(game, mon)
    if not game or not Runtime.isActive() or not outdoors() or not eligible(mon)
        or Field.isLocked() or Player.moving or Player.surfing or Player.underwater
        or Player.biking or not canLand(game, Player.cellX, Player.cellY) then return end
    state.mon, state.active, state.clock = mon, true, 0
    state.flightArt = nil
    state.hint = nil
    rememberSafe(game)
    Player.setVisible(false)
    if Effects.clearTallGrass then Effects.clearTallGrass() end
    Audio.playCry(Pokemon.speciesOf(mon), 0)
  end

  local function cross(game, dir)
    local session = Runtime.getSession()
    local maps = game and game.data and game.data.maps
    if not session or not maps then return false end
    local conn, dest = Connections.incoming(Map.currentDef(), dir, Player.cellX, Player.cellY,
      function(id)
        local def = maps[id]
        if def and Map.ensureMidLayout then Map.ensureMidLayout(game, id, def) end
        return def
      end)
    if not conn or not Rules.outdoors(dest) then return false end
    local x, y = Collision.connectionLanding(dest, conn, dir, Player.cellX, Player.cellY)
    if not x then return false end
    local result = Map.load(Runtime._mod, game, conn.map, {
      x = x, y = y, facing = dir, seamless = true, depth1Connections = true,
    })
    if result == nil and session.map ~= conn.map then return false end
    Player.reset(x, y, dir)
    Player.setVisible(false)
    Player.syncToHost(game)
    rememberSafe(game)
    return true
  end

  local function update(game, input)
    state.clock = state.clock + 1
    local step = state.step
    if step then
      step.frame = step.frame + 1
      Player.px = Player.cellX * 16 + (step.x - Player.cellX) * math.floor(step.frame * 16 / 5)
      Player.py = Player.cellY * 16 + (step.y - Player.cellY) * math.floor(step.frame * 16 / 5)
      if step.frame == 5 then
        Player.cellX, Player.cellY = step.x, step.y
        Player.targetX, Player.targetY = step.x, step.y
        local session = Runtime.getSession()
        if session then session.x, session.y, session.facing = step.x, step.y, Player.facing end
        Player.syncToHost(game)
        state.step = nil
        rememberSafe(game)
      end
      return
    end
    if Field.isLocked() or Runtime.uiBusy() then return end
    if input and input.wasPressed and input:wasPressed("start") then
      land(game, true)
      return
    end
    if input and input.wasPressed and input:wasPressed("b") then
      if canLand(game, Player.cellX, Player.cellY) then land(game, false)
      else state.hint = "Land on open ground" end
      return
    end
    local dir = Rules.direction(input)
    if not dir then return end
    Player.facing = dir
    local d = Rules.directions[dir]
    local x, y = Player.cellX + d[1], Player.cellY + d[2]
    if not Collision.inBounds(x, y) then
      if cross(game, dir) then state.hint = nil end
      return
    end
    -- Move independently of Player.tick, which emits world.stepped.
    state.step = { x = x, y = y, frame = 0 }
    state.hint = nil
  end

  local function loadFlightArt(national)
    local sheet = mountSheets[national]
    if not sheet then return false end
    local species, columns = sheet[1], sheet[2]
    if hasPmdSprite and mod.packs then
      local ok, art = pcall(function()
        local entry = mod.packs:entry("pmd_red", "sprites", species)
        local animation = mod.packs:metadata("pmd_red", "sprites", species)
        if not (entry and entry.sprite and animation) then return nil end
        local renderer = PmdSprite.new(entry, animation)
        renderer:getPoseGeometry("down")
        local image = love.graphics.newImage(PmdSprite.definition(entry).image)
        image:setFilter("nearest", "nearest")
        return { image = image, renderer = renderer,
          width = entry.sprite.frameWidth, height = entry.sprite.frameHeight, quads = {} }
      end)
      if ok and art then return art end
    end
    if not mod.assets then return false end
    local ok, image = pcall(function() return mod.assets:image(species .. ".png") end)
    if not ok or not image then return false end
    image:setFilter("nearest", "nearest")
    return { image = image, columns = columns, width = image:getWidth() / columns,
      height = image:getHeight() / 8, quads = {} }
  end

  local function drawSprite(x, y, scale, tint)
    local mon = state.mon
    if not mon then return end
    local national = Pokemon.national(Pokemon.speciesOf(mon))
    if state.flightArt == nil then state.flightArt = loadFlightArt(national) end
    local art = state.flightArt
    if art then
      local g = love.graphics
      local sx, sy, anchorX, anchorY
      if art.renderer then
        art.renderer.pmdTicks = state.clock
        local pose = art.renderer:getPoseGeometry(Player.facing)
        sx, sy, anchorX, anchorY = pose.x, pose.y, pose.anchorX, pose.anchorY
      else
        sx = math.floor(state.clock / 5) % art.columns * art.width
        sy = (directionRow[Player.facing] or 0) * art.height
        anchorX, anchorY = art.width / 2, art.height / 2
      end
      local key = sy * art.image:getWidth() + sx
      if not art.quads[key] then
        art.quads[key] = g.newQuad(sx, sy, art.width, art.height,
          art.image:getWidth(), art.image:getHeight())
      end
      g.setColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1, 1)
      g.draw(art.image, art.quads[key], x, y - 18 * scale, 0, scale, scale, anchorX, anchorY)
      return
    end
    local graphicsId = mountGraphics[national]
    local sprite = OwSprites.getDraw(graphicsId)
    if not sprite then return end
    -- The native sheet repeats frame zero for all three standing poses.
    local quad = sprite.quads[0]
    if not quad then return end
    local facing = Player.facing
    local horizontal = facing == "left" or facing == "right"
    local angle = facing == "left" and math.pi / 4
      or facing == "right" and -math.pi / 4 or 0
    local scaleX = horizontal and 0.72 * scale or scale
    local scaleY = facing == "up" and -scale or scale
    local bob = math.sin(state.clock / 8) * 2
    local g = love.graphics
    g.setColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1, 1)
    g.draw(sprite.image, quad, x, y - 18 * scale + bob * scale, angle,
      scaleX, scaleY, sprite.width / 2, sprite.height / 2)
  end

  -- The wrappers are installed once. A new mod runtime invalidates old state.
  if not Player._hoennSoaringWrapped then
    Player._hoennSoaringWrapped = true
    local originalTrainerCheck = TrainerSight.check
    function TrainerSight.check(game, ...)
      local s = Player._hoennSoaring
      if s and s.active and s.owner == Native.events then return false end
      return originalTrainerCheck(game, ...)
    end
    local originalUpdate = Player.update
    function Player.update(game, input)
      local s = Player._hoennSoaring
      if s and s.active and s.owner ~= Native.events then
        s.abort(game)
      end
      if s and s.active then return s.update(game, input) end
      return originalUpdate(game, input)
    end
    local originalInteract = Field.interact
    function Field.interact(game, ...)
      local s = Player._hoennSoaring
      if s and s.active and s.owner == Native.events then return end
      return originalInteract(game, ...)
    end
    local originalBehind = Effects.drawBehind
    function Effects.drawBehind(camX, camY, ...)
      originalBehind(camX, camY, ...)
      local s = Player._hoennSoaring
      local pipeline = Pipelines.worldPipeline()
      if s and s.active and s.owner == Native.events
          and pipeline ~= "supervoxel69" and pipeline ~= "papermon:hd" then
        local g = love.graphics
        g.push("all")
        g.setColor(0, 0, 0, 0.48)
        g.ellipse("fill", Player.px + 8 - (camX or 0), Player.py + 8 - (camY or 0), 8, 4)
        g.pop()
      end
    end
    local originalFront = Effects.drawFront
    function Effects.drawFront(camX, camY, ...)
      originalFront(camX, camY, ...)
      local s = Player._hoennSoaring
      local pipeline = Pipelines.worldPipeline()
      if s and s.active and s.owner == Native.events
          and pipeline ~= "supervoxel69" and pipeline ~= "papermon:hd" then
        love.graphics.push("all")
        s.draw(Player.px + 8 - (camX or 0), Player.py + 8 - (camY or 0), 0.75)
        love.graphics.pop()
      end
    end
  end
  state.update, state.draw = update, drawSprite
  state.abort = function(game) land(game, true) end

  -- Project the flight anchor into the field viewport. The HUD pass is
  -- composited after the world, so scenery depth cannot clip the sprite.
  local function paperPosition(viewport, offsetX, offsetY)
    local vw, vh = FieldView._viewW, FieldView._viewH
    local cx = FieldView._prepareCamX or FieldView._lastCamX
    local cy = FieldView._prepareCamY or FieldView._lastCamY
    local w, h = viewport.gameWidth, viewport.gameHeight
    if not (vw and vh and cx and cy and w and h and w > 0 and h > 0
        and vw > 0 and vh > 0) then return end
    local level = Pipelines.level and Pipelines.level("papermon:hd") or 1
    local height = math.max(vh, vw / (w / h)) / 16
    local tilt = math.rad(90 - 48.68)
    local rise, depth = math.sin(tilt), math.cos(tilt)
    local dx = (Player.px + 8 + (offsetX or 0) - (cx + vw / 2)) / 16
    local dz = (Player.py + 16 * 0.78 + (offsetY or 0) - (cy + vh / 2)) / 16 - 0.23
    local inverse = level == 1 and 2 * math.tan(math.rad(16.18 / 2)) / height or 0
    local unit = h / height / math.max(0.25, 1 - dz * depth * inverse)
    local origin = level == 3 and 0.554 or 0.5
    return viewport.gameX + w / 2 + dx * unit * (w / h) / (vw / vh),
      viewport.gameY + h * origin + dz * rise * unit, unit / 16
  end
  state.paperPosition = paperPosition

  -- Papermon exposes the clock through timeOfDay.hours(). These outdoor
  -- light colours follow its documented time-of-day palette.
  local lightKeys = {
    { 0, .39, .57, .86 }, { 4.5, .39, .57, .86 },
    { 5.25, .62, .73, .93 }, { 6, .94, .94, .84 },
    { 7.5, 1, 1, 1 }, { 15, 1, 1, 1 },
    { 16.5, .95, 1, .88 }, { 18, .9, .93, .81 },
    { 18.75, .62, .73, .93 }, { 19.5, .39, .57, .86 },
    { 24, .39, .57, .86 },
  }
  local function paperLight()
    local hour
    if type(mod.find) == "function" then
      local ok, paper = pcall(mod.find, "papermon")
      local api = ok and paper and paper.exports and paper.exports.timeOfDay
      if api and type(api.hours) == "function" then
        local valid, value = pcall(api.hours)
        if valid and type(value) == "number" and value == value and math.abs(value) < math.huge then
          hour = value % 24
        end
      end
    end
    local target = { 1, 1, 1 }
    if hour then
      for i = 1, #lightKeys - 1 do
        local a, b = lightKeys[i], lightKeys[i + 1]
        if hour <= b[1] then
          local t = (hour - a[1]) / (b[1] - a[1])
          for c = 1, 3 do target[c] = a[c + 1] + (b[c + 1] - a[c + 1]) * t end
          break
        end
      end
    end
    local now = love.timer and love.timer.getTime and love.timer.getTime() or nil
    local current = state.paperTint or target
    local blend = now and state.paperLightTime and math.min(1, math.max(0, now - state.paperLightTime) * 5) or 1
    local tint = {}
    for c = 1, 3 do tint[c] = current[c] + (target[c] - current[c]) * blend end
    state.paperTint, state.paperLightTime = tint, now
    return tint
  end
  state.paperLight = paperLight

  mod.hooks:wrap("ui.party.submenu", function(next, game, items, mon, ctx)
    local rows = next(game, items, mon, ctx)
    if type(rows) ~= "table" or not game or (ctx and ctx.battle)
        or not Runtime.isActive() or not outdoors() or not eligible(mon)
        or Player.surfing or Player.biking or Player.underwater then return rows end
    table.insert(rows, 1, { label = "SOAR", onSelect = function(selected, g)
      if not g or not eligible(selected) or not outdoors() or Field.isLocked()
          or Player.moving or not canLand(g, Player.cellX, Player.cellY) then return end
      PartyMenu.close()
      if StartMenu.open then StartMenu.close(true) end
      start(g, selected)
    end })
    return rows
  end)

  mod.hooks:wrap("save.write", function(next, game)
    if state.active then return false end
    return next(game)
  end)

  mod.hooks:wrap("render.hud", function(next, game, viewport)
    local result = next(game, viewport)
    if not state.active or not viewport or not love or not love.graphics then return result end
    local g = love.graphics
    if Pipelines.worldPipeline() == "papermon:hd" then
      local x, y, scale = paperPosition(viewport)
      if x then
        g.push("all")
        g.origin()
        g.setScissor(viewport.gameX, viewport.gameY, viewport.gameWidth, viewport.gameHeight)
        local shadow = {}
        for i = 0, 15 do
          local angle = i * math.pi / 8
          local sx, sy = paperPosition(viewport, 8 * math.cos(angle), 4 * math.sin(angle))
          shadow[#shadow + 1], shadow[#shadow + 2] = sx, sy
        end
        g.setColor(0, 0, 0, 0.48)
        g.polygon("fill", shadow)
        -- Tint the sprite like a Papermon actor while leaving the shadow dark.
        drawSprite(x, y, scale * 1.5, paperLight())
        g.pop()
      end
    end
    if Pipelines.worldPipeline() == "supervoxel69" and type(mod.find) == "function" then
      local ok, sv = pcall(mod.find, "supervoxel69")
      local lib = ok and sv and sv.exports and sv.exports.lib
      if lib and lib.generation == 3 and type(lib.require) == "function" then
        local loaded, voxel = pcall(lib.require, "Voxel3D")
        local sceneOk, scene = false, nil
        if type(lib.gen3) == "function" then sceneOk, scene = pcall(lib.gen3, "Scene") end
        local x, y = Player.px + 8, Player.py + 8
        local height, shift = 0, 0
        if sceneOk and scene and scene.placeAt then height, shift = scene.placeAt(x, y) end
        local w, h = 0, 0
        if loaded and voxel and voxel.size then w, h = voxel.size() end
        local rect = Renderer:frameRects()
        if w > 0 and h > 0 and rect and voxel.project then
          local sx, sy = voxel.project(x, (height or 0) + 18, y)
          if sx and sy then
            if Renderer.mirrorsWorldOverride and Renderer.mirrorsWorldOverride() then sy = h - sy end
            g.push("all")
            g.origin()
            local ground = {}
            for i = 0, 11 do
              local angle = i * math.pi / 6
              local gx, gy = voxel.project(x + 8 * math.cos(angle), height or 0,
                y + (shift or 0) + 4 * math.sin(angle))
              if not (gx and gy) then break end
              if Renderer.mirrorsWorldOverride and Renderer.mirrorsWorldOverride() then gy = h - gy end
              ground[#ground + 1] = rect.vux + gx / w * rect.vuw
              ground[#ground + 1] = rect.vuy + gy / h * rect.vuh
            end
            if #ground == 24 then
              g.setScissor(rect.vux, rect.vuy, rect.vuw, rect.vuh)
              g.setColor(0, 0, 0, 0.48)
              g.polygon("fill", ground)
            end
            drawSprite(rect.vux + sx / w * rect.vuw, rect.vuy + sy / h * rect.vuh + 18,
              rect.vuw / 240 * 0.75)
            g.pop()
          end
        end
      end
    end
    g.push("all")
    g.origin()
    g.translate(viewport.gameX, viewport.gameY)
    g.scale(viewport.gameWidth / 240, viewport.gameHeight / 160)
    g.setColor(0, 0, 0, 0.72)
    g.rectangle("fill", 4, 140, 232, 17)
    g.setColor(1, 1, 1, 1)
    g.print(state.hint or "B: Land    START: Return to ground", 8, 142, 0, 0.8, 0.8)
    g.pop()
    return result
  end)
end
