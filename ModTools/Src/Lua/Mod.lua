if not config.Mods then return end

ModEditorMapName = "Mod"

--Allowed tags (display_name is not translated)
PredefinedModTags = {
	{ id = "TagCommanderProfiles", display_name = "Commander Profile" },
	{ id = "TagMissionSponsors",   display_name = "Mission Sponsors" },
	{ id = "TagColonyLogos",       display_name = "Colony Logos" },
	{ id = "TagGameplay",          display_name = "Gameplay" },
	{ id = "TagBuildings",         display_name = "Buildings" },
	{ id = "TagResearch",          display_name = "Research" },
	{ id = "TagCrops",             display_name = "Crops" },
	{ id = "TagTraits",            display_name = "Traits" },
	{ id = "TagRadio",             display_name = "Radio" },
	{ id = "TagLightmodels",       display_name = "Lightmodels" },
	{ id = "TagTranslations",      display_name = "Translations" },
	{ id = "TagCosmetics",         display_name = "Cosmetics" },
	{ id = "TagInterface",         display_name = "Interface" },
	{ id = "TagTools",             display_name = "Tools" },
	{ id = "TagOther",             display_name = "Other" },
	{ id = "TagTerraforming",      display_name = "Terraforming" },
	{ id = "TagLandscaping",       display_name = "Landscaping" },
	{ id = "TagVegetation",        display_name = "Vegetation" },
	{ id = "TagFaction",		   display_name = "Faction" },
	{ id = "TagLaw",               display_name = "Law" },
}

PredefinedModTagsByName = { }
for i,tag in ipairs(PredefinedModTags) do
	PredefinedModTagsByName[tag.display_name] = tag
end

function OnMsg.ClassesGenerate(classdefs)
	local mod = classdefs["ModDef"]
	local properties = mod.properties
	
	for i,tag in ipairs(PredefinedModTags) do
		local prop_meta = { category = "Tags", id = tag.id, name = Untranslated(tag.display_name), editor = "bool", default = false }
		table.insert(properties, prop_meta)
	end
end

function ModDef:GetTags()
	local tags_used = { }
	for i,tag in ipairs(PredefinedModTags) do
		if self[tag.id] then
			table.insert(tags_used, tag.display_name)
		end
	end
	
	return tags_used
end

