CameraInterpolationTypes =
{
	linear = 0,
	spherical = 1,
	polar = 2
}

CameraMovementTypes =
{
	linear = 0,
	harmonic = 1,
	accelerated = 2,
	decelerated = 3,
}

DefineClass.SA_Camera =
{
	__parents = { "SA_Actor" },

	properties = 
	{
		{ id = "duration",       name = "Duration",      editor = "number", default = 1000},
		{ id = "interpolation",  name = "Interpolation", editor = "combo", items = function() return table.keys2(CameraInterpolationTypes) end, },
		{ id = "movement",       name = "Movement",	     editor = "combo", items = function() return table.keys2(CameraMovementTypes) end, },
		{ id = "lightmodel",     name = "Light Model",   editor = "combo", items = function() return PresetsCombo("LightmodelPreset") end },
		{ id = "relative",       name = "Relative To",   editor = "combo", items = SceneActorsCombo() },
		{ id = "pos1",           name = "Pos",           editor = "point", category = "Camera Start", buttons = { { "View", "View1" }, { "Set", "Set1" } } , scale = 1},
		{ id = "lookat1",        name = "Look at",       editor = "point", category = "Camera Start", buttons = { { "View", "View1" }, { "Set", "Set1" } } , scale = 1},
		{ id = "pos2",           name = "Pos",           editor = "point", category = "Camera End", buttons = { { "View", "View2" }, { "Set", "Set2" } } , scale = 1},
		{ id = "lookat2",        name = "Look at",       editor = "point", category = "Camera End", buttons = { { "View", "View2" }, { "Set", "Set2" } } , scale = 1},
		{ id = "DOF_interpolate",name = "DOF Interpolation", editor = "bool",category = "Camera Start",},		
		{ id = "DOF_range1",     name = "DOF range",     editor = "range", min = 0, max = 5000,category = "Camera Start",},--in cm
		{ id = "DOF_strength1",  name = "DOF strength",  editor = "number",min = 0, max = 300, slider = true,category = "Camera Start",},
		{ id = "DOF_range2",     name = "DOF range",     editor = "range", min = 0, max = 5000,category = "Camera End", },--in cm
		{ id = "DOF_strength2",  name = "DOF strength",  editor = "number",min = 0, max = 300, slider = true,category = "Camera End", },
		{ id = "FOV_interpolate",name = "FOV Interpolation", editor = "bool",category = "Camera Start"},
		{ id = "FOV1",           name = "Field of view", editor = "number",min = 10,max = 120, slider=true, category = "Camera Start", },
		{ id = "FOV2",           name = "Field of view", editor = "number",min = 10,max = 120, slider=true, category = "Camera End", },
		{ id = "ShadowRange",    name = "Shadow range",  editor = "number", min = 0, max = 15000, slider = true, help = "When zero - don't override current shadow range" },

		{ id = "shake_check",   editor = "bool",   name = "Shake camera",category = "Camera Shake"},
		{ id = "shake_delay",   editor = "number", name = "Delay",     category = "Camera Shake"},
		{ id = "shake_duration",editor = "number", name = "Duration",  category = "Camera Shake"},
		{ id = "shake_fade",    editor = "number", name = "Fade time", category = "Camera Shake"},
		{ id = "shake_offset",  editor = "number", name = "Max offset",category = "Camera Shake"},
		{ id = "shake_roll",    editor = "number", name = "Max roll",  category = "Camera Shake"},
		
		{ id = "name",          name = "Name", editor = "text", category = "Misc", default = "" },
		{ id = "camera_view",   name = "Camera View", default = 1, editor = "number", category = "Misc" },

		{ id = "event",	name = "Event", editor = "text", category = "Misc", default = "", help = "Optional event to fire at the start of the shot" },
		{ id = "actor", editor = false },
	},

	lightmodel = "",
	relative = "",
	pos1 = InvalidPos(),
	lookat1 = InvalidPos(),
	pos2 = InvalidPos(),
	lookat2 = InvalidPos(),
	interpolation = "linear",
	movement = "linear",
	DOF_interpolate = false,
	DOF_range1 = range( 0, 3000 ),
	DOF_strength1 = 0,
	DOF_range2 = range( 0, 3000 ),
	DOF_strength2 = 0,
	FOV_interpolate = false,
	FOV1 = 90,
	FOV2 = 90,
	ShadowRange = 25,
	
	shake_thread = false,
	shake_check = false,
	shake_delay = 0,
	shake_duration = 0,
	shake_fade = false,
	shake_offset = 500,
	shake_roll = 120,
	
	Menu = "Scene",
	MenuName = "Camera",

	mutable = true,
}

