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
local UpgradeConfig = require(RS.Config.UpgradeConfig)
local TsunamiConfig = require(RS.Config.TsunamiConfig)
local BountyConfig = require(RS.Config.BountyConfig)
local FormatUtil = require(RS.Shared.FormatUtil)

local DataProfileService = require(script.Parent.DataProfileService)
local BaseService = require(script.Parent.BaseService)
local MovementAuthorityService = require(script.Parent.MovementAuthorityService)
local RelicSpawnerService = require(script.Parent.RelicSpawnerService)
local BountyService = require(script.Parent.BountyService)
local WorldCycleService = require(script.Parent.WorldCycleService)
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
	InsurancePaidAmount: number?,
	BountyAwarded: boolean?,
	MeteorBonusApplied: boolean?,
}

export type RescueItemEntry = {
	Item: CarriedEntry,
	WorldModel: Model?,
	PendingInsuranceAmount: number,
	PickedUp: boolean?,
	InsurancePaid: boolean?,
}

export type RescueBatch = {
	BatchId: number,
	TimerToken: number,
	Entries: {RescueItemEntry},
	BestName: string,
	BestRarity: string,
	BestRank: number,
	DroppedAt: number,
	ExpiresAt: number,
	SnapshotExpiresAt: number,
	Extended: boolean?,
	Rescued: boolean?,
	Settled: boolean?,
	InsurancePaidAmount: number,
}

local CarryAndHatchService = {}

local SNAPSHOT_RETENTION_SECONDS = 120

local carriedByUser: {[number]: {CarriedEntry}} = {}
local hatchingByUser: {[number]: boolean} = {}
local pendingHatchByUser: {[number]: CarriedEntry} = {}
local lastDroppedBatchByUser: {[number]: RescueBatch} = {}
local activeDropBatchesByUser: {[number]: {RescueBatch}} = {}
local nextBatchId = 0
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

function CarryAndHatchService.HasPendingHatch(player: Player): boolean
	local uid = player.UserId
	return pendingHatchByUser[uid] ~= nil or hatchingByUser[uid] == true
end

function CarryAndHatchService.GetMaxCarrySlots(prof: DataProfileService.PlayerProfile): number
	local maxCarryLv = UpgradeConfig.Upgrades.CarryCapacity and UpgradeConfig.Upgrades.CarryCapacity.MaxLevel or 12
	local carryLv = math.clamp(prof.Upgrades.CarryCapacity or 0, 0, maxCarryLv)
	local slots = 1 + carryLv
	if prof.OwnedPasses.ExtraCarry then
		slots += 2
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
			penalty += 0.15
		end
	end
	return math.min(0.50, penalty)
end

local function computeInsuranceAmount(entry: CarriedEntry): number
	if entry.StolenFromUserId ~= nil then
		return 0
	end
	return math.max(15, math.floor(FormatUtil.GetRelicMarketValue(entry.RelicId, entry.Mutations) * GameConfig.CashInsuranceRate))
end

local function settleDeferredInsuranceForBatch(userId: number, batch: RescueBatch, notifyPlayer: boolean)
	if batch.Rescued or batch.Settled then
		return
	end
	batch.Settled = true

	-- Release owner reservation on any remaining dropped world models
	for _, rec in batch.Entries do
		if rec.WorldModel and rec.WorldModel.Parent then
			rec.WorldModel:SetAttribute("ReservedForUserId", nil)
			rec.WorldModel:SetAttribute("ReservedUntil", nil)
		end
	end

	local prof = DataProfileService.GetProfileByUserId(userId)
	local totalCredited = 0
	for _, rec in batch.Entries do
		if rec.PickedUp or rec.InsurancePaid or rec.Item.InsurancePaid or rec.Item.StolenFromUserId ~= nil then
			continue
		end
		local amt = rec.PendingInsuranceAmount
		if amt > 0 and prof then
			rec.InsurancePaid = true
			rec.Item.InsurancePaid = true
			rec.Item.InsurancePaidAmount = amt
			if rec.WorldModel and rec.WorldModel.Parent then
				rec.WorldModel:SetAttribute("InsurancePaid", true)
			end
			prof.Coins += amt
			prof.TotalEarned += amt
			batch.InsurancePaidAmount += amt
			totalCredited += amt
		end
	end

	-- Remove from active reserved lookup list
	local activeList = activeDropBatchesByUser[userId]
	if activeList then
		for i = #activeList, 1, -1 do
			if activeList[i] == batch then
				table.remove(activeList, i)
				break
			end
		end
		if #activeList == 0 then
			activeDropBatchesByUser[userId] = nil
		end
	end

	if totalCredited > 0 then
		local player = Players:GetPlayerByUserId(userId)
		if player then
			Analytics.LogSource(player, "Coins", totalCredited, prof and prof.Coins or 0, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, "PvECashInsurance")
			if notifyPlayer then
				DataProfileService.Notify(player, string.format("25%% Cash Insurance! +%s credited!", FormatUtil.Cash(totalCredited)), "Info", 4)
				DataProfileService.SyncClient(player)
			end
		end
	end
