local eChangeOnly = const.eChangeOnly
local AnimSpeedScale = const.AnimSpeedScale
local AnimSpeedScale2 = AnimSpeedScale * AnimSpeedScale

function GetEntityAnimMoments(entity, anim, moment_type)
	local anim_entity = GetAnimEntity(entity, anim)
	local preset_group = anim_entity and Presets.AnimMetadata[anim_entity]
	local preset_anim = preset_group and preset_group[anim]
	local moments = preset_anim and preset_anim.Moments
	if moments and moment_type then
		moments = table.ifilter(moments, function(_, m, moment_type)
			return m.Type == moment_type
		end, moment_type)
	end
	return moments or empty_table
end
local GetEntityAnimMoments = GetEntityAnimMoments

function CObject:GetAnimMoments(anim, moment_type)
	return GetEntityAnimMoments(self:GetEntity(), anim or self:GetStateText(), moment_type)
end

function CObject:IterateMoments(anim, phase, moment_index, moment_type, reversed, looping, moments, duration)	
	moments = moments or self:GetAnimMoments(anim)
	local count = #moments
	if count == 0 or moment_index <= 0 then
		return false, -1
	end
	duration = duration or GetAnimDuration(self:GetEntity(), anim)
	local count_down = moment_index
	local next_loop

	if not reversed then
		local time = -phase		-- current looped beginning time of the animation
		local idx = 1
		while true do
			if idx > count then	-- if we are out of moments for this loop - start over with increased time
				if not looping then
					return false, -1
				end
				idx = 1
				time = time + duration
				if count_down == moment_index and time > duration then
					return false, -1		-- searching for non-existent moment
				end
				next_loop = true
			end
			local moment = moments[idx]
			if (not moment_type or moment_type == moment.Type) and time + moment.Time >= 0 then
				if count_down == 1 then
					return moment.Type, time + Min(duration-1, moment.Time), moment, next_loop
				end
				count_down = count_down - 1
			end
			idx = idx + 1
		end
	else
		local time = phase - duration
		local idx = count
		while true do
			if idx == 0 then
				if not looping then
					return false, -1
				end
				idx = count
				time = time + duration
				if count_down == moment_index and time > duration then
					return false, -1		-- searching for non-existent moment
				end
				next_loop = true
			end
			local moment = moments[idx]
			if (not moment_type or moment_type == moment.Type) and time + duration - moment.Time >= 0 then
				if count_down == 1 then
					return moment.Type, time + duration - moment.Time, moment, next_loop
				end
				count_down = count_down - 1
			end
			idx = idx - 1
		end
	end
end

function CObject:GetChannelData(channel, moment_index)
	local reversed = self:IsAnimReversed(channel)
	if moment_index < 1 then
		reversed = not reversed
		moment_index = -moment_index
	end
	local looping = self:IsAnimLooping(channel)
	local anim = GetStateName(self:GetAnim(channel))
	local phase = self:GetAnimPhase(channel)
	
	return anim, phase, moment_index, reversed, looping
end

local function ComputeTimeTo(anim_time, combined_speed, looping)
	if combined_speed == AnimSpeedScale2 then
		return anim_time
	end
	if combined_speed == 0 then
		return max_int
	end
	local time = anim_time * AnimSpeedScale2 / combined_speed
	if time == 0 and anim_time ~= 0 and looping then
		return 1
	end
	return time
end

function CObject:TimeToMoment(channel, moment_type, moment_index)
	if moment_index == nil and type(channel) == "string" then
		channel, moment_type, moment_index = 1, channel, moment_type
	end
	local anim, phase, index, reversed, looping = self:GetChannelData(channel, moment_index or 1)
	local _, anim_time = self:IterateMoments(anim, phase, index, moment_type, reversed, looping)
	if anim_time == -1 then
		return
	end
	local combined_speed = self:GetAnimSpeed(channel) * self:GetAnimSpeedModifier()
	return ComputeTimeTo(anim_time, combined_speed, looping)
end

function CObject:OnAnimMoment(moment, anim, remaining_duration, moment_counter, loop_counter)
	PlayFX(FXAnimToAction(anim), moment, self)
