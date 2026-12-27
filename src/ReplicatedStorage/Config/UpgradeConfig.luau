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
	LevelCosts: {number}?,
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
		Description = "Hover across laser walls & broken bridges (Hold Jump in mid-air). Up to Lv.15 for massive fuel capacity.",
		MaxLevel = 15,
		BaseCost = 2000,
		CostScale = 9.0,
		LevelCosts = {
			2000, 18000, 160000, 1500000, 14000000,
			130000000, 1200000000, 11000000000, 100000000000, 950000000000,
			9000000000000, 85000000000000, 800000000000000, 7500000000000000, 70000000000000000,
		},
		UnitLabel = "Fuel",
	},

	-- 2. CARRY LINE
	Exoskeleton = {
		Id = "Exoskeleton",
		Category = "Carry",
		Name = "Carry Exoskeleton",
		Description = "Lv.1-5 negate carry slow (-20%/lv). Lv.6-15 unlock Heavy-Haul Sprint Boost (+3.5%/lv up to +35% while carrying!).",
		MaxLevel = 15,
		BaseCost = 600,
		CostScale = 8.5,
		LevelCosts = {
			600, 5000, 42000, 360000, 3200000,
			30000000, 280000000, 2600000000, 24000000000, 220000000000,
			2000000000000, 18000000000000, 165000000000000, 1500000000000000, 14000000000000000,
		},
		UnitLabel = "Boost",
	},
	CarryCapacity = {
		Id = "CarryCapacity",
		Category = "Carry",
		Name = "Carry Capacity Rig",
		Description = "Carry way more relics per run! +1 Carry Slot per level up to 13 base slots (15 with Extra Carry Pass).",
		MaxLevel = 12,
		BaseCost = 500,
		CostScale = 10.0,
		LevelCosts = {
			500, 5000, 45000, 450000, 4500000, 50000000,
			600000000, 7500000000, 100000000000, 1500000000000, 25000000000000, 500000000000000,
		},
		UnitLabel = "Slots",
	},

	-- 3. BASE LINE
	ShieldDuration = {
		Id = "ShieldDuration",
		Category = "Base",
		Name = "Laser Shield Core",
		Description = "Extends laser door lock by +15s per level (60s up to 285s at Lv.15 + Rebirth/Pass bonuses!).",
		MaxLevel = 15,
		BaseCost = 1000,
		CostScale = 8.8,
		LevelCosts = {
			1000, 8000, 65000, 550000, 5000000,
			45000000, 400000000, 3500000000, 32000000000, 300000000000,
			2800000000000, 25000000000000, 220000000000000, 2000000000000000, 18000000000000000,
		},
		UnitLabel = "Duration",
	},
	PedestalSlots = {
		Id = "PedestalSlots",
		Category = "Base",
		Name = "Expand Pedestals",
		Description = "Unlock +2 display pedestals per level (R0: Lv.2/8 · R1: Lv.6/16 · R2+: Lv.10/24). Scales to endgame pricing!",
		MaxLevel = 10,
		BaseCost = 500,
		CostScale = 10.0,
		LevelCosts = {
			500, 4000, 35000, 350000, 4000000,
			55000000, 800000000, 15000000000, 350000000000, 10000000000000,
		},
		UnitLabel = "Slots",
	},
	VaultOverclock = {
		Id = "VaultOverclock",
		Category = "Base",
		Name = "Vault Power Core",
		Description = "Overclocks ALL base pedestals for +15% permanent income per level (up to 4.0x at Lv.20!). Persists through Rebirth!",
		MaxLevel = 20,
		BaseCost = 2500,
		CostScale = 7.5,
		LevelCosts = {
			2500, 14000, 80000, 480000, 3000000,
			20000000, 140000000, 1000000000, 7500000000, 55000000000,
			420000000000, 3200000000000, 25000000000000, 200000000000000, 1600000000000000,
			12000000000000000, 60000000000000000, 180000000000000000, 450000000000000000, 1000000000000000000,
		},
		UnitLabel = "Mult",
	},

	-- 4. GADGETS LINE (3 Core High-Identity Heist & Counter Gadgets)
	StunBaton = {
		Id = "StunBaton",
		Category = "Gadgets",
		Name = "Neon Stun Baton",
		Description = "Key [1]: Zap raiders & return stolen loot! Upgrades boost reach (17->32m), stun (2.0->3.5s) & cut CD to 1.5s.",
		MaxLevel = 15,
		BaseCost = 250,
		CostScale = 9.0,
		LevelCosts = {
			250, 1500, 12000, 100000, 900000,
			8000000, 75000000, 700000000, 6500000000, 60000000000,
			550000000000, 5000000000000, 45000000000000, 450000000000000, 5000000000000000,
		},
		UnitLabel = "Power",
	},
	OpticalCloak = {
		Id = "OpticalCloak",
		Category = "Gadgets",
		Name = "Optical Stealth Cloak",
		Description = "Key [2]: Near-invisible stealth! Upgrades extend duration (5.0s -> 13.4s) & cut CD down to 5s! (No stolen loot.)",
		MaxLevel = 15,
		BaseCost = 4000,
		CostScale = 8.5,
		LevelCosts = {
			4000, 35000, 300000, 2800000, 25000000,
			220000000, 2000000000, 18000000000, 160000000000, 1500000000000,
			14000000000000, 125000000000000, 1100000000000000, 6000000000000000, 25000000000000000,
		},
		UnitLabel = "Stealth",
	},
	QuantumGrapple = {
		Id = "QuantumGrapple",
		Category = "Gadgets",
		Name = "Quantum Grapple",
		Description = "Key [3]: Zip forward across gaps! Upgrades boost launch power (92->152), range (48->94m) & cut CD to 2s!",
		MaxLevel = 15,
		BaseCost = 7500,
		CostScale = 8.8,
		LevelCosts = {
			7500, 65000, 550000, 5000000, 45000000,
			400000000, 3600000000, 32000000000, 300000000000, 2800000000000,
			25000000000000, 225000000000000, 2000000000000000, 10000000000000000, 50000000000000000,
		},
		UnitLabel = "Thrust",
	},
}

