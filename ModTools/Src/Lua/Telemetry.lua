if not Platform.paradox then 

TelemetryBeginSession = empty_func
TelemetryEndSession = empty_func
TelemetryRestartSession = empty_func
EndRadioSession = empty_func

TelemetryTutorialAction = empty_func
TelemetryChallengeStart = empty_func
TelemetryChallengeEnd = empty_func
TelemetryStoryBitTriggered = empty_func
TelemetryStoryBitReply = empty_func

else

GameVar("g_Phase", 0)

local function SendTelemetry(event, data)
	if not rawget(_G, "g_Pdx") then
		return false
	end

	local keys_order = {}
	for i = 1, #data, 2 do
		table.insert(keys_order, data[i])
	end

	data.__json_keys = keys_order
	g_Pdx:SendTelemetryLegacy(event, data)
end

function TelemetryBeginSession(origin)
	local language = GetLanguage()
	local t = table.find_value(AllLanguages, "value", language)
	language = t and t.iso_639_1 or language
	
	local sponsor = GetMissionSponsor()
	local commander = GetCommanderProfile()
	SendTelemetry("playsession_start", {
		"playthrough_id", Game.id,
		"playthrough_type", origin == "restart" and "new" or origin,
		"game_mode", string.lower(g_CurrentMissionParams.GameMode or "unknown"),
		"sponsor", sponsor.id,
		"profile", commander.id,
		"mystery", g_CurrentMissionParams.idMystery,
		"rival_colonies", #g_CurrentMissionParams.idRivalColonies,
		"game_rules", table.concat(table.keys(g_CurrentMissionParams.idGameRules, "sorted"), ", "),
		"difficulty_challenge", tonumber(commander.challenge_mod),
	})
	if origin ~= "load" then
		SendTelemetry("phase_reached", {
			"playthrough_id", Game.id,
			"sols", UIColony.day,
			"name", "phase_0",
		})
		g_Phase = 0
	end
end

function TelemetryEndSession(destination)
	EndRadioSession(ActiveRadioStation)
	if not Game then return end
	SendTelemetry("playsession_end", {
		"playthrough_id", Game.id,
		"destination", destination,
		"outcome", g_GameSessionOutcome,	
	})
end

function TelemetryRestartSession()
	TelemetryEndSession("restart")
	g_CurrentMissionParams.GameSessionID = random_encode64(96)
	TelemetryBeginSession("restart")
end

function OnMsg.LoadGame()
	assert(Game.loaded_from_id ~= nil)
	TelemetryBeginSession("load")
end

function OnMsg.SaveGame()
	SendTelemetry("savegame", {
		"playthrough_id", Game.id,
	})
end

function OnMsg.MysteryChosen()
	if not g_CurrentMapParams or not next(g_CurrentMapParams) then return end
	SendTelemetry("game_settings", {
		"playthrough_id", Game.id,
		"sponsor", g_CurrentMissionParams.idMissionSponsor,
		"profile", g_CurrentMissionParams.idCommanderProfile,
		"mystery", g_CurrentMissionParams.idMystery,
		"mystery_random", g_CurrentMissionParams.idMystery == "random" and UIColony.mystery_id or "",
		"coordinates", string.format("%d,%d", g_CurrentMapParams.latitude or 0, g_CurrentMapParams.longitude or 0),
		"landing_spot", g_CurrentMapParams.landing_spot or "",
		"logo", g_CurrentMissionParams.idMissionLogo,
		"difficulty", tostring(CalcChallengeRating()),
	})
	SendTelemetry("map_conditions", {
		"playthrough_id", Game.id,
		"altitude", tostring(g_CurrentMapParams.Altitude),
		"temperature", tostring(g_CurrentMapParams.Temperature),
		"cold_wave", tostring(g_CurrentMapParams.ColdWave),
		"dust_devils", tostring(g_CurrentMapParams.DustDevils),
		"dust_storm", tostring(g_CurrentMapParams.DustStorm),
		"meteors", tostring(g_CurrentMapParams.Meteor),
	})
	SendTelemetry("map_resources", {
		"playthrough_id", Game.id,
		"concrete", tostring(g_CurrentMapParams.Concrete),
		"metals", tostring(g_CurrentMapParams.Metals),
		"precious_metals", tostring(g_CurrentMapParams.PreciousMetals),
		"water", tostring(g_CurrentMapParams.Water),
	})
	--game rules already sorted by SortKey in ReloadGameRules()
	ForEachPreset("GameRuleDef", function(preset, group)
		if IsGameRuleActive(preset.id) then
			SendTelemetry("game_rules", {
				"playthrough_id", Game.id,
				"rule_name", preset.id,
				"rule_value", 1
			})
		end
	end)
