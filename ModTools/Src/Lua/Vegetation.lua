local grown_mask = 16
wither_mask = 32 --avoid getobjects to check for color mod
forbid_growth = 64
is_in_seed_cooldown = 128
id_mask = 15

local clr_mask = forbid_growth

local lichen_terrain_types = {44, 45, 43}
local withered_lichen_terrain_type = 52
local withered_tree_terrain_type = 52

local max_objs_per_hex = Platform.pc and 5 or 3
local scaleup_start_scale = 20
local max_perc_terrain_paint_per_lichen = 90
local soil_grid_scale = const.SoilGridScale
local margin = 1000*guim

GameVar("CheatsVegGrowthModifier", 100)
GameVar("TotalNonLichenPlants", 0)
GameVar("veg_growth_cache", {})
GameVar("veg_preset_lookup", false)
GameVar("VegetationGrid", false)
local randomization_grid_side = 64
GameVar("VegetationRandomizationGrid", false)

local max_promoted_trees = 4000
max_promoted_trees_per_hub = 300
local seed_growth_time = const.DayDuration
local drone_pickup_seed_duration = 2000
GameVar("promoted_trees_count", 0)
GameVar("seed_cooldowns", {})
GameVar("state_growing_vegetation_info", {}, weak_keys_meta)
GameVar("vegetaton_state_manage_thread_started", false)
GameVar("NextSpawnAnomally", -1)

function OnMsg.NewMap(map, mapdata)
	if map == MainMap then
		VegetationGrid = NewGrid(map.hex_width, map.hex_height, 8, 0)
		VegetationRandomizationGrid = Vegetation_InitRandomizationGrid(NewGrid(randomization_grid_side, randomization_grid_side, 16, 0))
	end
end

function RollNextSpawnAnomally()
	if UIColony:IsTechResearched("DesignedForestation") then
		NextSpawnAnomally = TotalNonLichenPlants + (NextSpawnAnomally == -1 and (SessionRandom:Random(200) + 51) or (SessionRandom:Random(750) + 251))
	end
end

function GetVegetationMapMargin()
	return margin
end

function ValidateVegPresets()
	local used_ids = {}
	veg_preset_lookup = veg_preset_lookup or {}
	
	ForEachPreset("Vegetation", function(element, group)
		assert(element.grid_id & id_mask ~= 0)
		if not veg_preset_lookup[element.grid_id] then --no overwrite, only new ids
			local meta = getmetatable(element)
			local mod_data = nil
			if rawget(element, "mod") then
				mod_data = element.mod
				element.mod = nil
			end
			setmetatable(element, nil) --get around cpy not wanting to cpy classes
			local cpy = table.copy(element, "deep")
			setmetatable(element, meta)
			setmetatable(cpy, meta)
			element.mod = mod_data
			cpy.mod = mod_data
			veg_preset_lookup[element.grid_id] = cpy
			veg_preset_lookup[element.id] = cpy
			cpy.all_preset_classes = table.copy(element.classes)
			table.iappend(cpy.all_preset_classes, element.beautification_classes)
		end
		
		if not used_ids[element.grid_id] then --check for duplicates
			used_ids[element.grid_id] = element
		else
			assert(false, string.format("Grid id %s used twice in %s and %s", element.grid_id, _InternalTranslate(element.display_name), _InternalTranslate(used_ids[element.grid_id].display_name)))
		end
		
		for _, terrain_name in ipairs(element.terrains_underneath) do
			assert(GetTerrainTextureIndex(terrain_name))
		end
		
		assert(element.min_scale <= element.max_scale)
	end)
end

local veg_shape = {
	point(0, 0),
	point(1, 0),
	point(0, 1),
	point(-1, 1),
	point(-1, 0),
	point(0, -1),
	point(1, -1),
}

--note that chance = chance / dist*dist
local veg_spread_shape = 
{	point(0, -1), point(1, -1), point(-1, 0), point(1, 0), point(-1, 1), point(0, 1),
	point(0, -2), point(1, -2), point(2, -2), point(2, -1), point(2, 0), point(1, 1), point(0, 2), 
	point(-1, 2), point(-2, 2), point(-2, 1), point(-2, 0), point(-1, -1),}

local clr_color = RGBA(100, 100, 100, 0)
veg_tint_colors = {
	trees = {
		-- no change
		RGBA(100, 100, 100, 0),
		RGBA(100, 100, 100, 0),
		RGBA(100, 100, 100, 0),
		-- lighter/darker
		RGBA(80,  80,  80,  0),
		RGBA(105, 105, 105, 0),
		-- color variance
		RGBA(75,  100, 75,  0),
		RGBA(75,  100, 100,  0),
		RGBA(100, 75,  75,  0),
		RGBA(100, 75,  100,  0),
	},
	grass = {
		-- no change
		RGBA(100, 100, 100, 0),
		RGBA(100, 100, 100, 0),
		RGBA(100, 100, 100, 0),
		-- lighter/darker
		RGBA(80,  80,  80,  0),
		RGBA(105, 105, 105, 0),
		-- color variance
		RGBA(105, 75,  75,  0),
		RGBA(105,  105, 75,  0),
		RGBA(75,  75,  105, 0),
		RGBA(100, 100, 105, 0),
		RGBA(100, 105, 100, 0),
		RGBA(105, 100, 100, 0),
	},	
}

function GetVegetationTintColorGroups()
	local t = {false}
	for k, v in pairs(veg_tint_colors) do
		table.insert(t, k)
	end
	
	return t
end

GameVar("g_ResilientVegetationMod", 100)

function CheckMinTerraformingRequirements(preset)
	return Vegetation_CheckMinTerraformingRequirements_C(preset, Terraforming, g_ResilientVegetationMod)
end

local function SetVegetationObjsState(objs, state)
	for _, obj in ipairs(objs) do
		if IsValid(obj) and obj:HasState(state) then
			obj:SetState(state)
		end
	end
end

local function UpdateVegetationGrowthStates(force_grow)
	local cur_time = GameTime()
	for obj, info in pairs(state_growing_vegetation_info) do
		if force_grow or (info.stage_three_gametime and info.stage_three_gametime <= cur_time and info.state and info.state == 2) then
			SetVegetationObjsState(info.objs, "idle4")
			info.state = 3
			state_growing_vegetation_info[obj] = nil
		elseif info.stage_two_gametime and info.stage_two_gametime <= cur_time and info.state and info.state == 1 then
			SetVegetationObjsState(info.objs, "idle3")
			info.state = 2
		elseif info.stage_one_gametime and info.stage_one_gametime <= cur_time and not info.state then
			SetVegetationObjsState(info.objs, "idle2")
			info.state = 1
		end
	end
end

local function ManageVegetationGrowthStates()
	while true do
		Sleep(const.HourDuration * 2)
		UpdateVegetationGrowthStates()
	end
end

DefineClass.VegetationAnimator = {
	__parents = { "Object" },
	flags = { efRemoveUnderConstruction = true },
	
	preset = false, --the thing being grown
	managed_objects = false,
	managed_beautification_objects = false,
	--growth stuff
	last_growth_tick_ts = false,
	current_growth_perc = 0,
	no_cache_on_death = false,
	terrain_type = false,
	--scaleup specific
	final_scale = false,
	--
	applied_sq_mod = 0,
	--total_sq_change = 0,
}

function VegetationAnimator:Init()
	assert(self.preset.all_preset_classes)
end

