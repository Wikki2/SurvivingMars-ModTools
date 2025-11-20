-- first, individual colors are defined in the InheritableAppearanceColor editor, defining the basic color/metallic/roughness
-- second, color sets are defined in the InheritableAppearancePalette editor, which link color tags to color
-- third, pick the intended color sets in InheritedColorizationObject's InheritablePalette (which are then picked randomly for the object instance)
-- fourth, in each InheritedColorizationPropSet of the object, override specific color channels with the available color tags in the sets
-- the available color tags are only those present in every of the color sets picked, so that a set isnt't accidentally picked that doesn't have a used color tag used in the ColorizationProp

-- IMPORTANT NOTE:
-- SetColorization and GetEditableColor/Roughness/Metallic methods of InheritedColorizationPropSet need the colorization parent (InheritedColorizationObject) to be passed as a parameter when is not used from a ged editor, for which the parent table cache is used
DefineClass.InheritedColorizationObject = {
	__parents = { "PropertyObject", },

	properties = {
		{ category = "Inheritable colors", id = "InheritablePalette", name = "Inheritable palette", 
			editor = "preset_id_list", default = {}, 
			editor_preview = true, preset_class = "InheritableAppearancePalette", item_default = "", add_prop = true, value_key = "value", prop_key = "weight", 
			help = "Specific palette colors (identified by their tags) can be used to override any color channel below (for InheritedColorizationPropSet colors). One of these palettes is picked at random for each object.",
		},
			
		{ category = "Inheritable colors", id = "InheritableColorTags", 
			editor = "string_list", default = {}, read_only = true, no_edit = function(self) return not next(self.InheritablePalette) end, item_default = "", items = false, arbitrary_value = true, 
			help = "only tags appearing in every of the ranomized palettes can be used",
		},
		
		{ category = "Inheritable colors", id = "chosen_palette", 
			editor = "text", default = false, read_only = true, no_edit = function(self) return not IsValid(self) end,
			help = "chosen palette to be inherited (picked from InheritedAppearancePalette list by ChooseInheritablePalette",
		},
	},
}

function InheritedColorizationObject:GetInheritableColorTags()
	if not self.InheritablePalette then return {} end
	
	local available_tags = {}
	for _, entry in ipairs(self.InheritablePalette) do
		local palette = InheritableAppearancePalettes[entry.value]
		for _, color_def in ipairs(palette and palette.Colors) do
			local tag = color_def.Id
			available_tags[tag] = (available_tags[tag] or 0) + 1
		end
	end
	
	-- only tags available in every palette should be allowed to be picked on the inherited color
	local omnipresent_tags = {}
	for tag, count in pairs(available_tags) do
		if count == #self.InheritablePalette then
			table.insert(omnipresent_tags, tag)
		end
	end
	
	return omnipresent_tags
end

function InheritedColorizationObject:GetInheritedColor(tag, seed)
	if not next(self.InheritablePalette) then return end
	
	local palette_entry
	if not IsValid(self) then
		-- if the object isn't valid (i.e. is the preset in ged) return the color from the first palette
		palette_entry = seed and table.weighted_rand(self.InheritablePalette, "weight", seed) or self.InheritablePalette[1]
	elseif not self.chosen_palette then
		palette_entry = #self.InheritablePalette == 1 and self.InheritablePalette[1] or table.weighted_rand(self.InheritablePalette, "weight", seed or InteractionRand(nil, "InheritedColorizationObject_GetInheritedColor"))
	end
	
	local palette_name = self.chosen_palette or (palette_entry and palette_entry.value)
	if not palette_name then return end
	
	local color_def = InheritableAppearancePalettes[palette_name] and table.find_value(InheritableAppearancePalettes[palette_name].Colors, "Id", tag)
	return color_def and InheritableAppearanceColors[color_def.Color]
end

function InheritedColorizationObject:ChooseInheritablePalette(seed)
	if not next(self.InheritablePalette) then return end
	self.chosen_palette = table.weighted_rand(self.InheritablePalette, "weight", seed or InteractionRand(nil, "InheritedColorizationObject_GetInheritedColor"))
end

----

DefineClass.InheritedColorizationPropSet = {
	__parents = { "ColorizationPropSet" },
	properties = {
		{ category = "Colorization Palette", id = "ColorizationPalette", editor = false },
	},
	StoreAsTable = true,
	ColorizationPalette = "",
}

-- InheritableAppearanceColor which contains Color, Metallic and Roughness 
function InheritedColorizationPropSet:GetInheritedColor(idx, colorization_parent, seed)
	colorization_parent = colorization_parent or GetParentTableOfKind(self, "InheritedColorizationObject")
	local inherited_color = self[string.format("InheritedColor%s", idx)]	
	return colorization_parent and inherited_color and colorization_parent:GetInheritedColor(inherited_color, seed)
end

