DefineClass.MarsReservationBase = {
	__parents = {"Building"},

	poles = false,
}

function MarsReservationBase:Destroy()
	Building.OnDestroyed(self)
	DoneObjects(self.poles, "clear")
	self.city.colony.city_labels:SetLabelModifier("NaturalistHabitat_NearMarsReservation", self, nil)
end

function MarsReservationBase:GetConstructionShape()
	return GetEntityContourHexShape(self:GetEntity())
end

function MarsReservationBase:GetFlattenShape()
	return GetEntityContourHexShape(self:GetEntity())
end

-- pole index -> fences count to remove
local fence_pole_open = {
	[4] = 2,
	[26] = 2,
}

local fence_pole_removed = {}
local fence_pole_class = {}
for pole, len in pairs(fence_pole_open) do
	fence_pole_class[pole - 1] = "MarsReservation_ColumnGate_01"
	fence_pole_class[pole + len - 1] = "MarsReservation_ColumnGate_01"
	for i = pole, pole + len - 1 do
		fence_pole_removed[pole] = true
	end
end

function ObjShapeForEachHex(obj, hexes, exec)
	local center = obj:GetPos()
	local q, r = WorldToHex(center)
	local angle = obj:GetAngle()
	local hex_angle = HexAngleToDirection(angle)
	for idx, hex in ipairs(hexes) do
		local hex_x, hex_y = hex:xy()
		local x, y = HexRotate(hex_x, hex_y, hex_angle)
		local pt_q, pt_r = q + x, r + y
		local hex_center = point(HexToWorld(pt_q, pt_r))
		local result = exec(idx, hex, pt_q, pt_r, hex_center)
		if result == "break" then
			break
		end
	end
end

function MarsReservationBase:ForEachHex(obj, hexes, exec)
	ObjShapeForEachHex(obj or self, hexes, exec)
end

function MarsReservationBase:CreatePoles(obj, poles, invalid_hexes)
	obj = obj or self
	poles = poles or {}

	local is_invalid = {}
	for _, hex in ipairs(invalid_hexes) do
		is_invalid[xxhash(hex)] = true
	end

	local bbox = GetEntityBBox("MarsReservation_Fence_01")
	local len = Max(bbox:sizex(), bbox:sizey())
	
	local hexes = self:GetConstructionShape()
	-- sort contour hexes counter-clockwise
	table.sort(hexes, function(h1, h2)
		local a1 = CalcSignedAngleBetween2D(point(HexToWorld(h1:xy())), axis_x)
		if a1 < 0 then
			a1 = a1 + 360 * 60
		end
		local a2 = CalcSignedAngleBetween2D(point(HexToWorld(h2:xy())), axis_x)
		if a2 < 0 then
			a2 = a2 + 360 * 60
		end
		
		return a1 < a2
	end)

	self:ForEachHex(obj, hexes, function(idx, hex, q, r, hex_center)
		local pole = poles[hex]
		local fence = poles[pole]
		if not pole and not fence_pole_removed[idx] then
			local pole_class = fence_pole_class[idx] or "MarsReservation_Column_01"
			pole = PlaceObject(pole_class, nil, obj)
			if IsKindOf(obj, "CursorBuilding") then
				pole:ClearEnumFlags(const.efApplyToGrids | const.efCollision)
			end
			table.insert(poles, pole)
			poles[hex] = pole
			local open = fence_pole_removed[idx] or fence_pole_removed[idx - 1]
			if not open then
				fence = PlaceObject("MarsReservation_Fence_01", nil, obj)
				if IsKindOf(obj, "CursorBuilding") then
					fence:ClearEnumFlags(const.efApplyToGrids | const.efCollision)
				end
				table.insert(poles, fence)
				poles[pole] = fence
			end
			local ccs = GetCurrentColonyColorScheme()
			local palette_pole = {"train_track_base", "none", "none", "none"}
			local palette_fence = {"train_track_base", "none", "none", "none"}
			SetObjectPaletteRecursive(pole, DecodePalette(palette_pole, ccs))
			if fence then
				SetObjectPaletteRecursive(fence, DecodePalette(palette_fence, ccs))
			end
		end
		if pole then
			local invalid = is_invalid[xxhash(hex)]
			pole:SetPos(hex_center)
			pole:SetColorModifier(invalid and red or const.clrNoModifier)
			pole:SetScale(invalid and 300 or 100)
			if fence then
				fence:SetPos(hex_center)
				if idx > 1 then
					fence:Face(poles[hexes[idx - 1]] or poles[hexes[idx - 2]])
				end
				fence:SetColorModifier(invalid and red or const.clrNoModifier)
			end
		end
	end)
	local first_fence = poles[poles[hexes[1]]]
	local last_pole = poles[hexes[#hexes]]
	first_fence:Face(last_pole)

	return poles
end

function MarsReservationBase:ExcludeFromTerraforming()
	local shape = self:GetFlattenShape()
	local object_hex_grid = GetObjectHexGrid(self)
	HexGridShapeAddObject(object_hex_grid, self, shape)
	self.poles = self:CreatePoles()
end

function MarsReservationBase:IncreaseComfortNearby()
	local modifier = Modifier:new{
		id = self,
		prop = "service_comfort",
		amount = const.Buildings.MarsReservationNaturalistHabitatComfortBonus,
	}
	self.city.colony.city_labels:SetLabelModifier("NaturalistHabitat_NearMarsReservation", self, modifier)
end

function OnMsg.ConstructionComplete(bld)
	if IsKindOf(bld, "MarsReservation") then
		bld:ExcludeFromTerraforming()
		bld:IncreaseComfortNearby()
	end
end

function ObjHasVegetation(obj)
	local has_veg = false
	ObjShapeForEachHex(obj, GetEntityCombinedShape(obj:GetEntity()), function(idx, hex, q, r, hex_center)
		if DoesContainVegetationInHex(q, r) then
			has_veg = true
			return "break"
		end
	end)

	return has_veg
end
