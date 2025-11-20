UndefineClass("Discoveries")
DefineClass.Discoveries = {
	recon_progress = 0,

	groups = {
		{ name = "Asteroid", weight = 20 },
		{ name = "Event", weight = 20 },
		{ name = "Generic", weight = 60 },
	},
	no_asteroids_groups = {
		{ name = "Asteroid", weight = 60 },
		{ name = "Event", weight = 5 },
		{ name = "Generic", weight = 35 },
	},

	discoveries_made = false,
}

-- Message required for ReconDiscoveries, but triggered directly, not using this msg
DefineStoryBitTrigger("ReconDiscovery", "ReconDiscovery")

function Discoveries:AddReconPoints(recon_points)
	if recon_points <= 0 then
		return
	end
	
	self.recon_progress = self.recon_progress + recon_points
	
	if self.recon_progress >= 100 * const.ReconPointsScale then
		self.recon_progress = self.recon_progress - 100 * const.ReconPointsScale

		self:OnDiscoveryCompleted()
	end
end

function Discoveries:OnDiscoveryCompleted(force_group, require_mini_mystery, force_unlock)
	local discovery_preset = self:PickRandomDiscoveryPreset(force_group, require_mini_mystery)
	if not discovery_preset then 
		print("No new discovery made")
		return
	end

	self.discoveries_made = self.discoveries_made or {}
	self.discoveries_made[discovery_preset.id] = (self.discoveries_made[discovery_preset.id] or 0) + 1

	if IsKindOf(discovery_preset, "DiscoveryAsteroidPreset") then
		local asteroids = self
		asteroids:SpawnAsteroid(discovery_preset, force_unlock)
	elseif IsKindOf(discovery_preset, "DiscoveryEventPreset") then
		ForceActivateStoryBit(discovery_preset.StoryBit, MainMap)
	else
		AddOnScreenNotification("ReconCenterDiscoveryGeneric", false, {title = discovery_preset.title, description = discovery_preset.description, override_id = discovery_preset.id}, false, MainMap)
		UIColony:AddResearchPoints(1000)
	end
end

function Discoveries:SelectDiscoveriesCriteria()
	local asteroids = self
	local num_asteroids = asteroids:GetNumAsteroids()
	local candidates = num_asteroids <= 0 and self.no_asteroids_groups or self.groups
	
	if num_asteroids >= g_Consts.MaxAsteroids then
		candidates = table.ifilter(candidates, function(_,group) return group.name ~= "Asteroid" end)
	end
	
	return candidates
end

local unique_discovery_groups = { Event = true }

function Discoveries:GetDiscoveryGroupCandidates(group_name, require_mini_mystery)
	local candidates = empty_table
	if group_name == "Asteroid" then
		local asteroids = self
		local num_asteroids = asteroids:GetNumAsteroids()
		if num_asteroids < g_Consts.MaxAsteroids then
			candidates = self:FilterPresets(Presets.DiscoveryAsteroidPreset.Default, require_mini_mystery)
		end
	else
		candidates = Presets["Discovery" .. group_name .. "Preset"].Default
	end

	if unique_discovery_groups[group_name] and self.discoveries_made and table.count(self.discoveries_made) > 0 then
		candidates = table.ifilter(candidates, function(_,group) return not self.discoveries_made[group.id] end)
	end
	
	return candidates
end

local function RandomDiscoveryGroupName(groups)
	local group = table.weighted_rand(groups, "weight")
	return group and group.name
end

function Discoveries:PickRandomDiscoveryPreset(force_group, require_mini_mystery)
	local candidates = empty_table

	local group_name = force_group
	if group_name then
		candidates = self:GetDiscoveryGroupCandidates(group_name, require_mini_mystery)
	else
		local groups = self:SelectDiscoveriesCriteria()
		group_name = RandomDiscoveryGroupName(groups)
		while #candidates == 0 and group_name do
			candidates = self:GetDiscoveryGroupCandidates(group_name, require_mini_mystery)
			if #candidates == 0 then
				groups = table.ifilter(groups, function(_,group) return group.name ~= group_name end)
				group_name = RandomDiscoveryGroupName(groups)
			end
		end
	end

	return table.weighted_rand(candidates, "weight")
end

function Discoveries:ShowAsteroidPopupNotification(asteroid)
	CreateRealTimeThread(function()
		local params = {
			title = asteroid.title,
			text = asteroid.description,
			choice2 = T{13611, "Detailed Scan (Costs: <resource(amount, resource)> stored in Recon Centers)", amount = g_Consts.DiscoveryScanCost, resource = "Electronics"},
			disabled = { false, not self:CanPerformDetailedScan(), false },
		}
		
		local res = WaitPopupNotification("ReconCenterDiscoveryAsteroid", params, false)
		if res == 1 then
			MarsScreenMapParams.latitude = asteroid.poi.latitude
			MarsScreenMapParams.longitude = asteroid.poi.longitude
			OpenPlanetaryView()
		elseif res == 2 then
			if self:CanPerformDetailedScan() then
				self:PerformDetailedScan(asteroid)
			end
		end
	end)
end

function Discoveries:CanPerformDetailedScan()
	local resources_available = 0
	local buildings = MainCity.labels["ReconCenter"] or empty_table
	for _, building in ipairs(buildings) do
		resources_available = resources_available + building:GetStoredResourceCount()
	end
	return resources_available >= g_Consts.DiscoveryScanCost
end

function Discoveries:PerformDetailedScan(asteroid)
	local remaining_costs = g_Consts.DiscoveryScanCost
	local buildings = MainCity.labels["ReconCenter"] or empty_table
	for _, building in ipairs(buildings) do
		if remaining_costs == 0 then break end
		local applied_costs = building:ApplyScanResourceCost(remaining_costs)
		remaining_costs = remaining_costs - applied_costs
	end
	
	asteroid.scanned = true
end

function OnMsg.SpawnedAsteroid(asteroid)
	UIColony:ShowAsteroidPopupNotification(asteroid)
end