for i = 1, const.MaxColorizationMaterials or 0 do
	local color = string.format("Color%d", i)
	local roughness = string.format("Roughness%d", i)
	local metallic = string.format("Metallic%d", i)
	local color_prop = string.format("Editable%s", color)
	local roughness_prop = string.format("Editable%s", roughness)
	local metallic_prop = string.format("Editable%s", metallic)
	local inherit_prop = string.format("InheritedColor%s", i)
	
	table.iappend( InheritedColorizationPropSet.properties, {
		CopyPropertyMeta(ColorizableObject, color_prop, { read_only = function(self) return self[inherit_prop] end, sort_order = i }),
		CopyPropertyMeta(ColorizableObject, roughness_prop, { read_only = function(self) return self[inherit_prop] end, sort_order = i }),
		CopyPropertyMeta(ColorizableObject, metallic_prop, { read_only = function(self) return self[inherit_prop] end, sort_order = i }),
		{ category = "Colorization Palette", id = inherit_prop, name = string.format("%d: Inherit", i), 
			editor = "choice", default = false, items = function (self, prop_meta, validate_fn) return self:GetInheritableColorTags() end, sort_order = i, editor_preview = true,
		},
	})
	
	-- override the base colors when an inherited color has been picked (and can be successfully retrieved from the parent object)
	InheritedColorizationPropSet["Get" .. color_prop] = function(self, colorization_parent, seed)
		local inherited_color = self:GetInheritedColor(i, colorization_parent, seed)
		return inherited_color and inherited_color.Color or ColorizationPropSet["Get" .. color_prop](self)
	end
	
	InheritedColorizationPropSet["Get" .. roughness_prop] = function(self, colorization_parent, seed)
		local inherited_color = self:GetInheritedColor(i, colorization_parent, seed)
		return inherited_color and inherited_color.Roughness or ColorizationPropSet["Get" .. roughness_prop](self)
	end
	
	InheritedColorizationPropSet["Get" .. metallic_prop] = function(self, colorization_parent, seed)
		local inherited_color = self:GetInheritedColor(i, colorization_parent, seed)
		return inherited_color and inherited_color.Metallic or ColorizationPropSet["Get" .. metallic_prop](self)
	end
end

function InheritedColorizationPropSet:GetInheritableColorTags()
	local parent = GetParentTableOfKind(self, "InheritedColorizationObject")
	if parent then return parent:GetInheritableColorTags() end
end

function InheritedColorizationPropSet:GetError()
	local parent = GetParentTableOfKind(self, "InheritedColorizationObject")
	if not parent then 
		return "InheritedColorizationPropSet can only be used from an InheritedColorizationObject color object that defines the available palettes!"
	end
	
	for i = 1, const.MaxColorizationMaterials or 0 do
		local inherited_color = self[string.format("InheritedColor%d", i)]
		if inherited_color and not parent:GetInheritedColor(inherited_color) then
			return string.format("Failed to get result for '%s' inherited color.", inherited_color)
		end
	end
end

----

DefineClass.InheritableAppearanceColor = {
	__parents = { "Preset", },

	properties = {
		{ id = "Color", 
			editor = "color", default = 4294967295, },
		{ id = "Roughness", 
			editor = "number", default = 0, slider = true, min = -127, max = 127, },
		{ id = "Metallic", 
			editor = "number", default = 0, slider = true, min = -127, max = 127, },
	},
	GlobalMap = "InheritableAppearanceColors",
}

function InheritableAppearanceColor:GetEditorView()
	local r, g, b = GetRGB(self.Color)
	return string.format("<image CommonAssets/UI/frame-20.tga 1500 %s %s %s> %s", r, g, b, self.id)
end

----

DefineClass.InheritableAppearancePalette = {
	__parents = { "Preset", },
	properties = {
		{ id = "Colors", 
			editor = "nested_list", default = false, base_class = "InheritableAppearancePaletteColor", },
		{ id = "EditorPreview", 
			editor = "text", default = Untranslated("<GetEditorPreview>"), translate = true, no_edit = true },
	},
	GlobalMap = "InheritableAppearancePalettes",
}

function InheritableAppearancePalette:GetEditorView()
	if not next(self.Colors) then return self.id end
	local txts = { self.id .. ": " }
	for _, color in ipairs(self.Colors) do
		table.insert(txts, color and color:GetEditorView() or "")
	end
	return table.concat(txts, " ")
end

function InheritableAppearancePalette:GetEditorPreview()
	return Untranslated(self:GetEditorView())
end

----- 

DefineClass.InheritableAppearancePaletteColor = {
	__parents = { "PropertyObject", },

	properties = {
		{ id = "Id", 
			editor = "text", default = false, },
		{ id = "Color", 
			editor = "preset_id", default = false, preset_class = "InheritableAppearanceColor", },
	},
}

function InheritableAppearancePaletteColor:GetEditorView()
	local def = self.Color and InheritableAppearanceColors[self.Color]
	if def then
		local r, g, b = GetRGB(def.Color)
		return string.format("<image CommonAssets/UI/frame-20.tga 1500 %s %s %s> %s", r, g, b, self.Id)
	end
	return self.Id
end

function InheritableAppearancePaletteColor:GetEditorPreview()
	return self:GetEditorView()
end