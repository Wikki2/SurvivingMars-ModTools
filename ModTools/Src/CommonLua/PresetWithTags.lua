DefineClass("PresetWithTagsAutoResolve")

DefineClass.PresetWithTags = {
	__parents = { "Preset", "PresetWithTagsAutoResolve" },

	properties = {
		{ category = "Preset", id = "tags", name = "Tags", editor = "set", default = set(), 
			buttons = {
				{ name = "Add", func = "AddNewTag" },
				{ name = "Edit", func = function(self) (GetTagPreset(self.class, self:GetTagsList()[1]) or TagPreset):OpenEditor() end },
			}, 
			items = function(self, prop_meta, validate_fn) return self:GetTagItems(validate_fn) end, },
	},
	NoInstances = true,
	automatic_tags = false,
	conflicting_tags = false,
	
	AutomaticTagsFromGroups = false,
}

local PresetTagsByClass = {}
function PresetWithTags:GetTagsList()
	local preset_class = self.PresetClass or self.class
	local tags, auto_tags = unpack_params(PresetTagsByClass[preset_class])
	if not tags then
		tags, auto_tags = {}, {}
		ForEachPresetExtended(preset_class, function(preset, group, tags, auto_tags)
			for tag in pairs(preset.tags) do
				if not table.find(preset.automatic_tags, tag) then
					tags[tag] = true
				else
					auto_tags[tag] = preset.id
				end
			end
		end, tags, auto_tags)
		Msg("PresetTags", preset_class, tags)
		tags = table.append(tags, table.keys(tags, true))
		PresetTagsByClass[preset_class] = { tags, auto_tags }
		UpdateTagPresets(preset_class) -- tags have associated TagPresets, allowing the user to edit color/icon
	end
	return tags, auto_tags
end

function PresetWithTags:IsValidTag(tag)
	local tags, auto_tags = self:GetTagsList()
	return tags[tag] or auto_tags[tag]
end

function PresetWithTags:AddTag(prop_id, tag)
	if self:HasMember(prop_id) then
		self[prop_id] = next(self[prop_id]) and self[prop_id] or set()
		self[prop_id][tag] = true
		
		local preset_class = self.PresetClass or self.class
		local cache = PresetsByTag[preset_class] or {}
		cache[tag] = table.create_add_unique(cache[tag], self)
		PresetsByTag[preset_class] = cache
		PresetTagsByClass[preset_class] = nil
	end
end


----- Automatic tags (based on other properties; not saved, but regenerated)

function PresetWithTags:GetAutomaticTags()
	-- override to return a set of automatic tags
end

function PresetWithTags:RemoveAutomaticTags()
	for _, tag in ipairs(self.automatic_tags) do
		self.tags[tag] = nil
	end
	self.automatic_tags = nil
	self.conflicting_tags = nil
end

function PresetWithTags:UpdateAutomaticTags()
	self:RemoveAutomaticTags()
	self.automatic_tags = self:GetAutomaticTags()
	if self.AutomaticTagsFromGroups then
		self.automatic_tags = self.automatic_tags or {}
		table.insert(self.automatic_tags, 1, self.group)
	end
	for _, tag in ipairs(self.automatic_tags) do
		if self.tags[tag] then
			self.conflicting_tags = table.create_add(self.conflicting_tags, tag)
		end
		self:AddTag("tags", tag)
	end
	PresetTagsByClass[self.PresetClass or self.class] = nil
	ObjModified(self)
end

function PresetWithTags:CleanupForSave(injected_props)
	self:RemoveAutomaticTags()
	return Preset.CleanupForSave(self, injected_props)
end

function PresetWithTags:RestoreAfterSave(restore_data)
	Preset.RestoreAfterSave(self, restore_data)
	self:UpdateAutomaticTags()
end

function PresetWithTags:PostLoad()
	self:UpdateAutomaticTags()
end


----- Preset caching and enumeration by tag(s)

if FirstLoad then
	PresetsByTag = {}
end