end

local function scheduleDeferredInsurance(userId: number, batch: RescueBatch)
	batch.TimerToken += 1
	local token = batch.TimerToken
	local delaySec = math.max(0.05, batch.ExpiresAt - workspace:GetServerTimeNow())
	task.delay(delaySec, function()
		if batch.TimerToken ~= token or batch.Rescued or batch.Settled then
			return
		end
		settleDeferredInsuranceForBatch(userId, batch, true)
	end)
end

local function markDroppedEntryPickedUp(userId: number, worldModel: Model)
	local uidAttr = worldModel:GetAttribute("RelicUid")
	local batches = activeDropBatchesByUser[userId]
	if batches then
		for bIdx = #batches, 1, -1 do
			local batch = batches[bIdx]
			local allPicked = true
			for _, rec in batch.Entries do
				if rec.WorldModel == worldModel or (uidAttr ~= nil and rec.Item.Uid == uidAttr and rec.WorldModel and not rec.WorldModel.Parent) then
					rec.PickedUp = true
				end
				if not rec.PickedUp then
					allPicked = false
				end
			end
			if allPicked then
				batch.Settled = true
				table.remove(batches, bIdx)
				if lastDroppedBatchByUser[userId] == batch then
					lastDroppedBatchByUser[userId] = nil
				end
			end
		end
		if #batches == 0 then
			activeDropBatchesByUser[userId] = nil
		end
	end
	local lastBatch = lastDroppedBatchByUser[userId]
	if lastBatch then
		local allPicked = true
		for _, rec in lastBatch.Entries do
			if rec.WorldModel == worldModel then
				rec.PickedUp = true
			end
			if not rec.PickedUp then
				allPicked = false
			end
		end
		if allPicked then
			lastDroppedBatchByUser[userId] = nil
		end
	end
end

