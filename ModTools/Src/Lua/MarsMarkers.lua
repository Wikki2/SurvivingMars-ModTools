
-----------------------------------------------------------
--RCRovers will be spawned on the map for each such marker
-----------------------------------------------------------
DefineClass.RCRoverMarker = {
	__parents = { "EditorMarker" },
}

function OnMsg.ChangeMapDone(map_slot, map, err)
	if map then
		map:MapForEach("map",
			"RCRoverMarker",
			function(marker)
				local p = map:GetPassablePointNearby(marker:GetPos(), RCRover.pfclass)
				if p then
					local r = PlaceObjectIn("RCRover", map)
					r:SetPos(p)
				end
		end)
	end
end
