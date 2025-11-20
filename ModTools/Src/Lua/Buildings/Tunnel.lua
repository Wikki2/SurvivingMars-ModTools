GameVar("g_TunnelsAdjacency", {})
GameVar("g_LastPlacedTunnel", false) --tunnels link through this variable, it's assumed they are placed together through a construction group, and that they always come in pairs
local TunnelMask = 32768

DefineClass.TunnelBase = {
	__parents = {"ElectricityGridObject", "LifeSupportGridObject", "Building", "Holder" },

	linked_obj = false,
	on_off_button = false,
	prio_button = false,
	accumulate_dust = false,
	construction_mode = "tunnel_construction",
	force_extend_bb_during_placement_checks = 50*guim, -- 5 extra hexes

	travel_time_per_hex = 100, --ms

	registered_point = false,
	--diamond inheritance
	is_tall = false,
	MoveInside = empty_func, --this needs to be impl if tunnels can be in domes.
}

function TunnelBase:Init()
	if not g_LastPlacedTunnel then
		g_LastPlacedTunnel = self
	else
		self.linked_obj = g_LastPlacedTunnel
		g_LastPlacedTunnel.linked_obj = self
		g_LastPlacedTunnel = false
	end
end

function TunnelBase:Destroy()
	Building.Destroy(self)
	if self.linked_obj then
		Building.Destroy(self.linked_obj)
	end
end

function TunnelBase:RegPoints(unreg)
	if not self.linked_obj then
		return
	end
	local reg = not unreg
	local p1, p2 = self.registered_point, self.linked_obj.registered_point
	SetTunnelAdjacency(p1, reg and p2 or nil)
	SetTunnelAdjacency(p2, reg and p1 or nil)
end

local function TunnelHashPos(q, r)
	return q + TunnelMask * r
end

function SetTunnelAdjacency(p1, p2)
	local q, r = p1:xy()
	local h = TunnelHashPos(q, r)
	g_TunnelsAdjacency[h] = p2 or nil
end

function GetTunnelAdjacency(q, r)
	--c calls this
	local h = TunnelHashPos(q, r)
	local ret = g_TunnelsAdjacency[h]
	if not ret then return nil end
	return ret:xy()
end

function TunnelBase:GetPointToReg(obj)
	local dir = HexAngleToDirection(obj:GetAngle())
	local s_p = obj:GetShapePoints()[1]
	local x, y = HexRotate(s_p:x(), s_p:y(), dir)
	local q, r = WorldToHex(obj)
	
	return point(q + x, r + y)
end

function TunnelBase:GameInit()
	assert(self.linked_obj)
	--reg conn teleprt
	if not self.registered_point then
		self.registered_point = self:GetPointToReg(self)
		self.linked_obj.registered_point = self:GetPointToReg(self.linked_obj)
		self:RegPoints()
	end
	Notify(self, "AddPFTunnel")
	--merge grids
	self:MergeGrids("electricity")
	self:MergeGrids("water")
	--mark tunnel mask
	local supply_connection_grid = GetSupplyConnectionGrid(self)
	local conn = HexGridGet(supply_connection_grid.electricity, self.registered_point)
	HexGridSet(supply_connection_grid.electricity, self.registered_point, bor(conn, TunnelMask))
	conn = HexGridGet(supply_connection_grid.water, self.registered_point)
	HexGridSet(supply_connection_grid.water, self.registered_point, bor(conn, TunnelMask))
end

function TunnelBase:Done(done_map)
	if done_map then return end
	--clean conn grid if not cleared
	local supply_connection_grid = GetSupplyConnectionGrid(self)
	local conn = HexGridGet(supply_connection_grid.electricity, self.registered_point)
	if band(conn, TunnelMask) ~= 0 then
		HexGridSet(supply_connection_grid.electricity, self.registered_point, band(conn, bnot(TunnelMask)))
		conn = HexGridGet(supply_connection_grid.water, self.registered_point)
		HexGridSet(supply_connection_grid.water, self.registered_point, band(conn, bnot(TunnelMask)))
	end
	self:KickUnitsFromHolder()
	self:RemovePFTunnel()
	--kill friend
	if IsValid(self.linked_obj) then
		self:RegPoints(true)
		self.linked_obj.linked_obj = false
		DoneObject(self.linked_obj)
		self.linked_obj = false
	end
end

function TunnelBase:CleanTunnelMask()
	local supply_connection_grid = GetSupplyConnectionGrid(self)
	local conn = HexGridGet(supply_connection_grid.electricity, self.registered_point)
	HexGridSet(supply_connection_grid.electricity, self.registered_point, band(conn, bnot(TunnelMask)))
	conn = HexGridGet(supply_connection_grid.water, self.registered_point)
	HexGridSet(supply_connection_grid.water, self.registered_point, band(conn, bnot(TunnelMask)))
end

function TunnelBase:OnSetDemolishing(...)
	if self.linked_obj and self.linked_obj.demolishing ~= self.demolishing then
		self.linked_obj:ToggleDemolish()
	end
	return Building.OnSetDemolishing(self, ...)
end

function TunnelBase:RebuildCancel(dont_propagate)
	if not dont_propagate and self.linked_obj then
		self.linked_obj:RebuildCancel(true)
	end
	
	Building.RebuildCancel(self)
end

