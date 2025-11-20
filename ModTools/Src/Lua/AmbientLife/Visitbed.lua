-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Visitbed"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	unit:PlayState("layBedStart", 1, 0, 200)
	while unit:VisitTimeLeft() > 0 do
		unit:PlayState("layBedIdle", 1, 0, 0)
		if unit.visit_restart then return end
	end
	unit:PlayState("layBedEnd", 1, 0, 0)
	unit:SetAngle(unit:GetVisualAngle() + 10800, 0)
	unit:SetStateText("idle", 0, 0)
end