local function createDropBatchAndReserve(player: Player, entries: {RescueItemEntry}, offerSaveLoot: boolean)
	if #entries == 0 then return end
	local now = workspace:GetServerTimeNow()
	local windowSec = GameConfig.KeepRelicsWindowSeconds
	local expiresAt = now + windowSec

	local bestDef: any = nil
	local bestRank = 0
	local alreadyPaidTotal = 0
	for _, rec in entries do
		local def = RelicConfig.ById[rec.Item.RelicId]
		if def then
			local rank = GameConfig.RarityRank[def.Rarity] or 1
			if rank > bestRank then
				bestRank = rank
				bestDef = def
			end
		end
		if rec.Item.InsurancePaid then
			rec.InsurancePaid = true
			rec.PendingInsuranceAmount = 0
			alreadyPaidTotal += (rec.Item.InsurancePaidAmount or computeInsuranceAmount(rec.Item))
		else
			rec.PendingInsuranceAmount = computeInsuranceAmount(rec.Item)
		end
		if rec.WorldModel and rec.WorldModel.Parent then
			rec.WorldModel:SetAttribute("ReservedForUserId", player.UserId)
			rec.WorldModel:SetAttribute("ReservedUntil", expiresAt)
		end
	end

	nextBatchId += 1
	local batch: RescueBatch = {
		BatchId = nextBatchId,
		TimerToken = 0,
		Entries = entries,
		BestName = bestDef and bestDef.Name or "Relic",
		BestRarity = bestDef and bestDef.Rarity or "Common",
		BestRank = bestRank,
		DroppedAt = now,
		ExpiresAt = expiresAt,
		SnapshotExpiresAt = expiresAt + SNAPSHOT_RETENTION_SECONDS,
		Extended = false,
		Rescued = false,
		Settled = false,
		InsurancePaidAmount = alreadyPaidTotal,
	}

	local list = activeDropBatchesByUser[player.UserId]
	if not list then
		list = {}
		activeDropBatchesByUser[player.UserId] = list
	end
	table.insert(list, batch)
	scheduleDeferredInsurance(player.UserId, batch)

	if not offerSaveLoot or not bestDef or bestRank < GameConfig.KeepRelicsMinRarityRank then
		return
	end

	lastDroppedBatchByUser[player.UserId] = batch
	local saveRe = RS.Remotes:FindFirstChild("SaveLootPrompt") :: RemoteEvent?
	if saveRe then
		saveRe:FireClient(player, {
			RelicName = bestDef.Name,
			Rarity = bestDef.Rarity,
			Count = #entries,
			Duration = windowSec,
			PriceRobux = GameConfig.DevProducts.KeepRelics.PriceRobux,
			ProductKey = "KeepRelics",
		})
	end
end

function CarryAndHatchService.GetLastDroppedForRescue(player: Player): RescueBatch?
	local rec = lastDroppedBatchByUser[player.UserId]
	if not rec or rec.Rescued then
		return nil
	end
	if workspace:GetServerTimeNow() > rec.ExpiresAt then
		return nil
	end
	local anyRecoverable = false
	for _, itemRec in rec.Entries do
		if not itemRec.PickedUp then
			anyRecoverable = true
			break
		end
	end
	if not anyRecoverable then
		lastDroppedBatchByUser[player.UserId] = nil
		return nil
	end
	return rec
end

function CarryAndHatchService.ExtendRescueWindow(player: Player, extraSeconds: number): boolean
	local rec = lastDroppedBatchByUser[player.UserId]
	if not rec or rec.Rescued or rec.Extended then
		return false
	end
	local now = workspace:GetServerTimeNow()
	if now > rec.ExpiresAt then
		return false
	end
	rec.Extended = true
	rec.ExpiresAt = math.max(rec.ExpiresAt, now + math.max(1, extraSeconds))
	rec.SnapshotExpiresAt = math.max(rec.SnapshotExpiresAt, rec.ExpiresAt + SNAPSHOT_RETENTION_SECONDS)
	for _, itemRec in rec.Entries do
		if itemRec.WorldModel and itemRec.WorldModel.Parent then
			itemRec.WorldModel:SetAttribute("ReservedForUserId", player.UserId)
			itemRec.WorldModel:SetAttribute("ReservedUntil", rec.ExpiresAt)
		end
	end
	scheduleDeferredInsurance(player.UserId, rec)
	return true
end

