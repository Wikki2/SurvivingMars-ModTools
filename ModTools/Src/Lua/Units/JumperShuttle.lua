DefineClass.JumperShuttle = {
	__parents = { "CargoShuttle" },
	
	entity = "ParadoxJumperShuttle",
	
	display_name = T(10280, "Jumper Shuttle"),
	description = T(10490, "Quickly transports resources between Depots and Colonists between Domes."),
	display_icon = "UI/IconsRemaster/Buildings/jumper_shuttle.tga",
	
	fx_actor_class = "JumperShuttle",
	fx_actor_base_class = false,
	
	encyclopedia_id = "JumperShuttle",
	
	palette = false,
	
	avoid_height = 20*guim,
	collision_radius = 5*guim,
	pitch_modifier = 0,
	
	min_jump_dist = 300*guim,
	accel_dist_pct = 10,
	decel_dist_pct = 20,
	camera_follow_disabled = true,
}

function JumperShuttle:JumpDstr()
	self:PlayFX("Jump", "end")
	self:PlayFX("JumpUp", "end")
	self:PlayFX("JumpDown", "end")
	self:PlayFX("Accelerate", "end")
	self:PlayFX("Decelerate", "end")
	self:OnRotationEnd()
	if not IsValid(self) then
		return
	end
	self:SetAcceleration(0)
	self:SetGravity(0)
	self:ClearGameFlags(const.gofAlwaysRenderable)
end

function JumperShuttle:OnAccelerationStart()
	self:PlayFX("Accelerate", "start")
end

function JumperShuttle:OnAccelerationEnd()
	self:PlayFX("Accelerate", "end")
end

function JumperShuttle:OnCommandStart()
	self:JumpDstr()
	CargoShuttle.OnCommandStart(self)
end

function JumperShuttle:Goto(dest)
	local flight_cache = GetFlightCache(self)
	local dest_pos = dest:SetZ(flight_cache:GetHeight(dest:xy()) + self.hover_height)
	local my_pos = self:GetVisualPos()
	local vector = dest - my_pos
	local dist = vector:Len2D()
	if dist > self.min_jump_dist then
		local accel_dist = MulDivRound(dist, self.accel_dist_pct, 100)
		local decel_dist = MulDivRound(dist, self.decel_dist_pct, 100)
		local start_dir = SetLen2D(vector, accel_dist):SetZ(accel_dist)
		local end_dir = SetLen2D(-vector, decel_dist):SetZ(decel_dist)
		local start_pt = my_pos + start_dir
		local end_pt = dest_pos + end_dir
		local gravity = 3711
		local gravity_time, start_speed = Flight_GravityAngleTime(start_pt, end_pt, 45*60, gravity)
		if gravity_time then
			self:SetGameFlags(const.gofAlwaysRenderable)
			local roll, pitch, yaw = self:GetRollPitchYaw()
			self:PlayFX("Jump", "start")
			self:PlayFX("JumpUp", "start")
			local accel, accel_time = self:GetAccelerationAndTime(start_pt, start_speed, 0)
			self:PlayFX("Accelerate", "start")
			self:SetAcceleration(accel)
			self:SetPos(start_pt, accel_time)
			self:SetRollPitchYaw(0, pitch, yaw, accel_time)
			self:MoveSleep(accel_time)
			self:SetAcceleration(0)
			self:PlayFX("Accelerate", "hit")
			self:PlayFX("Accelerate", "end")
			self:SetGravity(gravity)
			self:SetPos(end_pt, gravity_time)
			self:SetRollPitchYaw(0, 0, yaw, gravity_time / 2)
			self:MoveSleep(gravity_time / 2)
			self:PlayFX("JumpUp", "end")
			self:PlayFX("JumpDown", "start")
			self:SetRollPitchYaw(0, pitch - 90*60, yaw, gravity_time / 2)
			self:MoveSleep(gravity_time / 2)
			self:SetGravity(0)
			local decel, decel_time = self:GetAccelerationAndTime(dest_pos, 0)
			self:PlayFX("Decelerate", "start")
			self:SetAcceleration(decel)
			self:SetPos(dest_pos, decel_time)
			self:SetRollPitchYaw(0, 0, yaw, decel_time)
			self:MoveSleep(decel_time)
			self:PlayFX("Decelerate", "hit")
			self:SetAcceleration(0)
			self:JumpDstr()
			return true
		end
	end
	local path = self:CalcPath(my_pos, dest_pos)
	if not path then
		return
	end
	return self:FollowPathCmd(path)
end

----

if Platform.editor then
	
function OnMsg.GatherFXActions(list)
	list[#list + 1] = "Accelerate"
	list[#list + 1] = "Decelerate"
	list[#list + 1] = "Jump"
	list[#list + 1] = "JumpUp"
	list[#list + 1] = "JumpDown"
end

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "JumperShuttle"
end
	
end