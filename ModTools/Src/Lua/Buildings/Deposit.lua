DefineClass.Deposit = {
	__parents = { "EditorObject", "PinnableObject", "InfopanelObj", "TemperatureVisualizationInvariant" },
	flags = { efMarker = true },
	
	encyclopedia_id = false,
	resource = false, --"Metals", "Concrete", "Polymers" --something from Resources global table preferably.
	
	properties = {
		{ category = "Debug", name = "Marker", id = "DepositMarker", editor = "object", default = false, developer = true, read_only = true, dont_save = true},
	},
	display_name = "",
	display_icon = "",
	description = T(634, "<resource(resource)> Deposit"),
	
	pin_summary1 = "",
	pin_on_start = false,
	
	radius_max = 0,
	quality_mul = 100,
	
	city_label = false,
	max_amount = 0,
	
	marker = false,
}

function Deposit:GetDisplayName()
	return T{self.display_name, self}
end

function Deposit:AddToCitiesLabel()
	local label = self.city_label
	local city = GetCity(self)
	if type(label) == "table" then
		for _, l in ipairs(label) do
			city:AddToLabel(l, self)
		end
	else
		city:AddToLabel(label, self)
	end
end

function Deposit:RemoveFromCitiesLabel()
	local label = self.city_label
	local city = GetCity(self)
	if type(label) == "table" then
		for _, l in ipairs(label) do
			city:RemoveFromLabel(l, self)
		end
	else
		city:RemoveFromLabel(label, self)
	end
end

function Deposit:Done(done_map)
	if done_map then return end
	self:RemoveFromCitiesLabel()
	if SelectedObj == self then
		SelectObj(false)
	end
end

function Deposit:Init()
	self.encyclopedia_id = self.resource
end

function Deposit:GameInit()
	self:AdjustVisuals()
	self:AddToCitiesLabel()
end

function Deposit:GetDescription()
	return T{self.description, self}
end

function Deposit:GetResourceName()
	return self.resource and GetResourceInfo(self.resource) and GetResourceInfo(self.resource).display_name or ""
end

function Deposit:GetDepositMarker()
	local marker = self.marker
	if not marker then
		marker = self:MapGetFirst("map", "DepositMarker", function(marker, deposit) return marker.placed_obj == deposit end, self)
	end
	return marker
end

function Deposit:IsExplorationBlocked()
end

function Deposit:IsDepleted()
end

function Deposit:CheatRefill()
end

function Deposit:CheatEmpty()
end

function Deposit:GetQualityMultiplier()
	return 100
end

function Deposit:IsExploitableBy(exploiter)
	return IsValid(exploiter) and exploiter.exploitation_resource == self.resource and not self:IsDepleted()
end

function Deposit:GetDepth()
	return 0
end

function Deposit:GetAmount()
	return 0
end

function Deposit:DoesHaveSupplyRequestForResource(resource)
	return self.resource == resource
end

local UnbuildableZ = buildUnbuildableZ()

local function CalcDepositZ(obj)
	local q, r = WorldToHex(obj)
	local map = obj:GetMap()
	local z = HexMaxHeight(map, q, r)
	local bz = map.buildable:GetZ(q, r)
	if bz ~= UnbuildableZ then
		z = Max(z, bz) 
	end
	return z - 30
end

GameVar( "g_CurrentDepositScale", const.SignsOverviewCameraScaleDown )
GameVar( "g_CurrentDepositOpacity", const.SignsOverviewCameraOpacityDown )

function Deposit:AdjustVisuals()
	self:SetScale(g_CurrentDepositScale)
	self:SetOpacity(g_CurrentDepositOpacity)
	local x, y = self:GetPosXYZ()
	self:SetPos(x, y, CalcDepositZ(self))
end

----

GameVar("g_ResourceIconsTurnedOff", false)
GameVar("g_ResourceIconsVisible", true)
GameVar("ShowResourceIconReasons",  {})

function SetResourceIconsVisible(visible)
	if visible and not g_SignsVisible then return end
	if not visible and not g_ResourceIconsTurnedOff then return end
	local action = visible and "SetEnumFlags" or "ClearEnumFlags"
	
	if CurrentMap then
		CurrentMap:MapForEach("map", "TerrainDeposit", "SubsurfaceDeposit", function(deposit)
			if deposit.revealed then
				deposit:SetVisible(visible)
			end
		end)
	end
	g_ResourceIconsVisible = visible
end

function ShowResourceIcons(reason)
	reason = reason or false
	if next(ShowResourceIconReasons) == nil then
		SetResourceIconsVisible(true)
	end
	ShowResourceIconReasons[reason] = true
end

function HideResourceIcons(reason)
	reason = reason or false
	ShowResourceIconReasons[reason] = nil
	if next(ShowResourceIconReasons) == nil then
		SetResourceIconsVisible(false)
	end
end

function ToggleResourceIcons()
	g_ResourceIconsTurnedOff = not g_ResourceIconsTurnedOff
	SetResourceIconsVisible(not g_ResourceIconsTurnedOff)
end