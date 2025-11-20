local stat_scale = const.Scale.Stat
DefineClass.StatsChangeBase = {
	__parents = { "InitDone"},
	properties = {
		{ category = "Service", template = true, modifiable = true, id = "health_change", name = T(728, "Health change on visit"), default = 0, scale = "Stat", editor = "number" },
		{ category = "Service", template = true, modifiable = true, id = "sanity_change", name = T(729, "Sanity change on visit"), default = 0, scale = "Stat", editor = "number" },
		{ category = "Service", template = true, modifiable = true, id = "service_comfort", name = T(730, "Service Comfort"), default = 40*stat_scale, editor = "number", scale = "Stat" },
		{ category = "Service", template = true, modifiable = true, id = "comfort_increase", name = T(731, "Comfort increase on visit"), default = 10*stat_scale, editor = "number", scale = "Stat"},
		{ category = "Service", template = true, modifiable = true, id = "satisfaction_change", name = T(12712, "Satisfaction change on visit"), default = 0, editor = "number", scale = "Stat"},
	},
}

function StatsChangeBase:GetEffectiveServiceComfort()
	return self.service_comfort
end

function StatsChangeBase:GetEffectivePerformance()
	return 100
end

function StatsChangeBase:Service(unit, reason)
	local performance = self:GetEffectivePerformance()
	unit:ChangeHealth(self.health_change * performance / 100, reason)
	unit:ChangeSanity(self.sanity_change * performance / 100, reason)
	unit:ChangeSatisfaction(self.satisfaction_change, reason)
end

DefineClass.ServiceBase = {
	__parents = { "StatsChangeBase" },
	
	properties = {
		{  category = "Service", template = true, id = "interest1",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest2",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest3",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest4",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest5",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest6",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest7",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest8",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest9",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest10",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "interest11",   name = T(732, "Service interest"), default = "",  editor = "combo", items = function() return ServiceInterestsList end},
		{  category = "Service", template = true, id = "max_visitors",    name = T(733, "Visitor slots per shift"), default = 5,  editor = "number", min = 1, modifiable = true}, 	
		{  category = "Service", template = true, id = "visit_duration",  name = T(734, "Visit duration"),        	 default = 5,  editor = "number", min = 1, max = 10,  slider = true, modifiable = true}, 	
		{  category = "Service", template = true, id = "usable_by_children",name = T(735, "Usable by children"),      default = false, editor = "bool"},
		{  category = "Service", template = true, id = "children_only",   name = T(736, "Children Only"),           default = false, editor = "bool"},
	},

	visitors = false,  -- colonists arrays being serviced
	visitors_per_day = false, 
	visitors_lifetime = false,
}

function ServiceBase:Init()
	self.visitors = {}	
	self.visitors_per_day = 0
	self.visitors_lifetime = 0
end

function ServiceBase:Done(done_map)
	if done_map then return end
	self:OnDestroyed()
end

function ServiceBase:OnDestroyed()
	local visitors = self.visitors
	if #visitors == 0 then
		return
	end
	for i = #visitors, 1, -1 do
		local visitor = visitors[i]
		if IsValid(visitor) then
			self:Unassign(visitor)
		end
	end
	self.visitors = {}
end

GameVar("g_AutoSatisfiedNeedsReasons", {})
GameVar("g_AutoSatisfiedNeeds", {})

function ServiceBase:GetServiceList()
	local interests, interest = {}, nil
	local auto_satisfied_needs = g_AutoSatisfiedNeeds
	interest = self.interest1
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest2
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest3
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest4
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest5
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest6
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest7
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest8
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest9
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest10
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	interest = self.interest11
	if not auto_satisfied_needs[interest] then
		interests[#interests + 1] = GetInterestDisplayName(interest)
	end
	return TList(interests)
end

function ServiceBase:IsOneOfInterests(interest)
	return
		self.interest1 == interest 
		or self.interest2 == interest
		or self.interest3 == interest
		or self.interest4 == interest
		or self.interest5 == interest
		or self.interest6 == interest
		or self.interest7 == interest
		or self.interest8 == interest
		or self.interest9 == interest
		or self.interest10 == interest
		or self.interest11 == interest
end

function ServiceBase:HasFreeVisitSlots()
	return #self.visitors < self.max_visitors
end

ServiceFailure = {
	None = -1,
	NotTried = 0,
	NotFound = 1,
	CanServiceFailed = 2,
	Closed = 3,
	Full = 4,
}

ServiceFailureCombo = table.map( { "NotFound", "CanServiceFailed", "Closed", "Full" }, function(x) return { text = x, value = ServiceFailure[x] } end )

function ServiceBase:CanBeUsedBy(colonist)
	if not self:HasFreeVisitSlots() then
		return false, ServiceFailure.Full
	elseif not self:CanService(colonist) then
		return false, ServiceFailure.CanServiceFailed
	else
		return true, ServiceFailure.None
	end
end

function ServiceBase:CanService(unit)
	local is_child = unit.traits["Child"]
	if is_child and not self.usable_by_children or not is_child and self.children_only then
		return false
	end
	return true
end

function ServiceBase:Assign(unit)
	assert(self:HasFreeVisitSlots())
	table.insert(self.visitors, unit)
end

function ServiceBase:Unassign(unit)
	table.remove_entry(self.visitors, unit)
end

function ServiceBase:ServiceInternal(unit, duration)
	self.visitors_per_day = self.visitors_per_day + 1
	self.visitors_lifetime = self.visitors_lifetime + 1	
	duration = duration or self.visit_duration * const.HourDuration
	return duration
end
	
function ServiceBase:Service(unit, duration, daily_interest)
	duration = self:ServiceInternal(unit, duration)
	StatsChangeBase.Service(self, unit, daily_interest)
	return duration
end

function GetMaxComfortAvailableService(services, colonist)
	local fail_reason = ServiceFailure.NotFound
	local rnd = GameTime()
	local max_comfort_service, max_comfort = false, 0
	local IsKindOf = IsKindOf
	for i = 1, #services do
		local service = services[1 + (i + rnd) % #services]
		local success, service_fail_reason = service:CanBeUsedBy(colonist)
		fail_reason = Max(fail_reason, service_fail_reason)
		
		if success then
			local service_comfort = IsKindOf(service, "Service") and service.service_comfort or 0
			
			local service_applicable_trait_multiplier = 1
			if colonist.traits.Tourist and service.satisfaction_change > 0 then
				service_applicable_trait_multiplier = 2
			end
			
			service_comfort = service_comfort * service_applicable_trait_multiplier
			if service_comfort > max_comfort then
				max_comfort, max_comfort_service = service_comfort, service
			end
		end
	end
	
	return max_comfort_service, max_comfort_service and ServiceFailure.None or fail_reason
end
