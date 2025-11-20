-- The main building that we're adding.
-- When a colonist dies, he will be instantly transported and buried in the closest cemetery.
-- This building must decrease the 'See dead sanity' effect.
-- When a new colonist is born on Mars he will recieve a positive trait from someone in on of the cemeteries.
DefineClass.CemeteryBase = {
	__parents = { "Building" },
	graves = false, -- List of grave objects.
	free_spots = false, -- List of spots that can be used to place new graves.
	max_graves = 0, -- Graves capacity of this cemetery (see CemeteryBase:GameInit()).
}

-- This function will implement and apply the modification to the 'See dead sanity' effect
local function UpdateSeeDeadSanityEffect(change)
	-- Count the number of cemeteries built around the map
	local cemeteries = UICity.labels.Cemetery or empty_table

	-- We cannot just take all building in the label, because it contains destroyed cemeteries as well.
	local old_count = 0
	for i,cemetery in ipairs(cemeteries) do
		if not cemetery.destroyed then
			old_count = old_count + 1
		end
	end
	local new_count = old_count + change

	if old_count == 0 and new_count > 0 then
		-- If there were no cemeteries and one was just added - add a modifier that decreases the effect by 50%
		CreateLabelModifier("CemeteryEffect", "Consts", "SeeDeadSanity", 0, -50)
	elseif old_count > 0 and new_count == 0 then
		-- If there were some cemeteries built, but the last one was just destroyed - remove the modifier added above
		RemoveLabelModifier("CemeteryEffect", "Consts", "SeeDeadSanity")
	end
end

function CemeteryBase:Init()
	-- Try to decrease the effect of 'See dead sanity'.
	-- This must happen in Init, before the building is added to a label.
	UpdateSeeDeadSanityEffect(1)
end

function CemeteryBase:GameInit()
	self.graves = { }

	-- The graves capacity is not hardcoded, but instead is taken from the cemetery entity as the number of 'Grave' spots.
	local first, last = self:GetSpotRange("Grave")
	self.max_graves = last - first + 1

	-- Fill the list of grave spots that are free (all of the at the moment)
	self.free_spots = { }
	for i=first, last do
		table.insert(self.free_spots, i)
	end
	--Shuffle the spot indices, so graves appear at random spots (see CemeteryBase:AddGrave())
	table.shuffle(self.free_spots)
end

function CemeteryBase:OnDemolish()
	-- Try to revert the changes to the 'See dead sanity' effect (see CemeteryBase:Init()).
	-- This happens before the building is removed from the label.
	UpdateSeeDeadSanityEffect(-1)

	return Building.OnDemolish(self)
end

function CemeteryBase:Done()
	-- Destroy all graves in this cemetery (see CemeteryBase:AddGrave()).
	for i,grave in ipairs(self.graves) do
		DoneObject(grave)
	end
end

