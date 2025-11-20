
----- ScriptGetMap

DefineClass.ScriptGetMap = {
	__parents = { "ScriptValue", },
	properties = {
		{ id = "Map", name = "Map", editor = "nested_obj", base_class = "ScriptValue", type_info = "Map|MapObject|number?", default = false, required = true, 
			help = "A MapObject, a Map or a map slot index." },
	},
	EditorView = Untranslated("Map of <GetView(Map)>"),
	EditorName = "Get map",
	EditorSubmenu = "Select",
	CodeTemplate = "ResolveMap($self.Map)",
	ReturnTypes = "Map?",
}


----- ScriptSelectMap

DefineClass.ScriptSelectMap = {
	__parents = { "ScriptValue", },
	properties = {
		{ id = "GameLogic", name = "GameLogic maps only", editor = "bool", default = true, help = "Consider only maps with GameLogic." },
		{ id = "Random", name = "Random order", editor = "bool", default = true, help = "Check maps at random or in the order of loading.", },
		{ id = "Filter", name = "Filter", editor = "func", default = false, params = "map", },
	},
	EditorView = Untranslated("Select a map"),
	EditorName = "Select a map",
	EditorSubmenu = "Select",
	CodeTemplate = "SelectMap(self.GameLogic, self.Random, self.Filter)",
	ReturnTypes = "Map?",
}

function SelectMap(game_logic, random, filter, seed)
	local f, v, i
	if random then
		f, v, i = random_ipairs(LoadedMaps, seed or "SelectMap")
	else
		f, v, i = ipairs(LoadedMaps)
	end
	for _, map in f, v, i do
		if not map.changing 
			and (not game_logic or map.mapdata.GameLogic)
			and (not filter or filter(map))
		then
			return map
		end
	end
end


----- ScriptGetObjectPos

DefineClass.ScriptGetObjectPos = {
	__parents = { "ScriptValue", },
	properties = {
		{ id = "Object", name = "Object", editor = "nested_obj", base_class = "ScriptValue", type_info = "MapObject", default = false, required = true, },
	},

	EditorView = Untranslated("Position of <GetView(Object)>"),
	EditorName = "Get object position",
	EditorSubmenu = "Select",
	CodeTemplate = "ResolvePos($self.Object)",
	ReturnTypes = "point?",
}


----- ScriptSpawnObject

DefineClass.ScriptSpawnObject = {
	__parents = { "ScriptSimpleStatement", },
	properties = {
		{ id = "VarName", name = "Local variable", editor = "text", default = "", 
			validate = function(self, value) return ValidateIdentifier(self, value) end,
			help = "(optional) Stores the spawned object in a local variable for later use in the script.", },
		{ id = "Class", editor = "class", default = "", base_class = "MapObject", required = true, },
		{ id = "Map", name = "Map", editor = "nested_obj", base_class = "ScriptValue", type_info = "Map|MapObject?", default = false,
			help = "There is no need to specify a map if a MapObject is provided for Position - its map will be used instead." },
		{ id = "Pos", name = "Position", editor = "nested_obj", base_class = "ScriptValue", type_info = "point|MapObject", default = false, required = true, },
		{ id = "Player", name = "Player", editor = "nested_obj", base_class = "ScriptValue", type_info = "Player|MapObject?", default = false },
	},
	EditorView = Untranslated("<opt(VarName,'local ',' = ')>Spawn <Class>"),
	EditorName = "Spawn Object",
	EditorSubmenu = "Effects",
}

function ScriptSpawnObject:OnEditorNew(parent, ged, is_paste)
	if not is_paste then
		self.Pos = ScriptRandomMapPos:new()
	end
end

function ScriptSpawnObject:GatherVars(vars)
	vars[self.VarName] = self.Class ~= "" and self.Class or true
end

function ScriptSpawnObject:GenerateCode(pstr, indent)
	pstr:append(indent)
	if self.VarName ~= "" then
		pstr:append("local ", self.VarName, " = ")
	end
	pstr:append("SpawnObject(")
	pstr:appends(self.Class)
	pstr:append(", ")
	self:GenerateParamCode(pstr, self.Map)
	pstr:append(", ")
	self:GenerateParamCode(pstr, self.Pos)
	pstr:append(", ")
	self:GenerateParamCode(pstr, self.Player)
	pstr:append(")\n")
