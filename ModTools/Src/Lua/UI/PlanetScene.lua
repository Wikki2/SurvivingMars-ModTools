local PlanetPosition = point(0, 0, 300 * guim)
local PlanetCameras = 
{
	["PlanetNone"] = { point(0, 3398, PlanetPosition:z()), point(-700, 0, PlanetPosition:z() - 1 * guim) },
	["PlanetMars"] = { point(0, 3398, PlanetPosition:z() - 1 * guim), point(-700, 0, PlanetPosition:z() +1 * guim) },
	["PlanetMarsCloseup"] = { point(-521, 1645, PlanetPosition:z() + 3 * guim), point(-893, 1060, PlanetPosition:z() + 453 * guic) },
	["PlanetEarth"] = { point(-334, 2536, PlanetPosition:z() + 126 * guic), point(-472, 2056, PlanetPosition:z() + 114 * guic) },
	["PlanetEarthCloseup"] = { point(-571, 1545, PlanetPosition:z() + 4 * guim),point(-683, 1060, PlanetPosition:z() + 353 * guic) },
}

local planet_mars_longitude_offset = -90 * 60
local planet_mars_rotation_speed = 50
local planet_earth_rotation_speed = 250
local planet_earth_close_rotation_speed = 250

GameVar("PlanetScene", false)
GameVar("PlanetCamera", false)
if FirstLoad then
	PlanetThread = false
end
GameVar("PlanetStack", false)

