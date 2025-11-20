if FirstLoad then
	Reached250Colonists_target = 250
	Reached1000Colonists_target = 1000
	ChinaReachedHighPopulation_target = 200
	RussiaExtractedAlot_target = 10000*const.ResourceScale
end

function OnMsg.DataLoaded()
	Reached250Colonists_target = AchievementPresets.Reached250Colonists.target
	Reached1000Colonists_target = AchievementPresets.Reached1000Colonists.target
	ChinaReachedHighPopulation_target = AchievementPresets.ChinaReachedHighPopulation.target
	RussiaExtractedAlot_target = AchievementPresets.RussiaExtractedAlot.target*const.ResourceScale
end

function OnMsg.TechResearched(tech_id, research, first_time)
	if not first_time then
		return
	end
	local sponsor = GetMissionSponsor()
	if research:IsTechDiscoverable(tech_id) then
		if not GetAchievementFlags("ResearchedAllTechs") then
			local all_researched = true
			for field_id,field in pairs(TechFields) do
				-- Exclude DLC research (except for armstrong, which was already included)
				if field.save_in == "" then
					local researched, total = research:TechCount(field_id, "researched")
					if field.discoverable and researched < total then
						all_researched = false
						break
					end
				end
			end
			if all_researched then
				AchievementUnlock("ResearchedAllTechs")
			end
		end
		if sponsor.id == "NASA" and UIColony.day < 100 then
			if research:TechCount("Engineering", "researched") >= #research.tech_field.Engineering then
				AchievementUnlock("USAResearchedEngineering")
			end
		end
	else --tech is in non-discoverable field
		if sponsor.id == "ESA" and UIColony.day < 100 then
			if research:TechCount("Breakthroughs", "researched") >= AchievementPresets.EuropeResearchedBreakthroughs.target then
				AchievementUnlock("EuropeResearchedBreakthroughs")
			end
		end
	end
end

function OnMsg.MarkPreciousMetalsExport(city, amount)
	if GetMissionSponsor().id == "BlueSun" and UIColony.day < 100 and city.total_export >= AchievementPresets.BlueSunExportedAlot.target*const.ResourceScale then
		AchievementUnlock("BlueSunExportedAlot")
	end
end

function OnMsg.SectorScanned(status, sector)
	if GetAchievementFlags("DeepScannedAllSectors") then
		return
	end
	local sector_status_to_number = { ["unexplored"] = 0, ["scanned"] = 1, ["deep scanned"] = 2 }
	local min_status = 3
	for x = 1, const.SectorCount do
		for y = 1, const.SectorCount do
			min_status = Min(min_status, sector_status_to_number[MainCity.MapSectors[x][y].status] or 0)
			if min_status == 0 then
				break
			end
		end
	end
	if min_status >= 2 then
		AchievementUnlock("DeepScannedAllSectors")
	end
end

function OnMsg.MeteorIntercepted(meteor, shooter)
	AchievementUnlock("ShotDownAMeteorite")
end

function OnMsg.AnomalyAnalyzed(anomaly)
	AchievementUnlock("FirstAnalyzedAnomaly")
end

local function CountNonConstructionSitesInLabel(city, label)
	local container = (city or UICity).labels[label] or empty_table
	local count = 0
	for i=1,#container do
		if not IsKindOf(container[i], "ConstructionSite") then
			count = count + 1
		end
	end
	return count
end

function OnMsg.ConstructionComplete(bld)
	if IsKindOf(bld, "RocketLandingSiteBase") then
		return
	end

	if bld.achievement and bld.achievement ~= "" then
		AchievementUnlock(bld.achievement)
	end
	local city = bld.city
	if IsKindOf(bld, "Dome") and GetMissionSponsor().id == "ISRO" and UIColony.day < 100 and not GetAchievementFlags("IndiaBuiltDomes") then
		--minus 1, because bld is not added to the label yet
		if CountNonConstructionSitesInLabel(city, "Dome") >= AchievementPresets.IndiaBuiltDomes.target - 1 then
			AchievementUnlock("IndiaBuiltDomes")
		end
	end
	if IsKindOf(bld, "GeoscapeDomeBase") then
		AchievementUnlock("BuiltGeoscapeDome")
	end
end

GameVar("g_TotalExtractedResources", 0)
function OnMsg.ResourceExtracted(resource, amount)
	g_TotalExtractedResources = g_TotalExtractedResources + amount
	
	if GetMissionSponsor().id == "Roscosmos" and UIColony.day < 100 then
		if g_TotalExtractedResources >= RussiaExtractedAlot_target then
			AchievementUnlock("RussiaExtractedAlot")
		end
	end
