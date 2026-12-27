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
	CarryCapacity = {
		Id = "CarryCapacity",
		Category = "Carry",
		Name = "Carry Capacity Rig",
		Description = "Carry more relics per run: Lv.1 = 2 slots ($500), Lv.2 = 3 slots ($3.5K), Lv.3 = 4 slots ($18K)!",
		MaxLevel = 3,
		BaseCost = 500,
		CostScale = 1,
		LevelCosts = {500, 3500, 18000},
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
	PedestalSlots = {
		Id = "PedestalSlots",
		Category = "Base",
		Name = "Expand Pedestals",
		Description = "Unlock +2 display pedestals per level (R0: max Lv.2/8 · R1: Lv.6/16 · R2+: Lv.10/24).",
		MaxLevel = 10,
		BaseCost = 350,
		CostScale = 2.4,
		UnitLabel = "Slots",
	},

	-- 4. GADGETS LINE (3 Core High-Identity Heist & Counter Gadgets)
	StunBaton = {
		Id = "StunBaton",
		Category = "Gadgets",
		Name = "Neon Stun Baton",
		Description = "Key [1]: Zap raiders for 2s & return stolen loot in one hit! Upgrades reduce cooldown.",
		MaxLevel = 4,
		BaseCost = 250,
		CostScale = 2.6,
		UnitLabel = "CD",
	},
	OpticalCloak = {
		Id = "OpticalCloak",
		Category = "Gadgets",
		Name = "Optical Stealth Cloak",
		Description = "Key [2]: 5s near-invisible stealth to slip past guards & scout bases! (Disabled while carrying stolen loot.)",
		MaxLevel = 3,
		BaseCost = 3600,
		CostScale = 3.0,
		UnitLabel = "CD",
	},
	QuantumGrapple = {
		Id = "QuantumGrapple",
		Category = "Gadgets",
		Name = "Quantum Grapple",
		Description = "Key [3]: Zip rapidly forward across gaps & platforms! (Disabled while carrying stolen loot.)",
		MaxLevel = 3,
		BaseCost = 6000,
		CostScale = 3.0,
		UnitLabel = "CD",
	},
}

UpgradeConfig.OrderedIds = {
	"Speed", "Jetpack",
	"Exoskeleton", "CarryCapacity",
	"ShieldDuration", "PedestalSlots",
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

function UpgradeConfig.GetGadgetCooldown(gadgetId: string, level: number): number
	local base = ({
		StunBaton = 8,
		OpticalCloak = 25,
		QuantumGrapple = 12,
	})[gadgetId] or 15
	return math.max(3, base - math.max(0, level - 1) * 1.8)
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
	return math.max(1.8, math.floor(cd * 10 + 0.5) / 10)
end

return UpgradeConfig
