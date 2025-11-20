table.iappend(ConstructionStatus, {
	UnplacableRequiredComponents = { type = "error", priority = 100,  text = T(12341, "There's no space for vital elements of the Capital City."), short = T(12342, "Not enough space") },
	UnplacableEdgeComponents =     { type = "error", priority = 100,  text = T(12343, "At least one pipe connector must be placed."), short = T(12342, "Not enough space") },
})

DefineClass.OpenCityConstructionSite = {
	__parents = { "ConstructionSite" },
	
	hex_shape_outline = false,
	max_interiors = false,
	interiors_count = false,
}

function OpenCityConstructionSite:AddToCityLabels()
	ConstructionSite.AddToCityLabels(self)
	self.city:AddToLabel("ConstructionSite", self)
end

function OpenCityConstructionSite:RemoveFromCityLabels()
	ConstructionSite.RemoveFromCityLabels(self)
	self.city:RemoveFromLabel("ConstructionSite", self)
end

function OpenCityConstructionSite:ApplyToGrids()
	self:GenerateShape()
	ConstructionSite.ApplyToGrids(self)
end

function OpenCityConstructionSite:GenerateShape()
	if not self.hex_shape_outline then
		local entity = self:GetEntity()
		local pos = self:GetVisualPos()
		local angle = self:GetVisualAngle()
		local placable, unplacable = OpenCityEntity_GetPlacableComponents(self:GetMap(), entity, pos, angle)
		assert(placable and unplacable)
		
		self.max_interiors = 0
		self.interiors_count = 0
		for comp_idx in pairs(placable) do
			local comp_class = OpenCityEntity_GetAttachClass(entity, comp_idx)
			if IsKindOfClasses(comp_class, "OpenCityComponentInterior", "OpenCityComponentRequired") then
				self.interiors_count = self.interiors_count + 1
				self.max_interiors = self.max_interiors + 1
			end
		end
		
		local unplacable_objs = OpenCityEntity_SpotsToObjects(self, unplacable)
		for i=1,#unplacable_objs do
			local obj = unplacable_objs[i]
			if IsKindOfClasses(obj, "OpenCityComponentInterior", "OpenCityComponentRequired") then
				self.max_interiors = self.max_interiors + 1
			end
			obj:delete()
		end
		
		self.hex_shape_outline = OpenCityEntity_GenerateHexShape(entity, placable, GetEntityOutlineShape)
	end
end

function OpenCityConstructionSite:GetFlattenShape()
	self:GenerateShape()
	return self:GetShapePoints()
end

function OpenCityConstructionSite:GetShapePoints()
	return self.hex_shape_outline or GetEntityOutlineShape(self:GetEntity())
end

function OpenCityConstructionSite:GetOutlineShape()
	return self:GetShapePoints()
end

function OpenCityConstructionSite:GetShapeConnections(supply_resource)
	return empty_table
end

function OpenCityConstructionSite:DestroyCablesUnderneath(building)
	local found_any_cables = false
	local object_hex_grid = GetObjectHexGrid(self)
	local cables = HexGridShapeGetObjectList(object_hex_grid, building, self:GetShapePoints(), "ElectricityGridElement")
	for i=1,#cables do
		DoneObject(cables[i])
		found_any_cables = true
	end
	return found_any_cables
end

function OpenCityConstructionSite:GetConstructionCost(resource, mod_o)
	local amount = ConstructionSite.GetConstructionCost(self, resource, mod_o)
	if resource == "Concrete" or resource == "Metals" then
		amount = MulDivRound(amount, self.interiors_count, self.max_interiors)
	end
	return amount
end

function OpenCityConstructionSite:on_complete_functor(bld)
	local components = self:GetAttaches("OpenCityComponent")
	local entity = self:GetEntity()
	local preset_components = { }
	for i=1,#components do
		local spot_idx = components[i]:GetAttachSpot()
		local annot = GetSpotAnnotation(entity, spot_idx)
		local annot = OpenCity_ParseAnnotation(annot)
		preset_components[annot] = true
	end

	local entity = bld:GetEntity()
	local components = bld:GetAttaches("OpenCityComponent")
	for i=1,#components do
		local spot_idx = components[i]:GetAttachSpot()
		local annot = GetSpotAnnotation(entity, spot_idx)
		local annot = OpenCity_ParseAnnotation(annot)
		if not preset_components[annot] then
			components[i]:delete()
		end
	end
	
	return bld
end

----

DefineClass.OpenCityConstructionDialog = {
	__parents = { "ConstructionModeDialog" },
	mode_name = "open_city",
}

----

DefineClass.OpenCityCursorBuilding = {
	__parents = { "CursorBuilding" },
	
	water_markers = false,
	hex_shape_set = false,
	grid_tiles = false,
}

function OpenCityCursorBuilding:Init()
	self:CacheTileOffsetHashes()
	self:CacheWaterMarkerDependencies()