end

function OnMsg.DustStorm()
	SendTelemetry("disaster", { 
		"playthrough_id", Game.id,
		"type", "duststorm",
	} )
end

function OnMsg.ColdWave()
	SendTelemetry("disaster", { 
		"playthrough_id", Game.id,
		"type", "coldwave",
	} )
end

function OnMsg.MeteorStorm()
	SendTelemetry("disaster", { 
		"playthrough_id", Game.id,
		"type", "meteorstorm",
	} )
end

GameVar("g_ColonistDeathsSincePlacement", {} )
function OnMsg.ColonistDied(colonist, reason)
	g_ColonistDeathsSincePlacement.total = (g_ColonistDeathsSincePlacement.total or 0) + 1
	g_ColonistDeathsSincePlacement[reason] = (g_ColonistDeathsSincePlacement[reason] or 0) + 1
end

function OnMsg.ConstructionComplete(bld)
	SendTelemetry("building_placed", { 
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"building_type", bld.class,
		"living_colonists", #UICity.labels.Colonist,
	} )
	g_ColonistDeathsSincePlacement = {} -- wipe count - death counts reported are since last placement
end

if FirstLoad then
	BuildingWonders = {}
end

function OnMsg.BuildingTemplatesCreated()
	BuildingWonders = {}
	for id, bld in pairs(BuildingTemplates) do
		if bld.wonder then
			BuildingWonders[#BuildingWonders+1] = id
			BuildingWonders[id] = true
		end
	end
end

function TelemetrySendPhase()
	print("Phase " .. g_Phase .. " reached")
	SendTelemetry("phase_reached", { 
		-- required
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"name", "phase_" .. tostring(g_Phase),
	} )
end

function OnMsg.RocketLanded()
	if g_Phase == 0 then
		g_Phase = 1
		TelemetrySendPhase()
	end
end

function OnMsg.NewMapLoaded(map)
	if not HasGameLogic(map) then return end
	if map ~= MainMap then return end

	map:CreateGameTimeThread( function()
		while true do
			Sleep(const.HourDuration)
			
			if g_Phase == 1 then
				local dome = MainCity.labels.Dome and MainCity.labels.Dome[1]
				if dome and dome:HasLifeSupport() and g_ColonyNotViableUntil >= -1 then
					g_Phase = 2
					TelemetrySendPhase()
				end
			end
			
			if g_Phase == 2 then
				local domes = MainCity.labels.Dome or empty_table
				if #domes >= 3 then
					if #MainCity.labels.Colonist >= 50 then
						local populated = 0
						for _, dome in ipairs(domes) do
							if #dome.labels.Colonist > 0 then
								populated = populated + 1
							end
						end
						if populated == #domes then
							if #MainCity.labels.ShuttleHub > 0 then
								g_Phase = 3
								TelemetrySendPhase()
							end
						end
					end
				end
			end
			
			if g_Phase == 3 then
				if #MainCity.labels.Colonist >= 200 then
					for _, name in ipairs(BuildingWonders) do
						if MainCity.labels[name] then
							g_Phase = 4
							break
						end
					end
					if g_Phase ~= 4 then
						for _,  site in ipairs(MainCity.labels.ConstructionSite) do
							if BuildingWonders[site.building_class_proto.class] then
								g_Phase = 4
								break
							end
						end
					end
					if g_Phase == 4 then
						TelemetrySendPhase()
						return
					end
				end
			end
		end
	end )
end

function OnMsg.MysteryBegin()
	SendTelemetry("mystery_begin", { 
		"playthrough_id", Game.id,
		"mystery", g_CurrentMissionParams.idMystery == "random" and UIColony.mystery_id or g_CurrentMissionParams.idMystery,
	} )
end

function OnMsg.MysteryEnd(outcome)
	SendTelemetry("mystery_end", { 
		"playthrough_id", Game.id,
		"mystery", g_CurrentMissionParams.idMystery == "random" and UIColony.mystery_id or g_CurrentMissionParams.idMystery,
		"outcome", outcome,
	} )
end

function OnMsg.SpecialProjectCompleted(project_id)
	SendTelemetry("special project", { 
		"playthrough_id", Game.id,
		"project_id",project_id,
	} )
 end

function OnMsg.LandscapeCompleted(landscape)
	SendTelemetry( "landscaping_completed", { 
		"playthrough_id", Game.id,
		"area_hexes",landscape.hexes,
		"type", landscape.site.building_class_proto.construction_mode
	} )	
end

function OnMsg.NewDay(day)
	if day%10==0 then
		local tbl = { 
			"playthrough_id", Game.id,
			"sol", day,
		}
		
		if Terraforming then
			for name, val in sorted_pairs(Terraforming) do
				tbl[#tbl+1] = name 
				tbl[#tbl+1] =  val
			end
		end

		tbl[#tbl+1] = "map_vegetation" 
		tbl[#tbl+1] = TotalNonLichenPlants or 0
		SendTelemetry("terraforming_status", tbl)
	end	
end

function OnMsg.RivalsSpawned()
	local colonies = g_CurrentMissionParams.idRivalColonies or empty_table
	local tbl  ={
		"playthrough_id", Game.id,
		"number_of_rivals", #colonies,
	}	
	local count = 0
	for id, rival in sorted_pairs(RivalAIs) do
		count =  count + 1
		tbl[#tbl+1] = "rival"..count 
		tbl[#tbl+1] =  rival.sponsor
	end
	
	for i=count +1, #colonies do
		tbl[#tbl+1] = "rival"..count
		tbl[#tbl+1] =  "none"
	end

	SendTelemetry("rival_colonies", tbl)
end

function OnMsg.PlanetaryAnomalyAnalyzed(anomaly)
	SendTelemetry("planetary_anomaly", { 
		"playthrough_id", Game.id,
		"anomaly", _InternalTranslate(anomaly.display_name),
		"reward", anomaly.reward or "none",
	})
end

function OnMsg.TechResearched(tech_id, research, first_time)
	SendTelemetry("tech_researched", { 
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"tech_name", tech_id,
		"tree", TechDef[tech_id] and TechDef[tech_id].group or "",
	})
end

function OnMsg.RivalsInteraction(action, sponsor)
	SendTelemetry("rival_interaction", { 
		"playthrough_id", Game.id,
		"rival_sponsor", sponsor,
		"action",  action,
	})
	print("telemetry -  rival_interaction", "rival_sponsor", sponsor,
		"action",  action)
end

if FirstLoad then
	g_CurrentRadioStart = RealTime()
end

function EndRadioSession(old_radio)
	local radio_duration = (RealTime() - g_CurrentRadioStart) / 1000
	g_CurrentRadioStart = RealTime()
	if g_CurrentMissionParams and g_CurrentMissionParams.GameSessionID and old_radio and radio_duration > 10 then
		SendTelemetry("radio_channel", {
			"playthrough_id", Game.id,
			"time", tostring(radio_duration),
			"channel_id", old_radio,
		})
	end
end

function TelemetryTutorialAction(action, step, name)
	if g_CurrentMissionParams and g_CurrentMissionParams.GameSessionID then
		SendTelemetry("tutorial_action", {
			"playthrough_id", Game.id,
			"sols", UIColony.day,
			"step_name", step,
			"action", action,
		})
	end
end

function TelemetryChallengeStart(id)
	SendTelemetry("challenge_start", {
		"playthrough_id", Game.id,
		"challenge_id", id,
	})
end

function TelemetryChallengeEnd(id, outcome, keep_playing)
	SendTelemetry("challenge_end", {
		"playthrough_id", Game.id,
		"challenge_id", id,
		"outcome", outcome,
		"keep_playing", keep_playing and "1" or "0",
	})
end

function TelemetryStoryBitTriggered(id, category)
	SendTelemetry("storybit_triggered", {
		"playthrough_id", Game.id,
		"storybit_id", id,
		"storybit_category", category,
	})
end

function TelemetryStoryBitReply(id, reply_index)
	SendTelemetry("storybit_reply", {
		"playthrough_id", Game.id,
		"storybit_id", id,
		"reply_index", reply_index,
	})
end

function OnMsg.PdxStartedUp()
	SendTelemetry("language", {
		"game_language", GetLanguage(),
		"os_language", GetSystemLanguage(),
	})
end

function OnMsg.GoalComplete(goal)
	SendTelemetry("mission_goal_completed", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"mission_goal_name", goal.id,
		"sponsor", GetMissionSponsor().id,
	})
end

function OnMsg.MilestoneCompleted(milestone)
	SendTelemetry("milestone_completed", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"milestone_name", milestone,
	})
end

function OnMsg.NewMapLoaded(map)
	if not HasGameLogic(map) or map ~= MainMap then
		-- only main map will gather active drones for all cities
		return
	end

	map:CreateGameTimeThread(function()
		while true do
			local attached_drones = {}
			for _, city in ipairs(Cities) do
				for _, rover in ipairs(city.labels.Rover) do
					for _, drone in ipairs(rover.attached_drones) do
						attached_drones[drone] = true
					end
				end
			end

			local drones_active = 0
			for _, city in ipairs(Cities) do
				for _, drone in ipairs(city.labels.Drone) do
					drones_active = drones_active + (attached_drones[drone] and 0 or 1)
				end
			end

			SendTelemetry("active_drones", {
				"playthrough_id", Game.id,
				"sols", UIColony.day,
				"drones_active", drones_active,
			})
			Sleep(5 * const.DayDuration)
		end
	end)
end

function OnMsg.SetHarvestType(bld, crop_from, crop_to)
	SendTelemetry("crop_change", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"changed_from", crop_from,
		"changed_to", crop_to,
	})
end

function OnMsg.NewMapLoaded(map)
	if not HasGameLogic(map) or map ~= MainMap then
		-- only main map will gather disater status
		return
	end

	map:CreateGameTimeThread(function()
		while true do
			local domes = {
				starvation = 0,
				dehydration = 0,
				suffocation = 0,
				freezing = 0,
			}
			for _, city in ipairs(Cities) do
				for _, dome in ipairs(city.labels.Dome) do
					domes.starvation = domes.starvation + (dome:CountStarvingColonists() > 0 and 1 or 0)
					domes.dehydration = domes.dehydration + (dome:CountDehydratedColonists() > 0 and 1 or 0)
					domes.suffocation = domes.suffocation + (dome:CountSuffocatingColonists() > 0 and 1 or 0)
					domes.freezing = domes.freezing + (dome:CountFreezingColonists() > 0 and 1 or 0)
				end
			end
			SendTelemetry("disaster_status", {
				"playthrough_id", Game.id,
				"sols", UIColony.day,
				"dome_status", domes,
			})
			Sleep(5 * const.DayDuration)
		end
	end)
end

function OnMsg.LawActivated(law, target)
	SendTelemetry("law_event", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"law_name", law.id,
		"event_type", "activated",
	})
end

function OnMsg.LawDeactivated(law, target)
	SendTelemetry("law_event", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"law_name", law.id,
		"event_type", "deactivated",
	})
end

function OnMsg.PolicyPrepared(policy)
	SendTelemetry("policy_prepared", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"policy_name", policy,
	})
end

function OnMsg.TransportLinkChanged(track, vehicle, action)
	if action == "add" then
		local stations = 0
		local s1 = track:GetStartStation()
		local s2 = track:GetEndStation()
		if s1 or s2 then
			stations = (s1 and s2 and (s1 ~= s2)) and 2 or 1
		end
		local route = track.city.train_track_routes[track]
		SendTelemetry("train_assigned", {
			"playthrough_id", Game.id,
			"sols", UIColony.day,
			"station_number", #route,
		})
	end
end

function OnMsg.FactionTaskCompleted(faction)
	SendTelemetry("faction_task_completed", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"faction_name", faction.faction_id,
		"task_name", faction.task_id,
	})
end

function OnMsg.FactionBecomesActive(faction_id)
	SendTelemetry("faction_event", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"faction_name", faction_id,
		"event_type", "active"
	})
end

function OnMsg.FactionBecomesInactive(faction_id)
	SendTelemetry("faction_event", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"faction_name", faction_id,
		"event_type", "inactive"
	})
