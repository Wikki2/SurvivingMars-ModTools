-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Workmediccenter"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	unit:PlayState("sitDeskStart", 1, 0, 200)
	while unit:VisitTimeLeft() > 0 do
		unit:PlayState("sitDeskIdle", 1, 0, 0)
		if unit.visit_restart then return end
	end
	unit:PlayState("sitDeskEnd", 1, 0, 0)
	unit:SetAngle(unit:GetVisualAngle() + 10800, 0)
	unit:SetStateText("idle", 0, 0)
end
