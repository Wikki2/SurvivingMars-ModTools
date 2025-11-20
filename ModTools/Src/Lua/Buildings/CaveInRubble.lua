UndefineClass("CaveInRubble")
DefineClass.CaveInRubble = {
	__parents = {
		"RubbleBase",
	},
	entity = "CaveIn_Buildings",
	shrouded_objects = false,
	
	dome_avoidance_scale = 2,
	dome = false,
	crack_spot_pos = false,

	display_icon = "UI/IconsRemaster/Buildings/cave_ins.tga",
}

local dome_avoidance_scale = 2

function FindCaveInLocation(map, pos, radius)
	assert(pos)
	local x = SessionRandom:Random(-radius, radius)
	local y = SessionRandom:Random(-radius, radius)
	local shift_pos = point(pos:x() + x, pos:y() + y)

	local object_hex_grid = map.object_hex_grid
	
	local function filter(x, y)
		local q, r = WorldToHex(x, y)
		local blocking_objects = HexGridGetObjectsInRange(object_hex_grid, q, r, 2, nil, nil, function(object) return IsKindOfClasses(object, "RubbleBase", "UndergroundWonder") end)
		return #blocking_objects == 0
	end
	return GetPlayableAreaNearby(map, shift_pos, radius, 0, filter)
end

local function AddAreaRubble(map, pos)
	local rubble = PlaceObjectIn("CaveInRubble", map)
	rubble:SetStateText("falling", 0, 0)
	rubble:SetPos(pos)
	rubble:SetAngle(rubble.city:Random(6) * 60 * 60)

	return rubble
end

local function AddDomeRubble(dome, rubble_spot_idx, crack_spot_idx)
	local rubble = PlaceObjectIn("CaveInRubble", dome)
	rubble:ChangeEntity("CaveIn_" .. dome.entity)
	rubble:SetStateText("falling", 0, 0)
	rubble:SetPos(dome:GetSpotPosXYZ(rubble_spot_idx))
	rubble:SetAngle(dome:GetSpotAngle2D(rubble_spot_idx))
	rubble.dome = dome
	rubble.crack_spot_pos = dome:GetSpotPos(crack_spot_idx)
	return rubble
end

local function GetRandomDomeSpotIndex(dome)
	local first_drop_idx, last_drop_idx = dome:GetSpotRange("Dropstones")
	local drop_idx = dome:Random(first_drop_idx, last_drop_idx)
	local drop_pos = dome:GetSpotPos(drop_idx)
	
	local first_crack_idx, last_crack_idx = dome:GetSpotRange("Crack")
	local nearest_crack_idx = first_crack_idx
	local smallest_distance = drop_pos:Dist(dome:GetSpotPos(first_crack_idx))
	
	for current_crack_idx = first_crack_idx + 1, last_crack_idx do
		local spot_pos = dome:GetSpotPos(current_crack_idx)
		local distance = drop_pos:Dist(spot_pos)
		if distance < smallest_distance then
			nearest_crack_idx = current_crack_idx
			smallest_distance = distance
		end
	end
	
	return drop_idx, nearest_crack_idx
end

local function IsNearDome(map, pos)
	assert(pos)
	local dome = map:MapFindNearest(pos, "map", "Dome")
	if not dome then
		return false
	end
	
	local dome_pos = dome:GetVisualPos()
	local dist = pos:Dist(dome_pos)
	if dist < MulDivRound(dome:GetRadius(), dome_avoidance_scale, 1) then
		return dome
	end
	return false
end

function TriggerCaveIn(map, pos)
	if not pos then
		assert(pos)
		return nil
	end
	
	pos = SnapWorldToHex(pos)
	local strut = map:MapFindNearest(pos, "map", "SupportStruts")
	if strut and HexAxialDistance(strut, pos) < strut.work_radius +50 and strut.working and not strut:IsMalfunctioned() then
		strut:AccumulateMaintenancePoints(g_Consts.CaveInDamage)
		Msg("PreventedCaveIn", strut)
		return strut
	else
		local dome = IsNearDome(map, pos)
		if dome then
			local rubble_spot_idx, crack_spot_idx = GetRandomDomeSpotIndex(dome)
			local rubble = AddDomeRubble(dome, rubble_spot_idx, crack_spot_idx)
			return rubble
		else
			local rubble = AddAreaRubble(map, pos)
			return rubble
		end
	end
