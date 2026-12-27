--!strict
-- Original Neon Black Market Electronic Bounty System (NO 1-5 stars/pips, NO luck/mutation buffs!)
-- Rolling cash Bounty Pool fuels Black Market Street Cut, Delivery Dividends, Safe Launder Cashout,
-- AI Enforcer Drones, Telegraphed Sky-Lock Lasers, and PvP Bounty Takedowns.

export type BountyTierDef = {
	MinBounty: number,
	Tag: string,
	Color: Color3,
	Accent: Color3,
	StreetCut: number, -- +cash % on Black Market Instant Sell
	DroneCount: number,
	DroneSpeed: number,
	LaserInterval: number, -- 0 = disabled
	BeamHeight: number, -- 0 = no sky beam
	ServerAlert: boolean,
}

local BountyConfig = {}

BountyConfig.MaxBounty = 100000
BountyConfig.LaunderSafeZ = -180 -- Safe Harbor boundary (matches GameConfig.SafeHarborZ)
BountyConfig.LaunderRate = 0.40
BountyConfig.DeliveryDividendRate = 0.15
BountyConfig.TsunamiSurvivalRate = 0.25
BountyConfig.TsunamiSurvivalCap = 2500
BountyConfig.EnforcerFineRate = 0.20
BountyConfig.HeatFreshSeconds = 60
BountyConfig.HeatCooldownRatePerSec = 0.02
BountyConfig.HeatCooldownMinPerSec = 100
BountyConfig.PvPClaimRate = 0.60
BountyConfig.PvPClaimPairCooldownSec = 90
BountyConfig.RaidStealBountyPairCooldownSec = 60
BountyConfig.DroneSafeDespawnSec = 8.0
BountyConfig.DroneHitCooldownSec = 3.5
BountyConfig.LaserRadius = 11.0
BountyConfig.LaserTelegraphSec = 1.6

BountyConfig.GrabAmounts = {
	Legendary = 600,
	Mythic = 2500,
	Secret = 8000,
	Meteor = 8000,
}
BountyConfig.RaidStealAmount = 1800
BountyConfig.StunAssaultAmount = 500

BountyConfig.Tiers = {
	{
		MinBounty = 1,
		Tag = "MARKED",
		Color = Color3.fromRGB(0, 225, 255),
		Accent = Color3.fromRGB(165, 248, 255),
		StreetCut = 0.05,
		DroneCount = 0,
		DroneSpeed = 0,
		LaserInterval = 0,
		BeamHeight = 0,
		ServerAlert = false,
	},
	{
		MinBounty = 1500,
		Tag = "HOT BOUNTY",
		Color = Color3.fromRGB(255, 212, 48),
		Accent = Color3.fromRGB(255, 145, 42),
		StreetCut = 0.12,
		DroneCount = 1,
		DroneSpeed = 26,
		LaserInterval = 0,
		BeamHeight = 0,
		ServerAlert = false,
	},
	{
		MinBounty = 5000,
		Tag = "HIGH TARGET",
		Color = Color3.fromRGB(255, 96, 44),
		Accent = Color3.fromRGB(255, 52, 142),
		StreetCut = 0.22,
		DroneCount = 2,
		DroneSpeed = 34,
		LaserInterval = 8.0,
		BeamHeight = 170,
		ServerAlert = true,
	},
	{
		MinBounty = 15000,
		Tag = "APEX BOUNTY",
		Color = Color3.fromRGB(255, 42, 82),
		Accent = Color3.fromRGB(255, 218, 55),
		StreetCut = 0.35,
		DroneCount = 2,
		DroneSpeed = 42,
		LaserInterval = 5.5,
		BeamHeight = 280,
		ServerAlert = true,
	},
} :: {BountyTierDef}

function BountyConfig.GetTierForBounty(bounty: number): BountyTierDef?
	if bounty ~= bounty or bounty <= 0 then
		return nil
	end
	local chosen: BountyTierDef? = nil
	for _, t in BountyConfig.Tiers do
		if bounty >= t.MinBounty then
			chosen = t
		end
	end
	return chosen
end

function BountyConfig.GetTierIndex(bounty: number): number
	if bounty ~= bounty or bounty <= 0 then
		return 0
	end
	local idx = 0
	for i, t in BountyConfig.Tiers do
		if bounty >= t.MinBounty then
			idx = i
		end
	end
	return idx
end

function BountyConfig.GetGrabBounty(rarity: string, isMeteor: boolean): number
	if isMeteor then
		return BountyConfig.GrabAmounts.Meteor
	end
	return BountyConfig.GrabAmounts[rarity] or 0
end

return BountyConfig
