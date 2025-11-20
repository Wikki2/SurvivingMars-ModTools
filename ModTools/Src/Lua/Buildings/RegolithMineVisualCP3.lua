DefineClass.ExtractorJoint = 
{
	__parents = {"ComponentAttach"},
	flags = { efWalkable = false, efApplyToGrids = false, efCollision = false },
}

DefineClass.ConcreteExtractorCP3Rope = 
{
	__parents = {"ExtractorJoint", "ComponentCustomData"},
	entity = "RegolithExtractorRope",
	SetDust = empty_func,
}

DefineClass.ConcreteExtractorCP3Dome = 
{
	__parents = {"RegolithMineVisual", "ExtractorJoint", "AutoAttachObject"},
	
	joint1 = false,
	joint2 = false,
	shovel = false,
	
	dx0 = 0, dy0 = 0,
	dx1 = 0, dy1 = 0,
	xr = 0, yr = 0,
	dxr = 30*guic, dyr = 60*guic,
	len1 = 0,	len2 = 0,
	
	last_pos = false,
}

RegolithExtractorBase.AltVisualClasses.ConcreteExtractorCP3Main = "ConcreteExtractorCP3Dome"

local function to2D(to, from)
	local x = from:Dist2D(to)
	local y = to:z() - from:z()
	return x, y 
end

function ConcreteExtractorCP3Dome:InitMineAttaches()
	local joint1 = PlaceObjectIn("ConcreteExtractorCP3Joint1", self)
	local joint2 = PlaceObjectIn("ConcreteExtractorCP3Joint2", self)
	local shovel = PlaceObjectIn("ConcreteExtractorCP3JointShovel", self)
	local rope1 = PlaceObjectIn("ConcreteExtractorCP3Rope", self)
	local rope2 = PlaceObjectIn("ConcreteExtractorCP3Rope", self)
	
	self.joint1 = joint1
	self.joint2 = joint2
	self.shovel = shovel
	self.rope1 = rope1
	self.rope2 = rope2
	
	local spot_o = self:GetSpotBeginIndex("Origin")
	local spot_j1 = self:GetSpotBeginIndex("Joint1")
	local spot_j2 = joint1:GetSpotBeginIndex("Joint2")
	local spot_js = joint2:GetSpotBeginIndex("Jointshovel")
	local spot_t = shovel:GetSpotBeginIndex("Tip")
	local spot_r1 = self:GetSpotBeginIndex("Rope1")
	local spot_r2 = self:GetSpotBeginIndex("Rope2")
	
	self:Attach(joint1, spot_j1)
	joint1:Attach(joint2, spot_j2)
	joint2:Attach(shovel, spot_js)
	self:Attach(rope1, spot_r1)
	self:Attach(rope2, spot_r2)
	
	local pos_o = self:GetSpotLocPos(spot_o)
	local pos_j1 = self:GetSpotLocPos(spot_j1)
	local pos_j2 = joint1:GetSpotLocPos(spot_j2)
	local pos_js = joint2:GetSpotLocPos(spot_js)
	local pos_t = shovel:GetSpotLocPos(spot_t)
	local pos_r1 = self:GetSpotLocPos(spot_r1)
	local pos_r2 = self:GetSpotLocPos(spot_r2)
	local pos_r = AveragePoint(pos_r1, pos_r2)
	
	self.len1 = pos_j1:Dist(pos_j2)
	self.len2 = pos_j2:Dist(pos_js)
	self.dx0, self.dy0 = to2D(pos_j1, pos_o)
	self.dx1, self.dy1 = to2D(pos_t, pos_js)
	self.xr, self.yr = to2D(pos_r, pos_o)
	
	self:ReachPos2D(30*guim, 10*guim)
end

function ConcreteExtractorCP3Dome:CurrentPos()
	local spot_t = self.shovel:GetSpotBeginIndex("Tip")
	return self.shovel:GetSpotLocPos(spot_t)
end

function ConcreteExtractorCP3Dome:CurrentPos2D()
	return to2D(self:CurrentPos(), self:GetVisualPos())
end

function ConcreteExtractorCP3Dome:WaitReachPos2D(x1, y1, time, ao1)
	ao1 = ao1 or 30*60
	local a1 = self.joint1:GetVisualAngleLocal()
	local a2 = self.joint2:GetVisualAngleLocal()
	local as = self.shovel:GetVisualAngleLocal()
	local ao0 = a1 + a2 + as
	local x0, y0 = self:CurrentPos2D()
	local steplen = self.steplen
	local dx, dy, dao = x1 - x0, y1 - y0, AngleDiff(ao1, ao0)
	local dist = sqrt(dx * dx + dy * dy)
	local steps = (dist + steplen - 1) / steplen
	local tick = time / steps
	for i=1,steps do
		local x = x0 + MulDivRound(dx, i, steps)
		local y = y0 + MulDivRound(dy, i, steps)
		local ao = AngleNormalize(ao0 + MulDivRound(dao, i, steps))
		self:ReachPos2D(x, y, tick, ao)
		Sleep(tick)
		if not IsValid(self) then
			return
		end
	end
