DefineClass.BuriedWonderMarker = {
	__parents = {"GridBlockingMarker"},
	entity = "WonderBottomlessPit",
	Scale = 100,
	editor_text_offset = point(0,0,20*guim),
}

function BuriedWonderMarker:EditorGetText()
	return "Buried Wonder"
end
