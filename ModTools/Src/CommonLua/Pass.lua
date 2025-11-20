MapVar("PassVersion", 0)

function BumpPassVersion(map)
	map.PassVersion = (map.PassVersion or 0) + 1
end

OnMsg.OnPassabilityChanged = BumpPassVersion

EnablePassability3DVisualization = empty_func

if Platform.debug and const.SlabSizeX then

if FirstLoad then
	g_ShowPassability3DThread = false
end

function EnablePassability3DVisualization(enable)
	hr.TerrainDebug3DDraw = enable and 1 or 0
	if not enable then return end
	local map = CurrentMap
	g_ShowPassability3DThread = map:CreateRealTimeThread(function()
		local grid_width = 256
		local grid_height = 256
		local grid_depth = 128
		local max_dist = grid_width * const.PassTileSize / 2
		while map == CurrentMap and hr.TerrainDebug3DDraw == 1 and g_ShowPassability3DThread == CurrentThread() do
			local cursor = GetTerrainGamepadCursor()
			if cursor then
				local eye = camera.GetEye()
				if not IsCloser2D(cursor, eye, max_dist) then
					cursor = eye + SetLen(cursor - eye, max_dist)
					cursor = cursor:SetZ(map:GetHeight(cursor))
				end
				local x, y, z = cursor:xyz()
				DbgSetTerrainOverlay3D("passability", 0, x, y, z, grid_width, grid_height, grid_depth)
			end
			WaitWakeup(200)
		end
	end)
end

function OnMsg.OnPassabilityChanged()
	Wakeup(g_ShowPassability3DThread)
end

end -- Platform.debug and const.SlabSizeX