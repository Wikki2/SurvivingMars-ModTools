function GameTests.AdvancedSavegame(time)
	local savename = "Terraformed.savegame.sav"
	local time_allowed = 60		-- in secs
	local x_factor = 100
	local game_time = 3000
	
	local time_start_up = os.time() - time
	GameTestsPrintf("Game start up time: %ds", time_start_up)
	local time_load = os.time()
	local err = LoadGame(savename)
	if err then
		GameTestsErrorf("Loading savegame '%s' failed: %s!", savename, err)
		return
	end
	time_load = os.time() - time_load
	GameTestsPrintf("'%s' savegame loaded for %ds", savename, time_load)
	SetTimeFactor(const.DefaultTimeFactor * x_factor)
	CreateGameTimeThread(function()
		Sleep(game_time)
		Msg("AdvanceSavegameTestFinished")
	end)
	local time_waited = os.clock()
	WaitMsg("AdvanceSavegameTestFinished")
	time_waited = os.clock() - time_waited
	GameTestsPrintf("%dms game time took %dms real time", game_time, time_waited)
	if time_load + time_start_up > time_allowed then
		GameTestsErrorf("Loading savegame '%s' total time took more than %ds!", savename, time_allowed)
	end
end

function GameTests.CheckPrefabMarkers(map)
	map = map or CurrentMap

	if not map.mapdata.IsRandomMap then
		return
	end

	map:MapForEach("map", "PrefabMarker", function(prefab_marker)
		prefab_marker:CheckMissingObjects()
	end)
end

function CheckDepositsProximity(map)
	map = map or CurrentMap
	map:MapForEach(true, "DepositMarker", DepositMarker.DbgTestProximityDeposits)
end

function GameTests.CheckDepositsProximity(map)
	CheckDepositsProximity(map)
end

function GameTestsNightly.CopyDailyTests(time)
	GameTestsPrintf("Night Watch: Mars daily tests for now...")
	for test, func in pairs(GameTests) do
		func(time)
	end
end

function TetsOverlappingPrefabMarkers(map)
	map:MapForEach("map", "PrefabMarker", function(marker)
		local objs = marker:CollectObjs(marker:GetBBox())
		local count = 0
		for _, obj in ipairs(objs) do
			count = count + (IsKindOf(obj, "PrefabMarker") and 1 or 0)
		end
		if count > 1 then
			GameTestsErrorf("%s: Prefab '%s' has %d PrefabMarker objects(should be 1)!", GetMapName(), marker.ExportedName, count)
		end
	end)
end

function TestNightlyPrefabMethods.PrefabsMultipleMarkers()
	TetsOverlappingPrefabMarkers(CurrentMap)
end

function OnMsg.Autorun()
	GameTestsOld = GameTests
	local whitelist = { "z9_ResaveAllPresetsTest", "TestSavegames" }
	GameTests = {}
	for _, test in ipairs(whitelist) do
		GameTests[test] = GameTestsOld[test]
	end
	GameTestsNightly = {}
end