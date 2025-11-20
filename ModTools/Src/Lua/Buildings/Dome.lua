const.DomeCap = max_int
local max_visible_fractures = 4
local max_visible_leaks = 4

function AreDomesCapped()
	return #UICity.labels.Dome >= const.DomeCap
end

--fx control objs
DefineClass.ScrollableUV = { --todo: move me
	__parents = { "Object", "ComponentCustomData" },
	entity = "Dome_WaterFlow",
	scroll_speed = 1000,
}

function ScrollableUV:Init()
	self:SetCustomData(0, self.scroll_speed)
end

function ScrollableUV:SetScrollSpeed(v)
	self.scroll_speed = v
	self:SetCustomData(0, self.scroll_speed)
end

local stat_scale = const.Scale.Stat
local max_stat = const.Scale.Stat * 100

DefineClass.DomeInteriorBase = {
	__parents = { "SyncObject" },
	dome = false,
	is_tall = false, --fixes asserts when dragging pipes around.
}
function DomeInteriorBase:SelectionPropagate()
	return self.dome
end

DefineClass.DomeInterior = {
	__parents = { "DomeInteriorBase", "DoesNotObstructConstruction" },
}

function DomeInterior:GetShapePoints()
	return GetEntityOutlineShape(self:GetEntity())
end

DefineClass.BlockingDomeInterior = {
	__parents = { "DomeInteriorBase" },
}
GameVar("g_DomeVersion", 0)
GameVar("g_DomeToDomeDist", {}, weak_keys_meta)
local IsPoint = IsPoint
local IsKindOf = IsKindOf
local IsPointInsideObject2D = IsPointInsideObject2D
local HexGridGetObject = HexGridGetObject
local WorldToHex = WorldToHex
local IsValidPos = CObject.IsValidPos
local GetTopmostParent = GetTopmostParent
local invalid_pos = InvalidPos()
local GetPassablePointNearby = GetPassablePointNearby


--[[@@@
Check for a dome at given hex coordinates.
Fast procedure that uses the object grid only.
@function object, bool GetDomeAtHex(q, r)
@param int q, r - hex coordinates.
@result object dome - the dome found.
@result bool interior - specifies if the pos is located in the interior area (not at the border).
]]
function GetDomeAtHex(object_hex_grid, q, r)
	local res = object_hex_grid:GetObject(q, r, "DomeInterior")
	if res then
		return res.dome, true
	end
	return object_hex_grid:GetObject(q, r, "Dome")
end
local GetDomeAtHex = GetDomeAtHex

--[[@@@
Check for a dome at given object or point location.
Procedure that uses the object grid or a fast surface collision test with the dome glass if the pos is at the dome border.
@function object GetDomeAtPoint(object_hex_grid, pos)
@param point pos - point or object which location to be checked.
@result object dome - the dome found.
]]
function GetDomeAtPoint(object_hex_grid, pos)
	local dome, interior = GetDomeAtHex(object_hex_grid, WorldToHex(pos))
	if not dome or dome.destroyed then
		return false
	end
	if not interior then
		local glass = dome:GetCollisionGlassObj()
		if glass and not IsPointInsideObject2D(pos, glass, EntitySurfaces.Collision) then
			return false
		end
	end
	return dome
end
local GetDomeAtPoint = GetDomeAtPoint

--[[@@@
Check if an object is located in a dome.
General purpose procedure that handle all possible cases (buildings, units, etc).
@function object IsObjInDome(obj)
@param object obj - object to be checked.
@result object dome - the dome found.
]]
function IsObjInDome(obj)
	if not IsValid(obj) then return false end
	if IsKindOfClasses(obj, "Building", "ResourcePile") then
		return obj.parent_dome
	end
	if IsKindOf(obj, "Unit") then
		return IsUnitInDome(obj)
	end
	if IsKindOfClasses(obj, "LifeSupportGridElement", "ElectricityGridElement") then --domes, cables and pipes are never in a dome.
		return false
	end
	if IsKindOf(obj, "Object") then
		if IsKindOf(obj, "FlyingObject") and not obj:IsLanded() then
			return false
		end
		local parent = obj:GetParent()
		if IsKindOf(parent, "Dome") then
			return parent
		end
	end
	
	local template = BuildingTemplates[obj.class]
	if template and template.build_category == "Wonders" then
		return false
	end
	
	local object_hex_grid = GetObjectHexGrid(obj)
	return GetDomeAtPoint(object_hex_grid, obj)
end
local IsObjInDome = IsObjInDome

function GetDomeForBuilding(bld)
	assert(IsKindOf(bld, "Building"))
	local template = BuildingTemplates[bld.class]
	if template and template.build_category == "Wonders" then
		return false
	end
	local object_hex_grid = GetObjectHexGrid(bld)
	return GetDomeAtPoint(object_hex_grid, bld)
end

--[[@@@
Check if an unit is located in a dome.
Specialized procedure for faster checking if a unit is located in a dome (colonists, drones, etc).
@function object IsUnitInDome(unit)
@param object unit - unit to be checked.
@result object dome - the dome found.
]]
function IsUnitInDome(unit)
	if unit.holder then
		return IsObjInDome(unit.holder)
	else
		local object_hex_grid = GetObjectHexGrid(unit)
		return IsValidPos(unit) and GetDomeAtPoint(object_hex_grid, GetTopmostParent(unit))
	end
end
local IsUnitInDome = IsUnitInDome

local function ResolveDome(bld)
	if IsPoint(bld) then return GetDomeAtPoint(GetActiveObjectHexGrid(), bld)
	elseif IsKindOf(bld, "Dome") then return bld
	elseif IsKindOf(bld, "Unit") then return IsUnitInDome(bld)
	elseif IsKindOf(bld, "Building") then return bld.parent_dome
	else return GetDomeAtPoint(GetObjectHexGrid(bld), bld)
	end
end

local function ResolvePos(map, bld1, bld2)
	local pos
	if IsPoint(bld1) then
		pos = bld1
	else
		if IsKindOf(bld1, "Unit") then
			bld1 = IsUnitInDome(bld1) or bld1.holder or bld1
		end
		if IsValid(bld1) then
			if IsKindOf(bld1, "Building") then
				bld1 = bld1.parent_dome or bld1
				pos = bld1:GetEntrancePos(bld2)
				pos = pos or bld2 and bld1:GetSpotPos(bld1:GetNearestSpot("idle", "Workdrone", bld2))
			end
			pos = pos or bld1:GetPos()
		end
	end
	return pos and invalid_pos ~= pos and map:GetPassablePointNearby(pos)
end

local function CheckWalkableDistance(map, bld1, bld2)
	local p1, p2 = ResolvePos(map, bld1, bld2), ResolvePos(map, bld2, bld1)
	if not p1 or not p2 then
		return false, max_int
	end
	if p1 == p2 then
		return true, 0
	end

	local len_sl = p1:Dist2D(p2)

	local dome_walk_dist = const.ColonistMaxDomeWalkDist
	if len_sl > dome_walk_dist then
		return false, len_sl, true
	end
		
	local has_path, len = PathLenCached(map, p1, p2, Colonist.pfclass, dome_walk_dist)
	
	if has_path and len > dome_walk_dist then
		has_path = false
	end
	return has_path or false, len
end

local unpack = table.unpack

function UpdateDistToDomes(cur_dome, action)
	local d2d = g_DomeToDomeDist
	local changed
	if action == "remove" then
		for _, dome in ipairs(cur_dome.city.labels.Dome) do		
			if dome ~= cur_dome then
				d2d[dome][cur_dome] = nil
				dome.dome_dist_version = dome.dome_dist_version + 1
			end
		end
		d2d[cur_dome] = nil
		changed = true
	else
		d2d[cur_dome] = d2d[cur_dome] or setmetatable({}, weak_keys_meta)
		local map = cur_dome:GetMap()
		for _, dome in ipairs(cur_dome.city.labels.Dome) do
			if dome ~= cur_dome then
				local walkable, dist, too_far = unpack(d2d[cur_dome][dome] or empty_table)
				if not too_far then
					local new_walkable, new_dist, new_too_far = CheckWalkableDistance(map, cur_dome, dome)
					if walkable ~= new_walkable or dist ~= new_dist or too_far ~= new_too_far then
						local data = {new_walkable, new_dist, new_too_far}
						d2d[cur_dome][dome] = data
						d2d[dome] = d2d[dome] or setmetatable({}, weak_keys_meta)
						d2d[dome][cur_dome] = data
						dome.dome_dist_version = dome.dome_dist_version + 1
						changed = true
					end
				end
			end	
		end
	end
	if changed then
		cur_dome.dome_dist_version = cur_dome.dome_dist_version + 1
	end
end

function IsInWalkingDist(bld1, bld2)
	return IsInWalkingDistDome(ResolveDome(bld1) or bld1, ResolveDome(bld2) or bld2)
end

function IsInWalkingDistDome(bld1, bld2)
	if bld1 == bld2 then
		return true, 0
	end
	local map = ResolveMap(bld1)
	if map and map ~= (ResolveMap(bld2) or map) then
		return false
	end
	map = map or ResolveMap(bld2)
	local dist_map = g_DomeToDomeDist[bld1]
	local dist = dist_map and dist_map[bld2]
	if dist then
		local min_dist_to_ignore_passage = const.ColonistMinDistToIgnorePassage
		--only when bld1 and bld2 are domes can there be cache, hence
		return dist[1] or AreDomesConnectedWithPassage(bld1, bld2) 
			and (GetOpenAirBuildings(map) or not IsLRTransportAvailable(map.City) or dist[2] <= min_dist_to_ignore_passage), dist[2]
	end
	return CheckWalkableDistance(map, bld1, bld2)
end

function AreDomesConnected(bld1, bld2)
	return bld1 == bld2 or GetOpenAirBuildings(bld1:GetMap()) and bld1:GetDomesInRange()[bld2] or bld1.connected_domes[bld2] or false
end

function FoundBuildingInDome(cls, dome)
	local found_in_dome = false
	if #dome.labels[cls] > 0 then -- check buildings
		return true
	end
	if not found_in_dome then
		local constructions = dome.labels.ConstructionSite
		for _, obj in ipairs(dome.labels.ConstructionSite) do
			if obj.building_class == cls then
				return true
			end
		end
	end
end

DefineClass.OpenAirBuilding = {
	__parents = { "Building" },
	open_air = false,
}

function IsObjInOpenAir(obj)
	local dome = IsObjInDome(obj)
	return not dome or dome.open_air
end

DefineClass.Dome = {
	__parents = { "ElectricityConsumer", "LifeSupportConsumer", "ShuttleLanding", "Renamable", "OpenAirBuilding", "Community" },
	
	flags = { efWalkable = true },
	
	properties = {
		{ id = "name", name = T(638, "Dome name"), editor = "text", category = "Dome", default = ""},
		{ id = "ColonistCount", editor = "number", default = 0, no_edit = true },
		{ template = true, id = "DailySanityRecoverDome", name = T(641, "Colonist Sanity Recover per Sol"), editor = "number", default = 0, scale = "Stat", modifiable = true },
	},
	
	pin_rollover = T(7780, "<PinDescription>"),
	
	building_update_time = const.HourDuration,
	clear_soil_underneath = true,
	
	cupola_attach = false,
	cupola_interior_marker = false,
	tube_attaches = false,
	fractures = false,
	fractures_oxygen_modifier = false,
	visualizing_oxygen_leak = false,
	supply_resource_to_consider_max_flow = 30000, --presentation related, when grid supplies this much air/water it will play fx at 100%. this is about 3 moxies/water extractors.
	
	configurable_attaches = {
		{"DomeBasic_Glass", "Origin"},
		{"Dome_Entrance", "Entrance"},
		{"Dome_EntranceTube", "Entrancetube"},
	},
	landing_spot_name = "Landing",
	landing_reservation = true,	

	allow_work_in_connected = true,
	allow_service_in_connected = true,
	
	working_medical_building = false, -- the time of a last check for working medical buildings

	clones_created = false,
	
	renegade_progress = 0,
	next_crime_events_check = 0,
	
	my_interior = false,
	walkable_points = false,
	
	stock_max = 0,

	dome_entrances = empty_table,
	
	fx_actor_base_class = "Dome",
	
	panic_markers = false,
	init_with_skin = false,
	
	dust_lerp_thread = false,
	heat_lerp_thread = false,
	
	dome_dist_version = 0,
	domes_in_range_version = 0,
	
	domes_in_range = false,
	connected_domes = false,   --{connected_dome = numberofconnections, ...}
	passage_entrances = false, --{connected_dome = {pt,pt,pt...}}
	passage_exits = false,     --{connected_dome = {pt,pt,pt...}}
	
	connected_union = false,
	connected_version = 0,
	connected_union_version = 0,
	
	air_interrupted = false,
	water_interrupted = false,
	power_interrupted = false,
	supply_interrupted = false,
	
	passage_skin_override = false,
	
	change_skin_closed_thread = false,
	
	future_is_open = false,
	
	sight_satisfaction_spire_bonus = 3,

	ToggleDomePolicy = Community.TogglePolicy, -- deprecated
	
	media_center_working_check_version = -1, -- media center working state check version
	media_center_working = false, -- last version of media center working state
	
	need_service_fails = false,
}

local dome_lerp_dust_total_time = 1000
local dome_lerp_dust_delta = 25
function Dome:SetDustVisualsPerc(perc)
	if IsValidThread(self.dust_lerp_thread) then
		DeleteThread(self.dust_lerp_thread)
		self.dust_lerp_thread = false
	end
	
	local current_dust_perc = MulDivRound(self:GetDust(), 100, 255)
	if perc == current_dust_perc then 
		RequiresMaintenance.SetDustVisualsPerc(self, perc)
		return 
	end
	
	self.dust_lerp_thread = CreateGameTimeThread(function(self, current_dust_perc, perc, dome_lerp_dust_total_time, dome_lerp_dust_delta)
		local start_t = GameTime()
		local total_t = MulDivRound(dome_lerp_dust_total_time, abs(perc - current_dust_perc), 100)
		local lerp_f = ValueLerp(current_dust_perc, perc, total_t, true)
		local lerped = current_dust_perc
		Sleep(dome_lerp_dust_delta)
		while IsValid(self) and lerped ~= perc do
			lerped = lerp_f(GameTime() - start_t)
			RequiresMaintenance.SetDustVisualsPerc(self, lerped)
			
			Sleep(dome_lerp_dust_delta)
		end
	end, self, current_dust_perc, perc, dome_lerp_dust_total_time, dome_lerp_dust_delta)
end

local dome_lerp_heat_total_time = 5000
local dome_lerp_heat_delta = 50
function Dome:SetHeat(heat)
	if IsValidThread(self.heat_lerp_thread) then
		DeleteThread(self.heat_lerp_thread)
		self.heat_lerp_thread = false
	end

	local glass = self:GetCollisionGlassObj()
	if not glass then return end
	local current_heat = glass:GetHeat()
	if heat == current_heat then
		return 
	end

	self.heat_lerp_thread = CreateGameTimeThread(function(glass, heat, current_heat, dome_lerp_heat_total_time, dome_lerp_heat_delta)
		local start_t = GameTime()
		local total_t = MulDivRound(dome_lerp_heat_total_time, abs(heat - current_heat), 255)
		local lerp_f = ValueLerp(current_heat, heat, total_t, true)
		local lerped = current_heat
		Sleep(dome_lerp_heat_delta)
		while IsValid(glass) and lerped ~= heat do
			lerped = lerp_f(GameTime() - start_t)
			glass:SetHeat(lerped)
			
			Sleep(dome_lerp_heat_delta)
		end
	end, glass, heat, current_heat, dome_lerp_heat_total_time, dome_lerp_heat_delta)
end

function Dome:GetSightSatisfaction()
	return self.sight_satisfaction + (self:HasSpire() and self.sight_satisfaction_spire_bonus or 0)
end

function Dome:GetName()	
	local name = self.display_name
	if self:HasSpire() then
		name = T{12882, "<dome> with Spire", dome = name}
	end
	
	return name
end

function Dome:GetDustPerc()
	return self.working and 0 or RequiresMaintenance.GetDustPerc(self)
end

function OnMsg.GatherAllLabels(labels)
	labels.Dome = true
	labels.Building = true
	labels.Workplace = true
	labels.Residence = true
	labels.Colonist = true
	labels.SupplyGridBuildings = true
	labels.FactoryBuildings = true
	labels.ResearchBuildings = true
	labels.EntertainmentBuildings  = true
	labels.EducationBuildings = true
end

function Dome:InitPassageTables()
	self.connected_domes = self.connected_domes or {}
	self.passage_entrances = self.passage_entrances or {}
	self.passage_exits = self.passage_exits or {}
