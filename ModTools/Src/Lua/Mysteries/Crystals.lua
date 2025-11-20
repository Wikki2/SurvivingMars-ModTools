local max_idx = 6

DefineClass.CrystalsMystery = {
	__parents = {"MysteryBase"},
	
	scenario_name = "Mystery 10",
	
	display_name = T(8936, "Philosopher's Stone"),
	author = T(859603762549, "Plato"),
	rollover_text = T(8937, '"All the gold which is under or upon the earth is not enough to give in exchange for virtue."'),
	icon = "UI/Messages/phylosophers_stone_mystery_01.png",
	challenge_mod = 20,
	order_pos = 4,
	
	-- mystery vars
	frequency_jamming = false,
	salvage_allowed = false,
	explore_counter = 0,
	shard_liftoff = false,
	salvaged_crystallines = 0,
	
	shards = false,
	arrived = false,
	crystal = false,
	max_z = 0,
}

----

DefineClass.Crystal = {
	__parents = { "Object", "ComponentAttach", "ComponentAnim", "ComponentInterpolation", },
	flags = { efSelectable = true, efCollision = false },
	entity = "CrystalsComposit",
	city = false,
	rotation_thread = false,
}

function Crystal:Done(done_map)
	DeleteThread(self.rotation_thread)
	if done_map then return end
	PlayFX("CrystalLiftoff", "end", self)
	PlayFX("CrystalCompose", "end", self)
end

function Crystal:ComposeProc()
	self.rotation_thread = CreateGameTimeThread(self.RotationProc, self)
	
	Msg("AllShardsReady")
	Sleep(self:TimeToAnimEnd())
	self:SetState("connect", 0, 0)
	
	local arrived = self.city.colony.mystery.arrived or empty_table
	for i=1,#arrived do
		PlayFX("CrystalCompose", "go", arrived[i])
	end
	PlayFX("CrystalCompose", "go", self)
	
	Sleep(self:TimeToAnimEnd())
	self:SetState("full", 0, 0)
	
	for i=1,#arrived do
		PlayFX("CrystalCompose", "end", arrived[i])
	end
	PlayFX("CrystalCompose", "end", self)
	PlayFX("CrystalActive", "start", self)
	
	Msg("CrystalComplete")
	
	WaitMsg("CrystalForceFlyAway", const.DayDuration)
	Msg("CrystalFlyAway")
	
	PlayFX("CrystalLiftoff", "start", self)
	Sleep(5000)
	
	local x, y, z = self:GetVisualPosXYZ()
	local target = point(x, y, z + 2000 * guim)
	local a, t = self:GetAccelerationAndTime(target, 100*guim, 0)
	self:SetAcceleration(a)
	self:SetPos(target, t)
	PlayFX("CrystalActive", "end", self)
	PlayFX("CrystalLiftoff", "go", self)
	Sleep(t)
	DoneObject(self)
end

function Crystal:RotationProc()
	local rot_speed = 0
	local max_rot_speed = 180*60 - 1
	local dt = 100
	while true do
		rot_speed = Min(max_rot_speed, rot_speed + 10)
		local da = MulDivRound(rot_speed, dt, 1000)
		self:Rotate(axis_z, -da, dt)
		Sleep(dt)
	end
end

----

local function GetShardClass(size, idx)
	if idx > max_idx then
		return
	end
	local class = string.format("CrystalShard%s%d", size, idx)
	local entity = string.format("Crystals%s_%02d", size, idx)
	return class, entity
end

DefineClass.CrystalShard = {
	__parents = { "Object", "ComponentAttach" },
	flags = { efSelectable = true, efCollision = false },
	
	city = false,
	
	shard_size = false,
	shard_idx = 0,
	
	compose_thread = false,
	rotation_thread = false,
	fx_actor_class = "CrystalShard",
	
	approaching = false,
}

