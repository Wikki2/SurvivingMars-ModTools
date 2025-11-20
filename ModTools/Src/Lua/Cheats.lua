function CheatsEnabled()
	return Platform.cheats
end

function CheatMapExplore(status)
	if #UICity.MapSectors == 0 then
		return
	end
	CurrentMap:SuspendPassEdits("CheatMapExplore")
	if status == "scan queued" then
		while #UICity.ExplorationQueue > 0 do
			local sector = UICity.ExplorationQueue[1]
			sector.scan_progress = sector.scan_progress + sector.scan_time
			UICity:ExplorationTick()
		end
	else
		for x = 1, const.SectorCount do
			for y = 1, const.SectorCount do
				UICity.MapSectors[x][y]:Scan(status)
			end
		end
	end
	CurrentMap:ResumePassEdits("CheatMapExplore")
end

function CheatSpawnPlanetaryAnomalies()
	local lat, long
	for i = 1, 20 do
		lat, long = GenerateMarsScreenPoI("anomaly")
		local obj = PlaceObjectIn("PlanetaryAnomaly", MainMap, {
			display_name = T(11234, "Planetary Anomaly"),
			longitude = long,
			latitude = lat,            
		})
	end
end

function CheatBatchSpawnPlanetaryAnomalies()
	UIColony.planetary_anomalies:BatchSpawnPlanetaryAnomalies()
end

local function GetCameraLookAtPassable()
	local _, lookat = GetCamera()
	return CurrentMap:IsPassable(lookat) and lookat or GetRandomPassableAroundOnMap(CurrentMap, lookat, 100 * guim)
end

function CheatDustDevil(major, setting)
	local pos = GetCameraLookAtPassable()
	if pos then
		setting = setting or CurrentMap.mapdata.MapSettings_DustDevils
		local data = Presets.MapSettings.DustDevils
		local descr = setting ~= "disabled" and data[setting] or data["DustDevils_VeryLow"]
		local devil = GenerateDustDevilIn(pos, CurrentMap, descr, nil, major)
		if devil then
			devil:Start()
		end
	else
		print("No passable point around camera look at")
	end
end

function CheatMeteors(meteors_type, setting, pos)
	pos = pos or GetCameraLookAtPassable()
	if pos then
		setting = setting or CurrentMap.mapdata.MapSettings_Meteor
		local data = Presets.MapSettings.Meteor
		local descr = setting ~= "disabled" and data[setting] or data["Meteor_VeryLow"]
		CreateGameTimeThread(function()
			MeteorsDisaster(descr, meteors_type, pos)
		end)
	end
end

function CheatStopDisaster()
	Msg("CheatStopDisaster")
end

function CheatResearchAll()
	if not UIColony then return end
	for field_id, list in sorted_pairs(UIColony.tech_field) do
		local discoverable = TechFields[field_id].discoverable
		for i=1,#list do
			local tech_id = list[i]
			if discoverable or UIColony:IsTechDiscovered(tech_id) then
				UIColony:SetTechResearched(tech_id)
			end
		end
	end
end

function CheatResearchCurrent()
	if not UIColony then return end
	UIColony:SetTechResearched(false, "notify")
end

function CheatCompleteAllWiresAndPipes(list)
	CurrentMap:SuspendTerrainInvalidations("cheat_wires_and_pipes")
	CurrentMap:MapForEach("map", "ConstructionGroupLeader",
		function(obj)
			if obj.building_class ~= "LifeSupportGridElement" and
				obj.building_class ~= "ElectricityGridElement"
			then
				return
			end
			obj:Complete("quick_build")
		end)
	CurrentMap:ResumeTerrainInvalidations("cheat_wires_and_pipes")
end

local function CompleteBuildConstructionSite(site)
	if not GameInitThreads[site] and (not site.construction_group or site.construction_group[1] == site) then
		site:Complete("quick_build")
	end
end
function CheatCompleteAllConstructions()
	if not CurrentMap then return end

	CurrentMap:SuspendTerrainInvalidations("cheat_all_constructions")
	CheatCompleteAllWiresAndPipes()
	--Repeat the whole procedure twice to make sure
	--buildings with second stages (domes) are completed
	for i=1,2 do
		CurrentMap:MapForEach("map", "ConstructionSite", CompleteBuildConstructionSite)
	end
	CurrentMap:ResumeTerrainInvalidations("cheat_all_constructions")
end

local l_add_funding = 500000000
function CheatAddFunding(funding)
	if UIColony then
		UIColony.funds:ChangeFunding(funding or l_add_funding)
	end
end

function CheatChangeMap(map)
	if CheatsEnabled() then
		CreateRealTimeThread(function()
			CloseAllDialogs()
			--wait for paradox account wizard to open the pregame menu
			Sleep(1)
			CloseMenuDialogs()
			ChangeCurrentMapSlot(1)
			DeveloperChangeMap(map)
			LocalStorage.last_map = map
			SaveLocalStorage()
		end)
	end
end

