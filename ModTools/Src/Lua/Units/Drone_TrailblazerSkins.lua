if FirstLoad then
	g_TrailblazerSkins = {} -- table contains vehicle classnames as keys, and corresponding trailblazer entities as values
end

function OnMsg.PopsOwnedProductsChanged()
	g_TrailblazerSkins = {}
	if table.find_value(g_PopsOwnedProducts, "sku", "SURVIVING_MARS_SIGNUP_STEP1") then
		g_TrailblazerSkins.Drone = "Drone_Trailblazer"
	end
	if table.find_value(g_PopsOwnedProducts, "sku", "SURVIVING_MARS_SIGNUP_STEP2") then
		g_TrailblazerSkins.Drone = "Drone_Trailblazer"
		g_TrailblazerSkins.RCRover = "Rover_Trailblazer"
	end
	if table.find_value(g_PopsOwnedProducts, "sku", "SURVIVING_MARS_SIGNUP_STEP3") then
		g_TrailblazerSkins.Drone = "Drone_Trailblazer"
		g_TrailblazerSkins.RCRover = "Rover_Trailblazer"
		g_TrailblazerSkins.RCTransport = "RoverTransport_Trailblazer"
	end
	if table.find_value(g_PopsOwnedProducts, "sku", "SURVIVING_MARS_SIGNUP_STEP4") then
		g_TrailblazerSkins.Drone = "Drone_Trailblazer"
		g_TrailblazerSkins.RCRover = "Rover_Trailblazer"
		g_TrailblazerSkins.RCTransport = "RoverTransport_Trailblazer"
		g_TrailblazerSkins.ExplorerRover = "RoverExplorer_Trailblazer"
	end
	if table.find_value(g_PopsOwnedProducts, "sku", "SURVIVING_MARS_SIGNUP_STEP5") then
		g_TrailblazerSkins.Drone = "Drone_Trailblazer"
		g_TrailblazerSkins.RCRover = "Rover_Trailblazer"
		g_TrailblazerSkins.RCTransport = "RoverTransport_Trailblazer"
		g_TrailblazerSkins.ExplorerRover = "RoverExplorer_Trailblazer"
		g_TrailblazerSkins.SupplyRocket = "Rocket_Trailblazer"
	end
end

if Platform.developer then
	function dbg_AddTrailBlazerSkins()
		g_TrailblazerSkins.Drone = "Drone_Trailblazer"
		g_TrailblazerSkins.RCRover = "Rover_Trailblazer"
		g_TrailblazerSkins.RCTransport = "RoverTransport_Trailblazer"
		g_TrailblazerSkins.ExplorerRover = "RoverExplorer_Trailblazer"
		g_TrailblazerSkins.SupplyRocket = "Rocket_Trailblazer"
	end
end

