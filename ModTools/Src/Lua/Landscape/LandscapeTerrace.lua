DefineClass.LandscapeTerraceBuilding = {
	__parents = { "LandscapeBuilding" },
	construction_mode = "landscape_terrace",
	max_boundary = 80,
}

DefineClass.LandscapeTerraceDialog = {
	__parents = { "LandscapeConstructionDialog" },
	mode_name = "landscape_terrace",
}

DefineClass.LandscapeTerraceController = {
	__parents = { "LandscapeConstructionController" },
}

function LandscapeTerraceController:Mark(test, start, finish)
	LandscapeMarkCancel()
	LandscapeMarkTerrace(self:GetMap(), start or self.last_pos, finish or self.last_undo_pos, self.brush_radius, test)
	local success = self:ValidateMark(true)
	local ready = success and self.last_undo_pos and not IsPlacingMultipleConstructions()
	return success, ready
end

function LandscapeMarkTerrace(map, pt1, pt0, radius, test)
	local landscape = Landscapes[LandscapeMark]
	if not landscape then
		return
	end
	if not pt0 then
		test = true
		pt0 = pt1
	end
	local h0 = landscape.height
	local primes, bbox = Landscape_MarkLine(map, LandscapeMark, h0, pt0, h0, pt1, radius, map.landscape_grid, map.object_hex_grid, test)
	if not primes then
		return
	end
	landscape.bbox = Extend(landscape.bbox, bbox)
	landscape.primes = landscape.primes + primes
	return true
end
