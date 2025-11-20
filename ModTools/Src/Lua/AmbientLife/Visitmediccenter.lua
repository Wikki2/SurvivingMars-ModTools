-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Visitmediccenter"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	if bld:Random(2)==0 then
		unit:PlayState("layLoungeStart", 1, 0, 200)
		while unit:VisitTimeLeft() > 0 do
			unit:PlayState("layLoungeIdle", 1, 0, 200)
			if unit.visit_restart then return end
		end
		unit:PlayState("layLoungeEnd", 1, 0, 200)
	else
		unit:PlayState("layInjuredStart", 1, 0, 200)
		while unit:VisitTimeLeft() > 0 do
			unit:PlayState("layInjuredIdle", 1, 0, 200)
			if unit.visit_restart then return end
		end
		unit:PlayState("layInjuredEnd", 1, 0, 200)
	end
end