--Backward compatibility with mods that use old tags system
local function ParseOldTags(tags_str)
	local tags = { }
	for tag in tags_str:gmatch("([^,; ]+)[,; ]?") do
		tag = tag:match("^%s*(.-)%s*$")
		tag = tag:gsub("%s+", " ")
		if not tags[tag] then
			tags[#tags + 1] = tag
			tags[tag] = true
		end
	end
	return tags
end

function OnMsg.ModDefsLoaded()
	local lowercase_tags = { }
	for i, tag in ipairs(PredefinedModTags) do
		lowercase_tags[string.lower(tag.id)] = tag.id
	end
	
	for i,mod in ipairs(ModsList) do
		local tags = ParseOldTags(mod.tags)
		for j,tag in ipairs(tags) do
			local member_id = lowercase_tags["tag" .. string.lower(tag)]
			if member_id then
				mod[member_id] = true
			end
		end
	end
end

function OnMsg.GatherTestableModItemClasses(classes)
	classes[#classes + 1] = "ModItemMissionSponsorPreset"
	classes[#classes + 1] = "ModItemCommanderProfilePreset"
end

function OnMsg.CurrentlyEditedModItemsChosen(chosen_items, all_items)
	local sponsor = chosen_items["ModItemMissionSponsorPreset"]
	local any_sponsor = next(all_items["ModItemMissionSponsorPreset"] or empty_table)
	if sponsor then
		g_CurrentMissionParams.idMissionSponsor = sponsor.id
		ModLog("Using the %s Sponsor Mod Item", TDevModeGetEnglishText(sponsor.display_name))
	elseif any_sponsor then
		ModLog("Cannot determine Sponsor Mod Item. More than one Sponsor Mod Items are active.")
	end
	
	local commander = chosen_items["ModItemCommanderProfilePreset"]
	local any_commander = next(all_items["ModItemCommanderProfilePreset"] or empty_table)
	if commander then
		g_CurrentMissionParams.idCommanderProfile = commander.id
		ModLog("Using the %s Commander Profile Mod Item", TDefModeGetEnglishText(commander.display_name))
	elseif any_commander then
		ModLog("Cannot determine Commander Profile Mod Item. More than one Commander Profile Mod Items are active.")
	end
end

function OnMsg.VerifyModItemEntity(moditem, entity, ged)
	if not IsKindOf(moditem, "ModItemBuildingTemplate") then return end
	
	ModLog("Checking validity of building entity %s used in building %s.", entity, moditem.id)
	local any_errors
	
	local required_surfaces = { "HexShape", "Selection", "Collision" }
	for i,surf in ipairs(required_surfaces) do
		if not HasAllSurfaces(entity, EntitySurfaces[surf]) then
			ModLog("Entity %s used in building %s must have a %s surface.", entity, moditem.id, surf)
			any_errors = true
		end
	end
	
	local optional_surfaces = { "Walk" }
	for i,surf in ipairs(optional_surfaces) do
		if not HasAllSurfaces(entity, EntitySurfaces[surf]) then
			ModLog("Entity %s used in building %s may have a %s surface.", entity, moditem.id, surf)
		end
	end
	
	local required_spots = { "Top", "Workdrone" }
	for i,spot in ipairs(required_spots) do
		local first, last = GetSpotRange(entity, 0, spot)
		if first == -1 then
			ModLog("Entity %s used in building %s must have at least one %s spot.", entity, moditem.id, spot)
			any_errors = true
		end
	end
	
	local optional_spots = { "Tube", "Lifesupportgrid", "Autolight", "Door" }
	for i,spot in ipairs(optional_spots) do
		local first, last = GetSpotRange(entity, 0, spot)
		if first == -1 then
			ModLog("Entity %s used in building %s may have at %s spots.", entity, moditem.id, spot)
		end
	end
	
	local hex_spots = { ["Tube"] = "inside", ["Lifesupportgrid"] = "outside" }
	local misalligned_spots_list = { }
	local misplaced_inside_spots_list = { }
	local misplaced_outside_spots_list = { }
	local shape = GetEntityOutlineShape(entity)
	for spot,kind in pairs(hex_spots) do
		local first, last = GetSpotRange(entity, 0, spot)
		if first ~= -1 then
			for i=first,last do
				local pos = GetEntitySpotPos(entity, i)
				local center = HexGetNearestCenter(pos)
				if pos ~= center then
					misalligned_spots_list[spot] = true
				end
				local hex = point(WorldToHex(center))
				if table.find(shape, hex) then
					if kind == "outside" then
						misplaced_outside_spots_list[spot] = true
					end
				elseif kind == "inside" then
					misplaced_inside_spots_list[spot] = true
				end
			end
		end
	end
	if next(misalligned_spots_list) then
		for spot in pairs(misalligned_spots_list) do
			ModLog("Entity %s used in %s must have all its %s spots in the centers of respective hexes.", entity, moditem.id, spot)
		end
	end
	if next(misplaced_outside_spots_list) then
		for spot in pairs(misplaced_outside_spots_list) do
			ModLog("Entity %s used in %s must have all its %s spots outside the building hex shape.", entity, moditem.id, spot)
		end
	end
	if next(misplaced_inside_spots_list) then
		for spot in pairs(misplaced_inside_spots_list) do
			ModLog("Entity %s used in %s must have all its %s spots inside the building hex shape.", entity, moditem.id, spot)
		end
	end
	
	if not any_errors then
		ModLog("Entity %s used in %s is valid.", entity, moditem.id)
	else
		ModLog("Entity %s used in %s is invalid.", entity, moditem.id)
	end
end

----

-- compatibility
DefineClass.ModItemActionFXDecal = {
	__parents = { "ModItemActionFXObject" },
	properties = {
		{ id = "Decal1", category = "Decal", default = "", editor = "text", no_edit = true },
		{ id = "Decal2", category = "Decal", default = "", editor = "text", no_edit = true },
		{ id = "Decal3", category = "Decal", default = "", editor = "text", no_edit = true },
		{ id = "Decal4", category = "Decal", default = "", editor = "text", no_edit = true },
	},
	EditorName = "Decal",
	EditorSubmenu = false,
	NoModInstances = true,
}

function ModItemActionFXDecal:PostLoad()
	self:SetObject(self.Decal1)
	self.Object2 = self.Decal2
	self.Object3 = self.Decal3
	self.Object4 = self.Decal4
end

UndefineClass("ModItemBiome")
UndefineClass("ModItemMapPatch")
UndefineClass("ModItemMapDataPreset")
UndefineClass("ModItemSetpiecePrg")
UndefineClass("ModItemRegionDef")
UndefineClass("ModItemXTemplate")
UndefineClass("ModItemGameDifficultyDef")
UndefineClass("ModItemActionFXWindMod")