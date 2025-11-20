-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Visitsoftchair"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	unit:PlayState("sitSoftChairStart", 1, 0, 200)
	while unit:VisitTimeLeft() > 0 do
		unit:PlayState("sitSoftChairIdle", 1, 0, 0)
		if unit.visit_restart then return end
	end
	unit:PlayState("sitSoftChairEnd", 1, 0, 0)
	unit:SetAngle(unit:GetVisualAngle() + 10800, 0)
	unit:SetStateText("idle", 0, 0)
end