function SetPlanetCamera(planet, state)
	state = state or "open"
	planet = planet or false
	if planet then
		PlanetStack = PlanetStack or {}
		table.remove_value(PlanetStack, planet)
		if state == "open" then
			table.insert(PlanetStack, planet)
		end
		planet = PlanetStack[#PlanetStack] or false
	end
	if not planet then
		PlanetStack = false
	end
	local old_planet = PlanetScene or false
	if planet == old_planet then
		return
	end
	PlanetScene = planet
	PlacePlanet(CurrentMap, planet)
	return CreateRealTimeThread(function()
		if IsValidThread(CameraTransitionThread) then
			WaitMsg("CameraTransitionEnd")
		end
		while IsValidThread(PlanetThread) do
			WaitMsg(PlanetThread)
		end
		PlanetThread = CurrentThread()
		if old_planet then
			WaitNextFrame(1)
			HexGridRestore()
			table.restore(hr, "PlanetCamera")
			WaitNextFrame(2)
			RecreateRenderObjects()
			if PlanetCamera then
				SetCamera(unpack_params(PlanetCamera))
			end
			SetLightmodelOverride(CurrentMap, 1, false)
			WaitNextFrame(1)
		end
		if planet then
			PlanetCamera = { GetCamera() }
			WaitNextFrame(1)
			SetLightmodelOverride(CurrentMap, 1, planet)
			WaitNextFrame(2)
			HexGridActivate(false)
			table.change(hr, "PlanetCamera", { 
				RenderTerrain = 0,
				RenderOverlayGrid = 0,
				RenderMirage = 0,
				FarZ = 700000,
				NearZ = 100,
				AnimUpdateF_Enabled = 0,
				EnableDarknessReveal = 0,
			})
			cameraMax.Activate(1)
			cameraMax.SetCamera(unpack_params(PlanetCameras[planet]))
			camera.SetAutoFovX(1, 0, 70*60, 16, 9, 170*60, 7, 1)
			WaitNextFrame(1)
			DestroyAllRenderObjs()
		end
		WaitNextFrame(2)
		if next(s_CameraLockReasons) == nil then
			engineUnlockCamera(1)
		end
		Msg(CurrentThread())
		Msg("PlanetCameraSet")
	end)
end

function WaitPlanetCamera(planet, state)
	local thread = SetPlanetCamera(planet, state)
	if thread then
		WaitMsg(thread)
	end
end

function ClosePlanetCamera(planet)
	SetPlanetCamera(planet, "close")
end

GameVar("PlanetObj", false)
GameVar("PlanetRotationObj", false)
GameVar("PlanetBackground", false)
GameVar("PlanetRocket", false)

--- Armstrong DLC stub.


local RocketOffsets = {
	ZeusRocket = point(0, -20*guic, 0),
	LanderRocket = point(0, -50*guic, 0),
}

GameVar("PlanetMaxWaterLevel", function()
	local lower_bound = 300
	return lower_bound + AsyncRand(1000 - lower_bound)
end)

local function CleanupPlanet()	
	if IsValid(PlanetObj) then
		DoneObject(PlanetObj)
	end
	PlanetObj = false

	if IsValid(PlanetRotationObj) then
		DoneObject(PlanetRotationObj)
	end
	PlanetRotationObj = false
	
	if IsValid(PlanetBackground) then
		DoneObject(PlanetBackground)
	end
	PlanetBackground = false
	
	if IsValid(PlanetRocket) then
		PlayFX("Thrusters", "end", PlanetRocket)
		DoneObject(PlanetRocket)
	end
	PlanetRocket = false

	Msg("PlanetDestroyed")
end

function PlacePlanetRocket(map, rocket_class)
	local clsdef = g_Classes[rocket_class]
	local rocket_entity = GetMissionSponsor():GetDefaultRocketSkin() or (clsdef.entity) or "Rocket"
	assert(IsValidEntity(rocket_entity))
	local rocket_obj = PlaceObject("Rocket", nil, map)
	rocket_obj:ClearEnumFlags(const.efCollision + const.efApplyToGrids)
	rocket_obj:SetHeat(255)
	rocket_obj:ChangeEntity(rocket_entity)
	g_CurrentCCS = UICity and g_CurrentCCS or ColonyColorSchemes[GetMissionSponsor().colony_color_scheme or "default"]
	local palette = GetAdjustedRocketPalette(rocket_obj:GetEntity() or "Rocket", clsdef.rocket_palette, GetCurrentColonyColorScheme())
	SetObjectPaletteRecursive(rocket_obj, DecodePalette(palette))
	rocket_obj:SetState("inSpace")
	rocket_obj:DestroyAttaches()
	AutoAttachObjects(rocket_obj)
	rocket_obj:SetScale(1)
	rocket_obj:SetGameFlags(const.gofAlwaysRenderable | const.gofRealTimeAnim)
	rocket_obj:SetAxis(point(973, 1217, 3787))
	rocket_obj:SetAngle(-2863)
	rocket_obj:SetPos(point(-563, 1399, PlanetPosition:z() + 368 * guic) + (RocketOffsets[rocket_entity] or point30))
	local light = PlaceObject("PointLight", nil, map)
	light:SetAttenuationRadius(10938)
	light:SetIntensity(5)
	light:SetColor(RGB(200,203, 225))
	rocket_obj:Attach(light)
	light:SetAttachOffset(point(0,40000, 0))
	PlayFX("Thrusters", "start", rocket_obj)
	return rocket_obj
end

function CreatePlanetBackground(map)
	local fullscreen_triangle = {
		{ name = "pos",
			format = const.fmt_float32_c3,
			values = {
				 -1.0, -1.0, 1.0,
				  3.0, -1.0, 1.0,
				 -1.0,  3.0, 1.0,
			},
		},
		indices = {
			0, 1, 2,
		},
	}
	local background = ProcRenderable:new({
		Material = ProcMaterial:new(nil, "planet_background", "depth_test"),
		Mesh = ProcMesh:new(nil, fullscreen_triangle),
	}, map, nil)
	
	
	local mist_resource_id = ResourceManager.GetResourceID("UI/Icons/Research/rm_mist.tga")
	local mist_resource = ResourceManager.GetResource(mist_resource_id)
	background.Material:SetUniform("MistTexture", mist_resource)
	
	background:UpdateRenderData()
	
	return background
end

local function CreatePlanetSubMesh(map, mesh, mtl)
	local meshID = ResourceManager.GetResourceID(mesh)
	local mesh_resource = ResourceManager.GetResource( meshID, true )

	local materialID = ResourceManager.GetResourceID(mtl)
	local mat = ResourceManager.GetResource( materialID , true )
	local base_color_map = mat:GetMap(const.mapBaseColor)
	local normal_map = mat:GetMap(const.mapNormal)
	local rm_map = mat:GetMap(const.mapRM)
	local si_map = mat:GetMap(const.mapSI)
	local special_map = mat:GetMap(const.mapSpecial)
	
	local mat_ref = mat:AsAnyRef()
	local blend_type = mat_ref:get("BlendType")
	mat:ReleaseRef()
	
	local shader = "planet"
	if special_map:HasObject() then
		assert(blend_type == "blendNone")
		shader = "planet_terraform"
	elseif blend_type ~= "blendNone" then
		shader = "planet_clouds"
	end

	local mesh = ProcRenderable:new({
		Material = ProcMaterial:new(nil, shader, true),
		Mesh = mesh_resource,
	}, map, nil)

	mesh.Material:SetUniform("BaseColorMap", base_color_map)
	mesh.Material:SetUniform("RMMap", rm_map)
	mesh.Material:SetUniform("NormalMap", normal_map)
	mesh.Material:SetUniform("SIMap", si_map)
	mesh.Material:SetUniform("HeightMap", special_map)

	mesh.Material:SetUniform("PlanetWater", 0.0)
	mesh.Material:SetUniform("PlanetVegetation", 0.0)
	mesh.Material:SetUniform("PlanetTemperature", 0.0)
	mesh.Material:SetUniform("PlanetAtmosphere", 0.0)
	mesh:UpdateRenderData()

	return mesh
end

DefineClass.PlanetObject = {
	__parents = { "Object" },
	planet_entity = false,
}

function PlanetObject:GetBSphere()
	local center, radius = GetEntityBSphere(self.planet_entity)
	return self:GetPos() + center, radius
end

function PlacePlanet(map, scene)
	CleanupPlanet()
	if not scene then
		return
	end

	local planets = {
		["PlanetNone"] = false,
		["PlanetMars"] = "PlanetMars",
		["PlanetMarsCloseup"] = "PlanetMars",
		["PlanetEarth"] = "PlanetEarth",
		["PlanetEarthCloseup"] = "PlanetEarth",
	}

	local planet_entity = planets[scene]
	if not planet_entity then return end

	PlanetBackground = CreatePlanetBackground(map)
	map.g_CameraObj:Attach(PlanetBackground)

	local planet_obj = PlaceObject("PlanetObject", { planet_entity = planet_entity }, map)	
	local planet_entity_mesh_data = GetStateLODMeshData(planet_entity, EntityStates.idle, 0)
	for _, sub_mesh in ipairs(planet_entity_mesh_data) do
		local planet_renderable = CreatePlanetSubMesh(planet_obj, sub_mesh.mesh, sub_mesh.material)
		planet_obj:Attach(planet_renderable)
		
		local planet_material = planet_renderable.Material
		local shader_name = planet_material:GetShaderName()
		local shader = ProceduralMeshShaders[shader_name]
		if shader and table.find(shader.defines, "TERRAFORM") then
			planet_material:SetUniform("PlanetWater", MulDivRound(PlanetMaxWaterLevel, GetTerraformParamPct("Water"), 1000) / 100.0)
			planet_material:SetUniform("PlanetVegetation", GetTerraformParamPct("Vegetation") / 100.0)
			planet_material:SetUniform("PlanetTemperature", GetTerraformParamPct("Temperature") / 100.0)
			planet_material:SetUniform("PlanetAtmosphere", GetTerraformParamPct("Atmosphere") / 100.0)
			
			local coordinates = {}
			local scale = 3.14159 / 180.0
			for _, value in ipairs(MarsScreenLandingSpots) do
				if value.add_hr_info_onplace then
					coordinates[#coordinates + 1] = value.longitude * scale
					coordinates[#coordinates + 1] = value.latitude * scale + 90 * scale
				end
			end
				
			planet_material:SetUniform("PlanetCoords0", vec4f(
				coordinates[1] or 0.0, coordinates[2] or 0.0, coordinates[3] or 0.0, coordinates[4] or 0.0
			))
			planet_material:SetUniform("PlanetCoords1", vec4f(
				coordinates[5] or 0.0, coordinates[6] or 0.0, coordinates[7] or 0.0, coordinates[8] or 0.0
			))
			
			planet_renderable:UpdateRenderData()
		end
	end

	local rotation_obj = PlaceObject("PlanetDummy", nil, planet_obj)
	rotation_obj:SetPos(PlanetPosition)
	
	local rocket_obj = false
	if planet_entity == "PlanetMars" then
		rotation_obj:SetState("idle")
		rotation_obj:SetAnimSpeed(1, planet_mars_rotation_speed)

		-- TODO: Make an actual atmoshpere entity and update the material(blending mode, transparency)
		local atmosphere = PlaceObject("PlanetClouds", nil, planet_obj)
		rotation_obj:Attach(atmosphere, rotation_obj:GetSpotBeginIndex("Planet"))
		atmosphere:SetScale(101)
		atmosphere:SetOpacity(GetTerraformParamPct("Atmosphere"))

		if scene == "PlanetMarsCloseup" then
			rocket_obj = PlacePlanetRocket(map, "LanderRocket")
		end
	elseif planet_entity == "PlanetEarth" then
		rotation_obj:SetState("idleSlow")
		rotation_obj:SetAxis(point(-1361, 1113, 3700))
		rotation_obj:SetAngle(5018)
		local mode = g_LaunchMode
		if scene == "PlanetEarthCloseup" and mode ~= "elevator" then
			rocket_obj = PlacePlanetRocket(map, GetRocketClass())
			rotation_obj:SetAnimSpeed(1, planet_earth_close_rotation_speed)
		else
			rotation_obj:SetAnimSpeed(1, planet_earth_rotation_speed)
		end
	else
		assert(false, "Unknown planet entity")
	end
	rotation_obj:SetGameFlags(const.gofAlwaysRenderable | const.gofRealTimeAnim)
	rotation_obj:Attach(planet_obj, rotation_obj:GetSpotBeginIndex("Planet"))
	planet_obj:SetHeat(255)
	PlanetObj = planet_obj
	PlanetRotationObj = rotation_obj
	PlanetRocket = rocket_obj
end

function RoundCoordToFullDegrees(coord)
	local remainder = coord % 60
	remainder = remainder >= 30 and remainder - 60 or remainder
	return coord - remainder
end

function GetPlanetSceneLongtitudeOffset()
	return planet_mars_longitude_offset
end

function GetPlanetSceneLongtitude(long)
	local long_temp = long - planet_mars_longitude_offset
	return long_temp >= 0 and long_temp or long_temp + 360 * 60
end

function PlanetGetClickCoords(click_pos)
	if not click_pos then 
		return false
	end
	local duration = GetAnimDuration(PlanetRotationObj:GetEntity(), EntityStates["idle"])
	local planet_angle = 360*60 - MulDivRound(PlanetRotationObj:GetAnimPhase(1), 360 * 60, duration)
	local planet_pos, planet_radius = PlanetObj:GetBSphere()
	local ok, lat_org, long_org = ScreenToPlanet(click_pos, planet_pos, planet_radius)
	if not ok then
		return false
	end
	-- planet_rot is 0..360, planet_offset is -90, 
	-- lat -> -70 .. +70 (dep on click and fov) as we rotate the planet
	local lat = lat_org
	local long = long_org
	long = planet_angle + planet_mars_longitude_offset + long
	if long < 0 then
		long = 360 *60 + long
	end	
	if long > 180*60 then
		long = long - 360 * 60
	end
	lat = lat - 90*60
	
	--restrict coordinates to full degrees
	lat = RoundCoordToFullDegrees(lat)
	long = RoundCoordToFullDegrees(long)
	
	lat = Clamp(lat, -70*60, 70*60)
	
	-- longitude is -180*60..180*60 W/E
	-- latitude  is -90*60..90*60 N/S
	return lat, long, lat_org, long_org
end

function SavegameFixups.RemovePlanetSceneWithoutIfNoPlanetDialogIsOpened()
	if PlanetScene then
		for _, dlg_id in ipairs({"EarthPlanet", "EarthPlanetCloseup", "MarsPlanet", "MarsPlanetCloseup", "SpaceLayer"}) do
			if GetDialog(dlg_id) then
				return
			end
		end
	end

	PlanetScene = false
	PlanetStack = false
	PlanetCamera = false
end