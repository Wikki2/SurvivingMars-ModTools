-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Playground"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	if bld:Random(100) < 50 then
		unit:PlayState("playGround1Start", 1, 0, 200)
		while unit:VisitTimeLeft() > 0 do
			unit:PlayState("playGround1Idle", 1, 0, 0)
			if unit.visit_restart then return end
		end
		unit:PlayState("playGround1End", 1, 0, 0)
	else
		unit:PlayState("playGround2Start", 1, 0, 200)
		while unit:VisitTimeLeft() > 0 do
			unit:PlayState("playGround2Idle", 1, 0, 0)
			if unit.visit_restart then return end
		end
		unit:PlayState("playGround2End", 1, 0, 0)
	end
	unit:SetAngle(unit:GetVisualAngle() + 10800, 0)
	unit:SetStateText("idle", 0, 0)
end
