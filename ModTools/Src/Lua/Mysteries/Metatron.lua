
DefineClass.MetatronMystery = {
	__parents = {"MysteryBase"},
	
	scenario_name = "Mystery 12",
	
	display_name = T(8944, "Metatron"),
	author = T(397680650976, "Larry Niven"),
	rollover_text = T(8945, '"The gods do not protect fools. Fools are protected by more capable fools."'),
	icon = "UI/Messages/metatron_mystery_01.png",
	challenge_mod = 60,
	order_pos = 12,
	
	storms_ignore_range = false,
	storms_range_around_target = false,
}

GameVar("g_Metatron", false)

DefineClass.Metatron = {
	flags = { efSelectable = false, gofAlwaysRenderable = true },
	__parents = { "CommandObject", "SpawnFXObject", "SafariSight" },
	entity = "Monolith",
	sight_name = T(12656, "Metatron"),
	sight_category = "Mystery",
	sight_satisfaction = 7,
	
	-- visuals
	arrival_time = 10000,
	arrival_height = 800*guim,
	hover_height = 200*guim,
	departure_time = 10000,
	departure_height = 800*guim,
	pre_leave_offset = 1000, -- ms
	
	gift_spawn_offset = point(0, 0, 100*guim),
	gift_spawn_delay = 4000,
	gift_orbit_offset = 50*guim,
	gift_lead_out_time = 4000,
	
	anim_moment_threads = false,
	
	gift_entities = { "MonolithSmall_01", "MonolithSmall_02", "MonolithSmall_03", "MonolithSmall_04", "MonolithSmall_05" },
}

function Metatron:GameInit()
	g_Metatron = self
end

function Metatron:StartAnimMomentsThread()	
	local function anim_moment_track(moment)
		local anim = self:GetAnim(1)
		local number_of_hits = self:GetAnimMomentsCount(anim, moment)
		local i = 1
		
		while IsValid(self) and number_of_hits > 0 do
			local phase = self:GetAnimMoment(anim, moment, i)
			i = ((i - 1) % number_of_hits) + 1
			if not phase then
				local dur = self:GetAnimDuration() - 1
				local to_wait = dur - self:GetAnimPhase()
				assert(to_wait > 0)
				Sleep(to_wait)
				if not IsValid(self) or self:GetAnim(1) ~= anim then
					break
				end
				self:SetAnimPhase(1, 0)
				i = 1
				phase = self:GetAnimMoment(anim, moment, i)
				-- recheck below in case the animation has no hit moments at all
			end
			if not phase then 
				break 
			end
			if phase >= self:GetAnimPhase() then
				Sleep(phase - self:GetAnimPhase())
				if not IsValid(self) or self:GetAnim(1) ~= anim then break end
				PlayFX("MetatronRotation", moment .. i, self)
			end
			i = i + 1
		end
	end
	
	self.anim_moment_threads = {}
	for i = 1, 2 do
		self.anim_moment_threads[i] = CreateGameTimeThread(anim_moment_track, i == 1 and "Start" or "End")
	end
end

function Metatron:Done()
	assert(g_Metatron == self)
	if g_Metatron == self then
		g_Metatron = false
	end
end

function Metatron:Spawn(arrival_height, hover_height, time)
	arrival_height = arrival_height or self.arrival_height
	hover_height = hover_height or self.hover_height
	time = time or self.arrival_time

	local pos, n
	-- pick arrival pos (average pos of player buildings)
	local city = MainCity
	local list = city.labels.Building or empty_table
	for _, bld in ipairs(list) do
		if not bld.parent_dome then
			pos = (pos or point(0, 0)) + bld:GetPos():SetInvalidZ()
			n = (n or 0) + 1
		end
	end
	
	local map = self:GetMap()
	pos = pos and (pos / n) or map:GetMapBox():Center()
	pos = map:SnapToStep(pos, arrival_height)

	PlayFX("MetatronPreArrive", "start", self, nil, pos)
	Sleep(1000)

	self:SetPos(pos)
	Msg("MetatronArriving", self)
	PlayFX("MetatronArrive", "start", self)
	
	pos = map:SnapToStep(pos, hover_height)
	self:SetPos(pos, time)
	Sleep(time)
	PlayFX("MetatronArrive", "end", self)
	Msg("MetatronArrived", self)
	self:StartAnimMomentsThread()
