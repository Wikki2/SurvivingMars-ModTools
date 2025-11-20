DefineClass.SpireFrame = {
	__parents = { "Shapeshifter", "NightLightObject" },
}

DefineClass.SpireBase = {
	__parents = { "Building" },
	
	properties = {
		{template = true, name = T(764, "Spire Frame Entity"), id = "spire_frame_entity", editor = "text", category = "Misc", default = "none"},
		{template = true, name = T(12425, "Spire Frame Hide Open"), id = "spire_frame_hide_open", editor = "bool", category = "Misc", default = false},
	},
}

for i=2,MaxAltEntityIdx do
	table.iappend(SpireBase.properties, {
		{template = true, name = T{11069, "Alternative Spire Frame Entity <number>", number = i}, id = "spire_frame_entity" .. i, editor = "text", category = "Misc", default = "none"},
		{template = true, name = T{12426, "Alternative Spire Frame Hide Open <number>", number = i}, id = "spire_frame_hide_open" .. i, editor = "bool", category = "Misc", default = false},
	})
end

function SpireBase:GameInit()
	self:UpdateFrame()
end

function SpireBase:GetFrameEntity(in_template)
	local template = in_template or BuildingTemplates[self.class]
	if self:GetEntity() == template:GetEntity() then return template.spire_frame_entity end
	for i = 2, MaxAltEntityIdx do
		local entity = template["entity" .. i]
		if entity ~= "" and self:GetEntity() == entity then
			return template["spire_frame_entity" .. i], template["spire_frame_hide_open" .. i]
		end
	end
	
	return template.spire_frame_entity, template.spire_frame_hide_open
end

function SpireBase:OnSkinChanged(skin, palette)
	Building.OnSkinChanged(self, skin, palette)
	self:UpdateFrame()
end

function SpireBase:UpdateFrame()
	if self.destroyed then
		return
	end
	
	local frame
	local attaches = self:GetAttaches("SpireFrame") or empty_table
	frame = attaches[1]
	local frame_entity, hide_open = self:GetFrameEntity()
	
	if frame_entity == "none" then
		if IsValid(frame) then
			DoneObject(frame)
		end
		return
	end
	if not IsValidEntity(frame_entity) then
		if IsValid(frame) then
			DoneObject(frame)
		end
		assert(false, "Specified Spire Frame Entity does not exist!")
		return
	end
	local dome = IsObjInDome(self)
	assert(dome)
	if not dome then
		if IsValid(frame) then
			DoneObject(frame)
		end
		return
	end	
	if not IsValid(frame) then
		frame = PlaceObjectIn("SpireFrame", self)
		self:Attach(frame, self:GetSpotBeginIndex("Origin"))
		if not self:IsNightLightPossible() then
			frame:SetSIModulation(0)
		end
	end
	
	local hide = GetOpenAirBuildings(self:GetMap()) and hide_open
	frame:SetVisible(not hide)
	frame:ChangeEntity(frame_entity)
	CopyColorizationMaterial(self, frame)
	local spot = dome:GetNearestSpot("idle", "Spireframe", self)
	local pos = dome:GetSpotPos(spot)
	frame:SetAttachOffset( point(0, 0, pos:z() - self:GetPos():z()) )
end