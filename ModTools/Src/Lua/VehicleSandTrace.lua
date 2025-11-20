config.SandTraceEnable = false
g_MaxSandTraces = 100*1000

local no_trace = { "Grass_01", "Grass_02" }

local no_z = const.InvalidZ

GameVar("SandTraceThreads", {})

function CreateSandTrace(self, thread)
	local map = self:GetMap()
	local goto_thread = SandTraceThreads[self] 
	if goto_thread ~= thread then
		return
	end
	local s1 = self.sand_trace_spot1 
	local s2 = self.sand_trace_spot2 
	local x1, y1 = self:GetSpotLocPosXYZ(self:GetSpotBeginIndex(s1))
	local x2, y2 = self:GetSpotLocPosXYZ(self:GetSpotBeginIndex(s2))
	local scale = self.sand_trace_scale
	local duration = self.sand_trace_duration
	local decal = self.sand_trace_decal
	local step = scale * self.sand_trace_step / 100
	local min_dist2 = step * step
	local sleep_until = 0
	local no_trace_idx = {}
	for _, name in ipairs(no_trace) do
		no_trace_idx[GetTerrainTextureIndex(name)] = true
	end
	local function TryPlaceDec(spot, x0, y0)
		local idx = self:GetSpotBeginIndex(spot)
		local x1, y1 = self:GetSpotLocPosXYZ(idx)
		local dx = x1 - x0
		local dy = y1 - y0
		local dist2 = dx * dx + dy * dy
		if dist2 < min_dist2 then
			return x0, y0
		end
		
		local dist = sqrt(dist2)
		local x = x0 + dx * step / dist
		local y = y0 + dy * step / dist
		if not no_trace_idx[terrain.GetTerrainType(map, x, y)] then
			local dec = PlaceObject(decal, nil, map)
			dec:SetScale(MulDivRound(scale, AsyncRand(40)+80, 100))
			dec:SetAngle(self:GetVisualAngle() - 4*60 + AsyncRand(8*60))
			dec:SetOpacity(33+AsyncRand(67))
			dec:SetPos(x, y, no_z)
		end
		return x, y
	end
	local success, unit
	while unit ~= self and IsValid(self) and IsValidThread(thread) do
		success, unit = WaitMsg("GotoSandTraceFinish", 200)
		if IsValidPos(self) then
			x1, y1 = TryPlaceDec(s1, x1, y1)
			x2, y2 = TryPlaceDec(s2, x2, y2)
		end
	end
	if SandTraceThreads[self] == thread then
		SandTraceThreads[self] = nil
	end
end

function GotoSandTrace(self, ...)
	local leave_trace = config.SandTraceEnable and self.sand_trace_duration > 0
	if leave_trace then
		SandTraceThreads[self] = CurrentThread()
		self:CreateGameTimeThread(CreateSandTrace, self, CurrentThread())
	end
	local success = Unit.Goto(self, ...)
	if leave_trace and SandTraceThreads[self] == CurrentThread() then
		Msg("GotoSandTraceFinish", self)
		SandTraceThreads[self] = nil
	end
	return success
end

MapGameTimeRepeat("CleanSandTraces", 1000, function(map)
	if not config.SandTraceEnable then return end
	local count = map:MapCount("map", "DecSandTrace")
	if count > g_MaxSandTraces then
		map:MapDelete("map", "DecSandTrace", "rand", 1, AsyncRand())
		return 1000
	else
		return 5000
	end
end)

AppendClass("Vehicle", {
	sand_trace = false,
	
	sand_trace_step = 50*guic,
	sand_trace_scale = 300,
	sand_trace_duration = 0,
	
	sand_trace_spot1 = "Dust1",
	sand_trace_spot2 = "Dust2",
	sand_trace_decal = "DecSandTrace",
	Goto = GotoSandTrace,
})

AppendClass("DroneBase", {
	sand_trace = true,
	sand_trace_duration = 6 * const.HourDuration,
})

AppendClass("BaseRover", {
	sand_trace = true,
	sand_trace_scale = 700,
	sand_trace_duration = 12 * const.HourDuration,
})

function OnMsg.LoadGame()
	for _, map in ipairs(LoadedMaps) do
		map:MapDelete("map", "DecSandTrace")
	end
end
