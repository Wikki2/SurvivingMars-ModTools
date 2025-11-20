SetupVarTable(clutter, "clutter.")

clutter.noisePreset = "ClutterNoise"

IsClutterObj = empty_func

if not clutter.enabled then
	return
end

local cofComponentInstancing = const.cofComponentInstancing
IsClutterObj = function(obj)
	return obj:GetComponentFlags(cofComponentInstancing) ~= 0
end

function ReloadClutterObjectDefs()
	local noiseShown = clutter.noiseShown.show
	clutter.DebugShowNoise(false)
	local clutterActive = clutter.IsActive()
	clutter.Activate(false)
	clutter.ClearObjectDefs()
	local noise = NoisePresets[clutter.noisePreset]
	clutter.SetNoise(noise and noise:GetNoise() or nil)
	local viewInIsolation = clutter.GetDebugData()
	local shouldIsolate = next(viewInIsolation) ~= nil
	ForEachPreset("TerrainObj", function(entry)
		local terrain_idx = GetTerrainTextureIndex(entry.id)
		if not terrain_idx then
			print("once", "Invalid terrain type", entry.id)
			goto continue
		end
		clutter.AddTerrainType(terrain_idx, entry.grass_density, entry.grass_density_override)
		for _, grass_def in ipairs(entry.grass_list) do
			if shouldIsolate and not viewInIsolation[grass_def] then
				goto continue_grass
			end
			local classes = grass_def.ClassWeights
			local sumWeights = 0
			for _, cls in ipairs(classes) do
				sumWeights = sumWeights + cls.Weight
			end
			for _, cls in ipairs(classes) do
				local class = cls.Class
				if class and class~="" and cls.Weight > 0 then
					local color_var_from = grass_def.ColorVarFrom
					local color_var_to = grass_def.ColorVarTo
					if entry._grass_debug_colorize then
						local dbg_color = grass_def:GetDbgColor()
						color_var_from = dbg_color
						color_var_to = dbg_color
					end
				
					clutter.AddObjectDef(class, terrain_idx, 
						grass_def.Weight * cls.Weight / sumWeights, 
						grass_def.NoisePercent, 
						grass_def.TiltWithTerrain, 
						grass_def.PlaceOnWater, 
						grass_def.SizeFrom, 
						grass_def.SizeTo, 
						color_var_from, 
						color_var_to, 
						grass_def.NoiseRange.from, 
						grass_def.NoiseRange.to,
						grass_def.InvertNoise,
						grass_def.NoiseScale
					)
				end
			end
			::continue_grass::
		end
		::continue::
	end)
	clutter.Activate(clutterActive)
	if type(noiseShown) == "table" then
		noiseShown = (not shouldIsolate or viewInIsolation[noiseShown]) and noiseShown
	end
	clutter.DebugShowNoise(noiseShown)
end

function CreateClutterObjects()
	if hr.RenderClutter and CurrentMap then
		clutter.Activate(true)
	end
end

function DestroyClutterObjects()
	clutter.Activate(false)
end

function clutter.GetDebugData()
	local isolatedPresets = {}
	ForEachPreset("TerrainObj", function(entry)
		for _, grass_def in ipairs(entry.grass_list) do
			if grass_def:GetProperty("ViewInIsolation") then
				isolatedPresets[grass_def] = true
			end
		end
	end)
	return isolatedPresets
end

function clutter.DebugDrawObjects(duration)
	local clutterObjs = CurrentMap:MapGet("map", IsClutterObj) or {}
	for _,obj in ipairs(clutterObjs) do
		clutter.DebugDrawInstances(obj, false, duration or 2000)
	end
end

if FirstLoad then
	clutter.noiseShown = { show = false, grid = false }
end
function clutter.DebugShowNoise(show)
	local grid = false
	if show then
		if type(show) == "table" then
			local parentEntry = GetParentTableOfKind(show, "TerrainObj") or false
			local terrain_idx = GetTerrainTextureIndex(parentEntry.id)
			local grass_def = show
			local class = grass_def.ClassWeights[1].Class
			grid = clutter.GetObjDefNoise(class, terrain_idx)
			DbgShowTerrainGrid(grid, nil, nil, nil, nil, nil, 0, 1)
		else
			DbgShowTerrainGrid(clutter.GetNoise(), nil, nil, nil, const.ClutterNoiseStretch and 0 or -const.TypeTileSize)
		end
	else
		DbgShowTerrainGrid(false)
	end
	local prevShown = clutter.noiseShown.show
	clutter.noiseShown.show = show
	clutter.noiseShown.grid = grid
	local defModified = function(def)
		if type(def) == "table" then
			ObjModified(GetParentTableOfKind(def, "TerrainObj"))
			ObjModified(def)
		end
	end
	defModified(prevShown)
	defModified(clutter.noiseShown.show)
end

function OnMsg.PresetSave(class)
	local classdef = g_Classes[class]
	if IsKindOfClasses(classdef, "TerrainObj", "TerrainGrass", "TerrainGrassClass") then
		DelayedCall(nil, 200, ReloadClutterObjectDefs)
	end
end

function OnMsg.GedPropertyEdited(ged_id, object, prop_id, old_value)
	if object.class == "TerrainObj" or 
		object.class == "TerrainGrass" or 
		object.class == "TerrainGrassClass" or
		object.class == "NoisePreset" and object.id == clutter.noisePreset 
	then
		DelayedCall(nil, 200, ReloadClutterObjectDefs)
	end
end

function OnMsg.TerrainTexturesLoaded()
	DelayedCall(nil, 200, ReloadClutterObjectDefs)
end

OnMsg.LoadGame = CreateClutterObjects
OnMsg.CurrentMapChangeDone = CreateClutterObjects
OnMsg.CurrentMapChange = DestroyClutterObjects

function ConvertClutterObjectDefs()
	local clutterActive = clutter.IsActive()
	clutter.Activate(false)
	ForEachPreset("TerrainObj", function(entry)
		local terrain_idx = GetTerrainTextureIndex(entry.id)
		for _, grass_def in ipairs(entry.grass_list) do
			grass_def.NoisePercent = math.abs(grass_def.NoiseWeight)
			grass_def.InvertNoise = grass_def.NoiseWeight > 0
		end
		entry:MarkDirty()
	end)
	TerrainObj:SaveAllCollectAndRun()
	clutter.Activate(clutterActive)
end