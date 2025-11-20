DefineClass.SupportStruts = {
    __parents = {"Building"},
	properties = {
		{template = true, id = "work_radius", editor = "number", name = Untranslated("Work radius"), default = 16, modifiable = true},
	},
}

function SupportStruts:GameInit()
	self:SetAnim(1, "idle", const.eDontLoop, 0)
end

function SupportStruts:GetSelectionRadiusScale()
	return self.work_radius
end

function SupportStruts:AccumulateMaintenancePoints(new_points)
	RequiresMaintenance.AccumulateMaintenancePoints(self, new_points)
	if self.accumulated_maintenance_points >= self.maintenance_threshold_current then
		self:SetMalfunction()
	end
end