----- Height editing - terrain & grid invalidation logic

if FirstLoad then
	EditorHeightDirtyBox = false
end

function OnMsg.EditorHeightChanged(final, bbox)
	if bbox then
		EditorHeightDirtyBox = AddRects(EditorHeightDirtyBox or bbox, bbox)
	end
	
	terrain.InvalidateHeight(CurrentMap, bbox)
	editor.UpdateObjectsZ(bbox)
	if final then
		ApplyAllWaterObjects(CurrentMap, bbox)
		if EditorHeightDirtyBox then
			DelayedCall(CurrentMap, 1250, XEditorRebuildGrids)
		end
		Msg("EditorHeightChangedFinal", EditorHeightDirtyBox)
	end
end

function XEditorRebuildGrids()
	CurrentMap:RebuildGrids(EditorHeightDirtyBox)
	EditorHeightDirtyBox = false
end