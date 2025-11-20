local res_props = {
	{ id = "name",         name = "Name",            editor = "text", buttons = {{"Save", "ActionSave"}}, default = false },
	{ id = "resource",     name = "Resource",        editor = "dropdownlist", default = DepositResources[1], items = DepositResources, object_update = true },
	
	{ category = "Surface", id = "PrefabSizeDistrib",    name = "Size distribution (S/M/B)",    editor = "range",    default = range(50, 80), min = 0, max = 100, help = "Specify the distribution between small, medium and big prefabs." },
	{ category = "Surface", id = "SmallClusterDeposits", name = "Small cluster deposits count", editor = "range",    default = range00,       min = 0, max = 20,  help = "Number of deposits in a 'small' cluster." },
	{ category = "Surface", id = "BigClusterDeposits",   name = "Big cluster deposits count",   editor = "range",    default = range00,       min = 0, max = 20,  help = "Number of deposits in a 'big' cluster." },
	{ category = "Surface", id = "SmallClustersCount",   name = "Small clusters count",         editor = "range",    default = range00,       min = 0, max = 20,  help = "Number of 'small' clusters in a map." },
	{ category = "Surface", id = "BigClustersCount",     name = "Big clusters count",           editor = "range",    default = range00,       min = 0, max = 20,  help = "Number of 'big' clusters in a map." },
	{ category = "Surface", id = "DepositVolume",        name = "Volume per deposit",           editor = "range",    default = range00,       min = 0, max = 100, help = "Number of resources per deposit." },
	{ category = "Surface", id = "ClusterSpacing",       name = "Cluster spacing",              editor = "number",   default = 0,             min = 0, max = 256*guim, slider = true, help = "Spacing between deposits in clusters. 0 defaults to the RepulseSame value." },
	
	{ category = "Repulsing", id = "RepulseSame",      name = "Repulse same resource (m)", editor = "number", default = 32*guim, min = 32*guim, max = 256*guim, scale = guim, slider = true, help = "Repulsion distance for resource deposits of this same type AND in the same layer" },
	{ category = "Repulsing", id = "RepulseSameLayer", name = "Repulse same layer (m)",    editor = "number", default = 32*guim, min = 32*guim, max = 256*guim, scale = guim, slider = true, help = "Repulsion distance for resource deposits of other types AND in the same layer" },
	{ category = "Repulsing", id = "RepulseAll",       name = "Repulse all (m)",           editor = "number", default = 32*guim, min = 32*guim, max = 256*guim, scale = guim, slider = true, help = "Repulsion distance for resource deposits of other types OR in other layers" },

	{ category = "Terrain", id = "TerrDensity",       name = "Density 1",           editor = "number", default = 80, min = 0, max = 512, slider = true },
	{ category = "Terrain", id = "TerrDensity2",      name = "Density 2",           editor = "number", default = 80, min = 0, max = 512, slider = true },
}

local names = {"Small", "Medium", "Large"}
local terr_def = {range(5, 10), range(10, 20), range(20, 30)}
for i=1,#names do
	local name = names[i]
	res_props[#res_props + 1] = { category = "Terrain", id = "TerrSizeCount" .. i,    name = "Count Size " .. name,        editor = "range",  default = range00, min = 0, max = 100 }
	res_props[#res_props + 1] = { category = "Terrain", id = "TerrSizeVol" .. i,      name = "Volume Size " .. name,       editor = "range",  default = range00, min = 0, max = 10000 }
end
for i=1,#DepositGradesTable do
	local name = DepositGradesTable[i]
	res_props[#res_props + 1] = { category = "Terrain", id = "TerrWeightGrade" .. i, name = "Weight Grade " .. name, editor = "number", default = 50, min = 0, max = 100, slider = true }
end

DefineClass.ResourcePreset = {
	__parents = { "Preset" },
	GlobalMap = "ResourcePresets",
	HasGroups = false,
	properties = res_props,
	EditorName = "Resource Presets",
	EditorMenubar = "Editors",
	EditorMenubarName = "Resource Presets Editor",
	StoreAsTable = false,
}

function ResourcePreset:Compare(other)
	local k1, k2 = self.id, other.id
	if k1 ~= k2 then
		return k1 < k2
	end
	return self.save_in < other.save_in
end

for k=1,const.DepositDeepestLayer do
	local cat = "Subsurface Depth " .. k
	local trunc_id = "Subs" .. k
	local trunc_name = "Depth " .. k
	res_props[#res_props + 1] = { category = cat, id = trunc_id .. "Count",  name = trunc_name .. " Count ",  editor = "range",  default = range00, min = 0, max = 100 }
	res_props[#res_props + 1] = { category = cat, id = trunc_id .. "Volume", name = trunc_name .. " Volume ", editor = "range",  default = range00, min = 0, max = 100000 }
	for i=1,#DepositGradesTable do
		local name = DepositGradesTable[i]
		res_props[#res_props + 1] = { category = cat, id = trunc_id .. "Weight" .. name, name = trunc_name .. " Grade " .. name, editor = "number", default = 50, min = 0, max = 100, slider = true }
	end
end

function ResourcePreset:GetResourceTag()
	return self.ResourceTag ~= "" and self.ResourceTag or self.resource
end

function ResourcePreset:SetResourceTag(tag)
	self.ResourceTag = tag ~= self.resource and tag or nil
end

function ResourcePresetsCombo()
	return PresetsCombo("ResourcePreset")
end

function ResourcePreset:ActionSave(obj)
	obj = obj or self
	obj:Save()
end