function SA_Camera:EstimateDuration()
	return self.duration
end

function SA_Camera:DefaultView()
	if self.name ~= "" then
		return self.name
	else
		return self.class .. " (" .. self.duration .. " ms)"
	end
end

function SA_Camera:PreviewAt(t)
	local pos = self.pos1 + (self.pos2 - self.pos1) * t / self.duration
	local lookat = self.lookat1 + (self.lookat2 - self.lookat1) * t / self.duration
	local fov = self.FOV1 + (self.FOV2 - self.FOV1) * t / self.duration
	
	if pos and lookat then
		EditorActivate()
		cameraMax.Activate(self.camera_view)
		camera.SetFovX(fov)
		hr.ShadowRangeOverride = self.ShadowRange
		cameraMax.SetCameraEx(self.camera_view,pos, lookat)
	end
end

function SA_Camera:View1(obj, prop, identifier)
	obj:PreviewAt(0)
end

function SA_Camera:Set1(obj, prop, identifier)
	obj:SetCamera(1)
end

function SA_Camera:View2(obj, prop, identifier)
	obj:PreviewAt(obj.duration)
end

function SA_Camera:Set2(obj, prop, identifier)
	obj:SetCamera(2)
end

function SA_Camera:SetCamera(id)
	local pos, lookat
	if cameraMax.IsActive() then
		pos, lookat = cameraMax.GetPosLookAt()
	elseif cameraRTS.IsActive() then
		pos, lookat = cameraRTS.GetPosLookAt()
	elseif camera3p.IsActive() then
		pos, lookat = camera3p.GetEye(), camera3p.GetLookAt()
	else
		pos, lookat = camera.GetEye(), camera.GetLookAt()
	end
	local fov = camera.GetFovX()
	local old_pos, old_lookat, old_fov = self["pos" .. id], self["lookat" .. id], self["FOV" .. id]
	
	self:SetProperty("pos" .. id, pos)
	self:SetProperty("lookat" .. id, lookat)
	self:SetProperty("FOV" .. id, fov)
	
	PropEditorObjChanged(self)
	
	return function()
		self:SetProperty("pos" .. id, old_pos)
		self:SetProperty("lookat" .. id, old_lookat)
		self:SetProperty("FOV" .. id, old_fov)
		PropEditorObjChanged(self)
	end
end

function SA_Camera:SetCameraPosLookAt(pos, lookat, base_offset, base_angle)
	cameraMax.SetPositionLookatAndRoll(
		base_offset + Rotate(pos, base_angle) + SceneLookAtOffset(GameTime(), self.camera_view), 
		base_offset + Rotate(lookat, base_angle) + SceneEyeOffset(GameTime(), self.camera_view), 
		SceneRollOffset(GameTime(), self.camera_view))
end

function SA_Camera:InterpolateCameraWakeup(camera1, camera2, duration, relative_to)
	local base_offset = IsValid(relative_to) and relative_to:GetVisualPosPrecise(1000) or point30
	local base_angle = IsValid(relative_to) and relative_to:GetVisualAngle() or 0

	local camera2_pos = Rotate(camera2.pos * 1000 - base_offset, 360*60 - base_angle)
	local camera2_lookat = Rotate(camera2.lookat * 1000 - base_offset, 360*60 - base_angle)
	if duration > 1 then
		local camera1_pos = Rotate(camera1.pos * 1000 - base_offset, 360*60 - base_angle)
		local camera1_lookat = Rotate(camera1.lookat * 1000 - base_offset, 360*60 - base_angle)
		self:SetCameraPosLookAt(camera1_pos, camera1_lookat, base_offset, base_angle)
		for t = 1, duration do
			if WaitWakeup(1) then
				break
			end
			base_offset = IsValid(relative_to) and relative_to:GetVisualPosPrecise(1000) or point30
			base_angle = IsValid(relative_to) and relative_to:GetVisualAngle() or 0
			local p, l = CameraLerp(camera1_pos, camera1_lookat, camera2_pos, camera2_lookat, t, duration, CameraInterpolationTypes[self.interpolation] or 0, CameraMovementTypes[self.movement] or 0)
			self:SetCameraPosLookAt(p, l, base_offset, base_angle)
		end
	end
	self:SetCameraPosLookAt(camera2_pos, camera2_lookat, base_offset, base_angle)
