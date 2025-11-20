DefineClass.DevDSForceModeDlg = {
	__parents = { "XDarkModeAwareDialog" },
}

if FirstLoad then
	DebugForceModeIdx = {}
end

DebugForceModeList = {
	["gbuffers"]     = { "NORMAL", "GEOMETRY_NORMAL", "BASE_COLOR", "COLORIZATION", "ROUGHNESS", "METALLIC", "AMBIENT_OCCLUSION", "SELF_ILLUMINATION", "SPECIAL",
	                     "DISPLACEMENT", "TRANSLUCENCY", "TANGENT_SPACE", "ENCODED_NORMAL", "DEPTH", "NONE"},

	["stencil"]      = { "STENCIL", "NONE" },

	["shading"]      = { "SUN_SHADOW", "CONTACT_SHADOW", "DIFFUSE", "ENV_DIFFUSE", "SUN_DIFFUSE",
	                     "SPECULAR", "ENV_SPECULAR","SUN_SPECULAR", "ENV_IRRAD", "BRDF", "NONE" },

	["atmosphere"]   = { "ATMOSPHERE_EXTINCTION", "ATMOSPHERE_SCATTERING", "EPIPOLAR_SAMPLES", "EPIPOLAR_DEPTH_BREAKS", "NONE" },

	["misc"]         = { "GEOMETRY_HEATMAP", "REFLECTION", "REFLECTION_ITERATIONS", "PRECISE_SELECTION_IDS",
	                     "HUE", "SATURATION", "LIGHTNESS", "LIGHNESS_NO_SHADOWS",
	                     "GTAO_GENERATED_NORMALS",
	                     "CONTACT_SHADOW_EDGE_MASK", "CONTACT_SHADOW_WAVE_INDEX", "CONTACT_SHADOW_THREAD_INDEX", "NONE" },

	["lights"]       = { "EXTERIOR", "LIGHTS", "LIGHTS_DIFFUSE", "LIGHTS_SPECULAR", "LIGHTS_SHADOW",
	                     "LIGHTS_COUNT", "LIGHTS_ATTENUATION", "LIGHTS_CLUSTER", "NONE" },

	["VFColors"]     = TypeInfo.GetByName("EVertexColorUsage"):GetEnumNames(),
}

local PostProcDebugModeHROptions = {
	EnablePostprocess = 1,
	AtmosphereEnableAerialPerspective = true,
	AtmosphereEnableSky = true,
	EnableScreenSpaceReflections = 1,
	EnableSubsurfaceScattering = 1,
	RenderLights = 1,
	RenderParticles = 1,
}

