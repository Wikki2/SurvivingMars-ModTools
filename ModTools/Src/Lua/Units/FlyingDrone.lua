local gofSpecialOrientMode = const.gofSpecialOrientMode
local pfTunnel = const.pfTunnel
local pfmDestlock = const.pfmDestlock
local pfmDestlockSmart = const.pfmDestlockSmart
local pfmDestlockAll = pfmDestlock + pfmDestlockSmart

GameVar("FlyingDroneLandings", {})

DefineClass.FlyingDrone =
{
	__parents = { "Drone", "FlyingObject" },
	SelectionClass = "FlyingDrone",
	entity = "DroneJapanFlying",
	move_speed = 1500,
	
	display_name = T(10278, "Wasp Drone"),
	display_name_pl = T(12072, "Wasp Drones"),
	description = T(12246, "An automated flying drone controlled by a Drone Hub, Rocket or RC Commander. Gathers resources, constructs buildings and performs maintenance. Doesn't fly during Dust Storms."),
	display_icon = "UI/IconsRemaster/Buildings/wasp_drone.tga",
	
	encyclopedia_id = "FlyingDrone",
	
	collision_radius = 120,
	min_flight_dist = 50*guim,
	avoid_mask = 2,
	avoid_class = 2, -- avoid other drones
	avoid_max = 3,
	avoid_height = 2*guim,
	maneuver_time = 2000,
	mass = 2 * FlyingObject.unity,
	avg_spline_dist = 30*guim,
	step = 4*guim,
	accel_dist = 40*guim,
	decel_dist = 40*guim,
	move_speed = 16*guim,
	min_speed = 4*guim,
	max_yaw_speed = 150*60,
	max_roll_speed = 60*60,
	thrust_max = 20*guim,
	hover_height = 7*guim,
	min_hover_height = 1*guim,
	starting_angle_error = 150 * 60,
	start_dir_obj = true,
	auto_landing = true,
	landing_pos = false,
	
	run_cmd_on_land = false,
}

function PickDroneSpawnPt(drone)
	local city = drone.city
	local cc = drone.command_center or drone.holder
	local pt = cc and GetRandomPassableAround(cc, const.CommandCenterDefaultRadius * const.GridSpacing)
	if not pt then
		for _, dome in ipairs(city.labels.Dome) do
			pt = dome:PickColonistSpawnPt()
			if pt then
				break
			end
		end
	end
	return pt or GetRandomPassable(drone:GetMap())
end

function FlyingDrone:PickEntity()
	local new_entity = FlyingDrone.entity
	
	if new_entity ~= self:GetEntity() then
		assert(IsValidEntity(new_entity))
		self:ChangeEntity(new_entity)
	end
end

function FlyingDrone:Done(done_map)
	if done_map then return end
	self:ReleaseLandingPos()
end

function FlyingDrone:GetLogicalPos()
	return FlyingObject.GetLogicalPos(self)
end

function FlyingDrone:MoveSleep(t)
	return Drone.MoveSleep(self, t)
end

function FlyingDrone:IsLanded()
	return self:GetGameFlags(gofSpecialOrientMode) ~= 0
end

function FlyingDrone:ReleaseLandingPos()
	local landing_pos = self.landing_pos
	if not landing_pos then
		return
	end
	self.landing_pos = false
	FlyingDroneLandings[landing_pos] = nil
end

function FlyingDrone:ReserveLandingPos(landing_pos)
	assert(not self.landing_pos)
	self.landing_pos = landing_pos
	FlyingDroneLandings[landing_pos] = true
end

function FlyingDrone:OnCommandStart()
	self.run_cmd_on_land = nil
	Drone.OnCommandStart(self)
	FlyingObject.OnCommandStart(self)
end

function FlyingDrone:TakeOff()
	self:SetState("fly")
	self:ClearGameFlags(gofSpecialOrientMode)
end

function FlyingDrone:LandingEnd()
	self:SetState("idle")
	self:SetGameFlags(gofSpecialOrientMode)
	self:SetAcceleration(0)
	
	if self.run_cmd_on_land then
		self:SetCommand(self.run_cmd_on_land)
	end
end

function FlyingDrone:CanBeControlled()
	return not self.run_cmd_on_land and Drone.CanBeControlled(self)
end

