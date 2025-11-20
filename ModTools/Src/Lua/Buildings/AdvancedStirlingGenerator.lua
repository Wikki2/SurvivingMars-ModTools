DefineClass.AdvancedStirlingGeneratorBase = {
	__parents = {"StirlingGeneratorBase", "BaseHeater"},
	heat = 3*const.MaxHeat, -- compensate cold wave + cold area
}

function AdvancedStirlingGeneratorBase:OnChangeState(skip_anim)
	StirlingGeneratorBase.OnChangeState(self, skip_anim)
	self:UpdateHeat()
end

function AdvancedStirlingGeneratorBase:OnSetWorking(working)
	StirlingGeneratorBase.OnSetWorking(self, working)
	self:UpdateHeat()
end

function AdvancedStirlingGeneratorBase:UpdateHeat()
	self:ApplyHeat(self.working and self.opened)
end

function AdvancedStirlingGeneratorBase:GetHeatRange()
	return const.AdvancedStirlingGeneratorHeatRadius * 10 * guim
end

function AdvancedStirlingGeneratorBase:GetHeatBorder()
	return const.SubsurfaceHeaterFrameRange
end

function AdvancedStirlingGeneratorBase:GetSelectionRadiusScale()
	return const.AdvancedStirlingGeneratorHeatRadius
end