function CarryAndHatchService.RescueLastDropped(player: Player): (boolean, number)
	local uid = player.UserId
	local prof = DataProfileService.GetProfile(player)
	local batch = lastDroppedBatchByUser[uid]
	if not prof or not batch or batch.Rescued then
		return false, 0
	end
	if workspace:GetServerTimeNow() > batch.SnapshotExpiresAt then
		lastDroppedBatchByUser[uid] = nil
		return false, 0
	end

	batch.Rescued = true
	batch.Settled = true
	batch.TimerToken += 1

	local activeList = activeDropBatchesByUser[uid]
	if activeList then
		for i = #activeList, 1, -1 do
			if activeList[i] == batch then
				table.remove(activeList, i)
				break
			end
		end
		if #activeList == 0 then
			activeDropBatchesByUser[uid] = nil
		end
	end

	-- Deduct any already-paid 25% insurance so Rescue + Insurance can never double-dip!
	local clawback = math.max(0, math.floor(batch.InsurancePaidAmount or 0))
	if clawback > 0 then
		prof.Coins = math.max(0, prof.Coins - clawback)
	end

	local rescuedCount = 0
	for _, rec in batch.Entries do
		if rec.PickedUp then
			continue
		end
		if rec.WorldModel and rec.WorldModel.Parent then
			rec.WorldModel:Destroy()
		end
		table.insert(prof.Inventory, {
			Uid = rec.Item.Uid,
			RelicId = rec.Item.RelicId,
			Mutations = rec.Item.Mutations,
			InsurancePaid = (rec.InsurancePaid == true or rec.Item.InsurancePaid == true or clawback > 0),
		})
		CarryAndHatchService.UnlockIndexEntry(player, rec.Item.RelicId, rec.Item.Mutations)
		rescuedCount += 1
	end

	lastDroppedBatchByUser[uid] = nil
	if rescuedCount == 0 then
		return false, 0
	end
	return true, rescuedCount
end

function CarryAndHatchService.ClearLastDroppedForRescue(player: Player)
	lastDroppedBatchByUser[player.UserId] = nil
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

	local count = #list
	for idx, entry in list do
		local vis = RelicSpawnerService.BuildRelicVisual(entry.RelicId, entry.Mutations, entry.IsRustShell, true)
		vis.Name = "Carried_" .. idx
		local offset: CFrame
		if count <= 4 then
			offset = CFrame.new(0, 4.6 + (idx - 1) * 3.1, 0)
		else
			local col = (idx - 1) % 2
			local row = math.floor((idx - 1) / 2)
			local xOff = (col == 0) and -1.55 or 1.55
			offset = CFrame.new(xOff, 4.4 + row * 2.25, 0)
		end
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

function CarryAndHatchService.UnlockIndexEntry(player: Player, relicId: string, mutations: {string}?): boolean
	local prof = DataProfileService.GetProfile(player)
	local def = RelicConfig.ById[relicId]
	if not prof or not def then return false end

	local normMuts = FormatUtil.NormalizeMutations(mutations)
	local comboKey = FormatUtil.MakeRelicComboKey(relicId, normMuts)

	-- Keep legacy Index mirror updated for backward compatibility
	prof.Index[relicId] = true
	for _, mut in normMuts do
		prof.Index[relicId .. "_" .. mut] = true
	end

	if prof.UnlockedRelics[comboKey] == true then
		return false
	end

	prof.UnlockedRelics[comboKey] = true
	local count = 0
	for _, v in prof.UnlockedRelics do
		if v == true then
			count += 1
		end
	end
	prof.IndexCount = count

	local progress = FormatUtil.GetCollectionProgress(prof.UnlockedRelics, prof.CollectionMilestones)
	local unlockedMilestone: any = nil
	for _, ms in GameConfig.CollectionIndex.Milestones do
		if progress.Percent >= ms.Percent and not prof.CollectionMilestones[ms.Id] then
			prof.CollectionMilestones[ms.Id] = true
			unlockedMilestone = ms
			progress = FormatUtil.GetCollectionProgress(prof.UnlockedRelics, prof.CollectionMilestones)
			DataProfileService.Notify(
				player,
				string.format(
					"COLLECTION MILESTONE %d%% (%s)! PERMANENT +%.2fx CASH & +%d%% LUCK!",
					ms.Percent,
					ms.Label,
					progress.IncomeBonus,
					math.floor(progress.LuckBonus * 100 + 0.5)
				),
				"Success",
				5.5
			)
		end
	end

	DataProfileService.FireVFX(player, "CollectionUnlock", {
		RelicId = relicId,
		RelicName = def.Name,
		Rarity = def.Rarity,
		Series = def.Series,
		VariantLabel = FormatUtil.FormatVariantLabel(normMuts),
		ComboKey = comboKey,
		UnlockedCount = progress.UnlockedCombos,
		TargetEntries = progress.TargetEntries,
		UnlockedSpecies = progress.UnlockedSpecies,
		TotalSpecies = progress.TotalSpecies,
		Percent = progress.Percent,
		IncomeBonus = progress.IncomeBonus,
		MilestoneLabel = unlockedMilestone and string.format("%d%% MILESTONE (+%.2fx)", unlockedMilestone.Percent, progress.IncomeBonus) or nil,
	})
	return true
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
		-- Indoor pedestal display: NO sky pillar piercing ceilings/billboards; fit neatly above plinth!
		local vis = RelicSpawnerService.BuildRelicVisual(item.RelicId, item.Mutations, false, false)
		vis.Name = "DisplayedRelic"
		local _, sz = vis:GetBoundingBox()
		local maxDim = math.max(sz.X, sz.Y, sz.Z)
		if maxDim > 4.2 then
			local ratio = 4.2 / maxDim
			pcall(function() vis:ScaleTo(ratio) end)
			for _, d in vis:GetDescendants() do
				if d:IsA("Beam") then
					d.CurveSize0 *= ratio
					d.CurveSize1 *= ratio
					d.Width0 *= ratio
					d.Width1 *= ratio
				end
			end
			_, sz = vis:GetBoundingBox()
		end
		local trimTopY = trim and (trim.Position.Y + trim.Size.Y * 0.5) or (anchor.Position.Y - 1.9)
		local targetY = trimTopY + sz.Y * 0.5 + 0.35
		local targetCF = CFrame.new(anchor.Position.X, targetY, anchor.Position.Z) * (anchor.CFrame - anchor.CFrame.Position)
		vis:PivotTo(targetCF)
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
	if entry.StolenFromUserId ~= nil then
		MovementAuthorityService.SetJetpack(player, false)
		if stolenCarryCallback then
			stolenCarryCallback(player)
		end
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
	if entry.InsurancePaid then return end
	local victimId = entry.StolenFromUserId
	if not victimId then return end
	local victimProf = DataProfileService.GetProfileByUserId(victimId)
	if not victimProf then return end
	entry.InsurancePaid = true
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