function CrystalShard:Done(done_map)
	DeleteThread(self.compose_thread)
	DeleteThread(self.rotation_thread)
	local mystery = self.city and self.city.colony.mystery
	if mystery then
		table.remove_value(mystery.shards or empty_table, self)
		table.remove_value(mystery.arrived or empty_table, self)
	end
	if done_map then return end
	PlayFX("CrystalLiftoff", "end", self)
	PlayFX("CrystalCompose", "end", self)
end

function CrystalShard:GetShardSpot()
	return string.format("Crystal%s%d", self.shard_size == "Big" and "b" or "s", self.shard_idx)
end

function CrystalShard:GetShardPriority()
	return (self.shard_size == "Big" and 10 or 0) - self.shard_idx 
end

local function RandOffset(amp)
	return amp - 2 * AsyncRand(amp + 1)
end

function CrystalShard:RotationProc()
	local od = 1024
	local rot_speed = 30*60
	local dt = 333
	local da = MulDivRound(rot_speed, dt, 1000)
	local ox, oy, oz = self:GetAxis():xyz()
	while true do
		local axis = Normalize(RandOffset(od) + ox, RandOffset(od) + oy, RandOffset(od) + oz)
		self:Rotate(axis, da, dt)
		ox, oy, oz = axis:xyz()
		Sleep(dt)
	end
end

