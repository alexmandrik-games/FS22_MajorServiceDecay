MajorServiceDecay = {}
MajorServiceDecay.dir = g_currentModDirectory
MajorServiceDecay.modName = g_currentModName
MajorServiceDecay.debug = false
MajorServiceDecay.workshopUILoaded = false

local function log(msg)
	if MajorServiceDecay.debug then
		print("---- MajorServiceDecay: " .. tostring(msg))
	end
end

-- MajorService lives in its own mod environment; plain global lookup can fail.
local function getMajorServiceApi()
	if MajorService ~= nil then
		return MajorService
	end
	if _G ~= nil and _G.MajorService ~= nil then
		return _G.MajorService
	end
	local spec = g_specializationManager:getSpecializationByName("MajorService")
	if spec ~= nil then
		if spec.classObject ~= nil then
			return spec.classObject
		end
		if spec.object ~= nil then
			return spec.object
		end
	end
	return nil
end

function MajorServiceDecay.prerequisitesPresent(specializations)
	-- Same vehicle set as MajorService (Wearable, non-locomotive filtered in register).
	return SpecializationUtil.hasSpecialization(Wearable, specializations)
end

function MajorServiceDecay.getEffectiveness(serviceCount)
	local cfg = MajorServiceDecayConfig
	local count = math.max(0, math.floor(serviceCount or 0))
	local tableValue = cfg.effectiveness[count + 1]
	if tableValue ~= nil then
		return tableValue
	end
	return cfg.effectivenessFloor
end

function MajorServiceDecay.estimateServiceCount(vehicle)
	local cfg = MajorServiceDecayConfig
	if not cfg.estimateFromHours then
		return 0
	end

	local lifetime = vehicle.lifetime
	if lifetime == nil and vehicle.spec_wearable ~= nil then
		lifetime = vehicle.spec_wearable.lifetime
	end
	if lifetime == nil or lifetime == 0 then
		return 0
	end

	local ratio = EconomyManager.LIFETIME_OPERATINGTIME_RATIO or 1
	local intervalMs = lifetime * ratio * 3600000
	if intervalMs <= 0 then
		return 0
	end

	local operatingTime = vehicle.operatingTime or 0
	local estimated = math.floor(operatingTime / intervalMs)
	return math.min(estimated, cfg.estimateCap)
end

-- Grow the workshop detail panel downward so injected rows stay on the dark background.
-- Full scrolling would mean replacing the vanilla layout (clip + slider + input); not worth it.
function MajorServiceDecay.fitDetailBoxToContent(workshop)
	if workshop == nil or workshop.detailBox == nil then
		return
	end

	local box = workshop.detailBox
	local layout = workshop.detailsLayout
	if layout ~= nil and layout.invalidateLayout ~= nil then
		layout:invalidateLayout()
	end
	box:updateAbsolutePosition()

	local boxBottom = box.absPosition[2]
	local contentBottom = boxBottom

	local function consider(el)
		if el == nil then
			return
		end
		local row = el.parent or el
		if row.absPosition == nil or row:getIsVisible() == false then
			return
		end
		local bottom = row.absPosition[2]
		if row.margin ~= nil then
			bottom = bottom - (row.margin[4] or 0)
		end
		contentBottom = math.min(contentBottom, bottom)
	end

	consider(workshop.mslServicesText)
	consider(workshop.mslEffText)
	consider(workshop.mslWarnText)

	local overflow = boxBottom - contentBottom
	local padding = 0.005
	if overflow <= 0.0005 then
		return
	end

	-- Cap total growth so a bad measurement cannot stretch the panel forever.
	workshop.mslDetailExtra = workshop.mslDetailExtra or 0
	local maxExtra = 0.10
	local room = maxExtra - workshop.mslDetailExtra
	if room <= 0 then
		return
	end

	local extra = math.min(overflow + padding, room)
	box:setSize(box.size[1], box.size[2] + extra)
	-- Keep the top edge fixed; default origin grows height upward.
	box:setPosition(box.position[1], box.position[2] - extra)

	if layout ~= nil and layout.size ~= nil then
		layout:setSize(layout.size[1], layout.size[2] + extra)
	end

	workshop.mslDetailExtra = workshop.mslDetailExtra + extra
	box:updateAbsolutePosition()
	log(string.format("expanded detailBox by %.4f (total %.4f)", extra, workshop.mslDetailExtra))
