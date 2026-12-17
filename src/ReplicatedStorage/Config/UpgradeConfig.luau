--!strict
-- 4 Core Upgrade Tracks: Mobility, Carry, Base, Gadgets

export type UpgradeTrack = {
	Id: string,
	Category: string,
	Name: string,
	Description: string,
	MaxLevel: number,
	BaseCost: number,
	CostScale: number,
	UnitLabel: string,
}

local UpgradeConfig = {}

UpgradeConfig.Categories = {"Mobility", "Carry", "Base", "Gadgets"}

UpgradeConfig.Upgrades = {
	-- 1. MOBILITY LINE (Speed Lv.1 = $120 for +18% speed -> affordable within ~8-12s of first +15/s relic!)
	Speed = {
		Id = "Speed",
		Category = "Mobility",
		Name = "Cyber Boots",
		Description = "No level cap! Train FREE on any Treadmill or buy upgrades for ever-higher sprint velocity.",
		MaxLevel = 0, -- 0 = unlimited (no level cap)
		BaseCost = 120,
		CostScale = 2.35,
		UnitLabel = "Speed",
	},
	Jetpack = {
		Id = "Jetpack",
		Category = "Mobility",
		Name = "Neon Jetpack",
		Description = "Hover across laser walls & broken bridges (Hold Jump in mid-air). Higher levels add fuel.",
		MaxLevel = 5,
		BaseCost = 1500,
		CostScale = 2.8,
		UnitLabel = "Fuel",
	},

	-- 2. CARRY LINE
	Exoskeleton = {
		Id = "Exoskeleton",
		Category = "Carry",
		Name = "Carry Exoskeleton",
		Description = "Negates heavy relic movement slow (-20% penalty per level; 100% immune at Lv.5).",
		MaxLevel = 5,
		BaseCost = 450,
		CostScale = 2.6,
		UnitLabel = "Negation",
	},
	DualCarry = {
		Id = "DualCarry",
		Category = "Carry",
		Name = "Dual-Carry Rig",
		Description = "Carry 2 relics at the same time — double reward, double heist thrill!",
		MaxLevel = 1,
		BaseCost = 4500,
		CostScale = 1,
		UnitLabel = "Slots",
	},

	-- 3. BASE LINE
	ShieldDuration = {
		Id = "ShieldDuration",
		Category = "Base",
		Name = "Laser Shield Core",
		Description = "Extends laser door lock duration: 60s -> 75s -> 90s -> 105s -> 120s.",
		MaxLevel = 4,
		BaseCost = 600,
		CostScale = 2.8,
		UnitLabel = "Duration",
	},
	AutoTurret = {
		Id = "AutoTurret",
		Category = "Base",
		Name = "Auto Pulse Turret",
		Description = "Defense turret above base door that slows & highlights raiders inside your base.",
		MaxLevel = 3,
		BaseCost = 2200,
		CostScale = 3.2,
		UnitLabel = "Power",
	},
	PedestalSlots = {
		Id = "PedestalSlots",
		Category = "Base",
		Name = "Expand Pedestals",
		Description = "Unlock additional display pedestals (+2 slots per upgrade, up to 8/floor; Rebirth unlocks 2F & 3F).",
		MaxLevel = 10,
		BaseCost = 350,
		CostScale = 2.4,
		UnitLabel = "Slots",
	},

	-- 4. GADGETS LINE (4 Core Troll/Counter + 2 High-Tier Heist Gadgets)
	StunBaton = {
		Id = "StunBaton",
		Category = "Gadgets",
		Name = "Neon Stun Baton",
		Description = "Key [1]: Zap raiders for 2s & force them to drop carried relics! Upgrades reduce cooldown.",
		MaxLevel = 4,
		BaseCost = 250,
		CostScale = 2.6,
		UnitLabel = "CD",
	},
	TripwireTrap = {
		Id = "TripwireTrap",
		Category = "Gadgets",
		Name = "Laser Tripwire Trap",
		Description = "Key [2]: Place at doors or narrow paths — launches raiders skyward with a loud alarm!",
		MaxLevel = 4,
		BaseCost = 400,
		CostScale = 2.6,
		UnitLabel = "CD",
	},
	HoloDecoy = {
		Id = "HoloDecoy",
		Category = "Gadgets",
		Name = "Holo Decoy",
		Description = "Key [3]: Spawn a glowing fake-relic runner & gain 2.5s invisibility to juke chasers!",
		MaxLevel = 4,
		BaseCost = 850,
		CostScale = 2.7,
		UnitLabel = "CD",
	},
	RecallBeacon = {
		Id = "RecallBeacon",
		Category = "Gadgets",
		Name = "Emergency Recall Beacon",
		Description = "Key [4]/[R]: Channel 2.5s to teleport home WITH your relics! (Interrupted if hit.)",
		MaxLevel = 4,
		BaseCost = 1400,
		CostScale = 2.8,
		UnitLabel = "CD",
	},
	OpticalCloak = {
		Id = "OpticalCloak",
		Category = "Gadgets",
		Name = "Optical Stealth Cloak",
		Description = "Activate from Gadgets bar: 5s near-invisible stealth for sneaky base raids!",
		MaxLevel = 3,
		BaseCost = 3600,
		CostScale = 3.0,
		UnitLabel = "CD",
	},
	QuantumGrapple = {
		Id = "QuantumGrapple",
		Category = "Gadgets",
		Name = "Quantum Grapple",
		Description = "Zip rapidly forward across gaps, platforms, or onto fleeing targets!",
		MaxLevel = 3,
		BaseCost = 6000,
		CostScale = 3.0,
		UnitLabel = "CD",
	},
}