function TunnelBase:Rebuild()
	assert(self.destroyed)
	local group = CreateConstructionGroup("Tunnel", self:GetPos(), self:GetMap(), 2, false)
	local params1 = {construction_group = group, place_stockpile = false}
	local params2 = {construction_group = group, place_stockpile = false}
	params1.linked_obj = params2
	params2.linked_obj = params1
	table.insert(group, params1)
	table.insert(group, params2)

	Building.Rebuild(self.linked_obj, params2)
	return Building.Rebuild(self, params1)
end

function TunnelBase:OnDestroyed()
	self:RemovePFTunnel()
	self:CleanTunnelMask()
	ElectricityGridObject.OnDestroyed(self)
	LifeSupportGridObject.OnDestroyed(self)
end

function TunnelBase:MergeGrids(type_of_grid)
	local my_grid = self[type_of_grid].grid
	local his_grid = self.linked_obj[type_of_grid] and self.linked_obj[type_of_grid].grid
	if my_grid and his_grid and my_grid ~= his_grid then
		--both objs are connected in diff grids
		
		local smaller_grid = #my_grid.elements < #his_grid.elements and my_grid or his_grid
		local other_grid = smaller_grid == my_grid and his_grid or my_grid
		assert(smaller_grid ~= other_grid) --todo:rem

		local map = self:GetMap()
		local supply_connection_grid = map.supply_connection_grid
		local supply_overlay_grid = map.supply_overlay_grid
		MergeGrids(supply_overlay_grid, supply_connection_grid, other_grid, smaller_grid) --merge smaller into bigger, should be faster
	end
end

function TunnelBase:CreateElectricityElement()
	self.electricity = SupplyGridElement:new{building = self}
end

function TunnelBase:CreateLifeSupportElements()
	self.water = SupplyGridElement:new{building = self}
end

function TunnelBase:ShouldShowNotConnectedToPowerGridSign()
	return false
end

function TunnelBase:ShouldShowNotConnectedToLifeSupportGridSign()
	return false
end

function TunnelBase:ShouldShowNotConnectedToGridSign()
	return false
end

function TunnelBase:UpdateAttachedSigns()
end

function TunnelBase:AddPFTunnel()
	if not IsValid(self.linked_obj) then
		return
	end
	local start_point, entrance = self:GetEntrancePos(nil, "tunnel_entrance")
	local exit_point, exit = self.linked_obj:GetEntrancePos(nil, "tunnel_entrance")

	local tunnel_len = entrance[1]:Dist2D(exit[1])
	local enter_exit_len = entrance[1]:Dist2D(entrance[#entrance]) + exit[1]:Dist2D(exit[#exit])
	local weight = (tunnel_len/10 + enter_exit_len) * pathfind[1].terrain / const.PassTileSize

	pf.AddTunnel(self, start_point, exit_point, weight, -1)
end

function TunnelBase:RemovePFTunnel()
	pf.RemoveTunnel(self)
end

function TunnelBase:TraverseTunnel(unit, start_point, end_point, param)
	if not IsValid(self) or not IsValid(self.linked_obj) then
		return false
	end
	unit:PushDestructor(function(unit)
		local linked_obj = self.linked_obj
		if not IsValid(self) or not IsValid(linked_obj) then
			return
		end
		local entrance = self:GetEntrance(self, "tunnel_entrance")
		local exit = linked_obj:GetEntrance(nil, "tunnel_entrance")
		local tunnel_len = entrance[1]:Dist2D(exit[1])
		local travel_time = self.travel_time_per_hex * tunnel_len / const.GridSpacing

		self:LeadIn(unit, entrance)
		local unit_pos = unit:GetPos()
		if not IsValid(unit) then return end
		unit:DetachFromMap()
		local dummy_obj = false
		if IsValid(linked_obj) then
			unit:SetHolder(linked_obj)
			if camera3p.IsActive() and unit == CameraFollowObj then
				dummy_obj = PlaceObjectIn("Movable", self)
				dummy_obj:SetPos(unit_pos)
				camera3p.DetachObject(unit)
				camera3p.AttachObject(dummy_obj)
				dummy_obj:SetPos(exit[1], travel_time)
			end
			unit:SetOutside(false)
			Sleep(travel_time)
			unit:UpdateOutside()
			if dummy_obj then
				if camera3p.IsActive() then
					camera3p.DetachObject(dummy_obj)
					camera3p.AttachObject(unit)
				end
				DoneObject(dummy_obj)
			end
			if IsValid(unit) and IsValid(linked_obj) then
				unit:ExitBuilding(linked_obj, nil, "tunnel_entrance")
			end
		elseif IsValid(self) then
			unit:ExitBuilding(self, nil, "tunnel_entrance")
		end
	end)
	unit:PopAndCallDestructor()
	return true
end

function OnMsg.LoadGame()
	AllMapsForEach("map", "TunnelBase", Tunnel.AddPFTunnel )
end

function TunnelBase:GetRefundResources()
	if self.linked_obj and self.linked_obj.refund_on_salvage and self.refund_on_salvage then
		self.linked_obj.refund_on_salvage = false
	end
	
	return Building.GetRefundResources(self)
end

DefineClass.TunnelDoorWithFX = {
	__parents = { "DoorWithFX" },
}

DefineClass.TunnelConstructionSite = {
	__parents = { "ConstructionSite" },
}

function TunnelConstructionSite:Complete(...)
	if IsValid(self.linked_obj) then
		self.linked_obj.linked_obj = nil
	end
	self.linked_obj = nil
	return ConstructionSite.Complete(self, ...)
end

function TunnelConstructionSite:Done(done_map)
	if done_map then return end
	if IsValid(self.linked_obj) and not IsBeingDestructed(self.linked_obj) then
		DoneObject(self.linked_obj)
	end
end