end

local function CheckColonistCountAchievements()
	local total_colonists = #UIColony:GetCityLabels("Colonist" or empty_table)
	if GetMissionSponsor().id == "CNSA" and UIColony.day < 100 and total_colonists >= ChinaReachedHighPopulation_target then
		AchievementUnlock("ChinaReachedHighPopulation")
	end
	if total_colonists >= Reached1000Colonists_target then
		AchievementUnlock("Reached1000Colonists")
	end
	if total_colonists >= Reached250Colonists_target then
		AchievementUnlock("Reached250Colonists")
	end
end

GameVar("g_TotalChildrenBornWithMating", 0)
function OnMsg.ColonistBorn(colonist, event)
	g_TotalChildrenBornWithMating = g_TotalChildrenBornWithMating + 1
	if colonist.traits.Child and colonist.age == 0 then
		if colonist.traits.Martianborn and event == "born" then
			AchievementUnlock("FirstChildBorn")
		end
		if GetMissionSponsor().id == "NewArk"
		and UIColony.day < 100
		and g_TotalChildrenBornWithMating >= AchievementPresets.NewArcChurchMartianborns.target then
			AchievementUnlock("NewArcChurchMartianborns")
		end
	end
	--[[if colonist.traits.Android then
		AchievementUnlock("FirstAndroid")
	end--]]
	if event == "reborn" then
		AchievementUnlock("FirstRebornColonist")
	end
	DelayedCall(1000, CheckColonistCountAchievements)
end

function OnMsg.ColonistArrived(colonist)
	DelayedCall(1000, CheckColonistCountAchievements)
end

function OnMsg.FoodProduced(bld, amount)
	if not GetAchievementFlags("FirstHarvest") then
		AchievementUnlock("FirstHarvest")
	end
end

GameVar("g_RocketsLandedCount", 0)
function OnMsg.RocketLanded(rocket)
	g_RocketsLandedCount = g_RocketsLandedCount + 1
	if g_RocketsLandedCount >= AchievementPresets.Landed50Rockets.target then
		AchievementUnlock("Landed50Rockets")
	end
end

function OnMsg.RocketRefueled(rocket)
	AchievementUnlock("FirstRefueledRocket")
end

function OnMsg.ColonistJoinsDome(colonist, dome)
	if #dome.labels.Colonist >= AchievementPresets.Had100ColonistsInDome.target then
		AchievementUnlock("Had100ColonistsInDome")
	end
end

function OnMsg.ColonistStatusEffect(colonist, status_effect, bApply, now)
	if status_effect == "StatusEffect_Earthsick" and not bApply then
		AchievementUnlock("EarthsickColonistStays")
	end
end

function OnMsg.MoraleChanged(colonist)
	if colonist:IsMoraleMax() then
		AchievementUnlock("MaximumSatisfaction")
	end
end

---- Gagarin

function OnMsg.MissionEvaluationDone()
	local sponsor_id = GetMissionSponsor().id
	if sponsor_id == "SpaceY" and CalcChallengeRating() + 100 >= 500 then
		AchievementUnlock("SpaceYCompletedGoals")
	end
end

function OnMsg.BuildingInit(bld)
	if UIColony.day <= 100 then
		local sponsor_id = GetMissionSponsor().id
		if sponsor_id == "NASA" and IsKindOf(bld, "MegaMall") and IsKindOf(bld.parent_dome, "GeoscapeDomeBase") then
			AchievementUnlock("USAGeoscapeDomeWithMegamall")
		elseif sponsor_id == "CNSA" and IsKindOf(bld, "TaiChiGarden") then
			local domes_with_garden = { }
			local label = MainCity.labels.TaiChiGarden or empty_table
			for i=1,#label do
				domes_with_garden[label[i].parent_dome] = true
			end
			if table.count(domes_with_garden) >= AchievementPresets.ChinaTaiChiGardens.target then
				AchievementUnlock("ChinaTaiChiGardens")
			end
		end
	end
end

GameVar("TotalTrainedSpecialists", 0)
function OnMsg.ColonistGraduated(colonist, building)
	if UIColony.day <= 100 and building.training_type == "specialization" and GetMissionSponsor().id == "Japan" then
		TotalTrainedSpecialists = TotalTrainedSpecialists + 1
		if TotalTrainedSpecialists >= AchievementPresets.JapanTrainedSpecialists.target then
			AchievementUnlock("JapanTrainedSpecialists")
		end
	end
end

