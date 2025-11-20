DefineClass.TunnelBlockerRubble = {
	__parents = {
		"RubbleBase",
	},
	entity = "CaveIn_TunnelBlocker_1",
	gradual_clearing_name = "CaveIn_TunnelBlocker",
--	template_name = "CaveInRubble",
	
	display_name = T(13855, "Collapsed Tunnel"),
	display_name_pl = T(13856, "Collapsed Tunnels"),
	description = T(13857, "Loose rubble is blocking this entire section. It must be a bit unstable, and would be too dangerous to clear before we know more about the Martian Underground."),
	
	required_work_to_clear = 120 * 1000,

	display_icon = "UI/IconsRemaster/Buildings/tunnel_blockers.tga",
}

function TunnelBlockerRubble:CanBeCleared()
	return UIColony:IsTechResearched("LowGExcavationPermits") and RubbleBase.CanBeCleared(self)
end

function TunnelBlockerRubble:UpdateClearingAnim()
	local clear_step = (100 / self.anim_phases) + 1
	local progress = self:GetClearProgress()
	assert(progress < 100, "Clearing should be finished, there is no animation to switch to")
	local phase = 1 + self:GetClearProgress() / clear_step
	self:ChangeEntity(self.gradual_clearing_name .. "_" .. phase)
end

function TunnelBlockerRubble:OnClear()
	-- Change back to original entity to ensure terrain is restored properly
	self:ChangeEntity(self.gradual_clearing_name .. "_1")
	RubbleBase.OnClear(self)
end
