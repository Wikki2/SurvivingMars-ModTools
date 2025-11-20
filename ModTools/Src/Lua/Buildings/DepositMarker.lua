DefineClass.DepositMarker = {
	__parents = { "EditorMarker", "VegetationObstructor" },
	entity = "Hex1_Placeholder",
	resource = "",
	properties = {
		{ category = "Debug", id = "Deposit",                               editor = "object", default = false, developer = true, read_only = true, dont_save = true },
		{ category = "Debug", id = "dbg_feature",     name = "Feature",     editor = "object", default = false, developer = true },
		{ category = "Debug", id = "dbg_cluster",     name = "Cluster",     editor = "number", default = -1,    developer = true },
		{ category = "Debug", id = "dbg_cluster_pos", name = "Cluster Pos", editor = "point",  default = false, developer = true },
		{ category = "Debug", id = "dbg_prefab",      name = "Prefab",      editor = "text",   default = "",    developer = true },	},
	is_placed = false,
	placed_obj = false, -- can still be false if is_placed = true, means the placement was obstructed and the deposit is lost
	depth_layer = 0,
	new_pos_if_obstruct = true,
	vo_rem_on_done = false,
}

function DepositMarker:Init()
	self:SetScale(110)
	local city = GetCity(self)
	if city then
		city:AddToLabel(self.class, self)
	end
end

function DepositMarker:Done(done_map)
	if done_map then return end
	local city = GetCity(self)
	if city then
		city:RemoveFromLabel(self.class, self)
	end
end

function DepositMarker:GetDeposit()
	return self.placed_obj
end

function DepositMarker:GetObstructionRadius()
	return const.DepositObstructMaxRadius
end

function DepositMarker:EditorGetText()
	return self.class .. " " .. self.resource
end

function DepositMarker:GetDepthClass()
	return "surface"
end

function FindUnobstructedDepositPos(marker, dont_move_if_obstruct)
	local city = GetCity(marker)
	assert(city.MapArea)
	assert(not marker.is_placed)
	
	-- don't spawn deposits on top of other deposits
	local function IsBlockedByDeposit(marker, pos_x, pos_y)
		local block_range = IsKindOf(marker, "SurfaceDepositMarker") and 1 or 2
		return marker:MapCount(point(pos_x, pos_y), const.HexSize * block_range, "Deposit") > 0
	end

	-- check for buildings on the required position, don't place surface deposits if buildings are in the way
	local orig_x, orig_y = marker:GetVisualPosXYZ()
	local mx, my = orig_x, orig_y
	local radius = marker:GetObstructionRadius()
	local IsDepositObstructed = IsDepositObstructed	
	local map = marker:GetMap()
	local object_hex_grid = map.object_hex_grid
	local obstructed = not terrain.IsPassable(map, mx, my) or IsDepositObstructed(object_hex_grid, mx, my, radius) or IsBlockedByDeposit(marker, mx, my)
	local moved_to_unobstructed = false
	if obstructed and marker.new_pos_if_obstruct and not dont_move_if_obstruct then
		local GetMapSectorXY = GetMapSectorXY
		local sector = GetMapSectorXY(city, mx, my)
		local sx, sy
		local buildable_grid = map.buildable
		
		local f_continue = function(qi, ri)
			local xi, yi = HexToWorld(qi, ri)
			if not terrain.IsPassable(map, xi, yi) or IsDepositObstructed(object_hex_grid, xi, yi, radius) or IsBlockedByDeposit(marker, xi, yi) then
				return true -- would continue searching in that directon
			end
			
			if GetMapSectorXY(city, xi, yi) ~= sector then
				if not sx then
					sx, sy = xi, yi
				end
				return "wrong" -- would stop searching in that directon
			end
		end
		
		local max_depth = GetMapSectorTileSize(map) / const.GridSpacing
		local x, y = FindBuildableAround(object_hex_grid, buildable_grid, mx, my, f_continue, max_depth, "wrong")
		
		if x then
			obstructed = false
			moved_to_unobstructed = true
			mx, my = x, y
		else
			mx, my = sx, sy
		end
	end
	
	if not mx or not my then
		mx, my = orig_x, orig_y
	end

	return mx, my, obstructed, moved_to_unobstructed
