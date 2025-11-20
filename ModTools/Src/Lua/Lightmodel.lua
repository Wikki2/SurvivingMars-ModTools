GameVar("NextHour", 0)
GameVar("TimeOfDayLightmodelChange")
function OnMsg.NewHour(hour)
	local earth_time = MulDivRound(hour, 24 * 60 * 1000, const.HoursPerDay)
	local hour_duration = (const.HourDuration * const.HoursPerDay) / 24
	
	-- sync time only once per day and on changemap
	if NextHour == 0 then
		SetTimeOfDay(earth_time, hour_duration)
	end
	NextHour = (hour + 1) % const.HoursPerDay
	
	local time = hour*60
	DeleteThread(TimeOfDayLightmodelChange)
	TimeOfDayLightmodelChange = CreateGameTimeThread(function()
		while true do
			local lml = GetCurrentLightmodelList(CurrentMap)
			local lm = FindNextLightmodel(lml, time)
			if not lm or lm.time/60 ~= hour or hr.TODForceTime > -1 then return end
			local lm_time = lm.time
			local lm_blend_time = lm.blend_time
			local sleep_time = MulDivRound(lm_time - time, const.HourDuration, 60)
			Sleep(sleep_time)
			local blend_time = MulDivRound(lm_blend_time, const.HourDuration, 60)
			SetLightmodel(CurrentMap, 1, lm.id, blend_time)
			--print(lm.id)
			time = lm_time + lm_blend_time
			Sleep(lm_blend_time)
		end
	end)
end

function OnMsg.PostLoadGame()
	local hour, minute = GetTimeOfDay()
	local time_in_minutes = hour*60+minute
	local earth_time = MulDivRound(time_in_minutes, 1000 * 24 , const.HoursPerDay) -- (in 1/1000 min) * 24 / 25
	local hour_duration = (const.HourDuration * const.HoursPerDay) / 24
	
	SetTimeOfDay(earth_time, hour_duration)
	
	local light_model_list = GetCurrentLightmodelList(CurrentMap)
	local last_lm = FindPrevLightmodel(light_model_list, time_in_minutes)
	if not last_lm then return end
	local time_since_last_lm = time_in_minutes - last_lm.time
	if time_since_last_lm < 0 then -- handle midnight time reset
		time_since_last_lm  = const.HoursPerDay *60 - time_since_last_lm
	end
	
	local remaining_blend = last_lm.blend_time - time_since_last_lm
	if remaining_blend <= 0 then
		-- set and leave 
		SetLightmodel(CurrentMap, 1, last_lm.id, 0)
	else
		-- setup minute precise blend with previous lm, offseting interpolation start
		local prev_lm = FindPrevLightmodel(light_model_list, last_lm.time - 1)
		SetLightmodel(CurrentMap, 1, prev_lm.id, 0)
		CreateRealTimeThread(function()
			WaitNextFrame(2)
			local blend_gametime = MulDivRound(last_lm.blend_time, const.HourDuration, 60)
			local offset_gametime = MulDivRound(-time_since_last_lm, const.HourDuration, 60)
			SetLightmodel(CurrentMap, 1, last_lm.id, blend_gametime, false, offset_gametime)
		end)
	end
end

function OnMsg.PostNewMapLoaded(map, mapdata)
	if HasGameLogic(map) then
		SetNormalLightmodelList(mapdata.LightmodelList, map)
	end
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	if not HasGameLogic(map) then return end
	local hour, minute = GetTimeOfDay()
	local time_in_minutes = hour*60+minute
	local light_model_list = GetCurrentLightmodelList(map)
	local last_lm = FindPrevLightmodel(light_model_list, time_in_minutes)
	SetLightmodel(map, 1, last_lm.id, 0)
end

table.iappend(g_ClassesToHideInCubemaps, { "SubsurfaceDeposit", "BuildingSign", "UnitSign", "ArrowTutorialBase", "TerrainDeposit" })

MapVar("LightmodelListNames", {})
function SetNormalLightmodelList(list_name, map)
	local LightmodelListNames = map.LightmodelListNames
	if not list_name or list_name == LightmodelListNames.normal then return end
	
	LightmodelListNames.normal = list_name
	local lm = FindPrevLightmodel(list_name, NextHour*60)
	if map == CurrentMap then
		SetLightmodel(map, 1, lm.id, const.HourDuration)
	end
end

function SetDisasterLightmodelList(list_name, fade_time, map)
	local LightmodelListNames = map.LightmodelListNames
	if list_name and list_name == LightmodelListNames.disaster then return end
	LightmodelListNames.disaster = list_name or nil
	
	list_name = list_name or LightmodelListNames.normal
	
	local lm = FindPrevLightmodel(list_name, NextHour*60)
	if map == CurrentMap then
		SetLightmodel(map, 1, lm.id, fade_time or const.HourDuration)
	end
end

function GetCurrentLightmodelList(map)
	local LightmodelListNames = map.LightmodelListNames
	return LightmodelListNames.disaster or LightmodelListNames.normal or "TheMartian"
end

GameVar("NormalLightmodelList", "TheMartian")
GameVar("DisasterLightmodelList", false)
function DisasterEventLightmodelHandler(map)
	SetDisasterLightmodelList(GetDisasterLightmodelList(), nil, Maps[map])
end

OnMsg.DustStorm = DisasterEventLightmodelHandler
OnMsg.ColdWave = DisasterEventLightmodelHandler
OnMsg.DustStormEnded = DisasterEventLightmodelHandler
OnMsg.ColdWaveEnded = DisasterEventLightmodelHandler

-- time is range 0 .. const.DayDuration
function CheatForceTimeOfDay(time, list)
	list = list or GetCurrentLightmodelList(CurrentMap)
	--list = "Terraformed"
	local hour = time and (time / const.HourDuration) or Colony.hour
	local time_min = time and time / (const.HourDuration / 60) or hour * 60
	SetTimeOfDay(time_min*1000, const.HourDuration)
	local lm = FindNextLightmodel(list, time_min)
	SetLightmodel(CurrentMap, 1, lm.id, 100)
	return lm.id
end

