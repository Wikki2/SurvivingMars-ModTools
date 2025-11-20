if FirstLoad then
	TunnelGroups = {}
end

DefineClass.TunnelMarker =
{
	__parents = {"PFTunnel", "Shapeshifter", "EditorMarker" },
	properties = {
		{ category = "Tunnel", id = "TunnelId",   editor = "combo", default = "", items = FuncResolver("GetTunnelGroups") },
		{ category = "Tunnel", id = "ConnectTo",  editor = "choice", default = false, items = FuncResolver("GetTunnelGroups") },
		{ category = "Tunnel", id = "TunnelCost", editor = "number", default = 0, scale = "m" },
		{ category = "Tunnel", id = "TunnelType", editor = "flags", default = -1, items = FuncResolver("GetPFTunnelsNames") },
	},
	targets = false,
	entity = "WayPoint",
}

function TunnelMarker:TraverseTunnel(unit, end_point, param)
	unit:TunnelGoto(end_point)
	return true
end

function TunnelMarker:EditorGetText()
	return self.TunnelId
end

function TunnelMarker:EditorGetTextColor()
	return self:GetColorModifier()
end

function TunnelMarker:PostLoad()
	if Maps[self].MapPassable then
		self:AddPFTunnel()
	end
end

function TunnelMarker:SetTunnelId(id)
	self:UnregisterFromGroup()
	self.TunnelId = id
	self:RegisterInGroup()
end

function TunnelMarker:UnregisterFromGroup()
	local id = self.TunnelId
	local group = id ~= "" and TunnelGroups[id]
	if group and group[self] then
		group:remove(self)
	end
end

function TunnelMarker:RegisterInGroup()
	local id = self.TunnelId
	if id ~= "" then
		local group = TunnelGroups[id]
		if not group then
			TunnelGroups[id] = sync_set(self)
		elseif not group[self] then
			group:insert(self)
		end
	end
end

function TunnelMarker:GetTargets()
	local id = self.ConnectTo or self.TunnelId
	return id ~= "" and TunnelGroups[id]
end

function TunnelMarker:AddPFTunnel()
	pf.RemoveTunnel(self)
	for _, target in ipairs(self:GetTargets()) do
		self:AddTunnelTo(target)
	end
end

function TunnelMarker:AddTunnelTo(target)
	return pf.AddTunnel(self, self, target, self.TunnelCost, self.TunnelMask)
end

function TunnelMarker:RemTunnelTo(target)
	return pf.RemoveTunnel(self, self, target, self.TunnelMask)
end

function TunnelMarker:ShowConnections(show)
	self:DestroyAttaches(function(a) 
		return a:IsKindOf("ProcRenderable") and not a:IsKindOf("ProcText")
	end)
	if show and IsEditorActive() and self:IsValidPos() then
		local pos = self:GetVisualPos()
		local color = self:GetColorModifier()
		for _, target in ipairs(self:GetTargets()) do
			if target ~= self then
				local posi = target:GetVisualPos()
				local order = target.TunnelId < self.TunnelId or target.TunnelId == self.TunnelId and pos < posi
				local offset = order and 5*guic or -5*guic
				self:Attach(PlacePolyLineProc(self, {pos:AddZ(offset), posi:AddZ(offset)}, color, nil, false, self:GetPos()))
			end
		end
	end
end

function TunnelMarker:GetTunnelGroups()
	return table.keys(TunnelGroups, true)
end

function OnMsg.LoadGame()
	for _, map in ipairs(LoadedMaps) do
		local markers = map:MapGet("map", "TunnelMarker")
		for _, obj in ipairs(markers) do
			obj:RegisterInGroup()
		end
		for _, obj in ipairs(markers) do
			obj:AddPFTunnel()
		end
	end
end

function OnMsg.NewMapPassable(map)
	map:MapForEach("map", "TunnelMarker", function(obj, map)
		obj:AddPFTunnel()
	end)
end

function OnMsg.DoneMap(map)
	map:MapForEach("map", "TunnelMarker", function(obj, map)
		obj:UnregisterFromGroup()
	end)
end

function TunnelMarker:UpdateTunnels()
	if not Maps[self].MapPassable then
		return
	end
	
	self:AddPFTunnel()
	self:ShowConnections(true)
		
	for _, target in ipairs(self:GetTargets()) do
		if target:IsConnectedTo(self) then
			pf.RemoveTunnel(target)
			target:AddPFTunnel()
			target:ShowConnections(true)
		end
	end
end

function TunnelMarker:EditorCallbackMove()
	self:MoveToPassable()
	self:UpdateTunnels()
end

function TunnelMarker:MoveToPassable()
	self:SetPos(terrain.FindPassable(self, self))
end

function TunnelMarker:EditorCallbackPlace()
	if self.TunnelId == "" then
		local max_id = 0
		for id, group in pairs(TunnelGroups) do
			max_id = Max(max_id, tonumber(id))
		end
		self.TunnelId = tostring(max_id + 1)
	end
	self:MoveToPassable()
	self:UpdateTunnels()
end

function TunnelMarker:EditorCallbackDelete()
	for _, target in ipairs(self:GetTargets()) do
		if target:IsConnectedTo(self) then
			target:RemTunnelTo(self)
		end
	end
end

function TunnelMarker:IsConnectedTo(target)
	return self ~= target and (self.ConnectTo or self.TunnelId) == target.TunnelId
end

function TunnelMarker:EditorEnter()
	self:ShowConnections(true)
end
 
function TunnelMarker:EditorExit()
	self:ShowConnections(false)
end

function TunnelMarker:OnEditorSetProperty(prop_id, old_value, ged, multi)
	if prop_id == "TunnelId" then
		if old_value ~= "" then
			for _, obj in ipairs(TunnelGroups[old_value]) do
				obj:RemTunnelTo(self)
				obj:ShowConnections(true)
			end
		end
		self:EditorTextUpdate()
		self:AddPFTunnel()
		self:ShowConnections(true)
	elseif prop_id == "ConnectTo" then
		self:AddPFTunnel()
		self:ShowConnections(true)
	end
end