end

function DepositMarker:PlaceDeposit(dont_move_if_obstruct)
	local city = GetCity(self)
	assert(city.MapArea)
	if not self.is_placed then
		local ix, iy = self:GetVisualPosXYZ()
		local initial_sector = GetMapSectorXY(city, ix, iy)
		local x, y, obstructed, moved_to_unobstructed = FindUnobstructedDepositPos(self, dont_move_if_obstruct)
		local sector = GetMapSectorXY(city, x, y)
		if obstructed then
			if self.new_pos_if_obstruct and not dont_move_if_obstruct then
				if sector ~= initial_sector then
					StoreErrorSource(self, "Failed to find a new place in the same sector!")
				else
					StoreErrorSource(self, "Failed to find a new place on the map!")
				end
			end
		elseif moved_to_unobstructed then
			self:SetPos(x, y, const.InvalidZ)
			--print(string.format("%s Obstructed: moved to (%d, %d)", self.class, x, y))
		end

		self.placed_obj = not obstructed and self:SpawnDeposit()
		self.is_placed = true
		if sector then
			sector:RegisterDeposit(self) -- for deposits which got spawned later by means other than exploration
		end
		if IsValid(self.placed_obj) then
			self.placed_obj.marker = self
			self.placed_obj:SetPos(x, y, const.InvalidZ)
			if IsKindOf(self.placed_obj, "SubsurfaceDeposit") then
				local map = self:GetMap()
				local mapdata = map.mapdata
				self.placed_obj:SetAngle(mapdata and (mapdata.OverviewOrientation * 60) or 0)
			else
				self.placed_obj:SetAngle(self:GetAngle())
			end
		end
	end
	return self.placed_obj
end

function DepositMarker:SpawnDeposit() -- override this for the actual code which spawns the deposit
end

function DepositMarker:GetEstimatedAmount()
	return 0
end

function DepositMarker:DbgTestProximityDeposits()
	if (self.resource or "") == "" then
		return
	end

	local rmg = GetRandomMapGenerator()
	if not rmg then
		return
	end
	
	local res_preset_name = rmg["ResPreset_" .. self.resource]
	local preset = FindPreset("ResourcePreset", res_preset_name)
	assert(preset)

	local repulse_same = preset.RepulseSame
	local repulse_same_layer = preset.RepulseSameLayer
	local repulse_all = preset.RepulseAll
	local repulse_radius = Max(repulse_same, repulse_same_layer, repulse_all)
	local map = self:GetMap()
	map:MapForEach(self, repulse_radius, "DepositMarker", function(marker)
		if self == marker or (self.dbg_cluster and self.dbg_cluster == marker.dbg_cluster) then
			return
		end

		local pos = self.dbg_cluster_pos or self:GetPos()
		local marker_pos = marker.dbg_cluster_pos or marker:GetPos()
		local dist = pos:Dist2D(marker_pos)
		local check_dist
		local dist_type
		if self.depth_layer ~= marker.depth_layer then
			check_dist = repulse_all
			dist_type = "Repulse All"
		else
			dist_type = self.resource == marker.resource and "Repulse Same" or "Repulse Same Layer"
			check_dist = dist_type == "Repulse Same" and repulse_same or repulse_same_layer
		end
		if dist <= check_dist then
			StoreErrorSource(self, string.format("%s(Layer: %d, Cluster: %d, %s) too close to %s(Layer: %d, Cluster: %d, %s) at %s: %d<=%d(%s)",
				self.resource, self.depth_layer, self.dbg_cluster, tostring(self.dbg_cluster_pos or "No Cluster"),
				marker.resource, marker.depth_layer, marker.dbg_cluster, tostring(marker.dbg_cluster_pos or "No Cluster"),
				tostring(marker:GetPos()), dist, check_dist, dist_type))
		end
	end)
end
