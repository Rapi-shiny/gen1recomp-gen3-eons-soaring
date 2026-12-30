-- Sample the rendered block meshes, including bridge models. The collision
-- height grid can describe the river below a bridge instead of its deck.
return function()
  local cache = setmetatable({}, {__mode="k"})
  local floor, min, max = math.floor, math.min, math.max
  local function bins(models)
    if cache[models] then return cache[models] end
    local out = {}
    for modelIndex, model in ipairs(models) do
      local c, s = math.cos(model.angle or 0), math.sin(model.angle or 0)
      local triangles={}
      local minX,maxX,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
      for _, part in ipairs(model.parts or {}) do
        local mesh = part.mesh
        if mesh and not part.blended and (part.alpha or 1) >= 1 then
          local vertices = {}
          for i=1,mesh:getVertexCount() do
            local x,y,z = mesh:getVertex(i)
            local vx,vz=x*c+z*s+(model.x or 0), -x*s+z*c+(model.z or 0)
            vertices[i] = {vx, y+(model.y or 0), vz}
            minX,maxX,minZ,maxZ=min(minX,vx),max(maxX,vx),min(minZ,vz),max(maxZ,vz)
          end
          for i=1,#vertices-2,3 do
            local a,b,d = vertices[i],vertices[i+1],vertices[i+2]
            local det = (b[3]-d[3])*(a[1]-d[1])+(d[1]-b[1])*(a[3]-d[3])
            if math.abs(det)>0.01 then
              triangles[#triangles+1]={a,b,d,det,modelIndex}
            end
          end
        end
      end
      -- Small props (signs, flowers and similar decorations) are not
      -- flight surfaces. Retain the terrain and broad structures such as
      -- bridge decks and roofs.
      local width,depth=maxX-minX,maxZ-minZ
      local surfaceModel=modelIndex==1 or math.min(width,depth)>=12 and width*depth>=768
      if surfaceModel then for _,tri in ipairs(triangles) do
        local a,b,d=tri[1],tri[2],tri[3]
        local x1,x2=floor(min(a[1],b[1],d[1])/16),floor(max(a[1],b[1],d[1])/16)
        local z1,z2=floor(min(a[3],b[3],d[3])/16),floor(max(a[3],b[3],d[3])/16)
        for z=z1,z2 do for x=x1,x2 do
          local key=x..":"..z
          out[key]=out[key] or {}
          out[key][#out[key]+1]=tri
        end end
      end end
    end
    cache[models]=out
    return out
  end
  return function(field,p,x,y,fallback,terrainOnly)
    local scene=field.scene
    if not scene or not scene.season or not field.cell then return fallback end
    -- Collision heights can jump at road tiles even when the rendered
    -- surface is continuous. Prefer the mesh whenever it is available.
    local highest=nil
    local cx,cz=floor(x/32),floor(y/32)
    -- Terrain is owned by one block; only props can overhang neighbors.
    local x1,x2,z1,z2=cx-1,cx+1,cz-1,cz+1
    if terrainOnly then
      x1,x2=floor((x+0.5)/32),floor((x+0.5)/32)
      z1,z2=floor((y+0.5)/32),floor((y+0.5)/32)
    end
    for z=z1,z2 do for xx=x1,x2 do
      local index,owner=field:cell(p,xx,z)
      local map=index and field:mapName(owner)
      local zone=map and field:zone(map)
      if zone and zone.matrix==field:zone(p.map).matrix then
        local models=scene:block(index,zone,p)
        local px,pz=(x-(xx*32+15.5))*16,(y-(z*32+15.5))*16
        local tris=bins(models)[floor(px/16)..":"..floor(pz/16)]
        for _, tri in ipairs(tris or {}) do
          local a,b,d,det=tri[1],tri[2],tri[3],tri[4]
          local u=((b[3]-d[3])*(px-d[1])+(d[1]-b[1])*(pz-d[3]))/det
          local v=((d[3]-a[3])*(px-d[1])+(a[1]-d[1])*(pz-d[3]))/det
          if (not terrainOnly or tri[5]==1) and u>=0 and v>=0 and u+v<=1 then
            local h=u*a[2]+v*b[2]+(1-u-v)*d[2]
            if not highest or h>highest then highest=h end
          end
        end
      end
    end end
    return highest or fallback
  end
end
