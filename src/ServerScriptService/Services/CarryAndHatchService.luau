--!strict
-- Overhead Relic Carry (Dual/Triple Support), 3-Second Laser De-Rust Hatch, Pedestal Placement & Index Unlocking

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local HttpService = game:GetService("HttpService")

local RelicConfig = require(RS.Config.RelicConfig)
local MutationConfig = require(RS.Config.MutationConfig)
local GameConfig = require(RS.Config.GameConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local BountyConfig = require(RS.Config.BountyConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local BountyService = require(script.Parent.BountyService)
local Analytics = require(SSS:WaitForChild("Analytics"))

export type CarriedEntry = {
	Uid: string,
	RelicId: string,
	Mutations: {string},
	IsRustShell: boolean,
	Zone: string,
	StolenFromUserId: number?,
	StolenFromSlot: number?,
	InsurancePaid: boolean?,
	BountyAwarded: boolean?,
}

local CarryAndHatchService = {}

local carriedByUser: {[number]: {CarriedEntry}} = {}
local hatchingByUser: {[number]: boolean} = {}
local pendingHatchByUser: {[number]: CarriedEntry} = {}
local lastDroppedItemByUser: {[number]: {Item: CarriedEntry, WorldModel: Model?, DroppedAt: number}} = {}
local raidStealCallback: ((thief: Player, baseIndex: number, slotIndex: number) -> boolean)? = nil
local stolenCarryCallback: ((thief: Player) -> ())? = nil
local relicGrabbedCallback: ((player: Player, grabPos: Vector3) -> ())? = nil

function CarryAndHatchService.SetRaidStealHandler(fn: (thief: Player, baseIndex: number, slotIndex: number) -> boolean)
	raidStealCallback = fn
end

function CarryAndHatchService.SetStolenCarryHandler(fn: (thief: Player) -> ())
	stolenCarryCallback = fn
end

function CarryAndHatchService.SetRelicGrabbedHandler(fn: (player: Player, grabPos: Vector3) -> ())
	relicGrabbedCallback = fn
end

function CarryAndHatchService.IsCarryingStolen(player: Player): boolean
	local list = carriedByUser[player.UserId]
	if not list then return false end
	for _, entry in list do
		if entry.StolenFromUserId ~= nil then
			return true
		end
	end
	return false
end

function CarryAndHatchService.GetMaxCarrySlots(prof: DataProfileService.PlayerProfile): number
	local carryLv = math.clamp(prof.Upgrades.CarryCapacity or 0, 0, 3)
	local slots = 1 + carryLv
	if prof.OwnedPasses.ExtraCarry then
		slots += 1
	end
	return slots
end

function CarryAndHatchService.GetCarried(player: Player): {CarriedEntry}
	local list = carriedByUser[player.UserId]
	if not list then
		list = {}
		carriedByUser[player.UserId] = list
	end
	return list
end

function CarryAndHatchService.GetCarrySlowPenalty(player: Player): number
	local list = carriedByUser[player.UserId]
	if not list or #list == 0 then return 0 end
	local penalty = 0
	for _, entry in list do
		local def = RelicConfig.ById[entry.RelicId]
		penalty += def and def.WeightSlow or 0.05
		if entry.StolenFromUserId ~= nil then
			penalty += 0.10
		end
	end
	return math.min(0.50, penalty)
end

function CarryAndHatchService.GetLastDroppedForRescue(player: Player)
	local rec = lastDroppedItemByUser[player.UserId]
	if not rec then
		return nil
	end
	if not rec.WorldModel or not rec.WorldModel.Parent or (workspace:GetServerTimeNow() - rec.DroppedAt) > 15 then
		lastDroppedItemByUser[player.UserId] = nil
		return nil
	end
	return rec
end

function CarryAndHatchService.ClearLastDroppedForRescue(player: Player)
	lastDroppedItemByUser[player.UserId] = nil
end

function CarryAndHatchService.RefreshOverheadVisuals(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end

	local old = char:FindFirstChild("CarriedRelicsVisual")
	if old then old:Destroy() end

	local list = CarryAndHatchService.GetCarried(player)
	local carryingStolen = CarryAndHatchService.IsCarryingStolen(player)
	root:SetAttribute("CarriedCount", #list)
	root:SetAttribute("CarryingStolen", carryingStolen)
	root:SetAttribute("GadgetsBanned", carryingStolen)

	if #list == 0 then
		MovementAuthorityService.ApplyAuthorizedStats(player)
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "CarriedRelicsVisual"
	folder.Parent = char

	for idx, entry in list do
		local vis = RelicSpawnerService.BuildRelicVisual(entry.RelicId, entry.Mutations, entry.IsRustShell, true)
		vis.Name = "Carried_" .. idx
		local primary = vis.PrimaryPart :: BasePart
		local offset = CFrame.new(0, 4.6 + (idx - 1) * 3.1, 0)
		vis:PivotTo(root.CFrame * offset)

		-- Unanchor & weld all parts cleanly to HumanoidRootPart so it bobs overhead smoothly!
		for _, p in vis:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = false
				p.CanCollide = false
				p.Massless = true
				local w = Instance.new("WeldConstraint")
				w.Part0 = root
				w.Part1 = p
				w.Parent = p
			end
		end
		vis.Parent = folder
	end

	MovementAuthorityService.ApplyAuthorizedStats(player)
end

function CarryAndHatchService.UnlockIndexEntry(player: Player, relicId: string, mutations: {string})
	local prof = DataProfileService.GetProfile(player)
	if not prof then return end
	local keys = {relicId}
	for _, mut in mutations do
		table.insert(keys, relicId .. "_" .. mut)
	end
	local oldCount = prof.IndexCount
	local added = false
	for _, k in keys do
		if not prof.Index[k] then
			prof.Index[k] = true
			prof.IndexCount += 1
			added = true
		end
	end
	if added then
		for _, ms in GameConfig.IndexMilestones do
			if oldCount < ms.Count and prof.IndexCount >= ms.Count then
				DataProfileService.Notify(player, string.format("INDEX MILESTONE (%d)! +%d%% Income & +%d%% Luck PERMANENT!", ms.Count, math.floor(ms.IncomeBonus * 100), math.floor(ms.LuckBonus * 100)), "Success", 5)
			end
		end
	end
end

-- Display a relic visually on a base pedestal
function CarryAndHatchService.RenderPedestalItem(base: Model, slotIndex: number, item: DataProfileService.RelicItem?)
	local peds = base:FindFirstChild("Pedestals")
	local ped = peds and peds:FindFirstChild("Pedestal_" .. slotIndex)
	if not ped then return end

	local old = ped:FindFirstChild("DisplayedRelic")
	if old then old:Destroy() end

	local plinth = ped:FindFirstChild("Plinth") :: BasePart?
	local trim = ped:FindFirstChild("PlinthTrim") :: BasePart?
	local anchor = ped:FindFirstChild("DisplayAnchor") :: BasePart?
	local prompt = plinth and plinth:FindFirstChild("PedestalPrompt") :: ProximityPrompt?
	local title, rate, bank, stroke = BaseService.GetPedestalLabels(ped)

	if not item then
		if prompt then
			prompt.ActionText = "Place Relic"
			prompt.ObjectText = "Pedestal #" .. slotIndex
		end
		if title then
			local unlocked = ped:GetAttribute("Unlocked") == true
			title.Text = unlocked and ("SLOT #" .. slotIndex .. " (EMPTY)") or ("SLOT #" .. slotIndex .. " (LOCKED)")
			title.TextColor3 = unlocked and Color3.fromRGB(235, 244, 255) or Color3.fromRGB(150, 160, 185)
		end
		if rate then rate.Text = "Place Relic Here" end
		if bank then bank.Text = "$0" end
		return
	end

	local def = RelicConfig.ById[item.RelicId] or RelicConfig.Relics[1]
	local rarityColor = GameConfig.RarityColors[def.Rarity] or Color3.fromRGB(0, 235, 255)

	if anchor then
		local vis = RelicSpawnerService.BuildRelicVisual(item.RelicId, item.Mutations, false, GameConfig.RarityRank[def.Rarity] >= 4)
		vis.Name = "DisplayedRelic"
		vis:PivotTo(anchor.CFrame)
		vis.Parent = ped
	end
	if trim then trim.Color = rarityColor end
	if stroke then stroke.Color = rarityColor end
	if title then
		title.Text = def.Name .. " " .. FormatUtil.FormatMutations(item.Mutations)
		title.TextColor3 = rarityColor
	end
	if prompt then
		prompt.ActionText = "Pick Up / Steal"
		prompt.ObjectText = def.Name .. " (" .. def.Rarity .. ")"
	end
end

function CarryAndHatchService.RestorePlayerPedestals(player: Player)
	local base = BaseService.GetPlayerBaseModel(player)
	local prof = DataProfileService.GetProfile(player)
	if not base or not prof then return end
	for slotKey, pData in prof.Pedestals do
		local slotNum = tonumber(slotKey)
		if slotNum and pData and pData.Item then
			CarryAndHatchService.RenderPedestalItem(base, slotNum, pData.Item)
		end
	end
end

local function findFirstEmptyUnlockedSlot(prof: DataProfileService.PlayerProfile): number?
	local unlocked = BaseService.GetUnlockedSlotCount(prof)
	for s = 1, unlocked do
		local k = tostring(s)
		if not prof.Pedestals[k] or not prof.Pedestals[k].Item then
			return s
		end
	end
	return nil
end

function CarryAndHatchService.AddCarriedRelic(player: Player, entry: CarriedEntry): boolean
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end
	local list = CarryAndHatchService.GetCarried(player)
	local maxSlots = CarryAndHatchService.GetMaxCarrySlots(prof)
	if #list >= maxSlots then
		DataProfileService.Notify(player, string.format("Hands full (%d/%d)! Deliver to your Base or upgrade Carry Capacity!", #list, maxSlots), "Warning", 3)
		return false
	end

	table.insert(list, entry)
	if entry.StolenFromUserId ~= nil and stolenCarryCallback then
		stolenCarryCallback(player)
	end
	CarryAndHatchService.RefreshOverheadVisuals(player)

	-- Server-wide announcement if grabbing a Mythic or Secret!
	local def = RelicConfig.ById[entry.RelicId]
	if def and not entry.BountyAwarded and entry.StolenFromUserId == nil then
		local grabAmt = BountyConfig.GetGrabBounty(def.Rarity, entry.Zone == "Meteor")
		if grabAmt > 0 then
			entry.BountyAwarded = true
			BountyService.AddBounty(player, grabAmt, def.Name)
		end
	end
	if def and def.Rarity == "Secret" then
		DataProfileService.Broadcast("SECRET ALERT! " .. player.DisplayName .. " grabbed " .. def.Name .. "! INTERCEPT THEM!", "Secret", 6)
		DataProfileService.FireVFX(nil, "SecretSkyBurst", def.Name)
	elseif def and def.Rarity == "Mythic" then
		DataProfileService.Broadcast("MYTHIC HEIST! " .. player.DisplayName .. " is carrying a MYTHIC relic!", "Banner", 5)
	end

	DataProfileService.AdvanceOnboarding(player, 2)

	DataProfileService.SyncClient(player)
	return true
end

local function payRaidCashInsuranceIfStolen(entry: CarriedEntry)
	local victimId = entry.StolenFromUserId
	if not victimId then return end
	local victimProf = DataProfileService.GetProfileByUserId(victimId)
	if not victimProf then return end
	local val = FormatUtil.GetRelicMarketValue(entry.RelicId, entry.Mutations)
	local cashComp = math.max(25, math.floor(val * GameConfig.CashInsuranceRate))
	victimProf.Coins += cashComp
	victimProf.TotalEarned += cashComp
	local victim = Players:GetPlayerByUserId(victimId)
	if victim then
		local def = RelicConfig.ById[entry.RelicId]
		Analytics.LogSource(victim, "Coins", cashComp, victimProf.Coins, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "RaidCashInsurance")
		DataProfileService.Notify(victim, string.format("25%% Raid Insurance: +%s Cash for stolen %s!", FormatUtil.Cash(cashComp), def and def.Name or "Relic"), "Info", 4.5)
		DataProfileService.SyncClient(victim)
	end
end

-- One-hit intercept / thief death / thief disconnect: immediately send stolen relics back to original owner's pedestal!
function CarryAndHatchService.ReturnStolenRelics(thief: Player, reason: string?): number
	local list = carriedByUser[thief.UserId]
	if not list or #list == 0 then return 0 end

	local char = thief.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local thiefOrigin = root and root.Position or Vector3.new(0, 4, -20)
	local returned = 0

	for i = #list, 1, -1 do
		local entry = list[i]
		if entry.StolenFromUserId ~= nil then
			table.remove(list, i)
			returned += 1

			local ownerId = entry.StolenFromUserId :: number
			local owner = Players:GetPlayerByUserId(ownerId)
			local ownerProf = DataProfileService.GetProfileByUserId(ownerId)
			local ownerBase = owner and BaseService.GetPlayerBaseModel(owner) or nil
			local def = RelicConfig.ById[entry.RelicId]
			local relicName = def and def.Name or "Relic"

			if owner and ownerProf then
				local item: DataProfileService.RelicItem = {
					Uid = entry.Uid,
					RelicId = entry.RelicId,
					Mutations = entry.Mutations,
				}
				local targetSlot: number? = nil
				local origSlot = entry.StolenFromSlot
				if ownerBase and origSlot and origSlot >= 1 then
					local k = tostring(origSlot)
					if not ownerProf.Pedestals[k] or not ownerProf.Pedestals[k].Item then
						ownerProf.Pedestals[k] = {Item = item, StoredCash = 0}
						CarryAndHatchService.RenderPedestalItem(ownerBase, origSlot, item)
						targetSlot = origSlot
					end
				end
				if not targetSlot and ownerBase then
					local openSlot = findFirstEmptyUnlockedSlot(ownerProf)
					if openSlot then
						ownerProf.Pedestals[tostring(openSlot)] = {Item = item, StoredCash = 0}
						CarryAndHatchService.RenderPedestalItem(ownerBase, openSlot, item)
						targetSlot = openSlot
					end
				end
				if not targetSlot then
					table.insert(ownerProf.Inventory, item)
				end

				local targetPos = thiefOrigin
				if ownerBase then
					local peds = ownerBase:FindFirstChild("Pedestals")
					local ped = targetSlot and peds and peds:FindFirstChild("Pedestal_" .. targetSlot)
					local anchor = ped and ped:FindFirstChild("DisplayAnchor") :: BasePart?
					local spawnPad = ownerBase:FindFirstChild("SpawnPad") :: BasePart?
					if anchor then
						targetPos = anchor.Position
					elseif spawnPad then
						targetPos = spawnPad.Position
					end
				end
				DataProfileService.FireVFX(nil, "StolenRelicReturned", thiefOrigin, targetPos)
				DataProfileService.Notify(owner, "RELIC RETURNED! Your " .. relicName .. " zipped right back to your base!", "Success", 4.5)
				DataProfileService.SyncClient(owner)
			else
				RelicSpawnerService.SpawnDroppedRelic(thiefOrigin, entry)
			end
		end
	end

	if returned > 0 then
		CarryAndHatchService.RefreshOverheadVisuals(thief)
		if thief.Parent then
			DataProfileService.SyncClient(thief)
		end
	end
	return returned
end

function CarryAndHatchService.DropOneCarriedRelic(
	player: Player,
	reason: string,
	offerSaveLoot: boolean?,
	onBeforeDrop: ((CarriedEntry) -> ())?
): CarriedEntry?
	local list = carriedByUser[player.UserId]
	if not list or #list == 0 then
		return nil
	end

	local topEntry = list[#list]
	if topEntry.StolenFromUserId ~= nil then
		CarryAndHatchService.ReturnStolenRelics(player, reason)
		return topEntry
	end

	local entry = table.remove(list, #list) :: CarriedEntry
	if onBeforeDrop then
		onBeforeDrop(entry)
	end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dropOrigin = root and root.Position or Vector3.new(0, 4, -20)
	local inWhitebox = TsunamiConfig.IsInWhiteboxX(dropOrigin)
	local dropPos: Vector3
	if inWhitebox then
		local clampedX = math.clamp(dropOrigin.X, 1136, 1264)
		local clampedZ = math.clamp(dropOrigin.Z, -594, -74)
		dropPos = Vector3.new(clampedX, TsunamiConfig.GetFloorYAtZ(clampedZ), clampedZ)
	else
		local minZ = GameConfig.WorldMinZ or -3380
		if dropOrigin.Y < -25 then
			dropPos = Vector3.new(math.clamp(dropOrigin.X, -280, 280), 4, math.clamp(dropOrigin.Z, minZ, -25))
		elseif dropOrigin.Z < minZ then
			dropPos = Vector3.new(math.clamp(dropOrigin.X, -280, 280), math.max(dropOrigin.Y, 4), minZ)
		else
			dropPos = dropOrigin
		end
	end

	local worldModel = RelicSpawnerService.SpawnDroppedRelic(dropPos, entry)
	if inWhitebox and worldModel then
		worldModel:SetAttribute("IsWhiteboxRelic", true)
	end

	CarryAndHatchService.RefreshOverheadVisuals(player)

	local def = RelicConfig.ById[entry.RelicId]
	if offerSaveLoot then
		lastDroppedItemByUser[player.UserId] = {
			Item = entry,
			WorldModel = worldModel,
			DroppedAt = workspace:GetServerTimeNow(),
		}
		local saveRe = RS.Remotes:FindFirstChild("SaveLootPrompt") :: RemoteEvent?
		if saveRe and def then
			saveRe:FireClient(player, {
				RelicName = def.Name,
				Rarity = def.Rarity,
				Duration = 3.5,
			})
		end
	end

	DataProfileService.Notify(player, "Dropped " .. (def and def.Name or "Relic") .. " (" .. reason .. ")!", "Warning", 3)
	DataProfileService.SyncClient(player)
	return entry
end

function CarryAndHatchService.DropCarriedRelics(player: Player, reason: string, offerSaveLoot: boolean?): number
	local returnedCount = CarryAndHatchService.ReturnStolenRelics(player, reason)
	local list = carriedByUser[player.UserId]
	if not list or #list == 0 then
		if returnedCount > 0 and player.Parent then
			DataProfileService.Notify(player, string.format("Returned %d stolen relic(s) to owner (%s)!", returnedCount, reason), "Warning", 3)
		end
		return returnedCount
	end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dropOrigin = root and root.Position or Vector3.new(0, 4, -20)
	local minZ = GameConfig.WorldMinZ or -3380
	if dropOrigin.Y < -25 then
		dropOrigin = Vector3.new(math.clamp(dropOrigin.X, -280, 280), 4, math.clamp(dropOrigin.Z, minZ, -25))
	elseif dropOrigin.Z < minZ then
		dropOrigin = Vector3.new(math.clamp(dropOrigin.X, -280, 280), math.max(dropOrigin.Y, 4), minZ)
	end
	local droppedCount = #list
	local bestDropped: CarriedEntry? = nil
	local bestWorldModel: Model? = nil

	for idx, entry in list do
		local spread = Vector3.new(math.cos(idx * 2.1) * 3.5, 0, math.sin(idx * 2.1) * 3.5)
		local worldModel = RelicSpawnerService.SpawnDroppedRelic(dropOrigin + spread, entry)
		bestDropped = entry
		bestWorldModel = worldModel
	end

	carriedByUser[player.UserId] = {}
	CarryAndHatchService.RefreshOverheadVisuals(player)

	if offerSaveLoot and bestDropped then
		lastDroppedItemByUser[player.UserId] = {
			Item = bestDropped,
			WorldModel = bestWorldModel,
			DroppedAt = workspace:GetServerTimeNow(),
		}
		local saveRe = RS.Remotes:FindFirstChild("SaveLootPrompt") :: RemoteEvent?
		local def = RelicConfig.ById[bestDropped.RelicId]
		if saveRe and def then
			saveRe:FireClient(player, {
				RelicName = def.Name,
				Rarity = def.Rarity,
				Duration = 3.5,
			})
		end
	end

	DataProfileService.Notify(player, "Dropped " .. droppedCount .. " relic(s) (" .. reason .. ")!", "Warning", 3)
	DataProfileService.SyncClient(player)
	return droppedCount + returnedCount
end

-- Place a relic into the first open unlocked pedestal (helper for smooth auto-place or manual placement)
function CarryAndHatchService.TryPlaceOnPedestal(player: Player, slotIndex: number, item: DataProfileService.RelicItem): boolean
	local prof = DataProfileService.GetProfile(player)
	local base = BaseService.GetPlayerBaseModel(player)
	if not prof or not base then return false end

	local unlocked = BaseService.GetUnlockedSlotCount(prof)
	if slotIndex < 1 or slotIndex > unlocked then
		DataProfileService.Notify(player, "Pedestal #" .. slotIndex .. " is locked! Upgrade Base or Rebirth to unlock.", "Warning", 3)
		return false
	end

	local key = tostring(slotIndex)
	if prof.Pedestals[key] and prof.Pedestals[key].Item then
		DataProfileService.Notify(player, "Pedestal #" .. slotIndex .. " already has a relic!", "Warning", 2.5)
		return false
	end

	prof.Pedestals[key] = {Item = item, StoredCash = 0}
	CarryAndHatchService.RenderPedestalItem(base, slotIndex, item)
	CarryAndHatchService.UnlockIndexEntry(player, item.RelicId, item.Mutations)

	DataProfileService.AdvanceOnboarding(player, 4)

	DataProfileService.SyncClient(player)
	return true
end

local function resolveAndCommitHatchedRelic(
	player: Player,
	prof: DataProfileService.PlayerProfile,
	entry: CarriedEntry,
	allowAutoPlace: boolean
): (DataProfileService.RelicItem, any, number)
	-- Determine final relic & mutations (First De-Rust is GUARANTEED Rare + Neon = +$15/s!)
	local finalRelicId = entry.RelicId
	local finalMutations = entry.Mutations

	if not prof.FirstDeRustDone then
		prof.FirstDeRustDone = true
		local grabDef = RelicConfig.ById[finalRelicId]
		if not grabDef or (GameConfig.RarityRank[grabDef.Rarity] or 1) < 2 then
			finalRelicId = "r_cyber_egg"
		end
		finalMutations = {"Neon"}
	else
		-- Apply player's total Luck multiplier (Index + Lucky Scanner Pass + Active Luck Boost + Server Luck)
		local _, idxLuck = FormatUtil.GetIndexBonuses(prof.IndexCount)
		local luck = 1 + idxLuck
		if prof.OwnedPasses.LuckScanner then luck *= 2.0 end
		if os.time() < prof.LuckBoostUntil then luck *= 2.0 end
		luck *= RelicSpawnerService.GetServerLuckMultiplier()
		local meteorActive = RelicSpawnerService.IsMeteorBoostActive()
		-- Bonus mutation roll on scan if player has luck > 1 or Meteor event is active
		if #finalMutations == 0 and (luck > 1.05 or meteorActive) then
			finalMutations = MutationConfig.RollMutations(entry.Zone, luck, entry.Zone == "Meteor", meteorActive)
		elseif meteorActive then
			finalMutations = MutationConfig.RollMeteorBonus(finalMutations, luck)
		end
	end

	local def = RelicConfig.ById[finalRelicId] or RelicConfig.Relics[7]
	local item: DataProfileService.RelicItem = {
		Uid = HttpService:GenerateGUID(false),
		RelicId = finalRelicId,
		Mutations = finalMutations,
	}

	CarryAndHatchService.UnlockIndexEntry(player, item.RelicId, item.Mutations)
	Analytics.LogCustom(player, "RelicDeRusted", 1, "Rarity - " .. def.Rarity, "Zone - " .. entry.Zone)

	local autoPlacedSlot = 0
	if allowAutoPlace then
		local openSlot = findFirstEmptyUnlockedSlot(prof)
		if openSlot and CarryAndHatchService.TryPlaceOnPedestal(player, openSlot, item) then
			autoPlacedSlot = openSlot
		end
	end
	if autoPlacedSlot == 0 then
		table.insert(prof.Inventory, item)
	end

	return item, def, autoPlacedSlot
end

function CarryAndHatchService.FlushPendingHatchOnLeave(player: Player): boolean
	local uid = player.UserId
	local entry = pendingHatchByUser[uid]
	if not entry then return false end
	pendingHatchByUser[uid] = nil
	local prof = DataProfileService.GetProfile(player)
	if not prof then return false end
	local ok, err = pcall(resolveAndCommitHatchedRelic, player, prof, entry, false)
	if not ok then
		warn("[CarryAndHatch] Failed to flush pending hatch on leave: " .. tostring(err))
		return false
	end
	return true
end

local function performDeRustHatch(player: Player, base: Model)
	local uid = player.UserId
	if hatchingByUser[uid] then return end
	local prof = DataProfileService.GetProfile(player)
	local meta = DataProfileService.GetMeta(player)
	if not prof or not meta then return end

	local list = CarryAndHatchService.GetCarried(player)
	if #list == 0 then
		DataProfileService.Notify(player, "Carry a relic from Sunny Starter Park first, then step here to Laser De-Rust!", "Info", 3.5)
		return
	end

	-- Find first rust shell (or if carrying already-hatched stolen relic, bank directly to inventory!)
	local targetIdx: number? = nil
	for idx, entry in list do
		if entry.IsRustShell then
			targetIdx = idx
			break
		end
	end

	if not targetIdx then
		-- All carried items are already hatched (e.g. stolen from a rival base!) -> move straight into inventory!
		local entry = table.remove(list, 1) :: CarriedEntry
		CarryAndHatchService.RefreshOverheadVisuals(player)
		local item: DataProfileService.RelicItem = {
			Uid = entry.Uid,
			RelicId = entry.RelicId,
			Mutations = entry.Mutations,
		}
		CarryAndHatchService.UnlockIndexEntry(player, item.RelicId, item.Mutations)
		table.insert(prof.Inventory, item)
		payRaidCashInsuranceIfStolen(entry)
		local def = RelicConfig.ById[item.RelicId]
		DataProfileService.Notify(player, "Secured stolen " .. (def and def.Name or "Relic") .. "! Place it on a Pedestal or sell at Black Market!", "Success", 4)
		DataProfileService.SyncClient(player)
		return
	end

	local entry = table.remove(list, targetIdx) :: CarriedEntry
	hatchingByUser[uid] = true
	pendingHatchByUser[uid] = entry
	CarryAndHatchService.RefreshOverheadVisuals(player)

	local station = base:FindFirstChild("DeRustStation")
	local pad = station and station:FindFirstChild("ScannerPad") :: BasePart?
	local cone = station and station:FindFirstChild("LaserScanCone") :: BasePart?
	local bb = pad and pad:FindFirstChild("StationSign")
	local statusLbl = bb and bb:FindFirstChild("StatusText") :: TextLabel?
	local rustModel: Model? = nil

	local ok, err = pcall(function()
		rustModel = RelicSpawnerService.BuildRelicVisual(entry.RelicId, {}, true, false)
		if rustModel then
			rustModel.Name = "HatchingPreview"
			if pad then
				rustModel:PivotTo(CFrame.new(pad.Position + Vector3.new(0, 3.0, 0)))
				rustModel.Parent = station
			end
		end
		if cone then cone.Transparency = 0.25 end

		if pad then
			DataProfileService.FireVFX(nil, "DeRustStart", pad.Position)
		end

		-- 3.0-second dramatic countdown!
		for step = 3, 1, -1 do
			if statusLbl then
				statusLbl.Text = string.format("LASER DE-RUSTING... %ds", step)
			end
			task.wait(GameConfig.DeRustDuration / 3)
			if not player.Parent or pendingHatchByUser[uid] ~= entry then
				return
			end
		end

		local curProf = DataProfileService.GetProfile(player)
		local curMeta = DataProfileService.GetMeta(player)
		if not player.Parent or not curProf or not curMeta or pendingHatchByUser[uid] ~= entry then
			return
		end

		-- Atomically claim before committing so FlushPendingHatchOnLeave cannot duplicate
		pendingHatchByUser[uid] = nil
		local item, def, autoPlacedSlot = resolveAndCommitHatchedRelic(player, curProf, entry, true)
		BountyService.AwardDeliveryDividend(player)

		if pad then
			DataProfileService.FireVFX(player, "DeRustComplete", {
				Position = pad.Position,
				RelicName = def.Name,
				Rarity = def.Rarity,
				Mutations = FormatUtil.FormatMutations(item.Mutations),
				Income = FormatUtil.GetRelicIncomePerSec(def.Id, item.Mutations, curProf.RebirthLevel, curProf.IndexCount, curMeta.FriendCount, curProf.OwnedPasses.DoubleCash == true, curProf.OwnedPasses.VIP == true),
				AutoPlacedSlot = autoPlacedSlot,
			})
		end

		if def.Rarity == "Secret" then
			DataProfileService.Broadcast("COSMIC DISCOVERY! " .. player.DisplayName .. " de-rusted a SECRET " .. def.Name .. " " .. FormatUtil.FormatMutations(item.Mutations) .. "!", "Secret", 7)
			DataProfileService.FireVFX(nil, "SecretSkyBurst", def.Name)
		end

		DataProfileService.AdvanceOnboarding(player, 3, autoPlacedSlot > 0 and 4 or 3)

		DataProfileService.SyncClient(player)
	end)

	-- Always clean up preview & scanner lock even if pcall errored or player disconnected!
	if rustModel and rustModel.Parent then
		rustModel:Destroy()
	end
	if cone then cone.Transparency = 0.88 end
	if statusLbl then statusLbl.Text = "3s LASER DE-RUST" end
	hatchingByUser[uid] = nil

	if not ok then
		warn(string.format("[CarryAndHatch] De-Rust hatch error for user %d: %s", uid, tostring(err)))
		if pendingHatchByUser[uid] == entry then
			pendingHatchByUser[uid] = nil
			if player.Parent and DataProfileService.GetProfile(player) then
				table.insert(CarryAndHatchService.GetCarried(player), entry)
				CarryAndHatchService.RefreshOverheadVisuals(player)
				DataProfileService.Notify(player, "Scanner hiccup! Your relic was safely returned to your hands.", "Warning", 3.5)
				DataProfileService.SyncClient(player)
			end
		end
	end
end

local function parseCsv(csv: any): {string}
	if typeof(csv) ~= "string" or csv == "" then return {} end
	local out = {}
	for part in string.gmatch(csv, "[^,]+") do
		table.insert(out, part)
	end
	return out
end

function CarryAndHatchService.Start()
	MovementAuthorityService.SetCarryPenaltyProvider(CarryAndHatchService.GetCarrySlowPenalty)
	MovementAuthorityService.SetStolenCarryProvider(CarryAndHatchService.IsCarryingStolen)

	-- Central ProximityPrompt dispatcher for GrabRelic, DeRust, and Pedestal Place/Pick/Steal!
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local prof = DataProfileService.GetProfile(player)
		if not prof then return end

		if prompt.Name == "GrabRelicPrompt" then
			local model = prompt.Parent and prompt.Parent.Parent
			if not model or not model:IsA("Model") then return end
			local safe = workspace:FindFirstChild("World") and workspace.World:FindFirstChild("SafeAvenue")
			local lockWall = safe and safe:FindFirstChild("NightLockdownWall") :: BasePart?
			if lockWall and lockWall.CanCollide and model:GetAttribute("IsWhiteboxRelic") ~= true then
				DataProfileService.Notify(player, "NIGHTTIME LOCKDOWN! Wait for Dawn to steal restocked items!", "Info", 3)
				return
			end
			local relicId = model:GetAttribute("RelicId")
			if typeof(relicId) ~= "string" then return end

			local entry: CarriedEntry = {
				Uid = tostring(model:GetAttribute("RelicUid") or HttpService:GenerateGUID(false)),
				RelicId = relicId,
				Mutations = parseCsv(model:GetAttribute("MutationsCsv")),
				IsRustShell = model:GetAttribute("IsRustShell") == true,
				Zone = tostring(model:GetAttribute("Zone") or "Zone1"),
				InsurancePaid = model:GetAttribute("InsurancePaid") == true,
				BountyAwarded = model:GetAttribute("BountyAwarded") == true,
			}

			local starterPadIdx = model:GetAttribute("StarterPadIndex")
			local grabPos = model:GetPivot().Position
			if CarryAndHatchService.AddCarriedRelic(player, entry) then
				model:Destroy()
				if typeof(starterPadIdx) == "number" then
					RelicSpawnerService.ScheduleStarterPadRestock(starterPadIdx)
				end
				if relicGrabbedCallback then
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					relicGrabbedCallback(player, root and root.Position or grabPos)
				end
			end

		elseif prompt.Name == "DeRustPrompt" then
			local base = BaseService.FindOwningBase(prompt)
			if not base then return end
			if base:GetAttribute("OwnerUserId") ~= player.UserId then
				DataProfileService.Notify(player, "Use the Laser De-Rust Station in YOUR own base!", "Warning", 3)
				return
			end
			task.spawn(performDeRustHatch, player, base)

		elseif prompt.Name == "PedestalPrompt" then
			local ped = prompt.Parent and prompt.Parent.Parent
			local pedsFolder = ped and ped.Parent
			local base = pedsFolder and pedsFolder.Parent
			if not ped or not base or not base:IsA("Model") then return end
			local baseIndex = tonumber(base:GetAttribute("BaseIndex")) or 0
			local slotIndex = tonumber(ped:GetAttribute("SlotIndex")) or 0
			local ownerId = tonumber(base:GetAttribute("OwnerUserId")) or 0

			if ownerId == player.UserId then
				-- Owner interacting with own pedestal: pick up if occupied, else place carried or best inventory relic!
				local key = tostring(slotIndex)
				local pData = prof.Pedestals[key]
				if pData and pData.Item then
					-- Collect remaining stored cash & move to inventory
					if pData.StoredCash > 0 then
						prof.Coins += pData.StoredCash
						prof.TotalEarned += pData.StoredCash
					end
					table.insert(prof.Inventory, pData.Item)
					prof.Pedestals[key] = nil
					CarryAndHatchService.RenderPedestalItem(base, slotIndex, nil)
					DataProfileService.Notify(player, "Moved relic from Pedestal #" .. slotIndex .. " to Inventory!", "Info", 2.5)
					DataProfileService.SyncClient(player)
				else
					-- Check if carrying an already-hatched relic first, else take best unplaced relic from Inventory!
					local carried = CarryAndHatchService.GetCarried(player)
					local placed = false
					for idx, c in carried do
						if not c.IsRustShell then
							local item: DataProfileService.RelicItem = {Uid = c.Uid, RelicId = c.RelicId, Mutations = c.Mutations}
							if CarryAndHatchService.TryPlaceOnPedestal(player, slotIndex, item) then
								table.remove(carried, idx)
								payRaidCashInsuranceIfStolen(c)
								CarryAndHatchService.RefreshOverheadVisuals(player)
								placed = true
							end
							break
						end
					end
					if not placed and #prof.Inventory > 0 then
						-- Pick highest-income relic in inventory!
						local bestIdx = 1
						local bestVal = -1
						for i, invItem in prof.Inventory do
							local v = FormatUtil.GetRelicMarketValue(invItem.RelicId, invItem.Mutations)
							if v > bestVal then bestVal = v; bestIdx = i end
						end
						local item = prof.Inventory[bestIdx]
						if CarryAndHatchService.TryPlaceOnPedestal(player, slotIndex, item) then
							table.remove(prof.Inventory, bestIdx)
							placed = true
						end
					end
					if not placed then
						DataProfileService.Notify(player, "No de-rusted relic ready! De-rust one at your scanner first.", "Info", 3)
					end
				end
			elseif ownerId ~= 0 then
				-- Rival player attempting PvP Base Raid Steal!
				if raidStealCallback then
					raidStealCallback(player, baseIndex, slotIndex)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		CarryAndHatchService.ReturnStolenRelics(player, "Thief left server")
		CarryAndHatchService.FlushPendingHatchOnLeave(player)
		carriedByUser[player.UserId] = nil
		hatchingByUser[player.UserId] = nil
		pendingHatchByUser[player.UserId] = nil
		lastDroppedItemByUser[player.UserId] = nil
	end)
end

return CarryAndHatchService
