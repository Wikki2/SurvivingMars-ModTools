----- ModItemMissionLogoPreset

local function folder_fn(obj)
	return {
		{ obj.mod.content_path, os_path = true },
	}
end

DefineModItemPreset("MissionLogoPreset", {
	properties = {
		{ category = "General", id = "image", name = T(3794, "Image"), editor = "browse", default = "", folder = folder_fn, filter = "Image files|*.png;*.tga" },
	},
	EditorName = "Mission Logo",
})

function ReloadMissionLogos()
	local logos = Presets.MissionLogoPreset and Presets.MissionLogoPreset.Default
	if logos then
		MissionParams.idMissionLogo.items = {}
		ForEachPreset("MissionLogoPreset", function(preset, group, items) items[#items + 1] = preset end, MissionParams.idMissionLogo.items)
	end
end

if config.Mods then

function ModItemMissionLogoPreset:OnEditorSetProperty(prop_id, old_value, ged)
	ReloadMissionLogos()
end

function ModItemMissionLogoPreset:TestModItem(ged)
	self:OnModLoad()
	WaitDelayedLoadEntities()
	Msg("BinAssetsLoaded")
	
	if not CurrentMap then
		ModLog("Entity testing only possible when a map is loaded")
		return
	end
	
	g_CurrentMissionParams.idMissionLogo = self.id
	local obj = PlaceBuildingIn("DroneHub", CurrentMap.slot)
	obj:SetPos(GetTerrainCursorXY(UIL.GetScreenSize()/2))
	ViewObjectRTS(obj)
end

end

DefineClass.Logo = {
	__parents = { "Object", "UIAttach" },
	flags = { cfDecal = true, cfConstructible = false, efSelectable = false, efShadow = false, efSunShadow = false },
}

function Logo:Init()
	local logos = Presets.MissionLogoPreset.Default
	local data = logos[g_CurrentMissionParams.idMissionLogo] or logos[1]
	if data then
		self:ChangeEntity(data.entity_name)
	end
end

function GetDefaultMissionSponsorLogo(sponsor_id)
	local sponsor_preset = Presets.MissionSponsorPreset and Presets.MissionSponsorPreset.Default[sponsor_id]
	if sponsor_preset and Presets.MissionLogoPreset and Presets.MissionLogoPreset.Default[sponsor_preset.default_logo] then
		return sponsor_preset.default_logo
	end
end