end

function MajorServiceDecay.ensureWorkshopUI()
	local workshop = g_workshopScreen
	if workshop == nil or workshop.detailBox == nil then
		return false
	end

	if workshop.mslServicesText ~= nil
		and workshop.mslEffText ~= nil
		and workshop.mslWarnText ~= nil then
		MajorServiceDecay.workshopUILoaded = true
		return true
	end

	local detailsLayout = workshop.detailsLayout
	if detailsLayout == nil then
		for i = 1, #workshop.detailBox.elements do
			if workshop.detailBox.elements[i].profile == "workshopDetailsLayout" then
				detailsLayout = workshop.detailBox.elements[i]
				workshop.detailsLayout = detailsLayout
				break
			end
		end
	end

	if detailsLayout == nil then
		log("workshop detailsLayout not found")
		return false
	end

	-- Re-bind if nodes already exist (e.g. after GUI rebuild) so we never inject twice.
	workshop.mslServicesText = detailsLayout:getDescendantById("mslServicesText")
	workshop.mslEffText = detailsLayout:getDescendantById("mslEffText")
	workshop.mslWarnText = detailsLayout:getDescendantById("mslWarnText")
	if workshop.mslServicesText ~= nil
		and workshop.mslEffText ~= nil
		and workshop.mslWarnText ~= nil then
		MajorServiceDecay.workshopUILoaded = true
		return true
	end

	local xmlFile = loadXMLFile("TempMSL", MajorServiceDecay.dir .. "xml/statusBar.xml")
	if xmlFile == nil or xmlFile == 0 then
		log("failed to load statusBar.xml")
		return false
	end

	g_gui:loadGuiRec(xmlFile, "GUI", detailsLayout, workshop)
	workshop.detailBox:applyScreenAlignment()
	workshop.detailBox:updateAbsolutePosition()
	workshop.mslServicesText = detailsLayout:getDescendantById("mslServicesText")
	workshop.mslEffText = detailsLayout:getDescendantById("mslEffText")
	workshop.mslWarnText = detailsLayout:getDescendantById("mslWarnText")
	delete(xmlFile)

	-- Hide warn row until needed so it does not reserve empty space.
	if workshop.mslWarnText ~= nil and workshop.mslWarnText.parent ~= nil then
		workshop.mslWarnText.parent:setVisible(false)
	end

	MajorServiceDecay.fitDetailBoxToContent(workshop)

	MajorServiceDecay.workshopUILoaded = workshop.mslServicesText ~= nil
		and workshop.mslEffText ~= nil
		and workshop.mslWarnText ~= nil
	log("workshop status UI loaded")

	return MajorServiceDecay.workshopUILoaded
end

function MajorServiceDecay.initSpecialization()
	local schema = Vehicle.xmlSchemaSavegame
	local modName = MajorServiceDecay.modName
	schema:register(
		XMLValueType.INT,
		"vehicles.vehicle(?)." .. modName .. ".MajorServiceDecay#serviceCount",
		"Completed major service count"
	)
	schema:register(
		XMLValueType.BOOL,
		"vehicles.vehicle(?)." .. modName .. ".MajorServiceDecay#estimated",
		"Whether service count was estimated from hours"
	)

	WorkshopScreen.onListSelectionChanged = Utils.appendedFunction(
		WorkshopScreen.onListSelectionChanged,
		MajorServiceDecay.onListSelectionChanged
	)

	MajorServiceDecay.ensureWorkshopUI()
end

function MajorServiceDecay.registerOverwrittenFunctions(vehicleType)
	SpecializationUtil.registerOverwrittenFunction(vehicleType, "getServiceCost", MajorServiceDecay.getServiceCost)
	SpecializationUtil.registerOverwrittenFunction(vehicleType, "serviceVehicle", MajorServiceDecay.serviceVehicle)
end

