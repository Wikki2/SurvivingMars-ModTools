DefineClass.AutoRemoveObj = {
	__parents = { "CObject" },
}

MapGameTimeRepeat("AutoRemoveObjs", const.HourDuration, function(dt, map)
	local sleep = const.HourDuration
	if map.NightLightsState then
		Sleep(10000) sleep = sleep - 10000
		local sizex, sizey = map:GetMapSize()
		local border = map.mapdata.PassBorder or 0
		local obj = map:MapFindNearest(point(border + AsyncRand(sizex - 2 * border), border + AsyncRand(sizey - 2 * border)), "map", "AutoRemoveObj")
		Sleep(10000) sleep = sleep - 10000
		if IsValid(obj) then
			map:SuspendPassEdits("AutoRemoveObjs")
			map:MapDelete( obj, 200*guim, "AutoRemoveObj", "rand", 50, AsyncRand())
			if IsValid(obj) then obj:delete() end
			map:ResumePassEdits("AutoRemoveObjs")
		end
	end
	return sleep
end, HasGameLogic)
