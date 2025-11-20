DefineClass.LandscapeClearWasteRockBuilding = {
	__parents = { "LandscapeBuilding" },
	construction_mode = "landscape_clearwasterock",
	max_boundary = 80,
}

DefineClass.LandscapeClearWasteRockDialog = {
	__parents = { "LandscapeConstructionDialog" },
	mode_name = "landscape_clearwasterock",
}

DefineClass.LandscapeClearWasteRockController = {
	__parents = { "LandscapeConstructionController" },
	
	brush_radius = 15*guim,
	brush_radius_step = 5*guim,
	brush_radius_min = 5*guim, --m
	brush_radius_max = 45*guim, --m
}

function LandscapeClearWasteRockController:Mark(test)
	LandscapeMarkCancel()
	LandscapeMarkClearWasteRock(self:GetMap(), self.last_pos, self.last_undo_pos, self.brush_radius, test)
	local success = self:ValidateMark(true)
	local ready = success and self.last_undo_pos and not IsPlacingMultipleConstructions()
	return success, ready
end

function LandscapeClearWasteRockController:ValidateMark(test)
	local landscape = Landscapes[LandscapeMark]
	if not landscape then
		return
	end
	local success = LandscapeMarkSmooth(test, self.obstruct_handles, self.obstruct_marks)
	landscape.volume = 0
	landscape.material = 0
	return success
end

function LandscapeMarkClearWasteRock(map, pt1, pt0, radius, test)
	local landscape = Landscapes[LandscapeMark]
	if not landscape then
		return
	end
	if not pt0 then
		test = true
		pt0 = pt1
	end
	local h0 = landscape.height
	local primes, bbox = Landscape_MarkLine(map, LandscapeMark, -1, pt0, -1, pt1, radius, map.landscape_grid, map.object_hex_grid, test)
	if not primes then
		return
	end
	landscape.bbox = Extend(landscape.bbox, bbox)
	landscape.primes = landscape.primes + primes
	landscape.texture_type = nil
	return true
end