function MajorServiceDecay.registerEventListeners(vehicleType)
	local listeners = {
		"onLoad",
		"onLoadFinished",
		"saveToXMLFile",
		"onReadStream",
		"onWriteStream",
	}
	for _, name in ipairs(listeners) do
		SpecializationUtil.registerEventListener(vehicleType, name, MajorServiceDecay)
	end
end

function MajorServiceDecay:onLoad(savegame)
	local spec = {}
	self.spec_majorServiceDecay = spec
	spec.serviceCount = 0
	spec.estimated = false
	spec.skipNextApply = false
	spec.pendingLastServiceAt = nil
end

function MajorServiceDecay:onLoadFinished(savegame)
	local spec = self.spec_majorServiceDecay
	if spec == nil then
		return
	end

	local loaded = false
	if savegame ~= nil then
		local key = savegame.key .. "." .. MajorServiceDecay.modName .. ".MajorServiceDecay"
		local count = savegame.xmlFile:getValue(key .. "#serviceCount")
		if count ~= nil then
			spec.serviceCount = count
			local estimated = savegame.xmlFile:getValue(key .. "#estimated")
			spec.estimated = estimated == true
			loaded = true
			log("loaded serviceCount=" .. tostring(count))
		end
	end

	if not loaded then
		spec.serviceCount = MajorServiceDecay.estimateServiceCount(self)
		spec.estimated = spec.serviceCount > 0
		log("estimated serviceCount=" .. tostring(spec.serviceCount))
	end
end

function MajorServiceDecay:saveToXMLFile(xmlFile, key)
	local spec = self.spec_majorServiceDecay
	if spec == nil then
		return
	end
	xmlFile:setValue(key .. "#serviceCount", spec.serviceCount or 0)
	xmlFile:setValue(key .. "#estimated", spec.estimated == true)
end

function MajorServiceDecay:onReadStream(streamId, connection)
	local spec = self.spec_majorServiceDecay
	if spec == nil then
		return
	end
	if connection:getIsServer() then
		spec.serviceCount = streamReadInt32(streamId)
		spec.estimated = streamReadBool(streamId)
	end
end

function MajorServiceDecay:onWriteStream(streamId, connection)
	local spec = self.spec_majorServiceDecay
	if spec == nil then
		return
	end
	if not connection:getIsServer() then
		streamWriteInt32(streamId, spec.serviceCount or 0)
		streamWriteBool(streamId, spec.estimated == true)
	end
end

function MajorServiceDecay:getServiceCost(superFunc)
	local base = superFunc(self)
	local spec = self.spec_majorServiceDecay
	local count = 0
	if spec ~= nil then
		count = spec.serviceCount or 0
	end
	local growth = MajorServiceDecayConfig.costGrowth or 1.35
	return base * (growth ^ count)
end

function MajorServiceDecay:serviceVehicle(superFunc)
	local spec = self.spec_majorServiceDecay
	local ms = self.MajorService
	if spec == nil or ms == nil then
		superFunc(self)
		return
	end

	-- WearableMajorServiceEvent runs serviceVehicle on the server, then broadcasts
	-- and runs it again on clients. In SP / listen-server host both paths share the
	-- same vehicle object. Use a one-shot skip flag (not operatingTime) so a real
	-- second major at the same hour — possible when E < 50% keeps the button enabled —
	-- is not mistaken for that echo.
	if spec.skipNextApply then
		spec.skipNextApply = false
		superFunc(self)
		if spec.pendingLastServiceAt ~= nil then
			ms.lastServiceAt = spec.pendingLastServiceAt
		end
		MajorServiceDecay.refreshWorkshopAfterService(self)
		return
	end

	local operatingTime = self.operatingTime or 0
	local effectiveness = MajorServiceDecay.getEffectiveness(spec.serviceCount)
	local oldLast = ms.lastServiceAt or 0

	-- Let MajorService update UI/dirty flags, then apply partial hour reset.
	superFunc(self)

	local newLast = operatingTime - (operatingTime - oldLast) * (1 - effectiveness)
	ms.lastServiceAt = newLast
	spec.pendingLastServiceAt = newLast
	spec.serviceCount = (spec.serviceCount or 0) + 1
	spec.estimated = false

	-- Only set when this process also has a client (SP / listen host); dedicated
	-- servers never receive the echo on the same object.
	if g_server ~= nil and g_client ~= nil then
		spec.skipNextApply = true
	end

	if self.spec_wearable ~= nil and self.spec_wearable.dirtyFlag ~= nil then
		self:raiseDirtyFlags(self.spec_wearable.dirtyFlag)
	end

	MajorServiceDecay.refreshWorkshopAfterService(self)

	log(string.format(
		"serviced E=%.2f count=%d lastServiceAt=%.0f",
		effectiveness,
		spec.serviceCount,
		newLast
	))
