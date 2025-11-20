-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Visitbarchair"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	local rnd, _x, _y, _z

	unit:PushDestructor(function(unit)
		unit:Detach()
	end)

	obj:SetStateText("idle", 0, 0)
	unit:PlayState("spacebarSitStart", 1, 0, 200)
	unit:SetStateText("spacebarSitIdle", 0, 0)
	if IsValid(unit) then
		obj:Attach(unit, spot)
	end
	obj:PlayState("up", 1, 0, 0)
	while unit:VisitTimeLeft() > 0 do
		rnd = bld:Random(100)
		if rnd < 50 then
			unit:PlayState("spacebarSitDrinkStart", 1, 0, 0)
			unit:PlayState("spacebarSitDrinkIdle", 1, 0, 0)
			unit:PlayState("spacebarSitDrinkEnd", 1, 0, 0)
		end
		unit:PlayState("spacebarSitIdle", 1, 0, 0)
		if unit.visit_restart then unit:PopAndCallDestructor() return end
	end
	obj:PlayState("up", 1, const.eReverse, 0)
	obj:SetStateText("idle", 0, 0)
	unit:Detach()
	_x, _y, _z = obj:GetSpotLocPosXYZ(spot)
	unit:SetPos(_x, _y, _z, 0)
	unit:SetAngle(obj:GetSpotAngle2D(spot), 0)
	unit:PlayState("spacebarSitEnd", 1, 0, 0)
	unit:SetAngle(unit:GetVisualAngle() + 10800, 0)
	unit:SetStateText("idle", 0, 0)

	unit:PopAndCallDestructor()
end