end

function OpenCityCursorBuilding:GameInit()
	self:CacheWaterMarkerDependencies()
end

function OpenCityCursorBuilding:CacheWaterMarkerDependencies()
	local annot_to_comp = { }
	local entity = self:GetEntity()
	
	local all_components = self:GetAttaches("PlacementCursorAttachment")
	for i,comp in ipairs(all_components) do
		local spot_idx = comp:GetAttachSpot()
		local annot = GetSpotAnnotation(entity, spot_idx)
		local annot = OpenCity_ParseAnnotation(annot) or true
		annot_to_comp[annot] = comp
	end
	
	--we need to store references to the lua tables, so they don't get garbage collected...
	self.water_markers = self:GetAttaches("GridTileWater")
	for i,marker in ipairs(self.water_markers) do
		local spot_idx = marker:GetAttachSpot()
		local annot = tonumber(GetSpotAnnotation(entity, spot_idx) or "") or false
		rawset(marker, "component", annot_to_comp[annot] or false)
	end
end

function OpenCityCursorBuilding:GetMarkerVisibility(marker)
	local comp = rawget(marker, "component")	
	return comp and comp:GetVisible()
end

function OpenCityCursorBuilding:CacheTileOffsetHashes()
	--we need to store references to the lua tables, so they don't get garbage collected...
	self.grid_tiles = self:GetAttaches("GridTile")
	for i=1,#self.grid_tiles do
		local tile = self.grid_tiles[i]
		local q, r = WorldToHex(tile:GetAttachOffset():xy())
		rawset(tile, "attach_offset_hash", xxhash64(q, r))
	end
end

function OpenCityCursorBuilding:UpdateShapeHexes()
	local x0, y0, z0 = self:GetVisualPosXYZ()
	if self.hex_shape_set then
		for i=1,#self.grid_tiles do
			local tile = self.grid_tiles[i]
			local hash = tile.attach_offset_hash
			local visible = self.hex_shape_set[hash]
			tile:SetVisible(visible)
			if visible then
				local dx, dy = tile:GetAttachOffset():xy()
				local x, y = tile:GetVisualPosXYZ()
				local zmin = GetMaxHeightInHex(self:GetMap(), x, y) + 30
				tile:SetAttachOffset(dx, dy, Max(0, zmin - z0))
			end
		end
	else
		for i=1,#self.grid_tiles do
			local tile = self.grid_tiles[i]
			tile:SetVisible(true)
			local dx, dy = tile:GetAttachOffset():xy()
			local x, y = tile:GetVisualPosXYZ()
			local zmin = GetMaxHeightInHex(self:GetMap(), x, y) + 30
			tile:SetAttachOffset(dx, dy, Max(0, zmin - z0))
		end
	end
end

----

ConstructionModeController["open_city"] = "OpenCityConstructionController"

DefineClass.OpenCityConstructionController = {
	__parents = { "ConstructionController" },
	mode = "open_city",
	
	unplacable_reason = false,
	max_interiors = false,
	interiors_count = false,
}

function OpenCityConstructionController:CreateCursorObj(alternative_entity_t, template_obj, override_palette)
	local map = self:GetMap()
	template_obj = template_obj or self.template_obj
	assert(template_obj)
	
	local cursor_building_data = {
		template = template_obj, 
		entity = alternative_entity_t and alternative_entity_t.entity
					or self.dome_skin and self.dome_skin[1]
					or GetOpenAirBuildings(map) and template_obj:CalcOpenAirEntity() or template_obj:GetEntity(),
		auto_attach_at_init = false,
		override_palette = alternative_entity_t and alternative_entity_t.palette or override_palette,
		dome_skin = self.dome_skin,
		rocket = self.rocket,
	}
	local o = OpenCityCursorBuilding:new(cursor_building_data, map)
	if template_obj.starting_angle ~= 0 then
		o:SetAngle(template_obj.starting_angle)
	end
	
	self.max_interiors = 0
	local entity = o:GetEntity()
	local attaches = OpenCityEntity_GetAttaches(entity, "OpenCityComponent")
	for i=1,#attaches do
		local attach_class = OpenCityEntity_GetAttachClass(entity, attaches[i])
		if IsKindOfClasses(attach_class, "OpenCityComponentInterior", "OpenCityComponentRequired") then
			self.max_interiors = self.max_interiors + 1
		end
	end
	
	local hud = GetHUD()
	if hud then 
		local ctrl = hud.idtxtConstructionStatus
		ctrl:SetMargins(box(0,0,0,0))
		ctrl:AddDynamicPosModifier({id = "construction", target = o})
	end
	
	return o
end

function OpenCityConstructionController:UpdateConstructionObstructors()
	self:UpdateComponentVisibility()
	ConstructionController.UpdateConstructionObstructors(self)
	ObjModified(self)
