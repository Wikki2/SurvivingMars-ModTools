----- Mars-specific overrides

GameVar("TaskResourceIdx", {}) -- kept for savegame compatibility
TaskRequestToResIdx = {} -- savegame compatibility - keeps a mapping between task requests and their resource index

local rfWork              = const.rfWork
local rfSupply            = const.rfSupply
local rfDemand            = const.rfDemand
local rfCanExecuteAlone   = const.rfCanExecuteAlone
local rfPostInQueue       = const.rfPostInQueue
local rfPostInQueueFlags  = rfDemand + rfWork + rfCanExecuteAlone + rfPostInQueue

if Platform.developer then
	LogTaskRequests = false
	GameVar("TaskRequestRegistry", false)		
	GameVar("TaskRequestEventLog", false)
	GameVar("TaskRequestSupplyRegistry", false)
	GameVar("TaskRequestDemandRegistry", false)
end

Request_New = MarsRequest_New

function OnMsg.PersistGatherPermanents(permanents)
	local meta = Request_GetMeta()
	permanents["TaskRequest.GetFreeUnitSlots"] = meta.GetFreeUnitSlots
end

function ShouldPostRequestInQueue(request)
	return request:IsAnyFlagSet(rfPostInQueueFlags)
end

TaskRequestHub.accept_requester_connects = false

local Request_FindDemand_C = Request_FindDemand
function TaskRequestHub:FindDemandRequest(requester, resource, amount, min_priority, ignore_flags, required_flags, requestor_prio, exclude_building, measure_from, max_dist)
	assert(self.under_construction)
	return Request_FindDemand_C(
		requester, self.demand_queues, self.under_construction, self.restrictor_tables, resource, amount,
		min_priority, ignore_flags, required_flags, requestor_prio,
		exclude_building, requester.unreachable_buildings, measure_from, max_dist)
end

local Request_FindSupply_C = Request_FindSupply
function TaskRequestHub:FindSupplyRequest(requester, resource, amount, min_priority, ignore_flags, required_flags, exclude_building, measure_from, max_dist)
	return Request_FindSupply_C(
		requester, self.supply_queues, resource, amount,
		min_priority, ignore_flags, required_flags,
		exclude_building, requester.unreachable_buildings,
		measure_from, max_dist)
end

local Request_FindTask_C = Request_FindTask
function TaskRequestHub:FindTask(agent, flags)
	local request_lap, request, pair_request, resource, amount, priority = Request_FindTask_C(
		self.priority_queue, self.supply_queues, self.demand_queues,
		self.under_construction, self.restrictor_tables,
		ResourceUnits, agent and agent.unreachable_buildings, flags)
	if request_lap then
		local time = GameTime()
		self.lap_time = time - self.lap_start
		self.lap_start = time
	end
	return request, pair_request, resource, amount, priority
end

--[[@@@
@class TaskRequest
TaskRequests are Lua userdata objects that represent drone tasks. For example all resources that a drone can take are represented as supply task requests, while all buildings that require resources represent this need through demand task requests. A third type of a task request is the work request, where a drone is needed to perform a certain amount of work. The amount of work is specified in the request itself. While drones work with task requests, finding and assigning requests is done by DroneControl objects (Drone Hub, RCRover, etc.). The [TaskRequester](LuaFunctionDoc_TaskRequester.md.html) class provides facilities for task request management. All [Buildings](LuaFunctionDoc_Building.md.html) are task requesters. Resource amounts represented in requests are integers, generally scaled by const.ResourceScale (1000 at the time of writing).
--]]

--[[@@@
@class TaskRequester
Tha TaskRequester class helps manage drone [TaskRequests](LuaFunctionDoc_TaskRequest.md.html).
--]]

TaskRequester.__parents = {"BaseBuilding"}
TaskRequester.supply_dist_modifier = 100 -- modifier (percentage) of the distance when considering this supply (0-255)

--[[@@@
TaskRequester callback called in the object's game init thread. Useful for initializing the object's [TaskRequests](LuaFunctionDoc_TaskRequest.md.html).

@function void TaskRequester@CreateResourceRequests()
@result void
--]]

function TaskRequester:CreateResourceRequests()
end