end

function SA_Camera:SetDOF_range1(val)
	self.DOF_range1 = val
	if not self.DOF_interpolate then
		self.DOF_range2 = self.DOF_range1
		self.DOF_strength2 = self.DOF_strength1
	end
	PropEditorObjChanged(self)
end

function SA_Camera:SetDOF_strength1(val)
	self.DOF_strength1 = val
	if not self.DOF_interpolate then
		self.DOF_range2 = self.DOF_range1
		self.DOF_strength2 = self.DOF_strength1
	end
	PropEditorObjChanged(self)
end

function SA_Camera:ApplyShadowRange(range)
		hr.ShadowRangeOverride = range
end

function SA_Camera:SetFOV1(v)
	self.FOV1 = v
	if not self.FOV_interpolate then	
		self.FOV2 = v
	end
	PropEditorObjChanged(self)
end

function SA_Camera:SetFOV2(v)
	self.FOV2 = v
	if not self.FOV_interpolate then	
		self.FOV1 = v
	end
	PropEditorObjChanged(self)
end

function SA_Camera:Getshake_fade()
	return self.shake_fade or self.shake_duration/3
end

function SA_Camera:Exec(player, ip, sequence, registers, speed)
	speed = speed or 100
	SA_Actor.Exec(self, player, ip, sequence)
	local scene = player.seq_list
	if self.event ~= "" then
		Msg(self.event)
	end
	
	ActivateCameraMaxForScene(player)

	local bCamera = self.pos1 ~= InvalidPos()
	
	local pos1 = self.pos1 == point30 and camera3p.GetEye() or self.pos1
	local pos2 = self.pos2 == point30 and camera3p.GetEye() or self.pos2
	local lookat1 = self.lookat1 == point30 and camera3p.GetLookAt() or self.lookat1
	local lookat2 = self.lookat2 == point30 and camera3p.GetLookAt() or self.lookat2
	
	if self.lightmodel ~= "" and LightmodelPresets[self.lightmodel] then 
		SetLightmodelOverride(self.camera_view, self.lightmodel )
	end
	-- set beg DOF
	if bCamera then
		SetDOFParams(self.DOF_range1.from,self.DOF_range1.to, self.DOF_strength1, 0)
		camera.SetFovX(self.FOV1)
		if self.ShadowRange > 0 then
			hr.ShadowRangeOverride = self.ShadowRange
		end
		Sleep(0) -- give a chance for events to take place
	end
	
	-- interpolate to end DOF
	local duration = self.duration * 100 / speed
	if self.DOF_interpolate and bCamera then
		SetDOFParams(self.DOF_range2.from,self.DOF_range2.to, self.DOF_strength2, duration)
	end
	
	if self.FOV_interpolate and bCamera then
		camera.SetFovX(self.FOV2, duration, self.camera_view)
	end
	
	if self.shake_check then
		self.shake_thread = CreateGameTimeThread(function()
			Sleep(self.shake_delay * 100 / speed)
			cameraMax.Shake(self.shake_duration * 100 / speed, const.ShakeFrequency, self.shake_offset, self.shake_roll, self:Getshake_fade())
		end)
	end
	if bCamera then
		local actors = self.relative ~= "" and scene:ResolveActorObjects(self.relative, self)
		local camera1 = { pos = pos1, lookat = lookat1 }
		local camera2 = { pos = pos2, lookat = lookat2 }
		self:InterpolateCameraWakeup(camera1, camera2, duration, actors and actors[1])
	else
		Sleep(duration)
	end