end

function OpenCityConstructionController:UpdateConstructionStatuses(dont_finalize)
	--TODO: cable connection detection, deposits underneath, more?
	ConstructionController.UpdateConstructionStatuses(self, dont_finalize)
	
	local statuses = self.construction_statuses
	if self.unplacable_reason == "required component" then
		statuses[#statuses + 1] = ConstructionStatus.UnplacableRequiredComponents
	elseif self.unplacable_reason == "edge component" then
		statuses[#statuses + 1] = ConstructionStatus.UnplacableEdgeComponents
	end
end

function OpenCityConstructionController:UpdateComponentVisibility()
	local open_city = self.cursor_obj
	if not IsValid(open_city) then return end
	
	local placable, unplacable = OpenCityEntity_GetPlacableComponents(open_city:GetMap(), open_city:GetEntity(), open_city:GetVisualPos(), open_city:GetVisualAngle())
	if placable then
		self.unplacable_reason = false
		local placable_color = g_PlacementStateToColor.Placeable
		--show all placable components
		local placable_objs = OpenCityEntity_SpotsToObjects(open_city, placable)
		for i,component in ipairs(placable_objs) do
			component:SetVisible(true)
			component:SetColorModifier(placable_color)
		end
		--hide all unplacable components
		local unplacable_objs = OpenCityEntity_SpotsToObjects(open_city, unplacable)
		for i,component in ipairs(unplacable_objs) do
			component:SetVisible(false)
		end
		local entity = open_city:GetEntity()
		self.interiors_count = 0
		for comp_idx in pairs(placable) do
			local comp_class = OpenCityEntity_GetAttachClass(entity, comp_idx)
			if IsKindOfClasses(comp_class, "OpenCityComponentInterior", "OpenCityComponentRequired") then
				self.interiors_count = self.interiors_count + 1
			end
		end
		--generate new hex shape
		local shape = OpenCityEntity_GenerateHexShape(
			self.cursor_obj:GetEntity(),
			placable,
			GetEntityOutlineShape)
		self.cursor_obj.hex_shape_outline = shape
		self.template_obj_points = shape
		--generate set of hashed hexes used for showing/hiding GridTiles
		local shape_set = self.cursor_obj.hex_shape_set or { }
		self.cursor_obj.hex_shape_set = shape_set
		for k in pairs(shape_set) do
			shape_set[k] = false
		end
		for i=1,#shape do
			shape_set[xxhash64(shape[i]:xy())] = true
		end
		
		return placable, unplacable
	else
		local shape = OpenCityEntity_GenerateFullHexShape(self.cursor_obj:GetEntity(), GetEntityOutlineShape)
		self.template_obj_points = shape
		self.cursor_obj.hex_shape_set = false
		self.unplacable_reason = unplacable
		local all_components = open_city:GetAttaches("PlacementCursorAttachment")
		local blocked_color = g_PlacementStateToColor.Blocked
		for i,component in ipairs(all_components) do
			component:SetVisible(true)
			component:SetColorModifier(blocked_color)
		end
	end
end

function OpenCityConstructionController:DestroyCablesUnderneathCursor()
	local object_hex_grid = GetObjectHexGrid(self)
	local cables = HexGridShapeGetObjectList(object_hex_grid, self.cursor_obj, self.template_obj_points, "ElectricityGridElement")
	for _, cable in ipairs(cables) do
		DoneObject(cable)
	end
end

function OpenCityConstructionController:GetConstructionCostAmounts()
	local costs = ConstructionController.GetConstructionCostAmounts(self)
	
	--no modification if the open city cannot be placed
	if self.unplacable_reason then
		return costs
	end
	
	costs.Concrete = MulDivRound(costs.Concrete or 0, self.interiors_count, self.max_interiors)
	costs.Metals = MulDivRound(costs.Metals or 0, self.interiors_count, self.max_interiors)
	return costs
end

function OpenCityConstructionController:GetConsumptionAmounts()
	local consumption = ConstructionController.GetConsumptionAmounts(self)
	
	--no modification if the open city cannot be placed
	if self.unplacable_reason then
		return consumption
	end
	
	consumption.Power = MulDivRound(consumption.Power or 0, self.interiors_count, self.max_interiors)
	consumption.Water = MulDivRound(consumption.Water or 0, self.interiors_count, self.max_interiors)
	return consumption
end

function OpenCityConstructionController:Place(...)
	local map = self:GetMap()
	map:SuspendPassEdits("OpenCityConstructionController.Place")
	map:SuspendTerrainInvalidations("OpenCityConstructionController.Place")

	local result = ConstructionController.Place(self, ...)

	CreateGameTimeThread(function()
		map:ResumePassEdits("OpenCityConstructionController.Place")
		map:ResumeTerrainInvalidations("OpenCityConstructionController.Place")
	end)
	
	return result
end
