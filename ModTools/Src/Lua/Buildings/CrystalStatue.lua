DefineClass.CrystalStatue = {
	__parents = { "Building" },
	
	modifier = false,
}

function CrystalStatue:GameInit()
	self.modifier = Modifier:new
	{
		prop = "dome_morale",
		amount = g_Consts.CrystalStatueMoraleBoost,
		percent = 0,
		id = self.class,
		display_text = self.display_name
	}
	self.parent_dome:UpdateModifier("add", self.modifier, self.modifier.amount, self.modifier.percent)
	self:ModifyMoraleBoosts(self.parent_dome.labels[self.class])
end

function CrystalStatue:Done(done_map)
	if done_map then return end
	self.parent_dome:UpdateModifier("remove", self.modifier, self.modifier.amount, self.modifier.percent)
	self:ModifyMoraleBoosts(self.parent_dome.labels[self.class])
end

function CrystalStatue:ModifyMoraleBoosts(blds)
	local morale_boost = self:CalculateMoraleBoost(#blds)
	for _, bld in ipairs(blds) do
		bld.modifier.amount = morale_boost
	end
end

function CrystalStatue:CalculateMoraleBoost(count)
	--Place holder diminishing returns calculation
	-- 1 statue = 10 morale per statue = 10 total bonus
	-- 2 statues = 8 morale per statue = 16 total bonus
	-- 3 statues = 7 morale per statue = 21 total bonus
	-- 4 statues = 6 morale per statue = 24 total bonus
	-- 5 statues = 5 morale per statue = 25 total bonus
	-- 6 statues = 5 morale per statue = 30 total bonus
	return Min(g_Consts.CrystalStatueMoraleBoost, g_Consts.CrystalStatueMoraleBoost-Min(5, count-1)*const.Scale.Stat)
end