end

function OnMsg.FactionDisasterStart(faction_id, disaster)
	SendTelemetry("faction_event", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"faction_name", faction_id,
		"event_type", "disaster start",
		--"disaster", disaster.class,
	})
end

function OnMsg.FactionDisasterStop(faction_id, disaster)
	SendTelemetry("faction_event", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"faction_name", faction_id,
		"event_type", "disaster stop",
		"disaster", disaster.class,
	})
end

function OnMsg.FactionPoliticalCrisis()
	SendTelemetry("faction_event", {
		"playthrough_id", Game.id,
		"sols", UIColony.day,
		"event_type", "political crisis"
	})
end

end

function DumpGameSettingsToLog()
	if not g_CurrentMapParams or not g_CurrentMapParams.latitude then return end
	
	local lat, lon = g_CurrentMapParams.latitude, g_CurrentMapParams.longitude
	local lat_dir = lat > 0 and "S" or "N"
	local lon_dir = lon > 0 and "E" or "W"
	lat = abs(lat)
	lon = abs(lon)
	
	DebugPrint("game_settings:\n")
	DebugPrint("    save_game_id: " .. tostring(g_CurrentMissionParams.GameSessionID) .. "\n")
	DebugPrint("    sponsor: " .. g_CurrentMissionParams.idMissionSponsor .. "\n")
	DebugPrint("    profile: " .. g_CurrentMissionParams.idCommanderProfile .. "\n")
	DebugPrint("    mystery: " .. g_CurrentMissionParams.idMystery .. "\n")
	DebugPrint("    mystery_random: " .. (g_CurrentMissionParams.idMystery == "random" and UIColony.mystery_id or "") .. "\n")
	DebugPrint("    coordinates: " .. string.format("%d%s%d%s", lat, lat_dir, lon, lon_dir) .. "\n")
	DebugPrint("    landing_spot: " .. (g_CurrentMapParams.landing_spot or "") .. "\n")
	DebugPrint("    logo: " .. g_CurrentMissionParams.idMissionLogo .. "\n")
	DebugPrint("map_conditions:\n")
	DebugPrint("    altitude: " .. tostring(g_CurrentMapParams.Altitude) .. "\n")
	DebugPrint("    temperature: " .. tostring(g_CurrentMapParams.Temperature) .. "\n")
	DebugPrint("    cold_wave: " .. tostring(g_CurrentMapParams.ColdWave) .. "\n")
	DebugPrint("    dust_devils: " .. tostring(g_CurrentMapParams.DustDevils) .. "\n")
	DebugPrint("    dust_storm: " .. tostring(g_CurrentMapParams.DustStorm) .. "\n")
	DebugPrint("    meteors: " .. tostring(g_CurrentMapParams.Meteor) .. "\n")
	DebugPrint("map_resources:\n")
	DebugPrint("    concrete: " .. tostring(g_CurrentMapParams.Concrete) .. "\n")
	DebugPrint("    metals: " .. tostring(g_CurrentMapParams.Metals) .. "\n")
	DebugPrint("    precious_metals: " .. tostring(g_CurrentMapParams.PreciousMetals) .. "\n")
	DebugPrint("    water: " .. tostring(g_CurrentMapParams.Water) .. "\n")