end

function Metatron:Idle()
	Sleep(1000)
	
	-- todo: hover about when doing nothing
end

function Metatron:Despawn(target_height, time)
	RemoveOnScreenNotification("Mystery12IonStormsPredicted", MainMap)
	
	if not self:IsValidPos() then
		DoneObject(self)
		return
	end
	
	for _, thread in ipairs(self.anim_moment_threads) do
		if IsValidThread(thread) then
			DeleteThread(thread)
		end
	end
	self.anim_moment_threads = nil
	
	target_height = target_height or self.departure_height
	time = time or self.departure_time
	
	Msg("MetatronLeaving", self)
	
	PlayFX("MetatronLeave", "start", self)
	local map = self:GetMap()
	local snap_pos = map:SnapToStep(self:GetPos(), target_height)
	self:SetPos(snap_pos, time)
	Sleep(Max(0, time - self.pre_leave_offset))
	PlayFX("MetatronLeave", "pre-leave", self)
	Sleep(self.pre_leave_offset)
	PlayFX("MetatronLeave", "end", self)
	Msg("MetatronLeft", self)
	DoneObject(self)
end

function Metatron:LaunchWave(num_anomalies, num_storms, min_radius, max_radius, min_delay, max_delay, min_expiration, max_expiration)
	if num_anomalies > 0 then
		Msg("MetatronAnomalyWaveStarted")
	end
	if num_storms > 0 then
		Msg("MetatronIonStormWaveStarted")
	end
	
	PlayFX("MetatronSpawnGifts", "start", self)
	
	Sleep(self.gift_spawn_delay)
	
	PlayFX("MetatronSpawnGifts", "activate", self)
	
	local prediction_markers = {}
	local city = MainCity
	
	-- prepare a list of the buildings really outside for the ion storms to target
	local outside = {} 
	if num_storms > 0 and IsKindOf(UIColony.mystery, "MetatronMystery") and  UIColony.mystery.storms_range_around_target then
		for _, bld in ipairs(city.labels.OutsideBuildings) do
			if not bld.parent_dome then
				if UIColony.mystery.storms_ignore_range or bld:GetDist2D(self) <= max_radius then 
					outside[#outside + 1] = bld
				end
			end
		end
	end

	local storm_start_time, storm_end_time

	local map = self:GetMap()
	local object_hex_grid = map.object_hex_grid
	local buildable_grid = map.buildable

	local anomaly_loc_filter = function(x, y)
		local q, r = WorldToHex(x, y)
		return buildable_grid:IsBuildable(q, r) and not GetDomeAtHex(object_hex_grid, q, r)
	end
	
	local n = num_anomalies + num_storms
	local spawn_pt = self:GetPos() + self.gift_spawn_offset
	for i = 1, n do
		local pt = GetRandomPassableAroundOnMap(map, self:GetPos(), max_radius, min_radius)
		pt = map:SnapToStep(pt)
		local delay = SessionRandom:Random(min_delay, max_delay)
		local expiration = SessionRandom:Random(min_expiration, max_expiration)
		local class = (i <= num_anomalies) and "MetatronGiftAnomaly" or "MetatronGiftIonStorm"
				
		if i > num_anomalies then
			-- spawning a storm, pick an outside building and target around it
			if #outside > 0 then
				local target = SessionRandom:TableRand(outside)
				pt = GetRandomPassableAroundOnMap(map, target:GetPos(), UIColony.mystery.storms_range_around_target)
				pt = map:SnapToStep(pt)
			end
			
			if not storm_start_time or storm_start_time > delay then
				storm_start_time = delay
			end
			local end_time = delay + expiration + self.gift_lead_out_time + 10000 + 450 -- 10s flight + 450ms shrink
			if not storm_end_time or storm_end_time < end_time then
				storm_end_time = end_time
			end
		else
			pt = GetRandomPassableAroundOnMap(map, self:GetPos(), max_radius, min_radius, city, anomaly_loc_filter)
			pt = map:SnapToStep(pt)
		end
		local obj = PlaceObjectIn(class, map, { launch_delay = delay, expiration_time = expiration, target_pos = pt })
		
		if i > num_anomalies and UIColony:IsTechResearched("IonStormPrediction") then
			-- additionally place marker
			obj.prediction_marker = PlaceObjectIn("MetatronIonStormMarker", map)
			obj.prediction_marker:SetPos(pt)
		end
		
		obj:SetPos(spawn_pt)
		obj:ChangeEntity(table.rand(self.gift_entities) or "MonolithSmall_01")
	end
	
	if storm_start_time and storm_end_time then
		AddOnScreenNotification("Mystery12IonStorms", nil, {
			start_time = GameTime() + storm_start_time,
			expiration = storm_end_time - storm_start_time
		}, nil, map)
	end
end

DefineClass.MetatronGift = {
	__parents = { "SpawnFXObject" },
	flags = { efSelectable = false },
	
	entity = "Rocket",
	
	launch_delay = 0,
	target_pos = false,
	expiration_time = false,
	
	move_thread = false,
}

function MetatronGift:GameInit()
	self:SetScale(50) -- todo: placeholder visual, remove
	self.move_thread = CreateGameTimeThread(function()
		self:Move()
		DoneObject(self)
	end)
end

function MetatronGift:Move()
	-- todo: replace with proper movement
	
	-- lead out, scaling up
	local dir = (self.target_pos - self:GetPos()):SetZ(0)
	
	local pt = self:GetPos() + SetLen(dir, Metatron.gift_orbit_offset)
	
	self:SetPos(pt, Metatron.gift_lead_out_time)
	for i = 1, Metatron.gift_lead_out_time, 50 do
		self:SetScale(MulDivRound(i, 100, Metatron.gift_lead_out_time))
		Sleep(50)
	end
	self:SetScale(100)		
	
	-- float around for 'launch_delay'
	Sleep(self.launch_delay)
	
	-- fly toward 'target_pos'
	local lerp_time = 10000
	local dist_step = 4000
	local time_step = lerp_time * dist_step / (self.target_pos - pt):Len()
	
	local init_time = GameTime()
	local curr_time = init_time
	
	repeat
		self:SetPos(Lerp(pt, self.target_pos, (curr_time - init_time) + time_step, lerp_time), time_step)
		Sleep(time_step)
		curr_time = GameTime()
	until curr_time >= init_time + lerp_time
	
	self:SetPos(self.target_pos)
	
	PlayFX("MetatronGiftShrink", "start", self, nil, self.target_pos)
	
	-- scale down
	for i = 90, 0, -10 do
		self:SetScale(i)
		Sleep(50)
	end
	
	PlayFX("MetatronGiftShrink", "end", self, nil, self.target_pos)
	
	self:Activate()
end

function MetatronGift:Activate()
end

DefineClass.MetatronGiftAnomaly = {
	__parents = { "MetatronGift" },
		
	grant_research_chance = 50,
	grant_resource_table = { -- weight, resource, amount (x const.ResourceScale)
		{ 10, "Metals", 10, },
		{ 10, "Polymers", 5 },
	},
}

function MetatronGiftAnomaly:Activate()
	local params = { expiration_time = self.expiration_time or 0, revealed = true, }
	
	if SessionRandom:Random(100) < self.grant_research_chance then
		params.tech_action = "complete"
	else
		params.tech_action = "resources"
		local res = table.weighted_rand(self.grant_resource_table, function(item) return item[1] end)
		params.granted_resource = res[2]
		params.granted_amount = res[3] * const.ResourceScale
	end
	
	local map = self:GetMap()
	local ma = MetatronAnomaly:new(params, map)
	ma:SetPos(self:GetPos():SetInvalidZ())

	local mapdata = map.mapdata
	ma:SetAngle(mapdata and (mapdata.OverviewOrientation * 60) or 0)
end


DefineClass.MetatronGiftIonStorm = {
	__parents = { "MetatronGift" },
	
	prediction_marker = false,
}

function MetatronGiftIonStorm:Activate()
	local storm = PlaceObjectIn("MetatronIonStorm", self)
	storm.expiration_time = self.expiration_time
	storm:SetPos(self:GetPos())
	storm:SetAngle(SessionRandom:Random(360*60))
	
	if IsValid(self.prediction_marker) then
		DoneObject(self.prediction_marker)
		self.prediction_marker = nil
	end
end

DefineClass.MetatronAnomaly = {
	__parents = { "SubsurfaceAnomaly" },
	fx_actor_class = "MetatronAnomaly",
	fx_actor_base_class = "SubsurfaceAnomaly",
}

function MetatronAnomaly:GameInit()
	PlayFX("MetatronAnomaly", "start", self)
end

function MetatronAnomaly:Done(done_map)
	if done_map then return end
	PlayFX("MetatronAnomaly", "end", self)
end

function MetatronAnomaly:OnExpired()
	PlayFX("MetatronAnomaly", "expire", self)
end

DefineClass.MetatronIonStorm = {
	__parents = { "SpawnFXObject" },
	expiration_time = false,
	radius = 100*guim,
	storm_thread = false,
	disabled_buildings = false,
}

GameVar("g_IonStorms", false)
GameVar("g_IonStormMarkers", false)

function MetatronIonStorm:GameInit()
	self.disabled_buildings = {}
	self.storm_thread = CreateGameTimeThread(function()
		g_IonStorms = g_IonStorms or {}
		g_IonStorms[#g_IonStorms + 1] = self
		
		self:MapForEach(self:GetPos(), self.radius, "Building", function(bld)
				self:DisableBuilding(bld)
			end)
		
		Sleep(Max(0, self.expiration_time or 0))		
		DoneObject(self)
	end)
end

function MetatronIonStorm:Done(done_map)
	if not done_map then
		for _, bld in ipairs(self.disabled_buildings) do
			if IsValid(bld) then
				table.remove_entry(bld.ion_storms or empty_table, self)
				if #bld.ion_storms == 0 then
					bld:SetSuspended(false, "IonStorm")
				end
				bld:UpdateWorking()
				if #bld.ion_storms == 0 then
					PlayFX("IonStormBuildingDisable", "end", bld)
				end
			end
		end
	end
	table.remove_entry(g_IonStorms, self)
	if #g_IonStorms == 0 then
		Msg("MetatronIonStormWaveEnded")
	end
end

function MetatronIonStorm:DisableBuilding(bld)
	if IsKindOfClasses(bld, "Dome", "TunnelBase", "LandingPadBase", "LandingSiteObject") or bld.parent_dome or not bld.count_as_building then
		return
	end
	bld.ion_storms = bld.ion_storms or {}
	table.insert(bld.ion_storms, self)
	self.disabled_buildings = self.disabled_buildings or {}
	table.insert(self.disabled_buildings, bld)
	bld:SetSuspended(true, "IonStorm")
	bld:UpdateWorking()
	
	Msg("IonStormBuildingDisable", bld)
	if #bld.ion_storms == 1 then
		PlayFX("IonStormBuildingDisable", "start", bld)
	end
end

DefineClass.MetatronIonStormMarker = {
	__parents = { "SpawnFXObject" },
}

function MetatronIonStormMarker:GameInit()
	g_IonStormMarkers = g_IonStormMarkers or {}
	g_IonStormMarkers[#g_IonStormMarkers + 1] = self
	
	AddOnScreenNotification("Mystery12IonStormsPredicted",
		nil,
		{reg_param1 = #g_IonStormMarkers},
		g_IonStormMarkers,
		MainMap)
end

function MetatronIonStormMarker:Done()
	table.remove_entry(g_IonStormMarkers or empty_table, self)
	if #g_IonStormMarkers == 0 then
		RemoveOnScreenNotification("Mystery12IonStormsPredicted", MainMap)
	end
end

function OnMsg.ConstructionComplete(bld)
	local storms = g_IonStorms or empty_table
	for _, storm in ipairs(storms) do
		if storm:GetDist2D(bld) < storm.radius and not GetDomeAtPoint(GetObjectHexGrid(bld), bld) then
			storm:DisableBuilding(bld)
		end
	end
end