local DebugForceModeHROptions =
{
	["LIGHTS"] = { RenderLights = 1, },
	["LIGHTS_SHADOW"] = { RenderLights = 2, },
	["STENCIL"]  = { ShowStencil = 1, EnablePostprocess = 1 },
	["REFLECTION"] = { EnableScreenSpaceReflections = 1, SSRDebug = 1, RenderLights = 1, RenderTransparent = 0, AtmosphereEnableAerialPerspective = true, AtmosphereEnableSky = true, },
	["REFLECTION_ITERATIONS"] = { EnableScreenSpaceReflections = 1, SSRDebug = 2, RenderTransparent = 0, AtmosphereEnableAerialPerspective = true, AtmosphereEnableSky = true, },
	["PRECISE_SELECTION_IDS"] = { ShowPreciseSelectionIDs = 1 },
	["GEOMETRY_HEATMAP"] = { GeometryHeatmap = 1, EnablePostprocess = 1, AtmosphereEnableSky = true, RenderTransparent = 0, RenderSolidForward = 0, },
	["HUE"] = table.append({ PostProcDebugMode = "debug_hue" }, PostProcDebugModeHROptions),
	["SATURATION"] = table.append({ PostProcDebugMode = "debug_saturation" }, PostProcDebugModeHROptions),
	["LIGHTNESS"] = table.append({ PostProcDebugMode = "debug_lightness" }, PostProcDebugModeHROptions),
	["LIGHNESS_NO_SHADOWS"] = table.append({ PostProcDebugMode = "debug_lightness", Shadowmap = 0, LightShadows = 0, AmbientOcclusionType = "", }, PostProcDebugModeHROptions),
	["CONTACT_SHADOW"] = { RenderTransparent = 0, RenderSolidForward = 0, },
	["CONTACT_SHADOW_EDGE_MASK"] = { EnableContactShadows = 1, MeshDebugMode = const.MeshDebugModeContactShadow, ContactShadowDebugMode = const.ContactShadowDebugModeEdgeMask, RenderTransparent = 0, RenderSolidForward = 0, },
	["CONTACT_SHADOW_WAVE_INDEX"] = { EnableContactShadows = 1, MeshDebugMode = const.MeshDebugModeContactShadow, ContactShadowDebugMode = const.ContactShadowDebugModeThreadIndex, RenderTransparent = 0, RenderSolidForward = 0, },
	["CONTACT_SHADOW_THREAD_INDEX"] = { EnableContactShadows = 1, MeshDebugMode = const.MeshDebugModeContactShadow, ContactShadowDebugMode = const.ContactShadowDebugModeWaveIndex, RenderTransparent = 0, RenderSolidForward = 0, },
	["GTAO_GENERATED_NORMALS"] = { MeshDebugMode = const.MeshDebugModeBaseColor, AmbientOcclusionType = "XeGTAO", GTAONormals = const.GTAONormalsGenerated, GTAODebugMode = const.GTAODebugModeGeneratedNormals, RenderTransparent = 0, RenderSolidForward = 0, },
	["ATMOSPHERE_EXTINCTION"] = { AtmosphereDebugMode = const.AtmosphereDebugModeExtinction, AtmosphereEnableAerialPerspective = true, AtmosphereEnableSky = true, RenderTransparent = 0, RenderSolidForward = 0, },
	["ATMOSPHERE_SCATTERING"] = { AtmosphereDebugMode = const.AtmosphereDebugModeScattering, AtmosphereEnableAerialPerspective = true, AtmosphereEnableSky = true, RenderTransparent = 0, RenderSolidForward = 0, },
	["EPIPOLAR_SAMPLES"] = { AtmosphereDebugMode = const.AtmosphereDebugModeVisualizeEpipolarSamples, AtmosphereEnableAerialPerspective = true, AtmosphereEnableSky = true, RenderTransparent = 0, RenderSolidForward = 0, },
	["EPIPOLAR_DEPTH_BREAKS"] = { AtmosphereDebugMode = const.AtmosphereDebugModeVisualizeDepthBreaks, AtmosphereEnableAerialPerspective = true, AtmosphereEnableSky = true, RenderTransparent = 0, RenderSolidForward = 0, },
}

do
	local vcu = TypeInfo.CreateValue("EVertexColorUsage")
	for _,n in ipairs(DebugForceModeList.VFColors) do
		vcu:set(n)
		DebugForceModeHROptions[n] = { MeshDebugMode = const.MeshDebugModeVFColor, MeshDebugParam0 = vcu:enum_value()}
	end
end

DebugForceModeHROptions["LIGHTS_DIFFUSE"] = DebugForceModeHROptions["LIGHTS"]
DebugForceModeHROptions["LIGHTS_SPECULAR"] = DebugForceModeHROptions["LIGHTS"]
DebugForceModeHROptions["LIGHTS_ATTENUATION"] = DebugForceModeHROptions["LIGHTS"]
DebugForceModeHROptions["LIGHTS_COUNT"] = DebugForceModeHROptions["LIGHTS_SHADOW"]

local DebugForceModeLegends =
{
	["SUN_SHADOW"] = {
		{ text = "Cascade 0", color = const.clrRed },
		{ text = "Cascade 1", color = const.clrGreen },
		{ text = "Cascade 2", color = const.clrBlue },
		{ text = "Cascade 3", color = const.clrYellow },
	},
	["EXTERIOR"] = {
		{ text = "Interior", color = const.clrGreen },
		{ text = "Exterior", color = const.clrRed },
	},
	["GEOMETRY_HEATMAP"] = {},
}

local function SetupGeometryHeatmapLegend()
	local legend = DebugForceModeLegends["GEOMETRY_HEATMAP"]
	legend[1] = { text = "Low", color = const.clrGray }
	legend[2] = { text = "Medium", color = hr.GeometryHeatmapColorMin }
	legend[3] = { text = "High", color = hr.GeometryHeatmapColorMax }
	
	local legend_dialog = GetDialog("EditorLegend")
	if legend_dialog and legend_dialog.context == legend then
		OpenLegendDialog(legend)
	end
end