end

function CaveInRubble:GameInit()
	local state = GetStateName(self:GetState())
	if state == "falling" then
		local animation_thread = CreateGameTimeThread(function()
			local number_of_hits = self:GetAnimMomentsCount(state, "Hit")
			assert(number_of_hits > 0)
			local t = self:TimeToMoment(1, "Hit")
			PlayFX("CaveInsFalling", "start", self)
			Sleep(t)
			if self.dome then
				PlayFX("CaveInsHitDome", "start", self)
				self.dome:AddFracture("Large", self.crack_spot_pos, 3 * const.HexSize)
			end
			self:DamageTracks()
			self:DamageBuildings()
			self:DamageDrones()
			self:DamageSupplyGrid()
		end)
	end
end

function CaveInRubble:DamageSupplyGrid()
	local filter = function(o)
		return IsKindOf(o, "BreakableSupplyGridElement")
	end
	
	local object_hex_grid = GetObjectHexGrid(self)
	local elements = HexGridShapeGetObjectList(object_hex_grid, self, self:GetShapePoints(), nil, nil, filter)
	for _,element in ipairs(elements) do
		element:Break()
	end
end

function CaveInRubble:DamageTracks()
	local object_hex_grid = GetObjectHexGrid(self).grid
	local shape = self:GetShapePoints()
	local elements = HexGridShapeGetObjectList(object_hex_grid, self, shape, nil, nil, function(obj)
		return IsKindOf(obj, "TrackGridElement") and IsValid(obj) and not obj:IsKindOf("ConstructionSite") and not obj.broken
	end)
	local broken_tracks = BreakTracks(elements)
	for track in pairs(broken_tracks) do
		self:ShroudObject(track)
	end
end

function CaveInRubble:DamageBuildings()
	local object_hex_grid = GetObjectHexGrid(self).grid
	local shape = self:GetShapePoints()
	local buildings = HexGridShapeGetObjectList(object_hex_grid, self, shape, nil, nil, function(obj)
		return IsKindOf(obj, "Building") and obj:CanGetDamagedBy(self)
	end)
	if not next(buildings) then
		PlayFX("CaveInsHitGround", "start", self)
	end
	
	for _, building in ipairs(buildings) do
		if not IsKindOf(building, "Dome") then
			PlayFX("CaveInsHitBuilding", "start", self)
			self:ShroudObject(building)
			building:UpdateWorking()
		end
		building:SetMalfunction()
	end
end

function CaveInRubble:DamageDrones()
	local shape_points = self:GetShapePoints()
	
	local pos = self:GetVisualPos()
	local angle = self:GetVisualAngle()
	local dir = HexAngleToDirection(angle)
	local cq, cr = WorldToHex(pos)
	
	for _,shape_pt in ipairs (shape_points) do
		local sx, sy = shape_pt:xy()
		local q, r = HexRotate(sx, sy, dir)
		local hx, hy = HexToWorld(cq + q, cr + r)
		local drones = self:MapGet(point(hx, hy), "hex", 0, "DroneBase")
		for _,drone in ipairs(drones) do
			PlayFX("CaveInsHitDrone", "start", self)
			drone:SetMalfunction()
			self:ShroudObject(drone)
		end
	end	
end

function CaveInRubble:ShroudObject(object)
	if IsKindOf(object, "Shroudable") then
		object.shrouding_rubble = object.shrouding_rubble or {}
		table.insert_unique(object.shrouding_rubble, self)
	end

	self.shrouded_objects = self.shrouded_objects or {}
	table.insert_unique(self.shrouded_objects, object)
end

function CaveInRubble:CanBeCleared()
	if self.requires_clearing_tech then
		return UIColony:IsTechResearched("LowGExcavationPermits") and RubbleBase.CanBeCleared(self)
	end
	return RubbleBase.CanBeCleared(self)
end

function OnMsg.GatherFXActions(list)
	list[#list + 1] = "CaveInsFalling"
	list[#list + 1] = "CaveInsHitGround"
	list[#list + 1] = "CaveInsHitBuilding"
	list[#list + 1] = "CaveInsHitDome"
	list[#list + 1] = "CaveInsHitDrone"
end