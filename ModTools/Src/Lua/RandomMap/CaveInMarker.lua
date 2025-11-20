DefineClass.CaveInMarker = {
	__parents = { "GridBlockingMarker" },
	entity = "CaveIn_Buildings",
	Scale = 100,
	editor_text_offset = point(0,0,20*guim),
}

function CaveInMarker:EditorGetText()
	return "CaveInMarker"
end