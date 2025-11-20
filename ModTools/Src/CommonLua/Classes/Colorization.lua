local DefaultColorsPalette = const.DefaultColorsPalette
local prop_cat = "Colorization Palette"

DefineClass.ColorizableObject = {
	__parents = { "PropertyObject" },
	flags = { cofComponentColorizationMaterial = true },
	properties = {
		{ category = "Colorization Palette", id = "ColorizationPalette", name = "Colorization Palette",
			editor = "choice",
			preset_class = "ColorizationPalettePreset", -- For GedOpEditPreset
			items = function(self)
				local palettes = {}
				local entity = ResolveObjEntity(self)
				if entity then
					for name in pairs(table.get(EntityData, entity, "color_palettes")) do
						palettes[name] = true
					end
					palettes = table.keys(palettes, true)
				end
				table.insert(palettes, 1, "")
				table.insert(palettes, 1, DefaultColorsPalette)
				return palettes
			end,
			no_edit = function(self)
				return self:ColorizationPropsNoEdit("palette") and true
			end,
			dont_save = function(self)
				return self:ColorizationPropsDontSave("palette") and true
			end,
			read_only = function(self)
				return self:ColorizationReadOnlyReason("palette") and true
			end,
			buttons = {{
				name = "Edit",
				is_hidden = function(self)
					return not IsValid(self) or self:GetColorizationPalette() == ""
				end,
				-- Open the editor which can edit the colors currently used on the object
				func = function(self, root, prop_id, socket)
					local palette_value = self:GetColorizationPalette()
					local preset_obj
					
					if palette_value == "" then return end
					
					-- If palette is "Default colors" => open Art Spec editor
					if palette_value == DefaultColorsPalette then
						local entity = self:GetEntity() ~= "" and self:GetEntity() or self.class
						
						ForEachPreset("EntitySpec", function(preset)
							if preset.id == entity then
								preset_obj = preset
								return "break"
							end
						end)
						
						local ged = OpenPresetEditor("EntitySpec")
						if ged then
							ged:SetSelection("root", PresetGetPath(preset_obj))
						end
						
						return
					end
					
					-- If palette is something else => open Colorization Palette editor
					local select_idx
					ForEachPreset("ColorizationPalettePreset", function(preset)
						for idx, entry in ipairs(preset) do
							if entry.class == "CPPaletteEntry" and entry.PaletteName == palette_value then
								preset_obj = preset
								select_idx = idx
								return "break"
							end
						end
					end)
					
					if not preset_obj then
						return
					end
					
					GedOpEditPreset(socket, self, prop_id, preset_obj.id)
					
					local ged = FindPresetEditor("ColorizationPalettePreset")
					if ged then
						ged:SetSelection("SelectedPreset", { select_idx })
					end
				end
			}}
		},
	},
	ColorizationPalette = DefaultColorsPalette,
}

-- Returns if a given entity (by name) can be colorized through the Object editor
local function CanEntityBeColorized(entity)
	return ColorizationMaterialsCount(entity) > 0
end

function ColorizableObject:OnAfterEditorNew()
	if IsValid(self) then return end
	local palette_name = self:GetColorizationPalette() or ""
	local entity = palette_name ~= "" and ResolveObjEntity(self)
	if entity then
		local c1, c2, c3 = GetColorsByColorizationPaletteName(entity, palette_name, 0, self)
		if c1 then
			self:SetEditableColorizationMaterial1(c1)
			self:SetEditableColorizationMaterial2(c2)
			self:SetEditableColorizationMaterial3(c3)
		end
	end
end

function ColorizableObject:CanBeColorized()
	local entity = self:GetEntity()
	if entity == "" then
		entity = self.class
	end
	return CanEntityBeColorized(entity)
end

function ColorizableObject:GetColorizationPalette()
	
	if not IsValid(self) then
		return self.ColorizationPalette
	end

	-- Get the value from C++
	return self:GetColorizationPaletteName()
