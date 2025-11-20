DefineClass.SurfacePassageMarker = {
	__parents = {"GridBlockingMarker"},
	entity = "ElevatorBuildIndicator_Underground",
	Scale = 100,
	editor_text_offset = point(0,0,20*guim),
}

function SurfacePassageMarker:EditorGetText()
	return "Surface Passage"
end