end

function SA_Camera:OnSceneStop()
	DeleteThread(self.shake_thread)
	if not bOk then
		SceneStopFading()
	end
	SetLightmodelOverride(self.camera_view,false)
end

DefineClass.SA_CameraShake =
{
	__parents = { "SequenceAction" },
	properties =
	{
		{ id = "Preset", category = "Camera Shake", default = "Custom", editor = "dropdownlist", items = function(self) return table.keys2(self.presets) end, buttons = { {"Test", "TestActionFXCameraShake"} } },
		{ id = "Duration", category = "Camera Shake", default = 700, editor = "number" },
		{ id = "Frequency", category = "Camera Shake", default = 25, editor = "number" },
		{ id = "ShakeOffset", category = "Camera Shake", default = 30*guic, editor = "number" },
		{ id = "RollAngle", category = "Camera Shake", default = 15, editor = "number" },
		{ id = "Position", category = "Camera Shake", editor = "combo", default = "Hero", items = function() return GetGroupNames() end, buttons = { {"Select", "SelectGroup" } }, },
	},
	presets =
	{
		Custom = {},
		Light =  { Duration = 380, Frequency = 25, ShakeOffset =  6*guic, RollAngle = 3 },
		Medium = { Duration = 460, Frequency = 25, ShakeOffset = 12*guic, RollAngle = 6 },
	},

	Menu = "Scene",
	MenuName = "Shake Camera",
}

function SA_CameraShake:Exec(player, ip, sequence, registers)
	local power
	if self.Position == "Hero" then
		power = 100
	else
		local obj = groups[self.Position]
		if not obj then
			printf("Camera Shake has invalid source/group: %s", self.Position)
			return
		end
		local pos = obj[1]:GetVisualPos()
		power = CameraShake_GetEffectPower(pos)
	end
	self:Shake(power)
end

function SA_CameraShake:Shake(power)
	local preset = self.presets[self.Preset]
	local duration = self.Duration >= 0 and (preset and preset.Duration or self.Duration) * power / 100 or -1
	local frequency = preset and preset.Frequency or self.Frequency
	if frequency <= 0 then
		return
	end
	local shake_offset = (preset and preset.ShakeOffset or self.ShakeOffset) * power / 100
	local shake_roll = (preset and preset.RollAngle or self.RollAngle) * power / 100
	camera3p.Shake(duration, frequency, shake_offset, shake_roll)
end

SA_CameraShake.SetPreset = ActionFXCameraShake.SetPreset
SA_CameraShake.SetShakeParam = ActionFXCameraShake.SetShakeParam
SA_CameraShake.OnObjectModified = ActionFXCameraShake.OnObjectModified

DefineClass.SA_ExportedCamera =
{
	__parents = { "SA_Animation" },
	properties = {
		{ id = "camera_view",   name = "Camera View", default = 1, editor = "number", category = "Misc" },
		{ id = "wait_anim_end", name = "Wait animation end", editor = "bool", no_edit = true, default = true},
		{ id = "crossfade", name = "Crossfade", editor = "bool", default = false},
	},
	Menu = "Scene",
	MenuName = "Exported Camera",
}

function SA_ExportedCamera:Exec(sequence_player, ip)
	local actors = sequence_player.seq_list:ResolveActorObjects(self.actor, self)
	if not actors or not actors[1] then
		sequence_player:Error(self, "Invalid actor '%s' in Exported Camera action", self.actor)
		Sleep(1000)
		return
	end
	ActivateCameraMaxForScene(sequence_player)
	cameraMax.SetAnimObj(actors[1])
	return SA_Animation.Exec(self, sequence_player, ip)
end

function SA_ExportedCamera:Cleanup()
	cameraMax.SetAnimObj(false, self.camera_view)
	SA_Animation.Cleanup(self)
end

function SA_ExportedCamera:ShortDescription()
	return "Exported Camera: " .. SA_Animation.ShortDescription(self)
end