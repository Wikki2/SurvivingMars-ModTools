DefineClass.SceneActor =
{
	__parents = config.Lipsync and { "LipSyncObject", "Movable" } or { "InitDone", "Movable" },

	gamescene = false,
	spawned_for_scene = false,
}

function SceneActor:OnSceneStart(scene_player, scene, action)
	self.gamescene = scene
	return true
end

function SceneActor:OnSceneStop(scene_player, scene)
	if self.gamescene == scene then
		self.gamescene = nil
	end
end

function SceneActor:Done()
	self.gamescene = nil
end

function SceneActor:LookAt()
end

DefineClass.ActorTemplate = {
	__parents = { "Object", "Shapeshifter", "SceneActor" },
	entity = "PointLight",
	properties = {
		{ id = "Entity", editor = "dropdownlist", default = "PointLight", items = GetAllEntitiesCombo },
	},
	-- !!! flags = {efProcessBySlidePassabilityChecks = true},
	collision_radius = 50*guic,
	org_pos = false,
	org_axis = false,
	org_angle = false,
	org_scale = false,
	org_opacity = false,
	org_state = false,
}

function ActorTemplate:Init()
	NetTempObject(self)
end

function ActorTemplate:SetEntity(entity)
	self.Entity = IsValidEntity(entity) and entity or ActorTemplate.Entity
	self:ChangeEntity(self.Entity)
end

function ActorTemplate:OnSceneStart(scene_player, scene, action)
	SceneActor.OnSceneStart(self, scene_player, scene, action)
	self.org_pos = self:GetPos()
	self.org_axis = self:GetAxis()
	self.org_angle = self:GetAngle()
	self.org_scale = self:GetScale()
	self.org_opacity = self:GetOpacity()
	self.org_state = self:GetState()
end

function ActorTemplate:OnSceneStop(scene_player, scene)
	self:Detach()
	self:SetAcceleration(0)
	self:SetAnimSpeed(1000)
	self:SetPos(self.org_pos)
	self:SetAxis(self.org_axis)
	self:SetAngle(self.org_angle)
	self:SetScale(self.org_scale)
	self:SetOpacity(self.org_opacity)
	self:SetState(self.org_state)
	SceneActor.OnSceneStop(self, scene_player, scene)
end

DefineClass.ActorParticle =
{
	__parents = { "Object", "SceneActor", "ComponentAttach", "EditorEntityObject" },
	entity = "",
	editor_entity = "PointLight",
	
	properties =
	{
		{ id = "Particles", category = "Particles", default = "", editor = "combo", items = ParticlesComboItems},
	},
	
	part = false,
}

function ActorParticle:OnSceneStart(scene_player, scene, action)
	if not self.part then
		self.part = PlaceParticles(self:GetMap(), self.Particles)
		self:Attach(self.part, self:GetSpotBeginIndex("Origin"))
	end
	self.part:DestroyRenderObj()
	SceneActor.OnSceneStart(self, scene_player, scene, action)
end
