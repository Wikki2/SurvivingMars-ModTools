function MapsCombo(additional)
	local maps = ListMaps()
	if additional then
		table.insert(maps, 1, additional)
	end
	return maps
end

function SceneActorsCombo()
	return function (obj, scene)
		return scene:GetActors()
	end
end

function ActorsCombo()
	return function()
		return table.keys2(groups, true, "")
	end
end

function SceneMemberCombo(member, default)
	return function (obj, scene)
		local values = {}
		for i = 1, #scene do
			local seq = scene[i]
			for j = 1, #seq do
				local action = seq[j]
				if action:HasMember(member) and type(action[member]) == "string" then
					values[action[member]] = true
				end
			end
		end
		if default then
			values[default] = nil
		end
		return table.keys2(values, true, default)
	end
end

function GetActorObj(actor)
	local group = GetGroupRef(actor)
	if not group then return end
	for i = 1, #group do
		if not group[i]:IsKindOf("Template") then
			return group[i]
		end
	end
	return group[1]
end

function GetActorObjs(actor)
	local group = GetGroupRef(actor)
	if not group then return {} end
	local res = {}
	for i = 1, #group do
		if not group[i]:IsKindOf("Template") then
			res[#res + 1] = group[i]
		end
	end
	if #res > 0 then return res end
	return table.copy(group)
end

DefineClass.SA_Actor = {
	__parents = { "SequenceAction" },
	
	properties = {
		{ id = "actor", name = "Actor", editor = "combo", default = "", items = SceneActorsCombo() },
	},
	
	Menu = "Actor",
	MenuName = false,
	PropertyTranslation = false,
}

function SA_Actor:GetActorEntity()
	local actor_obj = GetActorObj(self.actor)
	if actor_obj then
		return actor_obj:GetEntity()
	end
	
	if g_Classes[self.actor] and rawget(g_Classes[self.actor], "entity") then
		return g_Classes[self.actor]:GetEntity()
	end
	
	return IsValidEntity("Waypoint") and "Waypoint" or "WayPoint"
end

DefineClass.SA_Marker = {
	__parents = { "SA_Actor" },
	properties = {
		{ id = "pos", name = "Pos", editor = "point", default = InvalidPos(), helper = "scene_actor_orientation", buttons = { { "Edit", "EditPos" } } , scale = 1000},
		{ id = "axis", name = "Axis", editor = "point", default = axis_z, helper = "scene_actor_orientation" },
		{ id = "angle", name = "Angle", editor = "number", default = 0, scale = 60, helper = "scene_actor_orientation", help = "0 - do not change angle" },
		{ id = "show_marker", name = "Show marker", editor = "bool", default = false},
		{ id = "ground_unit", name = "Ground unit", editor = "bool", default = true, help = "If not set Z change is used when moving actors above terrain, otherwise they are considered on the ground"},
	}
}

function SA_Marker:CreateMarker()
	if self.show_marker and self.pos ~= InvalidPos() then
		local marker = SceneMarker:new()
		marker:SetColorModifier(red)
		marker:ChangeEntity(self:GetActorEntity())
		marker:SetPos(self.pos)
		marker:SetAxis(self.axis)
		if self.angle ~= -1 then
			marker:SetAngle(self.angle)
		end
		marker:SetOpacity(50)
		return marker
	end
end

function SA_Marker:ApplyPositionAndOrientation(actors, duration, speed_change)
	if self.pos == InvalidPos() then return end
	if not actors or not actors[1] then return end
	
	duration = duration or 0

	local ptCenter = GetWeightPos(actors)
	local vec = self.pos - ptCenter
	local dist = vec:Len()
	local base_angle = #actors > 0 and actors[1]:GetAngle()

	for i = 1, #actors do
		local actor = actors[i]
		local pos = actor:GetVisualPos()
		local offset = Rotate(pos - ptCenter, self.angle - base_angle)
		if not self.ground_unit then
			offset = offset:SetZ(0)
		end
		local dest = self.pos + offset
		if not speed_change or speed_change == 0 then
			actor:SetAcceleration(0)
		else
			local speed = MulDivRound(pos:Dist(dest), 1000, duration)
			local acc = actor:GetAccelerationAndFinalSpeed(dest, Max(0, speed - speed_change / 2), duration)  
			actor:SetAcceleration(acc)
		end
		actor:SetPos(dest, duration)
		if self.angle ~= 0 then
			actor:SetAxisAngle(self.axis, self.angle + actor:GetAngle() - base_angle, duration)
		end
		actor:InvalidateSurfaces()
	end
end

local function GetActorTemplates(group)
	local objs = groups[group] or ""
	local templates = {}
	for i = 1, #objs do
		if IsKindOf(objs[i], "ActorTemplate") then
			templates[#templates + 1] = objs[i]
		end
	end
	return templates
end

function SA_Marker.EditPos(sequence, action)
	if action.pos == InvalidPos() then
		local actors = GetActorTemplates(action.actor)
		action.pos = (#actors > 0) and GetWeightPos(actors) or GetVisiblePos()
		PropEditorObjChanged(sequence)
	end
	local windowID = PropEditor_IsObjectEdited(sequence)
	PropertyHelpers_Done(action,windowID)
	PropertyHelpers_Init(action,windowID)
	ViewPos(action.pos)
end

DefineClass.SA_Animation = {
	__parents = { "SA_Marker" },

	properties = {
		{ id = "rep", name = "Repeat range", default = range( 1, 1 ) , editor = "range", min = 1, max = 20 },
		{ id = "animation", name = "Animation", editor = "combo", default = "", items = function(obj, sequence) 
			local states =  GetStates(obj:GetActorEntity()) 
			table.sort(states)
			return states
		end },
		{ id = "duration", name = "Duration", editor = "number", default = 0 },
		{ id = "speed_change", name = "Speed change", editor = "number", default = 0, slider = true, min = -5000, max = 5000 },
		{ id = "random_phase", name = "Randomize phase", editor = "number", default = 0, min = 0, max = 100000, },
		{ id = "crossfade", name = "Crossfade", editor = "bool", default = true},
		{ id = "reverse", name = "Reverse", editor = "bool", default = false},
		{ id = "anim_speed", name = "Animation speed", editor = "number", default = 100},
		{ id = "wait_anim_end", name = "Wait animation end", editor = "bool", default = true},
	},

	MenuName = "Animation",
	actor_objects = false,

	mutable = true,
}

function SA_Animation:OnPropertyChanged(prop_id)
	if prop_id == "animation" and self.animation then
		local helper = PropertyHelpers[self].pos
		if helper then
			helper:Update()
		end
	end
end

function SA_Animation:Exec(sequence_player, ip)
	local scene = sequence_player.seq_list	
	local actors = scene:ResolveActorObjects(self.actor, self)
	
	if not actors or not actors[1] then
		sequence_player:Error(self, "Invalid actor '%s' in Animation action", self.actor)
		Sleep(1000)
		return
	end
	
	if self.animation == "" then return end
		
	self.actor_objects = actors
	
	local duration = 0
	for i = 1, #actors do
		local actor = actors[i]
		actor:SetAnimSpeedModifier(self.anim_speed * 10)
		local flags = self.crossfade and 0 or const.eDontCrossfade
		if self.reverse then flags = flags + const.eReverse end
		actor:SetState(self.animation, flags)
		if self.random_phase == true then self.random_phase = 100000 end
		if self.random_phase == false then self.random_phase = 0 end
		local phase = self.random_phase
		if phase == 100000 then phase = actor:GetAnimDuration() end
		if phase > 0 then
			actor:SetAnimPhase(1, actor:Random(phase))
		end
		duration = Max(duration, actor:GetAnimDuration())
	end
	
	self:ApplyPositionAndOrientation(actors, self.duration, self.speed_change)
	
	if self.wait_anim_end then
		if self.duration ~= 0 then
			Sleep(self.duration)
		else
			local rep = self.rep.from + sequence_player:Random(1 + self.rep.to - self.rep.from)
			Sleep(duration * rep)
		end
	end
end

function SA_Animation:EstimateDuration()
	return self.wait_anim_end and self.duration ~= 0 and self.duration
end

function SA_Animation:Cleanup(sequence_player, ok)
	if self.actor_objects then
		for i = 1, #self.actor_objects do
			local actor = self.actor_objects[i]
			if IsValid(actor) then
				actor:SetAcceleration(0)
				actor:SetAnimSpeedModifier(1000)
			end
		end
	end
end

function SA_Animation:ShortDescription()
	local rep = ""
	if self.rep.from ~= 1 or self.rep.to ~= 1 then
		rep = string.format("%d-%d times", self.rep.from, self.rep.to)
	end
	return string.format("%s %sanim '%s' %s", self.actor == "" and "()" or self.actor, self.reverse and "reverse " or "", self.animation, rep)
end

DefineClass.SA_WaitAnimMoment = {
	__parents = { "SA_Actor" },
	
	properties = {
		{ id = "actor", name = "Actor", editor = "combo", default = "", items = SceneActorsCombo() },
		{ id = "animation", name = "Animation", editor = "combo", default = "", items = function(obj, sequence) 
			local states =  GetStates(obj:GetActorEntity()) 
			table.sort(states)
			return states
		end },
		{ id = "moment", name = "Moment", default = "", editor = "dropdownlist", help = "Wait until actor anim reaches this moment",  items = function(obj, sequence) 			
			local moments =  GetStateMoments(obj:GetActorEntity(), EntityStates[obj.animation ~= "" and obj.animation or "idle"])
			local moments_list = {}
			table.map(moments, function(o) moments_list[#moments_list+1] = o.type end)
			table.sort(moments_list)
			return moments_list
		end },
		{ id = "offset", name = "Offset", editor = "number", default = 0, help = "Adjust wait time with offset ms"}
	},
	MenuName = "Wait Anim Moment",
	MenuSection = "Wait",
}

function SA_WaitAnimMoment:Exec(sequence_player)
	local actors = sequence_player.seq_list:ResolveActorObjects(self.actor, self)
	if not actors or not actors[1] then
		sequence_player:Error(self, "Invalid actor '%s' in Wait Anim Moment action", self.actor)
		Sleep(1000)
		return
	end
	if #actors > 1 then
		sequence_player:Error(self, "Actor '%s' resolves to multiple objects in Wait Anim Moment action", self.actor)
		Sleep(1000)
		return
	end
	if actors[1]:GetStateText() ~= self.animation then
		sequence_player:Error(self, "Actor '%s' is not using anim '%s' in Wait Anim Moment action ", self.actor, self.animation)
		Sleep(1000)
		return
	end
	local time_to_moment = actors[1]:TimeToMoment(1, self.moment) or 0
	Sleep(Max(time_to_moment + self.offset, 0))
end

function SA_WaitAnimMoment:EstimateDuration()
	return false
end

function SA_WaitAnimMoment:ShortDescription()
	return string.format("Wait until moment %s of %s's %s anim",
		SequenceMarkup_Parameter(self.moment),
		SequenceMarkup_Parameter(self.actor),
		SequenceMarkup_Parameter(self.animation)
	)
end

DefineClass.SA_Teleport = {
	__parents = { "SA_Marker" },

	MenuName = "Teleport",
}

function SA_Teleport:Exec(sequence_player, ip)
	local scene = sequence_player.seq_list	
	local actors = scene:ResolveActorObjects(self.actor, self)
	if not actors or not actors[1] then
		sequence_player:Error(self, "Invalid actor '%s' in Teleport action", self.actor)
		return
	end
	
	for i = 1, #actors do
		local actor = actors[i]
		actor:Detach()
		if actor:IsKindOf("Movable") then
			actor:ClearPath()
		end
		actor:DestroyRenderObj(true)
	end
	self:ApplyPositionAndOrientation(actors)
end

function SA_Teleport:ShortDescription()
	return string.format("Teleport %s at %s", self.actor == "" and "()" or self.actor, tostring(self.pos))
end

DefineClass.SA_Goto = {
	__parents = { "SA_Marker" },
	
	properties = {
		{ id = "animation", name = "Animation", editor = "combo", default = "", items = function(obj, sequence) 
			local states =  GetStates(obj:GetActorEntity()) 
			table.sort(states)
			return states
		end },
		{ id = "anim_speed", name = "Animation speed", editor = "number", default = 100},
		{ id = "random_phase", name = "Randomize phase", editor = "bool", default = true},
		{ id = "random_speed", name = "Randomize speed", editor = "bool", default = true},
		{ id = "straight_line", name = "Straight Line", editor = "bool", default = false},
		{ id = "restore_idle", name = "Restore Idle State", editor = "bool", default = true},
		{ id = "ignore_angle_and_axis", name = "Do not apply angle and axis @ destination reached", editor = "bool", default = false, help = "If ticked true, will not froce angle and axis on object when this seq action ends."}
	},
	
	threads = false,
	positions = false,
	angles = false,
	actors = false,

	MenuName = "Go To",

	mutable = true,
}

function SA_Goto:ShortDescription()
	return string.format("%s go to %s", self.actor == "" and "()" or self.actor, tostring(self.pos))
end

function SA_Goto:Exec(sequence_player, ip)
	local scene = sequence_player.seq_list	
	local actors = scene:ResolveActorObjects(self.actor, self)
	local actorsObjs = table.ifilter(actors, function(i, o) return IsValid(o) and  (not o:HasMember("IsDead") or not o:IsDead()) end)
	local ptCenter = GetWeightPos(actorsObjs)
	local base_angle = self.angle ~= -1 and #actorsObjs > 0 and actorsObjs[1]:GetAngle() or 0
	local action_thread = CurrentThread()
	local count = 0
	self.positions = {}
	self.angles = {}
	self.threads = {}
	self.actors = actorsObjs
	for i = 1, #self.actors do
		local actor = self.actors[i]
		if IsValid(actor) and not (actor:HasMember("IsDead") and actor:IsDead()) then
			count = count + 1
			self.positions[i] = self.pos
			if self.pos ~= InvalidPos() then
				self.positions[i] = self.pos + Rotate(actor:GetPos() - ptCenter, self.angle ~= -1 and (self.angle - base_angle) % (360 * 60) or 0)
			end
			if self.angle ~= -1 then
				self.angles[i] = (self.angle + actor:GetAngle() - base_angle) % (360 * 60)
			end
			self.threads[i] = CreateGameTimeThread(function()
				if IsValid(actor) and not (actor:HasMember("IsDead") and actor:IsDead()) then
					if actor:IsKindOf("StateObject") then
						actor:ChangeState(false)
					end
					if self.animation ~= "" then
						actor:SetMoveAnim(self.animation)
					end
					if self.random_phase then
						actor:SetState(self.animation)
						actor:SetAnimPhase(1, actor:Random(actor:GetAnimDuration()))
					end
					local anim_speed = self.anim_speed
					if self.random_speed then
						anim_speed = Max(anim_speed + actor:Random(10) - 5, 1)
					end	
					pf.SetMoveSpeed(actor, anim_speed * 10)
					local pflags = actor:GetPathFlags(const.pfmDestlockSmart + const.pfmDestlock + const.pfmCollisionAvoidance)
					actor:ChangePathFlags(0, const.pfmDestlockSmart + const.pfmDestlock + const.pfmCollisionAvoidance)
					if self.straight_line then
						actor:Goto(self.positions[i], "sl")
					else
						actor:Goto(self.positions[i])
					end
					if IsValid(actor) and not (actor:HasMember("IsDead") and actor:IsDead()) then
						actor:ChangePathFlags(pflags)
						actor:SetState("idle")
					end
				end
				count = count - 1
				if count == 0 then
					Wakeup(action_thread)
				end
			end)
		end
	end
	if count > 0 then
		WaitWakeup()
	end
end

function SA_Goto:EstimateDuration()
	return false
end

function SA_Goto:Cleanup(player)
	local actors = self.actors
	if not actors or not self.threads then
		return
	end
	local scene = player.seq_list
	local bNotTeleport = false --not bOk and not scene.camera_control and not scene.important
	for i = 1, #actors do
		local actor = actors[i]
		DeleteThread(self.threads[i])
		if IsValid(actor) and not (actor:HasMember("IsDead") and actor:IsDead()) then
			if not bNotTeleport and self.positions[i] then
				actor:SetPos(self.positions[i])
				if self.angles[i] and not self.ignore_angle_and_axis then
					actor:SetAxis(self.axis, 0)
					actor:SetAngle(self.angles[i], 0)
				end
			end
			actor:ChangePathFlags(const.pfmDestlockSmart + const.pfmCollisionAvoidance)
			actor:SetState("idle")
			if self.animation ~= "" then
				actor:SetMoveAnim(self.animation)
			end
			pf.SetMoveSpeed(actor, 1000)
			if actor:IsKindOf("StateObject") and self.restore_idle then
				actor:ChangeState("Idle")
			end
		end
	end
end

DefineClass.SA_Attach = {
	__parents = { "SA_Actor" },

	properties = {
		{ id = "attach_actor", name = "Actor to attach", editor = "combo", default = "", items = SceneActorsCombo() },
		{ id = "spot", name = "Spot", default = "Origin", editor = "combo", items = SceneMemberCombo("spot", "Origin") },
		{ id = "spot_index", name = "Spot Index", default = 1, editor = "number", help = "Index of a spot in case there are multiple spots with the same name. 0 selects one at random."},
		{ id = "keep_offset", name = "Keep offset", default = false, editor = "bool", help = "Keep the relative position of actors."},
		{ id = "on_ground", name = "Attach on ground", default = false, editor = "bool", help = "The attach sticks to the ground below/above the attach spot"},
		{ id = "auto_detach", name = "Auto detach", default = true, editor = "bool", help = "Auto detach on scene end"},
	},

	MenuName = "Attach",
}

function SA_Attach:Exec(sequence_player, ip)
	local scene = sequence_player.seq_list	
	local actors = scene:ResolveActorObjects(self.actor, self)
	if not actors or not actors[1] then
		sequence_player:Error(self, "Invalid actor '%s' in Attach action", self.actor)
		return
	end
	local attaches = scene:ResolveActorObjects(self.attach_actor, self)
	if not attaches or not attaches[1] then
		sequence_player:Error(self, "Invalid attach actor '%s' in Attach action", self.attach_actor)
		return
	end
	
	local auto_detach = self.auto_detach and SceneAutoDetach[sequence_player.seq_list]
	for i = 1, #attaches do
		local attach = attaches[i]
		local actor = actors[(i - 1) % #actors + 1]
		local spot_begin, spot_end = actor:GetSpotRange(self.spot)
		local spot
		if self.spot_index == 0 then
			spot = spot_begin + sequence_player:Random(spot_end - spot_begin)
		else
			spot = self.spot_index + (i - 1) / #actors
			spot = spot_begin + (spot - 1) % (spot_end - spot_begin + 1)
		end
		if self.keep_offset then
			local offset = Rotate(attach:GetVisualPos() - actor:GetSpotVisualPos(spot), - actor:GetAngle())
			attach:SetAttachOffset(offset)
		end
		actor:Attach(attach, spot)
		if self.on_ground then
			attach:SetGameFlags(const.gofAttachedOnGround)
		else
			attach:ClearGameFlags(const.gofAttachedOnGround)
		end
		if auto_detach then
			auto_detach[#auto_detach + 1] = attach
		end
	end
end

function SA_Attach:ShortDescription()
	return string.format("Attach %s to %s", self.attach_actor, self.actor)
end

GameVar("SceneAutoDetach", {})

function OnMsg.SceneStarted(scene, scene_player)
	SceneAutoDetach[scene] = SceneAutoDetach[scene] or {}
end

function OnMsg.SceneStopped(scene, scene_player)
	local list = SceneAutoDetach[scene] or ""
	for i = 1, #list do
		list[i]:Detach()
	end
	SceneAutoDetach[scene] = nil
end

DefineClass.SA_Detach = {
	__parents = { "SA_Actor" },
	MenuName = "Detach",
}

function SA_Detach:Exec(sequence_player, ip)
	local scene = sequence_player.seq_list	
	local actors = scene:ResolveActorObjects(self.actor, self)
	if not actors or not actors[1] then
		sequence_player:Error(self, "Invalid actor '%s' in Detach action", self.actor)
		return
	end
	
	for i = 1, #actors do
		if IsValid(actors[i]) then actors[i]:Detach() end
	end
end

function SA_Detach:ShortDescription()
	return string.format("Detach %s", self.actor)
end

DefineClass.SA_PlayFX = {
	__parents = { "SA_Actor" },
	
	properties = {
		{ id = "target", name = "Target", editor = "combo", default = "", items = SceneActorsCombo() },
		{ id = "action", name = "Action", editor = "combo", default = "any", items = function(fx) return ActionFXClassCombo() end },
		{ id = "moment", name = "Moment", editor = "combo", default = "any", items = function(fx) return ActionMomentFXCombo() end },
	},
	
	MenuName = "PlayFX",
}

local empty = { false }
function SA_PlayFX:Exec(sequence_player, ip)
	local scene = sequence_player.seq_list	
	local actors = scene:ResolveActorObjects(self.actor, self)
	local targets = scene:ResolveActorObjects(self.target, self)
	if not actors or not actors[1] then actors = empty end
	if not targets or not targets[1] then targets = empty end

	for i = 1, #actors do
		local target = targets[(i - 1) % #targets + 1]
		PlayFX(self.action, self.moment, actors[i], target)
	end
end

function SA_PlayFX:ShortDescription()
	local str = string.format("PlayFX %s", self.action)
	if self.moment ~= "any" then
		str = string.format("%s:%s", str, self.moment)
	end
	if self.actor ~= "" then
		str = string.format("%s, actor %s", str, self.actor)
	end
	if self.target ~= "" then
		str = string.format("%s, target %s", str, self.target)
	end
	return str
end


DefineClass.SA_RadialBlur = {
	__parents = { "SequenceAction" },
	
	properties = {
		{ id = "duration", name = "Duration", default = 800, editor = "number" },
		{ id = "fade_in", name = "Fade in", default = 30, editor = "number" },
		{ id = "fade_out", name = "Fade out", default = 350, editor = "number" },
		{ id = "strength", name = "Strength", default = 300, editor = "number" },
	},
	Menu = "Scene",
	MenuName = "Radial Blur",
}

-- uses RadialBlur() function from ActionFXRadialBlur
function SA_RadialBlur:Exec(sequence_player, ip)
	RadialBlur(self.duration, self.fade_in, self.fade_out, self.strength)
end

function SA_RadialBlur:ShortDescription()
	return string.format("Radial Blur %d", self.duration)
end
