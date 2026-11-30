MajorServiceDecayConfig = {
	costGrowth = 1.35,
	-- Index 1 = effectiveness when serviceCount is 0 (next major), etc.
	effectiveness = {1.00, 0.75, 0.50, 0.30, 0.15, 0.08},
	effectivenessFloor = 0.05,
	warnBelow = 0.20,
	estimateFromHours = true,
	estimateCap = 8,
}
