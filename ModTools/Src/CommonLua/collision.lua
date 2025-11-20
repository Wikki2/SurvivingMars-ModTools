SetupVarTable(collision, "collision.")

_AsyncCollideCallbacks = {}

DefineClass.TerrainCollision = {
	__parents = { "Object" },
	flags = { cofComponentCollider = true },
}

function TerrainCollision:Done(done_map)
	if done_map then return end
	assert(not collision.GetTerrainObject(self), "TerrainCollision object must be destroyed by the collision system!")
end
