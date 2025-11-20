DefineClass.OpenCityBase = {
	__parents = { "Dome" },
	
	--open city
	hex_shape_combined = false,
	hex_shape_outline = false,
	hex_shape_interior = false,
	hex_shape_build = false,
	hex_shape_build_inverse = false,
	hex_shape_peripheral = false,
	road_hexes = false,
	shape_connections = false,
	pipe_connections = false,
	pipe_spots = false,
	lifesupportgrid_spots = false,
	use_demolished_state = false,
	open_air = true,
	
	--modifiers
	breathable_air_compensation_modifier = false, --power consumption reduction doesn't affect this building
	
	--dome
	configurable_attaches = { },
}

function OpenCityBase:Init()
	self.shape_connections = { }
	self.pipe_connections = { }
end
	
function OpenCityBase:GameInit()
	self.breathable_air_compensation_modifier = ObjectModifier:new{
		target = self,
		id = "BreathableAtmosphereCompensation",
		prop = "electricity_consumption",
		percent = const.Terraforming.OpenDome_ElectricityReduction,
	}
	if not GetAtmosphereBreathable(self:GetMap()) then
		self.breathable_air_compensation_modifier:TurnOff()
	end
end

function OpenCityBase:Done(done_map)
	if done_map then return end
	Building.RestoreTerrain(self, self, "force_terrain_type", nil)
end

function OpenCityBase:HasAir()
	return GetAtmosphereBreathable(self:GetMap())
end

function OpenCityBase:HasFreeLivingSpaceFor(traits)
	return GetAtmosphereBreathable(self:GetMap()) and Dome.HasFreeLivingSpaceFor(self, traits)
end

function OpenCityBase:ApplyToGrids()
	if not self.hex_shape_outline then
		local entity = self:GetEntity()
		local components = self:GetAttaches("OpenCityComponent")
		
		--fix electricty & water consumption base values
		local all_components = #OpenCityEntity_GetAttaches(entity, "OpenCityComponent")
		local placed_components = #components
		local percent = MulDivRound(100, placed_components, all_components)
		if percent < 100 then
			self:SetBase("electricity_consumption", MulDivRound(self.base_electricity_consumption, percent, 100))
			self:SetBase("water_consumption",       MulDivRound(self.base_water_consumption,       percent, 100))
		end
		
		local placable = { }
		for i=1,#components do
			local spot_idx = components[i]:GetAttachSpot()
			placable[spot_idx] = true
		end
		
		self.hex_shape_combined = OpenCityEntity_GenerateHexShape(entity, placable, GetEntityOutlineShape)
		self.hex_shape_build = OpenCityEntity_GenerateHexShape(entity, placable, GetEntityBuildShape)
		
		local find = table.find
		local shape = self.hex_shape_combined
		local outline, interior, build_inverse = { }, { }, { }
		for i, hex in ipairs(shape) do
			local n = 0
			for dir, neighbour in ipairs(HexNeighbours) do
				neighbour = hex + neighbour
				if find(shape, neighbour) then
					n = n + 1
				end
			end
			if n < 6 then
				table.insert(outline, hex)
			else
				table.insert(interior, hex)
				if not table.find(self.hex_shape_build, hex) then
					table.insert(build_inverse, hex)
				end
			end
		end
		self.hex_shape_outline = outline
		self.hex_shape_interior = interior
		self.hex_shape_build_inverse = build_inverse
		self.hex_shape_peripheral = GetPeripheralHexShape(outline, interior)
	end
	
	Dome.ApplyToGrids(self)
end

function OpenCityBase:GetShapePoints()
	return self.hex_shape_outline or Dome.GetShapePoints(self)
end

function OpenCityBase:GetBuildShape()
	return self.hex_shape_combined or Dome.GetBuildShape(self)
end

function OpenCityBase:GetBuildableAreaShape()
	return self.hex_shape_build or Dome.GetBuildShape(self)
end

function OpenCityBase:GetInverseBuildShape()
	return self.hex_shape_build_inverse or Dome.GetInverseBuildShape(self)
end

function OpenCityBase:GetInteriorShape()
	return self.hex_shape_interior or Dome.GetInteriorShape(self)
end

function OpenCityBase:GetOutlineShape()
	return self:GetShapePoints()
end

function OpenCityBase:GetFlattenShape(obj)
	if obj then
		return obj:GetFlattenShape()
	end
	
	return self:GetBuildShape()
end

function OpenCityBase:GetRoadHexes()
	if not self.road_hexes then
		self.road_hexes = self:GenerateRoadHexes()
	end
	
	return self.road_hexes
end

function OpenCityBase:GetPeripheralShape()
	return self.hex_shape_peripheral or GetEntityPeripheralHexShape(self:GetEntity())
end

function OpenCityBase:CalcOpenAirEntity()
	return self:GetEntity()
end

function OpenCityBase:ChangeOpenAirState(open)
end

function OpenCityBase:GetSupplyGridConnectionShapePoints(supply_resource)
	if not self.shape_connections then
		return empty_table
	end
	
	return Dome.GetSupplyGridConnectionShapePoints(self, supply_resource)
end

function OpenCityBase:GetShapeConnections(supply_resource)
	if not self.shape_connections then
		return empty_table
	end
	
	if not self.shape_connections[supply_resource] then
		self.shape_connections[supply_resource] = self:GenerateShapeConnections(supply_resource)
	end
	
	return self.shape_connections[supply_resource]
end