OnMsg.DataLoaded = SetupGeometryHeatmapLegend
OnMsg.Autorun = SetupGeometryHeatmapLegend

function OnMsg.ObjModified(obj)
	if IsKindOf(obj, "CommonPersistedRenderVars") then
		SetupGeometryHeatmapLegend()
	end
end

function DevDSForceModeDlg:Init()
	XText:new({
		Id = "idText",
		Margins = box(100, 80, 0, 0),
		TextStyle= "GizmoText",
		HandleMouse = false,
	}, self)
	if self.context.transparency then
		local transparency = XWindow:new({
			Id = "idTransparencyControls",
			Margins = box(0, 0, 0, 100),
			MinWidth = 400,
			MaxWidth = 400,
			HAlign = "center",
			VAlign = "bottom",
			Background = const.clrBlack,
			BorderWidth = 3,
		}, self)
		XScrollBar:new({
			Id = "idScroll",
			Dock = "bottom",
			Scroll = hr.MeshDebugParam0,
			Margins = box(5, 5, 5, 5),
			Max = 200,
			MinHeight = 20,
			MinThumbSize = 20,
			Horizontal = true,
			BorderWidth = 1,
			ScrollTo = function (self, current)
				local result = XScrollBar.ScrollTo(self, current)
				if result then
					hr.MeshDebugParam0 = self.Scroll
				end
				return result
			end,
		}, transparency)
		XText:new({
			HAlign = "center",
			Padding = box(0, 0, 2, 0),
			Text = "Transparency",
		}, transparency)
	end
	self.idText:SetText(self.context.text or "")
end

function DevDSForceModeDlg:Done()
	CloseLegendDialog()
	table.restore(hr, "ForceModeSpecific")
	table.restore(hr, "ForceMode")
	RecreateRenderObjects()
end

function OpenDevDSForceModeDlg(mode)
	CloseDialog("DevDSForceModeDlg")
	
	-- Convert from snake case to camel case FOO_BAR -> FooBar
	local mode_name = mode or ""
	local mode_name_words = mode_name:split('_')
	table.imap_inplace(mode_name_words, function(token)
		return token:lower():gsub("^.", string.upper)
	end)
	mode_name = "MeshDebugMode" .. table.concat(mode_name_words)

	table.change(hr, "ForceMode", { 
		EnablePostprocess = 0,
		AtmosphereEnableAerialPerspective = false,
		AtmosphereEnableSky = false,
		NightSkyStarsEnable = 0,
		NightSkyGalaxyEnable = 0,
		EnableScreenSpaceReflections = 0,
		EnableSubsurfaceScattering = 0,
		ResolutionUpscale = "none",
		RenderLights = 2,
		RenderParticles = 0,
		RenderPostLighting = 0,
		RenderSolidPostLighting = 0,
		ShowStencil = 0,
		ShowRT = "",
		ShowRTEnable = 0,
		MeshDebugMode = const[mode_name] or const.MeshDebugModeInvalid,
	})
	
	local force_mode_hr_options = DebugForceModeHROptions[mode] or empty_table
	table.change(hr, "ForceModeSpecific", force_mode_hr_options)
	RecreateRenderObjects()
	
	local context = { text = mode }
	context.transparency = const[mode_name] and
		force_mode_hr_options.RenderTransparent ~= 0 and
		force_mode_hr_options.RenderSolidForward ~= 0
	OpenDialog("DevDSForceModeDlg", terminal.desktop, context)
	
	if DebugForceModeLegends[mode] then
		OpenLegendDialog(DebugForceModeLegends[mode])
	end
end

function ToggleDebugForceMode(debug_type)
	if not debug_type then
		CloseDialog("DevDSForceModeDlg")
		return
	end
	local modes = DebugForceModeList[debug_type]
	local prev_dialog = GetDialog("DevDSForceModeDlg")
	if not prev_dialog then
		hr.MeshDebugParam0 = 100
	end
	local current_mode = DebugForceModeIdx and DebugForceModeIdx[debug_type] or 1 
	local index = ((current_mode - 1) % #modes) + 1 + (prev_dialog and 1 or 0)
	DebugForceModeIdx[debug_type] = index
	if index ~= #modes + 1 then
		OpenDevDSForceModeDlg(modes[index])
	else
		CloseDialog("DevDSForceModeDlg")
	end
	PP_Rebuild()
	RecreateRenderObjects()
end