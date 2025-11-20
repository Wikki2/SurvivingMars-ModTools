-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Workpiano"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	unit:PlayState("sitPianoStart", 1, 0, 200)
	while unit:VisitTimeLeft() > 0 do
		unit:PlayState("sitPianoIdle", 1, 0, 0)
		if unit.visit_restart then return end
	end
	unit:PlayState("sitPianoEnd", 1, 0, 0)
	unit:SetAngle(unit:GetVisualAngle() + 10800, 0)
	unit:SetStateText("idle", 0, 0)
end