UpgradeConfig.OrderedIds = {
	"Speed", "Jetpack",
	"Exoskeleton", "CarryCapacity",
	"ShieldDuration", "PedestalSlots", "VaultOverclock",
	"StunBaton", "OpticalCloak", "QuantumGrapple",
}

function UpgradeConfig.GetCost(upgradeId: string, currentLevel: number): number
	local u = UpgradeConfig.Upgrades[upgradeId]
	if not u then return 999999999 end
	if u.MaxLevel > 0 and currentLevel >= u.MaxLevel then return 0 end
	if u.LevelCosts and u.LevelCosts[currentLevel + 1] then
		return u.LevelCosts[currentLevel + 1]
	end
	if upgradeId == "Speed" and currentLevel > 10 then
		local lv10Cost = math.floor(u.BaseCost * (u.CostScale ^ 10))
		local exp = math.min(currentLevel - 10, 60)
		return math.min(1e15, math.floor(lv10Cost * (1.45 ^ exp)))
	end
	return math.floor(u.BaseCost * (u.CostScale ^ currentLevel))
end

-- Compute authoritative WalkSpeed for a player (capped below Gold wave speed 102 stud/s)
function UpgradeConfig.GetBaseWalkSpeed(speedLevel: number, isSprinting: boolean): number
	-- Base walk speed is 17.5; Lv.1 gives +18% (20.65 walk / 27.26 sprint).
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
	return math.min(isSprinting and 95 or 72, speed)
end

function UpgradeConfig.GetSpeedTrainRequired(speedLevel: number): number
	return 10 + speedLevel * 8
end

function UpgradeConfig.GetShieldDuration(shieldLevel: number, rebirthLevel: number): number
	return 60 + (shieldLevel * 15) + (rebirthLevel * 5)
end

function UpgradeConfig.GetVaultOverclockMultiplier(overclockLevel: number): number
	return 1 + math.max(0, overclockLevel) * 0.15
end

function UpgradeConfig.GetStunBatonStats(level: number): (number, number)
	local extra = math.max(0, level - 1)
	local reach = math.min(32, 17 + extra * 1.0)
	local stunSec = math.min(3.5, 2.0 + extra * 0.10)
	return reach, stunSec
end

function UpgradeConfig.GetCloakDuration(level: number, hasRaidUtility: boolean): number
	local extra = math.max(0, level - 1)
	return 5.0 + extra * 0.6 + (hasRaidUtility and 1.5 or 0)
end

function UpgradeConfig.GetGrappleStats(level: number): (number, number)
	local extra = math.max(0, level - 1)
	local vel = math.min(152, 92 + extra * 4.0)
	local dist = math.min(94, 48 + extra * 3.0)
	return vel, dist
end

function UpgradeConfig.GetGadgetCooldown(gadgetId: string, level: number): number
	local extra = math.max(0, level - 1)
	if gadgetId == "StunBaton" then
		return math.max(1.5, 8.0 - extra * 0.46)
	elseif gadgetId == "OpticalCloak" then
		return math.max(5.0, 25.0 - extra * 1.40)
	elseif gadgetId == "QuantumGrapple" then
		return math.max(2.0, 12.0 - extra * 0.70)
	end
	return math.max(2.0, 15.0 - extra * 0.8)
end

function UpgradeConfig.GetEffectiveGadgetCooldown(gadgetId: string, level: number, ownedPasses: {[string]: boolean}?): number
	local cd = UpgradeConfig.GetGadgetCooldown(gadgetId, level)
	if ownedPasses then
		if ownedPasses.RaidUtility then
			cd *= 0.80
		end
		if ownedPasses.StarterPack and gadgetId == "StunBaton" then
			cd *= 0.85
		end
	end
	return math.max(1.0, math.floor(cd * 10 + 0.5) / 10)
end

return UpgradeConfig