local function ResetOpenCitySpotCache(open_city)
	open_city.pipe_connections = { }
	open_city.pipe_spots = false
	open_city.lifesupportgrid_spots = false
	--forces recalculation immediately
	open_city:GetPipeConnections()
end

local function ResetAllOpenCitySpotCaches()
	if not GameState.gameplay then return end
	CreateGameTimeThread(AllMapsForEach, "map", "OpenCityBase", ResetOpenCitySpotCache)
end

OnMsg.EntitiesLoaded = ResetAllOpenCitySpotCaches
OnMsg.LoadGame = ResetAllOpenCitySpotCaches

local spots = { "Tube", "Tubeleft", "Tuberight", "Tubestraight" }
local spot_attach = { "Tube", "TubeLeft", "TubeRight", "TubeStraight" }
local decor_spot = "Tubedecor"
function OpenCityBase:GetPipeConnections(force)
	if not self.pipe_connections then
		return empty_table
	end

	local gsn = force or self:GetGridSkinName()
	local entity = self:GetEntity()
	local grid_skin_entity = self:GetEntityNameForPipeConnections(gsn)
	local cache_key = xxhash64(entity, grid_skin_entity)
	if not self.pipe_connections[cache_key] then
		if not self.pipe_spots then
			self:CachePipeSpots()
		end
		
		local skin = TubeSkinsBuildingConnections[gsn]
		
		--TODO what is a decor spot?
		local decor_spot_info_t
		
		local list = { }
		self.pipe_connections[cache_key] = list
		
		for i=1,#self.pipe_spots do
			local spot_idx = self.pipe_spots[i]
			local spot_name = GetSpotName(entity, spot_idx)
			self:ProcessPipeSpot(list, entity, spot_idx, spot_name, skin, grid_skin_entity, decor_spot_info_t)
		end
	end
	
	return self.pipe_connections[cache_key]
end

function OpenCity_ParseAnnotation(annotation)
	--at the end of each autoattach annotation there must be a comma and then a unique number
	--example: "att,OpenCityComponentRoad,show,123"
	
	local idx = string.match(annotation, "^.*(),") --index of last comma in the string
	local annot_num = string.sub(annotation, (idx or 0) + 1)
	return tonumber(string.trim_spaces(annot_num))
end

function OpenCityBase:CachePipeSpots()
	local spots_by_annot = { }
	local entity = self:GetEntity()

	--find the annotation number of all "Tube" spots
	local first, last = GetSpotRange(entity, "idle", "Tube")
	for spot_idx=first, last do
		local annot = tonumber(GetSpotAnnotation(entity, spot_idx) or "") or false
		local list = spots_by_annot[annot] or { }
		table.insert(list, spot_idx)
		spots_by_annot[annot] = list
	end
	
	--find existing components that have a "Tube" spot associated
	--they have the same annotation number (also valid for "Lifesupportgrid" spots)
	local comps_by_annot = { }
	local all_attaches = self:GetAttaches("OpenCityComponent")
	for i=1,#all_attaches do
		local spot_idx = all_attaches[i]:GetAttachSpot()
		local annot = GetSpotAnnotation(entity, spot_idx)
		local annot = OpenCity_ParseAnnotation(annot)
		if spots_by_annot[annot] then
			comps_by_annot[annot] = true
		end
	end
	
	--cache all valid "Tube" spot indices
	self.pipe_spots = { }
	for annot,tube_spots in pairs(spots_by_annot) do
		if comps_by_annot[annot] or not annot then
			table.iappend(self.pipe_spots, tube_spots)
		end
	end
	
	--cache all valid "Lifesupportgrid" spot indices (valid = the associated component exists)
	self.lifesupportgrid_spots = { }
	local first, last = GetSpotRange(entity, "idle", "Lifesupportgrid")
	for spot_idx=first, last do
		local annot = tonumber(GetSpotAnnotation(entity, spot_idx) or "") or false
		if comps_by_annot[annot] or not annot then
			table.insert(self.lifesupportgrid_spots, spot_idx)
		end
	end
end

function OpenCityBase:GetAllPipeSpots()
	return self.lifesupportgrid_spots or empty_table
end

function OpenCityBase:GetWorkNotPossibleReason()
	if not self:HasAir() then
		return "NoOxygenOpenCity"
	end
	if not self:HasWater() then
		return "NoWater"
	end
	return Building.GetWorkNotPossibleReason(self)
end


function OnMsg.GatherUIBuildingPrerequisites(building, reasons)
	local building_class = g_Classes[building.object_class]
	if not IsKindOf(building_class, "OpenCityBase") then return end
	if GetAtmosphereBreathable(CurrentMap) then return end
	table.insert(reasons, T(12340, "<em>Requires breathable atmosphere.</em> Improve the Atmosphere <icon_AtmosphereTP_alt> and the Temperature<icon_TemperatureTP_alt> of the planet to support life outside of Domes."))
end

function OnMsg.BreathableAtmosphereChanged(breathable)
	if not MainCity.labels then return end
	
	for i, open_city in ipairs(MainCity.labels.OpenCity) do
		--compensation for lowered power consumption because of breathable air
		if breathable then
			open_city.breathable_air_compensation_modifier:TurnOn()
		else
			open_city.breathable_air_compensation_modifier:TurnOff()
		end
		open_city:UpdateSupplyInterruptionStatuses()
		open_city:CheckConditionsAll()
		if not breathable then
			for _, colonist in ipairs(open_city.labels.Colonist) do
				colonist:TryToEmigrate()
			end
		end
 	end
end