function FlyingDrone:SetDisablingCommand(cmd, ...)
	if self:IsLanded() then
		self:SetCommand(cmd, ...)
	else
		self.run_cmd_on_land = self.run_cmd_on_land or "Malfunction"
	end
end

function FlyingDrone:Malfunction()
	assert(self:IsLanded())
	Drone.Malfunction(self)
end

function FlyingDrone:Freeze()
	assert(self:IsLanded())
	Drone.Freeze(self)
end

function FlyingDrone:NoBattery()
	assert(self:IsLanded())
	Drone.NoBattery(self)
end

function FlyingDrone:Dead(...)
	if not self:IsLanded() then
		self:Land()
	end
	Drone.Dead(self, ...)
end

function FlyingDrone:OnStartWaitingCommand()
	if not self:IsLanded() then
		self:Land()
	end
end

function FlyingDrone:Land(time)
	if self:IsLanded() then
		if time then
			self:MoveSleep(time)
		end
		return
	end
	local pos = self:GetPos()
	local h = self:GetMap():GetHeight(pos)
	local dh = (pos:z() or h) - h
	if dh > guim then
		local accel
		local dest = pos:SetZ(h)
		accel, time = self:GetAccelerationAndTime(dest, 0, dh)
		self:SetAcceleration(accel)
		self:SetPos(dest, time)
	end
	if time then
		self:MoveSleep(time)
	end
	self:LandingEnd()
end

function FlyingDrone:GetSkins()
end

function FlyingDrone:Goto(dest, ...)
	if not dest then return false end
	self:ReleaseLandingPos()
	local param = ...
	if param == "sl" or HasDustStorm(self:GetMap()) then
		return self:TerrainGoto(dest, ...)
	end
	local map = self:GetMap()
	if not self:IsValidPos() or not map:IsPointInBounds(self) or self.holder then
		assert(false, "Flying drone in invalid state for flying!")
		local pt = PickDroneSpawnPt(self)
		if not pt then
			return
		end
		self:SetHolder(false)
		self:SetPos(pt)
	end
	local path_count = self:GetPathPointCount()
	if path_count > 0 then
		local end_point = self:GetPathPoint(path_count)
		local tunnel, param = pf.GetTunnel(self, self:GetPos(), end_point)
		if tunnel then
			tunnel:TraverseTunnel(self, self, end_point, param)
		end
	end
	
	local reserve_pos
	local pfclass = self.pfclass
	local x0, y0, z0 = self:GetVisualPosXYZ()
	local origin = point(x0, y0, z0)
	local dest_pos = dest
	while type(dest_pos) == "table" do
		if IsValid(dest_pos) then
			if type(param) == "number" then
				local len = dest_pos:GetDist2D(origin)
				dest_pos = origin + MulDivRound(dest_pos:GetPos() - origin, Max(0, len - param), len)
			elseif type(param) ~= "string" or not dest_pos:HasSpot(param) then
				dest_pos = dest_pos:GetPos()
			else
				local max_dist_err = 10*guim
				local landings = FlyingDroneLandings
				local x, y, xs, ys
				local i1,i2 = dest_pos:GetSpotRange(param)
				local is = self:Random(i1, i2)
				for i=i1,i2 do
					local xi, yi = dest_pos:GetSpotPosXYZ(i)
					xi, yi = map:GetPassablePointNearby(xi, yi, pfclass, max_dist_err)
					if xi then
						if is == i then
							xs, ys = xi, yi
						end
						if not x or IsCloser2D(x0, y0, xi, yi, x, y) then
							local pos_i = EncodePoint(xi, yi)
							if not landings[pos_i] then
								x, y = xi, yi
								reserve_pos = pos_i
							end
						end
					end
				end
				if not x then
					if xs then
						x, y = xs, ys
					else
						local spot = dest_pos:GetNearestSpot(param, origin)
						x, y = dest_pos:GetSpotPosXYZ(spot)
					end
				end
				dest_pos = point(x, y)
			end
		elseif dest_pos[1] then
			local j = 1
			for i=2,#dest_pos do
				if IsCloser2D(origin, dest_pos[i], dest_pos[j]) then
					j = i
				end
			end
			dest_pos = dest_pos[j]
		else
			return false
		end
	end
	local dome1, dome2
	if not GetOpenAirBuildings(map) then
		local object_hex_grid = GetObjectHexGrid(self)
		dome1 = GetDomeAtPoint(object_hex_grid, origin)
		dome2 = GetDomeAtPoint(object_hex_grid, dest_pos)
	end
	if dome1 then
		if dome1 == dome2 then
			return self:TerrainGoto(dest, ...)
		end
		local entry_pos = dome1:GetEntrancePos(self, "entrance", "Doorexit2")
		assert(entry_pos)
		if entry_pos then
			self:TerrainGoto_NoDestlock(entry_pos)
		end
		origin = self:GetVisualPos()
	end
	assert(map:IsPointInBounds(dest_pos))
	dest_pos = not reserve_pos and map:GetPassablePointNearby(dest_pos, pfclass) or dest_pos
	if not dest_pos then return false end
	local flight_dest = dest_pos
	local flight_dome = dome2
	if dome2 then
		local entry_pos = dome2:GetEntrancePos(self)
		assert(entry_pos)
		if entry_pos then
			flight_dest = entry_pos
		end
	else
		local max_height = self.hover_height - self.min_hover_height
		local x, y = self:GetHeightAround(max_height, flight_dest)
		if not x or not terrain.IsPassable(self, x, y) then
			return self:TerrainGoto(dest, ...)
		end
		flight_dest = point(x, y)
	end
	if self:IsCloser2D(flight_dest, self.min_flight_dist) then
		local pos0 = self:GetPos()
		while true do
			local status = self:Step(dest, ...)
			if status == 0 then
				return true
			elseif status == pfTunnel then
				if not self:TraverseTunnel() then
					break
				end
			elseif status < 0 then
				break
			end
			if self:GetPos() ~= pos0 then
				if self:GetPathLen() > self.min_flight_dist + flight_dest:Dist2D(dest_pos) then
					self:ClearPath()
					break
				end
				self:StartMoving()
				self:Land(status)
				local success = self:TerrainGoto(dest, ...)
				self:StopMoving()
				return success
			end
			Sleep(status)
		end
	end
	if not self:IsCloser2D(dest_pos, guim) then
		local flight_path = self:CalcPath(origin, flight_dest)
		if flight_path then
			if reserve_pos then
				self:ReserveLandingPos(reserve_pos)
			end
			self:ClearPath()
			self:TakeOff()
			self:FollowPathCmd(flight_path)
			if IsValid(flight_dome) then
				local outer_dome_point = flight_dome:GetEntrancePos(self, "entrance", "Doorentrance1")
				if self:TerrainGoto_NoDestlock(outer_dome_point) then
					local inner_dome_point = flight_dome:GetEntrancePos(self, "entrance", "Doorexit1")
					self:TerrainGoto_NoDestlock(inner_dome_point)
				end
			end
		end
	end
	return self:TerrainGoto(dest, ...)
