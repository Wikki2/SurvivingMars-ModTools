DefineClass.Explanation = {
	__parents = { "PropertyObject", },

	properties = {
		{ id = "Text", editor = "text", default = "", translate = true, },
		{ id = "Id", editor = "text", default = false, no_edit = ParentTableProp("ScriptHost", "ExplanationNoId"), },
		{ id = "ObjIsKindOf", name = "Object is of type", no_edit = ParentTableProp("ScriptHost", "ExplanationNoIsKindOf"),
			help = "The explanation is provided only if the parameter object inherits the specified class.", 
			editor = "class", default = "", base_class = "PropertyObject", },
		{ id = "Condition", editor = "script", default = false, class = "ScriptConditionList", params = ParentTableProp("ScriptHost", "ExplanationParams", "obj"), },
	},
	EditorView = Untranslated("<Text>"),
}

function GetFirstExplanation(list, obj, ...)
	local IsKindOf = IsKindOf
	for _, explanation in ipairs(list) do
		local kind_of = explanation.ObjIsKindOf or ""
		if (kind_of == "" or IsKindOf(obj, kind_of)) and (not explanation.Condition or explanation.Condition.eval(obj, ...)) then
			return explanation.Text, explanation.Id
		end
	end
end

function GetAllExplanations(list, obj, ...)
	local IsKindOf = IsKindOf
	local results
	for _, explanation in ipairs(list) do
		local kind_of = explanation.ObjIsKindOf or ""
		if explanation.Text ~= "" and (kind_of == "" or IsKindOf(obj, kind_of)) and (not explanation.Condition or explanation.Condition.eval(obj, ...)) then
			results = results or {}
			results[#results+1] = explanation.Text
		end
	end
	return results
end

