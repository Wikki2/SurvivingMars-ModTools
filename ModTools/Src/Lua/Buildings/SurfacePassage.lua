DefineClass.SurfacePassageBase = {
	__parents = {
		"Building",
		"SpawnsSurfaceTunnelOnCityInit",
		"Deposition", 
		"Object", 
		"ExplorableObject"
	},
	flags = { efSelectable = false },
	revealed = true,
	maintenance_resource_type = "no_maintenance",
	other = false,
	elevator = false,
	building_update_time = false,
	elevator_construction = false,

	display_icon = "UI/IconsRemaster/Buildings/surface_passage.tga",
	-- !!!
	CustomDataType = "SurfacePassage"
}

function SurfacePassageBase:GameInit()
	local pts, dt, dtpts = TerrainDeposit_CountTiles(self:GetFlattenShape(), self)
	self:SetDepositionType(DepositionTypes[dt])
	self:SetDepositionScale(7)
	self:SetDepositionAxis(point(5, 5, 126))
	self:SetDepositionFadeStart(98)
	self:SetDepositionFadeEnd(100)
	self:SetDepositionFadeCurve(6)	--self:SetDepositionFadeCurve(6.9)
	self:SetDepositionAlphaStart(20)
	self:SetDepositionAlphaEnd(23)
end

function SurfacePassageBase:IsValidPlacement()
	local buildable_grid = GetBuildableGrid(self)
	local outline = GetEntityOutlineShape(self.entity)
	local placed_flat = IsTerrainFlatForPlacement(buildable_grid, outline, self:GetPos(), self:GetAngle())
	return placed_flat
end

function FindPassageSpawnPos(map, object_hex_grid, buildable, pos, angle, outline, min_dist, passages)
	local position = false
	local attempts = 10
	while not position and attempts > 0 do
		local x, y, depth = FindBuildableAreaAround(object_hex_grid, buildable, pos, angle, outline)
		if x then
			position = point(x, y, depth)
			if min_dist and #passages > 0 then
				local _, _, closest_dist = table.min(passages, function(passage)
					return position:Dist2D(passage)
				end)
				if closest_dist < min_dist and attempts > 1 then
					position = false
				end
			end
			if position then
				break
			end
		end
		-- Fallback to any random position if none can be found on the buildable grid from the initial starting position
		pos = GetRandomPassableAroundOnMap(map, pos) or GetRandomPassable(map)
		attempts = attempts - 1
	end

	return position
end

function SpawnUndergroundPassage(map, pos, angle, min_dist, passages)
	pos = SnapWorldToHex(pos)
	angle = SnapWorldToHexAngle(angle)

	local class = "UndergroundPassage"
	local template = BuildingTemplates[class]
	local flatten = template:GetFlattenShape()
	--[[
	local peripheral = GetEntityPeripheralHexShape(template:GetEntity())

	local shape, used = {}, {}
	UnionHexesShape(flatten, shape, used)
	UnionHexesShape(peripheral, shape, used)
	--]]

	local shape = flatten
	local position = FindPassageSpawnPos(map, map.object_hex_grid, map.buildable, pos, angle, shape, min_dist, passages)
	if position then
		position = map:SnapToTerrain(position)

		local underground_passage = PlaceBuildingIn(class, map)
		underground_passage:SetPos(position)
		underground_passage:SetAngle(angle)
		underground_passage:SetGameFlags(const.gofPermanent)
		FlattenTerrainInBuildShape(shape, underground_passage, "flatten unbuildable")
		--DrawHexesShape(shape, position, angle, const.clrWhite)
		--DrawHexesShape(peripheral, position, angle, const.clrRed)

		return underground_passage
	else
		return false
	end
end

function SurfacePassageBase:SpawnLinkedUndergroundPassage(city)
	local is_valid = self:IsValidPlacement()
	assert(is_valid, "Invalid placement for passage in " .. self:GetMap())
	if not is_valid then
		return
	end

	return SpawnUndergroundPassage(city:GetMap(), self:GetPos(), self:GetAngle(), city:Random())
end

function SurfacePassageBase:Link(other)
	self.other = other
	other.other = self
end

function SurfacePassageBase:CheatSpawnLinkedUndergroundPassage()
	if not self.other then
		local underground_passage = self:SpawnLinkedUndergroundPassage()
		if underground_passage then
			self:Link(underground_passage)
		end
	end
end

function SurfacePassageBase:CanSnapTo()
	return not self.elevator_construction and not self.elevator
end

function SurfacePassageBase:SnappedObjectPlaced(building)
	if IsKindOf(building, "ConstructionSite") then
		self.elevator_construction = building
		self.other.elevator_construction = building.linked_obj
	end
end

function SurfacePassageBase:CanGetDamagedBy(rubble)
	return false
end

function OnMsg.ConstructionSiteRemoved(construction_site)
	if construction_site and IsKindOf(construction_site.building_class_proto, "ElevatorBase") then
		local passage = construction_site.snapped_to
		if passage then
			passage.elevator_construction = false
			passage.other.elevator_construction = false
		end 
	end
end