UpgradeConfig.OrderedIds = {
	"Speed", "Jetpack",
	"Exoskeleton", "DualCarry",
	"ShieldDuration", "AutoTurret", "PedestalSlots",
	"StunBaton", "TripwireTrap", "HoloDecoy", "RecallBeacon", "OpticalCloak", "QuantumGrapple",
}

function UpgradeConfig.GetCost(upgradeId: string, currentLevel: number): number
	local u = UpgradeConfig.Upgrades[upgradeId]
	if not u then return 999999999 end
	if u.MaxLevel > 0 and currentLevel >= u.MaxLevel then return 0 end
	if upgradeId == "Speed" and currentLevel > 10 then
		local lv10Cost = math.floor(u.BaseCost * (u.CostScale ^ 10))
		local exp = math.min(currentLevel - 10, 60)
		return math.min(1e15, math.floor(lv10Cost * (1.45 ^ exp)))
	end
	return math.floor(u.BaseCost * (u.CostScale ^ currentLevel))
end

-- Compute authoritative WalkSpeed for a player
function UpgradeConfig.GetBaseWalkSpeed(speedLevel: number, isSprinting: boolean, blackoutBuff: boolean): number
	-- Default Roblox WalkSpeed is 16; Lv.1 gives +18% (~18.9) matching GDD Section 2.1!
	local mult = 1
	if speedLevel >= 1 then
		if speedLevel <= 10 then
			mult = 1.18 + (speedLevel - 1) * 0.085
		else
			local extra = speedLevel - 10
			mult = 1.945 + 2.6 * (1 - math.exp(-extra / 40)) + extra * 0.004
		end
	end
	local speed = 17.5 * mult
	if isSprinting then
		speed *= 1.32
	end
	if blackoutBuff then
		speed *= 1.22
	end
	return speed
end

function UpgradeConfig.GetShieldDuration(shieldLevel: number, rebirthLevel: number): number
	return 60 + (shieldLevel * 15) + (rebirthLevel * 5)
end

function UpgradeConfig.GetGadgetCooldown(gadgetId: string, level: number): number
	local base = ({
		StunBaton = 8,
		TripwireTrap = 14,
		HoloDecoy = 18,
		RecallBeacon = 24,
		OpticalCloak = 25,
		QuantumGrapple = 12,
	})[gadgetId] or 15
	return math.max(3, base - math.max(0, level - 1) * 1.8)
end

return UpgradeConfig