GameVar("FundingGenerated", 0)
function OnMsg.FundingChanged(colony, amount)
	if GameTime() > 1 and GetMissionSponsor().id == "BlueSun" and UIColony.day <= 100 and amount > 0 then
		FundingGenerated = FundingGenerated + amount
		if FundingGenerated >= AchievementPresets.BlueSunProducedFunding.target*1000000 then
			AchievementUnlock("BlueSunProducedFunding")
		end
	end
end

function OnMsg.NewHour(hour)
	local sponsor = GetMissionSponsor().id
	if sponsor == "ESA" and UIColony.day <= 100 and UIColony:GetEstimatedRP() >= AchievementPresets.EuropeResearchedAlot.target then
		AchievementUnlock("EuropeResearchedAlot")
	end
	if sponsor == "NewArk" and UIColony.day <= 100 then
		local colonists = UIColony:GetCityLabels("Colonist") or empty_table
		local count = 0
		for _, colonist in ipairs(colonists) do
			if colonist.stat_comfort >= 70*const.Scale.Stat then
				count = count + 1
				if count >= AchievementPresets.NewArkChurchHappyColonists.target then
					AchievementUnlock("NewArkChurchHappyColonists")
				end
			end
		end
	end
	if sponsor == "Roscosmos" and CalcChallengeRating() + 100 >= 500 and #UIColony:GetCityLabels("Colonist" or empty_table) >= AchievementPresets.RussiaHadManyColonists.target then
		AchievementUnlock("RussiaHadManyColonists")
	end
end

GameVar("WasteRockConverted", 0)
GameVar("WasteRockConvertedToRareMetals", 0)
function OnMsg.WasteRockConversion(amount, producers)
	local sponsor = GetMissionSponsor().id
	WasteRockConverted = WasteRockConverted + amount
	if producers.PreciousMetals then
		WasteRockConvertedToRareMetals = WasteRockConvertedToRareMetals + amount
	end
	if sponsor == "ISRO" and UIColony.day <= 100 and (WasteRockConverted/const.ResourceScale) >= AchievementPresets.IndiaConvertedWasteRock.target then
		AchievementUnlock("IndiaConvertedWasteRock")
	elseif sponsor == "Brazil" and UIColony.day <= 100 and (WasteRockConvertedToRareMetals/const.ResourceScale) >= AchievementPresets.BrazilConvertedWasteRock.target then
		AchievementUnlock("BrazilConvertedWasteRock")
	end
end

---- Armstrong

function OnMsg.WaterPhysicalStateChange(frozen)
	if frozen then
		return
	end
	for _, lake in ipairs(MainCity.labels.LandscapeLake) do
		if lake:IsTerraformingActive() then
			AchievementUnlock("FirstLiquidLake")
			return
		end
	end
end

function OnMsg.LakeVolumeChanged(lake)
	if not WaterFrozen and lake:IsTerraformingActive() then
		AchievementUnlock("FirstLiquidLake")
	end
end

function OnMsg.ConstructionComplete(bld)
	if IsKindOf(bld, "OpenCityBase") then
		AchievementUnlock("CompletedOpenCity")	
	end
end

function OnMsg.RainDisasterStart(map, rain_type)
	if rain_type == "normal" then
		AchievementUnlock("FirstNormalRain")
	end
end

function OnMsg.RainStop(rain_type)
	if rain_type == "toxic" then
		AchievementUnlock("NoMoreToxicRains")
	end
end

local function AllTerraformParamsMaxed()
	local params = {"Atmosphere", "Temperature", "Water", "Vegetation"}
	for _, param in ipairs(params) do
		if GetTerraformParamPct(param) < 100 then
			return false
		end
	end
	
	return true
end

function OnMsg.TerraformParamChanged(name, value, old_value)
	if GetTerraformParamPct(name) >= 100 then
		if AllTerraformParamsMaxed() then
			AchievementUnlock("MaxedAllTPs")
		end
	end
end


---- from Picard

function OnMsg.AsteroidRocketLanded(rocket)
	if not rocket:IsKindOf("LanderRocketBase") then return end
	
	local num_astroids_visiting = 0;
	for _, map in pairs(LoadedMaps) do
		if map.mapdata.Environment == "Asteroid" then
			local city = map.City
			
			local rockets = city.labels.AllRockets or empty_table
			local vehicles = city.labels.Rover or empty_table
			local buildings = city.labels.Building or empty_table
			if #vehicles > 0 or #rockets > 0 or #buildings > 0 then
				num_astroids_visiting = num_astroids_visiting + 1
			end
		end
	end
	
	if num_astroids_visiting >= 3 then
		AchievementUnlock("Multitasking")
	end
end

GameVar("FactionTasksCompleted", 0)