function CemeteryBase:AddGrave(colonist)
	-- Create grave.
	local grave = PlaceObject("Grave", {
		name = colonist.name,
		sols = colonist.sols,
	}, self)
	table.insert(self.graves, grave)

	-- Choose a free spot - the last in the list (for efficiency)
	local grave_spot, idx = self.free_spots[#self.free_spots] -- This is randome because they were shuffled beforehand (see CemeteryBase:GameInit())
	table.remove(self.free_spots, #self.free_spots) -- Remove it (marking it as 'used')

	-- Move the grave over to that position and rotate it appropriately
	-- Note: We're not attaching the grave to the cemetery's spot (using cemetery:Attach()),
	-- becuase that would make the graves not selectable, as it will be a child object of the cemetery object.
	grave:SetPos(self:GetSpotPos(grave_spot))
	grave:SetAxisAngle(self:GetSpotAxisAngle(grave_spot))
	
	-- Trigger FXs, associated with the grave placement
	PlayFX("GraveAdded", "start", grave)
	
	return grave
end

-- Quick check if there is free space for a new grave to be added to this cemetery.
function CemeteryBase:HasFreeGraves()
	return #self.graves < self.max_graves
end

-- A grave can be selected to show who is buried there.
DefineClass.Grave = {
	__parents = { "Object", "FXObject", "InfopanelObj" },

	flags = { efSelectable = true }, -- Makes this object selectable.
	ip_template = "Infopanel", -- This shows which infopanel template will be used when selecting this object.
	-- This will make the graves seem like 'UnitSmall' instead of 'Grave' for the purposes of the FX system (helps with the selection particles on the ground).
	-- We could use 'UnitMedium' or 'UnitLarge' or just inherit 'SelectableWithParticles' (for building-like particles), but these options do not fit our graves.
	fx_actor_class = "UnitSmall",

	-- A list of all entities that can be used for a grave (random one is picked - see Grave:GameInit()).
	entities = { "CemeteryGrave_01", "CemeteryGrave_02", "CemeteryGrave_03" },

	name = "", -- Name of the colonist buried.
	sols = 0, -- Number of sols the colonist lived on Mars.
}

function Grave:GameInit()
	-- Choose a random entity (visual model) for the grave
	local entity = table.rand(self.entities)
	self:ChangeEntity(entity)
end

-- The display name of this object (Used as title in the infopanel).
function Grave:GetDisplayName()
	return T{917892953985, "Grave"}
end

-- The infopanel description of this object.
function Grave:GetIPDescription()
	return T{917892953986, "Here lies <name> who lived on Mars for <sols> Sols"}
end

-- To implement the functionality where a newborn colonist inherits a positive trait from a buried colonist - we'll store traits in this list.
GameVar("g_DeadColonistTraits", { })

-- Finds a suitable cemetery for the colonist to be buried in.
local function FindCemetery(colonist)
	return colonist:MapFindNearest(colonist, "map", "CemeteryBase")
end

-- A notification should be shown if a colonist dies but cannot be buried.
-- This notification will show itself again if a new cemetery was built, but was also filled.
local noCemeteriesNotification = false

-- React when a colonist has died.
function OnMsg.ColonistDied(colonist)
	-- Find a cemetery.
	local cemetery = FindCemetery(colonist)
	
	if cemetery then
		-- Add a new grave.
		local grave = cemetery:AddGrave(colonist)

		-- Instantly move the colonist body to it (just in case the camera or someone else wants to find the colonist).
		colonist:SetPos(grave:GetPos())

		-- Destroying the colonist object is not something that should be done at this point,
		-- so - hide the colonist body, unpin it (if pinned) and deselect (if selected).
		colonist:SetVisible(false)
		if colonist:IsPinned() then
			colonist:TogglePin()
		end
		if SelectedObj == colonist then
			SelectObj(grave)
		end

		--Try to store a rate trait this colonist had.
		local all_traits = TraitPresets
		local has_rare_traits = false
		for trait in pairs(colonist.traits) do
			local trait_def = all_traits[trait]
			if trait_def and trait_def.rare then
				table.insert(g_DeadColonistTraits, trait)
				has_rare_traits = true
				break
			end
		end
		
		-- If the colonist didn't have a rare trait - just find any positive one.
		if not has_rare_traits then
			for trait in pairs(colonist.traits) do
				local trait_def = all_traits[trait]
				if trait_def and trait_def.category == "Positive" then
					table.insert(g_DeadColonistTraits, trait)
					break
				end
			end
		end

		-- Marks that next time there is not space for a grave the notification should be shown.
		noCemeteriesNotification = false
	elseif not noCemeteriesNotification then
		-- Show the 'no grave spaces' notifications.
		CreateRealTimeThread(WaitCustomPopupNotification,
			T{917892953987, "No Cemeteries to Bury Dead Colonist!"},
			T{917892953988, "Yet another colonist has died but no cemetery has place to store the body.\nIt shall be burned instead."},
			{ T{917892953989, "A new Cemetery shall be built for the unfortunate souls to come."} }
		)
		-- Mark that the notification has already been shown.
		noCemeteriesNotification = true
	end
end

-- React when a colonist is born on Mars.
function OnMsg.ColonistBorn(colonist)
	-- Clones and android don't receiving traits from passed colonists..
	if colonist.traits.Android or colonist.traits.Clone then
		return
	end

	-- next() will return nil, if there are no entries in the supplied table.
	if not next(g_DeadColonistTraits) then
		return
	end

	-- Choose a random trait and give it to the newborn colonist.
	local trait, idx = table.rand(g_DeadColonistTraits)
	colonist:AddTrait(trait)

	-- Also remember to remove the trait from the list, so it's not used again anymore.
	table.remove(g_DeadColonistTraits, idx)
end
