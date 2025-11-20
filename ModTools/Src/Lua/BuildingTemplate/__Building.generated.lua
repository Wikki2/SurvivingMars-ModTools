-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

function __BuildingExtraDefinitions()
	Building.components_cache = false
	Building.GetComponents = BuildingTemplate.GetComponents
	Building.ComponentClass = BuildingTemplate.ComponentClass
	Building.ObjectBaseClass = BuildingTemplate.ObjectBaseClass

	Building.AsyncCheatPreset = OpenCompositeDef(BuildingTemplates_Raw)

end

function OnMsg.ClassesBuilt() __BuildingExtraDefinitions() end