end

function CObject:PlayTimedMomentTrackedAnim(state, duration, skip_transition)
	return self:WaitMomentTrackedAnim(state, skip_transition, nil, nil, nil, nil, nil, duration)
end

function CObject:PlayAnimWithCallback(state, moment, callback, ...)
	return self:WaitMomentTrackedAnim(state, nil, nil, nil, nil, nil, nil, nil, moment, callback, ...)
end

function CObject:PlayMomentTrackedAnim(state, count, flags, crossfade, duration, moment, callback, ...)
	return self:WaitMomentTrackedAnim(state, nil, nil, nil, count, flags, crossfade, duration, moment, callback, ...)
end

function CObject:WaitMomentTrackedAnim(state, skip_transition, wait_func, wait_param, count, flags, crossfade, duration, moment, callback, ...)
	if not IsValid(self) then return "invalid" end
	if (state or "") ~= "" then
		if not self:HasState(state) then
			dbg(GameTestsError("once", "Missing animation:", self:GetEntity() .. '.' .. state))
			duration = duration or 1000
		else
			flags = flags or 0
			if not skip_transition then
				local transition_flags, transition
				while true do
					transition = self:GetAnimTransition(state, transition)
					if not transition then
						break
					end
					if not transition_flags then
						flags = flags & ~eChangeOnly
						transition_flags = flags | eChangeOnly -- try finish the previous transition
					end
					local err = self:WaitMomentTrackedAnim(transition, true, wait_func, wait_param, nil, transition_flags)
					if err and err ~= "break" then
						return err
					end
					transition_flags = flags
				end
			end
			self:SetState(state, flags, crossfade)
			local anim_duration = self:GetAnimDuration()
			if anim_duration == 0 then
				dbg(GameTestsError("once", "Zero length animation:", self:GetEntity() .. '.' .. state))
				duration = duration or 1000
			else
				local channel = 1
				if not duration then
					if count then
						duration = count * anim_duration
					else
						duration = anim_duration
						if flags & eChangeOnly ~= 0 then
							-- only wait to finish the animation
							local remaining = duration - self:GetAnimPhase()
							assert(remaining > 1 or self:IsAnimLooping())
							if remaining > 1 then
								duration = remaining
							end
						end
					end
				end
				local moments = self:GetAnimMoments(state)
				local moment_count = table.count(moments, "Type", moment)
				if moment and callback and moment_count ~= 1 then
					dbg(StoreErrorSource(self, "The callback is supposed to be called once for animation", state, "but there are", moment_count, "moments with the name", moment))
				end
				local anim, phase, count_down, reversed, looping = self:GetChannelData(channel, 1)
				local moment_counter, loop_counter = 0, 0
				while duration > 0 do
					if not IsValid(self) then return "invalid" end
					local moment_type, time, moment_descr, next_loop = self:TimeToNextMoment(channel, count_down, anim, phase, reversed, looping, moments)
					local sleep_time
					if not time or time == -1 then
						sleep_time = duration
					else
						sleep_time = Min(duration, time)
					end
					if not wait_func then
						Sleep(sleep_time)
					elseif wait_func(wait_param, sleep_time) then
						return "msg"
					end
					
					if not IsValid(self) then return "invalid" end
					duration = duration - sleep_time
					if sleep_time == time and (duration ~= 0 or not next_loop) then
						moment_counter = moment_counter + 1
						-- moment reached
						if next_loop then
							loop_counter = loop_counter + 1
						end
						if self:OnAnimMoment(moment_type, anim, duration, moment_counter, loop_counter) == "break" then
							assert(not callback)
							return "break"
						end
						if callback then
							if not moment then
								if callback(moment_type, ...) == "break" then
									return "break"
								end
							elseif moment == moment_type then
								if callback(...) == "break" then
									return "break"
								end
								callback = nil
							end
						end
					end
					
					phase = nil
					count_down = 2
				end
			end
		end
	end
	if duration and duration > 0 then
		if not wait_func then
			Sleep(duration)
		elseif wait_func(wait_param, duration) then
			return "msg"
		end
	end
	if callback and moment then
		callback(...)
	end
