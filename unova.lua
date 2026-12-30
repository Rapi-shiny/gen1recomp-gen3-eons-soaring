return function(mod)
  local Input = require("src.core.Input")
  local Effects = require("src.core.game5.field.Effects")
  local Forest = require("src.core.game5.field.Forest")
  local Trace = require("src.core.game5.field.Trace")
  local surface = assert(load(assert(mod:read("unova_surface.lua")), "@unova_surface.lua"))()()
  local dirs = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
  local order = {"up","down","left","right"}
  local rows = {down=0,right=2,up=4,left=6}
  local flight
  local duration = 0.14
  -- Field units (16 per tile). Keep the camera close to the surface
  -- while reserving enough clearance for the flying sprite.
  local cameraLift = 8
  local flightClearance = 32
  local heightTransition = 0.3
  local heightTolerance = 4

  local function stableHeight(previous, sampled)
    -- Ignore small changes in the sampled surface until they accumulate.
    -- This prevents tiny tile seams from making the flight plane bob.
    if not previous or math.abs(sampled-previous)>heightTolerance then
      return sampled
    end
    return previous
  end

  local function picture(s)
    if not love or not love.graphics then return end
    local g=love.graphics
    if not s.image then
      local ok,image=pcall(function() return mod.assets:image(s.species..".png") end)
      if not ok or not image then return end
      s.image,s.frames=image,{}
      image:setFilter("nearest","nearest")
    end
    local cols=s.species=="latias" and 14 or 12
    local w,h=s.image:getWidth()/cols,s.image:getHeight()/8
    local frame=math.floor(s.time*6)%cols
    local key=(rows[s.game.player.dir] or 0)*cols+frame
    if not s.frames[key] then
      local row=math.floor(key/cols)
      local canvas=g.newCanvas(w,h)
      local quad=g.newQuad(frame*w,row*h,w,h,s.image:getWidth(),s.image:getHeight())
      g.push("all"); g.setCanvas(canvas); g.origin(); g.setShader(); g.setDepthMode()
      g.setColor(1,1,1,1); g.setBlendMode("alpha","alphamultiply")
      g.clear(0,0,0,0); g.draw(s.image,quad,0,0); g.pop()
      canvas:setFilter("nearest","nearest")
      s.frames[key]={image=canvas,width=w*2,height=h*2,feet=h}
    end
    return s.frames[key]
  end

  local function shadow(s)
    if not love or not love.graphics then return end
    if not s.shadow then
      local g=love.graphics
      local canvas=g.newCanvas(32,12)
      g.push("all"); g.setCanvas(canvas); g.origin(); g.setShader(); g.setDepthMode()
      g.clear(0,0,0,0); g.setColor(0,0,0,0.48)
      g.ellipse("fill",16,6,14,4); g.pop()
      s.shadow={image=canvas,width=32,height=12,feet=6}
    end
    return s.shadow
  end

  local function eligible(mon)
    if type(mon) ~= "table" or mon.isEgg or mon.egg then return end
    local species = mon.species or mon.id
    if tonumber(species) == 380 then return "latias" end
    if tonumber(species) == 381 then return "latios" end
    local name = tostring(species or ""):lower():gsub("[^a-z]", "")
    return (name == "latias" or name == "latios") and name or nil
  end

  local function outdoor(field, map)
    local zone = field and field:zone(map)
    return zone and not zone.indoor and zone or nil
  end

  local function destination(field, p, x, y)
    local zone = outdoor(field, p.map)
    if not zone then return end
    local block, owner = field:gridCell(p, x, y)
    local map = block and field:block(block) and field:mapName(owner)
    local nextZone = map and outdoor(field, map)
    if nextZone and nextZone.matrix == zone.matrix then return map end
  end

  local function canLand(field, p)
    if not outdoor(field, p.map) or p.rail ~= nil or p.upper then return false end
    local tile = field:tile(p, p.x, p.y)
    return (tile == "floor" or tile == "grass") and field:walkable(p, p.x, p.y)
  end

  local function restore(s)
    local g, p = s.game, s.game.player
    if Effects.step == s.effectsWrapper then Effects.step = s.effectsStep end
    if Forest.cameraHeight == s.cameraWrapper then Forest.cameraHeight = s.cameraHeight end
    if Trace.offset == s.traceWrapper then Trace.offset = s.traceOffset end
    if g.field.cast == s.castWrapper then g.field.cast = s.cast end
    for _,art in pairs(s.frames or {}) do art.image:release() end
    if s.scene and s.scene.draw == s.drawWrapper then s.scene.draw = s.sceneDraw end
    if s.shadowMesh then s.shadowMesh:release() end
    if s.shadow then s.shadow.image:release() end
    Trace.reset(g.field)
    g.step, g.press, g.quickSaveAllowed = s.step, s.press, s.quickSaveAllowed
    p.hidden = s.hidden
    g.motion, g.pending, g.pendingTap = nil, nil, nil
    flight = nil
  end

  local function finish(s, home)
    local g, p = s.game, s.game.player
    if not home and not canLand(g.field, p) then
      g:notice("Land on open ground.")
      return
    end
    local target = {map=p.map,x=p.x,y=p.y,dir=p.dir,seamless=true}
    if home then
      p.map, p.x, p.y, p.dir = s.home.map, s.home.x, s.home.y, s.home.dir
      target = {map=p.map,x=p.x,y=p.y,dir=p.dir,seamless=true}
    end
    restore(s)
    if g.field.clearAnimation then g.field:clearAnimation() end
    if g.place then g:place(target)
    elseif g.scene then g:scene("field") end
  end

  -- Preview structures along the direction of travel so the mount can
  -- climb before its sprite intersects a roof. Cache by tile and direction.
  local function previewHeight(s,field,p,x,y,ground)
    local d=dirs[p.dir]
    if not d or not s.game.motion then
      s.previewKey,s.preview=nil,nil
      return ground
    end
    local tx,ty=math.floor(x+0.5),math.floor(y+0.5)
    local key=p.map..":"..tx..":"..ty..":"..p.dir
    if key~=s.previewKey then
      local highest
      for n=1,3 do
        local ax,ay=tx+d[1]*n,ty+d[2]*n
        if destination(field,p,ax,ay) then
          local base=Forest.height(field,p,ax,ay,p.upper)
          local h=surface(field,p,ax,ay,base)
          local terrain=surface(field,p,ax,ay,base,true)
          if h>terrain+8 then highest=math.max(highest or h,h) end
        end
      end
      s.previewKey,s.preview=key,highest
    end
    return math.max(ground,s.preview or ground)
  end

  local function advance(s, dt)
    local g, p = s.game, s.game.player
    s.time = s.time + dt
    g.time = g.time + dt
    -- Sample the surface under the interpolated horizontal position.
    -- Ease the flight plane toward it, reaching 95% of a step in 0.3 s.
    if g.motion then
      g.motion.elapsed = math.min(g.motion.duration, g.motion.elapsed + dt)
      if g.motion.elapsed >= g.motion.duration then g.motion = nil end
    end
    local t = g.motion and (1-g.motion.elapsed/g.motion.duration) or 0
    local x = p.x + (g.motion and g.motion.x or 0)*t
    local y = p.y + (g.motion and g.motion.y or 0)*t
    local base = Forest.height(g.field,p,x,y,p.upper)
    s.ground = surface(g.field,p,x,y,base)
    local blend = 1 - math.exp(-3 * math.max(0,dt) / heightTransition)
    local flightGround=previewHeight(s,g.field,p,x,y,s.ground)
    s.flightTarget=stableHeight(s.flightTarget,flightGround)
    s.altitude = s.altitude + (s.flightTarget-s.altitude)*blend
    if math.abs(s.flightTarget-s.altitude)<0.05 then s.altitude=s.flightTarget end
    -- The camera follows the terrain mesh only. Trees, roofs and bridge
    -- props can raise the mount without pulling the entire view upward.
    local cameraGround=surface(g.field,p,x,y,base,true)
    s.cameraTarget=stableHeight(s.cameraTarget,cameraGround)
    s.cameraAltitude=s.cameraAltitude+(s.cameraTarget-s.cameraAltitude)*blend
    if math.abs(s.cameraTarget-s.cameraAltitude)<0.05 then s.cameraAltitude=s.cameraTarget end
    s.shadowX,s.shadowY,s.shadowDirty = x,y,true
    Input:step()
    if Input:wasPressed("b") then s.land = true end
    if Input:wasPressed("start") or Input:wasPressed("x") then s.returnHome = true end
    if g.motion then return end
    if s.returnHome then finish(s, true); return end
    if s.land then s.land = nil; finish(s, false); return end
    local dir
    for _, key in ipairs(order) do if Input:isDown(key) then dir = key; break end end
    if not dir then return end
    p.dir = dir
    local d = dirs[dir]
    local x, y = p.x + d[1], p.y + d[2]
    local map = destination(g.field, p, x, y)
    if not map then return end
    -- Keep native field interpolation while bypassing walking and encounters.
    local from = {x=p.x,y=p.y,upper=p.upper}
    p.map, p.x, p.y = map, x, y
    g.motion = {x=-d[1], y=-d[2], from=from, elapsed=0, duration=duration, kind="floor"}
  end

  local function start(g, species)
    local p, field = g and g.player, g and g.field
    local function unavailable(message)
      if g and g.closeMenu then g:closeMenu() end
      if g and g.notice then g:notice(message) end
    end
    if flight or not p or not field then return unavailable("Flight is unavailable here.") end
    if not outdoor(field, p.map) then return unavailable("Go outside to soar.") end
    if g.motion or p.cycling or not canLand(field, p)
        or p.services and (p.services.surf == p.map or p.services.dive) then
      return unavailable("Take off on open ground.")
    end
    local s = {game=g, species=species, time=0, hidden=p.hidden,
      home={map=p.map,x=p.x,y=p.y,dir=p.dir}, step=rawget(g,"step"),
      press=rawget(g,"press"), quickSaveAllowed=rawget(g,"quickSaveAllowed")}
    flight = s
    s.altitude = Forest.height(field, p, p.x, p.y, p.upper)
    s.altitude = surface(field,p,p.x,p.y,s.altitude)
    s.ground = s.altitude
    s.flightTarget=s.altitude
    local base=Forest.height(field,p,p.x,p.y,p.upper)
    s.cameraAltitude=surface(field,p,p.x,p.y,base,true)
    s.cameraTarget=s.cameraAltitude
    s.shadowX,s.shadowY,s.shadowDirty=p.x,p.y,true
    local cast=field.cast
    s.cast=rawget(field,"cast")
    s.castWrapper=function(f,player,time)
      local list=cast(f,player,time)
      if flight~=s or player~=p then return list end
      local out={}
      for i,npc in ipairs(list) do out[i]=npc end
      local t=g.motion and (1-g.motion.elapsed/g.motion.duration) or 0
      local x=p.x+(g.motion and g.motion.x or 0)*t
      local y=p.y+(g.motion and g.motion.y or 0)*t
      local floorHeight=Forest.height(f,p,x,y,p.upper)
      out[#out+1]={id=-999,model=0,texture=1,kind="local",x=x,y=y,dir=p.dir,
        lift=s.altitude+flightClearance-floorHeight,picture=function() return picture(s) end}
      return out
    end
    field.cast=s.castWrapper
    -- Draw the shadow as a horizontal world-space mesh using the same
    -- projection and depth buffer as the field, so it cannot be sliced like
    -- a vertical sprite billboard.
    local scene=field:view()
    s.scene,s.sceneDraw=scene,rawget(scene,"draw")
    local nativeDraw=scene.draw
    s.drawWrapper=function(sc,...)
      nativeDraw(sc,...)
      if flight~=s or sc.pass and sc.pass~="actors" or not sc.view or not love or not love.graphics then return end
      local lg=love.graphics
      local v=sc.view
      local art=shadow(s)
      -- Drape the shadow onto the actual terrain. Its world position
      -- follows the same interpolated tile coordinates as the mount, while
      -- its height is independent of flight altitude and scenery props.
      if s.shadowDirty or not s.shadowMesh then
        local sx,sy=s.shadowX or p.x,s.shadowY or p.y
        local points={}
        for j=0,2 do for i=0,2 do
          local dx,dz=(i-1)*10,(j-1)*5
          local x,y=sx+dx/16,sy+dz/16
          local base=Forest.height(field,p,x,y,p.upper)
          local h=surface(field,p,x,y,base,true)
          points[j*3+i+1]={dx,h+1.5,dz,i/2,j/2,1,1,1,1,0,1,0,0}
        end end
        local vertices={}
        for j=0,1 do for i=0,1 do
          local n=j*3+i+1
          for _,k in ipairs({n,n+1,n+4,n,n+4,n+3}) do
            vertices[#vertices+1]=points[k]
          end
        end end
        if not s.shadowMesh then
          local format={{"VertexPosition","float",3},{"VertexTexCoord","float",2},
            {"VertexColor","byte",4},{"VertexNormal","float",4}}
          s.shadowMesh=lg.newMesh(format,vertices,"triangles","dynamic")
          s.shadowMesh:setTexture(art.image)
        else
          s.shadowMesh:setVertices(vertices)
        end
        s.shadowDirty=false
      end
      lg.push("all"); lg.translate(128,96); lg.scale(v.scale/2,v.scale/2)
      lg.setShader(sc.shader); lg.setDepthMode("lequal",false)
      lg.setMeshCullMode("none"); lg.setColor(1,1,1,1)
      local sh=sc.shader
      sh:send("actor",false); sh:send("shadow",false); sh:send("lit",false)
      sh:send("light",{1,1,1}); sh:send("tone",{-1,-1,-1})
      sh:send("coverage",0); sh:send("dissolve",0); sh:send("scroll",{0,0})
      sh:send("fogRange",{0,0}); sh:send("lamp",0); sh:send("nearer",0)
      sh:send("turn",{1,0})
      sh:send("offset",{((s.shadowX or p.x)+0.5)*16-v.x,
        -v.y,((s.shadowY or p.y)+0.5)*16-v.z})
      lg.draw(s.shadowMesh); lg.pop()
    end
    scene.draw=s.drawWrapper
    s.cameraHeight = Forest.cameraHeight
    s.cameraWrapper = function(f, player, motion)
      if flight == s and f == field and player == p then return s.cameraAltitude+cameraLift end
      return s.cameraHeight(f, player, motion)
    end
    Forest.cameraHeight = s.cameraWrapper
    -- Scene:draw adds the native delayed walking-camera offset after
    -- cameraHeight. Flight already smooths its own altitude.
    s.traceOffset=Trace.offset
    s.traceWrapper=function(f,...)
      if flight==s and f==field then return 0 end
      return s.traceOffset(f,...)
    end
    Trace.offset=s.traceWrapper
    Trace.reset(field)
    -- The field renderer requests grass effects even for hidden players.
    -- Suppress only the player effect while airborne; NPCs keep theirs.
    s.effectsStep = Effects.step
    s.effectsWrapper = function(state, field, player, key, ...)
      if flight == s and field == g.field and key == "player" then return end
      return s.effectsStep(state, field, player, key, ...)
    end
    Effects.step = s.effectsWrapper
    local grass = field.scene and field.scene.grass
    if grass and grass.active and grass.active.player then
      grass.active.player.left = true
      grass.active.player = nil
    end
    p.hidden = true
    g.pending, g.pendingTap, g.blocked, g.turned, g.afterEvent = nil, nil, nil, nil, nil
    if field.clearAnimation then field:clearAnimation() end
    if g.closeMenu then g:closeMenu() end
    local nativeStep = g.step
    g.step = function(self, dt)
      if flight == s then return advance(s, dt or 1/60) end
      return nativeStep(self, dt)
    end
    g.press = function(_, key)
      if key == "b" then s.land = true
      elseif key == "start" then s.returnHome = true end
    end
    g.quickSaveAllowed = function() return false end
    if g.audio then pcall(g.audio.cry, g.audio, species == "latias" and 380 or 381) end
  end

  mod.hooks:wrap("ui.party.submenu", function(next, game, rowsList, mon, ctx)
    local result = next(game, rowsList, mon, ctx)
    local species = eligible(mon)
    if type(result) ~= "table" or not species or not game then return result end
    local out = {}
    for i, row in ipairs(result) do out[i] = row end
    table.insert(out, 1, {label="SOAR", onSelect=function(selected, current)
      if eligible(selected) ~= species then return end
      if (tonumber(selected.hp) or 0) <= 0 then
        if current.closeMenu then current:closeMenu() end
        if current.notice then current:notice("Your Pokemon is unable to battle.") end
        return
      end
      start(current, species)
    end})
    return out
  end)

  mod.events:on("session.ending", function()
    if flight then restore(flight) end
  end)
end