--[[@@@
Creates a [TaskRequest](LuaFunctionDoc_TaskRequest.md.html) with the given properties, and adds it to the task_requests table so it is visible to DroneControl objects. The building needs to re-connect to DroneControl objects if the state of the task_requests table changes. Alternatively, requests may be created before connecting, in the CreateTaskRequests callback for example. This function creates a work request and automatically adds the flags designating it as such.

@function TaskRequest TaskRequester@AddWorkRequest(string resource, int amount[, int flags, int max_units])
@param string resource - Resource id for this request. For a work request this can be any string, such as "clean", "repair", etc.
@param int amount - The amount of work the drone has to do to finish this request. Drones do about 5000 work per second, defined by DroneResourceUnits.repair.
@param int flags - Optional. The flags of the request. The flags rfPostInQueue and rfWork are automatically added to work requests created with this function.
@param int max_units - Optional. The max number of drones that can do this request simultaneously.
@result TaskRequest result - The created request.
--]]
function TaskRequester:AddWorkRequest(resource, amount, flags, max_units)
	flags = bor(flags or 0, rfWork, rfPostInQueue)
	return self:AddRequest(resource, amount, flags, max_units)
end

--[[@@@
Creates a [TaskRequest](LuaFunctionDoc_TaskRequest.md.html) with the given properties, and adds it to the task_requests table so it is visible to DroneControl objects. The building needs to re-connect to DroneControl objects if the state of the task_requests table changes. Alternatively, requests may be created before connecting, in the CreateTaskRequests callback for example. This function creates a demand request and automatically adds the flags designating it as such.

@function bool TaskRequester@AddDemandRequest(string resource, int amount[, int flags, int max_units])
@param string resource - Resource id for this request. For resource request this is the string id of any resource defined in the Resources Lua table.
@param int amount - The amount of resource this request represents.
@param int flags - Optional. The flags of the request. The flags rfPostInQueue and rfDemand are automatically added to demand requests created with this function.
@param int max_units - Optional. The max number of drones that can do this request simultaneously.
@result TaskRequest result - The created request.
--]]
function TaskRequester:AddDemandRequest(resource, amount, flags, max_units, desired_amount)
	flags = bor(flags or 0, rfDemand, rfPostInQueue)
	return self:AddRequest(resource, amount, flags, max_units, desired_amount)
end

--[[@@@
Creates a [TaskRequest](LuaFunctionDoc_TaskRequest.md.html) with the given properties, and adds it to the task_requests table so it is visible to DroneControl objects. The building needs to re-connect to DroneControl objects if the state of the task_requests table changes. Alternatively, requests may be created before connecting, in the CreateTaskRequests callback for example. This function creates a supply request and automatically adds the flags designating it as such.

@function bool TaskRequester@AddSupplyRequest(string resource, int amount[, int flags, int max_units])
@param string resource - Resource id for this request. For resource request this is the string id of any resource defined in the Resources Lua table.
@param int amount - The amount of resource this request represents.
@param int flags - Optional. The flags of the request. The flags rfPostInQueue and rfSupply are automatically added to demand requests created with this function.
@param int max_units - Optional. The max number of drones that can do this request simultaneously.
@result TaskRequest result - The created request.
--]]
function TaskRequester:AddSupplyRequest(resource, amount, flags, max_units, desired_amount)
	flags = bor(flags or 0, rfSupply)
	return self:AddRequest(resource, amount, flags, max_units, desired_amount)
end

function TaskRequester:CreateRequest(resource, amount, flags, max_units, desired_amount)
	return Request_New(self, resource, amount, flags, max_units or -1, desired_amount or 0, self.supply_dist_modifier)
end

function TaskRequester:SetPriority(priority)
	if self.priority == priority then return end
	self:Gossip("Priority", priority)
	if priority ~= 2 then
		HintDisable("HintPriority")
	end
	for _, center in ipairs(self.command_centers) do
		center:RemoveBuilding(self, self.priority, priority)
	end
	self.priority = priority
	for _, center in ipairs(self.command_centers) do
		center:AddBuilding(self)
	end
	
	if not IsKindOf(self, "ResourceStockpileBase") then
		local stockpiles = self:GetAttaches("ResourceStockpileBase")
		for i = 1, #stockpiles do
			if stockpiles[i].has_demand_request or stockpiles[i].has_supply_request then
				stockpiles[i]:SetPriority(priority)
			end
		end
	end
	
	self:UpdateNotWorkingBuildingsNotification()
end

function TaskRequester:ShouldShowNotWorkingNotification()
	return self.priority > 1 and BaseBuilding.ShouldShowNotWorkingNotification(self)