end

function ColorizableObject:SetColorsFromTable(colors)
	if colors.EditableColor1 then
		self:SetEditableColor1(colors.EditableColor1)
	end
	if colors.EditableColor2 then
		self:SetEditableColor2(colors.EditableColor2)
	end
	if colors.EditableColor3 then
		self:SetEditableColor3(colors.EditableColor3)
	end
	
	if colors.EditableRoughness1 then
		self:SetEditableRoughness1(colors.EditableRoughness1)
	end
	if colors.EditableRoughness2 then
		self:SetEditableRoughness2(colors.EditableRoughness2)
	end
	if colors.EditableRoughness3 then
		self:SetEditableRoughness3(colors.EditableRoughness3)
	end
	
	if colors.EditableMetallic1 then
		self:SetEditableMetallic1(colors.EditableMetallic1)
	end
	if colors.EditableMetallic2 then
		self:SetEditableMetallic2(colors.EditableMetallic2)
	end
	if colors.EditableMetallic3 then
		self:SetEditableMetallic3(colors.EditableMetallic3)
	end	
end

local function real_set_modifier(object, setter, value, ...)
	
	if IsValid(object) then
		object[setter](object, value, ...)
	end
end

function ColorizableObject:ApplyDefaultColorPalette()
	if self:GetColorizationPaletteName() == DefaultColorsPalette then
		self:SetColorizationPalette(DefaultColorsPalette) -- the default color palette comes from the ArtSpec's default_colors property via EntityData
	end
end

function ColorizableObject:SetColorizationPalette(palette_name)
	
	if not IsValid(self) then
		self.ColorizationPalette = palette_name
		if palette_name ~= "" then
			local entity = ResolveObjEntity(self)
			if entity then
				local c1, c2, c3 = GetColorsByColorizationPaletteName(entity, palette_name, 0, self)
				if c1 then
					self:SetEditableColorizationMaterial1(c1)
					self:SetEditableColorizationMaterial2(c2)
					self:SetEditableColorizationMaterial3(c3)
				end
			end
		end
	else
		-- Set the palette name in C++
		self:SetColorizationPaletteName(palette_name or "")
		self:ApplyColorizationPaletteByName()
	end
end

function ColorizableObject:ColorizationPropsNoEdit(i)
	if type(i) == "number" then
		return i > self:GetMaxColorizationMaterials()
	end
	return false
end

function ColorizableObject:GetMaxColorizationMaterials()
	if self.env_colorized then
		return const.MaxColorizationMaterials
	end
	local entity = ResolveObjEntity(self)
	return Min(const.MaxColorizationMaterials, ColorizationMaterialsCount(entity))
end

function ColorizableObject:TryClearPaletteNameOnEdit(prop_id, ...)
	-- When pasting a color/roughness/metallic prop in the editor, remove the palette and keep the colors for edit
	if self:GetColorizationPalette() ~= "" and string.starts_with(prop_id, "Editable") then
		local new_value = self:GetProperty(prop_id)
		
		-- Removing the palette will set the colors to the palette colors so we have to manually set the property again
		self:SetColorizationPalette("")
		self:SetProperty(prop_id, new_value)
	end
end

function ColorizableObject:OnEditorSetProperty(prop_id, ...)
	return self:TryClearPaletteNameOnEdit(prop_id, ...)
end

function ColorizableObject:ColorizationReadOnlyReason(usage)
	if IsValid(self) and self:GetParent() and self:GetGameFlags(const.gofAutoAttach) ~= 0 then
		return "AutoAttaches are not persisted and colorization is either inherited from the parent or set explicitly in the AutoAttach editor."
	end
	
	if usage ~= "palette" then
		local palette_value = self:GetColorizationPalette() or ""
		if palette_value ~= "" then
			return "A Colorization Palette preset is chosen and the colors are loaded from there."
		end
	end
	
	return false
end

