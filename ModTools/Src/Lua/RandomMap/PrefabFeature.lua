DefineClass.PrefabFeatureMarker = {
	__parents = { "PrefabObj", "EditorTextObject" },
	entity = "Hex1_Placeholder",
	properties = {
		{ category = "Feature", id = "FeatureType",   name = "Type",      editor = "dropdownlist", default = "", items = PresetsCombo("PrefabFeaturePreset"), buttons = {{"Editor", "OpenFeatureEditor"}} },
		{ category = "Feature", id = "FeatureRadius", name = "Radius",    editor = "number",       default = 64*guim, min = 0, max = 2048*guim, slider = true, scale = guim, helper = "sradius" },
		
		{ category = "Debug",   id = "dbg_objs",      name = "Objects",   editor = "number",       default = 0, developer = true },
	},
	Scale = 100,
	editor_text_offset = point(0,0,20*guim),
	leave_on_map = true,
	defClrMod = RGB(255, 64, 0),
}

function PrefabFeatureMarker:Init()
	self:SetColorModifier(self.defClrMod)
end

function PrefabFeatureMarker:GameInit()
	if not HasGameLogic(ResolveMap(self)) then return end
	for _, char_name in ipairs(PrefabFeaturePresets[self.FeatureType].chars) do
		local char = PrefabFeatureCharPresets[char_name]
		char:GameLogic(self)
	end
end

function PrefabFeatureMarker:SetFeatureType(ftype)
	self.FeatureType = ftype
	local feature = PrefabFeaturePresets[ftype]
	assert(feature, "No such feature class!")
	local color = feature and feature.color ~= RGB(0,0,0) and feature.color or self.defClrMod
	self:SetColorModifier(color)
end

function PrefabFeatureMarker:EditorEnter()
	EditorTextObject.EditorEnter(self)
	PrefabObj.EditorEnter(self)
end

function PrefabFeatureMarker:EditorExit()
	EditorTextObject.EditorExit(self)
	PrefabObj.EditorExit(self)
end

function PrefabFeatureMarker:EditorGetText()
	return self.FeatureType
end

function PrefabFeatureMarker:EditorGetTextColor()
	return SetA(self:GetColorModifier(), 255)
end

function PrefabFeatureMarker:GetCharCount(char)
	if not char.CanBePlaced then
		return
	end
	local radius = self.FeatureRadius
	local densities = const.PrefabFeatureDensity
	local count = 0
	for i=1,#densities do
		local density = densities[i]
		if density.radius <= radius and density.count > count then
			count = density.count
		end
	end
	return count
end

local function DepositLayersCombo()
	local items = {}
	for i=1,#DepositLayers do
		local info = DepositLayers[i]
		items[#items + 1] = {value = info.id, text = info.name}
	end
	table.sortby_field(items, "text")
	table.insert(items, 1, {value = "", text = ""})
	return items
end

local function DepositResourceCombo(self)
	local info = DepositLayers[self.DepositLayer]
	local items = table.icopy(info and info.filter or {})
	table.insert(items, 1, "")
	return items
end

DefineClass.PrefabFeatureCharPreset_Deposit = {
	__parents = { "PrefabFeatureCharPreset" },

	properties = {
		{ category = "Deposit", id = "DepositLayer",    name = "Deposit Layer",     editor = "dropdownlist", default = "subs",  items = DepositLayersCombo, editor_update = true },
		{ category = "Deposit", id = "DepositResource", name = "Deposit Resource",  editor = "dropdownlist", default = "",      items = DepositResourceCombo, editor_update = true },
	},
}

function PrefabFeatureCharPreset_Deposit:GetEditorView()
	if self.DepositResource == "" then
		return "Deposit"
	end

	local info = DepositLayers[self.DepositLayer]
	if info then
		return info.name .. " " .. self.DepositResource
	end

	return self.DepositResource
end

DefineClass.PrefabFeatureCharPreset_RepulseDeposits = {
	__parents = { "PrefabFeatureCharPreset" },

	properties = 
	{
		{ category = "Repulse Deposits", name = "Deposit Layer",    id = "DepositLayer",    editor = "combo",  default = "", items = DepositLayersCombo, editor_update = true, },
		{ category = "Repulse Deposits", name = "Deposit Type",     id = "DepositResource", editor = "combo",  default = "", items = DepositResourceCombo, editor_update = true },
		{ category = "Repulse Deposits", name = "Repulse Dist (m)", id = "RepulseDist",     editor = "number", default = 0, min = 0, max = 256*guim, slider = true, scale = guim, help = "Defines the distance between the deposits and the current feature border" }
	},

	CanBePlaced = false,
}

function PrefabFeatureCharPreset_RepulseDeposits:GetEditorView()
	local layer = self.DepositLayer or ""
	local linfo = DepositLayers[layer]
	if not linfo then
		return "Repulse all deposits"
	end
	local res = self.DepositResource or ""
	if res == "" then
		return string.format("Repulse all %s deposits", linfo.name)
	end
	return string.format("Repulse %s %s deposits", linfo.name, self.DepositResource or "")
end

local function AnomalyTypesCombo()
	return ListToCombo({"Event", "Breakthrough", "TechUnlock", "FreeTech"}, "", "Any")
end

local function AnomalyScenariosCombo()
	local names = table.iappend(table.imap(Scenarios.GenericAnomalies, "name"), table.imap(Scenarios.MarsAnomalies, "name"))
	return ListToCombo(names, "", "Any")
end

DefineClass.PrefabFeatureCharPreset_Anomaly = {
	__parents = { "PrefabFeatureCharPreset" },

	properties = {
		{ category = "Anomaly", id = "AnomalyType",     name = "Anomaly Type",      editor = "dropdownlist", default = "",      items = AnomalyTypesCombo, editor_update = true },
		{ category = "Anomaly", id = "AnomalyScenario", name = "Anomaly Scenario",  editor = "dropdownlist", default = "",      items = AnomalyScenariosCombo, no_edit = function(self) return self.AnomalyType ~= "Event" end, editor_update = true },
	},
}

function PrefabFeatureCharPreset_Anomaly:GetEditorView()
	local description = "Anomaly " .. self.AnomalyType
	if self.AnomalyType == "Event" and self.AnomalyScenario ~= "" then
		description = description .. " " .. self.AnomalyScenario
	end
	
	return description
end

DefineClass.PrefabFeatureCharPreset_SafariSight = {
	__parents = { "PrefabFeatureCharPreset" },

	properties = {
		{ category = "Safari", id = "sight_name",         editor = "text",   default = "", template = true, translate = true },
		{ category = "Safari", id = "sight_category",     editor = "text",   default = "", template = true },
		{ category = "Safari", id = "sight_satisfaction", editor = "number", default = 0,  template = true },
		{ category = "Safari", id = "sight_visible_size", editor = "number", default = 0,  template = true },	},
}

function PrefabFeatureCharPreset_SafariSight:GetEditorView()
	return "Add safari sight"
end

local function AddSafariSightToMarker(marker, context)
	local x, y, z = marker:GetVisualPosXYZ()
	local sight = SafariSight:new({
		sight_name = context.sight_name,
		sight_category = context.sight_category,
		sight_satisfaction = context.sight_satisfaction,
		sight_visible_size = context.sight_visible_size,
	}, marker)
	sight:SetPos(x, y, z)
end

function PrefabFeatureCharPreset_SafariSight:GameLogic(marker)
	AddSafariSightToMarker(marker, self)
end