end

function SpawnObject(class, map, pos, player)
	map = ResolveMap(map) or ResolveMap(pos)
	assert(g_Classes[class])
	assert(map)
	return map and g_Classes[class] and PlaceObject(class, { player = player or nil }, map, nil, pos)
end


----- ScriptDespawnObject

DefineClass.ScriptDespawnObject = {
	__parents = { "ScriptSimpleStatement", },
	properties = {
		{ id = "Object", name = "Object", editor = "nested_obj", base_class = "ScriptValue", type_info = "MapObject", default = false, required = true, },
	},
	EditorView = Untranslated("Despawn <GetView(Object)>"),
	EditorName = "Despawn Object",
	EditorSubmenu = "Effects",
	CodeTemplate = "DespawnObject($self.Object)",
}

function DespawnObject(obj)
	assert(obj)
	if not obj then return end
	local IsValid = obj.IsValid
	if IsValid and not IsValid(obj) then return end
	if obj.Despawn then
		return obj:Despawn()
	else
		return DoneObject(obj)
	end
end

----- ScriptIsObject

ObjectUnaryPredicates = {
	{ text = "Is valid", value = "IsValid" }, -- value should be a name of a global function
	{ text = "Is on valid position", value = "IsValidPos" },
	{ text = "Is on terrain", value = "IsOnTerrain" },
}

DefineClass.ScriptIsObject = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Condition", editor = "choice", default = "IsValid", items = ObjectUnaryPredicates, },
		{ id = "Object", editor = "nested_obj", base_class = "ScriptValue", type_info = "MapObject", default = false, required = true, },
	},
	EditorView = Untranslated("<GetView(Object)>: <ConditionText>"),
	EditorName = "Is object valid/...",
	EditorSubmenu = "Conditions",
	CodeTemplate = "$self.Condition($self.Object)",
	HasNegate = true,
}

function ScriptIsObject:GetConditionText()
	local value = table.find_value(ObjectUnaryPredicates, "value", self.Condition)
	return Untranslated(value and value.text or "???")
end

local IsValid = IsValid
local IsValidZ = IsValidZ
function IsOnTerrain(obj)
	return obj and IsValid(obj) and not IsValidZ(obj)
end

----

DefineClass.ScriptIsKindOf = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Object", editor = "nested_obj", base_class = "ScriptValue", type_info = "MapObject", default = false, required = true, },
		{ id = "Class",  editor = "class", default = "Object" },
	},
	EditorView = Untranslated("<GetView(Object)>: <Class>"),
	EditorName = "Is kind of class",
	EditorSubmenu = "Conditions",
	CodeTemplate = "IsKindOf($self.Object, self.Class)",
	HasNegate = true,
}


----- ScriptFindNearest

DefineClass.ScriptFindNearest = {
	__parents = { "ScriptValue", },

	properties = {
		{ id = "Map", name = "Map", editor = "nested_obj", base_class = "ScriptValue", type_info = "Map|MapObject?", default = false,
			help = "There is no need to specify a map if a MapObject is provided for Position - its map will be used instead." },
		{ id = "Pos", name = "Position", editor = "nested_obj", base_class = "ScriptValue", type_info = "PointOrMapObject", default = false, required = true, },
		{ id = "Distance", editor = "number", default = 100*guim, scale = "m", },
		{ id = "Class", editor = "class", default = "", base_class = "MapObject", required = true, },
		{ id = "Filter", name = "Filter", editor = "func", default = false, params = "obj", },
	},
	ReturnTypes = "MapObject?",
	EditorName = "Find nearest object",
	EditorSubmenu = "Select",
	EditorView = Untranslated("Find '<Class>' nearest to <GetView(Pos)>"),
	CodeTemplate = "FindNearest($self.Map, $self.Pos, $self.Distance, self.Class, self.Filter)",
}

function FindNearest(map, pos, dist, class, filter)
	map = ResolveMap(map)
	local map_from_pos = ResolveMap(pos)
	map = map or map_from_pos
	assert(map)
	assert(not map_from_pos or map == map_from_pos)
	return map:MapFindNearest(pos, pos, dist, class, filter)
end