end

function Dome:Init()
	Community.Init(self)
	self:InitEmptyLabel("Building")
	self:InitEmptyLabel("Residence")
	self:InitEmptyLabel("Unemployed")
	self:InitEmptyLabel("Homeless")
	self:InitEmptyLabel("Employed")
	self:InitEmptyLabel("SupplyGridBuildings") --either el or ls grid buildings, used to be supply_objects_inside
	self.fractures_oxygen_modifier = ObjectModifier:new{target = self, prop = "air_consumption"}
	self.clones_created = 0
	self.panic_markers = {}
	self:InitPassageTables()
	
	if self.init_with_skin then
		self.configurable_attaches = self.init_with_skin[2]
		self.init_with_skin = nil
	end
	
	self.need_service_fails = {}
end

function Dome:Rebuild()
	local skin
	local skins = self:GetSkins("ignore_destroyed_state")
	if skins then
		skin = skins[table.find(skins, 1, self:GetEntity()) or 1]
	end
	Building.Rebuild(self, {dome_skin = skin})
end

function Dome:InitResourceSpots()
	Building.InitResourceSpots(self)
	for i = 1, #self.resource_spots do
		self.resource_spots[i][2] = self.resource_spots[i][2] + 90*60
	end
end

function Dome:GetDomesInRange()
	local domes_in_range = self.domes_in_range
	if not domes_in_range or self.domes_in_range_version ~= self.dome_dist_version then
		domes_in_range = setmetatable({}, weak_keys_meta)
		for dome, dist in pairs(g_DomeToDomeDist[self]) do
			if dist[1] and IsBuildingInDomeRange(self, dome) then
				domes_in_range[dome] = true
			end
		end
		self.domes_in_range = domes_in_range
		self.domes_in_range_version = self.dome_dist_version
		self.connected_version = self.connected_version + 1
	end
	return domes_in_range
end

function Dome:GetConnectedDomes()
	local connected_passages = self.connected_domes or empty_table
	if not GetOpenAirBuildings(self:GetMap()) then
		return connected_passages
	end
	local domes_in_range = self:GetDomesInRange()
	if not next(domes_in_range) then
		return connected_passages
	end
	if not next(connected_passages) then
		return domes_in_range
	end
	local connected_union = self.connected_union
	if not connected_union or self.connected_union_version ~= self.connected_version then
		connected_union = {}
		for dome in pairs(domes_in_range) do
			connected_union[dome] = true
		end
		for dome in pairs(connected_passages) do
			connected_union[dome] = true
		end
		self.connected_union = connected_union
		self.connected_union_version = self.connected_version
	end
	return connected_union or empty_table
end

