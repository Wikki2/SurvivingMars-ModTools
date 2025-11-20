if not Platform.xbox then
	return
end

function GetRichPresenceData()
	local map = CurrentMap
	local params = g_CurrentMissionParams
	if map and map.mapdata.GameLogic and not IsPaused() and GetTimeFactor() ~= 0 and params then
		if params.GameMode == "tutorial" then
			return RichPresencePresets["LearningBasics"]
		elseif params.GameMode == "creative" or params.GameMode == "regular" then
			local rich_presence = RichPresencePresets["SurvivingMars"]			
			return {xbox_id = rich_presence.xbox_id}
		elseif params.GameMode == "challenge" then
			local rich_presence = RichPresencePresets["FacingChallenge"]
			return {xbox_id = rich_presence.xbox_id}
		end
	end

	return RichPresencePresets["Idle"]
end

OnMsg.Pause = UpdatePresenceInfo
OnMsg.Resume = UpdatePresenceInfo
OnMsg.ChangeGameSpeed = UpdatePresenceInfo

-- NOTE: this won't work since original function will be captured for OnMsg, e.g. empty_func
--OnMsg.MarsChangeGameSpeed = UpdatePresenceInfo

-- we need the extra call to execute the overloaded UpdatePresenceInfo()
function OnMsg.MarsChangeGameSpeed()
	UpdatePresenceInfo()
end