function GetEnumCombo(enum_type_name)
	return table.imap(TypeInfo.GetByName(enum_type_name):GetEnumNames(), function(name)
		return { value = const[name], text = name }
	end)
end
DefineClass.ParticipatingMediumVolume = {
	__parents = { "Object", "InvisibleObject" },
	flags = { cfParticipatingMedium = true, cofComponentPerObjRenderData = true, efShadow = false, efSunShadow = false, gofAlwaysRenderable = true }, -- cfProcRenderable = true,
	
	HelperEntity = "ParticipatingMediumMarker",
	entity = "InvisibleObject",
	
	properties = {
		{ category = "Density", name = "Function", id = "DensityFunction", editor = "choice", items = GetEnumCombo("EDensityFunction"), },	
		{ category = "Shape", name = "Type", id = "ShapeType", editor = "choice", items = GetEnumCombo("EShapeType"), },
	},
	
	-- defaults
	ShapeType = const.ShapeTypeBox,
	
	Init = function(self)
		local per_object_data = TypeInfo.CreateValue("TVolumeParams<TDensityUniformParams, TShapeBoxParams>")
		PerObjDataSet(self, per_object_data)
	end,
}
function OnMsg.ClassesGenerate(classdefs)
	for name, func in pairs(ParticipatingMediumFunctions) do
		ParticipatingMediumVolume[name] = func
	end
	local shape_base_type_info = TypeInfo.GetByName("TVolumeShapeBase")
	local shape_properties = {}
	
	shape_base_type_info:ForEachChild(function(shape_type_info)
		shape_type_info:ForEachMember(function(member_of, member)
			local member_type_info = member:GetTypeInfo()
			local type_name = member_type_info:GetName()
			
			local shape_property = {
				id = member:GetName(),
				name = member:GetMetadata("name"),
				category = member:GetMetadata("category") or "Properties",
				default = member:GetDefaultValue(),
				help = member:GetMetadata("help"),
				sort_order = member:GetMetadata("sort_order"),
				helper = member:GetMetadata("helper"),
				no_edit = function(self) return self:GetShapeType() ~= shape_type_info:GetMetadata("ShapeType") end,
			}
				
			if type_name == "float" then
				shape_property.editor = "number"
				shape_property.float = true
				shape_property.min = member:GetMetadata("min")
				shape_property.max = member:GetMetadata("max")
				shape_property.step = member:GetMetadata("step") or 0.01
				shape_property.slider = member:GetMetadata("slider")
			else
				return true
			end
			
			shape_properties[#shape_properties + 1] = shape_property
			return true
		end)
		return true
	end)
	
	for _, prop_meta in ipairs(shape_properties) do
		classdefs.ParticipatingMediumVolume["Set" .. prop_meta.id] = function(self, value)
			return self:SetParam("ShapeParams", prop_meta.id, value)
		end
		classdefs.ParticipatingMediumVolume["Get" .. prop_meta.id] = function(self)
			return self:GetParam("ShapeParams", prop_meta.id)
		end
	end
	
	table.iappend(classdefs.ParticipatingMediumVolume.properties, shape_properties)
	
	local density_base_type_info = TypeInfo.GetByName("TVolumeDensityBase")
	local density_properties = {}
	
	density_base_type_info:ForEachChild(function(density_type_info)
		density_type_info:ForEachMember(function(member_of, member)
			local member_type_info = member:GetTypeInfo()
			local type_name = member_type_info:GetName()
			local density_property = {
				id = member:GetName(),
				name = member:GetMetadata("name"),
				category = member:GetMetadata("category") or "Properties",
				default = member:GetDefaultValue(),
				help = member:GetMetadata("help"),
				sort_order = member:GetMetadata("sort_order"),
				helper = member:GetMetadata("helper"),
				no_edit = function(self) return self:GetDensityFunction() ~= density_type_info:GetMetadata("DensityFunction") end,
			}
				
			if type_name == "float" then
				density_property.editor = "number"
				density_property.float = true
				density_property.min = member:GetMetadata("min")
				density_property.max = member:GetMetadata("max")
				density_property.step = member:GetMetadata("step") or 0.01
				density_property.slider = member:GetMetadata("slider")
			else
				return true
			end
			
			density_properties[#density_properties + 1] = density_property	
			return true
		end)
		return true
	end)
	
	for _, prop_meta in ipairs(density_properties) do
		classdefs.ParticipatingMediumVolume["Set" .. prop_meta.id] = function(self, value)
			return self:SetParam("DensityParams", prop_meta.id, value)
		end
		classdefs.ParticipatingMediumVolume["Get" .. prop_meta.id] = function(self)
			return self:GetParam("DensityParams", prop_meta.id)
		end
	end
	
	table.iappend(classdefs.ParticipatingMediumVolume.properties, density_properties)
	
	local medium_type_info = TypeInfo.GetByName("TParticipatingMediumParams")
	local medium_properties = {}
	
	medium_type_info:ForEachMember(function(member_of, member)
		local member_type_info = member:GetTypeInfo()
		local type_name = member_type_info:GetName()
		
		local medium_property = {
			id = member:GetName(),
			name = member:GetMetadata("name"),
			category = member:GetMetadata("category") or "Properties",
			default = member:GetDefaultValue(),
			help = member:GetMetadata("help"),
			sort_order = member:GetMetadata("sort_order"),
		}
		
		classdefs.ParticipatingMediumVolume[medium_property.id] = medium_property.default
		
		if type_name == "float" then
			medium_property.editor = "number"
			medium_property.float = true
			medium_property.min = member:GetMetadata("min")
			medium_property.max = member:GetMetadata("max")
			medium_property.step = member:GetMetadata("step") or 0.01
			medium_property.slider = member:GetMetadata("slider")
		else
			return true
		end
		
		medium_properties[#medium_properties + 1] = medium_property	
		return true
	end)
	for _, prop_meta in ipairs(medium_properties) do
		classdefs.ParticipatingMediumVolume["Set" .. prop_meta.id] = function(self, value)
			return self:SetParam("MediumParams", prop_meta.id, value)
		end
		classdefs.ParticipatingMediumVolume["Get" .. prop_meta.id] = function(self)
			return self:GetParam("MediumParams", prop_meta.id)
		end
	end
	table.iappend(classdefs.ParticipatingMediumVolume.properties, medium_properties)
end