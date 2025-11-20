DefineClass.SponsorBannerBase = {
	__parents = { "Building"},
	banner = "Flag_03_",
}

function SponsorBannerBase:GetEntity()
	local sponsor = GameTime() > 0 and GetMissionSponsor()
	local sponsor_name = sponsor and sponsor.id or ""
	local banner_name = sponsor and sponsor.banners_name or sponsor_name or ""
	local entity =  self.banner .. banner_name
	if not IsValidEntity(entity) then
		entity  = self.banner .. "IMM"
	end
	return entity
end

DefineClass.SmallBanner = {
	__parents = { "SponsorBannerBase"},
	banner = "Flag_01_",
}

DefineClass.WideBanner = {
	__parents = { "SponsorBannerBase"},
	banner = "Flag_03_",
}

DefineClass.Banner = {
	__parents = { "SponsorBannerBase"},
	banner = "Flag_02_",
}