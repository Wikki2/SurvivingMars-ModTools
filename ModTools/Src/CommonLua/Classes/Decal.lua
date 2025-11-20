-- base class required for filtering in map editor
DefineClass.Decal = {
	__parents = { "CObject" },
	flags = {
		efSelectable = false, efSunShadow = false, efShadow = false,
		cofComponentColorizationMaterial = true,
	},
	properties = {
		{ category = "Decal", id = "sort_priority", name = "SortPriority", editor = "number", default = 0, max = 3, min = -4, template = true }
	},
	RestoreOpacityOnPreSave = empty_func,
}

function Decal:SetShadowOnly(bSet)
	if g_CMTPaused then return end
	if bSet then
		self:SetHierarchyGameFlags(const.gofSolidShadow)
	else
		self:ClearHierarchyGameFlags(const.gofSolidShadow)
	end
end

DefineClass.TerrainDecal = 
{
	__parents = { "Decal", "EntityClass" },
	flags = { cfDecal = true },
}

DefineClass.BakedTerrainDecal = 
{
	__parents = { "TerrainDecal", "InvisibleObject" },
	flags = { efBakedTerrainDecal = true },
}

DefineClass.BakedTerrainObject = 
{
	__parents = { "CObject" },
	flags = { efBakedTerrainDecal = true },
}

function BakedTerrainDecal:ConfigureInvisibleObjectHelper(helper)
	helper:SetColorModifier(RGBRM(60, 60, 60, 127, 127))
	helper:SetScale(35)
	self:SetVisible(true)
end