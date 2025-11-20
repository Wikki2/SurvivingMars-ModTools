DefineClass.AsteroidCatcherBase = 
{
	__parents = {"OutsideBuildingWithShifts"},

	captures = false,
}

function AsteroidCatcherBase:Done()
	self:ReleaseAsteroids()
end

function AsteroidCatcherBase:GetCaptureCapacity()
	return self.max_shifts - table.icount(self.closed_shifts, true)
end

function AsteroidCatcherBase:GetFuelConsumption()
	return #self.captures * const.Cost.AsteroidCatcherFuelPerShift
end

function AsteroidCatcherBase:GetAttachObject(spot_idx)
	for i = 1, self:GetNumAttaches() do
		local attach = self:GetAttach(i)
		if attach:GetAttachSpot() == spot_idx then
			return attach
		end
	end
end

function AsteroidCatcherBase:GetStandRocketSpots()
	local spot1, spot2 = self:GetSpotRange("Autoattach")
	local stands = {}
	local rockets = {}
	for spot = spot1, spot2 do
		local ann = self:GetSpotAnnotation(spot)
		if ann:match("AsteroidCatcher_RocketStand") then
			table.insert(stands, spot)
		elseif ann:match("AsteroidCatcher_Rocket") then
			table.insert(rockets, spot)
		end
	end
	local stand_rocket = {}
	for _, rocket in ipairs(rockets) do
		local pos = self:GetSpotVisualPos(rocket)
		local stand = table.min(stands, function(spot)
			return pos:Dist(self:GetSpotVisualPos(spot))
		end)
		stand_rocket[stand] = rocket
	end

	return stands, stand_rocket
end

function AsteroidCatcherBase:Shoot()
	local time_start = GameTime()
	local stands, stand_rocket = self:GetStandRocketSpots()
	local stand_spot = self:TableRand(stands)
	local rocket_spot = stand_rocket[stand_spot]
	local stand = self:GetAttachObject(stand_spot)
	local rocket = self:GetAttachObject(rocket_spot)

	-- release
	self:SetState("working")
	stand:SetState("working")
	rocket:SetState("working")
	PlayFX("AsteroidCatcher", "release", stand)
	Sleep(stand:TimeToAnimEnd())
	Sleep(const.Gameplay.AsteroidCatcherRocketLaunchDelay)		-- give it some time for FXes

	-- launch
	rocket:Detach()
	local angle, axis = self:GetSpotVisualRotation(rocket_spot)
	local dir = RotateAxis(axis_z, axis, angle)
	PlayFX("AsteroidCatcher", "launch", rocket, rocket:GetPos(), dir)
	local dest = rocket:GetPos() + SetLen(dir, const.Gameplay.AsteroidCatcherRocketFlightDist)
	local accel, time = rocket:GetAccelerationAndTime(dest, const.Gameplay.AsteroidCatcherRocketAcceleration)
	rocket:SetAcceleration(accel)
	rocket:SetPos(dest, time)
	Sleep(const.Gameplay.AsteroidCatcherRocketReloadDelay)		-- give it some time for FXes
	
	-- reload
	local new_rocket = PlaceObject("AsteroidCatcher_Rocket", nil, self)
	self:SetState("idle")
	stand:SetState("idle")
	self:Attach(new_rocket, rocket_spot)
	Sleep(time - const.Gameplay.AsteroidCatcherRocketReloadDelay)
	local time_elpased = GameTime() - time_start
	if time_elpased < const.Gameplay.AsteroidCatcherRocketFlyTime then
		Sleep(const.Gameplay.AsteroidCatcherRocketFlyTime - time_elpased)
	end
end

function AsteroidCatcherBase:Consume_Workshift()
	if self.consumption_type == g_ConsumptionType["Workshift"] then
		return self:Consume_Internal(#self.captures * self.consumption_amount)
	end
end

function AsteroidCatcherBase:OnChangeWorkshift(old_shift, new_shift)
	if not self:CanWork() then
		self:ReleaseAsteroids()
	end
	OutsideBuildingWithShifts.OnChangeWorkshift(self, old_shift, new_shift)
	if not self:CanWork() then
		return
	end

	local capacity = self:GetCaptureCapacity()
	local colony = self.city.colony
	for _, asteroid in ipairs(colony.asteroids) do
		local captured = colony:IsAsteroidCaptured(asteroid, self)
		-- NOTE: Asteroid Catcher is unique building - otherwise the logic below won't work!
		if captured then
			local capture_descr = table.find_value(self.captures, "asteroid", asteroid)
			assert(capture_descr)
			if new_shift == capture_descr.shift then
				-- NOTE: always shoot - to justify fuel consumption if captured
				self:CreateGameTimeThread(self.Shoot, self)
			end
		elseif #self.captures < capacity then
			local shift_capture = table.find_value(self.captures, "shift", new_shift)
			if not shift_capture then
				self:CreateGameTimeThread(function(self, shift, asteroid)
					self:Shoot()
					self.captures = self.captures or {}
					table.insert(self.captures, {shift = shift, asteroid = asteroid})
					colony:CaptureAsteroid(asteroid, self)
					Msg("OnAsteroidCatch", self, asteroid)
				end, self, new_shift, asteroid)
			end
		end
	end
end

function AsteroidCatcherBase:RemoveCapture(idx)
	local asteroid = self.captures[idx].asteroid
	table.remove(self.captures, idx)
	self.city.colony:ReleaseAsteroid(asteroid, self)
end

function AsteroidCatcherBase:OnShiftClosed(shift)
	local idx = table.find(self.captures, "shift", shift)
	if idx then
		self:RemoveCapture(idx)
	end
end

function AsteroidCatcherBase:GetCapturedAsteroids()
	local captures = {}
	for _, capture in ipairs(self.captures) do
		table.insert(captures, capture.asteroid.title)
		table.insert(captures, "\n")
	end

	return TConcat(captures)
end

function AsteroidCatcherBase:ReleaseAsteroid(asteroid)
	local idx = table.find(self.captures, "asteroid", asteroid)
	if idx then
		self:RemoveCapture(idx)
		return true
	end
end

function AsteroidCatcherBase:ReleaseAsteroids()
	for idx, capture in ripairs(self.captures) do
		self:RemoveCapture(idx)
	end
end

function AsteroidCatcherBase:CheatShoot()
	CreateGameTimeThread(function()
		self:Shoot()
	end)
end

function AsteroidCatcherBase:OnSetUIWorking(work)
	OutsideBuildingWithShifts.OnSetUIWorking(self, work)
	self:ReleaseAsteroids()
end

function AsteroidCatcherBase:OnDemolish()
	OutsideBuildingWithShifts.OnDemolish(self)
	self:ReleaseAsteroids()
end

function OnMsg.AsteroidLost(asteroid)
	for _, map in ipairs(LoadedMaps) do
		for _, bld in ipairs(map.City.labels.AsteroidCatcher) do
			if bld:ReleaseAsteroid(asteroid) then
				return
			end
		end
	end
end

DefineClass.AsteroidCatcher_Rocket = 
{
	__parents = {"AutoAttachObject"},
}

function AsteroidCatcher_Rocket:Init()
	local logo = g_CurrentMissionParams.idMissionLogo or GetDefaultMissionSponsorLogo(g_CurrentMissionParams.idMissionSponsor)
	SetRocketLogo(self, logo)
end