function UpdatePresetsByTag(preset_class)
	local result = {}
	ForEachPreset(preset_class, function(preset, group, result)
		for tag in pairs(preset.tags) do
			result[tag] = table.create_add_unique(result[tag], preset)
			result[tag][preset.id] = true
		end
	end, result)
	if next(result) then
		PresetsByTag[preset_class] = result
	end
end

function OnMsg.DataChanged(classes)
	for preset_class in pairs(classes or Presets) do
		UpdatePresetsByTag(preset_class)
	end
end

function GetPresetsWithTag(class, tag)
	local classdef = g_Classes[class or false] or class
	local cache = PresetsByTag[classdef.PresetClass or classdef.class]
	return cache and cache[tag] or empty_table
end

function GetPresetsWithTags(class, tags)
	local presets = {}
	ForEachPreset(class, function(preset, group, presets)
		if MatchThreeStateSet(preset.tags, tags) then
			presets[#presets + 1] = preset
		end
	end, presets)
	return presets
end

function ForEachPresetWithTag(class, tag, func, ...)
	for _, preset in ipairs(GetPresetsWithTag(class, tag)) do
		if func(preset, ...) == "break" then return end
	end
end

-- enumerates the presets from a 'preset_id_list' property, which can include tags as well as single presets
function ForEachPresetInList(class, preset_list, func, ...)
	local classdef = g_Classes[class] or class
	local cache = PresetsByTag[classdef.PresetClass or classdef.class] or empty_table
	local global_map = rawget(_G, classdef.GlobalMap)
	assert(global_map) -- presets must have GlobalMap for ForEachPresetInList
	
	local processed = {}
	for _, id in ipairs(preset_list) do
		for _, preset in ipairs(cache[id]) do -- process it as a preset tag
			if not processed[preset] then
				if func(preset, ...) == "break" then return end
				processed[preset] = true
			end
		end
		local preset = global_map[id] -- process it as a preset id
		if preset and not processed[preset] then
			if func(preset, ...) == "break" then return end
			processed[preset] = true
		end
	end
end

function GetPresetIdsInList(class, preset_list, preset_ids)
	local classdef = g_Classes[class] or class
	local global_map = rawget(_G, classdef.GlobalMap) or empty_table
	for _, id in ipairs(preset_list) do
		if not global_map[id] then -- we've found non-id in the list
			preset_ids = preset_ids or {}
			ForEachPresetInList(class, preset_list, function(preset, preset_ids)
				preset_ids[#preset_ids + 1] = preset.id
			end, preset_ids)
			return preset_ids
		end
	end
	if preset_ids then
		return table.iappend(preset_ids, preset_list)
	end
	return preset_list
end

function IsPresetInList(class, preset_id, preset_list)
	local classdef = g_Classes[class] or class
	local cache = PresetsByTag[classdef.PresetClass or classdef.class] or empty_table
	for _, list_entry in ipairs(preset_list) do
		if preset_id == list_entry then
			return true
		else
			local tag_cache = cache[list_entry]
			if tag_cache and tag_cache[preset_id] then return true end
		end
	end
end


----- Update the cache as presets are edited

function PresetWithTagsAutoResolve:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "tags" then
		PresetTagsByClass[self.PresetClass or self.class] = nil
	end
	if prop_id == "tags" or prop_id == "Id" then
		UpdatePresetsByTag(self.PresetClass or self.class)
	end
end

-- NOTE: This isn't called with Undo operations, so the tags cache fails to update
function PresetWithTags:OnEditorNew(parent, ged, is_paste)
	if is_paste then
		UpdatePresetsByTag(self.PresetClass or self.class)
	end
end

function PresetWithTags:OnEditorDelete()
	UpdatePresetsByTag(self.PresetClass or self.class)
end


----- Ged functionality

local tag -- stores the entered tag when multiple objects are selected
function PresetWithTags:AddNewTag(root, prop_id, ged)
	tag = tag or ged:WaitUserInput("Enter new tag")
	if not tag or tag == "" then return end
	if not IsIdentifierName(tag) then
		ged:ShowMessage("Identifier Required", "Tag must start with a letter, and contains letters/numbers/_ only.\n\nLua keywords are not allowed.")
		return
	end
	if FindPreset(self.PresetClass or self.class, tag) then
		-- the reason for this is the preset_id_list property, which allows tag names to be used alongside preset ids
		ged:ShowMessage("Tag Conflict", string.format("Tags can't coincide with an id of an existing preset %s.", tag))
		return
	end
	local tags, auto_tags = self:GetTagsList()
	if auto_tags[tag] then
		ged:ShowMessage("Tag Conflict", string.format("Tags can't coincide with an automatic tag's name (added by preset %s).", auto_tags[tag]))
		return
	end
	if not self:HasMember(prop_id) then
		ged:ShowMessage("No such property", string.format("No such property %s.", prop_id))
		return
	end
	local prev_value = table.copy(self[prop_id])
	self:AddTag(prop_id, tag)
	self:OnEditorSetProperty(prop_id, prev_value, ged)
end
OnMsg.GedExecPropButtonCompleted = function() tag = nil end

-- items for displaying in set properties
function PresetWithTags:GetTagItems(validate_fn)
	if validate_fn == "validate_fn" then
		return "validate_fn", function(value, obj, prop_meta)
			local tags, auto_tags = self:GetTagsList()
			return tags[value] or auto_tags[value]
		end
	end
	
	local automatic_tags, read_only = self.automatic_tags, true
	if self == g_Classes[self.class] then
		local tags, auto_tags = self:GetTagsList()
		automatic_tags, read_only = table.keys(auto_tags, "sort"), false
	end
	local items = table.imap(automatic_tags, function(tag)
		assert(not read_only or self.tags[tag]) -- automatic tags should be always set in the 'tags' member
		return { text = tag, value = tag, color = grey, read_only = read_only }
	end)
	table.iappend(items, table.imap(self:GetTagsList(), function(tag)
		local preset = GetTagPreset(self.class, tag)
		return { text = tag, value = tag, color = preset and preset.TagColor, icon = preset and preset.TagIcon }
	end))
	
	-- for each tag, compile a list of all presets having it
	for _, item in ipairs(items) do
		local presets = table.imap(GetPresetsWithTag(self, item.value), function(obj) return obj.id end)
		--item.presets = table.imap(presets, tostring) -- TODO: Support for highlight presets with tag on hover (left panel)
		if #presets > 20 then
			item.rollover = string.format("<center><style GedHighlight>Tag: %s</style><left>\n\n%s\n%s",
				item.value,
				table.concat(presets, "\n", 1, 20),
				"<style GedHighlight>(20/" .. #presets .. " total entries shown)</style>"
			)
		else
			item.rollover = string.format("<center><style GedHighlight>Tag: %s</style><left>\n\n%s",
				item.value,
				table.concat(presets, "\n")
			)
		end
	end
	return items
end

-- items for displaying in combo/choice properties
function PresetWithTags:GetTagsCombo(validate_fn)
	if validate_fn == "validate_fn" then
		return self:GetTagItems("validate_fn")
	end
	
	local items = self:GetTagItems()
	for _, item in ipairs(items) do
		local tag = item.value
		local preset = GetTagPreset(self.class, tag)
		local name = self.AutomaticTagsFromGroups and Presets[self.PresetClass or self.class][tag] and "Group" or "Tag"
		item.text = preset and
			string.format("%s: %s<right><image %s>", name, tag, preset.TagIcon) or
			string.format("%s: %s<right>", name, tag)
	end
	return items
end

function PresetWithTags:GetError()
	local tags, auto_tags = self:GetTagsList()
	if tags[self.id] and #GetPresetsWithTag(self.class, self.id) > 1 then
		return string.format("This preset's id %s matches with a tag name.", self.id)
	end
	if auto_tags[self.id] and #GetPresetsWithTag(self.class, self.id) > 1 then
		return string.format("This preset's id %s matches with an automatic tag name.", self.id)
	end
	if next(self.conflicting_tags) then
		return string.format("Manually added tag(s) %s conflict with the automatic tags that were generated.", table.concat(self.conflicting_tags, ", "))
	end
end

function OnMsg.CompositePrepareClass(obj_class, composite_def)
	if IsKindOf(composite_def, "PresetWithTags") then
		obj_class.GetTagItems = function(self, ...)
			return composite_def:GetTagItems(...)
		end
		obj_class.GetTagsCombo = function(self, ...)
			return composite_def:GetTagsCombo(...)
		end
		obj_class.GetTagsList = function(self, ...)
			return composite_def:GetTagsList(...)
		end
	end
end

----- Tag preset (stores custom icons and colors for preset tags)
--
-- 'id'    - matches the name of the tag
-- 'group' - set to the PresetWithTags class the tag belong to

function NormalizeTagColor(color)
	local HSBMax = 1020
	return SetSaturation(SetLuminosity(color, HSBMax / 2), HSBMax / 2 + 200)
end

DefineClass.TagPreset = {
	__parents = { "Preset", },

	properties = {
		{ id = "TagColor", name = "Tag color", editor = "color", default = 0 },
		{ id = "TagIcon", name = "Tag icon", editor = "ui_image", default = "" },
	},
	NoInstances = true, -- don't add menu action to open Ged editor (it opens in another way)
}

function TagPreset:GetEditorViewPresetPrefix()
	return string.format("<image %s><color %d> ", self.TagIcon, self.TagColor)
end


----- TagPreset-related global functions

function GetDefaultTagColor(tag)
	return NormalizeTagColor(RandColor(xxhash(tag), xxhash(tag)))
end

function CreateTagPreset(class, tag, color)
	class = g_Classes[class].PresetClass or class
	local preset = TagPreset:new{
		TagColor = color and NormalizeTagColor(color) or GetDefaultTagColor(tag)
	}
	preset:SetGroup(class)
	preset:SetId(tag)
	preset:SortPresets()
	return preset
end

function GetTagPreset(class, tag, color)
	class = g_Classes[class].PresetClass or class
	local group = Presets.TagPreset[class]
	return group and group[tag]
end

function GetOrCreateTagPreset(class, tag, color)
	return GetTagPreset(class, tag, color) or CreateTagPreset(class, tag, color)
end

function RemoveDefaultTagPresets(class)
	class = g_Classes[class].PresetClass or class
	for _, preset in ripairs(Presets.TagPreset[class]) do -- preset.id == tag
		if preset.TagColor == GetDefaultTagColor(preset.id) and preset.TagIcon == "" then
			preset:OnEditorDelete() -- will mark the preset for deletion upon next save
			preset:delete()
		end
	end
end

function UpdateTagPresets(class)
	class = g_Classes[class].PresetClass or class
	if not PresetTagsByClass[class] then return end
	
	local class_tags = PresetTagsByClass[class][1]
	local presets = Presets.TagPreset[class]
	
	-- remove unused tags for this preset class
	for _, preset in ripairs(presets) do
		if not class_tags[preset.id] then
			preset:OnEditorDelete() -- will mark the preset for deletion upon next save
			preset:delete()
			ObjModified(Presets.TagPreset)
		end
	end
	
	-- create missing tags for this preset class
	for _, tag in ipairs(class_tags) do
		GetOrCreateTagPreset(class, tag)
	end
end

function OnMsg.PresetSaveStart(class)
	if class == "TagPreset" then
		for class in pairs(ClassDescendants("PresetWithTags")) do
			UpdateTagPresets(class)
			RemoveDefaultTagPresets(class) -- don't save default tag presets (delete them)
		end
	end
end

function OnMsg.PresetSave(class)
	if class == "TagPreset" then
		for class in pairs(ClassDescendants("PresetWithTags")) do
			UpdateTagPresets(class) -- restore presets removed in OnPreSave
		end
	elseif IsKindOf(g_Classes[class], "PresetWithTags") then
		TagPreset:SaveAll() -- save the TagPresets of a preset class when it is saved
	end
end
