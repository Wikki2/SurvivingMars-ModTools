DefineClass.ThreePointLighting = {
	__parents = {"PersistedRenderVars"},
	group = "ThreePointLightingRenderVars",
	StoreAsTable = false,
	RetrieveDefaults = true,
	PresetClass = "ThreePointLighting",
	EditorMenubarName = "ThreePointLighting",

	properties = {
		{ hr = true, name = "Angle",			id = "KeyLightAngle",		category = "Key Light",		editor = "number",	read_only = true },
		{ hr = true, name = "Direction",		id = "KeyLightDir", 		category = "Key Light", 	editor = "point", 	read_only = true },
	{ hr = true, name = "Color", 			id = "KeyLightColor",		category = "Key Light",			editor = "color",	alpha = false },	
		{ hr = true, name = "Intensity",		id = "KeyLightIntensity",	category = "Key Light", 	editor = "number", 	slider = true, min = 0, max = 255, scale = 255 },

		{ hr = true, name = "Angle",			id = "FillLightAngle",		category = "Fill Light",	editor = "number",	read_only = true },
		{ hr = true, name = "Direction",		id = "FillLightDir", 		category = "Fill Light", 	editor = "point", 	read_only = true },
		{ hr = true, name = "Color", 			id = "FillLightColor",		category = "Fill Light",	editor = "color",	alpha = false },	
		{ hr = true, name = "Intensity",		id = "FillLightIntensity",	category = "Fill Light",	editor = "number", 	slider = true, min = 0, max = 255, scale = 255 },
		
		{ hr = true, name = "Angle",			id = "BackLightAngle",		category = "Back Light",	editor = "number",	read_only = true },
		{ hr = true, name = "Direction",		id = "BackLightDir", 		category = "Back Light", 	editor = "point", 	read_only = true },
		{ hr = true, name = "Color", 			id = "BackLightColor",		category = "Back Light",	editor = "color",	alpha = false },	
		{ hr = true, name = "Intensity",		id = "BackLightIntensity",	category = "Back Light",	editor = "number", 	slider = true, min = 0, max = 255, scale = 255 },
	
		{				name = "View Type", 	id = "ViewType", 			category = "Camera", 		editor = "choice",	default = 2, items = { { text = "Disable", value = 0 }	, { text = "Camera", value = 1 }, { text = "Reference", value = 2 } }, dont_save = true },
		{ hr = true, name = "Angle",			id = "TPLCameraAngle",		category = "Camera",		editor = "number",	read_only = true },
		{ hr = true, name = "Direction",		id = "TPLCameraDir",		category = "Camera",		editor = "point",	read_only = true },
	},
	
	KeyLight = false,
	FillLight = false,
	BackLight = false,
	Camera = false,
	Model1 = false,
	Model2 = false,
}

DefineClass.TPLControlObj = {
	__parents = { "EditorVisibleObject", "EditorCallbackObject", "Object" },
	entity = "PointLight",
	Name = ""
}

if FirstLoad then
	g_TPLEditor = false
	g_LastViewType = 2
end

function TPLControlObj:Init()
	if IsEditorActive() then
		self:EditorEnter()
	else
		self:EditorExit()
	end
	self:SetScale(40)
	self:SetAxis(
		g_TPLEditor:GetProperty(self.Name .. "Dir")
	)
	self:SetAngle(
		g_TPLEditor:GetProperty(self.Name .. "Angle")
	)
end

function TPLControlObj:EditorCallbackRotate()
	g_TPLEditor:SetProperty(self.Name .. "Dir", self:GetAxis())
	g_TPLEditor:SetProperty(self.Name .. "Angle", self:GetAngle())
	g_TPLEditor:Apply()
	ObjModified(g_TPLEditor)
end

function OnMsg.AfterLightmodelChange(map, view, lightmodel, time, prev_lightmodel, from_override)
	if g_TPLEditor then
		g_TPLEditor:Apply()
	end
end

function ThreePointLighting:OnEditorSelect(selected)
	if selected then
		g_TPLEditor = self
		self:Apply()
		
		self.ViewType = g_LastViewType
		table.change(hr, "ThreePointLighting", {
			EnableThreePointLighting = self.ViewType
		})
		
		local central_pos = GetTerrainCursorXY(UIL.GetScreenSize()/2)
		self.KeyLight = PlaceObject("TPLControlObj", { Name = "KeyLight" }, CurrentMap)
		self.KeyLight:SetPos(central_pos + point(-2, -2, 1) * guim)
		local key_light_text = ProcText:new({ editor_ignore = true, Text = "Key Light" }, CurrentMap)
		self.KeyLight:Attach(key_light_text)
		
		self.FillLight = PlaceObject("TPLControlObj", { Name = "FillLight" }, CurrentMap)
		self.FillLight:SetPos(central_pos + point(2, -2, 1) * guim)
		local fill_light_text = ProcText:new({ editor_ignore = true, Text = "Fill Light" }, CurrentMap)
		self.FillLight:Attach(fill_light_text)
		
		self.BackLight = PlaceObject("TPLControlObj", { Name = "BackLight" }, CurrentMap)
		self.BackLight:SetPos(central_pos + point(0, 8, 1) * guim)
		local back_light_text = ProcText:new({ editor_ignore = true, Text = "Back Light" }, CurrentMap)
		self.BackLight:Attach(back_light_text)
		
		self.Camera = PlaceObject("TPLControlObj", { Name = "TPLCamera" }, CurrentMap)
		self.Camera:ChangeEntity("Camera")
		self.Camera:SetPos(central_pos + point(0, -2, 1) * guim)
		local camera_text = ProcText:new({ editor_ignore = true, Text = "Camera" }, CurrentMap)
		self.Camera:Attach(camera_text)
		
		local setup_model = function(model)
			model:SetAngle(-90 * 60)
			model:SetHierarchyGameFlags(const.gofThreePointLighting)
		end
		
		self.Model1 = PlaceObject("AppearanceObject", nil, CurrentMap)
		self.Model1:ApplyAppearance("Barry")
		self.Model1:SetPos(central_pos + point(1, 0) * guim)
		self.Model1:SetAngle(-90 * 60)
		setup_model(self.Model1)
		self.Model2 = PlaceObject("AppearanceObject", nil, CurrentMap)
		self.Model2:ApplyAppearance("Buns")
		self.Model2:SetPos(central_pos + point(-1, 0) * guim)
		setup_model(self.Model2)
	else
		g_TPLEditor = false
		g_LastViewType = self.ViewType
		table.restore(hr, "ThreePointLighting")
		DoneObject(self.Camera)
		DoneObject(self.KeyLight)
		DoneObject(self.FillLight)
		DoneObject(self.BackLight)
		DoneObject(self.Model1)
		DoneObject(self.Model2)
		if CurrentMap.LastSetLightmodel then
			SetLightmodel(CurrentMap, 1, CurrentMap.LastSetLightmodel[1], 0)
		end
	end
end

function ThreePointLighting:SetViewType(value)
	self.ViewType = value	
	table.restore(hr, "ThreePointLighting")
	table.change(hr, "ThreePointLighting", {
		EnableThreePointLighting = value
	})
end