local function recursive_enum_dome_workplaces(dome, colonist, work_or_train, workplaces_list, seen)
	seen[dome] = true
	
	if #dome.labels.Workplace > 0 then
		workplaces_list[#workplaces_list + 1] = dome.labels.Workplace
	end
		
	-- enum stations connected to the currently processed dome
	for _, station in ipairs(dome:GetConnectedStations()) do
		if not seen[station] then
			seen[station] = true
			if station:IsWorkPossible() then
				if #station.labels.Workplace > 0 then
					workplaces_list[#workplaces_list + 1] = station.labels.Workplace
				end
				station:ForEachReachableStation(const.trfPassengerTransport, function(s)
					if not seen[s] then
						seen[s] = true
						if s:IsWorkPossible() and #s.labels.Workplace > 0 then
							workplaces_list[#workplaces_list + 1] = s.labels.Workplace
						end
					end
				end)
			end
		end
	end
		
	-- process connected domes we've not yet visited
	local connected_domes = dome:GetConnectedDomes()
	for cdome in pairs(connected_domes) do
		local can_work_here = work_or_train or (cdome == colonist.dome)
		can_work_here = can_work_here or cdome:CanColonistsFromDifferentDomesWorkServiceTrainHere()
		if not seen[cdome] and can_work_here then
			seen[cdome] = true
			recursive_enum_dome_workplaces(cdome, colonist, work_or_train, workplaces_list, seen)
		end
	end
end

function Dome:GetCommutableWorkplaces(colonist, reason)
	local list, visited = {}, {}
	local work_or_train = reason == "work" or reason == "training"
	recursive_enum_dome_workplaces(self, colonist, work_or_train, list, visited)
		
	return list
end

function Dome:UpdateNotWorkingBuildingsNotification()
end

function Dome:UpdateSignOffset()
	--check for spires inside and set sign_offset accordingly
	local offset = false
	if self:HasSpire() then
		local spire = self.labels.Spire[1]
		local first, last = self:GetSpotRange("Spire")
		if first ~= last then return end --oval dome with two spire spots
		local top_idx = spire:GetSpotBeginIndex("Top")
		local spire_top_pos = spire:GetSpotPos(top_idx)
		
		top_idx = self:GetSpotBeginIndex("Top")
		local dome_top_pos = self:GetSpotPos(top_idx)
		local z_offset = Max(spire_top_pos:z() - dome_top_pos:z(), 0)
		if z_offset > 0 then
			--dome sign should be above the spire sign
			z_offset = z_offset + 20 * guim
		end
		offset = point(0,0,z_offset)
	end
	self.sign_offset = offset
	self:UpdateSignsVisibility()
end

local function DomesInPerilParamFunc(displayed_in_notif)
	local list_items = {}
	local domes = {}
	for _, data in pairs(displayed_in_notif) do
		local bld = data.obj
		local reason_id = data.reason_id
		local name = Untranslated(bld.name)
		local icon 
		local reason
		if name and name ~= "" then
			if reason_id=="NoWater" then				
				reason = T{237912333774, "<name> - not enough water", name = name }
				icon = "UI/Icons/res_water"
				list_items[#list_items + 1] = {obj = bld,reason_id = reason_id,  reason = reason, obj_icon = bld.display_icon, reason_icon = icon}
			elseif reason_id=="NoOxygen"  then
				reason = T{700878583033, "<name> - not enough oxygen", name = name }
				icon = "UI/Icons/res_oxygen"
				list_items[#list_items + 1] = {obj = bld,reason_id = reason_id,  reason = reason, obj_icon = bld.display_icon, reason_icon = icon}
			elseif reason_id=="NoPower"  then
				reason = T{992991578904, "<name> - not enough power", name = name }
				icon = "UI/Icons/res_electricity"
				list_items[#list_items + 1] = {obj = bld,reason_id = reason_id,  reason = reason, obj_icon = bld.display_icon, reason_icon = icon}
			elseif reason_id=="Fractures" then
				reason = T{960599995559, "<name> - <num_fractures> fractures", name = name }
				list_items[#list_items + 1] = {num_fractures = #bld.fractures, obj = bld,reason_id = reason_id,  reason = reason, obj_icon = bld.display_icon, reason_icon = icon}
			elseif reason_id=="Starving" then
				local num = bld:CountStarvingColonists()
				reason = T{160564497317, "<name> - <num_starving> starving colonists ", name = name}
				icon  = "UI/Icons/res_food"
				list_items[#list_items + 1] = { num_starving = num,obj = bld,reason_id = reason_id,  reason = reason, obj_icon = bld.display_icon, reason_icon = icon}
			end
			domes[bld] = true
		end
	end
	local count = table.count(domes)
	return {count = count, rollover_title = count==1 and T(370644207263, "Dome in risk") or T(431786833295, "Domes in risk"), items = list_items or empty_table}
end

GameVar("g_DomesInPeril", {})
GlobalGameTimeThread("DomeInPerilNotif", function()
	HandleNewObjsNotif(g_DomesInPeril, "DomeInPeril", nil, DomesInPerilParamFunc)
end)

function Dome:UpdateNoSuppliedDomesNotification()
	if self:HasWater() or not self.ui_working  then
		DiscardDataNotif(g_DomesInPeril, {obj = self,reason_id = "NoWater"}, self:GetMap())
	end
	if self:HasPower() or not self.ui_working then
		DiscardDataNotif(g_DomesInPeril, {obj = self,reason_id = "NoPower"}, self:GetMap())
	end
	if self:HasAir() or not self.ui_working then
		DiscardDataNotif(g_DomesInPeril, {obj = self,reason_id = "NoOxygen"}, self:GetMap())
	end

	if self.ui_working and next(self.labels.Colonist) then
		if not self:HasWater()then
			RequestDataNotif(g_DomesInPeril, "DomesWithNoLifeSupport",{obj = self,reason_id = "NoWater"}, self:GetMap())
		end
		if not self:HasPower()then
			RequestDataNotif(g_DomesInPeril, "DomesWithNoLifeSupport",{obj = self,reason_id = "NoPower"}, self:GetMap())
		end
		if not self:HasAir()then
			RequestDataNotif(g_DomesInPeril, "DomesWithNoLifeSupport",{obj = self,reason_id = "NoOxygen"}, self:GetMap())
		end
	end
end

--combined shape of outline and interior (useful for obstructor checking)
function Dome:GetBuildShape()
	return GetEntityCombinedShape(self:GetEntity())
end

--shape of grass areas where buildings can be placed (subset of interior, useful for detecting if placing something on roads)
function Dome:GetBuildableAreaShape()
	return GetEntityBuildShape(self:GetEntity())
end

function Dome:GetInverseBuildShape()
	return GetEntityInverseBuildShape(self:GetEntity())
end

function Dome:GetInteriorShape()
	return GetEntityInteriorShape(self:GetEntity())
end

function Dome:GetPeripheralShape()
	return GetEntityPeripheralHexShape(self:GetEntity())
end

function Dome:GameInit()
	if HintsEnabled then
		HintTrigger("HintSuggestLivingQuarters")
	end

	self:InitAttaches()
	self.city:AddToLabel("Dome", self)
	-- choose name
	if self.name == "" then
		self.name = GenerateMachineName("Dome")
	end
	if GameTime() == 0 then --loading
		CreateGameTimeThread(self.OnLoad, self) -- wait all GameInit-s to complete
	end

	self:UpdateNoSuppliedDomesNotification()
	self.next_crime_events_check = GameTime() + (125 + self:Random(125))*const.HourDuration
	self:UpdateConsumption() --due to special consumption (ie consumes everything always, call this)
	
	self:GenerateWalkablePoints()
	UpdateDistToDomes(self,"add")
	
	local skin, palette = self:GetCurrentSkin()
	self:SetPalette(DecodePalette(palette))
end

function Dome:AddOutskirtBuildings()
	self:MapForEach(self, "hex", self:GetOutsideWorkplacesDist() + 7, "DomeOutskirtBld", function(bld, self)
		if not self:IsBuildingInWorkRange(bld) then
			return
		end
		local dome = IsObjInDome(bld)
		if not dome or dome == self then
			bld:AddToDomeLabels(self)
		end
	end, self)
end

function Dome:Done(done_map)
	if done_map then return end
	self.city:RemoveFromLabel("Dome", self)
	self.city:RemoveFromLabel("DomeNearBeautyDeposit", self)-- for laws
	
	local objs_inside = self.labels.SupplyGridBuildings
	local blds_inside = self.labels.Building
	--disconnect
	for i = 1, #objs_inside do
		local obj = objs_inside[i]
		if IsKindOf(obj, "ElectricityGridObject") then
			obj.electricity.grid:RemoveElement(obj.electricity)
			obj.electricity = false
		end
		if IsKindOf(obj, "LifeSupportGridObject") then
			obj.water.grid:RemoveElement(obj.water)
			obj.water = false
			obj.air = false
		end
	end
	
	CreateGameTimeThread(function()
		--reconnect
		for i = 1, #objs_inside do
			local obj = objs_inside[i]
			if IsKindOf(obj, "LifeSupportGridObject") then
				LifeSupportGridObject.GameInit(obj)
			end
			if IsKindOf(obj, "ElectricityGridObject") then
				ElectricityGridObject.GameInit(obj)
			end
		end
		
		for i = 1, #blds_inside do
			blds_inside[i]:ConnectToCommandCenters()
		end
	end)
	
	--deselect
	if self == SelectedObj then
		SelectObj(false) --should provoke selchange so city can cleanup
	end
	--reset drones inside
	local drones = HexGetUnits(self:GetMap(), self, self:GetEntity(), self:GetPos(), self:GetAngle(), false, function(drone)
		return IsUnitInDome(drone) == self
	end, "Drone")
	for i = 1, #drones do
		local drone = drones[i]
		drone:SetOutside(true)
		drone:SetCommand("Reset")
	end
	
	--manage colonists, there should be no colonists,
	local colonists = self.labels.Colonist
	for i = #colonists, 1, -1 do
		local colonist = colonists[i]
		colonist:SetOutside(true)
		if colonist.dome == self then
			colonist:SetDome(false)
		end
		colonist:SetCommand("Abandoned") --seek new dome by foot.
	end
	UpdateDistToDomes(self,"remove")
end

function Dome:OnLoad()
	--check all buildings within the interior and reconnect any buildings that are not connected to our own grid.
	local object_hex_grid = GetObjectHexGrid(self)
	for _, building in ipairs(HexGridShapeGetObjectList(object_hex_grid, self, self:GetInteriorShape(), "Building")) do
		if building.parent_dome ~= self then
			building:MoveInside(self)
		end
	end
end

function Dome:BuildingDailyUpdate(day)
	local comfort = self:GetDomeComfort()
	for _, residence in ipairs(self.labels.Residence) do
		residence:SetBase("service_comfort", getmetatable(residence).service_comfort + comfort)
	end
	UpdateDistToDomes(self,"update")
	self.need_service_fails[day-2] = nil
end

function Dome:BuildingUpdate()
	Community.BuildingUpdate(self)

	local now = GameTime()
	if now >= self.next_crime_events_check then
		self:CheckCrimeEvents()
		self.next_crime_events_check = now + (125 + self:Random(125))*const.HourDuration
	end

	for i = #self.panic_markers, 1, -1 do
		if now >= self.panic_markers[i].expiration_time then
			table.remove(self.panic_markers, i)
		end
	end
	
	self:UpdateSupplyInterruptionStatuses(now)
end

function Dome:AddCommandCenter(center)
	TaskRequester.AddCommandCenter(self, center)
	self.labels.Building = self.labels.Building or {} 
	for i = 1, #self.labels.Building do
		local bld = self.labels.Building[i]
		if bld.auto_connect then
			bld:AddCommandCenter(center)
		end
	end
end

function Dome:RemoveCommandCenter(center)
	TaskRequester.RemoveCommandCenter(self, center)
	for i = 1, #self.labels.Building do
		self.labels.Building[i]:RemoveCommandCenter(center)
	end
end

function Dome:GenerateWalkablePoints()
	local walkable_points = { }
	local street_hexes = self:GetInverseBuildShape()
	assert(#street_hexes > 0, "Dome with no 'steet' hexes")	
	local radius = const.HexSize / 2
	local axis, angle = self:GetAxis(), self:GetAngle()
	local dir = HexAngleToDirection(angle)
	local cq, cr = WorldToHex(self)
	local map = self:GetMap()
	for i,street_hex in ipairs(street_hexes) do
		local sq, sr = street_hex:xy()
		local q, r = HexRotate(sq, sr, dir)
		local center = point(HexToWorld(cq + q, cr + r))
		if map:IsPassable(center) then
			walkable_points[#walkable_points + 1] = center
		end
		for j=1,6 do
			local x, y = RotateRadius(radius, j * 60 * 60, center, true)
			if map:IsPassable(x, y) then
				walkable_points[#walkable_points + 1] = point(x, y)
			end
		end
	end
	self.walkable_points = walkable_points
	assert(#walkable_points > 0, "Dome with no walkable points")
end

function Dome:ApplyToGrids()
	Building.ApplyToGrids(self)
	--abuse the pipe grid and mark the dome interior on it.
	local interior = self:GetInteriorShape()
	if not self.my_interior then
		self.my_interior = PlaceObjectIn("DomeInterior", self, {dome = self})
		self.my_interior:SetPos(self:GetPos())
		self.my_interior:SetAngle(self:GetAngle()) --hex grid setters deduce rot and q, r from these so set them.
	end

	local object_hex_grid = GetObjectHexGrid(self)
	HexGridShapeAddObject(object_hex_grid, self.my_interior, interior)
end

function Dome:RemoveFromGrids()
	Building.RemoveFromGrids(self)
	local interior = self:GetInteriorShape()

	local object_hex_grid = GetObjectHexGrid(self)
	HexGridShapeRemoveObject(object_hex_grid, self.my_interior, interior)
	DoneObject(self.my_interior)
	self.my_interior = false
end

local function IsOverpopulated(dome)
	return #dome.labels.Homeless >= g_Consts.OverpopulatedDome
end

function Dome:AddToLabel(label, obj)
	if not LabelContainer.AddToLabel(self, label, obj) then
		return
	end
	if label == "Homeless" then
		self.overpopulated = IsOverpopulated(self)
	end
	if label == "Colonist" then
		if self:GetColonistCount() <= 0 then
			for _, bld in ipairs(self.labels.Workplace) do
				bld:UpdateAttachedSigns()
			end
		end
	end
	self:ApplyCompoundEffects(label)
	return true
end

function Dome:RemoveFromLabel(label, obj)
	if not LabelContainer.RemoveFromLabel(self, label, obj) then
		return
	end
	if label == "Homeless" then
		self.overpopulated = IsOverpopulated(self)
	end
	if label == "Colonist" then
		if self:GetColonistCount() <= 0 then
			for _, bld in ipairs(self.labels.Workplace) do
				bld:UpdateAttachedSigns()
			end
		end
	end
	self:ApplyCompoundEffects(label)
	return true
end

function Dome:ApplyCompoundEffects(label, tech_id)
	local effects = self.city.colony.compound_effects[label] or empty_table
	
	if not tech_id then
		for id, _ in sorted_pairs(effects) do
			self:ApplyCompoundEffects(label, id)
		end
		return
	end

	local count = #self.labels[label]
	local effect = effects[tech_id]
	local mod
	if count >= effect.threshold then
		mod = LabelModifier:new{
			container = self,
			label = label,
			id = tech_id,
			prop = effect.prop,
			amount = effect.amount,
			percent = effect.percent,
		}
	end
	self:SetLabelModifier(label, tech_id, mod)	
end

local function CreateLightVolumeMesh(obj, mesh)
	local lo = PlaceObject("ComponentLight", nil, obj)
	lo:SetLightType(const.eLightTypeClusterVolume)
	lo:SetVolumeId(obj.handle)
	if not mesh then
		local meshLods = GetStateMeshLodsData(obj:GetEntity(), 0)
		mesh = meshLods:get("lods", 1, "meshes", 1, "mesh")
	end
	lo:SetVolumeMesh(mesh)
	lo:ClearEnumFlags(const.efVisible)
	return lo
end

function Dome:InitAttaches()
	if self.cupola_attach then
		return
	end
	self.cupola_attach = {}
	if IsValid(self.cupola_interior_marker) then
		self.cupola_interior_marker:Destroy()
		self.cupola_interior_marker = false
	end

	if self.configurable_attaches[1] then
		local glass = self:GetAttach(self.configurable_attaches[1][1])
		self.cupola_attach[1] = glass
		if glass then
			glass:SetEnumFlags(const.efSelectable)
			glass:SetSIModulation(100)
			glass.SetSIModulation = empty_func

			self.cupola_interior_marker = CreateLightVolumeMesh(glass)
			self:Attach(self.cupola_interior_marker, glass:GetAttachSpot())
		end
	end

	if self.configurable_attaches[4] then
		local top = self:GetAttach(self.configurable_attaches[4][1])
		self.cupola_attach[2] = top
	end

	self.dome_entrances = self:GetEntrances() or nil
	if SelectedObj == self then
		self:Open()
	end
end

function Dome:GetCollisionGlassObj()
	return table.unpack(self.cupola_attach or empty_table)
end

function Dome:OnDestroyed()
	ElectricityConsumer.OnDestroyed(self)
	LifeSupportConsumer.OnDestroyed(self)
	
	Msg("DomeDestroyed", self)
	
	--replace non blocking interior with a blocking one
	local interior = self:GetInteriorShape()
	local object_hex_grid = GetObjectHexGrid(self)
	HexGridShapeRemoveObject(object_hex_grid, self.my_interior, interior)
	DoneObject(self.my_interior)
	self.my_interior = PlaceObjectIn("BlockingDomeInterior", self, { dome = self })
	self.my_interior:SetPos(self:GetPos())
	self.my_interior:SetAngle(self:GetAngle()) --hex grid setters deduce rot and q, r from these so set them.
	HexGridShapeAddObject(object_hex_grid, self.my_interior, interior)

	local glass = self:GetCollisionGlassObj()
	if IsValid(glass) then
		for i=self:GetFracturesCount(),max_visible_fractures do
			self:PlaceFracture()
		end
		self:VisualizeOxygenLeak(false)
		self:VisualizeFractures()
	end
	
	self:DestroyAttaches{"BakedDomeDecal", "DomeTerrain"}
end

function Dome:GetEntrances()
	return self.configurable_attaches[2] and self:GetAttaches(self.configurable_attaches[2][1])
end

function Dome:WaitInitLandingSpots()
	--define the landing spots
	local slots
	local entrances = self:GetEntrances() or empty_table
	if #entrances == 0 then
		slots = ShuttleLanding.InitLandingSpots(self)
		if #slots == 0 then
			local shape = self:GetPeripheralShape()
			HexShapeForEach(shape, self, function(q, r, slots)
				slots[#slots + 1] = {
					reserved_by = false,
					pos = point(HexToWorld(q, r)),
				}
			end, slots)
		end
	else
		local object_hex_grid = GetObjectHexGrid(self)
		for _, obj in ipairs(entrances) do
			local chains = obj.waypoint_chains or empty_table
			local landing_pos1, landing_pos2
			for _, chain in ipairs(chains.entrance) do
				if chain.name == "Doorentrance1" then
					landing_pos1 = chain[5]
				elseif chain.name == "Doorexit2" then
					landing_pos2 = chain[5]
				end
			end
			if landing_pos1 and landing_pos2 then
				local dir = NormalVector(landing_pos1:SetInvalidZ(), landing_pos2:SetInvalidZ())
				local cen = AveragePoint2D(landing_pos1, landing_pos2)
				local far = self:GetDist2D(cen + dir) > self:GetDist2D(cen)
				local pos = cen
				for i=1,3 do
					local test = far and (cen + dir) or (cen - dir)
					local q, r = WorldToHex(test)
					if object_hex_grid:GetObject(q, r, "Dome") == self then
						pos = test
						break
					end
					dir = dir / 2
				end
				slots = slots or {}
				slots[#slots + 1] = {
					reserved_by = false,
					pos = pos,
				}
			end
		end
	end
	if not slots or #slots == 0 then
		StoreErrorSource(self, "No landing spots found!")
	end
	self.landing_slots = slots
	self.free_landing_slots = #slots
	self.has_free_landing_slots = #slots > 0
end

function Dome:InitLandingSpots()
	-- waypoint chains are initialized later
	CreateGameTimeThread(self.WaitInitLandingSpots, self)
end

function Dome:IsOpen()
	if not IsValid(self) then return false end
	local glass = self:GetCollisionGlassObj()
	return IsValid(glass) and glass:GetEnumFlags(const.efVisible) == 0
end

MapVar("l_DomeLastOpened", false)
--
GameVar("g_ExecLaterObjs", {})
GameVar("g_ExecLaterThreads", {})
GameVar("g_ExecLaterArgs", {})

local function ExecLaterThread(func, flags, delay, ...)
	if delay and delay > 0 then
		Sleep(delay)
	end
	
	local objs = g_ExecLaterObjs[func]
	local args = g_ExecLaterArgs[func]
	g_ExecLaterObjs[func] = nil
	g_ExecLaterThreads[func] = nil
	g_ExecLaterArgs[func] = nil
	--local time = GetPreciseTicks()
	local _, dome = table.find_if(objs, function(obj) return IsKindOf(obj, "Dome") end)
	local map_suspend = dome and IsValid(dome) and dome:GetMap()
	if map_suspend then
		map_suspend:SuspendPartialPassEdits("ExecLaterPushObject")
		map_suspend:SuspendPassEdits("ExecLaterPushObject")
	end
	for i, o in ipairs(objs) do
		if IsValid(o) then
			if args and args[i] then
				func(o, unpack_params(args[i]))
			else
				func(o, ...)
			end
		end
	end
	if map_suspend then
		map_suspend:ResumePartialPassEdits("ExecLaterPushObject")
		map_suspend:ResumePassEdits("ExecLaterPushObject")
	end
	--print(GetPreciseTicks() - time)
end

local function ExecLaterThreadNoValidityCheck(func, flags, delay, ...)
	if delay and delay > 0 then
		Sleep(delay)
	end
	
	local objs = g_ExecLaterObjs[func]
	local args = g_ExecLaterArgs[func]
	g_ExecLaterObjs[func] = nil
	g_ExecLaterThreads[func] = nil
	g_ExecLaterArgs[func] = nil
	for i = 1, #objs do
		local o = objs[i]
		if args and args[i] then
			func(o, unpack_params(args[i]))
		else
			func(o, ...)
		end
	end
end

elf_gt = 1 << 0 --game time
elf_dup = 1 << 1 --allow duplicates
elf_nov = 1 << 2 --no validity check
elf_vpo = 1 << 3 --vararg per obj

function ExecLaterPushObject(obj, func, flags, delay, ...)
	local t = g_ExecLaterObjs[func] or {}
	g_ExecLaterObjs[func] = t
	flags = flags or 0
	
	local idx = #t;
	((flags & elf_dup) == elf_dup and table.insert or table.insert_unique)(t, obj)
	
	if idx ~= #t and (flags & elf_vpo) == elf_vpo then
		t = g_ExecLaterArgs[func] or {}
		g_ExecLaterArgs[func] = t
		t[idx + 1] = pack_params(...)
	end
	
	if not IsValidThread(g_ExecLaterThreads[func]) then
		local tf = (flags & elf_nov) == 0 and ExecLaterThread or ExecLaterThreadNoValidityCheck
		local thread_create_func = ((flags & elf_gt) == elf_gt) and CurrentMap.CreateGameTimeThread or CurrentMap.CreateRealTimeThread
		g_ExecLaterThreads[func] = thread_create_func(CurrentMap, tf, func, flags, delay, ...)
	end
end

function testExecLaterVPO()
	ExecLaterPushObject({}, print, elf_gt + elf_vpo + elf_nov, 0, "test1")
	ExecLaterPushObject({}, print, elf_gt + elf_vpo + elf_nov, 0, "test2")
	ExecLaterPushObject({}, print, elf_gt + elf_vpo + elf_nov, 0, "test3")
end

function testExecLaterNoVPO()
	ExecLaterPushObject({}, print, elf_gt + elf_nov, 0, "test1")
	ExecLaterPushObject({}, print, elf_gt + elf_nov, 0, "test2")
	ExecLaterPushObject({}, print, elf_gt + elf_nov, 0, "test3")
end
--
function Dome:Open()
	ResolveMap(self).l_DomeLastOpened = self
	self.future_is_open = "open"
	ExecLaterPushObject(self, Dome.UpdateOpenCloseState)
end

function Dome:UpdateOpenCloseState()
	if self.future_is_open == "open" then
		if not self:IsOpen() and not GetOpenAirBuildings(self:GetMap()) then
			local glass, top = self:GetCollisionGlassObj()
			if IsValid(glass) then
				--glass:SetVisible(false)
				glass:SetOpacity(0)
			end
			if IsValid(top) then
				top:SetVisible(false)
			end
			if self.fractures then
				for _, fracture in ipairs(self.fractures) do
					fracture:ClearEnumFlags(const.efVisible)
				end
			end
		end
	elseif self.future_is_open == "close" then
		local glass, top = self:GetCollisionGlassObj()
		if IsValid(glass) then
			--glass:SetVisible(true)
			glass:SetOpacity(100)
		end
		if IsValid(top) then
			top:SetVisible(true)
		end
		if self.fractures then
			for _, fracture in ipairs(self.fractures) do
				fracture:SetEnumFlags(const.efVisible)
			end
		end
	end
	
	self.future_is_open = false
end

function Dome:Close()
	local map = ResolveMap(self)
	if map and map.l_DomeLastOpened == self then
		map.l_DomeLastOpened = false
	end
	self.future_is_open = "close"
	ExecLaterPushObject(self, Dome.UpdateOpenCloseState)
end

function Dome:CanDemolish()
	return self.ui_interaction_state and #self.labels.Building<=0 and #self.labels.Colonist<=0 and not next(self.connected_domes) and Building.CanDemolish(self)
end

function Dome:CreateLifeSupportElements()
	self.water = NewSupplyGridConsumer(self)
	self.air = NewSupplyGridConsumer(self)
end

function Dome:DroneCanApproach(drone, resource)
	return drone:CanReachBuildingSpot(self, drone.work_spot_task)
end

function Dome:DroneApproach(drone, resource)
	return drone:GotoBuildingSpot(self, drone.work_spot_task)
end

-- return inner exit points
function Dome:GetEntrancePoints()
	local points = {}
	for _, entrance in ipairs(self.dome_entrances) do
		points[#points + 1] = entrance:GetEntrancePoints("entrance", "Doorexit1")
	end
	if #points == 0 then
		HexShapeForEach(self:GetShapePoints(), self, HexToWorldList, points)
	end
	for k, pts in pairs(self.passage_exits) do
		table.iappend(points, pts)
	end
	if #points > 0 then
		return points
	end
end

function Dome:GetEntrance(target, entrance_type, spot_name)
	target = target or self
	local dome_entrances = self.dome_entrances
	if #dome_entrances == 0 then
		-- open air state
		local shape = self:GetShapePoints()
		local dist, x, y = HexShapeLinearDist(shape, self, target)
		local pos = dist and point(x, y) or self:GetPos()
		return empty_table, pos
	end
	local dome_entrance = FindNearestObject(dome_entrances, target)
	if not dome_entrance then
		assert(false, "Dome has no entrances")
		return
	end
	if not spot_name and ResolveDome(target) ~= self then
		-- units outside should consider the outside spots of the entrances
		spot_name = "Doorentrance1"
	end
	return dome_entrance:GetEntrance(target, entrance_type, spot_name)
end

function Dome:OnEnterUnit(unit)
end

function Dome:OnExitStart(unit)
end

function Dome:OnExitUnit(unit)
end

function Dome:OnEnterHolder(unit)
	assert(false)
end

--domes ls consumption logic ignores electricity supply, hence this override.
function Dome:UpdateConsumption()
	--basically user can work
	local demand_stopped_by_user = not self:IsWorkPermitted()
	
	if demand_stopped_by_user then
		--turn everything off, shielded for vry early calls.
		if self.electricity then 
			self.electricity:SetConsumption(0)
		end
		if self.water then	self.water:SetConsumption(0)	end
		if self.air then self.air:SetConsumption(0) end
	else
		--turn everything on!
		if self.electricity then 
			self.electricity:SetConsumption(self.electricity_consumption) 
		end
		if self.water then	self.water:SetConsumption(self.water_consumption) end
		if self.air then self.air:SetConsumption(self.air_consumption) end
	end
end

function Dome:IsSupplyGridDemandStoppedByGame()
	return false --since dome demand is only stopped by user, game cannot stop it.
end

function Dome:HasAir()
	return not self.air or self.air.current_consumption >= self.air_consumption
end

function Dome:HasWater()
	return not self.water or self.water.current_consumption >= self.water_consumption
end

function Dome:SetUIWorking(work)
	Building.SetUIWorking(self, work)
	self:UpdateNoSuppliedDomesNotification()
	for _, bld in ipairs(self.labels.Building) do
		bld:UpdateConsumption()
		bld:UpdateWorking()
	end
end

function Dome:SetUIInteractionState(bState)
	if self.accept_colonists then
		self:TogglePolicy("accept_colonists")
	end	
	Building.SetUIInteractionState(self, bState)
	
	for _,building in ipairs(self.labels.Building) do
		building:SetUIInteractionState(bState)
	end
end

function OnMsg.ConstructionComplete(bld, dome)
	if dome then
		bld:SetUIInteractionState(dome:GetUIInteractionState())
	end
end

function Dome:SetIsNightLightPossible(val, all_lights)
	Building.SetIsNightLightPossible(self, val, all_lights)
	for _, v in ipairs(self.labels.Decorations) do
		v:SetIsNightLightPossible(val, all_lights)
	end
end

function Dome:VisualizeOxygenLeak(visualized)
	if visualized == nil then
		visualized = self.visualizing_oxygen_leak
	else
		self.visualizing_oxygen_leak = visualized
	end
	local count = 0
	local fractures = self.fractures or ""
	for i=#fractures,1,-1 do
		fractures[i]:Visualize(visualized)
		if visualized then
			count = count + 1
			if count == max_visible_leaks then
				visualized = false
			end
		end
	end
end

function Dome:VisualizeFractures()
	local glass = self:GetCollisionGlassObj()
	if not IsValid(glass) then
		return
	end
	local fractures = self.fractures or ""
	local decalsData = {}
	for i=#fractures,1,-1 do
		if #decalsData == max_visible_fractures then
			break
		end
		local fracture = fractures[i]
		decalsData[#decalsData + 1] = { 
			position = vec3f(fracture:GetPos()), 
			normal = vec3f(fracture.normal):normalize(), 
			radius = fracture.size * 1.0 / guim,
			rot_angle = fracture.rot_angle * 2 * const.pi / 360,
		}
	end
	SetDomeCrackDecalsData(glass, decalsData)
end

function Dome:PropagateSetSupplyToPassages()
	local object_hex_grid = GetObjectHexGrid(self)
	for d, pt_t in pairs(self.passage_entrances) do
		for i = 1, #pt_t do
			local q, r = WorldToHex(pt_t[i])
			local pge = HexGetPassageGridElement(object_hex_grid, q, r)
			local passage = pge.passage_obj
			passage:UpdateElectricityAvailability()
		end
	end
end

function testDomePassageEntrancesData()
	CurrentMap:MapForEach("map", "Dome", function(dome)
		local object_hex_grid = GetObjectHexGrid(dome)
		for d, pt_t in pairs(dome.passage_entrances) do
			for i = 1, #pt_t do
				local q, r = WorldToHex(pt_t[i])
				local pge = HexGetPassageGridElement(object_hex_grid, q, r)
				assert(pge)
			end
		end
	end)
end

function Dome:SetSupply(resource, amount)
	ElectricityConsumer.SetSupply(self, resource, amount)
	LifeSupportConsumer.SetSupply(self, resource, amount)

	self:Notify("UpdateNoSuppliedDomesNotification")
	self:Notify("CheckConditionsAll")
	self:Notify("UpdateSupplyInterruptionStatuses")

	if resource == "electricity" then 
		self:Notify("PropagateSetSupplyToPassages")
		return --tube attaches don't care bout electricity.
	end
		
	if resource == "air" then
		self:VisualizeOxygenLeak(amount > 0)
	end
end

local time_to_consider_supply_interrupted = const.DayDuration
function Dome:UpdateSupplyInterruptionStatuses(now)
	now = now or GameTime()
	self.air_interrupted = not self:HasAir() and (self.air_interrupted or now)
	self.water_interrupted = not self:HasWater() and (self.water_interrupted or now)
	self.power_interrupted = not self:HasPower() and (self.power_interrupted or now)
	
	assert(not self.air_interrupted or not GetAtmosphereBreathable(self:GetMap()))
	
	local t = now - time_to_consider_supply_interrupted
	local supply_interrupted = (self.air_interrupted or t) < t
			or (self.water_interrupted or t) < t
			or (self.power_interrupted or t) < t
	if self.supply_interrupted ~= supply_interrupted then
		self.supply_interrupted = supply_interrupted
		if supply_interrupted then
			self:OnSupplyInterrupted()
		end
	end
end

function Dome:OnSupplyInterrupted()
	for _, wp in ipairs(self.labels.Workplace) do
		if wp.parent_dome == self then
			for _, list in ipairs(wp.workers) do
				for i = #list, 1, -1 do
					local worker = list[i]
					if worker.dome ~= self and (not worker.user_forced_workplace or worker.user_forced_workplace[1] ~= wp) then
						worker:SetWorkplace(false)
					end
				end
			end
		end
	end
end

function Dome:OnSetWorking(working)
	if IsValid(self.cupola_interior_marker) then
		if working then
			self.cupola_interior_marker:SetEnumFlags(const.efVisible)
		else
			self.cupola_interior_marker:ClearEnumFlags(const.efVisible)
		end
	end
	ElectricityConsumer.OnSetWorking(self, working)
	LifeSupportConsumer.OnSetWorking(self, working)
	self:Notify("CheckConditionsAll")
	self:SetDustVisualsPerc(self:GetDustPerc())
	self:SetHeat(self.working and 255 or 0)
	if working then
		Msg("DomeOperational", self)
	end
end

GameVar("g_MediaCenterWorkingCheckVersion", 0)
function RecalcWorkingMediaCentersCheck()
	for _, city in ipairs(Cities) do
		local networks = city.dome_networks or CreateDomeNetworks(city)
		local working_media_centers = {}
		local connected_domes = {}
		for dome, index in pairs(networks) do
			local tbl = connected_domes[index] or {}
			tbl[#tbl + 1] = dome
			connected_domes[index] = tbl
			if not working_media_centers[index] and table.ifilter(dome.labels.MediaCenter, function(_, obj) return obj.working end) then
				working_media_centers[index] = true
			end	
		end
		for  index,domes in pairs(connected_domes) do
			local working = working_media_centers[index]
			for _,d in ipairs (domes)	do
				d.media_center_working = working
				d.media_center_working_check_version = g_MediaCenterWorkingCheckVersion
			end
		end
	end
end

function Dome:HasWorkingMediaCenter()
	if self.media_center_working_check_version ~= g_MediaCenterWorkingCheckVersion then
	-- recalc working check
		RecalcWorkingMediaCentersCheck()
	end
	
	return self.media_center_working
end

function OnMsg.DomesConnected(d1, d2)
	g_MediaCenterWorkingCheckVersion = g_MediaCenterWorkingCheckVersion + 1
end

function Dome:OnDomeDisconnected(other_dome)
	g_MediaCenterWorkingCheckVersion = g_MediaCenterWorkingCheckVersion + 1
	for _, wp in ipairs(self.labels.Workplace) do
		for _, list in ipairs(wp.workers) do
			for i = #list, 1, -1 do
				local worker = list[i]
				if worker.dome == other_dome then
					worker:SetWorkplace(false)
				end
			end
		end
	end
end

function Dome:GetInnerBuildingConsumption()
	local buildings = self.labels.SupplyGridBuildings
	local power, water, air = 0,0,0
	for _,bld in ipairs(buildings) do
		if IsKindOf(bld, "ElectricityConsumer") and bld:IsWorkPermitted() and not bld:IsSupplyGridDemandStoppedByGame() then
			power = power + bld.electricity_consumption
		end
		if IsKindOf(bld, "LifeSupportConsumer") and bld:IsWorkPermitted() and not bld:IsSupplyGridDemandStoppedByGame() then
			air = air + bld.air_consumption
			water = water + bld.water_consumption
		end
	end
	return power, water, air
end

function Dome:UpdateUISectionConsumption(win)
	win.idPower:SetText("")
	win.idAir:SetText("")
	win.idWater:SetText("")
	win.idResource:SetText("")
	local res = self:GetUIConsumptionTexts()
	if res.power then win.idPower:SetText(res.power) end
	if res.air then win.idAir:SetText(res.air) end
	if res.water then win.idWater:SetText(res.water) end
	if res.resource then win.idResource:SetText(res.resource) end
end

function Dome:GetUIConsumptionTexts(short)
	local statuses = short and ConsumptionStatusesShort or ConsumptionStatuses
	local res = {}
	local intentionally_not_consuming = self:IsSupplyGridDemandStoppedByGame()
	local permited = self:IsWorkPermitted()
	local power, water, air = self:GetInnerBuildingConsumption()
	local not_permited = (not permited or intentionally_not_consuming)
	local not_enough = self:ShouldShowNoElectricitySign() and not (intentionally_not_consuming or self.suspended)
	local dome_electricity, dome_water, dome_air = self.electricity_consumption, self.water_consumption, self.air_consumption
	power = power + dome_electricity
	water = water + dome_water
	air = air + dome_air
	if power ~= dome_electricity then
		if short then
			res.power = not_enough and T{9703, "<red><resource(dome)><icon_Power></red>",dome =  dome_electricity}
				or not_permited and T{9704, "<resource(dome)><icon_Power>",dome =  dome_electricity}
				or T{9705, "<green><resource(dome)><icon_Power></green>",dome = dome_electricity}

		else
			res.power = not_enough and T{7939, "Insufficient Power<right><red><resource(total)>(<resource(dome)>)<icon_Power></red>",total = power, dome =  dome_electricity}
				or not_permited and T{7940, "Required Power<right><resource(total)>(<resource(dome)>)<icon_Power>",total = power, dome =  dome_electricity}
				or T{7941, "Power<right><green><resource(total)>(<resource(dome)>)<icon_Power></green>",total = power, dome = dome_electricity}
		end
	else
		res.power = not_enough and statuses["PowerNotEnough"]
			or not_permited and statuses["PowerRequired"]
			or statuses["Power"]
	end
	local no_air = not (self:HasAir() or intentionally_not_consuming) and permited
	if not self:IsKindOf("OpenCityBase") then
		if air ~= dome_air then
			if short then
				res.air = no_air and T{9706, "<red><resource(dome)><icon_Air></red>", dome = dome_air}
					or not_permited and T{9707, "<resource(dome)><icon_Air>", dome = dome_air}
					or  T{9708, "<green><resource(dome)><icon_Air></green>",total = air, dome = dome_air}
			else
				res.air = no_air and T{7942, "Insufficient Oxygen<right><red><resource(total)>(<resource(dome)>)<icon_Air></red>",total = air, dome = dome_air}
					or not_permited and T{7943, "Required Oxygen<right><resource(total)>(<resource(dome)>)<icon_Air>",total = air, dome = dome_air}
					or  T{7944, "Oxygen<right><green><resource(total)>(<resource(dome)>)<icon_Air></green>",total = air, dome = dome_air}
			end
		else
			res.air = no_air and statuses["OxygenNotEnough"]
				or not_permited and statuses["OxygenRequired"]
				or statuses["Oxygen"]
		end
	end
	local no_water = not (self:HasWater() or intentionally_not_consuming) and permited 
	if water ~= dome_water then
		if short then
			res.water = no_water and T{9709, "<resource(dome)><icon_Water></red>", dome = dome_water}
				or not_permited and T{9710, "<resource(dome)><icon_Water>", dome = dome_water}
				or  T{9711, "<green><resource(dome)><icon_Water></green>", dome = dome_water}
		else
			res.water = no_water and T{7945, "Insufficient Water<right><red><resource(total)>(<resource(dome)>)<icon_Water></red>",total = water, dome = dome_water}
				or not_permited and T{7946, "Required Water<right><resource(total)>(<resource(dome)>)<icon_Water>",total = water, dome = dome_water}
				or  T{7947, "Water<right><green><resource(total)>(<resource(dome)>)<icon_Water></green>",total = water, dome = dome_water}
		end
	else
		res.water = no_water and statuses["WaterNotEnough"]
			or not_permited  and statuses["WaterRequired"]
			or statuses["Water"]
	end
	local count = (#self.labels.Colonist + #self.labels.Glutton) * g_Consts.eat_food_per_visit
	res.resource = not short and T{7526, "Food<right><food(count)>", count = count} or nil
	return res
end

function Dome:GetMinComfortBirth()
	local minComfortBirth = Community.GetMinComfortBirth(self)
	local time = GameTime()
	local medicals = self.labels.MedicalBuilding or empty_table
	
	if #medicals>0 and self.working_medical_building and (time - self.working_medical_building) <= const.DayDuration then
		return minComfortBirth - g_Consts.MedicalBuildingMinComfortBirthDecrease
	else
		self.working_medical_building = false
	end	
	
	for _, medical in ipairs(medicals) do
		if medical.working then
			self.working_medical_building = time
			return minComfortBirth - g_Consts.MedicalBuildingMinComfortBirthDecrease
		end
	end
	
	return minComfortBirth
end

function Dome:CalcRenegades()
	local labels = self.labels
	if not next(labels.Colonist) then return end
	if ActiveLaws.Policy_Renegades_Crackdown then
		if next(labels.SecurityBuildings) then return end
		for dome in pairs(self:GetConnectedDomes()) do
			if next(dome.labels.SecurityBuildings) then return end
		end
	end
	
	local sum_morale = 0
	local count = 0
	local count_renegades = 0
	local min_morale = max_int
	local min_morale_colonist = false
	
	for i, colonist in ipairs(labels.Colonist) do
		local traits = colonist.traits
		if traits.Renegade then
			count_renegades = count_renegades + 1			
		elseif not traits.Child then -- and not traits.Renegade
			count = count + 1
			local morale = Clamp(colonist.stat_morale, 0, max_stat)
			sum_morale = sum_morale + morale
			if morale < min_morale then
				min_morale = morale
				min_morale_colonist = colonist
			end
		end
	end
	
	if count<=0 then return end
	local is_rebel_rule = IsGameRuleActive("RebelYell")
	local constRenegadeCreation =  is_rebel_rule and  g_Consts.GameRuleRebelYellRenegadeCreation or g_Consts.RenegadeCreation
	local average = sum_morale/count
	local bymorale_progress = (65*stat_scale - average)
	if is_rebel_rule and count_renegades <(count - 15)/5 then
		self.renegade_progress = 	Max(0,self.renegade_progress + Max(g_Consts.GameRuleRebelYellProgress, bymorale_progress))
	else
		self.renegade_progress = Max(0, self.renegade_progress + bymorale_progress)
	end
	
	if self.renegade_progress >= constRenegadeCreation then
		if HintsEnabled then
			HintTrigger("HintRenegade")
		end
		min_morale_colonist:AddTrait("Renegade")
		self.renegade_progress = Min(self.renegade_progress - constRenegadeCreation, constRenegadeCreation )
	end
end

function Dome:CheckCrimeEvents()
	local count = self:GetAdjustedRenegades()
	if count <= 2 then
		return
	end
	if self:CanPreventCrimeEvents() then
		AddOnScreenNotification("PreventCrime", false, {dome_name = self:GetDisplayName()}, self, self:GetMap())
		return 
	end
	local crime_count = IsGameRuleActive("RebelYell") and 10 or 15
	if count < crime_count or not self:CrimeEvents_SabotageBuilding() then	
		self:CrimeEvents_StoleResource()
	end
end

function Dome:CanPreventCrimeEvents()
	local officers = #self.labels.security	
	local renegades = #self.labels.Renegade
	if renegades>=officers then return false end
	local stations = self.labels.SecurityStation or empty_table
	for _, station in ipairs(stations) do
		if station.working then
			local chance = 50
			if officers<=renegades*3 then 
				chance = MulDivRound(officers, 100, 6*renegades)
			end	
			return Random(0,100)<=chance
		end
	end
	return false
end

function Dome:GetOutsideWorkplacesDist()
	local range = self.WorkRange
	if range == 0 then
		range = HexShapeRadius(self:GetShapePoints())
		self.WorkRange = range
	end
	return range + g_Consts.DefaultOutsideWorkplacesRadius
end

function Dome:IsBuildingInWorkRange(bld, range)
	local object_hex_grid = GetObjectHexGrid(self)
	if GetDomeAtHex(object_hex_grid, WorldToHex(bld)) == self then
		return true
	end
	return Workforce.IsBuildingInWorkRange(self, bld, range)
end

function IsBuildingInDomeRange(bld, dome, range)
	return dome:IsBuildingInWorkRange(bld, range)
end

local function RenegadesBadEvenParamFunc(displayed_in_notif)
	local list_items = displayed_in_notif
	return {count = #displayed_in_notif, rollover_title = T(495813777218, "Renegade event"), items = displayed_in_notif or empty_table}
end
GameVar("g_RenegadesBadEventNotif", {})
function Dome:CrimeEvents_StoleResource()
	local res_filter = function(o, dome)
		if IsKindOfClasses(o, "SharedStorageBaseVisualOnly", "CargoShuttle") then
			return false 
		end
		if "BlackCube" == o.resource or "WasteRock" == o.resource then 
			return false 
		end
		
		if IsKindOf(o, "ResourcePile") then
			return o:GetTargetAmount() >= const.ResourceScale
		else --resource stockpile/storage dep/sharedstorage
			return o:GetStoredAmount() >= const.ResourceScale
		end
	end	

	local map = self:GetMap()
	local resources_stockpile = map:MapGet(self, self:GetOutsideWorkplacesDist() * const.HexHeight, "ResourceStockpileBase", res_filter, self)

	local count = #resources_stockpile
	if count<=0 then return false end
	local rand_stockpile = 1 + self:Random(count)
	local stockpile = resources_stockpile[rand_stockpile]
	if IsKindOf(stockpile, "ResourcePile") then
		local stored_amount = stockpile:GetTargetAmount()
		local rand_res_amount = (1 + self:Random(Min(stored_amount/const.ResourceScale, 5)))*const.ResourceScale
		stockpile:AddResource(-rand_res_amount, stockpile.resource)
			
			local data = {dome_name = self:GetDisplayName(), resource = FormatResource(self, rand_res_amount,stockpile.resource),
						 		reason =  T(808684135452, "<resource> stolen from <dome_name>"), obj = IsValid(stockpile) and stockpile}
			RequestStaticDataNotif(g_RenegadesBadEventNotif, "RenegadesBadEvent", "RenegadesStoleResources", RenegadesBadEvenParamFunc,data, map, true)
		
		--AddOnScreenNotification("RenegadesStoleResources",false,
		--	{dome_name = self:GetDisplayName(), resource = FormatResource(self, rand_res_amount,stockpile.resource)},
		--	 {IsValid(stockpile) and stockpile}, map)
		return true
	elseif IsKindOf(stockpile, "ResourceStockpile") then	
		local storable_resource = stockpile.resource
		local stored_amount = stockpile:GetStoredAmount()
		local rand_res_amount = (1 + self:Random(Min(stored_amount/const.ResourceScale, 5)))*const.ResourceScale
		stockpile:AddResource(-rand_res_amount, storable_resource)
		local data = {dome_name = self:GetDisplayName(), resource = FormatResource(self, rand_res_amount,storable_resource),
					 		reason =  T(808684135452, "<resource> stolen from <dome_name>"), obj = IsValid(stockpile) and stockpile}
		RequestStaticDataNotif(g_RenegadesBadEventNotif, "RenegadesBadEvent", "RenegadesStoleResources", RenegadesBadEvenParamFunc,data, map, true)
	--	AddOnScreenNotification("RenegadesStoleResources",false,
	--		{dome_name = self:GetDisplayName(), resource = FormatResource(self, rand_res_amount,storable_resource)},
	--		 {IsValid(stockpile) and stockpile}, map)
		return true	
	else --storage dep/sharedstorage
		local storable_resources = stockpile.storable_resources
		local resource_count = #storable_resources
		local stored_amount = {}
		local is_mech_depot = IsKindOf(stockpile, "MechanizedDepot")
		for i = 1, resource_count do
			local resource = storable_resources[i]
			local amount = is_mech_depot and stockpile:GetIOStockpileStoredAmount() or stockpile:GetStoredAmount(resource)
			if amount >= const.ResourceScale then
				stored_amount[#stored_amount + 1] = {resource, amount}
			end
		end
		local rand_type = 1 + self:Random(#stored_amount)
		local resource_type = stored_amount[rand_type]
		local rand_res_amount = (1 + self:Random(Min(resource_type[2]/const.ResourceScale, 5)))*const.ResourceScale
		stockpile:AddResource(-rand_res_amount, resource_type[1])
		local data = {dome_name = self:GetDisplayName(), resource = FormatResource(self, rand_res_amount,resource_type[1]),
					 		reason =  T(808684135452, "<resource> stolen from <dome_name>"), obj = IsValid(stockpile) and stockpile}
		RequestStaticDataNotif(g_RenegadesBadEventNotif, "RenegadesBadEvent", "RenegadesStoleResources", RenegadesBadEvenParamFunc,data, map, true)
	--	AddOnScreenNotification("RenegadesStoleResources",false,
	--		{dome_name = self:GetDisplayName(), resource = FormatResource(self, rand_res_amount,resource_type[1])},
	--		 {IsValid(stockpile) and stockpile}, map)
		return true
	end
end

function Dome:CrimeEvents_SabotageBuilding()
	local count = 0
	local buildings = table.ifilter(self.labels.Building or empty_table, function(i,b)
		return IsValid(b) and b:CanDemolish() and b:UseDemolishedState()
	end)
	if #buildings==0 then return end
	for i=1, g_Consts.CrimeEventDestroyedBuildingsCount do
		local building, idx = self.city:TableRand(buildings)
		if not building then
			return
		end
		table.remove(buildings, idx)
		local params = {return_resources = false, insurance = true, reason = "sabotage"}
		if DestroyBuildingImmediate(building, params) then
			local data = {dome_name = self:GetDisplayName(), building = building:GetDisplayName(),
								reason =  T(649336309774, "<building> destroyed in <dome_name>"), obj = building:GetPos()}
			RequestStaticDataNotif(g_RenegadesBadEventNotif, "RenegadesSabotageBuilding", "RenegadesStoleResources", RenegadesBadEvenParamFunc,data, building:GetMap(), true)
		--	AddOnScreenNotification("RenegadesSabotageBuilding", false, {dome_name = self:GetDisplayName(), building = building:GetDisplayName()}, {building:GetPos()}, building:GetMap())
			count = count + 1
		end
	end
	return count > 0
end

function Dome:GetAdjustedRenegades()
	local stations = self.labels.SecurityStation or empty_table
	local sum = 0
	for i=1, #stations do
		sum =  sum + stations[i]:GetNegatedRenegades()
	end
	local count_renegades = #self.labels.Renegade
	return Max(0, count_renegades - sum)
end

function Dome:PickColonistSpawnPt()
	local max_radius = self:GetRadius()
	local map = self:GetMap()
	local object_hex_grid = map.object_hex_grid
	local pt = GetRandomPassableAround(self, max_radius, 0, self.city, function(x, y, dome)
		local q, r = WorldToHex(x, y)
		local obj = object_hex_grid:GetObject(q, r, "DomeInterior")
		return obj and obj.dome == dome
	end, self)
	pt = pt or map:GetPassablePointNearby(self, Colonist.pfclass)
	return pt
end

function Dome:GetRandomPos()
	local pt = InvalidPos()
	local pts = self.walkable_points
	if #pts == 0 then
		pt = self:PickColonistSpawnPt()
	else
		local idx = self:Random(1, #pts)
		pt = pts[idx]
	end
	return pt
end

function Dome:LabelRand(label)
	return self.city:TableRand(self.labels[label] or empty_table)
end

function Dome:OnColonistSpawned(colonist)
	self:RandPlaceColonist(colonist)
end

function Dome:OnColonistRested(colonist)
	colonist:ChangeSanity(self.DailySanityRecoverDome, "dome")
end

function Dome:RandPlaceColonist(colonist)
	local holder = colonist.holder or colonist.residence or colonist.last_residence
	if not holder or holder.parent_dome ~= self then
		holder = self:LabelRand("Residence")
	end
	colonist:SetOutside(false)
	if holder then
		colonist:DetachFromMap()
		holder:OnEnterUnit(colonist)
		return
	end
	colonist:SetOpacity(0)
	colonist:SetOpacity(100, 200)
	local dome_entrance = self.city:TableRand(self.dome_entrances)
	local entrance_pos = dome_entrance and dome_entrance:GetEntrancePos()
	if entrance_pos then
		colonist:SetPos(entrance_pos)
		return
	end
	colonist:SetPos(self:PickColonistSpawnPt())
end

function Dome:CalcInterestsFails()
	local interests_fails = {}
	for _, colonist in ipairs(self.labels.Colonist) do
		local fail = colonist.daily_interest_fail
		if fail > 0 then
			local interest = colonist.daily_interest
			if interest and interest~="" then
				local fail_table = interests_fails[fail] or {}
				local element = table.find_value(fail_table, "interest", interest)
				if element then
					element.count = element.count + 1
				else
					fail_table[#fail_table +1] = {interest = interest, count = 1}
				end
				interests_fails[fail] = fail_table
			end	
		end
	end
	for fail, data in pairs(interests_fails) do
		table.sortby_field_descending(data, "count")
	end
	return interests_fails
end

local ServiceFailTexts = {
	[1] = 	T(7894, "<red>Missing service building (<interest_name>)<right><colonist(number)></red>"),
	[2] = 	T(11432, "<red>Service buildings were not supplied with resources (<interest_name>)<right><colonist(number)></red>"),
	[3] = 	T(11431, "<red>Service buildings are not working (<interest_name>)<right><colonist(number)></red>"),
	[4] = 	T(7895, "<red>Service buildings are full (<interest_name>)<right><colonist(number)></red>"),
}

function Dome:GetComfortRollover()
	local interests_fails = self:CalcInterestsFails()
	local texts = {}
	texts[#texts+1] = T(7893, --[[XTemplate sectionDome RolloverText]] "The average <em>Comfort</em> of all Colonists living in this Dome.")
	if next(interests_fails) then
		--fail  -1 none, 0 - not tried, 1 - not found, 3 - closed, 4 - full, 2 - CanService failed
		for j = 1, 4 do --failed reasons
			local fails = interests_fails[j] or empty_table
			if next(fails) then
				texts[#texts+1] = T{""}
				for i = 1, Min(5,#fails)  do
					local data = fails[i]
					texts[#texts + 1] = T{ServiceFailTexts[j], number = data.count,interest_name = Interests[data.interest].display_name }
				end
			end
		end
	end
	return table.concat(texts, "<newline><left>")
end

function Dome:SpawnColonist(colonist_data, without_notification)
	local colonist = colonist_data or GenerateColonistData(self.city)
	colonist.dome = self
	Colonist:new(colonist, self:GetMap())
	colonist:SetDome(self)
	if not without_notification then
		Msg("ColonistBorn", colonist)
	end
	local pt = self:PickColonistSpawnPt()
	colonist:SetPos(pt)
	return colonist
end

function Dome:CheatSpawnColonist()
	self:SpawnColonist()
end

function Dome:ToggleWorkInConnected(broadcast)
	self:TogglePolicy("allow_work_in_connected", broadcast)
	UpdateWorkplaces(self.labels.Colonist)
end

function Dome:GetUIWorkInConnectedText()
	return GetOpenAirBuildings(self:GetMap()) and T(12391, "Work in other Domes") or T(8885, "Use Passages for work")
end

function Dome:UIWorkInConnected()
	return self.allow_work_in_connected and T(8883, "Allowed") or T(8884, "Forbidden")
end

function Dome:ToggleServiceInConnected(broadcast)
	self:TogglePolicy("allow_service_in_connected", broadcast)
end

function Dome:UIServiceInConnected()
	return self.allow_service_in_connected and T(8883, "Allowed") or T(8884, "Forbidden")
end

function Dome:GetUIServiceInConnectedText()
	return GetOpenAirBuildings(self:GetMap()) and T(12392, "Visit other Domes") or T(8893, "Use Passages for services")
end

function Dome:TestColonistLRTransport()
	local colonists = self.labels.Colonist
	local domes = self.city.labels.Dome
	if colonists and #colonists > 0 and domes and #domes > 1 then
		local colonist = self.city:TableRand(colonists)
		local dome_idx = AsyncRand(#domes) + 1
		if domes[dome_idx] == self then
			dome_idx = dome_idx + 1
			dome_idx = dome_idx > #domes and dome_idx % #domes or dome_idx
		end
		local dome = domes[dome_idx]
		
		if CreateColonistTransportTask(colonist, colonist.dome, dome) then
			colonist:SetCommand("Transport", dome)
		end
	end
end

function Dome:GetColonistCount() return #self.labels.Colonist end
function Dome:GetLivingSpace()
	local capacity = 0
	for _, obj in ipairs(self.labels.Residence) do
		if not obj.destroyed then
			capacity = capacity + obj.capacity
		end
	end
	return capacity
end

function Dome:GetUnemployed()
	return self.labels.Unemployed and #self.labels.Unemployed or 0
end

function Dome:HasAnyWorkers()
	local buildings = self.labels.Building
	for _, bld in ipairs(buildings) do
		if bld:IsKindOf("Workplace") and bld:HasAnyWorkers() then
			return true
		end	
	end
	return false
end

function Dome:GetEmploymentMessage()
	local unemployed = self.labels.Unemployed and #self.labels.Unemployed or 0
	local vacant_on, vacant_off = GetFreeWorkplacesAround(self)
	if unemployed > 0 then
		return T{566, "Unemployed<right><unemployed(number)>", number = unemployed}
	elseif vacant_on > 0 then
		return T{567, "Vacant work slots<right><work(number)>", number = vacant_on}
	elseif vacant_off > 0 then
		return T{568, "Disabled work slots<right><work(number)>", number = vacant_off}
	elseif self.labels.Colonist and #self.labels.Colonist > 0 then
		return T(569, "No unemployment, no vacant workplaces")
	elseif not self:HasAnyWorkers() then
		return T(570, "This Dome is not operational due to lack of Colonists")
	end
	return ""
end

function Dome:GetResidenceMessage()
	local homeless = self.labels.Homeless and #self.labels.Homeless or 0
	if homeless > 0 then
		return T{551, "Homeless<right><homeless(number)>", number = homeless}
	end
	local free = self:GetFreeLivingSpace(true)
	if free > 0 then
		return T{552, "Vacant residential slots<right><home(number)>", number = free}
	end
	return ""
end

function Dome:GetDomeStat(stat)
	assert(stat == "comfort" or "morale")
	local prop_name = "dome_" .. stat
	local stat = self[prop_name] or 0
	for _, building in ipairs(self.labels.Building) do
		if (building.working and not building.destroyed) or building[prop_name] < 0 then
			stat = stat + building[prop_name]
		end
	end
	return stat
end

function Dome:GetDomeComfort()
	return self:GetDomeStat("comfort")
end

function Dome:GetDomeMorale()
	return self:GetDomeStat("morale")
end

function Dome:SetColonistCount(n)
	CreateGameTimeThread( function()
	CreateGameTimeThread( function()
		for i=1,n do
			self:SpawnColonist()
		end
	end)
	end)
end

function Dome:GetFracturesCount()
	return #self.fractures
end

function Dome:PlaceFracture(crack_type, fracture_pos, fracture_radius)
	local glass = self:GetCollisionGlassObj()
	assert(glass)
	if not glass then
		return
	end
	crack_type = crack_type or AsyncRand(100) < 50 and "Large" or "Small"
	fracture_radius = fracture_radius or crack_type == "Small" and (100 + AsyncRand(100)) or (200 + AsyncRand(100))
	local fracture = PlaceObjectIn("DomeMeteorFracture" .. crack_type, self, {size = fracture_radius}, const.cofComponentAttach)
	local origin_idx = glass:GetSpotBeginIndex("Origin")
	local origin_spot = glass:GetSpotPos(origin_idx)
	local axis, angle = self:GetAxis(), self:GetAngle()
	glass:Attach(fracture, origin_idx)
	if not fracture_pos then
		local pos = table.rand(self.walkable_points or empty_table)
		if pos then
			local h = self:GetMap():GetHeight(pos)
			local bottom = pos:SetZ(h)
			local top = pos:SetZ(h + 1000*guim)
			fracture_pos = IntersectRayWithObject(bottom, top, glass, EntitySurfaces.Collision)
		end
		assert(fracture_pos)
		if not fracture_pos then
			return
		end
	end
	local fracture_normal = fracture_pos - origin_spot
	local dir = RotateAxis(fracture_normal, axis, -angle)
	fracture:SetAttachOffset(dir)
	fracture.dir = dir
	fracture.normal = SetLen(fracture_normal, 1024)
	fracture.rot_angle = AsyncRand(360)
	if self:IsOpen() then
		fracture:ClearEnumFlags(const.efVisible)
	end
	self.fractures = self.fractures or {}
	table.insert(self.fractures, fracture)
	return fracture, fracture_pos
end

function Dome:AddFracture(crack_type, fracture_pos)
	local fracture, fracture_pos = self:PlaceFracture(crack_type, fracture_pos)
	if not fracture then
		return
	end
	self.fractures_oxygen_modifier:Change(self:GetFracturesCount() * 1 * const.ResourceScale, 0)
	RequestDataNotif(g_DomesInPeril, "FracturedDome",{obj = self, reason_id = "Fractures"}, self:GetMap())
	self.fracture_demand_request:AddAmount(g_Consts.PolymersPerFracture)
	self:AddPanicMarker(fracture_pos, 20*guim, 3*const.HourDuration)
	self:VisualizeOxygenLeak()
	self:VisualizeFractures()
	return fracture
end

function Dome:RemoveFixedFracture(forced)
	local fractures = self.fractures or ""
	for i=1,#fractures do
		local fracture = fractures[i]
		if fracture.fixing or forced then
			table.remove(self.fractures, i)
			local count = self:GetFracturesCount()
			if count == 0 then
				DiscardDataNotif(g_DomesInPeril, {obj = self, reason_id = "Fractures"}, self:GetMap())
			end
			self.fractures_oxygen_modifier:Change(count * 1 * const.ResourceScale, 0)
			DoneObject(fracture)
			return true
		end
	end	
end

function Dome:RemoveAllFixingFractures(forced)
	local count = 0
	while self:RemoveFixedFracture(forced) do
		count = count + 1
	end
	if count == 0 then
		return
	end
	self:VisualizeOxygenLeak()
	self:VisualizeFractures()
end

function Dome:AddPanicMarker(pos, radius, time)
	table.insert(self.panic_markers, { pos = pos, radius = radius, expiration_time = GameTime() + time })
	
	local list = self.labels.Colonist or empty_table	
	for _, colonist in ipairs(list) do
		if (not colonist.holder or colonist.holder == self) and colonist:GetDist2D(pos) < radius then
			colonist:InterruptCommand()
		end
	end
end

function Dome:InitMaintenanceRequests() --init is 2 early, gameinit is 2 late, settemplatename is just right.
	RequiresMaintenance.InitMaintenanceRequests(self)
	self.fracture_work_request = self:AddWorkRequest("repair", 0, 0, 1)
	self.fracture_demand_request = self:AddDemandRequest("Polymers", 0, 0)
end

function Dome:GetFractureToFix()
	local fractures = self.fractures or ""
	for i=1,#fractures do	
		local fracture = fractures[i]
		if not fracture.fixing then
			return fracture
		end
	end
end

function Dome:FracturesInNeedOfResourcesCount()
	local fractures = self.fractures or ""
	local c = 0
	for i = 1, #fractures do
		c = c + (not fractures[i].fixing and 1 or 0)
	end
	
	return c
end

function OnMsg.ConstValueChanged(prop, old_value, new_value)
	if prop == "PolymersPerFracture" then
		local delta = new_value - old_value
		AllMapsForEach("map", "Dome", function(dome)
			local count = dome:FracturesInNeedOfResourcesCount()
			if count > 0 then
				local req = dome.fracture_demand_request
				req:AddAmount(delta * count)
				if delta < 0 then
					if req:GetTargetAmount() < 0 then
						dome:InterruptDrones(nil, function(drone)
							if drone.d_request == req then 
								return drone
							end
						end, function(drone)
							if req:GetTargetAmount() >= 0 then
								return "break"
							end
						end)
					end
					dome:OnFractureResourceReceived(nil, req, req:GetResource(), 0)
					
				end
			end
		end)
	end	
end

function Dome:OnFractureResourceReceived(drone, request, resource, amount)
	local amount_needed_for_one = g_Consts.PolymersPerFracture
	local fracture = self:GetFractureToFix()
	local fractures_that_need_fixing = self:FracturesInNeedOfResourcesCount() --total fractures that need resources
	local amount_to_fix_all_fracs = fractures_that_need_fixing * amount_needed_for_one
	local fractures_to_fix = amount_needed_for_one <= 0 and fractures_that_need_fixing or (amount_to_fix_all_fracs - request:GetActualAmount()) / amount_needed_for_one
	
	if not fracture or fractures_to_fix <= 0 then
		return
	end
	while fractures_to_fix > 0 and fracture do
		fracture.fixing = true
		fracture = self:GetFractureToFix()
		fractures_to_fix = fractures_to_fix - 1
	end
	local req_repair = self.fracture_work_request
	req_repair:AddAmount(const.DroneFractionRepairTime)
	if not drone or not req_repair:CanAssignUnit() then
		return
	end
	local repair_amount = Min(g_Consts.DroneBuildingRepairAmount, req_repair:GetActualAmount())
	drone:SetCommand("Work", req_repair, "repair", repair_amount)
end

function Dome:DroneUnloadResource(drone, request, resource, amount)
	Building.DroneUnloadResource(self, drone, request, resource, amount)
	if request == self.fracture_demand_request then
		self:OnFractureResourceReceived(drone, request, resource, amount)
	end
end

function Dome:DroneWork(drone, request, resource, amount)
	if request == self.fracture_work_request then
		-- fixing fractures - NOTE: taken from Building:DroneWork()
		--amount keeps getting minned, so the drone can correctly assign, meanwhile however the req may have received more work.
		--cont task also mins to protect from negatives, so we should use max possible val
		amount = DroneResourceUnits.repair
		drone:PushDestructor(function(drone)
			if drone.w_request:GetActualAmount() <= 0 then
				drone.target:RemoveAllFixingFractures()
			end
		end)
		drone:ContinuousTask(
			request, amount, g_Consts.DroneBuildingRepairBatteryUse,
			"repairBuildingStart", "repairBuildingIdle", "repairBuildingEnd", "Repair", 
			function(drone, request)
				if request:GetActualAmount() % const.DroneFractionRepairTime == 0 then
					local dome = drone.target
					if dome:RemoveFixedFracture() then
						dome:VisualizeOxygenLeak()
						dome:VisualizeFractures()
					end
				end
			end)
		drone:PopAndCallDestructor()
	else
		Building.DroneWork(self, drone, request, resource, amount)
	end
end

function Dome:IsFreezing()
	return false
end

function Dome:HasPipes()
	return next(self.connected_domes) or LifeSupportGridObject.HasPipes(self)
end

function GetPointOutsideDomes(...) -- deprecated (kept as it is stored in command objects)
	local object_hex_grid = MainMap.object_hex_grid
	return not GetDomeAtHex(object_hex_grid, WorldToHex(...))
end

function GetPointOutsideDomesIn(object_hex_grid, ...)
	return not GetDomeAtHex(object_hex_grid, WorldToHex(...))
end

function IsPointNearBuilding(object_hex_grid, x, y)
	local q, r = WorldToHex(x, y)
	for _, pt in ipairs(HexSurroundingsCheckShapeLarge) do
		local dq, dr = pt:xy()
		if object_hex_grid:GetObject(q + dq, r + dr) then
			return true
		end
	end
	
	return false
end

DefineClass("DomePolymer_Glass", "DomeOval_Glass")
DomePolymer_Glass.entity = "DomeOval_Glass"

DefineClass.DomeBasicBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeBasic_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
	},
}

DefineClass.DomeMegaBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeMega_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
	},
}

DefineClass.DomeMediumBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeMedium_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
	},
}

DefineClass.DomeOvalBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeOval_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
	},
	sight_satisfaction_spire_bonus = 2,
}

DefineClass.DomeStar = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeStar_Glass", "Origin"},
		{"Dome_Entrance", "Entrance"},
		{"Dome_EntranceTube", "Entrancetube"},
		{"DomeStar_Top", "Origin"},
	},
}

DefineClass.DomeMicroBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeMicroSmooth_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
		{"DomeMicroSmooth_Top", "Origin"},
	},
	passage_skin_override = "GenericPassageSkinName1",
}

DefineClass.DomeTrigonBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeTrigonSmooth_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
		{"DomeTrigonSmooth_Top", "Origin"},
	},
	passage_skin_override = "GenericPassageSkinName1",
}

DefineClass.DomeMegaTrigonBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeMegaTrigonSmooth_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
		{"DomeMegaTrigonSmooth_Top", "Origin"},
	},
	passage_skin_override = "GenericPassageSkinName1",
}

DefineClass.DomeDiamondBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeDiamondSmooth_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
		{"DomeDiamondSmooth_Top", "Origin"},
	},
	passage_skin_override = "GenericPassageSkinName1",
	sight_satisfaction_spire_bonus = 2,
}

DefineClass.DomeHexaBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeHexaSmooth_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
		{"DomeHexaSmooth_Top", "Origin"},
	},
	passage_skin_override = "GenericPassageSkinName1",
}

DefineClass.GeoscapeDomeBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"DomeGeoscape_Glass", "Origin"},
		{"DomeGeoscape_Entrance", "Entrance"},
		{"DomeGeoscape_EntranceTube", "Entrancetube"},
	},	
	air_consumption = 0,
}

function GeoscapeDomeBase:GetEntrances()
	return self:GetAttaches("DomeGeoscape_Entrance")
end

function GeoscapeDomeBase:OnDestroyed()
	Dome.OnDestroyed(self)
	self:DestroyAttaches("DomeGeoscapeWater")
end

DefineClass.DomeRoadConnection =
{
	__parents = { "BakedDomeDecal" },
	variant = false,
}

DefineClass.DomeGrass =
{
	__parents = { "BakedDomeDecal" },
	buildings_on_top = false,
}

DefineClass.DomeTerrain =
{
	__parents = { "CObject", "ComponentAttach" },
	flags = { efSelectable = true },
}

function OnMsg.ClassesPostprocess()
	ClassDescendants("DomeRoadConnection", function(classname, class)
		local variant_str = string.match(classname, "_(%d+)$")
		local variant = variant_str and tonumber(variant_str)
		if variant then
			class.variant = variant
		end
	end)
end

if FirstLoad then
	HexRoadShapes = {}
end

function Dome:GetRoadHexes()
	local entity = self:GetEntity()
	local road_hexes = HexRoadShapes[entity] or self:GenerateRoadHexes()
	return road_hexes
end

function Dome:GenerateRoadHexes()
	local inverse = self:GetInverseBuildShape()
	local outline = self:GetShapePoints()
	local road_hexes = {}
	for i=1,#inverse do
		local pt = inverse[i]
		local border
		local qi, ri = pt:xy()
		for j=1,#outline do
			local qj, rj = outline[j]:xy()
			if HexAxialDistance(qi, ri, qj, rj) == 1 then
				border = true
				break
			end
		end
		if not border then
			table.insert(road_hexes, pt)
		end
	end
	local entity = self:GetEntity()
	HexRoadShapes[entity] = road_hexes
	return road_hexes
end

local function ReadRoadIdx(bld, road)
	local idx = road:GetAttachSpot()
	local name = bld:GetSpotName(idx)
	local note = GetSpotAnnotation(bld:GetEntity(), idx)
	if not note:find("road", 1, "plain") then
		return
	end
	local idx_str = note:match("road(%d+)")
	local idx = idx_str and tonumber(idx_str)
	return idx
end

function DeleteUnattachedRoads(bld, dome)
	dome = dome or bld.parent_dome
	if not dome then
		return
	end
	--DbgClear()
	local min_dist = const.GridSpacing / 2 - guim

	local dome_road_hexes = dome:GetRoadHexes()
--[[
	local center = dome:GetPos()
	local angle = dome:GetAngle()
	local hex_angle = HexAngleToDirection(angle)
	local q, r = WorldToHex(center)
	for idx, hex in ipairs(dome_road_hexes) do
		local x, y = HexRotate(hex:x(), hex:y(), hex_angle)
		local pt_q, pt_r = q + x, r + y
		local hex_center = point(HexToWorld(pt_q, pt_r))
		DbgAddVector(hex_center, axis_z / 2, const.clrGreen)
	end
--]]

	local to_remove, to_remain = {}, {}
	bld:ForEachAttach("DomeRoadConnection", function(attach)
		--DbgAddVector(attach:GetPos(), axis_z, const.clrBlue)
		local dist, x, y = HexShapeLinearDist(dome_road_hexes, dome, attach, min_dist)
		--DbgAddCircle(point(x, y), min_dist // 4, const.clrBlue)
		if not dist then
			return
		end

		--DbgAddCircle(point(x, y), min_dist)
		local remain
		if dist < min_dist then
			remain = true
		elseif dist < min_dist + attach:GetRadius() + guim then
			local pos = attach:GetPos():SetInvalidZ()
			local angle = attach:GetAngle()
			local bbox = attach:GetEntityBBox()
			local edges = { bbox:ToPoints2D() }
			for k = 1, 4 do
				edges[k] = pos + Rotate(edges[k], angle)
			end
			local center = point(x, y)
			local pt1 = edges[4]
			for k = 1, 4 do
				local pt2 = edges[k]
				--DbgAddVector(pt1, pt2 - pt1, red)
				if IntersectSegmentWithCircle2D(pt1, pt2, center, min_dist) then
					remain = true
					break
				end
				pt1 = pt2
			end
		end
		(remain and to_remain or to_remove)[attach] = ReadRoadIdx(bld, attach) or false
	end)
	
	repeat
		local changed
		for attach1, road1 in pairs(to_remove) do
			if road1 then
				for attach2, road2 in pairs(to_remain) do
					if road1 == road2 then
						to_remove[attach1] = nil
						to_remain[attach1] = road1
						changed = true
						break
					end
				end
			end
		end
	until not changed
	for attach in pairs(to_remove) do
		DoneObject(attach)
	end
	dome:UpdateRoadConnections(bld)
end

local function GetHexes(obj)
	local outline, interior = GetEntityHexShapes(obj:GetEntity())
	local hexes = table.copy(outline)
	table.iappend(hexes, interior)
	
	return hexes
end

function UpdateCoveredGrass(bld, dome, op)
	local bld_hexes = GetHexes(bld)
	local bld_rotation = HexAngleToDirection(bld:GetAngle())
	local bld_pos = bld:GetPos()
	local build = op == "build"
	dome:ForEachAttach("DomeGrass", function(decal)
		local offset = point(WorldToHex(decal:GetPos() - bld_pos))
		local decal_rotation = HexAngleToDirection(decal:GetAngle())
		local hexes = GetHexes(decal)
		if CheckHexSurfaces(hexes, bld_hexes, "touch", offset, decal_rotation, (bld_rotation - 1) % 6) then
			if build then
				decal.buildings_on_top = decal.buildings_on_top or {}
				table.insert(decal.buildings_on_top, bld)
				decal:ClearEnumFlags(const.efVisible)
			elseif decal.buildings_on_top then
				table.remove_value(decal.buildings_on_top, bld)
				if not next(decal.buildings_on_top) then
					decal.buildings_on_top = false
					decal:SetEnumFlags(const.efVisible)
				end
			end
		end
	end)
end

function Dome:RefreshFreeLivingSpaces()
	self.free_spaces = GatherFreeLivingSpaces(self.labels.Residence)
end

function Dome:HasFreeLivingSpace(count_all) -- deprecated
	return self:GetFreeLivingSpace(count_all) > 0
end

function Dome:ReserveResidence(unit)
	if IsValid(unit.reserved_residence) and unit.reserved_residence.parent_dome==self then
		return
	end
	unit:CancelResidenceReservation()
	local estate = self.labels.Residence
	local new_home = false
	local is_child = unit.traits.Child
	for j = 1, #estate do
		local home = estate[j]
		if home:CanReserveResidence(unit) then
			if not new_home or is_child and not new_home.children_only and home.children_only then
				new_home = home
			end
		end
	end
	if new_home then
		new_home:ReserveResidence(unit)
	end
end

DefineClass.DomeMeteorFracture =
{
	__parents = {"Object"},
	visualized = false,
	size = 250,
	dir = axis_z,
	normal = axis_z,
	rot_angle = 0,
	fixing = false,
}

function DomeMeteorFracture:Visualize(visualized)
	if self.visualized == (visualized or false) then
		return
	end
	self.visualized = visualized
	PlayFX("OxygenLeak", visualized and "start" or "end", self, nil, nil, self.dir)
end

function DomeMeteorFracture:Done(done_map)
	if done_map then return end
	self:Visualize(false)
end

DefineClass("DomeMeteorFractureSmall", "DomeMeteorFracture")
DefineClass("DomeMeteorFractureLarge", "DomeMeteorFracture")

function Dome:CanColonistsFromDifferentDomesWorkServiceTrainHere()
	return self.accept_colonists and not self.supply_interrupted and self.ui_working
end

function Dome:GetClosestFoodPile(colonist)
	local piles = self.labels.ResourceStockpile or empty_table
	local minpile
	for _, pile in ipairs(piles) do
		if IsValid(pile) and self:IsCloser2D(pile, minpile) and pile:CanService(colonist) then
			minpile = pile
		end
	end
	return minpile
end

local function GetMaxComfortAvailableServiceInDome(dome, need, colonist)
	local services = dome.labels[need] or empty_table
	return GetMaxComfortAvailableService(services, colonist)
end

function Dome:GetService(need, colonist, starving)
	local max_comfort_service, fail = GetMaxComfortAvailableServiceInDome(self, need, colonist)
	
	if not max_comfort_service and self.allow_service_in_connected and self.accept_colonists then
		--try domes connected with passages.
		local dome_service_fail = ServiceFailure.NotTried
		for dome in pairs(self:GetConnectedDomes()) do
			if dome:CanColonistsFromDifferentDomesWorkServiceTrainHere() then --quarantine
				max_comfort_service, dome_service_fail = GetMaxComfortAvailableServiceInDome(dome, need, colonist)
				fail = Max(fail, dome_service_fail)
				if max_comfort_service then
					break
				end
			end
		end
	end
	
	if max_comfort_service then
		return max_comfort_service
	end
	
	if need ~= "needFood" or not starving then
		return false, fail
	end
	
	local minpile = self:GetClosestFoodPile(colonist)
	if not minpile and self.allow_service_in_connected and self.accept_colonists then
		for dome in pairs(self:GetConnectedDomes()) do
			if dome:CanColonistsFromDifferentDomesWorkServiceTrainHere() then --foreachconnecteddome?
				minpile = dome:GetClosestFoodPile(colonist)
				if minpile then
					break
				end
			end
		end
	end
	
	if minpile then
		return minpile
	end
	
	return false, fail
end

function Dome:ChooseTraining(colonist)
	local workplace, shift = Workforce.ChooseTraining(self, colonist)
	if not workplace and self.allow_work_in_connected and self.accept_colonists then
		for dome in pairs(self:GetConnectedDomes()) do
			if dome:CanColonistsFromDifferentDomesWorkServiceTrainHere() then
				workplace, shift = ChooseTraining(colonist, dome.labels.TrainingBuilding, workplace, shift)
			end
		end
	end
	return workplace, shift
end

function Dome:ChooseWorkplace(colonist)
	local list = self.labels.Workplace
	if self.allow_work_in_connected and self.accept_colonists then
		list = self:GetCommutableWorkplaces(colonist, "work")
	end

	local work_bld, work_shift, work_to_kick = ChooseWorkplace(colonist, list, true)
	return work_bld, work_shift, work_to_kick
end

function Dome:ChooseResidence(colonist)
	local buildings = self.labels.Residence or empty_table
	return ChooseResidence(colonist, buildings)
end

function Dome:HasFreeWorkplacesAround(colonist)
	local result = Workforce.HasFreeWorkplacesAround(self, colonist)
	if not result and self.allow_work_in_connected then
		local workplaces = self:GetCommutableWorkplaces(colonist, "work")
		if IsValid(workplaces[1]) then
			for _, b in ipairs(workplaces) do
				if not b.destroyed and b.ui_working and b:CanWorkHere(colonist) and b:HasFreeWorkSlots() then
					return true
				end
			end
		elseif type(workplaces[1]) == "table" then
			for _, list in ipairs(workplaces) do
				for _, b in ipairs(list) do
					if not b.destroyed and b.ui_working and b:CanWorkHere(colonist) and b:HasFreeWorkSlots() then
						return true
					end
				end
			end
		end
	end

	return result
end

function Dome:GetSecurityStationDamageDecrease()
	local ss = self.labels.SecurityStation
	if not ss or #ss==0 then return 0 end
	local best_ss = table.max(self.labels.SecurityStation, function(ss) 
		return ss:GetDamageDecrease()
	end)
	return Clamp(best_ss.performance/2, 0, 80)
end

function Dome:GetDamageDecrease()
	return self:GetSecurityStationDamageDecrease()
end

function Dome:GetNextSkinIdx(skins)
	local skin_idx = (table.find(skins, 1, self:GetEntity()) or 0) + 1
	if skin_idx > #skins then
		skin_idx = 1
	end
	return skin_idx
end

function Dome:GetCurrentSkinStrIdForPassage()
	local data = self:GetCurrentSkin()
	return data.skin_category or self.passage_skin_override or "default"
end

local star_p = {2216208164, DefaultCM, DefaultCM, DefaultCM}
local facet_p = {4245940175, 2216161247, DefaultCM, DefaultCM}
local dome_skin_palette_overrides = {
	DomeBasicFacet = facet_p,
	DomeMediumFacet = facet_p,
	DomeMegaFacet = facet_p,
	DomeOvalFacet = facet_p,
	
	DomeStar = star_p,
	DomeMediumStar = star_p,
	DomeMegaStar = star_p,
	DomeOvalStar = star_p,
}

function Dome:GetCurrentSkin()
	local skins, palettes = self:GetSkins()
	local skin_idx = table.find(skins, 1, self:GetEntity()) or 1
	local s, p = skins[skin_idx], palettes[skin_idx]
	if s and dome_skin_palette_overrides[s[1]] then
		p = dome_skin_palette_overrides[s[1]]
	end
	return s, p
end

local killable_attaches = {
	Tree_01 = true,
	Tree_02 = true,
	Tree_03 = true,
	Tree_04 = true,
	Tree_05 = true,
	DecorInt_01 = true,
	DecorInt_02 = true,
	DecorInt_03 = true,
	DecorInt_04 = true,
	DecorInt_05 = true,
	LampInt_01 = true,
	LampInt_02 = true,
	LampInt_03 = true,
	LampInt_04 = true,
	LampInt_05 = true,
}

function Dome:KillAttachesCollidingWithPassages()
	local object_hex_grid = GetObjectHexGrid(self)
	self:ForEachAttach(function(attach)
		local q, r = WorldToHex(attach)
		if killable_attaches[attach.class] and object_hex_grid:GetObject(q, r, "PassageGridElement") then
			DoneObject(attach)
		end
	end)
end

function Dome:OnSkinChanged(skin, palette)
	Building.OnSkinChanged(self, skin, palette)
	self.cupola_attach = false --so it passes if check
	self:InitAttaches()
	for _, spire in ipairs(self.labels.Spire) do
		if spire:HasMember("UpdateFrame") then
			spire:UpdateFrame()
		end
	end
	self:SetDustVisualsPerc(self:GetDustPerc())
	DeleteThread(self.change_skin_closed_thread)
	self.change_skin_closed_thread = CreateRealTimeThread(function(dome)
		dome:Close()
		Sleep(10000)
		if SelectedObj == self then
			dome:Open()
		end
	end, self)

	self:KillAttachesCollidingWithPassages()
end

function Dome:UpdateRoadConnections(bld, conn_type)
	if not conn_type then
		local class = self.class
		local entity = self:GetEntity()
		ForEachPreset("DomeSkins", function(preset)
			if preset.dome_type == class and preset.entity == entity then
				assert(not conn_type)
				conn_type = preset.road_connection
				return "break"
			end
		end)
		conn_type = conn_type or "DomeRoadConnection"
	end
	if not bld then
		for _, bld in ipairs(self.labels.Building) do
			self:UpdateRoadConnections(bld, conn_type)
		end
	else
		bld:ForEachAttach("DomeRoadConnection", function(attach)
			if attach.variant then
				local new_entity = string.format("%s_%02d", conn_type, attach.variant)
				if attach:GetEntity() ~= new_entity and IsValidEntity(new_entity) then
					attach:ChangeEntity(new_entity)
				end
			end
		end)
	end
end

function Dome:ChangeSkin(skin, palette)
	--detach all fractures
	for _, fracture in ipairs(self.fractures) do
		fracture:Detach()
	end
	
	local map = self:GetMap()
	map:SuspendPassEdits("Dome.ChangeSkin")
	map:SuspendTerrainInvalidations("Dome.ChangeSkin")
	
	self:ChangeEntity(skin[1])
	self.configurable_attaches = skin[2]
	self:OnSkinChanged(skin, palette)
	self:UpdateRoadConnections()
	
	map:ResumeTerrainInvalidations("Dome.ChangeSkin")
	map:ResumePassEdits("Dome.ChangeSkin")
	
	--reattach all fractures
	local glass = self:GetCollisionGlassObj()
	if IsValid(glass) then
		if self.working and IsValid(self.cupola_interior_marker) then
			self.cupola_interior_marker:SetEnumFlags(const.efVisible)
		end
		for _, fracture in ipairs(self.fractures) do
			glass:Attach(fracture)
			fracture:SetAttachOffset(fracture.dir)
		end
		self:VisualizeFractures()
	end

	assert(palette)
	SetObjectPaletteRecursive(self, DecodePalette(palette))
end

local unique_disaster_meteor_number = 7823--unique number per disaster for creating unique damage per colonist per disaster
function Dome:HitByMeteor(meteor)
	local colonists = self.labels.Colonist or empty_table
	local martianborn_strength = g_MartianbornStrength
	for _, colonist in ipairs(colonists) do
		local traits = colonist.traits
		if not (martianborn_strength and traits.Martianborn) then
			local coward_factor = traits.Coward and 2 or 1
			local damage = g_Consts.MeteorSanityDamage * coward_factor 
			local decrease_percent = self:GetSecurityStationDamageDecrease()
			damage = damage - MulDivRound(damage, decrease_percent, 100)
			
			local unique_seed = colonist.handle + unique_disaster_meteor_number --unique number per unit per disaster
			damage = MulDivRound(damage, 60 + BraidRandom(unique_seed, 100), 100)	
			
			colonist:ChangeSanity(-damage, decrease_percent>0 and "meteor with securitystation" or "meteor")
		end
	end

	Msg("DomeHitByMeteor", self, meteor)
end

local function SelectDome(dir)
	local igi = GetInGameInterface()
	local dlg = GetHUD()
	if igi and dlg and dlg:GetVisible() and igi:GetVisible() then
		local domes = UICity.labels.Dome or {}
		local idx = table.find(domes, SelectedObj)
		local dome = idx and domes[idx + dir] or domes[dir == 1 and 1 or #domes]
		ViewAndSelectObject(dome)
	end
end

function CycleDomes()
	NextDome()
end

function NextDome()
	SelectDome(1)
end

function PreviousDome()
	SelectDome(-1)
end

function Dome:HasSpire()
	for _, spire in ipairs(self.labels.Spire) do
		if not spire.bulldozed and not spire.destroyed then
			return true
		end
	end
end

function Dome:UpdateColonists()
	for _, colonist in ipairs(self.labels.Colonist) do
		Notify(colonist, "UpdateMorale")
	end
end

function Dome:GetMoraleBonus()
	local modifiers = self:GetMoraleModifiers()
	local total = 0
	
	for _, modifier in ipairs(modifiers) do
		total = total + modifier.amount
	end
	
	return total
end

function Dome:GetMoraleModifiers()
	local morale_modifiers = self:GetPropertyModifiers("dome_morale")
	if self:HasSpire() and self.city.colony:IsTechResearched("InspiringArchitecture") then	
		morale_modifiers = morale_modifiers or {}
		table.insert(morale_modifiers, 1, {
			{ 
				id = "SpireAndInspiringArchitectureResearched",
				amount = TechDef.InspiringArchitecture.param1 * const.Scale.Stat,
				display_text = T{4371, "Spire in Dome: <spire_name>", spire_name = self.labels.Spire[1]:GetDisplayName()}, 
			}
		})
	end
	return morale_modifiers
end

function Dome:GetHomelessBirthRatePenalty()
	local homeless = #self.labels.Homeless
	local all = #self.labels.Colonist
	return all<=0 and 0 or homeless <= 0 and 0 or Clamp(50 + 4*(homeless*50/all),0, 100)
end

function Dome:GetBirthRatePenalty()
	return self:GetHomelessBirthRatePenalty()
end

function Dome:GetBirthStatusText()
	if self:GetHomelessBirthRatePenalty()==100 then
		return T(8571, "<red>Too many homeless Colonists. No more children will be born</red>")
	else
		return Community.GetBirthStatusText(self)
	end
end

function Dome:GetBirthTextLines()
	local texts = Community.GetBirthTextLines(self)
	texts[#texts + 1] = T{7769, "Homeless penalty<right><HomelessBirthRatePenalty>%", self}
	return texts
end

function Dome:PinDescription()
	local colonists = self.labels.Colonist or empty_table
	local tourists = table.count(colonists, function(idx,colonist) return colonist.traits.Tourist end)

	local texts = {T(7383, "<description>"), Untranslated("\n")}
	
   texts[#texts+1] =  T{513410333113, "Colonists <right><colonist(number)>", number = #self.labels.Colonist}
   -- [only if there are tourists, if not - hide this row] 
   if tourists>0 then
		texts[#texts+1] =  T{468613726232, "Tourists <right><tourist(number)>", number = tourists}
	end
	
 	local ui_on_vacant, ui_off_vacant = GetFreeWorkplacesAround(self)
	local free_exclusive = self:GetFreeLivingSpace()
	texts[#texts+1] =  T{119424259332, "Vacant work slots <right><work(number)>", number = ui_on_vacant}
   texts[#texts+1] =  T{280958869907, "Vacant residential slots <right><home(number)>",number = free_exclusive}
   
   --iF there are Colonist issues, display them in red:	
	local homeless = self.labels.Homeless and #self.labels.Homeless or 0
	local unemployed = self.labels.Unemployed and #self.labels.Unemployed or 0
	local unemployed = self.labels.Unemployed and #self.labels.Unemployed or 0
	if homeless>0 or unemployed>0 then
		if homeless>0 then
			texts[#texts+1] = TLookupTag("<infopanel_red>").. T{541735668534, "Homeless <right><homeless(number)>", number = homeless}..TLookupTag("</infopanel_red>")
	   end
	   if unemployed>0 then
			texts[#texts+1] =  TLookupTag("<infopanel_red>")..T{971668132446, "Unemployed <right><unemployed(number)>", number = unemployed}..TLookupTag("</infopanel_red>")
	   end
   end

--IF Colonists > 0, display the average stats:
	if #colonists>0 then
		texts[#texts+1] = Untranslated("\n")
	   texts[#texts+1] =  T{145370817345, "Average Health <right><Stat(AverageHealth)>", self}
	   texts[#texts+1] =  T{538423437369, "Average Sanity <right><Stat(AverageSanity)>",self}
	   texts[#texts+1] =  T{831406418680, "Average Comfort <right><Stat(AverageComfort)>",self}
	   texts[#texts+1] =  T{739190190996, "Average Morale <right><Stat(AverageMorale)>",self}
	end
	return TList(texts, Untranslated("<left><newline>"))
end

function Dome:GetUISectionCitizensRollover()
	local ui_on_vacant, ui_off_vacant = GetFreeWorkplacesAround(self)

	local free_exclusive = self:GetFreeLivingSpace()
	local free_nursery = self.free_spaces.traits.Child or 0
	local free_retirement = self.free_spaces.traits.Senior or 0
	local free_hotels = self.free_spaces.traits.Tourist or 0

	local colonists = self.labels.Colonist or empty_table
	local ill, earthsick, tourists = 0,0, 0
	for _, colonist in ipairs(colonists) do 
		if colonist:IsTemporaryIll() then
			ill = ill + 1
		end
		if colonist.status_effects.StatusEffect_Earthsick then
			earthsick = earthsick +1
		end
		if colonist.traits.Tourist then
			tourists = tourists + 1
		end
	end
	
	local texts = {
		T(11710, "<center><em>Jobs</em>"),
		T{548, "Unemployed, seeking work<right><unemployed(number)>", number = self.labels.Unemployed and #self.labels.Unemployed or 0, empty_table},
		T{549, "Vacant work slots<right><work(number)>",  number = ui_on_vacant},
		T{550, "Disabled work slots<right><work(number)>",  number = ui_off_vacant},
		T{7346, "Renegades<right><colonist(number)>", number = self.labels.Renegade and #self.labels.Renegade or 0},
		T{11700, "Earthsick<right><colonist(number)>", number = earthsick},
		T{12707, "Tourists<right><tourist(number)>", number = tourists},
		T{12481, "Temporarily ill<right><colonist(number)>", number = ill},

		T(7623, "<newline><center><em>Living space</em>"),
		T{552, "Vacant residential slots<right><home(number)>", number = free_exclusive},
		T{7624, "Vacant nursery slots<right><home(number)>", number = free_nursery},
		T{12904, "Vacant hotel slots<right><home(number)>", number = free_hotels},
		T{12903, "Vacant retirement home slots<right><home(number)>", number = free_retirement},
		T{551, "Homeless<right><homeless(number)>",   number = self.labels.Homeless and #self.labels.Homeless or 0},
		
		T(553, "<newline><center><em>Age Groups</em>"),
		T{554, "Children<right><colonist(number)>",   number = self.labels.Child and #self.labels.Child or 0},
		T{555, "Youth<right><colonist(number)>",      number = self.labels.Youth and #self.labels.Youth or 0},
		T{556, "Adults<right><colonist(number)>",     number = self.labels.Adult and #self.labels.Adult or 0},
		T{557, "Middle Aged<right><colonist(number)>",number = self.labels["Middle Aged"] and #self.labels["Middle Aged"] or 0},
		T{558, "Senior<right><colonist(number)>",     number = self.labels.Senior and #self.labels.Senior or 0},
	}
	
	texts[#texts + 1]  = self:GetBirthText()	
	return table.concat(texts, "<newline><left>")
end

function Dome:GetUIWarning()
	if not self.destroyed then
		local fractures = self:GetFracturesCount()
		if fractures > 0 then
			return T{276, "This Dome is fractured and is losing oxygen.<newline><left>Number of fractures<right><fractures><newline><left>Cost of repairs<right><polymers(number)>", number = g_Consts.PolymersPerFracture * fractures, fractures = fractures}
		end
	end
	if self.overpopulated then
		return T(759540371450, "Overpopulated - doesn't accept new Colonists")
	end
	
	return Building.GetUIWarning(self)
end

function Dome:ToggleWorking_Update(button)
	button:SetRolloverText(T(10549, "Domes that are turned off do not accept Colonists and do not consume Power, Oxygen or Water. When a Dome is turned off, all buildings inside are turned off as well.<newline><newline>Current status: <em><UIWorkingStatus></em>"))
	Building.ToggleWorking_Update(self, button)
end

function Dome:TriggerFireworks(time, count, particle)
	if hr.ShowFireworks == 0 then return end
	assert(count > 0, "Fireworks count must be positive.")
	CreateGameTimeThread(function(dome, time, count, particle)
		local end_time = GameTime() + time
		PlayFX("Fireworks", "start", self)
		for firework_count = 0, count, 1 do
			if GameTime() > end_time then return end
			if not IsValid(dome) then return end
			local idx, pos, dir = GetRandomFirework(dome, particle)
			PlayFX({
				actionFXClass = "Fireworks_" .. idx,
				actionFXMoment = "start", 
				action_pos = pos, 
				action_dir = dir,
				map = dome:GetMap(),
			})
			Sleep(time/count)
		end
		PlayFX("Fireworks", "end", self)
	end, self, time, count, particle)
end

function OpenAllDomes(city)
	city = city or UICity
	local domes = city.labels.Dome
	for _, dome in ipairs(domes) do
		dome:Open()
	end
end

function CloseAllDomes(city)
	city = city or UICity
	local domes = city.labels.Dome
	for _, dome in ipairs(domes) do
		if not city.selected_dome[dome] then
			dome:Close()
		end	
	end
end

--dome skin -> {ent, {configurable_attaches}}
DefineClass.DomeSkins = {
	__parents = { "Preset" },
	
	properties = {
		{ id = "preset", name = T(3567, "Preset"), editor = "combo", default = "Basic", items = DomeSkinsPresetsCombo },
		{ id = "dome_type", name = T(6751, "Dome type"), editor = "combo", items = function() return ClassDescendantsList("Dome") end, default = "DomeBasic", },
		{ id = "entity", name = T(155, "Entity"), editor = "combo", default = invalid_entity, items = function() return GetBuildingEntities(invalid_entity) end, },
		
		{ id = "road_connection", name = T(8050, "Road Connection Type"), editor = "text", default = "DomeRoadConnection", },
		
		{ id = "cupola_entity", name = T(6752, "Cupola entity"), editor = "combo", default = invalid_entity, items = function() return GetBuildingEntities(invalid_entity) end, },
		{ id = "cupola_attach_spot", name = T(6753, "Cupola attach spot"), editor = "text", default = "Origin", },
		
		{ id = "entrance_entity", name = T(6754, "Entrance entity"), editor = "combo", default = invalid_entity, items = function() return GetBuildingEntities(invalid_entity) end, },
		{ id = "entrance_attach_spot", name = T(6755, "Entrance attach spot"), editor = "text", default = "Entrance", },
		
		{ id = "tube_entrance_entity", name = T(6756, "Tube entrance entity"), editor = "combo", default = invalid_entity, items = function() return GetBuildingEntities(invalid_entity) end, },
		{ id = "tube_entrance_attach_spot", name = T(6757, "Tube entrance attach spot"), editor = "text", default = "Entrancetube", },
		
		{ id = "cupola_entity_opt", name = T(6758, "Second cupola (optional)"), editor = "combo", default = invalid_entity, items = function() return GetBuildingEntities(invalid_entity) end, },
		{ id = "cupola_attach_spot_opt", name = T(6759, "Second cupola attach spot"), editor = "text", default = "Origin", },
		
		{ id = "construction_entity", name = T(8647, "Dome entity during construction"), editor = "text", default = "", help = "Should have full block pass, all configurable attaches should be auto attaches for this entity"},
		
		{ name = T(11561, "Palette color 1"), id = "palette_color1", editor = "combo", items = ColonyColorSchemeColorNames, default = "none" },
		{ name = T(11562, "Palette color 2"), id = "palette_color2", editor = "combo", items = ColonyColorSchemeColorNames, default = "none" },
		{ name = T(11563, "Palette color 3"), id = "palette_color3", editor = "combo", items = ColonyColorSchemeColorNames, default = "none" },
		{ name = T(11564, "Palette color 4"), id = "palette_color4", editor = "combo", items = ColonyColorSchemeColorNames, default = "none" },
	},
	
	EditorName = "Dome Skin",
	EditorMenubarName = "Dome Skins",
	EditorMenubar = "Editors.Art",
}


GameVar("DomeSkinsCache", {})
function GetConfigAttachTableFromPreset(preset)
	local t = DomeSkinsCache[preset]
	if not t then
		t = {
			{preset.cupola_entity, preset.cupola_attach_spot},
			{preset.entrance_entity, preset.entrance_attach_spot},
			{preset.tube_entrance_entity, preset.tube_entrance_attach_spot},
		}
		
		if preset.cupola_entity_opt ~= invalid_entity then
			table.insert(t, {preset.cupola_entity_opt, preset.cupola_attach_spot_opt})
		end
		DomeSkinsCache[preset] = t
	end
	
	return t
end


function DomeSkins:SetProperty(...)
	PropertyObject.SetProperty(self, ...)
	if DomeSkinsCache then
		DomeSkinsCache[self] = nil
	end
end

DefineClass.DomeDoorWithFX = {
	__parents = { "DoorWithFX" },
}

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "DomeDoorWithFX"
end

MapVar("DomeSoundEnhanced", false)
MapRealTimeRepeat("DomeSoundEnhance", 333, function(dt, map)
	local max_vol = const.SoundMaxVolume
	local fade_time = config.SoundDomeFadeTime
	local reduct_vol = MulDivRound(max_vol, config.SoundDomeReductedPct, 100)
	if OpenAirBuildings then
		if map.DomeSoundEnhanced then
			map.DomeSoundEnhanced = false
			SetGroupVolumeReason("DomeSoundEnhance", "SoundDome", max_vol, fade_time)
			SetGroupVolumeReason("DomeSoundEnhance", "Sound", max_vol, fade_time)
		end
	elseif IsValid(map.l_DomeLastOpened) or InMarkingVolume() then
		if map.DomeSoundEnhanced ~= "inside" then
			map.DomeSoundEnhanced = "inside"
			SetGroupVolumeReason("DomeSoundEnhance", "SoundDome", max_vol, fade_time)
			SetGroupVolumeReason("DomeSoundEnhance", "Sound", reduct_vol, fade_time)
		end
	else
		if map.DomeSoundEnhanced ~= "outside" then
			map.DomeSoundEnhanced = "outside"
			SetGroupVolumeReason("DomeSoundEnhance", "SoundDome", reduct_vol, fade_time)
			SetGroupVolumeReason("DomeSoundEnhance", "Sound", max_vol, fade_time)
		end
	end
end)

function TriggerFireworks(map)
	if hr.ShowFireworks == 0 then return end
	map = map or MainMap
	local city = map.City
	local domes = city.labels.Dome
	if #domes < 11 then
		for i = 1, #domes do
			domes[i]:TriggerFireworks(const.HourDuration, 15)
		end
	else
		local domes_copy = table.copy(domes)
		table.shuffle(domes_copy)
		for i = 1, 10 do
			domes_copy[i]:TriggerFireworks(const.HourDuration, 15)
		end
	end
end

function GetRandomFirework(dome, particle)
	assert(IsValid(dome))
	local i = particle or SessionRandom:Random(18) + 1
	local hex_pos = point(WorldToHex(dome)) + SessionRandom:TableRand(dome:GetBuildShape())
	local world_x, world_y = HexToWorld(hex_pos:xy())

	local flight_cache = GetFlightCache(dome)
	local world_z = flight_cache:GetHeight(world_x, world_y)
	local world_pos = point(world_x, world_y, world_z)
	local dir = world_pos - dome:GetPos()
	if dir:x() ~= 0 or dir:y() ~= 0 then
		local angle_adjust_z = MulDivRound(dir:Len2D2(), 4000, dir:Len2())
		dir = dir:AddZ(angle_adjust_z)
	end
	return i, world_pos, dir
end

const.TagLookupTable["open_domes"] = function() return OpenAirBuildings end

function SavegameFixups.DomeNeedServiceFails2()
	for _, dome in ipairs(UIColony.city_labels.labels.Dome) do
		dome.need_service_fails = {}
	end
end

function Dome:AreServiceBuildingsUnavailable(need)
	local labels = self.labels
	if need == "any" then
		for _, n in ipairs(ServiceInterestsList) do
			for _, bld in ipairs(labels[n]) do
				if not bld.destroyed then return false end
			end
		end
	else
		for _, bld in ipairs(labels[need]) do
			if not bld.destroyed then return false end
		end
	end
	return true
end

local single_need = {}

function Dome:AreServiceBuildingsFailing(need, fail_reason_set)
	local need_service_fails = self.need_service_fails
	local day = UIColony.day
	local fails_today, fails_yesterday = need_service_fails[day], need_service_fails[day-1]
	
	local list_of_needs = ServiceInterestsList
	if need ~= "any" then
		single_need[1] = need
		list_of_needs = single_need
	end
	
	for _, need in ipairs(list_of_needs) do
		local t = fails_today and fails_today[need]
		if t then
			for fail_reason in pairs(fail_reason_set) do
				if t[fail_reason] then return true end
			end
		end
		t = fails_yesterday and fails_yesterday[need]
		if t then
			for fail_reason in pairs(fail_reason_set) do
				if t[fail_reason] then return true end
			end
		end
	end
end

DefineClass.ScriptCheckIsServiceBuildingUnavailable = {
	__parents = { "ScriptCondition", },

	properties = {
		{ id = "Need", name = "Need / Interest", editor = "choice", default = "any", items = function() local t = { "any" } table.append(t, ServiceInterestsList) return t end, },
	},
	EditorView = Untranslated("Dome has no building satisfying <Need>"),
	EditorViewNeg = Untranslated("Dome has buildings satisfying <Need>"),
	EditorName = "Check is service building unavailable",
	EditorSubmenu = "Domes",
	Documentation = "",
	CodeTemplate = "$self.Param1:AreServiceBuildingsUnavailable(self.Need)",
	Param1Name = "obj",
	HasNegate = true,
}

DefineClass.ScriptCheckIsServiceBuildingFailing = {
	__parents = { "ScriptCondition", },

	properties = {
		{ id = "Need", name = "Need / Interest", editor = "choice", default = "any", items = function() local t = { "any" } table.append(t, ServiceInterestsList) return t end, },
		{ id = "ServiceFailSet", name = "Failure Reasons", editor = "set", default = set(ServiceFailure.Closed, ServiceFailure.NotFound), items = ServiceFailureCombo, }, 
	},
	EditorView = Untranslated("Dome building satisfying <Need> are full"),
	EditorViewNeg = Untranslated("Dome buildings satisfying <Need> are not full"),
	EditorName = "Check are service building full",
	EditorSubmenu = "Domes",
	Documentation = "",
	CodeTemplate = "$self.Param1:AreServiceBuildingsFailing(self.Need, self.ServiceFailSet)",
	Param1Name = "obj",
	HasNegate = true,
}

function Dome:CheckLivingSpace(typ)
	if typ == "free" then
		return self:GetFreeLivingSpace()
	else
		local count = 0
		for _, residence in ipairs(self.labels.Residence) do
			count = count + residence.capacity
		end
		return count
	end
end

DefineClass.ScriptCheckDomeFreeLivingSpace = {
	__parents = { "ScriptCondition", },

	properties = {
		{ id = "Condition", 
			editor = "choice", default = ">=", items = function (self, prop_meta) return { ">=", "<=", ">", "<", "==", "~=" } end, },
		{ id = "Value", 
			editor = "number", default = 10, },
		{ id = "Type", editor = "choice", items = { "free", "total" }, default = "free" },
	},
	EditorView = Untranslated("Dome <Type> living space <Condition> <Value>"),
	EditorName = "Check dome living space",
	EditorSubmenu = "Domes",
	CodeTemplate = "$self.Param1:CheckLivingSpace(self.Type) $self.Condition $self.Value",
	Param1Name = "obj",
}

DefineClass.ScriptCheckDomeFreeWorkplaces = {
	__parents = { "ScriptCondition", },

	properties = {
		{ id = "Condition", 
			editor = "choice", default = ">=", items = function (self, prop_meta) return { ">=", "<=", ">", "<", "==", "~=" } end, },
		{ id = "Value", 
			editor = "number", default = 10, },
	},
	EditorView = Untranslated("Dome vacant work slots <Condition> <Value>"),
	EditorName = "Check dome vacant work slots",
	EditorSubmenu = "Domes",
	CodeTemplate = "GetFreeWorkplacesAround($self.Param1) $self.Condition $self.Value",
	Param1Name = "obj",
}

DefineClass.ScriptCheckDomeBirthPolicy = {
	__parents = { "ScriptCondition", },

	properties = {
		{ id = "Value", editor = "choice", default = "Enabled", items = function (self, prop_meta) return table.keys2(BirthPolicy, "sorted") end, },
	},
	EditorView = Untranslated("Dome birth policy is <Value>"),
	EditorViewNeg = Untranslated("Dome birth policy is not <Value>"),
	EditorName = "Check dome birth policy",
	EditorSubmenu = "Domes",
	CodeTemplate = "$self.Param1.birth_policy == BirthPolicy.$self.Value",
	Param1Name = "obj",
	HasNegate = true,
}

function Dome:CheckShortage(r)
	local texts = self:GetUIConsumptionTexts()
	return 
		r == "Power" and texts.power == ConsumptionStatuses.PowerNotEnough or
		r == "Oxygen" and texts.air == ConsumptionStatuses.OxygenNotEnough or
		r == "Water" and texts.water == ConsumptionStatuses.WaterNotEnough
end

DefineClass.ScriptCheckDomeShortage = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Value", editor = "choice", default = "Power", items = { "Power", "Oxygen", "Water" }, },
	},
	EditorView = Untranslated("Dome has a shortage of <Value>"),
	EditorName = "Check dome shortage",
	EditorSubmenu = "Domes",
	CodeTemplate = "$self.Param1:CheckShortage(self.Value)",
	Param1Name = "obj",
	HasNegate = true,
}

function Dome:GetFreeBuildableHexes()
	local count = 0

	local center = self:GetPos()
	local angle = self:GetAngle()
	local hex_angle = HexAngleToDirection(angle)
	local q, r = WorldToHex(center)
	local hexes = self:GetBuildableAreaShape()
	local object_hex_grid = self:GetMap().object_hex_grid
	for idx, hex in ipairs(hexes) do
		local hx, hy = hex:xy()
		local x, y = HexRotate(hx, hy, hex_angle)
		if not object_hex_grid:GetBuildingNoDome(q + x, r + y) then
			count = count + 1
		end
	end
	return count
end

DefineClass.ScriptCheckDomeFreeBuildableHexes = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Condition", 
			editor = "choice", default = ">=", items = function (self, prop_meta) return { ">=", "<=", ">", "<", "==", "~=" } end, },
		{ id = "Value", 
			editor = "number", default = 10, },
	},
	EditorView = Untranslated("Dome free buildable hexes <Condition> <Value>"),
	EditorName = "Check dome free buildable hexes",
	EditorSubmenu = "Domes",
	CodeTemplate = "$self.Param1:GetFreeBuildableHexes() $self.Condition $self.Value",
	Param1Name = "obj",
	HasNegate = true,
}

function Dome:GetNearbyObjectsInLabelCount(label)
	local count = 0
	for _, obj in ipairs(self:GetMap().City.labels[label]) do
		if not obj.parent_dome and self:IsBuildingInWorkRange(obj) then
			count = count + 1
		end
	end
	return count
end

DefineClass.ScriptCheckDomeNearbyObjectsInLabel = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Condition", 
			editor = "choice", default = ">=", items = function (self, prop_meta) return { ">=", "<=", ">", "<", "==", "~=" } end, },
		{ id = "Value", 
			editor = "number", default = 10, },
		{ id = "Label",
			editor = "choice", default = "", items = function (self, prop_meta, validate_fn) return AllLabelsComboItems() end, },
	},
	EditorView = Untranslated("Dome nearby objects from label <Label> <Condition> <Value>"),
	EditorName = "Check dome nearby objects",
	EditorSubmenu = "Domes",
	CodeTemplate = "$self.Param1:GetNearbyObjectsInLabelCount(self.Label) $self.Condition $self.Value",
	Param1Name = "obj",
	HasNegate = true,
}

function Dome:GetMaxSpireCount()
	local b, e = self:GetSpotRange("Spire")
	if b < 0 or e < 0 then return 0 end
	return e - b + 1
end

DefineClass.ScriptCheckDomeCanBuildSpire = {
	__parents = { "ScriptCondition", },
	EditorView = Untranslated("Dome has at least one free spire spot"),
	EditorName = "Check dome can build spire",
	EditorSubmenu = "Domes",
	CodeTemplate = "$self.Param1:GetMaxSpireCount() > #$self.Param1.labels.Spire",
	Param1Name = "obj",
	HasNegate = true,
}

