DefineClass.DroneHubExtenderBase = {
	__parents = { "DroneNode", "ElectricityConsumer", "InteractionController"},

	properties = {},
	interaction_mode = false,
	uplink = false,

	accept_requester_connects = true,

	charging_stations = false,
	working = false,
}

function DroneHubExtenderBase:Init()
	self.charging_stations = {}
end

function DroneHubExtenderBase:GameInit()
	self:InitAttaches()
	self:UpdateWorking()
end

function DroneHubExtenderBase:Done(done_map)
	if done_map then return end
	if self.uplink then
		self:Unlink()
	end
end

function DroneHubExtenderBase:InitAttaches()
	AttachedRechargeStations.Init(self)
end

function DroneHubExtenderBase:OnSkinChanged(skin, palette)
	Building.OnSkinChanged(self, skin, palette)
	self:InitAttaches()
end

function DroneHubExtenderBase:ToggleLinkInteractionMode()
	if self.interaction_mode ~= "set_uplink" then
		local dlg = GetInGameInterfaceModeDlg()
		dlg:ActivateUnitControl(self)
		self:SetInteractionState("set_uplink")
	else
		self:SetInteractionState(false)
	end
end

function DroneHubExtenderBase:ToggleLinkInteractionMode_Update(button)
	local to_mode = self.interaction_mode ~= "set_uplink"
	button:SetIcon(to_mode and
		"UI/IconsRemaster/IPButtons/link_drone_hub_extender.tga"
		or "UI/IconsRemaster/IPButtons/cancel.tga")
	button:SetRolloverImageColor(to_mode and "blue" or "green")	
end

function DroneHubExtenderBase:CanInteractWithObject(obj)
	if not IsKindOfClasses(obj, "DroneHubExtenderBase", "DroneHubBase") or IsKindOf(obj, "AncientArtifactInterfaceBase") then
		return false
	end

	if self.interaction_mode == "set_uplink" then
		if self == obj then
			return false, T(13051, "<red>Cannot link with self</red>")
		end
		if HexAxialDistance(self, obj) > obj.work_radius then
			return false, T(13052, "<red>Extender is out of Uplink range</red>")
		end
		if not self:IsValidUplink(obj) then
			return false, T(13053, "<red>Link would cause a loop</red>")
		end
		
		if IsKindOf(obj, "DroneHubExtenderBase") then
			return true, T(13054, "Connect to Extender")
		elseif IsKindOf(obj, "DroneHubBase") then
			return true, T(13055, "Connect to Hub")
		end
	end
	
	return false
end

function DroneHubExtenderBase:CanBeControlled(mode)
	return mode == "set_uplink"
end

function DroneHubExtenderBase:IsValidUplink(uplink)
	if uplink == self then
		return false
	end
	
	for _,extender in ipairs(self.linked_extenders) do
		if not extender:IsValidUplink(uplink) then
			return false
		end
	end
	
	return true
end

function DroneHubExtenderBase:InteractWithObject(obj, mode, point)
	assert(mode == "set_uplink")
	assert(IsKindOfClasses(obj, "DroneHubBase", "DroneHubExtenderBase"))
	if self.uplink then
		self:Unlink()
	end
	self:SetUplink(obj)
	self:SetInteractionState(false)
	return true
end

function DroneHubExtenderBase:ConnectTaskRequesters()
	if self.uplink then
		self.uplink:ConnectTaskRequesters()
	end
end

function DroneHubExtenderBase:DisconnectTaskRequesters()
	if self.uplink then
		self.uplink:DisconnectTaskRequesters()
	end
end

function DroneHubExtenderBase:SetUplink(uplink)
	if self.uplink then
		self:Unlink()
	end
	
	self.uplink = uplink
	self:UpdateWorking()
	if self.working then
		self:Link(self.uplink)
	end
end

function DroneHubExtenderBase:Unlink()
	assert(self.uplink)
	table.remove_entry(self.uplink.linked_extenders, self)
	
	self:DisconnectTaskRequesters()
	self:ConnectTaskRequesters()
end

function DroneHubExtenderBase:Link(other)
	if not other.linked_extenders then 
		other.linked_extenders = {} 
	end
	
	table.insert_unique(other.linked_extenders, self)
	
	other:DisconnectTaskRequesters()
	other:ConnectTaskRequesters()
end

function DroneHubExtenderBase:GetCommandCenter()
	if self.uplink and self.working then
		return self.uplink:GetCommandCenter()
	end
end

function DroneHubExtenderBase:GetSelectionRadiusScale()
	return GetSignalBoostersSelectionRadiusScale(self)
end

function DroneHubExtenderBase:UpdateWorking()
	self:AttachSign(not IsValid(self.uplink), "SignNoConnection")
	return ElectricityConsumer.UpdateWorking(self)
end

function DroneHubExtenderBase:OnSetWorking(working)
	self:AttachSign(not working, "SignNotWorking")
	ElectricityConsumer.OnSetWorking(self, working)
	if IsValid(self.uplink) then
		if working then
			self:Link(self.uplink)
		else
			self:Unlink()
		end
	end
	
	AttachedRechargeStations.SetWorking(self.charging_stations, working)
end

function DroneHubExtenderBase:OnModifiableValueChanged(prop, old_val, new_val)
	if prop == "work_radius" and IsObjectSelected(self) then
		ChangeHexRanges(self)
	end
end

function DroneHubExtenderBase:ShowUISectionConsumption()
	if self.city.colony:IsTechResearched("AutonomousHubs") then
		return false
	end	
	return Building.ShowUISectionConsumption(self)
end

function DroneHubExtenderBase:GetWorkNotPossibleReason()
	if not IsValid(self.uplink) then
		return "NotConnectedToUplink"
	end
	
	if HexAxialDistance(self, self.uplink) > self.uplink.work_radius then
		return "UplinkOutOfRange"
	end
	return ElectricityConsumer.GetWorkNotPossibleReason(self)
end

function DroneHubExtenderBase:GetUIWarning()
	local warnings = {
		NotConnectedToUplink = T(13768, "The Extender is not connected to an Uplink"),
		UplinkOutOfRange = T(13769, "The Extender is not in the range of its Uplink"),
	}
	local reason_id = self:GetWorkNotPossibleReason()
	local warning = warnings[reason_id]
	if warning then 
		return warning, reason_id
	end	
	return ElectricityConsumer.GetUIWarning(self)
end

function OnMsg.SelectionChange()
	if not IsKindOf(SelectedObj, "DroneHubExtenderBase") then
		return
	end
	
	local current = SelectedObj.uplink
	while current do
		SelectionArrowAdd(current)
		current = current:HasMember("uplink") and current.uplink
	end
end