function ColorizableObject:ColorizationReadOnlyText()
	local reason = self:ColorizationReadOnlyReason()
	return reason and "Colorization is read only:\n"..reason
end

function ColorizableObject:ColorizationPropsDontSave(i)
	local no_edit_result = self:ColorizationPropsNoEdit(i)
	if no_edit_result then
		return true
	end
	-- there is currently no way to initialize the colors from the palette name on init for nested objects, therefore we need to save the colors in order to properly display them
	if IsValid(self) and self:ColorizationReadOnlyReason(i) then
		return true -- if they are readonly they probably don't have to be saved(and are initialized by someone else)
	end
	return false
end

local default_color = const.ColorPaletteWhitePoint
local default_roughness = 0
local default_metallic = 0
local default_rgbrm = RGBRM(default_color, default_roughness, default_metallic)

for i = 1, const.MaxColorizationMaterials or 0 do
	local color = string.format("Color%d", i)
	local roughness = string.format("Roughness%d", i)
	local metallic = string.format("Metallic%d", i)
	local color_prop = string.format("Editable%s", color)
	local roughness_prop = string.format("Editable%s", roughness)
	local metallic_prop = string.format("Editable%s", metallic)
	local rgbrm_prop = string.format("EditableColorizationMaterial%d", i)
	local reset = string.format("ResetColorizationMaterial%d", i)
	
	_G[reset] = function(parentEditor, object, property, ...)
		object:SetProperty(color_prop, default_color)
		object:SetProperty(roughness_prop, default_roughness)
		object:SetProperty(metallic_prop, default_metallic)
		ObjModified(object)
	end
	
	local no_edit = function(self)
		return self:ColorizationPropsNoEdit(i) and true
	end
	local no_save = function(self)
		return self:ColorizationPropsDontSave(i) and true
	end
	table.iappend( ColorizableObject.properties, {
		{
			id = color_prop,
			category = prop_cat,
			name = string.format("%d: Base Color", i),
			editor = "color", default = default_color,
			no_edit = no_edit,
			dont_save = no_save,
			alpha = false,
			buttons = {{name = "Reset", func = reset, is_hidden = function(obj)
				if IsKindOf(obj, "GedMultiSelectAdapter") then
					for _, o in ipairs(obj.__objects) do
						if IsKindOf(0, "ColorizableObject") and o:ColorizationReadOnlyReason() then
							return true
						end
					end
					return false
				end
				return obj:ColorizationReadOnlyReason()
			end}},
			autoattach_prop = true,
			read_only = function(obj)
				return obj:ColorizationReadOnlyReason() and true
			end,
			help = ColorizableObject.ColorizationReadOnlyText,
		},
		{
			id = roughness_prop,
			category = prop_cat,
			name = string.format("%d: Roughness", i),
			editor = "number", default = default_roughness, slider = true,
			min = -128, max = 127,
			no_edit = no_edit,
			dont_save = no_save,
			autoattach_prop = true,
			read_only = function(obj)
				return obj:ColorizationReadOnlyReason() and true
			end,
			help = ColorizableObject.ColorizationReadOnlyText,
		},
		{
			id = metallic_prop,
			category = prop_cat,
			name = string.format("%d: Metallic", i),
			editor = "number", default = default_metallic, slider = true,
			min = -128, max = 127,
			no_edit = no_edit,
			dont_save = no_save,
			autoattach_prop = true,
			read_only = function(obj)
				return obj:ColorizationReadOnlyReason() and true
			end,
			help = ColorizableObject.ColorizationReadOnlyText,
		},
		{
			id = rgbrm_prop,
			category = prop_cat,
			name = rgbrm_prop,
			editor = "rgbrm", default = default_rgbrm,
			no_edit = true,
			dont_save = true,
			read_only = true,
		}
	})
	ColorizableObject[color_prop] = default_color
	ColorizableObject[roughness_prop] = default_roughness
	ColorizableObject[metallic_prop] = default_metallic
	ColorizableObject[rgbrm_prop] = default_rgbrm
	
	ColorizableObject["Set" .. color_prop] = function(object, value, ...)
		if not IsValid(object) then
			object[color_prop] = value
			return
		end

		local rgb, r, m = object:GetColorizationMaterial(i)
		object:SetColorizationMaterial(i, value or default_color, r, m)
	end

	ColorizableObject["Get" .. color_prop] = function(object, property, ...)
		if not IsValid(object) then
			return object[color_prop]
		end
		local rgb, r, m = object:GetColorizationMaterial(i)
		return rgb
	end
	
	ColorizableObject["Set" .. roughness_prop] = function(object, value, ...)
		if not IsValid(object) then
			object[roughness_prop] = value
			return
		end

		local rgb, r, m = object:GetColorizationMaterial(i)
		object:SetColorizationMaterial(i, rgb, value or default_roughness, m)
	end

	ColorizableObject["Get" .. roughness_prop] = function(object, value, ...)
		if not IsValid(object) then
			return object[roughness_prop]
		end
		
		local rgb, r, m = object:GetColorizationMaterial(i)
		return r
	end
	
	ColorizableObject["Set" .. metallic_prop] = function(object, value, ...)
		if not IsValid(object) then
			object[metallic_prop] = value
			return
		end

		local rgb, r, m = object:GetColorizationMaterial(i)
		object:SetColorizationMaterial(i, rgb, r, value or default_metallic)
	end

	ColorizableObject["Get" .. metallic_prop] = function(object, property, ...)
		if not IsValid(object) then
			return object[metallic_prop]
		end

		local rgb, r, m = object:GetColorizationMaterial(i)
		return m
	end

	ColorizableObject["Set" .. rgbrm_prop] = function(object, value, ...)
		if not IsValid(object) then
			local rgb, r, m = GetRGBRM3(value)
			object[color_prop] = rgb
			object[roughness_prop] = r
			object[metallic_prop] = m
			return
		end

		object:SetColorizationMaterial(i, value)
	end

	ColorizableObject["Get" .. rgbrm_prop] = function(object, property, ...)
		if not IsValid(object) then
			return RGBRM(object[color_prop], object[roughness_prop], object[metallic_prop])
		end
		return object:GetColorizationMaterialRGBRM(i)
	end
