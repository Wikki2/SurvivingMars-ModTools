function ExpandToxicPools(chance)
	MainMap:MapForEach("map", "ToxicPool", ToxicPool.TryExpand, chance)
end

function PlaceToxicPool(pos)
	--print("placing ToxicPool")
	local pool = PlaceObjectIn("ToxicPool", MainMap)
	pos = pos or GetRandomPassable(MainMap)
	pool:SetPos(pos)
	return pool
end

local toxic_pool_sizes = { 7, 12, 20 }
local toxic_pool_stages_count = #toxic_pool_sizes
local toxic_pool_entities = { "DecToxicPool_01", "ToxicPool_01", "ToxicPool_02" }
assert(#toxic_pool_sizes == #toxic_pool_entities)

local cube_directions = {
	{ 1, -1, 0}, { 1, 0, -1}, {0,  1, -1},
	{-1,  1, 0}, {-1, 0,  1}, {0, -1,  1},
}

local function cube_direction(direction)
	local dir = cube_directions[direction]
	return dir[1], dir[2], dir[3]
end

local function cube_neighbor(x, y, z, direction)
	local dirx, diry, dirz = cube_direction(direction)
	return x + dirx, y + diry, z + dirz
end

local function for_each_hex(radius, fn, ...)
	fn(0, 0, 0, 0, ...)
    for r=1,radius do
		local x, y, z = cube_direction(5)
		x, y, z = x*r, y*r, z*r
		for dir=1,6 do
			for i=1,r do
				fn(x, y, z, r, ...)
				x, y, z = cube_neighbor(x, y, z, dir)
			end
		end
	end
end

local point = point
local function generate_hex_circle(radius)
	local circle = { }
	for_each_hex(radius, function(x, y, z, r, circle)
		circle[#circle + 1] = point(x, y)
	end, circle)
	return circle
end

--cache circles and reuse them, as each point causes a new allocation
local hex_circles = { }
for i=1,toxic_pool_stages_count do
	local radius = toxic_pool_sizes[i]
	hex_circles[i] = generate_hex_circle(radius)
end

local toxic_pool_stages = { }
for i=1,toxic_pool_stages_count do
	toxic_pool_stages[i] = {
		grid_shape = hex_circles[i],
	}
end

UndefineClass("ToxicPool")
DefineClass.ToxicPool = {
	__parents = { "SelectableWithParticles", "GridObject", "CityObject", "TaskRequester", "InfopanelObj" },
	snap_to_grid = true,
	prio_button = true,
	priority = 1,

	stage = 1,
	
	decal = false,
	clean_request = false,
	clean_amount_per_stage = 50*const.ResourceScale,
	thread = false,
	tick_time = const.HourDuration / 5,
	
	ip_template = "ipToxicPool",
	DisplayName = T(12025, "Toxic Pool"),
	display_name_pl = T(12026, "Toxic Pools"),
	description = T(12027, "Lowers Soil Quality and kills vegetation."),
	display_icon = "UI/IconsRemaster/Buildings/toxic_pool.png",
	
	splat_shape = false,
	splat_count = 0,
}

function ToxicPool:Init()
	local decal = PlaceObjectIn("ToxicPoolDecal", self)
	decal:SetPos(self:GetVisualPos())
	decal:ChangeEntity(toxic_pool_entities[self.stage])
	decal:SetBaked(true)
	self:Attach(decal, self:GetSpotBeginIndex("Origin"))
	decal:SetAttachAngle(AsyncRand(360*60))
	self.decal = decal
end

function ToxicPool:GameInit()
	if g_RainDisaster == "toxic" then
		self:SetCleanRequestEnabled(false)
	end
	
	self.city:AddToLabel("ToxicPool", self)
	self:ApplySoilEffect()
	self.thread = CreateGameTimeThread(self.UpdateThread, self)
end

function ToxicPool:UpdateThread()
	while true do
		Sleep(self.tick_time)
		self:ApplySoilEffect()
	end
end

function ToxicPool:ConnectToCommandCenters()
	local rad = (toxic_pool_sizes[self.stage] + 1) * const.GridSpacing + const.CommandCenterMaxRadius * const.GridSpacing
	self:MapForEach(self:GetPos(), rad, "DroneControl", DroneControl.ConnectToxicPools)
end

function ToxicPool:Done(done_map)
	DeleteThread(self.thread)
	self.thread = nil
	if done_map then return end
	self.city:RemoveFromLabel("ToxicPool", self)
end

ToxicPool.Random = CityObject.Random

function ToxicPool:IsOutsideCommandRange(ignore_cg)
	for _, cc in ipairs(self.command_centers) do
		if cc.working then
			return false
		end
	end
	return true
end

function ToxicPool:GetUIWarning()
	if g_RainDisaster == "toxic" then
		return T(12200, "Can't be cleared during Toxic Rains.")
	elseif self:IsOutsideCommandRange() then
		return GetNotWorkingWarningText("NoCommandCenter"), "NoCommandCenter"
	end
end

function ToxicPool:TogglePriority(change, broadcast)
	TaskRequester.TogglePriority(self, change)
	RebuildInfopanel(self)
	if broadcast then
		BroadcastAction(self, function(obj)
			assert(IsValid(obj))
			if not obj.destroyed then
				obj:SetPriority(self.priority)
			end
		end)
	end
end

function ToxicPool:CreateResourceRequests()
	self.clean_request = self:AddSupplyRequest("WasteRock", self.clean_amount_per_stage * self.stage, const.rfCanExecuteAlone, 10)
end

function ToxicPool:DroneLoadResource(drone, request, resource, amount)
	if self.clean_request ~= request then return end
	if request:GetActualAmount() > 0 then return end
	DoneObject(self)
end

function ToxicPool:DroneCanApproach(drone, resource)
	return drone:CanReachBuildingSpot(self.decal, drone.work_spot_task, nil, 0, max_int)
end

function ToxicPool:DroneApproach(drone, resource)
	return drone:GotoBuildingSpot(self.decal, drone.work_spot_task, nil, nil, 0, max_int)
end

local point20 = point20
function ToxicPool:TryExpand(chance)
	if chance and AsyncRand(100) > chance then
		return
	end

	if self.stage == toxic_pool_stages_count then
		return
	end
	
	--update soil modifications
	self:DisconnectFromCommandCenters()
	self:RemoveFromGrids()
	self.stage = self.stage + 1
	self:ApplyToGrids()
	self:ApplySoilEffect()
	self:ConnectToCommandCenters()
	
	--spawn & setup new decal
	local new_decal = PlaceObjectIn("ToxicPoolDecal", self)
	new_decal:SetPos(self:GetVisualPos())
	local old_decal = self.decal
	self.decal = new_decal
	
	new_decal:ChangeEntity(toxic_pool_entities[self.stage])
	new_decal:SetBaked(false)
	new_decal:SetOpacity(0)
	self:Attach(new_decal, self:GetSpotBeginIndex("Origin"))
	
	--fade between decals
	local decay_time = 1000
	CreateGameTimeThread(function(self, old_decal, new_decal, decay_time)
		old_decal:SetBaked(false)
		old_decal:SetOpacity(0, decay_time)
		new_decal:SetOpacity(100, decay_time)
		Sleep(decay_time)
		DoneObject(old_decal)
		new_decal:SetBaked(true)
	end, self, old_decal, new_decal, decay_time)
	
	--update request amounts
	local old_target = self.clean_request:GetTargetAmount()
	local new_target = self.clean_amount_per_stage * self.stage
	self.clean_request:SetTargetAmount(new_target)
	local old_amount = self.clean_request:GetActualAmount()
	self.clean_request:SetActualAmount(old_amount + (new_target - old_target))
end

local scale = const.SoilGridScale
local min_soil = -5*scale
local max_soil = 100 * scale
local splat_params = {
	{ dist = 5,  cnt = 10, strength = max_soil, range = 10  },
	{ dist = 7,  cnt = 20, strength = max_soil, range = 20 },
	{ dist = 13, cnt = 40, strength = max_soil, range = 30 },
}
assert(#splat_params == #toxic_pool_sizes)
function ToxicPool:ApplySoilEffect()
	local params = splat_params[self.stage]
	local count, strength, range = params.cnt, params.strength, params.range
	
	local shape = self.splat_shape
	if self.splat_count ~= count then
		shape = shape or { point20 }
		local max_dist = params.dist
		local seed = xxhash64(g_SessionSeed, self:GetVisualPosXYZ())
		for i=2,count do
			local angle, dist
			angle, seed = BraidRandom(seed, 360 * 60)
			dist, seed = BraidRandom(seed, guim * guim)
			if i > self.splat_count then
				dist = MulDivRound(max_dist * const.GridSpacing, sqrt(dist), guim)
				local sin, cos = sincos(angle)
				local x, y = MulDivRound(cos, dist, 4096), MulDivRound(sin, dist, 4096)
				local q, r = WorldToHex(x, y)
				table.insert_unique(shape, point(q, r))
			end
		end
		self.splat_count = count
		self.splat_shape = shape
	end
	
	SoilAdd(self, -strength, shape or empty_table, range, min_soil, max_soil, max_soil)
	OnSoilGridChanged()	
end

function ToxicPool:GetShapePoints()
	return toxic_pool_stages[self.stage].grid_shape
end

function ToxicPool:GetEntity()
	return self.decal and self.decal:GetEntity() or "Hex1_Placeholder"
end

function ToxicPool:CanBeCleaned()
	return self.clean_request and self.clean_request:GetTargetAmount() > 0 and table.find(self.task_requests, self.clean_request)
end

function ToxicPool:SetCleanRequestEnabled(enable)
	local req = self.clean_request
	if not req then return end
	
	if enable then
		self:DisconnectFromCommandCenters()
		table.insert(self.task_requests, req)
	else
		self:InterruptDrones(nil, function(drone) return drone.s_request==req and drone end)
		self:DisconnectFromCommandCenters()
		table.remove_entry(self.task_requests, req)
	end
	self:ConnectToCommandCenters()
end

function ToxicPool:EnableCleanRequest()
	self:SetCleanRequestEnabled(true)
end

function ToxicPool:DisableCleanRequest()
	self:SetCleanRequestEnabled(false)
end

function ToxicPool:GetCleanProgress()
	local max_amount = self.clean_amount_per_stage * self.stage
	local amount = self.clean_request:GetActualAmount()
	return MulDivRound(100, max_amount - amount, max_amount)
end

function ToxicPool:CheatRemove()
	DoneObject(self)
end

function ToxicPool:CheatExpand()
	self:TryExpand()
end

--Toxic pool selection

function OnMsg.GatherSelectedObjectsOnHexGrid(q, r, objects)
	local pool = GetActiveObjectHexGrid():GetObject(q, r, "ToxicPool")
	if pool then
		table.insert_unique(objects, pool)
	end
end

--Toxic pool visuals
UndefineClass("ToxicPoolDecal")
DefineClass.ToxicPoolDecal = {
	__parents = { "AutoAttachObject" },
	flags = { cfDecal = true, efSelectable = false },
	entity = "DecToxicPool_01",
	pieces = false,
}

function ToxicPoolDecal:Done(done_map)
	if done_map then return end
	if self.pieces then
		for i,piece in ipairs(self.pieces) do
			DoneObject(piece)
		end
		self.pieces = false
	end
end

local function SetBakedSingle(obj, baked)
	if baked then
		--baked decals are more optimized for static uses
		obj:SetEnumFlags(const.efBakedTerrainDecal)
	else
		obj:ClearEnumFlags(const.efBakedTerrainDecal)
	end
end

local function SetBakedRecursive(obj, baked)
	SetBakedSingle(obj, baked)
	
	if obj.pieces then
		for i,piece in ipairs(obj.pieces) do
			SetBakedSingle(piece, baked)
		end
	end
end

function ToxicPoolDecal:SetOpacity(...)
	Object.SetOpacity(self, ...)
	if self.pieces then
		for i,piece in ipairs(self.pieces) do
			piece:SetOpacity(...)
		end
	end
end

function ToxicPoolDecal:ChangeEntity(...)
	if self.pieces then
		for i,piece in ipairs(self.pieces) do
			DoneObject(piece)
		end
	end
	
	Object.ChangeEntity(self, ...)
	AutoAttachObjects(self)
	
	self.pieces = self:GetAttaches() or false
	if self.pieces then
		for i,piece in ipairs(self.pieces) do
			local spot = piece:GetAttachSpot()
			local pos = self:GetSpotVisualPos(spot)
			piece:Detach()
			piece:SetPos(pos)
		end
	end
end

function ToxicPoolDecal:SetBaked(baked)
	SetBakedRecursive(self, baked)
end

function SavegameFixups.ToxicPoolVisibility()
	for _, map in ipairs(Maps) do
		map:MapForEach("map", "ToxicPoolDecal", function(o)
			o:SetEnumFlags(const.efVisible)
		end)
	end
end
