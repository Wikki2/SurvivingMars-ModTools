DefineClass.AsteroidPoI = {
	__parents = {"MarsScreenPointOfInterest"},
	id = "AsteroidPoI",
	spot_type = "asteroid",
	rocket = false,
}

function AsteroidPoI:AdjustFlightTime()
	-- affected by modifiers
	self.expedition_time = g_Consts.TravelTimeMarsAsteroid
end

function SpawnAsteroidPoI(city, asteroid)
	local lat, long = GenerateMarsScreenPoI("asteroid")
	local poi = AsteroidPoI:new{
		longitude    = long,
		latitude     = lat,
		is_orbital   = true,
		asteroid     = asteroid,
		display_name = asteroid.title,
		description  = asteroid.description,

		-- NOTE: asteroid is actually a MapDescriptor!
		map = asteroid,
		id = asteroid.map_name,
		left_away = false,
	}
	poi:AdjustFlightTime()
	asteroid.poi = poi

	return poi
end

function UpdateAsteroidPOIsFlightTimes()
	for _, spot in ipairs(MarsScreenLandingSpots) do
		if IsKindOf(spot, "AsteroidPoI") then
			spot:AdjustFlightTime()
		end
	end
end

local function GetScannedResourceCountAmount(resource_info_entry, deep_deposits)
	local subsurface_deposits = 0
	local resources = resource_info_entry.surf.total_volume or resource_info_entry.surf.volume.from

	local deposit_depth = deep_deposits and const.DepositDeepestLayer or 1

	for k=1,deposit_depth do
		local sub = resource_info_entry.subs[k]
		if sub.count > 0 then
			if sub.total_volume then
				resources = resources + sub.total_volume
			else
				resources = resources + sub.volume.from
			end
			subsurface_deposits = subsurface_deposits + sub.count
		end
	end
	
	for _, terr in ipairs(resource_info_entry.terr) do
		if terr.total_volume then
			resources = resources + terr.total_volume
		else
			resources = resources + terr.volume.from
		end
	end

	return subsurface_deposits, resources
end

function AsteroidPoI:GetMapResourceInformation()
	assert(self.map)
	local map_res_info = self.map.mapdata.res_info
	local results = {}
	local deep_deposits = UIColony:IsTechResearched("DeepAsteroidMining")

	for key, value in pairs(map_res_info) do
		local count, amount = GetScannedResourceCountAmount(value, deep_deposits)
		table.insert(results, { id = key, amount = amount * const.ResourceScale, deposits = count } )
	end
	return results
end
