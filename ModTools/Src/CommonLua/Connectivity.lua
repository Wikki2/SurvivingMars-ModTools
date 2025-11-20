if not const.ConnectivitySupported then
	return
end

g_CObjectFuncs.ConnectivityCheck = ConnectivityCheckObj
Map.ConnectivityCheck = ConnectivityCheck
	
-- the connectivity is initialized suspended
function OnMsg.NewMapPassable(map)
	if HasGameLogic(map) then
		ConnectivityResume(map)
	end
end
function OnMsg.LoadGame()
	for _, map in ipairs(LoadedMaps) do
		if HasGameLogic(map) then
			ConnectivityResume(map)
		end
	end
end