function CrystalShard:ComposeProc()
	local mystery = self.city.colony.mystery
	if not mystery then
		return
	end
	
	local idx = self:GetShardPriority()
	local x, y, z_start = self:GetVisualPosXYZ()
	local flight_cache = GetFlightCache(self)
	local z_finish = flight_cache:GetHeight(x, y) + 200 * guim + idx * 10 * guim
	local lift_speed = 40*guim
	
	mystery.max_z = Max(mystery.max_z, z_finish)
	
	local z_accel = z_start + MulDivRound(z_finish - z_start, 5, 100)
	local accel, accel_time = self:GetAccelerationAndTime(point(x, y, z_accel), lift_speed, 0)
	self:SetAcceleration(accel)
	self:SetPos(x, y, z_accel, accel_time)
	Sleep(accel_time)
	
	self.rotation_thread = CreateGameTimeThread(self.RotationProc, self)
	local map = self:GetMap()
	local crystal = mystery.crystal
	if not crystal then
		crystal = PlaceObjectIn("Crystal", self, {city = self.city})
		local w, h = map.Width, map.Height
		local x, y = w/2, h/2
		local z = Max(flight_cache:GetHeight(x, y) + 200 * guim, mystery.max_z)
		crystal:SetPos(x, y, z)
		PlayFX("CrystalCompose", "start", crystal)
		mystery.crystal = crystal
	end
	
	local cpos = crystal:GetVisualPos()
	local zstep = 10*guim
	while true do
		local ipos, inbounds = GetTerrainIntersection(map, cpos, point(x, y, z_finish - zstep))
		if not inbounds then
			break
		end
		z_finish = z_finish + zstep
	end
	
	self:SetAcceleration(0)
	local z_decel = z_start + MulDivRound(z_finish - z_start, 15, 100)
	local time = MulDivRound(1000, z_decel - z_accel, lift_speed)
	self:SetPos(x, y, z_decel, time)
	Sleep(time)
	
	local decel, decel_time = self:GetAccelerationAndTime(point(x, y, z_finish), 0, lift_speed)
	self:SetAcceleration(decel)
	self:SetPos(x, y, z_finish, decel_time)
	Sleep(decel_time)
	PlayFX("CrystalLiftoff", "hover", self)
	
	local shards = mystery.shards
	while true do
		local idx = table.find(shards, self)
		local prev = shards[idx - 1]
		if not prev or prev.approaching and crystal:IsCloser2D(prev, self) then
			break
		end
		WaitMsg("ShardApproachNotify", 333)
	end

	local spot_name = self:GetShardSpot()
	local spot_idx = crystal:GetSpotBeginIndex(spot_name)
	local spot_pos = crystal:GetSpotLocPos(spot_idx)
	local spot_dir = spot_pos - cpos
	local R = spot_dir:Len2D()
	local pos = self:GetVisualPos()
	local normal_dir = -SetLen(NormalVector(cpos:SetInvalidZ(), pos:SetInvalidZ()):SetZ(0), R)
	local T = crystal:GetAnimDuration()
	local entry_speed = MulDivRound(1000, 2 * 22 * R, 7 * T) -- v = R * w = R * 2 * pi / T
	local test_pos, angle, axis
	local angle_diff = AngleNormalize(atan(normal_dir)) - AngleNormalize(atan(spot_dir))
	local rotate_diff = angle_diff > 0 and (360*60 - angle_diff) or (-angle_diff)
	local entry_pos = cpos + Rotate(spot_dir, angle_diff)
	local entry_after = MulDivRound(T, rotate_diff, 360 * 60)
	local approach_accel, approach_time = self:GetAccelerationAndTime(entry_pos, entry_speed, 0)
	if approach_time < T then
		Sleep(entry_after)
		entry_after = 0
		test_pos, angle, axis = crystal:GetSpotLoc(spot_idx)
	end
	while entry_after < approach_time do
		entry_after = entry_after + T
	end
	Sleep(entry_after - approach_time)
	
	self.approaching = true
	Msg("ShardApproachNotify", self)
	
	PlayFX("CrystalLiftoff", "end", self)
	PlayFX("CrystalCompose", "start", self, nil, entry_pos, entry_pos - pos)
	
	local entry_time = GameTime() + approach_time
	self:SetAcceleration(approach_accel)
	self:SetPos(entry_pos, approach_time)
	Sleep(approach_time - T)

	DeleteThread(self.rotation_thread)
	if not test_pos then
		test_pos, angle, axis = crystal:GetSpotLoc(spot_idx)
	end
	local remaining_time = entry_time - GameTime()
	self:SetAxisAngle(axis, angle, remaining_time)
	Sleep(remaining_time)
	
	crystal:Attach(self, spot_idx)
	
	local arrived = mystery.arrived or {}
	mystery.arrived = arrived
	arrived[#arrived + 1] = self
	
	table.remove_value(shards, self)
	Msg("ShardApproachNotify", self)
	
	PlayFX("CrystalCompose", "attach", self)
	PlayFX("CrystalCompose", "attach" .. #arrived, crystal)

	if #shards == 0 then
		CreateGameTimeThread(crystal.ComposeProc, crystal)
	end
end

function CrystalShard:ComposeCrystal()
	self:Detach()
	self:ClearEnumFlags(const.efSelectable)
	self:SetGameFlags(const.gofAlwaysRenderable)
	
	local mystery = self.city.colony.mystery
	if mystery then
		local shards = self.city.colony.mystery.shards or {}
		self.city.colony.mystery.shards = shards
		shards[#shards + 1] = self
		table.sort(shards, function(a, b) return a:GetShardPriority() > b:GetShardPriority() end)
	end
	self.compose_thread = CreateGameTimeThread(self.ComposeProc, self)
end

do
	for _, size in ipairs{"Small", "Big"} do
		for i=1,max_idx do
			local class, entity = GetShardClass(size, i)
			DefineClass[class] = {
				__parents = { "CrystalShard" },
				shard_size = size,
				shard_idx = i,
				entity = entity,
			}
		end
	end
end

----

DefineClass.CrystalsBuildingBase = {
	__parents = { "Object", "ExplorableObject" },
	
	dust_devil_descr = "",
	dust_devil_spawn = 0,
	dust_devil_thread = false,
	
	beam = false,
	beam_thread = false,
	
	visualized = false,
	power_mod = false,
	
	shard = false,
	shard_idx = 0,
	shard_size = "",
	
	lift_off_started = false,
	
	research_points = 0,
}

function CrystalsBuildingBase:OnSetWorking(working)
	Wakeup(self.dust_devil_thread)
	self:UpdateCrystal()
end

function CrystalsBuildingBase:AttachShard()
	if self.shard then return end
	
	self.city = self.city or {}
	local shard_idx = 1
	for _, bld in ipairs(self.city.labels.Crystals) do
		if self.shard_size == bld.shard_size then
			shard_idx = shard_idx + 1
		end
	end
	self.shard_idx = shard_idx
	local shard_class = GetShardClass(self.shard_size, shard_idx)
	local shard = shard_class and PlaceObjectIn(shard_class, self, {city = self.city})
	if not shard then
		return
	end
	self.shard = shard
	local spot_name = shard:GetShardSpot()
	self:Attach(shard, self:GetSpotBeginIndex(spot_name))
	self.city:AddToLabel("Crystals", self)
	
	self:Visualize(IsEditorActive())
end

function CrystalsBuildingBase:Init()
	if IsEditorActive() then
		self:AttachShard()
	end
end

local function GetCrystalPrefabOffset(entity)
	local offsets = {
		CrystalsBig_01 = point(188, 530, 102),
		CrystalsBig_02 = point(66, 753, -21),
		CrystalsBig_03 = point(44, 779, 2),
		CrystalsBig_04 = point(200, 684, 28),
		CrystalsBig_05 = point(265, 67, -64),
		CrystalsBig_06 = point(118, 591, -59),
		CrystalsSmall_01 = point(513, 471, -7),
		CrystalsSmall_02 = point(155, 233, 169),
		CrystalsSmall_03 = point(450, -150, -58),
		CrystalsSmall_04 = point(102, 250, -10),
		CrystalsSmall_05 = point(-24, 319, 88),
		CrystalsSmall_06 = point(407, 72, 95),
	}
	return offsets[entity] or point30
end

if Platform.developer then
	__prefab_offsets = false
end

function CrystalsBuildingBase:PlacePrefab()
	local shard = self.shard
	if not IsValid(shard) then
		return
	end
	local angle = self:GetAngle()
	self:SetPos(self:GetVisualPos()) -- avoid being lifted off by the prefab
	local entity = shard:GetEntity()
	local prefab_name = "Gameplay.Any." .. entity
	local shard_pos = shard:GetVisualPos()
	local prefab_pos = shard_pos + Rotate(GetCrystalPrefabOffset(entity), angle)
	local map = self:GetMap()
	local place_params = {
		apply_op = "+",
		ignore_objs = {[self] = true},
		ground_offsets = {}
	}
	local err, objs, bbox, _, _, raster_params = PlacePrefab(map, prefab_name, prefab_pos, angle, nil, place_params)
	if err then
		StoreErrorSource(self, err, prefab_name)
		return
	end
	local prefab_marker
	for idx, obj in ripairs(objs) do
		if IsKindOf(obj, "PrefabDummyObj") then
			if Platform.developer then
				if obj:GetEntity() == entity and not shard:IsCloser2D(obj, 1 * guim) then
					local offset = Rotate(shard_pos - obj:GetVisualPos(), -angle)
					StoreErrorSource(shard, string.format("Crystal '%s' offset: %s", entity, tostring(offset)))
					__prefab_offsets = __prefab_offsets or {}
					__prefab_offsets[entity] = offset
				end
			end
			DoneObject(obj)
			table.remove(objs, idx)
		elseif IsKindOf(obj, "PrefabMarker") then
			prefab_marker = obj
		end
	end
	if prefab_marker then
		prefab_marker:AssignSpawnedObjects(objs)
	end
	local ground_offsets = raster_params.height_grid and place_params.ground_offsets
	if ground_offsets then
		PrefabMarkerPostProcessObjects(map, bbox, ground_offsets)
	end
end

function CrystalsBuildingBase:GameInit()
	self:AttachShard()

	if not self.revealed then
		local sector = GetMapSector(self.city, self)
		local status = sector and (sector.blocked_status or sector.status)
		if status == "unexplored" then
			sector:RegisterDeposit(self)
		else
			self.revealed = true
		end
	end
	self.dust_devil_thread = CreateGameTimeThread(function(self)
		local descr = Presets.MapSettings.DustDevils[self.dust_devil_descr]
		if not descr then
			assert(false, "No such dust devil description found: " .. tostring(self.dust_devil_descr))
			return
		end
		Sleep(self.city:Random(10000))
		while true do
			local sleep = self:DustDevilProc(descr) or 30000
			WaitWakeup(sleep)
		end
	end, self)
	self.power_mod = ObjectModifier:new{
		target = self,
		prop = "electricity_consumption",
		percent = -1000,
		amount = 0,
		id = "Crystalline",
	}
	self:UpdateCrystal()
end

function CrystalsBuildingBase:Done(done_map)
	DeleteThread(self.dust_devil_thread)
	if done_map then return end
	self:OnDestroyed()
	GetFlightSystem(self):Unmark(self)
end

function CrystalsBuildingBase:OnDestroyed()
	self.city:RemoveFromLabel("Crystals", self)
	DeleteThread(self.dust_devil_thread)
	self:PowerUp(false)
	local sector = GetMapSector(self.city, self)
	if sector then
		sector:UnregisterDeposit(self)
		DelayedCall(0, UpdateScannedSectorVisuals)
	end
end

function CrystalsBuildingBase:PowerUp(has_power)
	if has_power and not self.beam then
		assert(self.shard)
		self.beam = true
		if self.beam_thread then
			PlayFX("CrystalActive", "start", self)
		else
			self.beam_thread = CreateGameTimeThread(function(self)
				PlayFX("CrystalPoweredUp", "start", self)
				Sleep(const.DayDuration)
				PlayFX("CrystalPoweredUp", "end", self)
				PlayFX("CrystalActive", "start", self)
			end, self)
		end
	elseif not has_power and self.beam then
		self.beam = false
		PlayFX("CrystalActive", "end", self)
		PlayFX("CrystalPoweredUp", "end", self)
		DeleteThread(self.beam_thread)
	end
end

function CrystalsBuildingBase:UpdateCrystal()
	assert(not self.destroyed)
	if self.lift_off_started or not self.revealed or not self.shard or self.demolishing or not IsValid(self) then
		return
	end
	if not self.visualized then
		self.visualized = true
		self:Visualize(true, 1000)
		self:GetMap():SuspendPassEdits("PlaceCrystalPrefab")
		self:PlacePrefab()
		self:GetMap():ResumePassEdits("PlaceCrystalPrefab")
		self:BootElectricity()
		self:SetHierarchyEnumFlags(const.efSelectable)
	end
	local mystery = self.city.colony.mystery or empty_table
	if mystery.frequency_jamming then
		local has_power
		if self:IsConnected() then
			if self.power_mod then
				self.power_mod:Remove()
				self.power_mod = false
			end
			if #self.producers == 0 then
				ResourceProducer.AddProducers(self)
			end
			self.prio_button = true
			has_power = self:HasPower()
		end
		self:PowerUp(has_power)
		self:UpdateAttachedSigns()
	end
	if not self:IsExplorationBlocked() then
		local sector = GetMapSector(self.city, self)
		if sector and sector.blocked_status then
			--sector:Scan(sector.blocked_status, sector.blocked_scanner)
			sector:Scan("deep scanned")
			if not sector.blocked_status then
				mystery.explore_counter = mystery.explore_counter + 1
				Msg("ExplorationBlockRemoved", sector)
			end
		end
	end
	if mystery.salvage_allowed then
		if not self.can_demolish then
			self.can_demolish = true
		end
	end
	if mystery.shard_liftoff then
		self.lift_off_started = true
		CreateGameTimeThread(function(self)
			self:PowerUp(false)
			local shard = self.shard
			self.shard = false
			PlayFX("CrystalLiftoff", "start", shard)
			Sleep(3000)
			GetFlightSystem(self):Unmark(self)
			shard:ComposeCrystal()
			self.indestructible = false
			local params = {return_resources = false, dont_notify = true, insurance = true, reason = "crystals"}
			DestroyBuildingImmediate(self, params)
			if self == SelectedObj then
				SelectObj(false)
			end
		end, self)
	end
	self:UpdateWorking()
	RebuildInfopanel(self)
end

function CrystalsBuildingBase:OnRevealedValueChanged()
	self:UpdateCrystal()
end

function CrystalsBuildingBase:GetWorkNotPermittedReason()
	if not self.revealed then
		return "NotRevealed"
	end
	local mystery = self.city.colony.mystery or empty_table
	if not mystery.frequency_jamming then
		return "MissingTech"
	end
end

function CrystalsBuildingBase:Visualize(value, time)
	value = value or false
	time = time or 0
	if value then
		self:SetOpacity(100, time)
	else
		self:SetOpacity(0)
	end
	self:SetVisible(value)
	if value then
		self:SetHierarchyEnumFlags(const.efSelectable)
	else
		self:ClearHierarchyEnumFlags(const.efSelectable)
	end
end

function CrystalsBuildingBase:IsExplorationBlocked()
	return not (self.city.colony.mystery or empty_table).frequency_jamming or not self:HasPower()
end

function CrystalsBuildingBase:SpawnDustDevil(descr)
	descr = descr or Presets.MapSettings.DustDevils[self.dust_devil_descr]
	if not descr then
		return
	end
	local pos = self:GetPos()
	local max_radius = descr.movement_range
	local min_radius = guim
	local map = self:GetMap()
	local rand_pos = GetRandomPassableAroundOnMap(map, pos, max_radius, min_radius, self.city) or pos
	local devil = GenerateDustDevilIn(rand_pos, map, descr)
	if devil then
		devil:Start()
	end
	
	return devil
end

function CrystalsBuildingBase:DustDevilProc(descr)
	if not self.revealed or self:HasPower() then
		return
	end
	local delay = self.dust_devil_spawn - GameTime()
	if delay <= 0 then
		if self.dust_devil_spawn > 0 and not g_DustStorm and self.city:Random(100) < descr.marker_spawn_chance then
			self:SpawnDustDevil(descr)
		end
		delay = descr.marker_spawntime + self.city:Random(descr.marker_spawntime_random)
		self.dust_devil_spawn = GameTime() + delay
	end
	return Max(delay, 13579)
end

----

DefineClass.CrystalsBuilding = {
	__parents = { "Building", "ElectricityConsumer", "ResourceProducer", "EditorRangeObject", "CrystalsBuildingBase" },
	flags = { efSelectable = false },
	max_amount = 1,
	resource = "CrystalsBuilding",
	is_placed = false,

	entity = "CrystalsBuilding",
	
	entity_prefix = "",
	stockpile_spots1 = { "Resourcepile" },
	show_pin_toggle = false,
	
	priority = 1,
}

function CrystalsBuilding:CreateElectricityElement()
	--dont
end

function ElectricityConsumer:BootElectricity()
	if self.disable_electricity_consumption >= 1 then
		self:SetBase("electricity_consumption", 0)
	end
	self.electricity = NewSupplyGridConsumer(self)
	self.electricity:SetConsumption(self.electricity_consumption)
	self:SupplyGridConnectElement(self.electricity, ElectricityGrid)
end

function CrystalsBuilding:AddProducers()
end

function CrystalsBuilding:GetSkins()
end

function CrystalsBuilding:GetDepthClass()
	return "block"
end

function CrystalsBuilding:PlaceDeposit()
	self.is_placed = true
	Msg("CrystallinePlaced", self)
	return self
end

function CrystalsBuilding:AttachSign(...)
	if not self.revealed then
		return
	end
	local mystery = self.city.colony.mystery or empty_table
	if not mystery.frequency_jamming then
		return
	end
	BaseBuilding.AttachSign(self, ...)
end

function CrystalsBuilding:ShouldShowNotConnectedToPowerGridSign()
	local mystery = self.city.colony.mystery or empty_table
	if not mystery.frequency_jamming then
		return
	end
	return not self:IsConnected()
end

function CrystalsBuilding:IsConnected()
	local electricity = self.electricity 
	return electricity and #electricity.grid.producers > 0
end

function CrystalsBuilding:UpdateVisuals()
	self:UpdateCrystal()
end

function CrystalsBuilding:CanDemolish()
	return self.can_demolish and not self.destroyed and (self.demolishing or self:HasPower())
end

function CrystalsBuilding:HasPower()
	if self.power_mod then
		return
	end
	return ElectricityConsumer.HasPower(self)
end

function CrystalsBuilding:ShouldShowNoElectricitySign()
	if self.power_mod then
		return
	end
	return ElectricityConsumer.ShouldShowNoElectricitySign(self)
end

function CrystalsBuilding:ShowUISectionConsumption()
	if self.power_mod then
		return
	end
	return Building.ShowUISectionConsumption(self)
end

function CrystalsBuilding:OnDemolish()
	Building.OnDemolish(self)
	if self.shard then
		self.shard = false
		local mystery = self.city.colony.mystery
		if mystery then
			mystery.salvaged_crystallines = mystery.salvaged_crystallines + 1
		end
		self.city.colony:AddResearchPoints(self.research_points)
	end
end

----

DefineClass.CrystalsBigBase = {
	__parents = { "CrystalsBuilding" },
	dust_devil_descr = "DustDevils_CrystalBig",
	shard_size = "Big",
	display_icon = "UI/IconsRemaster/Buildings/crystal_big.png",
	research_points = 4000,
}

DefineClass.CrystalsSmallBase = {
	__parents = { "CrystalsBuilding" },
	dust_devil_descr = "DustDevils_CrystalSmall",
	shard_size = "Small",
	display_icon = "UI/IconsRemaster/Buildings/crystal_small.png",
	research_points = 2000,
}

----

function CrystalsBuilding:CheatAllowSalvage()
	if not self.city.colony.mystery then
		return
	end
	self.city.colony.mystery.salvage_allowed = true
	self.city:ForEachLabelObject("Crystals", "UpdateCrystal")
end

function CrystalsBuilding:CheatStartLiftoff()
	if not self.city.colony.mystery then
		return
	end
	self.city.colony.mystery.shard_liftoff = true
	self.city:ForEachLabelObject("Crystals", "UpdateCrystal")
end

function CrystalsBuilding:CheatAllowExploration()
	if not self.city.colony.mystery then
		return
	end
	self.city.colony.mystery.frequency_jamming = true
	self.city:ForEachLabelObject("Crystals", "UpdateCrystal")
end

function CrystalsBuilding:CheatLowConsumption()
	if not self.city.colony.mystery then
		return
	end
	self.city:ForEachLabelObject("Crystals", function(self)
		ObjectModifier:new{
			target = self,
			prop = "electricity_consumption",
			percent = -99,
			amount = 0,
			id = "Crystalline",
		}
	end, self)
end

function CrystalsBuilding:CheatSpawnDustDevil()
	self:SpawnDustDevil()
end

----

if Platform.editor then

function CrystalsBuilding:EditorGetRange()
	local descr = Presets.MapSettings.DustDevils[self.dust_devil_descr]
	return descr and descr.movement_range or 0
end

function CrystalsBuilding:EditorEnter()
	EditorRangeObject.EditorEnter(self)
	self:Visualize(true)
end

function CrystalsBuilding:EditorExit()
	EditorRangeObject.EditorExit(self)
	self:Visualize(self.revealed)
end
function OnMsg.GatherFXMoments(list)
	list[#list + 1] = "go"
	list[#list + 1] = "attach"
	list[#list + 1] = "hover"
end
function OnMsg.GatherFXActions(list)
	list[#list + 1] = "CrystalActive"
	list[#list + 1] = "CrystalLiftoff"
	list[#list + 1] = "CrystalCompose"
end
function OnMsg.GatherFXActors(list)
	list[#list + 1] = "CrystalsSmall"
	list[#list + 1] = "CrystalsBig"
	list[#list + 1] = "CrystalShard"
	list[#list + 1] = "Crystal"
end

end