export type ReturnDetail = {
	RelicName: string,
	OwnerName: string,
	OwnerId: number,
	SlotIndex: number?,
}

-- One-hit intercept / thief death / thief disconnect: immediately send stolen relics back to original owner's pedestal!
function CarryAndHatchService.ReturnStolenRelics(thief: Player, reason: string?, interceptor: Player?): (number, {ReturnDetail})
	local list = carriedByUser[thief.UserId]
	local details: {ReturnDetail} = {}
	if not list or #list == 0 then return 0, details end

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
			local ownerName = owner and owner.DisplayName or "Owner"
			local targetSlot: number? = nil

			if owner and ownerProf then
				local item: DataProfileService.RelicItem = {
					Uid = entry.Uid,
					RelicId = entry.RelicId,
					Mutations = entry.Mutations,
					InsurancePaid = entry.InsurancePaid,
				}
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
					local spawnPad = BaseService.GetBaseSpawnPad(ownerBase)
					if anchor then
						targetPos = anchor.Position
					elseif spawnPad then
						targetPos = spawnPad.Position
					end
				end
				DataProfileService.FireVFX(nil, "StolenRelicReturned", thiefOrigin, targetPos)
				local slotText = targetSlot and ("Slot #" .. tostring(targetSlot)) or "Inventory"
				if interceptor and interceptor ~= owner then
					DataProfileService.Notify(
						owner,
						string.format("SAVED BY %s! Your %s returned safely to %s!", interceptor.DisplayName, relicName, slotText),
						"Success",
						4.5
					)
				else
					DataProfileService.Notify(
						owner,
						string.format("RELIC RETURNED! Your %s zipped right back to %s!", relicName, slotText),
						"Success",
						4.5
					)
				end
				DataProfileService.SyncClient(owner)
			else
				RelicSpawnerService.SpawnDroppedRelic(thiefOrigin, entry)
			end

			table.insert(details, {
				RelicName = relicName,
				OwnerName = ownerName,
				OwnerId = ownerId,
				SlotIndex = targetSlot,
			})
		end
	end

	if returned > 0 then
		CarryAndHatchService.RefreshOverheadVisuals(thief)
		if thief.Parent then
			DataProfileService.SyncClient(thief)
		end
	end
	return returned, details
