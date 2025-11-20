----- ScriptAND

DefineClass.ScriptAND = {
	__parents = { "ScriptCondition", },
	HasNegate = true,
	EditorView = Untranslated("AND"),
	EditorViewNeg = Untranslated("NOT AND"),
	EditorName = "AND",
	EditorSubmenu = "Operators",
	Documentation = "Checks if all of the nested conditions are true.",
	CodeTemplate = "(self[and])",
	ContainerClassReturnTypes = "bool",
	ContainerClass = "ScriptValue",
}


----- ScriptOR

DefineClass.ScriptOR = {
	__parents = { "ScriptCondition", },
	HasNegate = true,
	EditorView = Untranslated("OR"),
	EditorViewNeg = Untranslated("NOT OR"),
	EditorName = "OR",
	EditorSubmenu = "Operators",
	Documentation = "Checks if at least one of the nested conditions is true.",
	CodeTemplate = "(self[or])",
	ContainerClassReturnTypes = "bool",
	ContainerClass = "ScriptValue",
}