end

function dbg_TestAttachedStockPriorities(map, class)
	class = class or "Building"
	map:MapForEach(true, class,
		function(o)
			local stockpiles = o:GetAttaches("ResourceStockpileBase")
			for i = 1, #stockpiles do
				if stockpiles[i].has_demand_request or stockpiles[i].has_supply_request then
					assert(stockpiles[i].priority == o.priority, "Building/stockpile priority mismatch.")
				end
			end
		end)
end

----- UI

function TaskRequester:TogglePriority(change)
	local next_priority = self.priority + change
	if next_priority > const.MaxBuildingPriority then
		next_priority = 1
	elseif next_priority < 1 then
		next_priority = const.MaxBuildingPriority
	end
	self:SetPriority(next_priority)
	RebuildInfopanel(self)
end

local PriorityNames = {
	T(4862, "Low"),
	T(646, "Medium"),
	T(4863, "High"),
}
function TaskRequester:GetUIPriority()
	return PriorityNames[self.priority] or PriorityNames[1]
end

function TaskRequester:GetUIStatusOverrideForWorkCommand(request, drone)
	return nil
end
----- Drone and Rover functions

function TaskRequester:DroneCanApproach(drone, resource)
	return drone:CanReachBuildingSpot(self, drone.work_spot_task)
end

function TaskRequester:DroneApproach(drone, resource)
	return drone:GotoBuildingSpot(self, drone.work_spot_task)
end

function TaskRequester:DroneWork(drone, request, resource, amount)
	Sleep(1000)
end

function TaskRequester:DroneLoadResource(drone, request, resource, amount)
end

function TaskRequester:DroneUnloadResource(drone, request, resource, amount)
end

function TaskRequester:RoverWork(rover, request, resource, amount)
end

function TaskRequester:FindDroneNodes()
	local filter = function (node, building, dist_obj)
		return node.work_radius >= HexAxialDistance((dist_obj or building), node)
	end
	
	return self:MapGet(self, "hex", const.CommandCenterMaxRadius, "DroneNode", filter, self)
end

function TaskRequester:ConnectToCommandCenters()
	self:ConnectToBuildingCommandCenters(self)
end

function TaskRequester:ConnectToBuildingCommandCenters(building)
	-- self:AddCommandCenter(center) is already protected against adding an already existing center
	local dome = IsObjInDome(building)
	if dome and dome.command_centers then
		for _, center in ipairs(dome.command_centers) do
			self:AddCommandCenter(center)
		end
		return
	end

	for _, node in ipairs(self:FindDroneNodes()) do
		self:AddCommandCenter(node:GetCommandCenter())
	end

	-- AncientArtifactInterfaceBase support
	for _, base in ipairs(self:GetMap().City.labels.AncientArtifactInterfaceBase) do
		self:AddCommandCenter(base)
	end
end

local function fallback_functor(o)
	return o
end

function TaskRequester:InterruptDrones(command_center_filter, drone_filter, on_drone_interrupted_callback)
	--iterates through all command centers of the TaskRequestor and all drones of each command center that passes the command_center_filter filter function
	--each drone that passes drone_filter filter function will have the "Reset" command set, and on_drone_interrupted_callback will be called
	--with the drone in question
	command_center_filter = command_center_filter or fallback_functor
	drone_filter = drone_filter or fallback_functor
	on_drone_interrupted_callback = on_drone_interrupted_callback or fallback_functor
	
	for i = 1, #self.command_centers do
		local cc = command_center_filter(self.command_centers[i])
		if cc then
			cc.no_requests_time = nil
			for j = 1, #cc.drones do
				local drone = drone_filter(cc.drones[j])
				if drone then
					assert(drone.command ~= "Embark")
					drone:SetCommand("Reset")
					if on_drone_interrupted_callback(drone) == "break" then
						break
					end
				end
			end
		end
	end
end

function TaskRequester:OnAddedByControl(control)
end

function TaskRequester:OnRemovedByControl(control)
end

function TaskRequester:ChangeDeficit(resource, amount)
	local container = self.command_centers
	for i = 1, #container do
		local cc = container[i]
		local t = cc.deficit_table
		t[resource] = t[resource] - amount
	end
end