end

local function resolveDropPosition(dropOrigin: Vector3): Vector3
	local minZ = GameConfig.WorldMinZ or -4020
	local clampedZ = math.clamp(dropOrigin.Z, minZ, -12)
	local clampedX = (clampedZ < -180) and math.clamp(dropOrigin.X, -102, 102) or math.clamp(dropOrigin.X, -300, 300)
	local shelter = TsunamiConfig.FindContainingShelter(dropOrigin)
	local y = shelter and shelter.DeckY or TsunamiConfig.GetFloorYAtZ(clampedZ)
	return Vector3.new(clampedX, y, clampedZ)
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
	local dropPos = resolveDropPosition(dropOrigin)

	local worldModel = RelicSpawnerService.SpawnDroppedRelic(dropPos, entry)

	CarryAndHatchService.RefreshOverheadVisuals(player)

	local def = RelicConfig.ById[entry.RelicId]
	if offerSaveLoot then
		createDropBatchAndReserve(player, {
			{Item = entry, WorldModel = worldModel, PendingInsuranceAmount = 0},
		}, true)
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
	dropOrigin = resolveDropPosition(dropOrigin)
	local droppedCount = #list
	local rescueEntries: {RescueItemEntry} = {}

	for idx, entry in list do
		local spread = Vector3.new(math.cos(idx * 2.1) * 3.5, 0, math.sin(idx * 2.1) * 3.5)
		local worldModel = RelicSpawnerService.SpawnDroppedRelic(dropOrigin + spread, entry)
		table.insert(rescueEntries, {Item = entry, WorldModel = worldModel, PendingInsuranceAmount = 0})
	end

	carriedByUser[player.UserId] = {}
	CarryAndHatchService.RefreshOverheadVisuals(player)

	if offerSaveLoot and #rescueEntries > 0 then
		createDropBatchAndReserve(player, rescueEntries, true)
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
		-- Apply player's total free Luck multiplier (Index Milestones + Free Daily/Wheel Boost + Smuggler Overload)
		local _, idxLuck = FormatUtil.GetIndexBonuses(prof.IndexCount, prof.CollectionMilestones)
		local luck = 1 + idxLuck
		if os.time() < prof.LuckBoostUntil then luck *= 2.0 end
		luck *= RelicSpawnerService.GetServerLuckMultiplier()
		luck *= WorldCycleService.GetSmugglerLuckMultiplier()
		local meteorActive = RelicSpawnerService.IsMeteorBoostActive()
		-- Bonus mutation roll on scan if player has luck > 1 or Meteor event is active (avoid double-rolling Meteor drops!)
		if #finalMutations == 0 and (luck > 1.05 or meteorActive) then
			finalMutations = MutationConfig.RollMutations(entry.Zone, luck, entry.Zone == "Meteor", meteorActive)
		elseif meteorActive and not entry.MeteorBonusApplied and entry.Zone ~= "Meteor" then
			finalMutations = MutationConfig.RollMeteorBonus(finalMutations, luck)
		end
	end

	local def = RelicConfig.ById[finalRelicId] or RelicConfig.Relics[7]
	local item: DataProfileService.RelicItem = {
		Uid = HttpService:GenerateGUID(false),
		RelicId = finalRelicId,
		Mutations = finalMutations,
		InsurancePaid = entry.InsurancePaid,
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
	-- Settle any pending deferred PvE insurance before profile save on leave/shutdown!
	local activeList = activeDropBatchesByUser[uid]
	if activeList then
		for i = #activeList, 1, -1 do
			settleDeferredInsuranceForBatch(uid, activeList[i], false)
		end
	end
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

function CarryAndHatchService.CleanupPlayer(player: Player)
	local uid = player.UserId
	CarryAndHatchService.ReturnStolenRelics(player, "Thief left server")
	CarryAndHatchService.FlushPendingHatchOnLeave(player)
	carriedByUser[uid] = nil
	hatchingByUser[uid] = nil
	pendingHatchByUser[uid] = nil
	lastDroppedBatchByUser[uid] = nil
	activeDropBatchesByUser[uid] = nil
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
			InsurancePaid = entry.InsurancePaid,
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

	local station = base:FindFirstChild("DeRustStation") or base:FindFirstChild("DeRustStation", true)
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

		-- 3.0s standard countdown (0.5s with InstantDeRust pass)
		local isInstant = prof.OwnedPasses.InstantDeRust == true
		local function isStillAtScanner(): boolean
			local curChar = player.Character
			local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
			local curRoot = curChar and curChar:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not curHum or curHum.Health <= 0 or not curRoot then
				return false
			end
			if pad and (curRoot.Position - pad.Position).Magnitude > 28 then
				return false
			end
			return true
		end
		if not isStillAtScanner() then
			pendingHatchByUser[uid] = nil
			table.insert(CarryAndHatchService.GetCarried(player), entry)
			CarryAndHatchService.RefreshOverheadVisuals(player)
			DataProfileService.Notify(player, "Stay near your Scanner Pad to finish De-Rust!", "Warning", 3)
			DataProfileService.SyncClient(player)
			return
		end
		if isInstant then
			if statusLbl then
				statusLbl.Text = string.format("INSTANT DE-RUST... %.1fs", GameConfig.InstantDeRustDuration)
			end
			task.wait(GameConfig.InstantDeRustDuration)
			if not player.Parent or pendingHatchByUser[uid] ~= entry then
				return
			end
			if not isStillAtScanner() then
				pendingHatchByUser[uid] = nil
				table.insert(CarryAndHatchService.GetCarried(player), entry)
				CarryAndHatchService.RefreshOverheadVisuals(player)
				DataProfileService.Notify(player, "Moved too far from Scanner Pad — relic returned!", "Warning", 3)
				DataProfileService.SyncClient(player)
				return
			end
		else
			for step = 3, 1, -1 do
				if statusLbl then
					statusLbl.Text = string.format("LASER DE-RUSTING... %ds", step)
				end
				task.wait(GameConfig.DeRustDuration / 3)
				if not player.Parent or pendingHatchByUser[uid] ~= entry then
					return
				end
				if not isStillAtScanner() then
					pendingHatchByUser[uid] = nil
					table.insert(CarryAndHatchService.GetCarried(player), entry)
					CarryAndHatchService.RefreshOverheadVisuals(player)
					DataProfileService.Notify(player, "Moved too far from Scanner Pad — relic returned!", "Warning", 3)
					DataProfileService.SyncClient(player)
					return
				end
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
		local relicValue = FormatUtil.GetRelicMarketValue(item.RelicId, item.Mutations)
		BountyService.AwardDeliveryDividend(player, relicValue)

		if pad then
			DataProfileService.FireVFX(player, "DeRustComplete", {
				Position = pad.Position,
				RelicName = def.Name,
				Rarity = def.Rarity,
				Mutations = FormatUtil.FormatMutations(item.Mutations),
				Income = math.max(1, math.floor(FormatUtil.GetRelicIncomePerSec(def.Id, item.Mutations, curProf.RebirthLevel, curProf.IndexCount, curMeta.FriendCount, curProf.OwnedPasses.DoubleCash == true, curProf.OwnedPasses.VIP == true, curProf.CollectionMilestones, curProf.Upgrades.VaultOverclock or 0) * WorldCycleService.GetSmugglerIncomeMultiplier() * WorldCycleService.GetGlobalCashMultiplier() + 0.5)),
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
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or hum.Health <= 0 or not root then return end

		if prompt.Name == "GrabRelicPrompt" then
			local model: Instance? = prompt.Parent
			while model and model ~= workspace do
				if model:IsA("Model") and model:GetAttribute("RelicId") ~= nil then
					break
				end
				model = model.Parent
			end
			if not model or not model:IsA("Model") or model:GetAttribute("RelicId") == nil or not model:IsDescendantOf(workspace) then return end
			if model:GetAttribute("Claimed") == true then return end
			local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
			if not primary or (root.Position - primary.Position).Magnitude > (prompt.MaxActivationDistance + 4.5) then
				return
			end
			local reservedUid = tonumber(model:GetAttribute("ReservedForUserId"))
			local reservedUntil = tonumber(model:GetAttribute("ReservedUntil")) or 0
			if reservedUid and reservedUid ~= player.UserId and workspace:GetServerTimeNow() < reservedUntil then
				DataProfileService.Notify(player, "Reserved for owner's rescue window!", "Warning", 2.0)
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
				MeteorBonusApplied = model:GetAttribute("MeteorBonusApplied") == true or model:GetAttribute("IsMeteorDrop") == true,
			}

			local starterPadIdx = model:GetAttribute("StarterPadIndex")
			local grabPos = model:GetPivot().Position
			model:SetAttribute("Claimed", true)
			if CarryAndHatchService.AddCarriedRelic(player, entry) then
				if reservedUid then
					markDroppedEntryPickedUp(reservedUid, model)
				end
				model:Destroy()
				local grabbedDef = RelicConfig.ById[entry.RelicId]
				if not grabbedDef or (grabbedDef.Rarity ~= "Secret" and grabbedDef.Rarity ~= "Mythic") then
					DataProfileService.FireVFX(player, "RelicPickup", grabPos, grabbedDef and grabbedDef.Rarity or "Common")
				end
				if typeof(starterPadIdx) == "number" then
					RelicSpawnerService.ScheduleStarterPadRestock(starterPadIdx)
				end
				if relicGrabbedCallback then
					local curRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					relicGrabbedCallback(player, curRoot and curRoot.Position or grabPos)
				end
			else
				model:SetAttribute("Claimed", nil)
			end

		elseif prompt.Name == "DeRustPrompt" then
			local parentPart = prompt.Parent
			if parentPart and parentPart:IsA("BasePart") and (root.Position - parentPart.Position).Magnitude > (prompt.MaxActivationDistance + 6.0) then
				return
			end
			local base = BaseService.FindOwningBase(prompt)
			if not base then return end
			if base:GetAttribute("OwnerUserId") ~= player.UserId then
				DataProfileService.Notify(player, "Use the Laser De-Rust Station in YOUR own base!", "Warning", 3)
				return
			end
			task.spawn(performDeRustHatch, player, base)

		elseif prompt.Name == "PedestalPrompt" then
			local parentPart = prompt.Parent
			if parentPart and parentPart:IsA("BasePart") and (root.Position - parentPart.Position).Magnitude > (prompt.MaxActivationDistance + 5.0) then
				return
			end
			local base = BaseService.FindOwningBase(prompt)
			if not base then return end
			local ped: Instance? = prompt.Parent
			while ped and ped ~= base do
				if ped:GetAttribute("SlotIndex") ~= nil or string.sub(ped.Name, 1, 9) == "Pedestal_" then
					break
				end
				ped = ped.Parent
			end
			if not ped or ped == base then return end
			local baseIndex = tonumber(base:GetAttribute("BaseIndex")) or tonumber(string.match(base.Name, "^Base_(%d+)$")) or 0
			local slotIndex = tonumber(ped:GetAttribute("SlotIndex")) or tonumber(string.match(ped.Name, "^Pedestal_(%d+)$")) or 0
			local ownerId = tonumber(base:GetAttribute("OwnerUserId")) or 0

			if ownerId == player.UserId then
				-- Owner interacting with own pedestal: pick up if occupied, else place carried or best inventory relic!
				local key = tostring(slotIndex)
				local pData = prof.Pedestals[key]
				if pData and pData.Item then
					-- Collect remaining stored cash (floored consistently with BaseIncomeService) & move to inventory
					local stored = math.floor(pData.StoredCash)
					if stored > 0 then
						prof.Coins += stored
						prof.TotalEarned += stored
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
							local item: DataProfileService.RelicItem = {
								Uid = c.Uid,
								RelicId = c.RelicId,
								Mutations = c.Mutations,
								InsurancePaid = c.InsurancePaid,
							}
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
end

return CarryAndHatchService