end

function ConcreteExtractorCP3Dome:ReachPos2D(x, y, time, ao)
	time = time or 0
	ao = ao or 30*60
	local x1, y1 = self.dx0, self.dy0
	local dx, dy = Rotate(self.dx1, self.dy1, -ao)
	local x2, y2 = x - dx, y - dy
	local xi, yi = IntersectCircleWithCircle2D(x1, y1, self.len1, x2, y2, self.len2)
	if not xi then
		return
	end
	local a1 = -atan(yi - y1, xi - y1)
	local a2 = atan(yi - y2, x2 - xi) - a1
	self.joint1:SetAngle(a1, time)
	self.joint2:SetAngle(a2, time)
	self.shovel:SetAngle(-a1 - a2 + ao, time)
	local xr, yr = self.xr, self.yr
	local dxr, dyr = xi + xr + self.dxr, yi - yr + self.dyr
	local ar = atan(dyr, dxr) - 90*60
	local lr = sqrt(dxr*dxr + dyr*dyr)
	self.rope1:SetAxis(axis_x)
	self.rope2:SetAxis(axis_x)
	self.rope1:SetAngle(ar, time)
	self.rope2:SetAngle(ar, time)
	self.rope1:SetZClip(lr)
	self.rope2:SetZClip(lr)
	return true
end

function ConcreteExtractorCP3Dome:Work()
	self:PushDestructor(function(self)
		if not IsValid(self) then return end
		PlayFX("RegolithExtractorDigging", "digEnd", self.shovel)		
	end)
	while not self:DigAnimTick() do
	end
	self:PopAndCallDestructor()
end

local reModeOrient = 0
local reModeExit = 1
local reModeMove = 2
local reModeReturn = 3
local reModeUnload = 4
local reModeDone = 5

function ConcreteExtractorCP3Dome:GetMaxStripLength(strip)
	local excavated = Max(0, self.base_height - self.dig_height - self.current_depth)
	return Min(strip.full_dist, self.len1 + self.len2 + self.dx0 + self.dx1) - excavated
end

function ConcreteExtractorCP3Dome:DigAnimTick()
	if not IsValid(self) then
		return true
	end
	
	local strip = self.strips[self.current_strip]
	if not strip then
		return true
	end

	if self.current_mode == reModeOrient then
		local dist = self:GetMaxStripLength(strip)
		local pos0 = self:GetVisualPos()
		local pos = pos0 + SetLen(strip.dir, dist)
		local vec = (pos - pos0):SetInvalidZ()
		local forward = self:GetRelativePoint(axis_x) - pos0
		local da = CalcSignedAngleBetween2D(forward, vec)
		local orient_time = Max(1000, MulDivRound(1000, abs(da), self.orient_speed))
		self:SetAngle(self:GetVisualAngleLocal() + da, orient_time)
		self:WaitReachPos2D(30*guim, 10*guim, orient_time)
		self.current_mode = reModeExit
	elseif self.current_mode == reModeExit then
		PlayFX("RegolithExtractorDigging", "exit", self.shovel)
		local dist = self:GetMaxStripLength(strip)
		local origin_pos = self:GetVisualPos()
		local target_pos = origin_pos + SetLen(strip.dir, dist)
		local h = self:GetMap():GetHeight(target_pos)
		target_pos = target_pos:SetZ(h)
		local x, y = to2D(target_pos, origin_pos)
		self:WaitReachPos2D(x, y, 1000)
		PlayFX("RegolithExtractorDigging", "dig", self.shovel)
		self.current_mode = reModeMove
		self.current_dist = self.start_offset
		self.last_pos = false
	elseif self.current_mode == reModeMove then
		self:DigAnimMoveTick(strip)
	elseif self.current_mode == reModeReturn then
		-- move backwards
		self:DigAnimMoveTick(strip, true)
	elseif self.current_mode == reModeUnload then
		PlayFX("RegolithExtractorDigging", "digEnd", self.shovel)
		PlayFX("RegolithExtractorDigging", "enter", self.shovel)
		-- move to next strip/depth
		self:WaitReachPos2D(10*guim, 2*guim, 1000, 75*60)
		PlayFX("RegolithExtractorDigging", "idle", self.shovel)
		self:StripDone()
		
		if self.current_strip then
			self.current_mode = reModeOrient
		else
			self.current_mode = reModeDone
			return true
		end
	else
		assert(self.current_mode == reModeDone, "wrong operation mode")
		return true
	end
