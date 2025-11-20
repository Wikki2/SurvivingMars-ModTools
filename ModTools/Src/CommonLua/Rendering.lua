-- TO REMOVE
function TestGeom()
	local vl = TypeInfo.CreateValue("VertexLayout")
	vl:set({
		id="kekek",
		attributes={
			{name="pos", format=const.fmt_float32_c3},
			{name="tc1", format=const.fmt_float32_c2},
		}
	})
	VertexLayoutRecalc(vl)
	local vr = VertexLayoutRegister(vl)
	local geom = TypeInfo.CreateValue("GeomData")
	geom:set("vertexLayout", vr)

	geom:call("SetNumVertices", 15)

	local pos = geom:call("GetVertexAttrRef", 0, "pos")
	local tc = geom:call("GetVertexAttrRef", 0, "tc1")
	local stride = geom("vertexLayout", "streams", 1, "stride")
	local numVerts = geom("numVertices")
	local vpos = vec3f()
	local vtc = vec2f()
	for i = 0,numVerts-1 do
		vpos:set_values(i+0, i+1, i+2)
		pos:set(vpos)

		--vtc:set_values((i+0.0)/numVerts, (i+1.0)/numVerts)
		--tc:set(vtc)
		tc:set("x", (i+0.0)/numVerts)
		tc:set("y", (i+1.0)/numVerts)
		
		pos:set_offset_by(stride, true)
		tc:set_offset_by(stride, true)
	end
	
	geom:resize("indices", 15)
	local numInds = geom:size("indices")
	for i = 1, numInds do
		geom:set("indices", i-1, (i+4) % numInds)
	end
	
	return geom
end

if FirstLoad then
	geom_empty = TypeInfo.CreateValue("GeomData")
	vec_axis_x = vec3f(1, 0, 0)
	vec_axis_y = vec3f(0, 1, 0)
	vec_axis_z = vec3f(0, 0, 1)
	vec_zero = vec3f(0)
end

function CreateGeomData(data)
	--data is an array of tables in format {name=attrName, format=attrFormat, values=arrayOfNumbers}

	local geom = TypeInfo.CreateValue("GeomData")

	local hasVertices = #data > 0
	local numVerts = 0

	local function getNumVertices(attrIdx)
		local attr = data[attrIdx]
		local attrChannels = GetDataFormatNumChannels(attr.format)
		assert(#attr.values % attrChannels == 0)
		return #attr.values / attrChannels
	end

	if hasVertices then
		local vl = TypeInfo.CreateValue("VertexLayout")
		vl:set({ attributes=data })
		VertexLayoutRecalc(vl)

		geom:set("vertexLayout", VertexLayoutRegister(vl))
		
		numVerts = getNumVertices(1)
	end
	
	geom:call("SetNumVertices", numVerts)
	
	if hasVertices then
		local attrRefs = {}
		for i=1,#data do
			assert(getNumVertices(i) == numVerts or data[i].repeat_values)
			local attrRef = geom:call("GetVertexAttrRef", 0, data[i].name)
			local attrVal= attrRef()
			local attrSize = attrVal:size()
			attrRefs[i] = { 
				ref = attrRef, 
				val = attrRef(), 
				size = attrSize, 
				value_scale = data[i].value_scale,
				repeat_values = data[i].repeat_values, 
				values = data[i].values 
			}
		end
		local stride = geom("vertexLayout", "streams", 1, "stride")
		
		for v=0,numVerts-1 do
			for a=1,#attrRefs do
				local attr = attrRefs[a]
				local vals = attr.values
				local valIndex = v*attr.size+1
				if attr.repeat_values then
					valIndex = (valIndex - 1) % #vals + 1
				end
				assert(valIndex + attr.size - 1 <= #vals)
				if attr.value_scale then
					for e=1,attr.size do
						attr.val:set(e, attr.values[valIndex + e - 1] * attr.value_scale)
					end
				else
					attr.val:set_values(table.unpack(vals, valIndex, valIndex + attr.size - 1))
				end
				attr.ref:set(attr.val)
				attr.ref:set_offset_by(stride, true)
			end
		end
	end
	
	geom:set("indices", data.indices)
	
	return geom
end

function CreateMesh(id, temporary)
	local id = id..".hgrm"
	if temporary == nil then
		temporary = true
	end
	local resId = ResourceManager.CreateResourceID(id, temporary)
	local resObj = TypeInfo.CreateValue("SPtr<Mesh>", true)
	local res = ResourceManager.RegisterResource(resObj, resId, "hgrm")
	return res
end

function CreateMaterial(id, temporary)
	local id = id..".mtljson"
	if temporary == nil then
		temporary = true
	end
	local resId = ResourceManager.CreateResourceID(id, temporary)
	local resObj = TypeInfo.CreateValue("SPtr<Material>", true)
	resObj:set("Name", id)
	local res = ResourceManager.RegisterResource(resObj, resId, "mtljson")
	return res
end

function CreateTriMesh(id)
	local data = {
		{name = "pos", format = const.fmt_float32_c3, values = {
			-1, 0, 0,  
			1, 0, 0, 
			0, 0, 1,
		}},
		{name = "normal", format = const.fmt_float32_c3, values = {
			0, 1, 0,
			0, 1, 0,
			0, 1, 0,
		}},
		indices={0, 2, 1}
	}
	local geom = CreateGeomData(data)
	local meshRes = CreateMesh(id)
	MeshSetGeomData(meshRes, geom)
	return meshRes
end

function CreateSimpleMaterial(id)
	local matRes = CreateMaterial(id)
	local mat = matRes:AsAnyRef()
	mat:set("CastShadow", true)
	mat:set("ReceiveShadow")
	mat:set("DepthWrite", true)
	return matRes
end

function GetMeshLodsData(mesh, mat)
	local meshLods = TypeInfo.CreateValue("RCPtr<MeshLodsData>", true)
	--meshLods.lods={{meshes={{mesh = mesh, material = mat}}}}
	meshLods:resize("lods", 1)
	meshLods:resize("lods", 1, "meshes", 1)
	meshLods:set("lods", 1, "meshes", 1, "mesh", mesh)
	meshLods:set("lods", 1, "meshes", 1, "material", mat)
	return meshLods
end

function SetMeshMatToObj(obj, mesh, mat)
	local meshLods = GetMeshLodsData(mesh, mat)
	SetRenderingMeshLods(obj, meshLods)
end

function SetTriMeshToObj(obj, id)
	local triMesh = CreateTriMesh(id .. "#mesh")
	local triMat = CreateSimpleMaterial(id .. "#mat")
	SetMeshMatToObj(obj, triMesh, triMat)
end

function OnMsg.ApplicationQuit()
	-- we need collect garbage here because the render engine is destroyed before the lua state
	-- so if we have been using temporary AnyValue objects to access rendering internals, they
	-- need to be collected before the engine objects they point to get destroyed 
	collectgarbage()
end

function SetupMeshDebugMode(mode, params, hr_vars)
	hr.MeshDebugParam0 = params and params[1] or 0
	hr.MeshDebugParam1 = params and params[2] or 0
	hr.MeshDebugParam2 = params and params[3] or 0
	if hr_vars then
		table.change(hr, "MeshDebugMode", hr_vars)
	end
	hr.MeshDebugMode = mode
	terrain.InvalidateType(CurrentMap)
end

function ClearMeshDebugMode()
	hr.MeshDebugMode = const.MeshDebugModeInvalid
	table.restore(hr, "MeshDebugMode", true)
	terrain.InvalidateType(CurrentMap)
end

