RegisterMajorServiceDecay = {}

local modName = g_currentModName
local modDirectory = g_currentModDirectory
local specPath = Utils.getFilename("MajorServiceDecay.lua", modDirectory)
local registered = false

local function majorServiceModLoaded()
	if g_modIsLoaded == nil then
		return false
	end
	if g_modIsLoaded["FS22_MajorService"] then
		return true
	end
	-- Support a renamed MajorService folder/zip.
	for name, loaded in pairs(g_modIsLoaded) do
		if loaded and type(name) == "string"
			and string.find(name, "MajorService", 1, true)
			and not string.find(name, "MajorServiceDecay", 1, true) then
			return true
		end
	end
	return false
end

local function typeHasMajorService(typeDef)
	if typeDef == nil or typeDef.specializationsByName == nil then
		return false
	end
	for specName, _ in pairs(typeDef.specializationsByName) do
		if specName == "MajorService"
			or specName == "FS22_MajorService.MajorService"
			or (type(specName) == "string" and string.match(specName, "%.MajorService$") ~= nil) then
			return true
		end
	end
	return false
end

local function ensureSpecRegistered()
	if g_specializationManager:getSpecializationByName("MajorServiceDecay") == nil then
		-- Empty string env matches common FS22 addon pattern (nil can fail class lookup).
		g_specializationManager:addSpecialization("MajorServiceDecay", "MajorServiceDecay", specPath, "")
		print("Mod: register spec MajorServiceDecay")
	end
end

local function injectIntoVehicleTypes()
	local targets = {}
	local msCount = 0

	for typeName, typeDef in pairs(g_vehicleTypeManager:getTypes()) do
		if typeHasMajorService(typeDef) then
			msCount = msCount + 1
			targets[typeName] = typeDef
		end
	end

	-- If MajorService has not tagged types yet (same validateTypes pass / ordering),
	-- use the same Wearable filter it uses.
	if msCount == 0 then
		for typeName, typeDef in pairs(g_vehicleTypeManager:getTypes()) do
			if SpecializationUtil.hasSpecialization(Wearable, typeDef.specializations)
				and not SpecializationUtil.hasSpecialization(Locomotive, typeDef.specializations) then
				targets[typeName] = typeDef
			end
		end
	end

	local added = 0
	local fullName = modName .. ".MajorServiceDecay"
	for typeName, typeDef in pairs(targets) do
		if typeDef.specializationsByName == nil or typeDef.specializationsByName[fullName] == nil then
			g_vehicleTypeManager:addSpecialization(typeName, fullName)
			added = added + 1
		end
	end

	print(string.format(
		"MajorServiceDecay: injected into %d vehicle types (MajorService present on %d)",
		added,
		msCount
	))

	return added > 0
end

function RegisterMajorServiceDecay.init(typeManager)
	if typeManager.typeName ~= "vehicle" then
		return
	end
	if registered then
		return
	end
	if not majorServiceModLoaded() then
		print("MajorServiceDecay: FS22_MajorService not loaded - addon disabled")
		return
	end

	ensureSpecRegistered()
	if injectIntoVehicleTypes() then
		registered = true
	end
end

function RegisterMajorServiceDecay.finalize(typeManager)
	if typeManager.typeName ~= "vehicle" then
		return
	end
	if registered then
		return
	end
	if not majorServiceModLoaded() then
		return
	end

	ensureSpecRegistered()
	if injectIntoVehicleTypes() then
		registered = true
	else
		print("MajorServiceDecay: finalizeTypes inject found no target vehicle types")
	end
end

TypeManager.validateTypes = Utils.appendedFunction(TypeManager.validateTypes, RegisterMajorServiceDecay.init)
TypeManager.finalizeTypes = Utils.prependedFunction(TypeManager.finalizeTypes, RegisterMajorServiceDecay.finalize)
