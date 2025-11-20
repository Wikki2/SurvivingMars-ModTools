function FilterByConditionList(conditions, map, objs, context, list)
	for i, obj in ipairs(objs) do
		if EvalConditionList(conditions, map, obj, context) then
			list = list or {}
			list[#list + 1] = obj
		end
	end
	return list
end

function FilterByConditionListInplace(conditions, map, objs, context)
	for i, obj in ripairs(objs) do
		if not EvalConditionList(conditions, map, obj, context) then
			objs[i] = objs[#objs]
			objs[#objs] = nil
		end
	end
end

function AsyncRandomObjByConditionList(conditions, map, objs, context)
	-- !!! rewrite with pseudorandom enumeration
	local list = FilterByConditionList(conditions, map, objs, context)
	if #list > 0 then
		return AsyncRandElement(list)
	end
end

function ExecuteEffectListOnRandomSubset(effects, count, map, objs, context)
	-- !!! this executes first effect on each obj then second effect, etc.
	-- it will be much more efficient to execute all effects on the first obj and so on
	-- investigate whether this side effect is used in practice - the function is used in a few places only
	table.shuffle(objs)
	for _, effect in ipairs(effects) do
		for i = 1, Min(#objs, count) do
			effect:Execute(map, objs[i], context)
		end
	end
end

function GetBuildingEntities(first_element)
	return GetEntitiesFromClass("BuildingEntityClass", "InvisibleObject", first_element)
end

--[[
--returns an array of world positions defining the outline of the building
-- for debug only
function GetShapePointsToWorldPos(obj)
	local shape = table.copy(obj:GetShapePoints())
	local pos = obj:GetPos()
	for i = 1, #shape do
		local offset = point(HexToWorld(shape[i]:xy())):SetZ(0)
		shape[i] = pos + offset
	end
	return shape
end
--]]

function GetCropEntities(first_element)
	return GetEntitiesFromClass("CropEntityClass", first_element)
end
-----------------------------------------------------------------------------------------------------------
function Random(min, max, id, obj1, obj2)
	assert(max < max_int, "You are about to overflow and get a random zero")
	return InteractionRand(max - min + 1, id, obj1, obj2) + min
end

function RandomizePercent(value, percent, step)
	step = step or 1
	percent = percent - (InteractionRand(2 * percent, "randomize_perc") + step / 2) / step * step
	return value + value * percent / 100 
end

--------------------------------------------------- format functions ---------------------------------
function FormatResourceIconSmall(value, resource)
	return T{4835, "<value><resource_icon>", value = value, resource_icon = TLookupTag("<icon_" .. resource .."_small>") } 	
end

local rs = const.ResourceScale

function FormatDuration(hours)
	if hours < const.HoursPerDay then
		return T{4839, "<em><hours>h</em>", hours = hours}
	elseif hours % const.HoursPerDay ~= 0 then
		return T{4840, "<em><sols> Sols, <hours>h</em>", sols = hours / const.HoursPerDay, hours = hours % const.HoursPerDay}
	else
		return T{4841, "<em><sols> Sols</em>", sols = hours / const.HoursPerDay}
	end
end

local ForcedIntegerResources = {
	["Colonist"] = true,
	["Home"] = true,
	["Homeless"] = true,
	["Work"] = true,
	["Unemployed"] = true,
	["Drone"] = true,
	["Rover"] = true,
	["Research"] = true,
	["Tourist"] = true,
	["Prefab"] = true,
}

-- FormatResourceValueMaxResource(context_obj, value ) -> value/const.ResourceScale
-- FormatResourceValueMaxResource(context_obj, value, resource) -> value/const.ResourceScale .. [resource icon]
-- FormatResourceValueMaxResource(context_obj, value, max, resource ) -> value/const.ResourceScale .. "/" .. max/const.ResourceScale .. [resource icon]

local function GetFracWithoutEndingZeros(frac)
	while frac % 10 == 0 do
		frac = frac/10
	end
	return tostring(frac)
end

local function GetFracOfZeroInt(value, resource)
	local frac
	if value<(rs/100) then
		if ResourceNoRoundingDecimalPart[resource] then
			frac = Untranslated("00".. GetFracWithoutEndingZeros(value%rs))
		else
			if value >= rs/200 then
				frac = Untranslated("01")
			end
		end
	elseif value<(rs/10) then
		if ResourceNoRoundingDecimalPart[resource] then
			frac = Untranslated("0".. GetFracWithoutEndingZeros(MulDivRound(value, 100, 10)/10))
		else
			if value >= rs/10 - rs/200 then
				frac = Untranslated("1")
			else
				frac = Untranslated("0".. tostring(value%(rs/100) < rs/200 and value/(rs/100) or value/(rs/100) + 1))
			end
		end
	elseif value<rs and ResourceNoRoundingDecimalPart[resource] then
		frac = Untranslated(GetFracWithoutEndingZeros(value))
	end
	return frac
end

ResourceNoRoundingDecimalPart = {}
function FormatResourceValueMaxResource(context_obj, value, max, resource,  no_icon)
	if not value then return "" end
	
	local value_sign = value ~= 0 and abs(value)/value or 1
	value = abs(value)
	local value_frac = MulDivRound(value, 10, rs) % 10
	local value_int = MulDivRound(value, 10, rs)/10
	
	if not resource then
		-- three arguments or less
		if max then
			resource = max
		end
		max = false
	end
	if resource == "funding" then
		return TFormat.funding(context_obj, value)
	end
	
	local force_integer = ForcedIntegerResources[resource]
	local Tmax, Tresource = "", ""
	
	if max then
		local max_frac = MulDivRound(max, 10, rs) % 10
		if force_integer then
			Tmax  = T{4842, "/<int>", int = max} 
		else
			local max_int = MulDivRound(max, 10, rs)/10
			Tmax  = max_frac == 0 and T{4842, "/<int>", int = max_int} or T{4843, "/<int>.<frac>", int = max_int, frac = max_frac }
		end
	end

	if resource and not no_icon  then
		Tresource = TLookupTag("<icon_" .. resource .. ">")
		if Tresource and Tresource~="" then
			Tresource = " "..Tresource
		end
	end

	local frac 
	if value ~= 0 and value_int == 0 then
		frac = GetFracOfZeroInt(value, resource)
	end
	local Tvalue = force_integer and T{4844, "<int>", int = value} 
		or (value_frac == 0 and not frac) and T{4844, "<int>", int = value_int} 
		or T{4845, "<int>.<frac>", int = value_int, frac = frac or Untranslated(value_frac) } 
	
	if resource == "WasteRock" then			
		local scaled_val = MulDivRound(value, 10, rs)
		if scaled_val>=1000 then
			local frac = GetFracOfZeroInt(scaled_val, resource)
			Tvalue = FormatInt(scaled_val/10, 2)			
		end
		if max then
			local scaled_max = MulDivRound(max, 10, rs)
			if max>=1000 then
				Tmax =  T{4842, "/<int>", int = FormatInt(scaled_max/10, 2)} 
			end
		end
	end	
	if value_sign < 0 then
		Tvalue = T(6981, "-") .. Tvalue
	end
	return Tvalue .. Tmax .. Tresource
end

FormatResource = FormatResourceValueMaxResource

FormattableResources = {}
FormattableResourcesWithoutRP = {}

local function FormatResourceFn(format_id, resource)
	if resource ~= "Research" then
		FormattableResourcesWithoutRP[#FormattableResourcesWithoutRP + 1] = { text = resource, value = format_id }
	end
	FormattableResources[#FormattableResources + 1] = { text = resource, value = format_id }
	TFormat[format_id] = function(context_obj, value, max)
		return FormatResourceValueMaxResource(context_obj, value, max, resource)
	end
end

TFormat.FormatPercent = function(...)
	assert(false, "Obsolete format function. Use 'percent' function instead.")
	return FormatPercent(...)
end	
TFormat.FormatResource = function( ...)
	assert(false, "Obsolete format function. Use specific resource function instead.")
	return FormatResourceValueMaxResource(...)
end	
TFormat.FormatResourceIcon = function(...)
	assert(false, "Obsolete format function. Use specific resource function instead.")
	return FormatResourceValueMaxResource(...)
end

function FormatResourceName(resource)
	local invalid_resource = T(4855, "<red>INVALID RESOURCE</red>")
	if resource and GetResourceInfo(resource) then
		return GetResourceInfo(resource).display_name or invalid_resource
	end	
	return invalid_resource
end

TFormat.FormatDuration = function(context_obj, ...) return FormatDuration(...) end
TFormat.resource = function(context_obj, param1,...)
	if type(param1)=="string" then
		return FormatResourceName(param1)
	else
		return FormatResourceValueMaxResource(context_obj, param1,...)
	end
end
FormatResourceFn("water", "Water")
FormatResourceFn("power", "Power")
FormatResourceFn("air", "Air")
FormatResourceFn("concrete", "Concrete")
FormatResourceFn("metals", "Metals")
FormatResourceFn("metalsDeep", "MetalsDeep")
FormatResourceFn("polymers", "Polymers")
FormatResourceFn("food", "Food")
FormatResourceFn("research", "Research")
FormatResourceFn("drone", "Drone")
FormatResourceFn("rover", "Rover")
FormatResourceFn("colonist", "Colonist")
FormatResourceFn("tourist", "Tourist")
FormatResourceFn("home", "Home")
FormatResourceFn("homeless", "Homeless")
FormatResourceFn("work", "Work")
FormatResourceFn("unemployed", "Unemployed")
FormatResourceFn("fuel", "Fuel")
FormatResourceFn("electronics", "Electronics")
FormatResourceFn("machineparts", "MachineParts")
FormatResourceFn("preciousmetals", "PreciousMetals")
FormatResourceFn("preciousminerals", "PreciousMinerals")
FormatResourceFn("preciousmineralsDeep", "PreciousMineralsDeep")
FormatResourceFn("seeds", "Seeds")
FormatResourceFn("wasterock", "WasteRock")
FormatResourceFn("shuttle", "Shuttle")
FormatResourceFn("blackcube", "BlackCube")
FormatResourceFn("mysteryresource", "MysteryResource")
FormatResourceFn("prefab", "Prefab")
FormatResourceFn("recon", "Recon")

TFormat.FormatResourceName = function(...)
	assert(false, "Obsolete format function. Use 'resource' function instead.")
	return TFormat.resource(...)
end	

TFormat.Sol = function() return UIColony and UIColony.day or 0 end
TFormat.ColonistName = function(context_obj, x) 
	if not x or not IsKindOf(x, "Colonist") then
		printf("Invalid argument supplied to ColonistName(): %s", tostring(x))
		return ""
	end
	return x:GetDisplayName()
end
TFormat.ResearchPoints = function(context_obj, points)
	return T{4856, "<em><points></em><icon_Research>", points = points}
end

TFormat.ResearchPointsNoColor = function(context_obj, points)
	return Untranslated(points).." "..TLookupTag("<icon_Research>")
end

TFormat.time = function(context_obj, time)
	local hours = (time or 0) / const.HourDuration
	local remainder = hours % 1
	if remainder > 0 and const.HourFractions > 0 then
		local hoursPrecision = 10 ^ const.HourFractions
		local hoursMul = hours * hoursPrecision
		hoursMul = floatfloor(hoursMul)
		hours = DivAsFloats(hoursMul, hoursPrecision)
	end
	return FormatDuration(hours)
end
TFormat.timeH = function(context_obj, hours)
	return FormatDuration(hours or 0)
end
TFormat.TraitName = function(context_obj,x)
	if not x then return "" end
	local trait = TraitPresets[x]
	if not trait then return "" end
	return trait.display_name
end

TFormat.funding = function(context_obj,x, no_style, no_scale)
	local div, suffix
	if not x then return "" end
	if type(x) ~= "number" then return "" end
	if no_scale then
		x = x * 1000000
	end
	
	if x < 1000 then
		if no_style then
			return T{367068130301, "$<integer>", integer = x}
		else
			return T{4857, "<em>$<integer></em>", integer = x}
		end
	elseif x < 1000*1000 then
		div = 1000
		suffix = T(4858, "k")
	else
		div = 1000*1000
		suffix = T(6983, "M")
	end
	
	
	local integer = x / div
	local fractional = string.format("%01d", (x % div) / (div / 10))
	if fractional == "0" or fractional == "00" then
		if no_style then
			return T{945230004257, "$<integer> <suffix>", integer = integer, suffix = suffix}
		else
			return T{4859, "<em>$<integer> <suffix></em>", integer = integer, suffix = suffix}
		end
	else
		if no_style then
			return T{898925516497, "$<integer>.<fractional> <suffix>", integer = integer, fractional = Untranslated(fractional), suffix = suffix}	
		else
			return T{4860, "<em>$<integer>.<fractional> <suffix></em>", integer = integer, fractional = Untranslated(fractional), suffix = suffix}
		end
	end
end

TFormat.FormatFunding = function(...)
	assert(false, "Obsolete format function. Use 'funding' function instead.")
	return TFormat.funding(...)
end

TFormat.new_in = function(context_obj, version)
	local new_features_update = config.NewFeaturesUpdate
	if new_features_update and new_features_update == version then
		return DisplayPreset.NewFeatureTag
	end
	return ""
end

------------------------------------------------------------------------------------------
ConstructionStages = {
	{ value = 1, text = Untranslated("First") },
	{ value = 2, text = Untranslated("Second") },
}

function DepositResourcesCombo()
	local result = table.icopy(DepositResources)
	for i=1,#result do
		local resource = result[i]
		result[i] = { text = table.find_value(ResourceDescription, "name", resource).display_name, value = resource }
	end
	table.insert(result, 1, { text = "All resources", value = "all" })
	return result
end

function ConstructionResourcesCombo()
	local result = table.icopy(ConstructionResourceList)
	for i=1,#result do
		local resource = result[i]
		result[i] = { text = table.find_value(ResourceDescription, "name", resource).display_name, value = resource }
	end
	table.insert(result, 1, { text = "All resources", value = "all" })
	return result
end

function AllResourcesCombo() --construction resources, food, grid, funding, RP
	local result = table.icopy(ResourcesDropDownListItems)
	table.remove_entry(result, "value", "Water")
	result[#result + 1] = { text = T(4806, "Water Production"), value =  "Water"}
	result[#result + 1] = { text = T(5558, "Air Production"), value =  "Air"}
	result[#result + 1] = { text = T(936, "Power Production"), value =  "Power"}
	result[#result + 1] = { text = T(33, "Stored Water"), value =  "StoredWater"}
	result[#result + 1] = { text = T(1074, "Stored Air"), value =  "StoredAir"}
	result[#result + 1] = { text = T(945, "Stored Power"), value =  "StoredPower"}
	return result
end

function BuildingsCombo(first_entry)
	local duplicates = {}
	local items = {}
	for id, template in pairs(BuildingTemplates) do
		local name = template.display_name
		local duplicated = IsT(name) and duplicates[name[2]] or name
		if duplicated then
			name = IsT(name) and (name .. Untranslated("_") .. Untranslated(id)) or (name .. "_" .. id)
			assert(not duplicates[name])
		end
		duplicates[name] = true
		items[#items + 1] = {value = id, text = name}
	end
	TSort(items, "text")
	table.insert(items, 1, first_entry or {value = "", text = ""})
	return items
end

function PrefabsCombo(first_entry)
	local items =  BuildingsCombo(first_entry)
	table.insert(items, 2, {value = "DronePrefab", text = T(11189, "Drone Prefab")})
	return items
end

function TechCombo()
	local items = {}
	for id, tech in pairs(TechDef) do
		items[#items + 1] = {value = id, text = tech.display_name}
	end
	TSort(items, "text")
	table.insert(items, 1, {value = "", text = ""})
	return items
end

function ResearchFieldsCombo(additional)
	return function()
		local fields = table.keys(TechFields)
		table.sort(fields)
		table.insert(fields, 1, "All Fields")
		if type(additional) == "string" then table.insert(fields, 1, additional) end
		table.insert(fields, 1, "")
		return fields
	end
end

function ResearchTechsCombo(object)
	local techs = { { value = "", text = "" } }
	if not object:HasMember("Field") or not TechFields[object.Field] then
		return techs
	end
	--gather techs
	local defs = Presets.TechPreset[object.Field] or ""
	for i=1,#defs do
		techs[#techs+1] = { value = defs[i].id, text = defs[i].display_name }
	end
	return techs
end

function TraitsCombo(category, traitsonly)
	local nonerare, rare = GetCompatibleTraits({}, {}, {}, category)
	local traits = {{value = "", text = ""}}
	for i=1,#nonerare do
		local trait = TraitPresets[nonerare[i]]
		local name = trait.id
		if not traitsonly or not const.ColonistSpecialization[name] then
			if IsTraitAvailable(trait) then
				traits[#traits+1] = { value = trait.id, text = trait.display_name }
			end
		end
	end
	for i=1,#rare do
		local trait = TraitPresets[rare[i]]
		if IsTraitAvailable(trait) then
			traits[#traits+1] = { value = trait.id, text = trait.display_name }
		end
	end
	return traits
end

function PositiveTraitsCombo()
	return TraitsCombo("Positive")
end

function BuildingTraitsCombo(object, TraitsList)
	object = object or empty_table
	local trait_presets = TraitPresets
	local traits = {}
	for _, trait_id in ipairs(TraitsList) do
		if trait_presets[trait_id] then
			if IsTraitAvailable(trait_id) then
				traits[#traits + 1 ]={value = trait_id, text = trait_presets[trait_id].display_name}
			end
		else
			print("once", "Invalid trait  in ", object.class, "-", trait_id)
		end
	end
	return traits
end

function NegativeTraitsCombo()
	return TraitsCombo("Negative")
end

function BaseTraitsCombo(add_empty)
	local traits = TraitsCombo("Positive")
	table.iappend(traits, TraitsCombo("Negative"))
	table.iappend(traits, TraitsCombo("other"))
	traits = table.ifilter(traits, function(idx, t) 
		local trait = TraitPresets[t.value] 
		return trait and t.value ~= "" and trait.auto and not g_HiddenTraitsDefault[t.value] 
	end)
	
	if add_empty then
		table.insert(traits, 1, {text = T(6761, "None"), value = ""})
	end
	
	return traits
end

function SponsorGoalsCombo()
	return table.keys2(SponsorGoalsMap, true, "")
end

function RewardsCombo()
	return table.keys2(RewardsMap, true, "")
end

function ModifiablePropsCombo()
	return ModifiablePropsComboItems
end

function DomeSkinsPresetsCombo()
	local skins = table.get_unique(table.map(Presets.DomeSkins.Default, "preset"))
	table.insert(skins, 1, "")
	return skins
end

function PickVolunteer(crew)
	local cowards = table.copy(crew)
	local volunteer = table.interaction_rand(cowards, "PickVolunteer")
	table.remove_value(cowards, volunteer)
	return volunteer, cowards
end

function PickTwoVolunteers(crew)
	local cowards = table.copy(crew)
	local volunteer1 = table.interaction_rand(cowards, "PickVolunteer")
	table.remove_value(cowards, volunteer1)
	local volunteer2 = table.interaction_rand(cowards, "PickVolunteer")
	table.remove_value(cowards, volunteer2)
	return volunteer1, volunteer2, cowards
end

function GetAvailableResidencesTotal()
	local sum = 0
	for i, city in ipairs(Cities) do
		sum = sum + GetAvailableResidences(city)
	end
	return sum
end 

function GetAvailableResidences(city)
	local city = city or MainCity
	local sum = 0
	local communities = city.labels.Community or empty_table
	for i = 1, #communities do
		local communitiy = communities[i]
		if communitiy.ui_working then
			sum = sum + Max(0, communitiy:GetFreeLivingSpace())
		end	
	end	
	return sum
end 

function GetDomesInWalkableDistance(city, pos, exclude, no_elevators)
	local city = city or MainCity
	exclude = exclude or empty_table
	local domes, dome_dist = {}, {}
	if pos == InvalidPos() then
		assert(false, "Searching around an invalid pos!")
		return domes
	end
	local safety_dome, safety_dist = nil, max_int
	for _, community in ipairs(city.labels.Community) do
		if not rawget(exclude, community) and community:CanVisit() then
			local is_walking, dist = IsInWalkingDist(pos, community)
			if dist then
				if safety_dist > dist then
					safety_dome = community
					safety_dist = dist
				end
				if is_walking and community.accept_colonists and community.ui_working and community:HasLifeSupport() then
					dome_dist[community] = dist
					domes[#domes + 1] = community
				end
			end
		end
	end
	for _, elevator in ipairs(not no_elevators and city.labels.Elevator) do
		local is_walking, dist = IsInWalkingDist(pos, elevator)
		if is_walking and dist and elevator.working and elevator.other then
			local elevator_domes, elevator_safety_dome, elevator_dome_dist = GetDomesInWalkableDistance(elevator.other.city, elevator.other:GetPos(), exclude, true)
			for _, dome in ipairs(elevator_domes) do
				if elevator_dome_dist[dome] then
					if not dome_dist[dome] then -- not seen
						domes[#domes + 1] = dome
					end
					dome_dist[dome] = Min(dome_dist[dome], dist + elevator_dome_dist[dome])
				end
			end
			safety_dome = safety_dome or elevator_safety_dome
		end
	end
	table.sortby(domes, dome_dist)
	
	local map = city:GetMap()
	map:MapForEach(pos, "hex", g_Consts.DefaultOutsideWorkplacesRadius + 50, "Station", function(station)
		if station:CanAcceptColonists() and IsInWalkingDist(station, pos) then
			station:ForEachReachableStation(const.trfPassengerTransport, function(s, transport_mode, domes)
				if s:CanColonistsFromDifferentDomesWorkServiceTrainHere() then
					for _, d in ipairs(s.labels.Dome) do
						table.insert_unique(domes, d)
					end
				end
			end, domes)
		end
	end)
	
	return domes, safety_dome, dome_dist
end

-- domes are ordered by distance, the first one to match is the best
function ChooseDome(traits, domes, safety_dome)
	local best_dome = safety_dome
	local best_eval = -1
	for _, dome in ipairs(domes) do
		local eval = dome:GetScoreFor(traits)
		if best_eval < eval then
			local has_space = dome:HasFreeLivingSpaceFor(traits)
			if has_space then
				best_dome = dome
				best_eval = eval
			end
		end
	end
	return best_dome
end

function GetFreeWorkplacesAround(dome)
	local sum_ui_on = 0
	local sum_ui_off = 0
	for _, b in ipairs(dome.labels.Workplace) do
		if not b.destroyed and not b.demolishing then
			if b.ui_working then
				sum_ui_on = sum_ui_on + b:GetFreeWorkSlots()
			end
			sum_ui_off = sum_ui_off + b:GetClosedSlots()
		end   
	end
	return sum_ui_on, sum_ui_off
end

function GetFreeWorkplaces(city, specialization)
	specialization = specialization or false
	local workplaces = city.labels.Workplace or empty_table
	local sum_ui_on = 0
	local sum_ui_off = 0
	for i=1,#workplaces do
		local b = workplaces[i]
		local specialized = not specialization or b.specialist == specialization
		if specialized and (not b.destroyed and not b.demolishing) then
			if b.ui_working then
				sum_ui_on = sum_ui_on + b:GetFreeWorkSlots()
			end
			sum_ui_off = sum_ui_off + b:GetClosedSlots()
		end
	end
	return sum_ui_on, sum_ui_off
end

function GetFreeLivingSpace(city)
	local free = 0
	for _, home in ipairs(city.labels.Residence) do
		if not home.destroyed then
			free = free + home:GetFreeSpace()
		end
	end
	return free
end

function GatherFreeLivingSpaces(residences)
	assert(residences)
	local free_inclusive = 0
	local free_exclusive = 0
	local free_traits = {}

	for _, home in ipairs(residences) do
		if not home.destroyed then
			local free_space = home:GetFreeSpace()
			free_inclusive = free_inclusive + free_space

			if home.children_only then
				local trait_base = free_traits.Child or 0
				free_traits.Child = trait_base + free_space
			elseif home.exclusive_trait then
				local trait_base = free_traits[home.exclusive_trait] or 0
				free_traits[home.exclusive_trait] = trait_base + free_space
			else
				free_exclusive = free_exclusive + free_space
			end
		end
	end

	return { inclusive = free_inclusive, exclusive = free_exclusive, traits = free_traits }
end

-- "<on_off(IsResourceAvailable(res))>"
TFormat.on_off = function (context_obj, var)
	return (var and var ~= "") and T(6772, "<green>ON</green>") or T(6771, "<red>OFF</red>")
end

TFormat.is_sponsor = function (context_obj, sponsor_name)
	return GetMissionSponsor().id == sponsor_name
end

TFormat.is_commander = function (context_obj, commander_profile)
	return GetCommanderProfile().id == commander_profile
end

TFormat.rule = function (context_obj, rule)
	return IsGameRuleActive(rule)
end

TFormat.EasyMaintenanceText = function (context_obj, add)
	return T{10557, "<if(rule('EasyMaintenance'))><add><newline><em>Easy Maintenance</em> - malfunctions are suppressed.</if>", add = add and Untranslated("<newline>") or ""}
end

TFormat.modifier_percent = function(obj, prop, id)
	local percent = 0
	local mods = (obj and obj.modifications or empty_table)[prop] or empty_table
	for _, mod in ipairs(mods) do
		if id and string.starts_with(mod.id or "", id) then
			percent = percent + mod.percent
		end
	end
	return Untranslated(string.format("%s%%", tostring(percent)))
end

TFormat.modifier_amount = function(obj, prop, id)
	local amount = 0
	local mods = (obj and obj.modifications or empty_table)[prop] or empty_table
	for _, mod in ipairs(mods) do
		if id and string.starts_with(mod.id or "", id) then
			amount = amount + mod.amount
		end
	end
	return Untranslated(string.format("%s", tostring(amount)))
end

function EdgeAnimation(bReverse, ctrl, offsetx, offsety, time)
	ctrl:AddInterpolation{
		id = "move",
		type = const.intRect,
		duration = time or const.InterfaceAnimDuration,
		originalRect = box1000,
		targetRect = Offset(box1000, offsetx or 0, offsety or 0),
		flags = bReverse and const.intfInverse or nil,
		autoremove = true,
		easing = bReverse and "Sin out" or "Sin in",
	}
end

function AddEmpty(list, empty)
	local items = table.icopy(list)
	table.insert(items, 1, empty or "")
	return items
end

function GetAverageStat(colonists, stat)
	local list = colonists or empty_table
	local sum = 0
	local count = 0
	for _, colonist in ipairs(list) do
		if stat ~= "Satisfaction" or (stat == "Satisfaction" and colonist.traits.Tourist) then
			sum = sum + colonist:GetStat(stat)
			count = count + 1
		end
	end
	return count > 0 and Min(100000, sum / count) or 0
end

---------------nested_list classes--------------
DefineClass.ResourceAmount = {
	__parents = { "PropertyObject", },
	properties = {
		{ id = "resource", name = "Resource", editor = "choice", default = false, items =  function (self) return AllResourcesCombo() end,},
		{ id = "amount", name = "Amount", editor = "number", default = false, scale = const.ResourceScale},
	},
}

function ResourceAmount:GetEditorView() 
	if not self.resource then
		return self.EditorView
	end
	return self.amount and (self.amount/const.ResourceScale)..Untranslated(" <resource>") or Untranslated("<resource>")
end

function ResourceAmount:GetText() 
	if not self.resource or not self.amount or self.amount<=0 then 
		return ""
	end
	
	if self.resource=="Funding" then
		return T{11086, "<funding(amount)>", amount = self.amount} 	
	else
		return T{722, "<resource(amount,res)>", amount = self.amount, res=self.resource} 
	end
end

function GetResourceTranslation(resource)
	local description = table.find_value(ResourceDescription, "name", resource)
	return description.display_name
end

TFormat.has_researched = function (context_obj, tech_id)
	return UIColony:IsTechResearched(tech_id)
end

TFormat.has_prefabs = function (context_obj, template_id, min_count)
	return UICity:GetPrefabs(template_id) >= (min_count or 1)
end

TFormat.display_name = TFormat.name

function IsMoveInteractionMode(interaction_mode)
	return interaction_mode == false or interaction_mode == "default" or interaction_mode == "move"
end

function color_tags(amount)
	if amount>0 then
		return TLookupTag("<green>"),TLookupTag("</green>")
	else
		return TLookupTag("<red>"), TLookupTag("</red>")
	end
end

function OnMsg.GatherAllLabels(labels)
	for _, label in ipairs(PresetsCombo("Label")()) do
		labels[label] = true
	end
end

function AttachUIModesCombo()
	local modes = {}
	ClassDescendants("InterfaceModeDialog", function(name, class, modes) -- backward compatibility
		table.insert_unique(modes, class.attach_ui_mode)
	end, modes)
	ClassDescendants("UIModeDialog", function(name, class, modes)
		table.insert_unique(modes, class.attach_ui_mode)
	end, modes)
	table.insert(modes, 1, "Any") -- visible in any mode
	return modes
end

OnMsg.InGameInterfaceCreated = InitObjectsUIAttachDialog

DefineClass.AutoFitText = {
	__parents = { "XText" },
	WordWrap = false,
	properties = {
		{ id = "SafeSpace", editor = "number", default = 0 }
	}
}

function AutoFitText:UpdateMeasure(...)
	self.scale = self.parent.scale
	return XText.UpdateMeasure(self, ...)
end

function AutoFitText:Measure(max_width, max_height)
	self.scale = self.parent.scale
	self.content_measure_width = max_width
	self.content_measure_height = max_height
	
	if self.WordWrap then
		self:UpdateDrawCache(max_width, max_height, true)
	else
		self:UpdateDrawCache(9999999, max_height, true)
	end
	
	local scaleDiff = 1000
	local sizeNeeded = self.text_width + ScaleXY(self.scale, self.SafeSpace)
	local height = Clamp(self.text_height, self.font_height, max_height)
	local redoMeasure = false
	if sizeNeeded > max_width then
		scaleDiff = MulDivRound(max_width, 1000, sizeNeeded)
		redoMeasure = self.HAlign == "center" or self.HAlign == "right"
	end
	self.ScaleModifier = point(scaleDiff, scaleDiff)
	self.scale = point(ScaleXY(self.parent.scale, self.ScaleModifier:xy()))
	if redoMeasure then self:UpdateDrawCache(max_width, max_height, true) end
	return self.text_width, height
end