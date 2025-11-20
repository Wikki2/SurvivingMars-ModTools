if not config.Mods then return end

local function folder_fn(obj)
	return obj.mod.content_path
end

-- Note: PhotoFilter mods are now deprecated.
DefineModItemPreset("PhotoFilterPreset", {
	properties = {
		{ category = "General", id = "filename",  name = T(3439, "Shader Filename"), editor = "browse", os_path = true, filter = "FX files|*.fx",     default = "", folder = folder_fn },
		{ category = "General", id = "texture1", name = T(3441, "Texture1"),         editor = "browse", os_path = true, filter = "Image files|*.tga", default = "", folder = folder_fn },
		{ category = "General", id = "texture2", name = T(3443, "Texture2"),         editor = "browse", os_path = true, filter = "Image files|*.tga", default = "", folder = folder_fn },
	},
	EditorMenubarName = "",
	EditorName = "",
})

function ModItemPhotoFilterPreset:TestModItem(ged)
	local desc = self:GetShaderDescriptor()
	
	if not g_PhotoFilter or g_PhotoFilter.shader ~= desc.shader_name or g_PhotoFilter.pass ~= desc.shader_pass then
		self:OnModLoad()
		g_PhotoFilter = desc
	else
		g_PhotoFilter = false
	end
	PP_Rebuild()
end