function VegetationAnimator:GameInit()
	local map = self:GetMap()
	assert(map == MainMap)
	local preset = self.preset
	assert(preset and preset.group ~= "Lichen")
	assert(preset and #preset.classes > 0)
	if not preset or #preset.classes == 0 then
		return
	end
	if not self:IsValidPos() then
		assert(false, "VegetationAnimator on invalid pos")
		return
	end
	
	local setupfs
	if preset.growth_type == "Scaleup" then
		setupfs = function()
			self.final_scale = {}
			for i, obj in ipairs(self.managed_objects) do
				local random_scale = preset.min_scale == preset.max_scale and preset.max_scale or (preset.min_scale + SessionRandom:Random(preset.max_scale - preset.min_scale + 1))
				self.final_scale[i] = Clamp(random_scale, scaleup_start_scale, Max(obj:GetScale(), random_scale))				
			end
		end
	else
		setupfs = empty_func
	end

	if self.current_growth_perc > 0 then
		local objs = map:MapGet(self, "hex", 0, preset.classes)
		local bobjs = map:MapGet(self, "hex", 0, preset.beautification_classes)
		
		self.managed_objects = objs
		self.managed_beautification_objects = bobjs
		setupfs() --setup final scales
	else
		local objects_to_spawn = preset.single_centered_entity and 1 or Clamp(preset.count_per_hex + SessionRandom:Random(preset.random_count_add), 0, max_objs_per_hex)
		local q, r = WorldToHex(self)
		local pts = preset.single_centered_entity and {self:GetPos()} or GetBlueNoisePoints(self, self, objects_to_spawn, 0, const.HexSize - self.preset.hex_margin,
												function(x, y)
													local qq, rr = WorldToHex(x, y)
													return qq == q and rr == r
												end)
		local slope = HexSlope(map, q, r)
		self.managed_objects = {}
		self.managed_beautification_objects = {}
		for _, pt in ipairs(pts) do
			if Platform.developer then
				local qq, rr = WorldToHex(pt)
				assert(q == qq and r == rr)
			end
			
			local cls = table.rand(preset.all_preset_classes)
			local o = PlaceObjectIn(cls, map)
			if table.find(preset.classes, cls) then
				if preset.growth_type == "Popup" then
					local random_scale = preset.min_scale == preset.max_scale and preset.max_scale or (preset.min_scale + SessionRandom:Random(preset.max_scale - preset.min_scale + 1))
					o:SetScale(random_scale)
					local snapped_pos =  map:SnapToTerrain(pt, -100*guim)
					o:SetPos(snapped_pos)
				elseif preset.growth_type == "Scaleup" then
					o:SetScale(scaleup_start_scale)
					o:SetPos(pt:SetInvalidZ())
				elseif preset.growth_type == "States" then
					o:SetPos(pt:SetInvalidZ())
				elseif preset.growth_type == "None" then
					local random_scale = preset.min_scale == preset.max_scale and preset.max_scale or (preset.min_scale + SessionRandom:Random(preset.max_scale - preset.min_scale + 1))
					o:SetScale(random_scale)
					o:SetPos(pt:SetInvalidZ())
				end
				--TODO: mark passsability with a grown invisible tree/obj?
				o:ClearEnumFlags(const.efCollision) --no bb while growing
				o:GenerateFadeDistances()
				table.insert(self.managed_objects, o)
			else --beautification
				local random_scale = preset.beautifications_min_scale == preset.beautifications_max_scale and preset.beautifications_max_scale or (preset.beautifications_min_scale + SessionRandom:Random(preset.beautifications_max_scale - preset.beautifications_min_scale + 1))
				o:SetScale(random_scale)
				o:SetPos(pt:SetInvalidZ())
				table.insert(self.managed_beautification_objects, o)
			end
			
			o:SetAngle(SessionRandom:Random(360) * 60)
			
			if preset.tint_group then
				local c = table.rand(veg_tint_colors[preset.tint_group])
				o:SetColorModifier(c)
			end
			
			if slope > preset.hide_if_slope_above then
				o:ClearEnumFlags(const.efVisible)
			end
		end
		
		setupfs()
		self:SetupManagedObjects()
	end
	
	self:GrowTick()
end

local function GetPopupGrowthData(obj, progress)
	local map = obj:GetMap()
	local op = obj:GetVisualPos()
	local t_height = map:GetHeight(op)
	local bbox = ObjectHierarchyBBox(obj)
	local obj_height = MulDivRound(bbox:sizez(), 100, obj:GetScale()) / 2
	
	local z_offset = MulDivRound(-obj_height, 100 - progress, 100)
	
	op = op:SetZ(t_height + z_offset)
	return op
end

local function GetScaleupGrowthData(obj, progress, final_scale)
	local delta = final_scale - scaleup_start_scale
	return Min(MulDivRound(progress, delta, 100) + scaleup_start_scale, final_scale)
end

function VegetationAnimator:SetupManagedObjects()
	local progress = self.current_growth_perc
	local objs = self.managed_objects
	if self.preset.growth_type == "Popup" then --move from below terrain + 50-100 scale
		for _, obj in ipairs(objs) do
			local op = GetPopupGrowthData(obj, progress)
			obj:SetPos(op)
		end
	elseif self.preset.growth_type == "Scaleup" then --scale up to max
		local fs = self.final_scale
		for i, obj in ipairs(objs) do
			local ns = GetScaleupGrowthData(obj, progress, fs[i])
			obj:SetScale(ns)
		end
	elseif self.preset.growth_type == "States" then
		state_growing_vegetation_info[self] = {objs = objs}
		if not vegetaton_state_manage_thread_started then
			CreateGameTimeThread(ManageVegetationGrowthStates)
			vegetaton_state_manage_thread_started = true
		end
	elseif self.preset.growth_type == "None" then
		--nothing to do
	else
		print("VegetationAnimator:InitManagedObjects() -> unimplemented growth type")
	end
end

GameVar("ScaleupGrowthThread", false)
GameVar("ScaleupGrowthThreadData", {})

local function ScaleupGrowthThreadExec()
	local sleep_t = Platform.pc and 1000 or 10000
	local now = GameTime()
	while #ScaleupGrowthThreadData > 0 do
		for i = #ScaleupGrowthThreadData, 1, -1 do
			local o, from, to, cur, for_t, fs, st = table.unpack(ScaleupGrowthThreadData[i])
			local d = to - from
			if not st then
				--start
				st = GameTime()
				ScaleupGrowthThreadData[i][7] = st
			end
			if not IsValid(o) or d <= 0 then
				table.remove(ScaleupGrowthThreadData, i)
			else	
				local elapsed = now - st
				local new_cur = Min(MulDivRound(elapsed, d, for_t) + from, to)
				local tick_a = new_cur - cur
				
				if tick_a > 0 then
					cur = cur + tick_a
					local s = GetScaleupGrowthData(o, cur, fs)
					if o:GetScale() < s then
						o:SetScale(s)
					end
					if cur >= to then
						table.remove(ScaleupGrowthThreadData, i)
					else
						ScaleupGrowthThreadData[i][4] = cur
					end
				end
			end
		end
		
		Sleep(sleep_t)
		now = GameTime()
	end
	
	ScaleupGrowthThread = false
end

local function AddScaleupGrowObj(o, from, to, cur, for_t, fs)
	local idx = table.find(ScaleupGrowthThreadData, 1, o) or (#ScaleupGrowthThreadData + 1)
	ScaleupGrowthThreadData[idx] = ScaleupGrowthThreadData[idx] or {}
	ScaleupGrowthThreadData[idx][1] = o
	ScaleupGrowthThreadData[idx][2] = from
	ScaleupGrowthThreadData[idx][3] = to
	ScaleupGrowthThreadData[idx][4] = cur
	ScaleupGrowthThreadData[idx][5] = for_t
	ScaleupGrowthThreadData[idx][6] = fs
	ScaleupGrowthThreadData[idx][7] = nil
	
	if not IsValidThread(ScaleupGrowthThread) then
		ScaleupGrowthThread = CreateGameTimeThread(ScaleupGrowthThreadExec)
	end
end

local function RemScaleupGrowObj(o)
	local idx = table.find(ScaleupGrowthThreadData, 1, o)
	if idx then
		table.remove(ScaleupGrowthThreadData, idx)
	end
end

local radius_underneath_veg_to_paint = const.HexSize + MulDivRound(const.HexSize, 3, 3)
local max_perc_of_tile_paint = 90
function VegetationAnimator:TickObjects(to_progress, for_duration, cur_progress)
	if cur_progress == to_progress then return end
	local preset = self.preset
	--grow objects
	local objs = self.managed_objects
	if preset.growth_type == "Popup" then --move from below terrain + 50-100 scale
		for i, obj in ripairs(objs) do
			if IsValid(obj) then
				local op = GetPopupGrowthData(obj, to_progress)
				obj:SetPos(op, for_duration)
			else
				table.remove(objs, i)
			end
		end
		if not next(objs) then
			self.managed_objects = false
		end
	elseif preset.growth_type == "Scaleup" then	--scale up to max
		local fs = self.final_scale
		for i, obj in ripairs(objs) do
			if IsValid(obj) then
				AddScaleupGrowObj(obj, cur_progress, to_progress, cur_progress, for_duration, fs[i])
			else
				table.remove(objs, i)
			end
		end
		if not next(objs) then
			self.managed_objects = false
		end
	elseif preset.growth_type == "States" then
		if state_growing_vegetation_info[self] then
			local total_progress = to_progress - cur_progress
			local cur_gametime = GameTime()
			if 33 > cur_progress and 33 < to_progress and not state_growing_vegetation_info[self].stage_one_gametime then
				state_growing_vegetation_info[self].stage_one_gametime = cur_gametime + MulDivRound( 33 - cur_progress, for_duration, total_progress)
			end
			if 66 > cur_progress and 66 < to_progress and not state_growing_vegetation_info[self].stage_two_gametime then
				state_growing_vegetation_info[self].stage_two_gametime = cur_gametime + MulDivRound( 66 - cur_progress, for_duration, total_progress)
			end
			if to_progress == 100 and not state_growing_vegetation_info[self].stage_three_gametime then
				state_growing_vegetation_info[self].stage_three_gametime = cur_gametime + for_duration
			end
		end
	elseif preset.growth_type == "None" then
		--nothing to do
	else
		print("VegetationAnimator:TickObjects() -> unimplemented growth type")
	end
	
	self:PaintTerrain(cur_progress, to_progress, preset)
	self:PaintSoilGrid()
end

function VegetationAnimator:PaintTerrain(cur_progress, to_progress, preset)
	preset = preset or self.preset
	if self.terrain_type or #preset.terrains_underneath > 0 then
		local tt = self.terrain_type
		if not tt then
			tt = GetTerrainTextureIndex(SessionRandom:TableRand(preset.terrains_underneath)) or -1
			self.terrain_type = tt
		end
		if tt ~= -1 then
			local q, r = WorldToHex(self)
			local seed = xxhash64(q, r)
			local half = cur_progress + (to_progress - cur_progress) / 2
			SetTerrainTypeCircleRandomPercentage(self, 
						self:GetPos(),
						radius_underneath_veg_to_paint, 
						Min(half + 1, max_perc_of_tile_paint), --ep
						Max(cur_progress - half, 0), --sp
						seed, tt)
		end
	end
end

function VegetationAnimator:PaintSoilGrid()
	local d = Min(self.current_growth_perc, 100) - self.applied_sq_mod
	if d > 0 then
		local preset = self.preset
		self.applied_sq_mod = self.current_growth_perc
		local lcl = MulDivRound(preset.add_local_soil_quality_on_grown, d, 100)
		local nbr = MulDivRound(preset.add_neighbor_soil_quality_on_grown, d, 100)
		local q, r = WorldToHex(self)
		--self.total_sq_change = self.total_sq_change + lcl
		--print("tick paint soilgrid", "d", d, "lcl", lcl, "nbr", nbr)
		--print("self.total_sq_change",self.total_sq_change, "self.current_growth_perc", self.current_growth_perc)
		if lcl ~= 0 or nbr ~= 0 then
			local lcl_to_apply = lcl - nbr --nbr will get applied in mid so apply only partially
			if lcl_to_apply ~= 0 then
				SoilAdd(q, r, lcl_to_apply)
			end
			if nbr ~= 0 then
				SoilAdd(q, r, nbr, veg_shape, preset.soil_quality_fall_off_range)
			end
			OnSoilGridChanged()
		end
	end
end

GameVar("VegObjsToKill", false)
function KillVegObjs()
	for i = 1, #VegObjsToKill do
		local o = VegObjsToKill[i]
		if IsValid(o) then
			DoneObject(o)
		end
	end
	VegObjsToKill = false
end

function AppendVegObjsToKill(objs)
	local t = VegObjsToKill or {}
	VegObjsToKill = t
	for i = 1, #objs do
		t[#t + 1] = objs[i]
	end
end

function VegetationAnimator:CloneManagedObjects()
	local map = self:GetMap()
	local objs = self.managed_objects
	local new_objs = {}
	self.managed_objects = false
	local idx
	local q, r = WorldToHex(self)
	local slope = HexSlope(map, q, r)
	for i, o in ripairs(objs) do
		if IsValid(o) then
			local p = o:GetVisualPos()
			local s = o:GetScale()
			local e = o:GetEntity()
			local a = o:GetAngle()
			local state = o:GetState()
			local cm = o:GetColorModifier()
			
			o = PlaceObjectIn(o.class, self)
			o:SetPos(p)
			o:SetScale(s)
			o:SetAngle(a)
			o:SetState(state)
			o:SetColorModifier(cm)
			if slope > self.preset.hide_if_slope_above then
				o:ClearEnumFlags(const.efVisible + const.efCollision)
			end
			new_objs[#new_objs + 1] = o
			if self.preset.growth_type == "Scaleup" then
				idx = idx and (idx - 1) or table.find(ScaleupGrowthThreadData, 1, o)
				idx = ScaleupGrowthThreadData[idx] == o and idx or table.find(ScaleupGrowthThreadData, 1, o)
				if idx then
					table.remove(ScaleupGrowthThreadData, i)
				end
			end
		else
			table.remove(objs, i)
		end
	end
	if self.preset.growth_type == "States" and state_growing_vegetation_info[self] then
		state_growing_vegetation_info[self].objs = new_objs
	end
	AppendVegObjsToKill(objs)
end

local HexToStorage = HexToStorage
local StorageToHex = StorageToHex

function VegetationAnimator:Done(done_map)
	if done_map then return end
	local q, r = WorldToHex(self)
	local map = self:GetMap()
	local object_hex_grid = map.object_hex_grid
	local hex_obj = object_hex_grid:GetObject(q, r)
	assert(not self.managed_objects or self.no_cache_on_death or hex_obj)
	self:PaintSoilGrid()
	local x, y = HexToStorage(q, r)
	local cache_id = x + y*map.hex_width
	self:UpdateTimers()
	if self.current_growth_perc < 100 then
		local cache = self.current_growth_perc > 0 and not self.no_cache_on_death
		cache = cache and not (self.preset.group ~= "Vegetable" and hex_obj
										or object_hex_grid:GetObject(q, r, nil, "OpenFarmBase"))
		if cache then
			veg_growth_cache[cache_id] = self.current_growth_perc
		end
	else
		--grown
		veg_growth_cache[cache_id] = nil
		local d = VegetationGrid:get(x, y)
		if DoesContainVegetation(d) then --else plant is dead
			VegetationGrid:set(x, y, d | grown_mask)
			self:PaintTerrain(100, 200)
		end
	end
end

function VegetationAnimator:GetTotalGrowthTime() --ms
	--return GetTotalGrowthTime(self.preset)
	local preset = self.preset
	local growth_stim = UIColony:IsTechResearched("GrowthStimulators")
	return MulDivRound(MulDivRound(g_Consts.VegetationGrowthMultiplier, preset.growth_time, 100 * (growth_stim and 1 or 2)),
							100, CheatsVegGrowthModifier)
end

function VegetationAnimator:UpdateTimers()
	local now = GameTime()
	local total = self:GetTotalGrowthTime()
	local cur_g_tick = self.current_growth_perc
	local last_update = (self.last_growth_tick_ts or now)
	
	--update timer
	local elapsed = now - last_update
	local perc_increment = MulDivRound(elapsed, 100, total)
	cur_g_tick = cur_g_tick + perc_increment
	self.current_growth_perc = cur_g_tick
	self.last_growth_tick_ts = now
	assert(cur_g_tick >= 0)
	return total, cur_g_tick
end

function VegetationAnimator:GrowTick()
	local total, cur_g_tick = self:UpdateTimers()
	
	--lerp objs to next tick
	local tick_t = const.DayDuration
	local one_tick = MulDivRound(tick_t, 100, total)
	local progress_to = one_tick + cur_g_tick
	if progress_to > 100 then
		local remaining = 100 - cur_g_tick
		progress_to = 100
		tick_t = (tick_t * remaining) / one_tick
	end
	local cur_progress = cur_g_tick
	if tick_t > 0 then
		self:TickObjects(progress_to, tick_t, cur_progress)
	end
end

function PlaceVegetation(map, q, r, preset, existing_preset, fully_grown, ignore_asserts) --TODO: fully grown
	assert(map == MainMap)
	local data = preset.grid_id & id_mask
	if veg_preset_lookup[data] ~= preset then
		assert(false, "Unexisting veg preset used!")
		return
	end
	
	local x, y = HexToStorage(q, r)
	local p = point(HexToWorld(q, r))
	
	assert(map.Height > p:y() and map.Width > p:x())
	if existing_preset then
		KillVegetationInHex(q, r, p, "skip_terrain_paint")
	end

	if not ignore_asserts then
		assert(map:MapCount(p, const.HexSize, "VegetationTaskRequester") == 0)
		assert(map:MapCount(p, const.HexSize, "VegetationAnimator") == 0)
	end
	-- NOTE: apparently "hex", 0 does not mean "same hex" but just radius in hexes
	map:MapDelete(p, "hex", 0, const.efRemoveUnderConstruction, function(obj)
		local obj_q, obj_r = WorldToHex(obj)

		return obj_q == q and obj_r == r
	end)
	
	local odata = VegetationGrid:get(x, y)
	assert((odata & forbid_growth) == 0)
	data = data | (odata & clr_mask)
	VegetationGrid:set(x, y, data)
	
	if preset.group ~= "Lichen" then
		--place growth obj
		local o = PlaceObjectIn("VegetationAnimator", map, {preset = preset})
		o:SetPos(point(HexToWorld(q, r)))
		TotalNonLichenPlants = TotalNonLichenPlants + 1
	else --lichen
		local seed = xxhash64(q, r)
		local end_amount = Min(50, max_perc_terrain_paint_per_lichen)
		local start_amount = 0
		local t1, t2
		local h = map:GetHeight(p)
		if h <= 15000 then
			t1, t2 = lichen_terrain_types[2], lichen_terrain_types[3]
		else
			t1, t2 = lichen_terrain_types[1], lichen_terrain_types[2]
		end
		SetTerrainTypeCircleRandomPercentage(map, p, const.HexSize, end_amount, start_amount, seed, t1, t2)
	end
	Msg("VegetationPlanted", preset.group)
end

GameVar("VegUpdateThread", false)
GameVar("dbg_ForceWither", false)
GameVar("dbg_IgnoreReqs", false)
local half_sol = const.DayDuration / 2

function StopVegGrowThread()
	if IsValidThread(VegUpdateThread) then
		DeleteThread(VegUpdateThread)
	end
end

function StartVegGrowThread(map)
	StopVegGrowThread()
	if not IsGameRuleActive("NoTerraforming") and GetEnvironment(map) == "Surface" then
		VegUpdateThread = map:CreateGameTimeThread(VegUpdateThreadExec)
	end
end

function OnMsg.NewMapLoaded(map, mapdata)
	if map == MainMap then
		StartVegGrowThread(map)
		Vegetation_MarkObstacles(MainMap, VegetationGrid, forbid_growth)
	end
end

function OnMsg.PostLoadGame()
	if MainMap then
		Vegetation_MarkObstacles(MainMap, VegetationGrid, forbid_growth)
	end
end

function DoesContainVegetationInHex(q, r)
	local x, y = HexToStorage(q, r)
	local data = VegetationGrid:get(x, y)
	return DoesContainVegetation(data)
end

function DoesContainVegetation(data)
	return (data & ~clr_mask) ~= 0
end

function CanPlaceStockpileOnVegetation(map, q, r)
	if map == MainMap then
		local sx, sy = HexToStorage(q, r)
		local data = VegetationGrid:get(sx, sy)
		if DoesContainVegetation(data) then
			local id = data & id_mask
			local preset = veg_preset_lookup[id]
			if preset and (preset.group == "Tree" or preset.group == "Vegetable") then
				return false
			end
		end
	end
	return true
end

local all_types
local function PlaceRandomEffectDeposit(q, r, map)
	all_types = all_types or ClassDescendantsList("EffectDeposit")
	local effect_type = table.rand(all_types)
	local deposit = PlaceEffectDeposit(effect_type, {}, map)
	assert(deposit)
	deposit:SetRevealed(true)
	deposit:SetPos(point(HexToWorld(q, r)))
end

function dbg_FindProblemsInGrid()
	PauseInfiniteLoopDetection("dbgveg")
	local map = MainMap
	local twidth, theight = map.Width, map.Height
	for x = 1, map.hex_width do
		for y = 1, map.hex_width do
			local q = x - y / 2
			local r = y
			local wx, wy = HexToWorld(q, r)
			
			if twidth > wx and theight > wy then
				local data = VegetationGrid:get(x, y)
				local preset_id
				local preset
				
				if DoesContainVegetation(data) then
					--plant growth/wither
					preset_id = data & id_mask
					preset = veg_preset_lookup[preset_id]
					if preset.group ~= "Lichen" then
						local nobjs = map:MapGet(point(wx, wy), "hex", 0, table.unpack(preset.classes))
						local ents = {}
						for i = 1, #preset.classes do
							 table.insert(ents, preset.classes[i].entity)
						end
						local oobjs = map:MapGet(point(wx, wy), const.HexSize, table.unpack(ents))
						for i = #oobjs, 1, -1 do
							local qq, rr = WorldToHex(oobjs[i])
							if q ~= qq or r ~= rr then
								table.remove(oobjs, i)
							end
						end
						
						if not (oobjs and oobjs[1]) and
							not (nobjs and nobjs[1]) then
							ShowMe(point(wx, wy))
							assert(false)
						end
					end
				end
			end
		end
	end
	ResumeInfiniteLoopDetection("dbgveg")
end

function dbg_FindTRProblemsInGrid()
	PauseInfiniteLoopDetection("dbgveg")
	local map = MainMap
	local twidth, theight = map.Width, map.Height
	local hex_width, hex_height = map.hex_width, map.hex_height
	for x = 1, hex_width do
		for y = 1, hex_height do
			local q = x - y / 2
			local r = y
			local wx, wy = HexToWorld(q, r)
			
			if twidth > wx and theight > wy then
				local data = VegetationGrid:get(x, y)
				local preset_id
				local preset
				
				if DoesContainVegetation(data) then
					--plant growth/wither
					preset_id = data & id_mask
					preset = veg_preset_lookup[preset_id]
					if preset.group ~= "Lichen" then
						local is_in_cd = (data & is_in_seed_cooldown) == is_in_seed_cooldown
						if is_in_cd then
							local key = x + y*hex_width
							is_in_cd = not not seed_cooldowns[key]
							if not is_in_cd then
								local req_obj = map:MapGet(point(wx, wy), const.HexSize, "VegetationTaskRequester")
								if not (req_obj and req_obj[1] and #req_obj == 1) then
									ShowMe(point(wx, wy))
									assert(false)
								end
							end
						else
							local req_obj = map:MapGet(point(wx, wy), const.HexSize, "VegetationTaskRequester")
							if req_obj and req_obj[1] then
								ShowMe(point(wx, wy))
								assert(false)
							end
							
							local key = x + y*hex_width
							if seed_cooldowns[key] then
								ShowMe(point(wx, wy))
								assert(not seed_cooldowns[key])
							end
						end
					end
				end
			end
		end
	end
	ResumeInfiniteLoopDetection("dbgveg")
end

local min_growing_trees = 1
local max_growing_trees = 25
local chance_for_line_spread = 60

function Lua_ProcessVegBatch(map, VegetationGrid, SoilGrid, heat_grid, object_hex_grid, landscape_grid, VegetationRandomizationGrid, veg_preset_lookup, veg_growth_cache, seed_cooldowns, 
										offset, cp, total_elements, batch_size, hex_width, hex_height, twidth, theight, randomization_grid_side,
										timer, plants_grown_today, daily_growth_limit, heat_map_border, heat_grid_tile, trees_rdy_to_produce, tech_martianveg, tech_growthstim)
	local animators_to_tick = {}
	local plants_to_place = {}
	local anomalies_to_place = {}
	--soil
	local soil_grid_chaned = false
	local soil_grid_zero = const.SoilZeroTarget
	local soil_grid_scale = const.SoilGridScale
	--heat
	--local heat_map_border = const.HeatGridBorder
	--local heat_grid_tile = const.HeatGridTileSize
	local heat_max_heat = const.MaxHeat
	
	local max_quadrants_x = hex_width / randomization_grid_side
	local max_quadrants_y = hex_height / randomization_grid_side
	
	for i = 1, batch_size do
		local idx = offset % total_elements
		local x = idx % hex_width
		local y = idx / hex_width
		
		local qx = x / randomization_grid_side
		local qy = y / randomization_grid_side
		if qx ~= max_quadrants_x and qy ~= max_quadrants_y then --cant shuffle edge quadrants unless they fit perfectly
			local shuffle_idx = VegetationRandomizationGrid:get(x % randomization_grid_side, y % randomization_grid_side)
			local sx = shuffle_idx % randomization_grid_side
			local sy = shuffle_idx / randomization_grid_side
			x = sx + (qx * randomization_grid_side)
			y = sy + (qy * randomization_grid_side)
		end
		
		local q = x - y / 2
		local r = y
		local wx, wy = HexToWorld(map, q, r)
		
		if twidth > wx and theight > wy then
			--DbgAddVector(point(wx, wy), 100*guim, RGB(0, 255, 0))
			local data = VegetationGrid:get(x, y)
			local soil_quality = (SoilGrid:get(q + r/2, r) - soil_grid_zero) / soil_grid_scale
			local heat = heat_grid and heat_grid:get((wx - heat_map_border) / heat_grid_tile, (wy - heat_map_border) / heat_grid_tile) or heat_max_heat
			local slope = HexSlope(q, r)
			local preset_id
			local preset
			local all_preset_classes
			
			if (data & ~clr_mask) ~= 0 and (data & id_mask) == 0 then
				--temp compat code, rem asap
				data = data & clr_mask
				VegetationGrid:set(x, y, data)
			end
			
			if (data & ~clr_mask) ~= 0 then
				--plant growth/wither
				preset_id = data & id_mask
				preset = veg_preset_lookup[preset_id]
				assert(preset)
				all_preset_classes = preset.all_preset_classes
				assert(all_preset_classes)
				local reqs_met = Vegetation_CheckRequirements(preset, soil_quality, heat, slope)
				local is_growing = (data & grown_mask) == 0
				local is_withering = (data & wither_mask) == wither_mask
				local cache_key = x + y*hex_width
				local pt_world_pos = point(wx, wy)
				local tint_group = preset.tint_group
				
				if reqs_met then --grow
					if is_withering then
						data = data & ~wither_mask
						VegetationGrid:set(x, y, data)
						if preset.group ~= "Lichen" then
							local objs = map:MapGet(pt_world_pos, "hex", 0, all_preset_classes)
							assert(objs and #objs > 0)
							for i = 1, #objs do
								local color = not tint_group and clr_color
													or table.rand(veg_tint_colors[tint_group])
								objs[i]:SetColorModifier(color)
							end
							if is_growing then
								local grown_amount_perc = veg_growth_cache[cache_key] or 0
								assert(grown_amount_perc > 0)
								local o = PlaceObjectIn("VegetationAnimator", map, {
									preset = preset,
									current_growth_perc = grown_amount_perc,
									applied_sq_mod = grown_amount_perc,
								})
								o:SetPos(pt_world_pos)
								veg_growth_cache[cache_key] = nil
							end
						end
					end
					if is_growing then
						if preset.group == "Lichen" then
							local t1, t2
							local h = map:GetHeight(pt_world_pos)
							if h <= 15000 then
								t1, t2 = lichen_terrain_types[2], lichen_terrain_types[3]
							else
								t1, t2 = lichen_terrain_types[1], lichen_terrain_types[2]
							end
							local hits, total = CountTerrainTypeInRadius(map, pt_world_pos, const.HexSize, t1, t2)
							local lg = MulDivTrunc(hits, 100, total)
							local lp = Max(0, lg - 50) * 2
							local growth_stim = tech_growthstim
							local gt = MulDivRound(MulDivRound(g_Consts.VegetationGrowthMultiplier, preset.growth_time, 
																		100 * (growth_stim and 1 or 2)),
																		100, CheatsVegGrowthModifier)
							local ticks_to_grow = DivCeil(gt, half_sol)
							local ticks_grown = MulDivRound(lp, ticks_to_grow, 100)
							local next_perc =  MulDivRound(ticks_grown + 1, 100, ticks_to_grow)
							local pos_seed = xxhash64(q, r)
							local end_amount = Min((next_perc / 2) + 50, max_perc_terrain_paint_per_lichen)
							local start_amount = Min(lg - 15, max_perc_terrain_paint_per_lichen - 1)
							SetTerrainTypeCircleRandomPercentage(map, pt_world_pos, const.HexSize, end_amount, start_amount, pos_seed, t1, t2)
							--print("cur tick", ticks_grown, "max ticks", ticks_to_grow, "local_soil_step")
							if next_perc >= 100 then
								local local_soil_step = preset.add_local_soil_quality_on_grown / ticks_to_grow
								local nbr_soil_step = preset.add_neighbor_soil_quality_on_grown / ticks_to_grow
								--print("cur tick", ticks_grown, "max ticks", ticks_to_grow, "local_soil_step", local_soil_step, "nbr_soil_step", nbr_soil_step)
								if local_soil_step ~= 0 or nbr_soil_step ~= 0 then
									local lcl_to_apply = local_soil_step - nbr_soil_step --nbr will get applied in mid so apply only partially
									if lcl_to_apply ~= 0 then
										--SoilAdd(q, r, lcl_to_apply)
										Soil_Add(SoilGrid, q, r, lcl_to_apply)
									end
									if nbr_soil_step ~= 0 then
										--SoilAdd(q, r, nbr_soil_step, veg_shape, preset.soil_quality_fall_off_range, 0, 100 * soil_grid_scale)
										Soil_Add(SoilGrid, q, r, nbr_soil_step, veg_shape, preset.soil_quality_fall_off_range, 0, 100 * soil_grid_scale)
									end
									soil_grid_chaned = true
								end
							
								data = data | grown_mask
								VegetationGrid:set(x, y, data)
							end
						elseif not is_withering then --obj just got recreated, it will auto tick
							local o = map:MapGet(pt_world_pos, "hex", 0, "VegetationAnimator")
							assert(o and o[1] and IsValid(o[1]))
							o = o[1]
							animators_to_tick[#animators_to_tick + 1] = o
						end
					else --if grown
						--seeds
						if tech_martianveg 
							and not (wx < margin or wy < margin or 
							(twidth - wx) < margin or (theight - wy) < margin)
							and promoted_trees_count < max_promoted_trees
							and preset.output_amount > 0 then
							--check cooldown
							if (data & is_in_seed_cooldown) == is_in_seed_cooldown then
								local ts = (seed_cooldowns[cache_key] or GameTime())
								if GameTime() - ts >= seed_growth_time then
									data = data & ~is_in_seed_cooldown
									VegetationGrid:set(x, y, data)
									seed_cooldowns[cache_key] = nil
									trees_rdy_to_produce = trees_rdy_to_produce + 1
									assert(map:MapCount(pt_world_pos, const.HexSize, "VegetationTaskRequester") == 0)
								end
							else
								trees_rdy_to_produce = trees_rdy_to_produce + 1
							end
						end
					end
				else --if not reqs_met -> wither
					if not is_withering then
						data = data | wither_mask
						VegetationGrid:set(x, y, data)
						if is_growing and preset.group ~= "Lichen" then
							local o = map:MapGet(pt_world_pos, "hex", 0, "VegetationAnimator")
							assert(o and o[1])
							o = o[1]
							o:CloneManagedObjects()
							DoneObject(o)
						end
						if (data & is_in_seed_cooldown) == is_in_seed_cooldown then
							if not seed_cooldowns[cache_key] then
								local o = map:MapGet(pt_world_pos, "hex", 0, "VegetationTaskRequester")
								assert(o and o[1] and #o == 1)
								o = o[1]
								o.apply_cooldown = false
								DoneObject(o)
								
								data = data & ~is_in_seed_cooldown
								VegetationGrid:set(x, y, data)
							end
						end
						
						if tint_group then
							local objs = map:MapGet(pt_world_pos, "hex", 0, all_preset_classes)
							for i = 1, #objs do
								objs[1]:SetColorModifier(clr_color)
							end
						end
					end
					
					local tt = preset.durability
					local ticks_to_wither = DivCeil(tt, half_sol)
					if preset.group ~= "Lichen" then
						local objs = map:MapGet(pt_world_pos, "hex", 0, all_preset_classes)
						assert(objs and #objs > 0)
						local obj = objs[1]
						local dc = preset.death_color
						local cc = obj:GetColorModifier()
						
						local dcr, dcg, dcb = GetRGB(dc)
						local clrcr, clrcg, clrcb = GetRGB(clr_color)
						local ccr, ccg, ccb = GetRGB(cc)
						local td1 = abs(dcr - clrcr)
						local td2 = abs(dcg - clrcg)
						local td3 = abs(dcb - clrcb)
						local cur_tick = 0
						if td1 > td2 and td2 > td3 then
							cur_tick = MulDivRound( abs(ccr - clrcr), ticks_to_wither, td1 )
						elseif td2 > td3 then
							cur_tick = MulDivRound( abs(ccg - clrcg), ticks_to_wither, td2 )
						else --td3 then
							assert(td3 >= ticks_to_wither, "death color does not provide enough delta from clear color for animation")
							cur_tick = MulDivRound( abs(ccb - clrcg), ticks_to_wither, td3 )
						end
						
						if cur_tick >= ticks_to_wither then
							--trees die here
							SetTerrainTypeCircleRandomPercentage(map, pt_world_pos, radius_underneath_veg_to_paint, 100, 0, 0, withered_tree_terrain_type)
							
							if preset.remains_on_wither then
								--TODO: set withered state
								for i = #objs, 1, -1 do
									objs[i]:SetEnumFlags(const.efRemoveUnderConstruction)
								end
							else
								for i = #objs, 1, -1 do
									DoneObject(objs[i])
								end
							end
							if is_growing then
								veg_growth_cache[cache_key] = nil
							end
							
							if (data & is_in_seed_cooldown) == is_in_seed_cooldown then
								seed_cooldowns[cache_key] = nil
							end
							
							VegetationGrid:set(x, y, data & clr_mask)
							assert(map:MapCount(pt_world_pos, const.HexSize, "VegetationTaskRequester") == 0)
							assert(map:MapCount(pt_world_pos, const.HexSize, "VegetationAnimator") == 0)
							TotalNonLichenPlants = TotalNonLichenPlants - 1
						else
							local inc = SessionRandom:Random(ticks_to_wither - cur_tick) + 1
							cur_tick = cur_tick + inc
							local r = clrcr + MulDivRound(td1, cur_tick, ticks_to_wither) * (dcr >= clrcr and 1 or -1)
							local g = clrcg + MulDivRound(td2, cur_tick, ticks_to_wither) * (dcg >= clrcg and 1 or -1)
							local b = clrcb + MulDivRound(td3, cur_tick, ticks_to_wither) * (dcb >= clrcb and 1 or -1)
							local nc = RGBA(r, g, b, 0)
							for i = 1, #objs do
								objs[i]:SetColorModifier(nc)
							end
						end
					else --lichens wither here
						local t1, t2
						local h = map:GetHeight(pt_world_pos)
						if h <= 15000 then
							t1, t2 = lichen_terrain_types[2], lichen_terrain_types[3]
						else
							t1, t2 = lichen_terrain_types[1], lichen_terrain_types[2]
						end
						local hits, total = CountTerrainTypeInRadius(map, pt_world_pos, const.HexSize, t1, t2)
						local lg = MulDivRound(hits, 100, total)
						local ticks_withered = Min(MulDivTrunc(lg + 1, ticks_to_wither, 100) + 1, ticks_to_wither)
						local amount_left = 1 == ticks_withered and 0 or Max(MulDivRound(ticks_withered - 1, 100, ticks_to_wither) - 10, 0)
						local end_amount = Min(Max(MulDivRound(ticks_withered, 100, ticks_to_wither), lg + 15) + 10, 100)
						local pos_seed = xxhash64(q, r)
						local start_amount = Min(amount_left, max_perc_terrain_paint_per_lichen - 1)
						end_amount = Min(end_amount, max_perc_terrain_paint_per_lichen)
						SetTerrainTypeCircleRandomPercentage(map, pt_world_pos, const.HexSize, end_amount, start_amount, pos_seed, withered_lichen_terrain_type)

						if amount_left <= 0 then
							VegetationGrid:set(x, y, data & clr_mask)
						end
					end
				end
			end
			
			if timer % 2 == 0 and plants_grown_today < daily_growth_limit then
				--plant spread
				local is_empty = CanVegetationGrowAt(map, data, q, r)
				if is_empty then
					local nplants
					local has_tree_nearby = false
					local spread_in_one_dir_only = SessionRandom:Random(100) <= chance_for_line_spread
					
					for dir, neighbour in ipairs(HexNeighbours) do
						local qq = q + neighbour:x()
						local rr = r + neighbour:y()
						local ndata = VegetationGrid:get(qq + rr/2, rr)
						if DoesContainVegetation(ndata) then
							local npreset_id = ndata & id_mask
							--local nis_growing = (ndata & grown_mask) == 0
							local npreset = veg_preset_lookup[npreset_id]
							if Vegetation_CheckRequirements(npreset, soil_quality, heat, slope) and 
								(not preset or (preset ~= npreset and preset.procreate_strength < npreset.procreate_strength)) then
								--not nis_growing then --should plants spread while growing?
								nplants = nplants or {}
								if spread_in_one_dir_only then
									nplants[npreset] = not nplants[npreset] and npreset.spread_chance * 6 or 0
								else
									nplants[npreset] = (nplants[npreset] or 0) + npreset.spread_chance --diff chance for non empty tiles?
								end
								has_tree_nearby = has_tree_nearby or npreset.group == "Tree"
							end
						end
					end
					
					if nplants then
						local roll = SessionRandom:Random(1000) -- in promils
						local buildable = map.buildable
						for p, c in pairs(nplants) do
							if roll < c * 10 then
								if not (has_tree_nearby and NextSpawnAnomally > 0 and TotalNonLichenPlants >= NextSpawnAnomally
									and #anomalies_to_place == 0 and buildable:IsBuildable(q, r)) then
									plants_to_place[#plants_to_place + 1] = {q, r, p, preset}
									plants_grown_today = plants_grown_today + 1
								else
									--"Designed Forestation" breakthrough effect
									anomalies_to_place[#anomalies_to_place + 1] = {q, r}
								end
								break
							end
						end
					end
				end
			end
		end
		offset = offset + cp
	end
	
	return offset, plants_grown_today, animators_to_tick, plants_to_place, trees_rdy_to_produce, anomalies_to_place, soil_grid_chaned
end

local use_lua = false

function VegUpdateThreadExec()
	ValidateVegPresets()
	Vegetation_ShuffleRandomizationGrid(VegetationRandomizationGrid)
	RollNextSpawnAnomally()

	local map = MainMap
	local object_hex_grid = map.object_hex_grid
	local heat_grid = map.heat_grid.grid
	local landscape_grid = map.landscape_grid

	--
	local batch_idx = 1
	local total_elements = map.hex_width * map.hex_height
	local batch_size = 1024
	local num_batches = (total_elements / batch_size) + 1
	local sleep_t = (const.DayDuration / 2) / num_batches
	--
	local seed = BraidRandom(SessionRandom:Random())
	seed = abs(seed)
	local cp = GetCoPrime(total_elements, seed)
	local offset = seed
	--
	local timer = 0
	local daily_growth_limit = SessionRandom:Random(50) + 1
	local plants_grown_today = 0
	--
	local trees_rdy_to_produce = 0
	--
	local heat_grid_border = const.HeatGridBorder
	local heat_grid_tile = const.HeatGridTileSize
	local unbuildable_z = buildUnbuildableZ()
	
	while true do
		local unlocked_martian_vegetation = UIColony:IsTechResearched("MartianVegetation") or false
		local unlocked_growth_stimuli = UIColony:IsTechResearched("GrowthStimulators") or false

		------------------------------------------
		local animators_to_tick, plants_to_place, anomalies_to_place, animators_to_kill, soil_grid_chaned
		if use_lua then
			offset, plants_grown_today, animators_to_tick, plants_to_place, trees_rdy_to_produce, anomalies_to_place, soil_grid_chaned =
			Lua_ProcessVegBatch(map, VegetationGrid, SoilGrid, heat_grid, object_hex_grid, landscape_grid, VegetationRandomizationGrid, veg_preset_lookup, veg_growth_cache, seed_cooldowns, 
											offset, cp, total_elements, batch_size, map.hex_width, map.hex_height, map.Width, map.Height, randomization_grid_side,
											timer, plants_grown_today, daily_growth_limit, heat_grid_border, heat_grid_tile, trees_rdy_to_produce, unlocked_martian_vegetation, unlocked_growth_stimuli)
		else
			animators_to_tick, animators_to_kill, plants_to_place, anomalies_to_place, 
				soil_grid_chaned, offset, plants_grown_today, trees_rdy_to_produce, TotalNonLichenPlants =
			Vegetation_ProcessVegBatch(map, VegetationGrid, SoilGrid, heat_grid, object_hex_grid, landscape_grid, VegetationRandomizationGrid, map.buildable.z_grid,
				veg_preset_lookup, veg_growth_cache, seed_cooldowns, veg_tint_colors, lichen_terrain_types,
				veg_shape, veg_spread_shape, offset, cp, total_elements, batch_size, map.hex_width, map.hex_height, map.Width, map.Height, randomization_grid_side,
				timer, plants_grown_today, daily_growth_limit, heat_grid_border, heat_grid_tile, g_Consts.VegetationGrowthMultiplier, CheatsVegGrowthModifier,
				half_sol, max_perc_terrain_paint_per_lichen, promoted_trees_count, max_promoted_trees, trees_rdy_to_produce, seed_growth_time,
				withered_tree_terrain_type, withered_lichen_terrain_type, TotalNonLichenPlants, NextSpawnAnomally,
				unbuildable_z, unlocked_martian_vegetation, unlocked_growth_stimuli)
		end
		------------------------------------------

		for i = 1, #animators_to_tick do
			local o = animators_to_tick[i]
			o:GrowTick()
			if o.current_growth_perc >= 100 then
				o:CloneManagedObjects()
				DoneObject(o)
			end
		end

		for i = 1, #animators_to_kill do
			local o = animators_to_kill[i]
			o:CloneManagedObjects()
			DoneObject(o)
		end
		
		local foci = {}
		for i = 1, #plants_to_place do
			local d = plants_to_place[i]
			PlaceVegetation(map, d[1], d[2], d[3], d[4])
			if d[5] then
				foci[d[5]] = (foci[d[5]] or 0) + 1
			end
		end
		
		for f, count in pairs(foci) do
			--print("spawned stuff", count, "to_spawn", f.to_spawn, "spawned", f.spawned, "spawned_this_tick", f.spawned_this_tick)
			f:OnSpawned()
		end
		
		if #anomalies_to_place > 0 then
			for i = 1, #anomalies_to_place do
				local d = anomalies_to_place[i]
				PlaceRandomEffectDeposit(d[1], d[2], map)
			end
			
			RollNextSpawnAnomally()
		end
		
		if soil_grid_chaned then
			OnSoilGridChanged()
		end
		
		if VegObjsToKill and #VegObjsToKill > 0 then
			KillVegObjs()
		end
		------------------------------------------
		batch_idx = batch_idx + 1
		if batch_idx > num_batches then
			--print("plants_grown_today", plants_grown_today, "daily_growth_limit", daily_growth_limit)
			--DbgClear()
			
			Vegetation_ShuffleRandomizationGrid(VegetationRandomizationGrid)
			batch_idx = 1
			timer = timer + 1
			local tp = Terraforming.Vegetation / const.TerraformingScale
			local min_tree = min_growing_trees + tp
			local max_tree = max_growing_trees + ( tp * 5 )
			daily_growth_limit = MulDivRound(min_tree + SessionRandom:Random(max_tree - min_tree) + 1, CheatsVegGrowthModifier, 100)
			plants_grown_today = 0
			--reset go order
			seed = BraidRandom(SessionRandom:Random())
			seed = abs(seed)
			cp = GetCoPrime(total_elements, seed)
			offset = seed
			
			if trees_rdy_to_produce > 0 then
				CreateGameTimeThread(TraverseDroneControlsAndPromoteTrees, map, trees_rdy_to_produce)
			end
			trees_rdy_to_produce = 0
			
			for i = 1, #g_VegSpreadFoci do
				g_VegSpreadFoci[i].spawned_this_tick = 0
			end
		end
		
		Sleep(sleep_t)
	end
end

GameVar("g_UnpromotableTrees", {}) --this should be a flag
function OnMsg.LandscapeCompleted(ls)
	if ls.map == MainMap and IsKindOf(ls.site, "LandscapeConstructionSite") then
		g_UnpromotableTrees = {}
	end
end

function PromoteTrees(cc, twidth, theight, trees_rdy_to_produce, ignore_limits)
	local map = IsValid(cc) and cc:GetMap() or false
	if map == MainMap and cc.working and cc.work_radius > 0 then
		local free_slots = max_promoted_trees_per_hub - #cc.promoted_trees
		if free_slots > 0 or ignore_limits then
			local p = cc:GetPos()
			if p ~= InvalidPos() then
				local hex_width = map.hex_width
				ForEachHexInHexCircle(p, cc.work_radius, function(q, r, cc, twidth, theight, id_mask, veg_preset_lookup)
					local wx, wy = HexToWorld(q, r)
					if not (wx < margin 
							or wy < margin 
							or (twidth - wx) < margin 
							or (theight - wy) < margin)
							and map:IsPassable(wx, wy) then
						local x, y = HexToStorage(q, r)
						local k = x + y*hex_width
						local data = VegetationGrid:get(x, y)
						local preset_id = data & id_mask
						if preset_id ~= 0 and not g_UnpromotableTrees[k] then
							local is_grown = (data & grown_mask) == grown_mask
							local is_in_cd = (data & is_in_seed_cooldown) == is_in_seed_cooldown
							local is_withering = (data & wither_mask) == wither_mask
							if is_grown and not is_withering and not is_in_cd then
								local preset = veg_preset_lookup[preset_id]
								if preset.output_amount > 0 and 
									(not ignore_limits or preset.group == ignore_limits) then
									assert(map:MapCount(wx, wy, const.HexSize, "VegetationTaskRequester") == 0)
									local o = PlaceObjectIn("VegetationTaskRequester", map, {preset = preset, cc = cc})
									o:SetPos(point(wx, wy))
									o:MarkInGrid(true)
									free_slots = free_slots - 1
									trees_rdy_to_produce = trees_rdy_to_produce - 1
									if not ignore_limits then
										if free_slots <= 0 or trees_rdy_to_produce <= 0 or promoted_trees_count >= max_promoted_trees then
											return "break"
										end
									end
								end
							end
						end
					end
				end, cc, twidth, theight, id_mask, veg_preset_lookup)
			end
		end
	end
	return trees_rdy_to_produce
end

function TraverseDroneControlsAndPromoteTrees(map, trees_rdy_to_produce)
	local city = map.City
	local lbl = city.labels.DroneControl
	local i = 1
	
	local total_elements = #lbl
	local seed = BraidRandom(SessionRandom:Random())
	seed = abs(seed)
	local cp = GetCoPrime(total_elements, seed)
	local offset = seed
	
	while i <= total_elements and i > 0 and trees_rdy_to_produce > 0 and promoted_trees_count < max_promoted_trees do
		local idx = (offset % total_elements) + 1
		local cc = lbl[idx]
		trees_rdy_to_produce = PromoteTrees(cc, map.Width, map.Height, trees_rdy_to_produce)
		i = i + 1
		offset = offset + cp
		
		Sleep(3)
	end
end

function CanVegetationGrowInHex(map, q, r)
	assert(map == MainMap)
	local x, y = HexToStorage(q, r)
	local data = VegetationGrid:get(x, y)
	return CanVegetationGrowAt(map, data, q, r)
end

function CanVegetationGrowAt(map, data, q, r)
	local object_hex_grid = map.object_hex_grid
	local landscape_grid = map.landscape_grid
	return Vegetation_CanVegetationGrowAt_C(object_hex_grid, landscape_grid, data, q, r)
end

function dbg_SlopeAtCursor()
	local q, r = WorldToHex(GetTerrainCursor())
	return HexSlope(MainMap, q, r)
end

function dbg_PlaceLichenAtCursor(existing_preset)
	local q, r = WorldToHex(GetTerrainCursor())
	local idx = table.find(veg_preset_lookup, "id", "Lichen")
	PlaceVegetation(MainMap, q, r, veg_preset_lookup[idx], existing_preset)
end

function dbg_PlaceTreeAtCursor(existing_preset)
	local q, r = WorldToHex(GetTerrainCursor())
	local idx = table.find(veg_preset_lookup, "id", "Tree")
	PlaceVegetation(MainMap, q, r, veg_preset_lookup[idx], existing_preset)
end

function dbg_PlaceBushAtCursor(existing_preset)
	local q, r = WorldToHex(GetTerrainCursor())
	local idx = table.find(veg_preset_lookup, "id", "Bush")
	PlaceVegetation(MainMap, q, r, veg_preset_lookup[idx], existing_preset)
end

function dbg_PlaceGrassAtCursor(existing_preset)
	local q, r = WorldToHex(GetTerrainCursor())
	local idx = table.find(veg_preset_lookup, "id", "Grass")
	PlaceVegetation(MainMap, q, r, veg_preset_lookup[idx], existing_preset)
end

function dbg_GetLichenGrowthAtCursor()
	local q, r = WorldToHex(GetTerrainCursor())
	local pt = point(HexToWorld(q, r))
	local t1, t2

	local map = MainMap

	local h = map:GetHeight(pos)
	if h <= 15000 then
		t1, t2 = lichen_terrain_types[2], lichen_terrain_types[3]
	else
		t1, t2 = lichen_terrain_types[1], lichen_terrain_types[2]
	end
	local hits, total = CountTerrainTypeInRadius(map, pt, const.HexSize, t1, t2)
	return MulDivTrunc(hits, 100, total)
end

function dbg_IsGrowingAtCursor()
	local data = dbg_GetVegGridValueAtCursor()
	return (data & grown_mask) == 0
end

function dbg_CountTerrainAtCursor(tt)
	local q, r = WorldToHex(GetTerrainCursor())
	return CountTerrainTypeInRadius(MainMap, point(HexToWorld(q, r)), const.HexSize, tt)
end

function dbg_GetVegGridValueAtCursor()
	local q, r = WorldToHex(GetTerrainCursor())
	local x = q + r/2
	local y = r
	local data = VegetationGrid:get(x, y)
	return data
end

function dbg_PlantRandomVegetation(amount, center, radius)
	amount = amount or 100

	local presets = table.ifilter(veg_preset_lookup, function(_, veg_preset) return
		veg_preset.group ~= "Lichen" and veg_preset.group ~= "Vegetable"
	end)

	local map = MainMap

	local twidth, theight = map.Width, map.Height
	local total_elements = map.hex_width * map.hex_height
	for i = 1, amount do
		local x, y
		local q, r
		local wx, wy
		if center and radius then
			local angle = SessionRandom:Random(360 * 60)
			local pt = center + Rotate(point(SessionRandom:Random(radius), 0), angle)
			wx, wy = pt:xy()
			q, r = WorldToHex(wx, wy)
			x, y = HexToStorage(q, r)
		else
			local idx = SessionRandom:Random(99999999) % total_elements
			x = idx % map.hex_width
			y = idx / map.hex_width
			q, r = StorageToHex(x , y)
			wx, wy = HexToWorld(q, r)
		end
		if twidth > wx and theight > wy then
			local p = presets[SessionRandom:Random(#presets) + 1]
			local data = VegetationGrid:get(x, y)
			if CanVegetationGrowAt(map, data, q, r) then
				PlaceVegetation(map, q, r, p, nil, nil, "ignore asserts")
			else
				i = i - 1
			end
		else
			i = i - 1
		end
	end
end

function KillVegetationInHex(q, r, p, skip_terrain_paint)
	local map = MainMap
	local x = q + r/2
	local y = r
	local data = VegetationGrid:get(x, y)
	if not DoesContainVegetation(data) then
		return
	end
	p = IsPoint(p) and p or point(HexToWorld(q, r))
	local preset_id = data & id_mask
	local preset = veg_preset_lookup[preset_id]
	assert(preset, string.format("Preset with id %d missing!", preset_id))
	local is_growing = (data & grown_mask) == 0
	local is_not_lichen = preset.group ~= "Lichen"
	TotalNonLichenPlants = TotalNonLichenPlants - (is_not_lichen and 1 or 0)
	local has_animator = is_growing and is_not_lichen
	if (data & is_in_seed_cooldown) == is_in_seed_cooldown then
		local key = x + y*map.hex_width
		seed_cooldowns[key] = nil
	end
	
	local objs
	local all_preset_classes = preset.all_preset_classes
	
	if has_animator then
		objs = map:MapGet(p, "hex", 0, "VegetationAnimator", table.unpack(all_preset_classes))
	elseif #preset.classes > 0 then
		objs = map:MapGet(p, "hex", 0, "VegetationTaskRequester", table.unpack(all_preset_classes))
	else
		local tt = preset.durability
		local ticks_to_wither = DivCeil(tt, half_sol)
		local t1, t2
		local h = map:GetHeight(p)
		if h <= 15000 then
			t1, t2 = lichen_terrain_types[2], lichen_terrain_types[3]
		else
			t1, t2 = lichen_terrain_types[1], lichen_terrain_types[2]
		end
		local hits, total = CountTerrainTypeInRadius(map, p, const.HexSize, t1, t2)
		local lg = MulDivRound(hits, 100, total)
		local ticks_withered = Min(MulDivTrunc(lg + 1, ticks_to_wither, 100) + 1, ticks_to_wither)
		local start_amount = 0
		local end_amount = Min(Max(MulDivRound(ticks_withered, 100, ticks_to_wither), lg + 15) + 10, 100)
		local seed = xxhash64(q, r)
		start_amount = Min(start_amount, max_perc_terrain_paint_per_lichen - 1)
		end_amount = Min(end_amount, max_perc_terrain_paint_per_lichen)
		SetTerrainTypeCircleRandomPercentage(map, p, const.HexSize, end_amount, start_amount, seed, withered_lichen_terrain_type)
	end
	
	if objs then
		if not skip_terrain_paint then
			SetTerrainTypeCircleRandomPercentage(map, p, radius_underneath_veg_to_paint, 100, 0, 0, withered_tree_terrain_type)
		end
		
		for i = 1, #objs do
			local o = objs[i]
			if has_animator and o.class == "VegetationAnimator" then
				o.no_cache_on_death = true
			elseif not has_animator and o.class == "VegetationTaskRequester" then
				o.apply_cooldown = false
			end
			DoneObject(o)
		end
	end
	
	VegetationGrid:set(x, y, data & clr_mask)
	assert(map:MapCount(p, const.HexSize, "VegetationTaskRequester") == 0)
	assert(map:MapCount(p, const.HexSize, "VegetationAnimator") == 0)
	RemoveVegSelectionIfPresent(q, r)
end

function RemoveVegSelectionIfPresent(q, r)
	if VegetationSelectedObj then
		local q_s, r_s = WorldToHex(VegetationSelectedObj)
		if q == q_s and r == r_s then
			SelectionRemove(VegetationSelectedObj)
		end
	end
end

function dbg_KillVegetationAtCursor()
	local p = GetTerrainCursor()
	local q, r = WorldToHex(p)
	KillVegetationInHex(q, r, p)
end

function KillVegetationForObject(obj)
	KillVegetationInShape(obj, obj:GetShapePoints())
	local is = GetEntityInteriorShape(obj:GetEntity())
	if #is > 0 then
		KillVegetationInShape(obj, is)
	end
end

function KillVegetationInShape(obj, shape)
	local q, r = WorldToHex(obj)
	local dir = HexAngleToDirection(obj:GetAngle())
	for i = 1, #shape do
		local x, y = HexRotate(shape[i]:x(), shape[i]:y(), dir)
		KillVegetationInHex(x + q, y + r)
	end
end

local function CollectHexes(q, r, hexes)
	hexes[#hexes + 1] = point(q, r)
end

function GetHexesInCircle(pos, rad)
	local hexes = {}
	ForEachHexInCircle(pos, rad, CollectHexes, hexes)
	return hexes
end

function ForEachHexInCircle(pos, rad, callback, ...)
	local hex_rad = DivCeil(rad, const.GridSpacing) + 1
	local q, r = WorldToHex(pos)
	for qo = -hex_rad, hex_rad do
		for ro = Max(-hex_rad, -qo - hex_rad), Min(hex_rad, -qo + hex_rad) do
			local qq = q + qo
			local rr = r + ro
			local x, y = HexToWorld(qq, rr)
			if IsCloser2D(pos, x, y, rad + 1) then
				if callback(qq, rr, ...) == "break" then
					return
				end
			end
		end
	end
end

function ForEachHexInHexCircleUnordered(pos, hex_rad, callback, ...)
	local q, r = WorldToHex(pos)
	for qo = -hex_rad, hex_rad do
		for ro = Max(-hex_rad, -qo - hex_rad), Min(hex_rad, -qo + hex_rad) do
			local qq = q + qo
			local rr = r + ro
			local x, y = HexToWorld(qq, rr)
			callback(qq, rr, ...)
		end
	end
end

function ForEachHexInHexCircle(pos, hex_rad, callback, ...)
	local q, r = WorldToHex(pos)
	
	if callback(q, r, ...) == "break" then return end
	for i = 1, hex_rad do
		if ForEachHexInRing(q, r, i, callback, ...) == "break" then
			return
		end
	end
end

function ForEachHexInRing(q, r, rad, callback, ...)
	local dir = HexNeighbours[5]
	q = q + dir:x() * rad
	r = r + dir:y() * rad
	
	for i = 1, 6 do
		for j = 1, rad do
			if callback(q, r, ...) == "break" then
				return "break"
			end
			dir = HexNeighbours[i]
			q = q + dir:x()
			r = r + dir:y()
		end
	end
end

function ForEachHexInShape(q, r, shape, callback, ...)
	for i = 1, #shape do
		local p = shape[i]
		local qq, rr = q + p:x(), r + p:y() 
		if callback(qq, rr, ...) == "break" then
			return "break"
		end
	end
end

function KillVegetationInCircle(pos, rad)
	ForEachHexInCircle(pos, rad, KillVegetationInHex)
end

local orig_ApplyToGrids = GridObject.ApplyToGrids

function GridObject:ApplyToGrids()
	orig_ApplyToGrids(self)

	--clear veg grid, might be slow, move to c?
	KillVegetationForObject(self)
end

------------------------------------------------------------------------------------------------------------
--seeds n such
------------------------------------------------------------------------------------------------------------
--TODO: seed generation bonus from soil quality
DefineClass.VegetationTaskRequester = {
	__parents = { "TaskRequester" },
	entity = "InvisibleObject",
	preset = false,
	request = false,
	cc = false,
	apply_cooldown = true,
	priority = 1, --seeds have lowest prio
	failed_to_reach_count = 0,
}

function VegetationTaskRequester:Init()
	promoted_trees_count = promoted_trees_count + 1
	self.cc.promoted_trees = self.cc.promoted_trees or {}
	table.insert(self.cc.promoted_trees, self)
end

function VegetationTaskRequester:GameInit()
	assert(self:GetMap() == MainMap)
	UpdateVegetationGrowthStates(true)
	self:MarkInGrid(true)
end

function TestVegetationTaskRequesters()
	MainMap:MapForEach("map", "VegetationTaskRequester",
		function(o)
			local q, r = WorldToHex(o)
			local x, y = HexToStorage(q, r)
			local data = VegetationGrid:get(x, y)
			if (data & is_in_seed_cooldown) == 0 then
				print(data)
				ShowMe(o:GetPos())
			end
		end)
end

function TestVegetationAnimators()
	MainMap:MapForEach("map", "VegetationAnimator",
		function(o)
			assert(MapCount(o:GetPos(), const.HexSize, "VegetationAnimator") == 1)
			local q, r = WorldToHex(o)
			local x, y = HexToStorage(q, r)
			local data = VegetationGrid:get(x, y)
			if not DoesContainVegetation(data)
				or (data & grown_mask) == grown_mask then
				print(data, o:GetPos(), o.current_growth_perc)
				ShowMe(o:GetPos())
			end
		end)
end

function VegetationTaskRequester:MarkInGrid(mark)
	local q, r = WorldToHex(self)
	local x, y = HexToStorage(q, r)
	local data = VegetationGrid:get(x, y)
	if mark then
		VegetationGrid:set(x, y, data | is_in_seed_cooldown)
		local map = self:GetMap()
		seed_cooldowns[x + y*map.hex_width] = nil
	else
		VegetationGrid:set(x, y, data & ~is_in_seed_cooldown)
	end
end

function GetVegOutputAmount(preset, pos_obj)
	local sq = GetSoilQuality(WorldToHex(pos_obj))
	local bonus_perc = Max((sq - preset.min_soil_quality) / 2, 0)
	return preset.output_amount + MulDivRound(preset.output_amount, bonus_perc, 100)
end

function VegetationTaskRequester:CreateResourceRequests()
	local preset = self.preset
	self.request = self:AddSupplyRequest(preset.output_resource, GetVegOutputAmount(preset, self), 0, 4)
end

function VegetationTaskRequester:DroneLoadResource(drone, request, resource, amount, skip_presentation)
	if request == self.request then
		drone:PushDestructor(function(drone)
			drone.city:OnResourceGathered(resource, amount)
			
			if IsValid(self) and request:GetActualAmount() <= 0 then
				local pos = self:GetPos()
				DoneObject(self)
				if self.preset.group == "Vegetable" then
					local q, r = WorldToHex(pos)
					local x, y = HexToStorage(q, r)
					local data = VegetationGrid:get(x, y)
					KillVegetationInHex(q, r, pos)
				end
			end
		end)
		if not skip_presentation then
			--presentation
			drone:Face(self:GetPos(), 100)
			drone:StartFX("Pickup", resource) --resource to string
			drone:SetState("interact")
			Sleep(drone_pickup_seed_duration)
			drone:StopFX()
			if not IsValid(self) or not IsValid(drone) then
				drone:PopAndCallDestructor()
				return
			end
		end
		drone:PopAndCallDestructor()
	end
end

function VegetationTaskRequester:Repossess(new_cc, i)
	if i then
		table.remove(self.cc.promoted_trees, i)
	else
		table.remove_entry(self.cc.promoted_trees, self)
	end
	
	new_cc.promoted_trees = new_cc.promoted_trees or {}
	self.cc = new_cc
	table.insert(new_cc.promoted_trees, self)
end

function VegetationTaskRequester:DroneCanApproach(drone, resource)
	return true
end

function VegetationTaskRequester:DroneApproach(drone, resource)
	local pos = GetRandomPassableAround(self, const.HexSize, 100)
	if not drone:ExitHolder(pos) then return end
	if not IsValid(self) or not IsValid(drone) then return end
	local result = drone:Goto(pos)
	if not IsValid(self) or not IsValid(drone) then return end
	if not result then
		self.failed_to_reach_count = self.failed_to_reach_count + 1
		if self.failed_to_reach_count > 2 then
			local map = self:GetMap()
			local q, r = WorldToHex(self:GetPos())
			local x, y = HexToStorage(q, r)
			local k = x + y*map.hex_width
			g_UnpromotableTrees[k] = GameTime()
			DoneObject(self)
		end
	end
	
	return result
end

function VegetationTaskRequester:Done(done_map)
	if done_map then return end
	if self.apply_cooldown and self.request:GetActualAmount() <= 0 then
		local map = self:GetMap()
		local q, r = WorldToHex(self:GetPos())
		local x, y = HexToStorage(q, r)
		local k = x + y*map.hex_width
		seed_cooldowns[k] = GameTime()
	else
		self:MarkInGrid(false)
	end
	table.remove_entry(self.cc.promoted_trees, self)
	promoted_trees_count = promoted_trees_count - 1
end
--------------------------------------------------------------------------------------------------------------------------------------------------------------------
--Veg selection
--------------------------------------------------------------------------------------------------------------------------------------------------------------------
GameVar("VegetationSelectedObj", false)
DefineClass.VegetationSelectionObject = {
	__parents = { "Object", "InfopanelObj", "SelectableWithParticles" },
	ip_template = "ipVegetation",
	display_name = false,
	description = false,
	preset = false,
}

function VegetationSelectionObject:GetDisplayName()
	return self.display_name
end

function VegetationSelectionObject:GetSeedStatusStr()
	local map = self:GetMap()
	local q, r = WorldToHex(self)
	local x, y = HexToStorage(q, r)
	local data = VegetationGrid:get(x, y)
	local is_grown = (data & grown_mask) == grown_mask
	local is_in_cd = (data & is_in_seed_cooldown) == is_in_seed_cooldown
	local req_obj
	if is_in_cd then
		local key = x + y*map.hex_width
		is_in_cd = not not seed_cooldowns[key]
		if not is_in_cd then
			req_obj = map:MapGet(self, const.HexSize, "VegetationTaskRequester")
			assert(req_obj and req_obj[1] and #req_obj == 1)
			req_obj = req_obj[1]
		end
	end

	local preset_id = data & id_mask
	local preset = veg_preset_lookup[preset_id]
	local cur_amount = is_grown and not is_in_cd and GetVegOutputAmount(preset, self) or 0
	if req_obj then
		cur_amount = req_obj.request:GetActualAmount()
	end
	
	if UIColony:IsTechResearched("MartianVegetation") and is_grown and not is_in_cd then
		return T{12037, "Ready to be harvested for <resource(amount, res)>", amount = cur_amount, res = preset.output_resource}
	else
		return T{12038, "This plant will produce <resource(amount, res)> when it is fully grown", amount = GetVegOutputAmount(preset, self), res = preset.output_resource}
	end
end

--TODO:gamepad selection?
function OnMsg.SelectionChange()
	if SelectedObj == VegetationSelectedObj then
		return
	end
	local kill = true
	if SelectedObj and IsKindOf(SelectedObj, "VegetationObject") then
		local q, r = WorldToHex(SelectedObj)
		local x, y = HexToStorage(q, r)
		local data = VegetationGrid:get(x, y)
		if DoesContainVegetation(data) then
			local preset_id = data & id_mask
			local preset = veg_preset_lookup[preset_id]
			if preset.is_selectable then
				kill = false
				if VegetationSelectedObj then
					DoneObject(VegetationSelectedObj)
					VegetationSelectedObj = false
				end
				
				local map = SelectedObj:GetMap()
				VegetationSelectedObj = PlaceObjectIn("VegetationSelectionObject", map, {preset = preset, display_name = preset.display_name, description = preset.description})
				VegetationSelectedObj:SetPos(point(HexToWorld(q, r)))
				SelectObj(VegetationSelectedObj)
			end
		end
	end
	
	if kill and VegetationSelectedObj then
		DoneObject(VegetationSelectedObj)
		VegetationSelectedObj = false
	end
end

function GetVegetationObjectsAt(map, q, r)
	if not r then
		q, r = WorldToHex(q)
	end
	local x, y = HexToStorage(q, r)
	local data = VegetationGrid:get(x, y)
	if not DoesContainVegetation(data) then
		return
	end
	local preset_id = data & id_mask
	local preset = veg_preset_lookup[preset_id]
	local wx, wy = HexToWorld(q, r)
	return map:MapGet(wx, wy, "hex", 0, preset.classes)
end

function OnMsg.GatherSelectedObjectsOnHexGrid(q, r, objs)
	local veges = GetVegetationObjectsAt(CurrentMap, q, r)
	if veges then
		table.iappend_unique(objs, veges)
	end
end

function OnMsg.GamepadGatherSelectedObjects(gamepad, objs)
	local veges = GetVegetationObjectsAt(CurrentMap, gamepad.pos)
	if not veges then return end
	local count = #veges
	if count == 0 then return end
	
	local selectable = { }
	for i=1,count do
		local veg = veges[i]
		local q, r = WorldToHex(veg)
		local x, y = HexToStorage(q, r)
		local data = VegetationGrid:get(x, y)
		local preset_id = data & id_mask
		local preset = veg_preset_lookup[preset_id]
		if preset and preset.is_selectable then
			selectable[#selectable + 1] = veg
		end
	end
	
	table.iappend_unique(objs, selectable)
end

function SavegameFixups.VegationAnimatorEmpty()
	for _, map in ipairs(LoadedMaps) do
		map:MapForEach(true, "VegetationAnimator", function(veg_anim)
			if veg_anim.managed_objects and not next(veg_anim.managed_objects) then
				veg_anim.managed_objects = false
			end
		end)
	end
end

function SavegameFixups.VegetationRestoreBillboards()
	local ef = const.efHasBillboard
	AllMapsForEach("map", "CObject", function(obj)
		if IsKindOf(obj, "BillboardObject") then
			obj:SetEnumFlags(ef)
		end
	end)
end

--TODO: mark cliffs, c func that iterates a list of classes on the map end marks the veg grid with forbid growth
--------------------------------------------------------------------------------------------------------------------------------------------------------------------
--------------------------------------------------------------------------------------------------------------------------------------------------------------------

