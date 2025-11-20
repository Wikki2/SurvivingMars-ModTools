if FirstLoad then
	HexGridParams = {
		Render = false,
		Radius = 100 * guim,
		NearestHexCenter = point(0, 0, 0),
		
		GlowColor = RGBA( 0, 128, 176, 200),
		SolidColor = RGBA(224, 240, 240, 160),
		
		Obj = false,
	}
end	

local TmpVec4f = vec4f()
local function CreateHexGridProcRenderable(map)
	map = map or CurrentMap
	local mesh_obj = PlaceObject("ProcRenderable", {
		Material = ProcMaterial:new(nil, "hex_grid", true),
	}, map, const.cofComponentColorizationMaterial)
	mesh_obj:Setsort_priority(-128)
	local mat = mesh_obj.Material
	mat:SetUniform("GlowColor", TmpVec4f:set_values(GetRGBA(HexGridParams.GlowColor)):set_div(255.0))
	mat:SetUniform("SolidColor", TmpVec4f:set_values(GetRGBA(HexGridParams.SolidColor)):set_div(255.0))
	local radius = HexGridParams.Radius * inv_guim
	mat:SetUniform("Radius", radius)

	local vl = TypeInfo.CreateValue("VertexLayout")
	vl:resize("attributes", 1)
	vl:set("attributes", 1, "name", "pos")
	vl:set("attributes", 1, "format", const.fmt_float32_c3)
	VertexLayoutRecalc(vl)
	local geom = TypeInfo.CreateValue("GeomData")
	geom:set("vertexLayout", VertexLayoutRegister(vl))
	
	local box = box3f(vec3f(-radius), vec3f(radius))
	local geom = GetObbGeomData(obb3f(box), nil, nil, geom)
	mesh_obj.Mesh = ProcMesh:new(nil, geom)
	mesh_obj:UpdateRenderData()
	
	return mesh_obj
end

local function IsCompatibleHexGridObj()
	local objRadius = HexGridParams.Obj.Material:GetUniform("Radius")
	local radius = HexGridParams.Radius * inv_guim
	return math.abs(objRadius - radius) < 0.0001
end

local function UpdateHexGridObj()
	if HexGridParams.Obj and (not HexGridParams.Render or not IsCompatibleHexGridObj()) then
		HexGridParams.Obj:delete()
		HexGridParams.Obj = false
	end

	if HexGridParams.Render then
		if not HexGridParams.Obj then
			HexGridParams.Obj = CreateHexGridProcRenderable()
		end
		HexGridParams.Obj:SetPos(HexGridParams.NearestHexCenter)
	end
end

function HexGridActivate(active, radius)
	table.change(HexGridParams, "HexGrid", { Render = active, Radius = radius })
	UpdateHexGridObj()
end

function HexGridSetNearestHexCenter(x, y, z)
	if x ~= nil then
		HexGridParams.NearestHexCenter:InplaceSetX(x)
	end
	if y ~= nil then
		HexGridParams.NearestHexCenter:InplaceSetY(y)
	end
	if z ~= nil then
		HexGridParams.NearestHexCenter:InplaceSetZ(z)
	end
	UpdateHexGridObj()
end

function HexGridRestore()
	table.restore(HexGridParams, "HexGrid")
	UpdateHexGridObj()
end

function TestHexGrid()
	CreateRealTimeThread(function()
		HexGridActivate(true, 130*guim)
		while not terminal.IsKeyPressed(const.vkRbutton) do
			HexGridSetNearestHexCenter(GetTerrainCursor():xyz())
			Sleep(1)
		end
		HexGridRestore()
	end)
end