function CheatUnlockAllTech()
	if not UIColony then return end
	for field_id, list in sorted_pairs(UIColony.tech_field) do
		if TechFields[field_id].discoverable then
			for i=1,#list do
				UIColony:SetTechDiscovered(list[i])
			end
		end
	end
end

function CheatUnlockAllBuildings()
	for _, template in pairs(BuildingTemplates) do
		local category = template.build_category
		if category and not BuildMenuPrerequisiteOverrides[category] then
			BuildMenuPrerequisiteOverrides[category] = true
		end
	end
	if g_Tutorial then
		g_Tutorial.BuildMenuWhitelist = setmetatable({}, { __index = return_true })
		g_Tutorial.ConstructionTarget = nil
	end
	g_UnlockedMenuAfterLanding = true
end

function CheatToggleAllShifts()
	local blds = UICity.labels.ShiftsBuilding
	if #blds == 0 then return end
	local open = blds[1]:IsClosedShift(1)
	for i, bld in ipairs(blds) do
		for k = 1,bld.max_shifts do
			if open then
				bld:OpenShift(k)
			else
				bld:CloseShift(k)
			end
		end
	end
	if open then
		CheatUpdateAllWorkplaces()
	end
end

function CheatUpdateAllWorkplaces()
	UpdateWorkplaces(UICity.labels.Colonist)
end

function CheatClearForcedWorkplaces()
	for i, col in ipairs(UICity and UICity.labels.Colonist) do
		col.user_forced_workplace = nil
	end
end

function CheatRandomColonistData(city, age_trait, backstory)
	age_trait = age_trait or table.rand(const.ColonistAges)
	return GenerateColonistData(city, age_trait, backstory)
end

function CheatSpawnNColonists(n, age_trait, backstory)
	local city = UICity
	if IsKindOf(SelectedObj,"Dome") then
		for i=1, n do
			local colonist_table = CheatRandomColonistData(city, age_trait, backstory)
			SelectedObj:SpawnColonist(colonist_table)
		end
	else
		local domes = city.labels.Dome
		if #domes>0 then
			while n>0 do
				for _, dome in ipairs(domes) do
					if n>0 then
						local colonist_table = CheatRandomColonistData(city, age_trait, backstory)
						dome:SpawnColonist(colonist_table)
						n = n - 1
					else 
						break
					end
				end
			end
		else--no domes
			local w,h  = CurrentMap:GetMapSize()
			local center = CurrentMap:GetPassablePointNearby(point(w/2, h/2), Colonist.pfclass)
			if not center then
				return
			end
			for i=1, n do
				local colonist_table = CheatRandomColonistData(city, age_trait, backstory)
				local colonist = Colonist:new(colonist_table, CurrentMap)
				local pos = GetRandomPassableAroundOnMap(CurrentMap, center, w/2*guim, 2*guim)
				colonist:SetPos(pos or center)
				colonist:SetOutside(true)
				Msg("ColonistBorn", colonist)	
			end
		end
	end
end

function CheatUnlockBreakthroughs()
	local anomalies = 0
	local function reveal(anomaly)
		if not IsValid(anomaly) or anomaly.tech_action ~= "breakthrough" then return end
		anomaly:SetRevealed(true)
		anomaly:ScanCompleted(false)
		DoneObject(anomaly)
		anomalies = anomalies + 1
	end
	AllMapsForEach("map", "SubsurfaceAnomalyMarker", function(marker)
			reveal(marker:PlaceDeposit())
			DoneObject(marker)
		end)
	AllMapsForEach("map", "SubsurfaceAnomaly", reveal)
	print(anomalies, "breakthroughs technologies have been unlocked")
end

function CheatUnlockAllBreakthroughs()
	if not UIColony then return end
	local breakthroughs = UIColony.tech_field["Breakthroughs"]
	for i=1,#breakthroughs do
		UIColony:SetTechDiscovered(breakthroughs[i])
	end
end

function CheatToggleInfopanelCheats()
	config.BuildingInfopanelCheats = not config.BuildingInfopanelCheats
	ReopenSelectionXInfopanel()
end