end

function ConcreteExtractorCP3Dome:DigAnimMoveTick(strip, reverse)
	-- move towards the current target, modifying terrain in the process
	local t = self.dig_tick
	local steplen = self.steplen
	local dist = self:GetMaxStripLength(strip)
	local start_offset = self.start_offset
	local done = false
	
	local origin_pos = self:GetVisualPos()
	local target_pos
	if reverse then
		target_pos = origin_pos + SetLen(strip.dir, start_offset)
	else
		target_pos = origin_pos + SetLen(strip.dir, dist)
	end
	local current_pos = self.last_pos or self:CurrentPos()
	local dist_to_target = target_pos:Dist2D(current_pos)
	local done = dist_to_target <= steplen
	local next_pos = done and target_pos or (current_pos + MulDivRound(target_pos - current_pos, steplen, dist_to_target))
	self.last_pos = next_pos
	local current_dist = origin_pos:Dist2D(next_pos)
	local map = self:GetMap()
	local h = map:GetHeight(next_pos)
	if not reverse then
		local d = dist - start_offset
		local d1 = Max(current_dist - start_offset, 0)
		local d2 = Max(dist - current_dist, 0)
		local elevation = 10 * guim
		local dh = MulDivRound(4 * elevation * d1, d2, d*d)
		h = h + dh
	end
	next_pos = next_pos:SetZ(h)
	local x, y = to2D(next_pos, origin_pos)
	if reverse then
		y = y - 30*guic
	end
	
	self:ReachPos2D(x, y, t)

	local dh = self.base_height - h
	local ht = t/2
	Sleep(ht)	
	if not IsValid(self) then return end
	
	-- calculate desired depth at target and compare against the current level of digging
	if reverse then
		local own_dist = Min(current_dist, strip.dist)
		local target_h = self.base_height - MulDivRound(self.delta_height, own_dist - start_offset, guim)
		
		if current_dist > own_dist and strip.depth_full_dist then -- extended toward another quarry
			-- target_h @ own_dist, strip.depth_full_dist @ dist
			local d = current_dist - own_dist
			local dh = strip.depth_full_dist - target_h
			target_h = target_h + MulDivRound(d, dh, dist - own_dist)
		end
			
		if self.current_depth >= target_h then				
			-- modify the terrain (as defined by self.dig_pts)
			local excavated = self.base_height - self.dig_height - self.current_depth
			map:SuspendPassEdits("RegolithMine")
			for i = 1, #self.dig_pts do
				local dig_pt = next_pos + SetLen(strip.normal, self.dig_pts[i])							
				terrain.SetHeightCircle(map, dig_pt, self.dig_size_in, self.dig_size_out, self.current_depth, const.hsMin)
				if excavated == 0 and self.terrain_type_idx then
					terrain.SetTypeCircle(map, dig_pt, self.dig_type_size, self.terrain_type_idx)
				end
			end					
			map:ResumePassEdits("RegolithMine")
		end
	end
	
	-- sleep for the remaining time
	Sleep(t - ht)	
	if not IsValid(self) then return end
	if done then
		if reverse then
			self.current_mode = reModeUnload
		else
			PlayFX("RegolithExtractorDigging", "dig-reverse", self.shovel)
			self.current_mode = reModeReturn
		end
	end
end

function ConcreteExtractorCP3Dome:SetPaletteVisuals(cm1, cm2, cm3, cm4)
	SetObjectPaletteRecursive(self.joint1, cm1, cm2, cm3, cm4)
	SetObjectPaletteRecursive(self.joint2, cm1, cm2, cm3, cm4)
	SetObjectPaletteRecursive(self.shovel, cm1, cm2, cm3, cm4)
	SetObjectPaletteRecursive(self.rope1, cm1, cm2, cm3, cm4)
	SetObjectPaletteRecursive(self.rope2, cm1, cm2, cm3, cm4)
end

function ConcreteExtractorCP3Dome:SetDustVisuals()
end

function ConcreteExtractorCP3Dome:OnDestroyed()
	DoneObject(self.joint2)
	DoneObject(self.rope1)
	DoneObject(self.rope2)
end

----

DefineClass("ConcreteExtractorCP3Joint1", "ExtractorJoint")
DefineClass("ConcreteExtractorCP3Joint2", "ExtractorJoint")
DefineClass("ConcreteExtractorCP3JointShovel", "ExtractorJoint")

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "ConcreteExtractorCP3JointShovel"
end