end

local function GeneratePropNames(prefixes, count)
	local t = {}
	for i = 1, count do
		for _, prefix in ipairs(prefixes) do
			table.insert(t, prefix .. i)
		end
	end
	return t
end

local setter_names = GeneratePropNames({"SetEditableColor", "SetEditableRoughness", "SetEditableMetallic"}, const.MaxColorizationMaterials)
local getter_names = GeneratePropNames({"GetEditableColor", "GetEditableRoughness", "GetEditableMetallic"}, const.MaxColorizationMaterials)
local prop_names = GeneratePropNames({"EditableColor", "EditableRoughness", "EditableMetallic"}, const.MaxColorizationMaterials)
local defaults = {}
for i = 1, const.MaxColorizationMaterials do 
	table.iappend(defaults, {default_color, default_roughness, default_metallic})
end

function ColorizableObject:AreColorsModified()
	local count = const.MaxColorizationMaterials
	for i = 1, count * 3 do
		if not self:IsPropertyDefault(prop_names[i]) then
			return true
		end
	end
	return false
end

function SetColorizationNoSetter(dst, src)
	local count = const.MaxColorizationMaterials
	for i = 1, count * 3 do
		local getter_name = getter_names[i]
		local value = src[getter_name](src)
		dst[prop_names[i]] = value
	end
end

function SetColorizationNoGetter(dst, src)
	local count = const.MaxColorizationMaterials
	for i = 1, count * 3 do
		local setter_name = setter_names[i]
		local value = src[prop_names[i]]
		dst[setter_name](dst, value)
	end
end