end

function FlyingDrone:Idle()
	Drone.Idle(self)
	self:Land()
end

function FlyingDrone:TerrainGoto(...)
	self:Land()
	return Drone.Goto(self, ...)
end

local InvalidZ = const.InvalidZ
function FlyingDrone:ClearPath()
	local x, y, z = self:GetPosXYZ()
	local time = self:TimeToPosInterpolationEnd()
	Drone.ClearPath(self)
	self:SetPos(x, y, z or InvalidZ, time)
end

function FlyingDrone:TerrainGoto_NoDestlock(...)
	local flags = self:GetPathFlags(pfmDestlockAll)
	if flags == 0 then
		return self:TerrainGoto(...)
	end
	self:ChangePathFlags(0, flags)
	if flags == pfmDestlock then
		self:PushDestructor(function(self)
			self:ChangePathFlags(pfmDestlock, 0)
		end)
	elseif flags == pfmDestlockSmart then
		self:PushDestructor(function(self)
			self:ChangePathFlags(pfmDestlockSmart, 0)
		end)
	else
		self:PushDestructor(function(self)
			self:ChangePathFlags(pfmDestlockAll, 0)
		end)
	end
	local res = self:TerrainGoto(...)
	self:PopDestructor()
	self:ChangePathFlags(flags, 0)
	return res
end

function OnMsg.DustStormEnded(map)
	map:MapForEach("map", "FlyingDrone", Drone.ResetUnreachablesTable)
end

----

if Platform.developer then

function DbgShowDroneLandingSpots()
	DbgClearVectors()
	for landing_pos in pairs(FlyingDroneLandings) do
		local x, y = DecodePoint(landing_pos)
		DbgAddVector(point(x, y), 100*guim)
	end
end

end
