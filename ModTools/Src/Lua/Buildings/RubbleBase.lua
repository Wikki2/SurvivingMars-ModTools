DefineClass.RubbleBase = {
	__parents = {
		"Building",
		"TaskRequester",
	},
	flags = { efSelectable = true },

	display_name = T(13066, "Cave-in"),
	display_name_pl = T(13699, "Cave-ins"),
	description = T(13700, "Rubble that collapsed down from the ceiling. This is must be the result from an earlier Underground Marsquake."),
	
	count_as_building = false,
	clear_request = false,
	auto_connect = true,
	requires_clearing_tech = false,
	
	on_off_button = false,
	prio_button = false,
	can_refab = false,
	
	shrouded_objects = false,
	required_work_to_clear = 50 * 1000,
	clear_requested_once = false,
	
	anim_phases = 1,
	gradual_clearing_name = false,
}

function RubbleBase:GameInit()
	self.remaining_work_to_clear = self.required_work_to_clear
	
	if self.gradual_clearing_name then
		local anim_phases = 1
		local entity_name = self.gradual_clearing_name
		while IsValidEntity(entity_name .. "_" .. anim_phases) do
			anim_phases = anim_phases + 1
		end
		self.anim_phases = anim_phases - 1
	end
end

function RubbleBase:CanBeCleared()
	return true
end

function RubbleBase:CanDemolish()
	return false
end

function RubbleBase:CanGetDamagedBy(object)
	return false
end

function RubbleBase:UpdateClearingAnim()
end

function RubbleBase:DroneWork(drone, request, resource, amount)
	if request:GetActualAmount() <= 0 then
		-- ContinuousTask only runs if there is work remaining after the initial work
		self:OnClear()
		drone:SetCommand("Idle")
	else
		drone:ContinuousTask(request, amount, g_Consts.DroneBuildingRepairBatteryUse, "repairBuildingStart", "repairBuildingIdle", "repairBuildingEnd", "Repair", 
			function(drone, request)
				PlaceWasteRockAround(drone, amount)
				if request:GetActualAmount() <= 0 then
					self:OnClear()
					--drone sleeps after decrementing req amounts, in which time someone can increment it and cause infinite repair.
					--if after decrementing the req is done finish this.
					drone:SetCommand("Idle")
				else
					self:UpdateClearingAnim()
				end
			end)
	end
end

function RubbleBase:RoverWork(rover, request, resource, amount)
	local fx_work_moment = nil
	local work_time = nil
	local add_res = nil
	local reciprocal_request = nil
	local total_amount = nil
	local function PlaceRock(amount_clamped)
		if not self.clear_request then
			rover:SetCommand("Idle")
			return
		end
		
		request:AddAmount(-amount_clamped)
		PlaceWasteRockAround(rover, amount_clamped)
		if request:GetActualAmount() <= 0 then 
			self:OnClear()
		else
			self:UpdateClearingAnim()
		end
	end
	rover:ContinuousTask(request, amount, "workStart", "workIdle", "workEnd", "Repair", fx_work_moment, work_time, add_res, reciprocal_request, total_amount, PlaceRock)
end

function RubbleBase:GetEmptyStorage()
	return nil
end

function RubbleBase:ShouldShowDemolishButton()
	return false
end

function RubbleBase:RequestClear()
	if not self.clear_request then
		self.clear_requested_once = true
	
		local max_workers = 5
		self.clear_request = self:AddWorkRequest("clear_caveinrubble", self.remaining_work_to_clear, 0, max_workers)
	end
end

function RubbleBase:CancelClear()
	self:InterruptDrones(nil,function(drone) return drone.w_request == self.clear_request and drone end)
	self:DisconnectFromCommandCenters()
	self.clear_requested_once = false
	self.remaining_work_to_clear = self.clear_request:GetActualAmount()
	table.remove_entry(self.task_requests, self.clear_request)
	self.clear_request = false
	self:ConnectToCommandCenters()
	
	if self.remaining_work_to_clear <= 0 then
		self:OnClear()
	end
end

function RubbleBase:GetClearProgress()
	local remaining = self.clear_requested_once and self.clear_request:GetActualAmount() or self.remaining_work_to_clear
	return 100 - MulDivRound(remaining, 100, self.required_work_to_clear)
end

function RubbleBase:OnClear()
	for _, object in ipairs(self.shrouded_objects) do
		table.remove_entry(object.shrouding_rubble, self)
		if IsKindOf(object, "Building") then
			if IsKindOf(object, "RequiresMaintenance") then
				object:TryRequestMaintenance()
			end
			object:UpdateWorking()
		end
	end
	
	DoneObject(self)
end

function RubbleBase:SetRequiresClearingTech(required)
	self.requires_clearing_tech = required
end

function RubbleBase:ToggleRequestClear()
	if not self.clear_request then
		self:RequestClear()
	else
		self:CancelClear()
	end
end

function RubbleBase:ToggleRequestClear_Update(button)
	local cond = not self.clear_request
	button:SetIcon(cond and "UI/IconsRemaster/IPButtons/clear_cave-in.tga" or "UI/IconsRemaster/IPButtons/cancel.tga")
	button:SetRolloverImageColor(cond and "blue" or "green")	
	button:SetRolloverTitle(not self.clear_request and T(13067, "Clear rubble") or T(3687, "Cancel"))
end