function LogTaskRequestEvent(event, request, unit, amount)
	if not Platform.developer then
		return
	end

	if IsValid(unit) then
		TaskRequestEventLog[#TaskRequestEventLog + 1] = string.format("[%d] %s %s(%d, %s) to %s for %d units",
			GameTime(), event, unit.class, unit.handle, tostring(unit.command), request:__tostring(), amount)
	else
		TaskRequestEventLog[#TaskRequestEventLog + 1] = string.format("[%d] %s %s", GameTime(), event, request:__tostring())
	end
	--print(TaskRequestEventLog[#TaskRequestEventLog])
end

function UnitTaskRequestLog(unit)
	local log = table.ifilter(TaskRequestEventLog, function(idx, line)
		return string.find(line, string.format("%d, ", unit.handle))
	end)
	return log
end

function RequestAssignUnit(request, unit, amount)
	local res = request:AssignUnit(amount)
	if Platform.developer and res and TaskRequestRegistry then
		local assigned = TaskRequestRegistry[request] or {}
		TaskRequestRegistry[request] = assigned
		LogTaskRequestEvent("assign", request, unit, amount)
		assert(not assigned[unit], string.format("unit is already assigned (%s)", TaskRequestEventLog[#TaskRequestEventLog]))
		

		if not IsKindOf(unit, "Train") then 
			-- trains are allowed to assign themselves to multiple requests simultaneously as they carry resources for multiple destinations at the same time
			local registry
			if request:IsAnyFlagSet(const.rfDemand) then
				local existing = TaskRequestDemandRegistry and TaskRequestDemandRegistry[unit]
				if existing and not IsValid(existing:GetSource()) then
					existing = nil
				end
				if existing then
					assert(false, string.format("unit is already assigned to different request (%s), new request: %s", existing:__tostring(), request:__tostring()))
				end
				if TaskRequestDemandRegistry then
					TaskRequestDemandRegistry[unit] = request
				end
			end
			if request:IsAnyFlagSet(const.rfSupply) then
				local existing = TaskRequestSupplyRegistry and TaskRequestSupplyRegistry[unit]
				if existing and not IsValid(existing:GetSource()) then
					existing = nil
				end
				if existing then
					assert(false, string.format("unit is already assigned to different request (%s), new request: %s", existing:__tostring(), request:__tostring()))
				end
				if TaskRequestSupplyRegistry then
					TaskRequestSupplyRegistry[unit] = request
				end
			end
		end
		assigned[unit] = amount
	end
	return res
end

function RequestUnassignUnit(request, unit, amount, ...)
	request:UnassignUnit(amount, ...)
	if Platform.developer and TaskRequestRegistry then
		local assigned = TaskRequestRegistry[request]
		LogTaskRequestEvent("unassign", request, unit, amount)
		assert(assigned and assigned[unit] == amount, string.format("unexpected unassign (%s)", TaskRequestEventLog[#TaskRequestEventLog]))
		if assigned then
			assigned[unit] = nil
		end
		if request:IsAnyFlagSet(const.rfDemand) then
			TaskRequestDemandRegistry[unit] = nil
		end
		if request:IsAnyFlagSet(const.rfSupply) then
			TaskRequestSupplyRegistry[unit] = nil
		end
	end
end

function RequestUnitFulfill(request, unit, amount)
	local res = request:Fulfill(amount)
	if Platform.developer and res and TaskRequestRegistry then
		local assigned = TaskRequestRegistry[request]
		LogTaskRequestEvent("fulfill", request, unit, amount)
		assert(assigned and assigned[unit] == amount, string.format("unexpected fulfill (%s)", TaskRequestEventLog[#TaskRequestEventLog]))
	end
	return res
end

function Request_OnGameObjReplaced(new_obj)
	if not Platform.developer then
		-- TaskRequestRegistry is behind Platform.developer
		return
	end
	for request, assigned in pairs(TaskRequestRegistry) do
		for obj, amount in pairs(assigned) do
			if new_obj.handle == obj.handle then
				assigned[obj] = nil
				assigned[new_obj] = amount
				break -- can't be registered twice on the same request
			end
		end
	end
end


function OnMsg.NewGame()
	if Platform.developer and LogTaskRequests then
		TaskRequestRegistry = {}
		TaskRequestEventLog = {}
		TaskRequestSupplyRegistry = {}
		TaskRequestDemandRegistry = {}
	end
end

function SavegameFixups.FixRequestResourceNames()
	for req, idx in pairs(TaskRequestToResIdx) do
		req:FixResourceName(idx)
	end
	table.clear(TaskRequestToResIdx)
end