function ColorizableObject:GetColorsAsTable()
	if not self[getter_names[1]] then
		return
	end
	local ret = nil
	local count = self:GetMaxColorizationMaterials()
	for i = 1, count * 3 do
		local getter_name = getter_names[i]
		local prop_name = prop_names[i]
		local value = self[getter_name](self)
		if value ~= defaults[i] then
			ret = ret or {}
			ret[prop_name] = value
		end
	end
	
	return ret
end

function ColorizableObject:IsColorizationDefault()
	local count = self:GetMaxColorizationMaterials()
	for i = 1, count * 3 do
		local getter_name = getter_names[i]
		if self[getter_name](self) ~= defaults[i] then
			return false
		end
	end
	return true
end

function ColorizableObject:IsSameColor(obj, ignore_his_max)
	local count = self:GetMaxColorizationMaterials()
	if not ignore_his_max and count ~= obj:GetMaxColorizationMaterials() then
		return
	end
	for i=1,count * 3 do
		local getter = getter_names[i]
		if self[getter](self) ~= obj[getter](obj) then
			return
		end
	end
	return true
end

function ColorizableObject:SetColorization(obj, ignore_his_max, ...)
	if obj then
		if not obj[getter_names[1]] then
			self:SetColorizationPalette(obj["ColorizationPalette"] or "")
			SetColorizationNoGetter(self, obj)
			return
		end
		local his_max = IsKindOf(obj, "ColorizableObject") and obj:GetMaxColorizationMaterials() or const.MaxColorizationMaterials
		local count = not ignore_his_max and Min(self:GetMaxColorizationMaterials(), his_max) or self:GetMaxColorizationMaterials()
		local palette_name = obj:GetColorizationPalette() or ""
		self:SetColorizationPalette(palette_name)
		if palette_name == "" or not IsValid(self) then
			for i = 1, count * 3 do
				local setter_name = setter_names[i]
				local getter_name = getter_names[i]
				local value = obj[getter_name](obj, ...)
				self[setter_name](self, value)
			end
		end
	elseif IsValid(self) then
		self:SetColorizationPalette(DefaultColorsPalette)
	else
		self:SetColorizationPalette("")
		local count = self:GetMaxColorizationMaterials()
		for i = 1, count * 3 do
			self[ setter_names[i] ] ( self, defaults[i] )
		end
	end
end

function ColorizableObject:SetMaterialColor(idx, value)    self[setter_names[idx * 3 - 2]](self, value) end
function ColorizableObject:SetMaterialRougness(idx, value) self[setter_names[idx * 3 - 1]](self, value) end
function ColorizableObject:SetMaterialMetallic(idx, value) self[setter_names[idx * 3]]    (self, value) end

function ColorizableObject:GetMaterialColor(idx)    return self[getter_names[idx * 3 - 2]](self) end
function ColorizableObject:GetMaterialRougness(idx) return self[getter_names[idx * 3 - 1]](self) end
function ColorizableObject:GetMaterialMetallic(idx) return self[getter_names[idx * 3]]    (self) end
	
