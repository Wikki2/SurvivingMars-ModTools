DefineClass.TunnelBlockerMarker = {
	__parents = { "GridBlockingMarker" },
	entity = "CaveIn_TunnelBlocker_1",
	Scale = 100,
	editor_text_offset = point(0,0,20*guim),
}

function TunnelBlockerMarker:EditorGetText()
	return "TunnelBlockerMarker"
end