end

OnMsg.MysteryChosen = DumpGameSettingsToLog
OnMsg.PostLoadGame = DumpGameSettingsToLog

OnMsg.GatherTelemetryEvents = function(events)
	events["building_placed"] = true
	events["challenge_end"] = true
	events["challenge_start"] = true
	events["disaster"] = true
	events["game_rules"] = true
	events["game_settings"] = true
	events["landscaping_completed"] = true
	events["map_conditions"] = true
	events["map_resources"] = true
	events["mystery_begin"] = true
	events["mystery_end"] = true
	events["phase_reached"] = true
	events["planetary_anomaly"] = true
	events["playsession_end"] = true
	events["playsession_start"] = true
	events["radio_channel"] = true
	events["rival_colonies"] = true
	events["rival_interaction"] = true
	events["savegame"] = true
	events["special project"] = true
	events["storybit_reply"] = true
	events["storybit_triggered"] = true
	events["tech_researched"] = true
	events["terraforming_status"] = true
	events["tutorial_action"] = true
	events["language"] = true
	events["mission_goal_completed"] = true
	events["milestone_completed"] = true
	events["active_drones"] = true
	events["crop_change"] = true
	events["disaster_status"] = true
	events["law_event"] = true
	events["policy_prepared"] = true
	events["train_assigned"] = true
	events["faction_task_completed"] = true
	events["faction_event"] = true
end