if Platform.developer then
	if FirstLoad then
		ColorizationMatrixObjects = {}
	end
	function CreateGameObjectColorizationMatrix()
		for key, value in ipairs(ColorizationMatrixObjects) do
			DoneObject(value)
		end
		ColorizationMatrixObjects = {}

		local selected = editor.GetSel()
		if not selected or #selected == 0 then
			print("Please, select a valid object.")
			return false
		end

		local first = selected[1]
		if not IsValid(first) then
			print("Object was invalid.")
			return false
		end
		local width = first:GetEntityBBox():sizex()
		local length = first:GetEntityBBox():sizey()

		local start_pos = first:GetPos()
		local colors = { RGB(0, 0, 0), RGB(200, 200, 200), RGB(100, 100, 100), RGB(120, 10, 10), RGB(10, 120, 10), RGB(10, 10, 120), RGB(90, 90, 30), RGB(90, 30, 90), RGB(30, 90, 90) }
		local roughness_metallic = { point(0, 0), point(-80, 0), point(0, -80), point(80, 0), point(0, 80), point(80, 80), point(-80, -80) }
		for x, rm in ipairs(roughness_metallic) do
			for idx, color in ipairs(colors) do
				local obj = PlaceObject("Shapeshifter", nil, first)
				obj:ChangeEntity(first:GetEntity())
				obj:SetPos(start_pos + point(x * width, idx * length))
				for c = 1, const.MaxColorizationMaterials do
					local method_name =  "SetEditableColor" .. c
					obj[method_name](obj, colors[((idx + c - 2) % #colors) + 1])
					method_name = "SetEditableRoughness" .. c
					obj[method_name](obj, rm:x())
					method_name = "SetEditableMetallic" .. c
					obj[method_name](obj, rm:y())
				end
				table.insert(ColorizationMatrixObjects, obj)
			end
		end
	end
end



DefineClass.ColorizationPropSet = {
	__parents = {"ColorizableObject", "ResolveByCopy"},
	ColorizationPalette = "",
}

function ColorizationPropSet:GetEditorView()
	local clrs = {}
	local count = self:GetMaxColorizationMaterials()
	for i=1,count do
		local color_get = string.format("GetEditableColor%d", i)
		local color = self[color_get] and self[color_get](self)
		local r, g, b = GetRGB(color)
		clrs[#clrs + 1] = string.format("C%d<image CommonAssets/UI/frame-20.tga 1500 %s %s %s>", i, r, g, b)
	end
	return Untranslated(table.concat(clrs, " "))
end

function ColorizationPropSet:Clone()
	local result = g_Classes[self.class]:new({})
	result:CopyProperties(self)
	result:SetColorization(self)
	return result
end

function ColorizationPropSet:OnEditorSetProperty(prop_id, old_value, ged)
	-- TODO: this should be a native ged functionality - modifying props with sub objects have to notify the prop owner as well
	local parent = ged.selected_object
	if not parent then return end
	local list, parent_prop_id = parent:FindSubObjectLocation(self)
	if list ~= parent then return end
	return parent:OnEditorSetProperty(parent_prop_id, nil, ged)
end

function ColorizationPropSet:GetError()
	if not AreBinAssetsLoaded() then
		return "Entities not loaded yet - load a map to edit colors."
	end
end

function ColorizationPropSet:EqualsByValue(other)
	if rawequal(self, other) then return true end
	
	if not IsKindOf(self, "ColorizationPropSet") then
		return false
	end
	if not IsKindOf(other, "ColorizationPropSet") then
		return false
	end
	for i = 1, const.MaxColorizationMaterials or 0 do
		local color_get = string.format("GetEditableColor%d", i)
		local roughness_get = string.format("GetEditableRoughness%d", i)
		local metallic_get = string.format("GetEditableMetallic%d", i)
		
		if self[color_get] and other[color_get] and self[color_get](self) ~= other[color_get](other) then
			return false
		end
		if self[roughness_get] and other[roughness_get] and self[roughness_get](self) ~= other[roughness_get](other) then
			return false
		end
		if self[metallic_get] and other[metallic_get] and self[metallic_get](self) ~= other[metallic_get](other) then
			return false
		end
	end
	return true
end

ColorizationPropSet.__eq = ColorizationPropSet.EqualsByValue


function GetEnvColorizedGroups() -- Stub
	return {}
end

local function GetDefaultColorizationSet(entity_name)
	if not entity_name then return end
	local entity_data = EntityData[entity_name]
	if not entity_data then return end
	local default_colors = entity_data.default_colors
	if default_colors and next(default_colors) then
		return default_colors
	end
end
ColorizableObject.GetDefaultColorizationSet = function(obj) return GetDefaultColorizationSet(obj:GetEntity()) end

local function GetPaletteColorizationSet(entity_name, palette_name)
	return table.get(EntityData, entity_name, "color_palettes", palette_name)
end
ColorizableObject.GetPaletteColorizationSet = function(obj, palette_name) return GetDefaultColorizationSet(obj:GetEntity(), palette_name) end

if Platform.developer then
	function OnMsg.EditorCallback(id, objects, reason)
		if id == "EditorCallbackPlace" or id == "EditorCallbackPlaceCursor" then
			for i = 1, #objects do
				local obj = objects[i]
				local colorizable = obj and IsKindOf(obj, "ColorizableObject")
				if colorizable and not obj:ColorizationReadOnlyReason("palette") then
					-- Newly placed objects have the "Default colors" color palette
					-- which inherits the Default colors from the Art spec editor
					obj:ApplyDefaultColorPalette()
				end
			end
		end
	end
end

-- This allows the person creating new palettes to immediately see how the latest colors look on the object
function ApplyLatestColorPalettes(map)
	map = map or CurrentMap
	if not map then return end
	map:MapForEach("map", "CObject", function(obj)
		obj:ApplyColorizationPaletteByName()
	end)
end

----

DefineClass.ColorizationPalettePreset = {
	__parents = { "Preset" },
	properties = {},
	
	GlobalMap = "ColorizationPalettePresets",
	EditorMenubarName = "Colorization palettes editor",
	EditorMenubar = "Editors.Art",
	EditorIcon = "CommonAssets/UI/Icons/colour creativity palette.png",
	NoInstances = true, -- deprecated, no dev menu action
	
	ContainerClass = "CPEntry",
	--ValidateAfterSave = true,
}

-- CP = ColorizationPalette
DefineClass.CPEntry = {
	__parents = { "InitDone" },
}

DefineClass.CPPaletteEntry = {
	__parents = { "CPEntry" },
	
	properties = {
		{ id = "PaletteName", name = "Palette Name", editor = "text", default = false  },
		{ id = "PaletteColors", name = "Color Palette", editor = "nested_obj", base_class = "ColorizationPropSet", auto_expand = true, inclusive = true, default = false,  },
	},
	
	EditorView = Untranslated("<color 0 143 0>Palette</color> - <PaletteName> <GetColorsPreviewString>")
}

function CPPaletteEntry:OnEditorSetProperty(prop_id, old_value, ged)
	-- Called by ColorizationPropSet:OnEditorSetProperty
	ApplyLatestColorPalettes()
end

function CPPaletteEntry:GetColorsPreviewString()
	local colors = self.PaletteColors
	if not colors then
		return ""
	end
	local c1, c2, c3 = "", "", ""
	if colors.EditableColor1 then
		local r, g, b = GetRGB(colors.EditableColor1)
		c1 = string.format("<color %s %s %s>C1</color>", r, g, b)
	end
	if colors.EditableColor2 then
		local r, g, b = GetRGB(colors.EditableColor2)
		c2 = string.format("<color %s %s %s>C2</color>", r, g, b)
	end
	if colors.EditableColor3 then
		local r, g, b = GetRGB(colors.EditableColor3)
		c3 = string.format("<color %s %s %s>C3</color>", r, g, b)
	end
	return string.format("- %s %s %s", c1, c2, c3)
end

function GetColorizableEntities()
	local result = {}
	for entity_name, entity_data in pairs(EntityData) do
		if CanEntityBeColorized(entity_name) then
			result[#result + 1] = entity_name
		end
	end
	return result
end

DefineClass.CPEntityEntry = {
	__parents = { "CPEntry" },
	
	properties = {
		{ id = "ForEntity", name = "For Entity", editor = "choice", items = GetColorizableEntities, default = false  },
	},
	
	EditorView = Untranslated("<color 143 0 0>Entity</color> - <ForEntity>")
}

----

if FirstLoad then
	ColorPaletteNames = {}
end

DefineClass.NamedColorPalette = {
	__parents = { "ColorizationPropSet" },
	properties = {
		{ category = "Colorization Palette", id = "ColorizationPalette", name = "Palette Name", editor = "combo", items = function(self, prop) return table.keys(ColorPaletteNames, true) end, },
	},
	ColorizationPalette = "",
	TryClearPaletteNameOnEdit = empty_func,
	ColorizationReadOnlyReason = empty_func,
	StoreAsTable = true,
}

function NamedColorPalette:ColorizationPropsDontSave(i)
	return self:ColorizationPropsNoEdit(i)
end

function NamedColorPalette:GetError()
	if (self.ColorizationPalette or "") == "" then
		return "Missing palette name"
	end
end

function NamedColorPalette:GetEditorView()
	local str = ColorizationPropSet.GetEditorView(self)
	str = Untranslated("<em><ColorizationPalette></em> ") .. str
	return str
end

function NamedColorPalette:SetColorizationPalette(name)
	self.ColorizationPalette = name
	ColorPaletteNames[name] = true
end

----

DefineClass.NamelessColorPalette = {
	__parents = { "ColorizationPropSet" },
	properties = {
		{ category = "Colorization Palette", id = "ColorizationPalette", editor = false },
	},
	StoreAsTable = true,
	ColorizationPalette = "",
}

----

DefineClass.CombinedColorPalette = {
	__parents = { "ColorizationPropSet" },
	properties = {
		{ category = "Colorization Palette", id = "ColorModifier", name = "Color Modifier", editor = "rgbrm", default = const.clrNoModifier, },
	},
	ColorizationPalette = "",
	StoreAsTable = true,
}

function CombinedColorPalette:GetEditorView()
	local str = ColorizationPropSet.GetEditorView(self)
	if self.ColorModifier ~= const.clrNoModifier then
		local r, g, b = GetRGB(self.ColorModifier)
		str = str .. Untranslated(string.format(" CM<image CommonAssets/UI/frame-20.tga 1500 %s %s %s>", r, g, b))
	end
	return str
end
----

function ColorizableObject:PostLoad()
	if not IsValid(self) then
		return
	end
	local palette_value = self:GetColorizationPalette()
	if palette_value == DefaultColorsPalette then -- Setter would have been called for all other cases and it would have done the job
		self:ApplyColorizationPaletteByName()
	end
end

-- called by C when initializing CObjects with palettes
function GetColorsByColorizationPaletteName(entity, palette_name, seed, obj_if_available)
	if palette_name == DefaultColorsPalette then
		local err, cm1, cm2, cm3 = EnvColorizedEvaluateCMs(false, entity, seed)
		if not err then
			return cm1, cm2, cm3
		end
		-- Set to the Default entity colors defined in the Art Spec editor 
		local default_colors = GetDefaultColorizationSet(entity)
		if default_colors then
			return default_colors[1], default_colors[2], default_colors[3]
		end
	end
	
	local palette_colors = GetPaletteColorizationSet(entity, palette_name)
	if palette_colors then
		return palette_colors[1], palette_colors[2], palette_colors[3]
	end
end

function SetObjectPaletteRecursive(obj, cm1, cm2, cm3, cm4)
	if not obj or obj:GetGameFlags(const.gofUILReferenced) ~= 0 or IsKindOf(obj, "WaterObj") then return end
	obj:SetColorizationMaterial4(cm1, cm2, cm3, cm4)
	obj:ForEachAttach("ColorizableObject", SetObjectPaletteRecursive, cm1, cm2, cm3, cm4)
end

function CObject:SetColorizationMaterial4(cm1, cm2, cm3, cm4)
	self:SetColorizationMaterial(1, cm1)
	self:SetColorizationMaterial(2, cm2)
	self:SetColorizationMaterial(3, cm3)
	self:SetColorizationMaterial(4, cm4)
end

function CObject:GetColorizationMaterial4()
return 
	self:GetColorizationMaterial(1),
	self:GetColorizationMaterial(2),
	self:GetColorizationMaterial(3),
	self:GetColorizationMaterial(4)
end