end

function CObject:TimeToNextMoment(channel, index, anim, phase, reversed, looping, moments)
	anim = anim or GetStateName(self:GetAnim(channel))
	phase = phase or self:GetAnimPhase(channel)
	if reversed == nil then
		reversed = self:IsAnimReversed(channel)
	end
	if looping == nil then
		looping = self:IsAnimLooping(channel)
	end
	if index < 1 then
		reversed = not reversed
		index = -index
	end
	local moment_type, anim_time, moment_descr, next_loop = self:IterateMoments(anim, phase, index, nil, reversed, looping, moments)
	if anim_time == -1 then
		return
	end
	local combined_speed = self:GetAnimSpeed(channel) * self:GetAnimSpeedModifier()
	local time = ComputeTimeTo(anim_time, combined_speed, looping)
	
	return moment_type, time, moment_descr, next_loop
end

function CObject:TypeOfMoment(channel, moment_index)
	local anim, phase, index, reversed, looping = self:GetChannelData(channel, moment_index or 1)
	return self:IterateMoments(anim, phase, index, false, reversed, looping)
end

function CObject:GetAnimMoment(anim, moment_type, moment_index, raise_error)
	local _, anim_time = self:IterateMoments(anim, 0, moment_index or 1, moment_type, false, self:IsAnimLooping())
	if anim_time ~= -1 then
		return anim_time
	end
	if not raise_error then
		return
	end
	assert(false, string.format("No such anim moment: %s.%s.%s", self:GetEntity(), anim, moment_type), 1)
	return self:GetAnimDuration(anim)
end

function CObject:GetAnimMomentType(anim, moment_index)
	local moment_type = self:IterateMoments(anim, 0, moment_index or 1, false, false, self:IsAnimLooping())
	if not moment_type or moment_type == "" then
		return
	end
	return moment_type
end

function CObject:GetAnimMomentsCount(anim, moment_type)
	return #self:GetAnimMoments(anim, moment_type)
end

-- TODO: maybe return directly the (filtered) table from the Presets.AnimMetadata
function GetStateMoments(entity, anim)
	local moments = {}
	for idx, moment in ipairs(GetEntityAnimMoments(entity, anim)) do
		moments[idx] = {type = moment.Type, time = moment.Time}
	end
	return moments
end

function GetStateMomentsNames(entity, anim)
	if not IsValidEntity(entity) or GetStateIdx(anim) == -1 then return empty_table end
	local moments = {}
	for idx, moment in ipairs(GetEntityAnimMoments(entity, anim)) do
		moments[moment.Type] = true
	end
	return table.keys(moments, true)
end

function GetEntityDefaultAnimMetadata()
	local entityDefaultAnimMetadata = {}
	for name, entity_data in pairs(EntityData) do
		if entity_data.anim_components then
			local anim_components = table.map( entity_data.anim_components, function(t) return AnimComponentWeight:new(t) end )
			local animMetadata = AnimMetadata:new({id = "__default__", group = name, AnimComponents = anim_components})
			entityDefaultAnimMetadata[name] = { __default__ = animMetadata }
		end
	end
	return entityDefaultAnimMetadata
end

function ReloadAnimData()
	ReloadAnimComponentDefs(AnimComponents)
	
	ClearAnimMetaData()
	LoadAnimMetaData(Presets.AnimMetadata)
	LoadAnimMetaData(GetEntityDefaultAnimMetadata())
	
	local speed_scale = const.AnimSpeedScale
	for _, entity_meta in ipairs(Presets.AnimMetadata) do
		for _, anim_meta in ipairs(entity_meta) do
			local speed_modifier = anim_meta.SpeedModifier * speed_scale / 100
			SetStateSpeedModifier(anim_meta.group, GetStateIdx(anim_meta.id), speed_modifier)
		end
	end
end

function OnMsg.DataChanged(classes)
	if not classes or classes.AnimComponent or classes.AnimMetadata then
		ReloadAnimData()
	end
end