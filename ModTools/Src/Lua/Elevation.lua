MapVar("MapLowestZ", false)
MapVar("MapHighestZ", false)

function OnMsg.NewMapLoaded(map, mapdata)
	local _, min_z, max_z = terrain.GetAreaHeight(map)
	map.MapLowestZ = Min(min_z, map.MapLowestZ)
	map.MapHighestZ = Min(max_z, map.MapHighestZ)
end

----- MinimumElevationMarker is used to determine lowest point on map

MapVar("MinimumElevationMarker", false)

DefineClass.MinimumElevationMarker = {
	__parents = { "EditorMarker" },
}

function MinimumElevationMarker:Init()
	if self:GetMap().MinimumElevationMarker then
		print("warning!, this map already has a MinimumElevationMarker!")
	end
	if editor.Active then
		self:EditorTextUpdate(true)
	end
end

function MinimumElevationMarker:Done(done_map)
	if done_map then return end
	local map = self:GetMap()
	if map.MinimumElevationMarker == self then
		map.MinimumElevationMarker = nil
	end
end

function MinimumElevationMarker:GameInit()
	local map = self:GetMap()
	if map.MinimumElevationMarker then
		print("Killing extra MinimumElevationMarker!")
		DoneObject(self)
		return
	end
	map.MapLowestZ = Min(map.MapLowestZ, self:GetVisualPos():z())
	map.MinimumElevationMarker = self
end

function GetElevation(pos, map)
	return pos:z() and (Max(pos:z() - map.MapLowestZ, 0) / guim) or 0
end