end

function MajorServiceDecay.refreshWorkshopAfterService(vehicle)
	local workshop = g_workshopScreen
	if workshop == nil or workshop.vehicle ~= vehicle then
		return
	end

	local ms = vehicle.MajorService
	local operatingTime = vehicle.operatingTime or 0
	local lifetime = vehicle.lifetime
	if lifetime == nil and vehicle.spec_wearable ~= nil then
		lifetime = vehicle.spec_wearable.lifetime
	end
	local msApi = getMajorServiceApi()
	if ms ~= nil and ms.lastServiceAt ~= nil and msApi ~= nil then
		if msApi.setLastServiceText ~= nil then
			msApi:setLastServiceText(ms.lastServiceAt)
		end
		if msApi.setNextServiceText ~= nil then
			msApi:setNextServiceText(ms.lastServiceAt, operatingTime, lifetime)
		end
	end

	if workshop.serviceButton ~= nil and vehicle.getServiceCost ~= nil then
		workshop.serviceButton:setText(string.format(
			g_i18n:getText("ui_major_service_button"),
			g_i18n:formatMoney(vehicle:getServiceCost(), 0, true, true)
		))
	end

	MajorServiceDecay.updateWorkshopUI(vehicle)

	if workshop.sellButton ~= nil and workshop.sellButton.parent ~= nil then
		workshop.sellButton.parent:invalidateLayout()
	end
end

function MajorServiceDecay.updateWorkshopUI(vehicle)
	if not MajorServiceDecay.ensureWorkshopUI() then
		return
	end

	local workshop = g_workshopScreen
	local servicesText = workshop.mslServicesText
	local effText = workshop.mslEffText
	local warnText = workshop.mslWarnText
	if servicesText == nil or effText == nil or warnText == nil then
		return
	end

	if vehicle == nil or vehicle.spec_majorServiceDecay == nil then
		servicesText:setText("-")
		effText:setText("-")
		warnText:setText("")
		return
	end

	local spec = vehicle.spec_majorServiceDecay
	local count = spec.serviceCount or 0
	if spec.estimated then
		servicesText:setText(string.format(g_i18n:getText("ui_msl_services_estimated"), count))
	else
		servicesText:setText(tostring(count))
	end

	local effectiveness = MajorServiceDecay.getEffectiveness(count)
	local pct = math.floor(effectiveness * 100 + 0.5)
	effText:setText(string.format(g_i18n:getText("ui_msl_effectiveness_value"), pct))

	local warnRow = warnText.parent
	local showWarn = effectiveness < (MajorServiceDecayConfig.warnBelow or 0.20)
	if showWarn then
		warnText:setText(g_i18n:getText("ui_msl_warn_uneconomical"))
		if warnRow ~= nil then
			warnRow:setVisible(true)
		end
		MajorServiceDecay.fitDetailBoxToContent(workshop)
	else
		warnText:setText("")
		if warnRow ~= nil then
			warnRow:setVisible(false)
		end
	end
end

function MajorServiceDecay.onListSelectionChanged(workshopScreen, ...)
	local vehicle = g_workshopScreen.vehicle
	MajorServiceDecay.updateWorkshopUI(vehicle)
	if g_workshopScreen.sellButton ~= nil and g_workshopScreen.sellButton.parent ~= nil then
		g_workshopScreen.sellButton.parent:invalidateLayout()
	end
end