GamepadCheatsList = {
	{ display_name = T(7790, "Research Current Tech"),      							func = CheatResearchCurrent },
	{ display_name = T(7791, "Research all Techs"),         							func = CheatResearchAll },
	{ display_name = T(7792, "Unlock all Techs"),           							func = CheatUnlockAllTech },
	{ display_name = T(7793, "Unlock all Breakthroughs"),   							func = CheatUnlockBreakthroughs },
	{ display_name = T(7794, "Construct all buildings"),    							func = CheatCompleteAllConstructions },
	{ display_name = T(7795, "Add funding ($500,000,000)"), 							func = CheatAddFunding },
	{ display_name = T(7796, "Spawn 1 Colonist"),           							func = function() CheatSpawnNColonists(1) end },
	{ display_name = T(7797, "Spawn 10 Colonists"),         							func = function() CheatSpawnNColonists(10) end },
	{ display_name = T(7798, "Spawn 100 Colonists"),        							func = function() CheatSpawnNColonists(100) end },
	{ display_name = T(12266, "Stop Disaster"),				        					func = function() CheatStopDisaster() end },
	{ display_name = T(12267, "Unlock All SponsorBuildings"),		  					func = function() CheatUnlockAllSponsorBuildings() end },
	{ display_name = T(12268, "Unlock All Buildings"),				  					func = function() CheatUnlockAllBuildings() end },
	{ display_name = T(12269, "Max All Terraforming Parameters"),	  				func = function() for param in pairs(Terraforming) do SetTerraformParamPct(param, 100) end end },
	{ display_name = T(12270, "Increase Soil Quality by 25%"),	  					func = function() dbg_ChangeSoilQuality(25) end },
	{ display_name = T(12271, "Decrease Soil Quality by 25%"),	  					func = function() dbg_ChangeSoilQuality(-25) end },
	{ display_name = T(12272, "TP Atmosphere +10%"),	  				  				func = function() SetTerraformParamPct("Atmosphere"	, 10 + GetTerraformParamPct("Atmosphere")) end },
	{ display_name = T(12273, "TP Water +10%"),	  					  					func = function() SetTerraformParamPct("Water"			, 10 + GetTerraformParamPct("Water")) end },
	{ display_name = T(12274, "TP Temperature +10%"),	 			  					func = function() SetTerraformParamPct("Temperature"	, 10 + GetTerraformParamPct("Temperature")) end },
	{ display_name = T(12275, "TP Vegetation +10%"),	  				  				func = function() SetTerraformParamPct("Vegetation"	, 10 + GetTerraformParamPct("Vegetation")) end },
	{ display_name = T(12276, "Increase all Terraforming Parameters by 10%"),	   func = function() for param in pairs(Terraforming) do SetTerraformParamPct(param, 10 + GetTerraformParamPct(param))  end end },
	{ display_name = T(12277, "Decrease all Terraforming Parameters by 10%"),	   func = function() for param in pairs(Terraforming) do SetTerraformParamPct(param, -10 + GetTerraformParamPct(param)) end end },
	{ display_name = T(13829, "Trigger Underground Marsquake"),	   				func = function() CheatTriggerUndergroundMarsquake() end },
	{ display_name = T(13949, "Trigger Underground Cave In"),	   							func = function() CheatTriggerUndergroundCaveIn() end },
	{ display_name = T(13830, "Reveal Deposits"),	   								func = function() CheatMapExplore("scanned") end },
	{ display_name = T(12280, "Deep Scan Map"),		   								func = function() CheatMapExplore("deep scanned") end },
	{ display_name = T(13831, "Scan Queued Sectors"),	  								func = function() CheatMapExplore("scan queued") end },
	{ display_name = T(12282, "Unlock Underground"),	  								func = function() UIColony:UnlockUnderground() end },
	{ display_name = T(13832, "Toggle Info Panel Cheats"),	  							func = function() CheatToggleInfopanelCheats() end },
}

function MultiCheat()
	CheatUnlockAllBuildings()
	CheatUnlockAllSponsorBuildings()
	CheatMapExplore("deep scanned")
	CheatResearchAll()
end

---- Gagarin

function CheatUnlockAllSponsorBuildings()
	g_CheatUnlockAllSponsorBuildings = true
end

---- Armstrong

function CheatChangeTerraformingParamPct(param, amount)
	SetTerraformParamPct(param, GetTerraformParamPct(param) + amount)
end

function CheatSetTerraformingParamPct(param, amount)
	SetTerraformParamPct(param, amount)
end

function CheatSetVegGrowthModifier(amount)
	CheatsVegGrowthModifier = amount
end

function CheatChangeSoilQuality(amount)
	dbg_ChangeSoilQuality(amount)
end

function CheatToggleSoilTransparentOverlay()
	ToggleSoilTransparentOverlay()
end

function CheatToggleNoWither()
	dbg_IgnoreReqs = not dbg_IgnoreReqs
end

function CheatToggleForceWither()
	dbg_ForceWither = not dbg_ForceWither
end

function CheatUnlockAllVegetationPlants()
	VegetationPlantTechLocks = {}
end

function CheatResetTutorials()
	AccountStorage.CompletedTutorials = {}
	SaveAccountStorage(1000)
end

function CheatResetAchievements()
	AccountStorage.achievements = {unlocked = {}, progress = {}, target = {} }
	SaveAccountStorage(1000)
end

function CheatResetChallenges()
	AccountStorage.CompletedChallenges = {}
	SaveAccountStorage(1000)
end

function CheatRevealDarkness()
	CreateRealTimeThread(function()
		UIColony:UnlockUnderground()
		ChangeCurrentMapSlot(2)
		SetLightmodel(CurrentMap, 1, LightmodelPresets.ArtPreview, 0)
		hr.EnableDarknessReveal = 90 - hr.EnableDarknessReveal
	end)
end

function CheatDeclareMartianIndependence()
	while not g_Independence do
		ForceIndependenceState()
	end
end

function OnMsg.UnableToUnlockAchievementReasons(reasons, achievement)
	if not Platform.developer and CheatsEnabled() then
		reasons["cheats"] = true
	end
end
