-- By D4KiR
local _, HealerProtection = ...
local HPDEBUG = false
local warning_aggro = nil
local nearoom = false
local oom = false
local aggro = false
local aggroAnnounced = false
local isdead = false
local neardeath = false
local isNotHealerWarning = false
local isChanneling = false
local isdrinkingeating = false
local onceM1 = false
local onceM2 = false
local lasttarget = ""
local delayrange = GetTime()
local outsideOfGroup = false
local maxManaPeak = 0
local lastAnnounce = {}
local function ClearAggro()
	aggro = false
	aggroAnnounced = false
	if warning_aggro then
		warning_aggro:Hide()
	end
end

local function IsRestrictionActive(kind)
	if kind == nil or C_RestrictedActions == nil then return false end
	if type(C_RestrictedActions.GetAddOnRestrictionState) == "function" then
		local ok, state = pcall(C_RestrictedActions.GetAddOnRestrictionState, kind)
		if not ok or HealerProtection:IsSecret(state) then return true end
		local inactive = Enum and Enum.AddOnRestrictionState and Enum.AddOnRestrictionState.Inactive or 0

		return state ~= inactive
	end

	if type(C_RestrictedActions.IsAddOnRestrictionActive) == "function" then
		local ok, active = pcall(C_RestrictedActions.IsAddOnRestrictionActive, kind)
		if not ok or HealerProtection:IsSecret(active) then return true end

		return active == true
	end

	return false
end

function HealerProtection:IsChatLocked()
	if C_ChatInfo ~= nil and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
		local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
		if not ok or HealerProtection:IsSecret(locked) or locked == true then return true end
	end

	if C_RestrictedActions ~= nil and Enum ~= nil and Enum.AddOnRestrictionType ~= nil then
		local types = Enum.AddOnRestrictionType
		if IsRestrictionActive(types.Chat) or IsRestrictionActive(types.Encounter) or IsRestrictionActive(types.ChallengeMode) or IsRestrictionActive(types.PvPMatch) then return true end
	end

	return false
end
function HealerProtection:ToggleDebug()
	HPDEBUG = not HPDEBUG
	HealerProtection:MSG("Debug: " .. (HPDEBUG and "ON" or "OFF"))
end

function HealerProtection:AllowedTo()
	if (GetNumGroupMembers() > 0 or GetNumSubgroupMembers() > 0 or HPDEBUG) and HealerProtection:DBGV("printnothing", false) == false then return true end
	if outsideOfGroup == false then
		outsideOfGroup = true
		HealerProtection:INFO("Not in a Party/Raid")
	end

	return false
end

function HealerProtection:GetCurrentChannel()
	local _channel = "PARTY"
	if HealerProtection:DBGV("channelchat", "AUTO") == "AUTO" then
		if IsInRaid() then
			_channel = "RAID"
		elseif IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
			_channel = "INSTANCE_CHAT"
		elseif IsInGroup() then
			_channel = "PARTY"
		end
	else
		_channel = HealerProtection:DBGV("channelchat", "AUTO")
	end

	return _channel
end

function HealerProtection:InInstance()
	if HPDEBUG then return true end
	local is, _ = IsInInstance()

	return is
end

function HealerProtection:CanWriteToChat(chan)
	local inInstance = HealerProtection:InInstance()
	if onceM1 and not inInstance and HealerProtection:DBGV("showoutsideofinstance", false) == false then
		onceM1 = false
		HealerProtection:MSG("Only shows Messages in Instances.")
	end

	if inInstance or HealerProtection:DBGV("showoutsideofinstance", false) then
		if HealerProtection:DBGV("printnothing", false) == true then
			if onceM2 then
				onceM2 = false
				HealerProtection:MSG("\"Print Nothing\" is enabled.")
			end

			return false
		elseif UnitInBattleground("player") ~= nil and HealerProtection:DBGV("showinbgs", false) == false then
			return false
		elseif UnitInRaid("player") ~= nil and HealerProtection:DBGV("showinraids", true) == false then
			return false
		else
			return true
		end
	end

	return false
end

function HealerProtection:GetLangMode()
	local fallback = "ENGLISH"
	if HealerProtection:DBGV("showonlyenglish", false) then
		fallback = "ENGLISH"
	elseif HealerProtection:DBGV("showonlytranslation", false) then
		fallback = "TRANSLATION"
	elseif HealerProtection:DBGV("showtranslation", true) then
		fallback = "BOTH"
	end

	return HealerProtection:DBGV("LANGMODE", fallback)
end

function HealerProtection:GetLang()
	if GetLocale() == "enUS" then return GetLocale() end
	local mode = HealerProtection:GetLangMode()
	if mode == "TRANSLATION" then return GetLocale() end
	if mode == "BOTH" then return "enUS," .. GetLocale() end

	return "enUS"
end

local function BuildChatText(formatStr, lang, val1text, val1val, val2text, val2val)
	if val2text then return string.format(formatStr, HealerProtection:TryTrans(val1text, lang, val1val), HealerProtection:TryTrans(val2text, lang, val2val)) end
	if val1text then return string.format(formatStr, HealerProtection:TryTrans(val1text, lang, val1val)) end

	return ""
end

function HealerProtection:GetDefaultChatText(formatStr, val1text, val1val, val2text, val2val)
	local lang = HealerProtection:GetLang()
	local msg
	if lang == "enUS" then
		msg = BuildChatText(formatStr, "enUS", val1text, val1val, val2text, val2val)
	elseif lang == GetLocale() then
		msg = BuildChatText(formatStr, GetLocale(), val1text, val1val, val2text, val2val)
	else
		msg = BuildChatText(formatStr, "enUS", val1text, val1val, val2text, val2val) .. " [" .. BuildChatText(formatStr, GetLocale(), val1text, val1val, val2text, val2val) .. "]"
	end

	return msg .. "."
end

HealerProtection.CUSTOMMESSAGES = {
	{
		["id"] = "AGGRO",
		["label"] = "aggro",
		["placeholders"] = ""
	},
	{
		["id"] = "OOM",
		["label"] = "outofmana",
		["placeholders"] = "{mana}"
	},
	{
		["id"] = "NEAROOM",
		["label"] = "nearoutofmana",
		["placeholders"] = "{mana}"
	},
	{
		["id"] = "NEARDEATH",
		["label"] = "neardeath",
		["placeholders"] = "{health}"
	},
	{
		["id"] = "DRINKINGEATING",
		["label"] = "drinkingeating",
		["placeholders"] = ""
	},
	{
		["id"] = "HEALERDEAD",
		["label"] = "healerisdead",
		["placeholders"] = ""
	},
	{
		["id"] = "NOTINSIGHT",
		["label"] = "notinsight",
		["placeholders"] = "{target}"
	},
}

function HealerProtection:GetCustomMessageDefault(id, manaReadable)
	if id == "AGGRO" then return HealerProtection:GetDefaultChatText("{rt8} %s", "LID_ihaveaggro") end
	if id == "OOM" then
		if manaReadable then return HealerProtection:GetDefaultChatText("(%s) %s", "LID_xmana", "{mana}", "LID_outofmana") end

		return HealerProtection:GetDefaultChatText("%s", "LID_outofmana")
	end

	if id == "NEAROOM" then
		if manaReadable then return HealerProtection:GetDefaultChatText("(%s) %s", "LID_xmana", "{mana}", "LID_nearoutofmana") end

		return HealerProtection:GetDefaultChatText("%s", "LID_nearoutofmana")
	end

	if id == "NEARDEATH" then return HealerProtection:GetDefaultChatText("%s (%s)", "LID_neardeath", nil, "LID_xhealth", "{health}") end
	if id == "DRINKINGEATING" then return HealerProtection:GetDefaultChatText("%s", "LID_drinkingeating") end
	if id == "HEALERDEAD" then return HealerProtection:GetDefaultChatText("%s", "LID_healerisdead") end
	if id == "NOTINSIGHT" then return HealerProtection:GetDefaultChatText("%s", "Target is not in the field of view ({target})") end

	return ""
end

function HealerProtection:GetCustomMessage(id)
	local text = HealerProtection:DBGV("MSG_" .. id, "")
	if type(text) ~= "string" or strtrim(text) == "" then return nil end

	return text
end

function HealerProtection:ToChatAlert(id, values, formatStr, val1text, val1val, val2text, val2val)
	local custom = HealerProtection:GetCustomMessage(id)
	if custom == nil then
		HealerProtection:ToCurrentChat(formatStr, val1text, val1val, val2text, val2val)

		return
	end

	values = values or {}
	local text = custom:gsub(
		"{(%a+)}",
		function(name)
			name = string.lower(name)
			if name ~= "mana" and name ~= "health" and name ~= "target" then return nil end
			local value = values[name]
			if value == nil then return "?" end

			return tostring(value)
		end
	)

	HealerProtection:SendChatText(text)
end

function HealerProtection:ToCurrentChat(formatStr, val1text, val1val, val2text, val2val)
	HealerProtection:SendChatText(HealerProtection:GetDefaultChatText(formatStr, val1text, val1val, val2text, val2val))
end

function HealerProtection:GetChatChannel()
	local _channel = HealerProtection:GetCurrentChannel()
	if not HealerProtection:InInstance() and not UnitInBattleground("player") and (_channel == "YELL" or _channel == "SAY") then
		_channel = "PARTY"
	end

	return _channel
end

function HealerProtection:SendChatText(msg)
	local _channel = HealerProtection:GetChatChannel()
	local prefix = HealerProtection:DBGV("prefix", "[Healer Protection]")
	local suffix = HealerProtection:DBGV("suffix", "")
	if prefix ~= "" and prefix ~= " " then
		prefix = prefix .. " "
	elseif prefix == " " then
		prefix = ""
	end

	if suffix ~= "" and suffix ~= " " then
		suffix = " " .. suffix
	elseif suffix == " " then
		suffix = ""
	end

	if HealerProtection:CanWriteToChat(_channel) then
		local mes = prefix .. msg .. suffix
		if mes ~= nil then
			local openChannel = (_channel == "SAY" or _channel == "YELL") and IsInInstance()
			if HPDEBUG and not IsInGroup() and not openChannel then
				HealerProtection:MSG("[" .. _channel .. "] " .. mes)

				return
			end

			if HealerProtection:IsChatLocked() then return end
			if C_ChatInfo and C_ChatInfo.SendChatMessage then
				C_ChatInfo.SendChatMessage(mes, _channel)
			else
				local SendChatMessage = getglobal("SendChatMessage")
				if SendChatMessage then
					SendChatMessage(mes, _channel)
				end
			end
		end
	end
end

function HealerProtection:Setup()
	if HealerProtection:IsSetup() then
		if not InCombatLockdown() then
			HPTABPC = HPTABPC or {}
			HealerProtection:SetSetup(false)
			warning_aggro = CreateFrame("Frame", nil, UIParent)
			warning_aggro:SetFrameStrata("BACKGROUND")
			warning_aggro:SetWidth(128)
			warning_aggro:SetHeight(64)
			warning_aggro.text = warning_aggro:CreateFontString(nil, "ARTWORK")
			warning_aggro.text:SetFont(STANDARD_TEXT_FONT, 20, "OUTLINE")
			warning_aggro.text:SetPoint("CENTER", 0, 300)
			warning_aggro.text:SetText(HealerProtection:Trans("LID_youhaveaggro") .. "!")
			warning_aggro.text:SetTextColor(1, 0, 0, 1)
			warning_aggro:SetPoint("CENTER", 0, 0)
			warning_aggro:Hide()
			local function IsSecret(val)
				return HealerProtection:IsSecret(val)
			end

			local function AnnounceNotInSight(reason, checkSpell)
				if not HealerProtection:DBGV("notinsight", false) then return end
				local TName = UnitName("target")
				if TName == nil or IsSecret(TName) then return end
				if lasttarget ~= TName or delayrange < GetTime() then
					delayrange = GetTime() + 1
					lasttarget = TName
					local targetFriend = UnitIsFriend("player", "target")
					if IsSecret(targetFriend) or not targetFriend then return end
					if checkSpell and not checkSpell() then return end
					local tex = "Target is not in the field of view (" .. TName .. ")"
					if reason and HealerProtection:GetLangMode() ~= "ENGLISH" and GetLocale() ~= "enUS" then
						tex = tex .. " [" .. reason .. " (" .. TName .. ")]"
					end

					HealerProtection:ToChatAlert("NOTINSIGHT", {["target"] = TName}, "%s", tex)
				end
			end

			local function OnEvent(sel, event, ...)
				if event == "UI_ERROR_MESSAGE" then
					local _, message = ...
					if message == nil or IsSecret(message) or SPELL_FAILED_LINE_OF_SIGHT == nil then return end
					if message == SPELL_FAILED_LINE_OF_SIGHT then
						AnnounceNotInSight(message)
					end

					return
				end

				local _, eventtype, _, _, _, _, _, _, _, _, _, _, mm, _, reason = CombatLogGetCurrentEventInfo()
				if eventtype == "SPELL_CAST_FAILED" then
					AnnounceNotInSight(reason, function() return HealerProtection:IsSpellInRange(mm) end)
				end
			end

			local f = CreateFrame("Frame")
			if not HealerProtection:IsForever() and HealerProtection:GetWoWBuildNr() < 120000 then
				f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
			else
				f:RegisterEvent("UI_ERROR_MESSAGE")
			end

			f:SetScript("OnEvent", OnEvent)
			local channeling = CreateFrame("Frame")
			channeling:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
			channeling:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
			channeling:SetScript(
				"OnEvent",
				function(sel, event, ...)
					if event == "UNIT_SPELLCAST_CHANNEL_START" then
						isChanneling = true
					elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
						isChanneling = false
					end
				end
			)

			HealerProtection.manaSpellsDirty = true
			local spells = CreateFrame("Frame")
			spells:RegisterEvent("SPELLS_CHANGED")
			spells:RegisterEvent("PLAYER_ENTERING_WORLD")
			spells:RegisterEvent("PLAYER_REGEN_ENABLED")
			spells:RegisterEvent("PLAYER_DEAD")
			spells:SetScript(
				"OnEvent",
				function(sel, event)
					if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
						HealerProtection.manaSpellsDirty = true
					end

					if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_DEAD" then
						ClearAggro()
					end
				end
			)

			HealerProtection:SetDbTab(HPTABPC)
			HealerProtection:InitSetting()
			C_Timer.NewTicker(1, HealerProtection.PrintChat)
		else
			C_Timer.After(
				0.1,
				function()
					HealerProtection:Setup()
				end
			)
		end
	end
end

local function PublicCall(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, value = pcall(fn, ...)
	if not ok or HealerProtection:IsSecret(value) then return nil end

	return value
end

local scannerTooltip = CreateFrame("GameTooltip", "ScannerTooltip", nil, "GameTooltipTemplate")
scannerTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
local drinkFoodWords = nil
local function AddDrinkFoodWord(list, seen, word)
	if type(word) ~= "string" or word == "" or HealerProtection:IsSecret(word) or seen[word] then return end
	seen[word] = true
	local pattern = nil
	if word:match("^[%a]+$") then
		pattern = "%f[%a]" .. word .. "%f[%A]"
	end

	list[#list + 1] = {
		word = word,
		pattern = pattern
	}
end

local function GetDrinkFoodWords()
	if drinkFoodWords ~= nil then return drinkFoodWords end
	local list = {}
	local seen = {}
	local getName = C_Spell and C_Spell.GetSpellName or GetSpellInfo
	AddDrinkFoodWord(list, seen, TUTORIAL_TITLE12 or "Drink")
	AddDrinkFoodWord(list, seen, TUTORIAL_TITLE11 or "Food")
	AddDrinkFoodWord(list, seen, PublicCall(getName, 430))
	AddDrinkFoodWord(list, seen, PublicCall(getName, 433))
	AddDrinkFoodWord(list, seen, PublicCall(getName, 167152))
	drinkFoodWords = list

	return drinkFoodWords
end

local function MatchesDrinkFood(text)
	if type(text) ~= "string" or text == "" or HealerProtection:IsSecret(text) then return false end
	for _, entry in ipairs(GetDrinkFoodWords()) do
		if text == entry.word then return true end
		if entry.pattern then
			if text:find(entry.pattern) then return true end
		elseif text:find(entry.word, 1, true) then
			return true
		end
	end

	return false
end

local drinkFoodSpellIDs = {
	[23698] = true,
}

local function IsDrinkFoodSpellID(spellID)
	if spellID == nil or HealerProtection:IsSecret(spellID) then return false end

	return drinkFoodSpellIDs[spellID] == true
end

function HealerProtection:IsUnitDrinking(unit)
	unit = unit or "player"
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
		if not ok or secret then return false end
	end

	if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
		for i = 1, 40 do
			local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
			if ok and aura == nil then break end
			if ok and type(aura) == "table" and not HealerProtection:IsSecret(aura) and (IsDrinkFoodSpellID(aura.spellId) or MatchesDrinkFood(aura.name)) then return true end
		end
	elseif C_TooltipInfo and C_TooltipInfo.GetUnitAura then
		for i = 1, 40 do
			local ok, tooltipData = pcall(C_TooltipInfo.GetUnitAura, unit, i, "HELPFUL")
			if ok and tooltipData == nil then break end
			if ok and type(tooltipData) == "table" and not HealerProtection:IsSecret(tooltipData) then
				if IsDrinkFoodSpellID(tooltipData.id) then return true end
				local lines = tooltipData.lines
				if type(lines) == "table" and not HealerProtection:IsSecret(lines) then
					local line = lines[1]
					if type(line) == "table" and not HealerProtection:IsSecret(line) and MatchesDrinkFood(line.leftText) then return true end
				end
			end
		end
	else
		for i = 1, 40 do
			if type(UnitAura) == "function" then
				local okAura, _, _, _, _, _, _, _, _, _, auraSpellID = pcall(UnitAura, unit, i, "HELPFUL")
				if okAura and IsDrinkFoodSpellID(auraSpellID) then return true end
			end

			scannerTooltip:ClearLines()
			scannerTooltip:SetUnitAura(unit, i, "HELPFUL")
			local line = _G["ScannerTooltipTextLeft1"]
			if line == nil then break end
			local text = line:GetText()
			if text == nil then break end
			if MatchesDrinkFood(text) then return true end
		end
	end

	return false
end

local function CanAnnounce(key)
	local cooldown = HealerProtection:DBGV("REPEATCOOLDOWN", 20)
	if cooldown <= 0 then return true end
	local now = GetTime()
	local last = lastAnnounce[key]
	if last ~= nil and now - last < cooldown then return false end
	lastAnnounce[key] = now

	return true
end

local function IsMaxManaDrained(manamax)
	if manamax <= 0 then return true end
	if HealerProtection:DBGV("IGNOREMAXMANADRAIN", true) == false then return false end
	if maxManaPeak > 0 and manamax < maxManaPeak * 0.5 then return true end

	return false
end

function HealerProtection:IsSecretClient()
	return HealerProtection:IsForever() or HealerProtection:GetWoWBuildNr() >= 120000
end

function HealerProtection:PublicNumber(unit, fn)
	local value = PublicCall(fn, unit)
	if type(value) ~= "number" then return nil end

	return value
end

function HealerProtection:GetPublicHealthPercent()
	local hp = HealerProtection:PublicNumber("player", UnitHealth)
	local hpmax = HealerProtection:PublicNumber("player", UnitHealthMax)
	if hp == nil or hpmax == nil or hpmax <= 0 then return nil end

	return HealerProtection:MathR(hp / hpmax * 100, 1)
end

function HealerProtection:IsTankingEnemy(token)
	if PublicCall(UnitExists, token) ~= true then return false end
	if PublicCall(UnitIsDeadOrGhost, token) == true then return false end
	if PublicCall(UnitCanAttack, "player", token) ~= true then return false end
	if PublicCall(UnitAffectingCombat, token) == false then return false end
	if PublicCall(UnitIsUnit, token .. "target", "player") == true then return true end
	if type(UnitDetailedThreatSituation) == "function" then
		local ok, tanking, status = pcall(UnitDetailedThreatSituation, "player", token)
		if ok then
			if not HealerProtection:IsSecret(tanking) and tanking == true then return true end
			if not HealerProtection:IsSecret(status) and type(status) == "number" and status >= 2 then return true end
		end
	end

	return false
end

function HealerProtection:Emote(token)
	if token == nil then return end
	if HPDEBUG and not IsInGroup() then return end
	if HealerProtection:IsChatLocked() then return end
	if HealerProtection:IsSecretClient() then
		if InCombatLockdown() or PublicCall(UnitAffectingCombat, "player") == true then return end
		if C_RestrictedActions ~= nil and Enum ~= nil and Enum.AddOnRestrictionType ~= nil then
			local types = Enum.AddOnRestrictionType
			if IsRestrictionActive(types.Combat) or IsRestrictionActive(types.Map) then return end
		end

		local inInst = IsInInstance()
		if not inInst then return end
	end

	local performEmote = C_ChatInfo ~= nil and type(C_ChatInfo.PerformEmote) == "function" and C_ChatInfo.PerformEmote or DoEmote
	if type(performEmote) ~= "function" then return end
	performEmote(token)
end

function HealerProtection:GetEnemyTokens()
	local tokens = {"target", "focus", "mouseover", "boss1", "boss2", "boss3", "boss4", "boss5"}
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			tokens[#tokens + 1] = "raid" .. i .. "target"
		end
	else
		for i = 1, GetNumSubgroupMembers() do
			tokens[#tokens + 1] = "party" .. i .. "target"
		end
	end

	if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
		local ok, plates = pcall(C_NamePlate.GetNamePlates)
		if ok and type(plates) == "table" then
			for _, plate in ipairs(plates) do
				local token = plate.namePlateUnitToken or plate.unitToken or plate.UnitFrame and plate.UnitFrame.unit
				if type(token) == "string" and not HealerProtection:IsSecret(token) then
					tokens[#tokens + 1] = token
				end
			end
		end
	end

	return tokens
end

function HealerProtection:IsTargetedByEnemy()
	for _, token in ipairs(HealerProtection:GetEnemyTokens()) do
		if HealerProtection:IsTankingEnemy(token) then return true end
	end

	return false
end

function HealerProtection:GetAggroStatus()
	if not InCombatLockdown() and PublicCall(UnitAffectingCombat, "player") ~= true then return 0 end
	local ok, status = pcall(UnitThreatSituation, "player")
	if ok and type(status) == "number" and not HealerProtection:IsSecret(status) then
		if status >= 2 then return status end

		return 0
	end

	if HealerProtection:IsTargetedByEnemy() then return 3 end

	return 0
end

function HealerProtection:GetManaCost(spellID)
	local getCost = C_Spell and C_Spell.GetSpellPowerCost or GetSpellPowerCost
	local costs = PublicCall(getCost, spellID)
	if type(costs) ~= "table" then return nil end
	local manaType = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
	for _, entry in ipairs(costs) do
		local cost = entry.cost
		if entry.type == manaType and type(cost) == "number" and not HealerProtection:IsSecret(cost) and cost > 0 then return cost end
	end

	return nil
end

function HealerProtection:ForEachSpellbookSpell(callback)
	if C_SpellBook and type(C_SpellBook.GetNumSpellBookSkillLines) == "function" and Enum and Enum.SpellBookSpellBank then
		for i = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
			if line and not line.offSpecID then
				for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
					local item = C_SpellBook.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player)
					if item and item.itemType == Enum.SpellBookItemType.Spell and not item.isPassive and item.spellID then
						callback(item.spellID)
					end
				end
			end
		end
	elseif type(GetNumSpellTabs) == "function" then
		for i = 1, GetNumSpellTabs() do
			local _, _, offset, numSlots = GetSpellTabInfo(i)
			for slot = offset + 1, offset + numSlots do
				local spellType, spellID = GetSpellBookItemInfo(slot, "spell")
				if spellType == "SPELL" and spellID and not IsPassiveSpell(slot, "spell") then
					callback(spellID)
				end
			end
		end
	end
end

function HealerProtection:ScanManaSpells()
	local byName = {}
	local allRanks = {}
	local seen = {}
	local getName = C_Spell and C_Spell.GetSpellName or GetSpellInfo
	HealerProtection:ForEachSpellbookSpell(
		function(spellID)
			local cost = HealerProtection:GetManaCost(spellID)
			if cost then
				if not seen[spellID] then
					seen[spellID] = true
					allRanks[#allRanks + 1] = {
						id = spellID,
						cost = cost
					}
				end

				local name = PublicCall(getName, spellID) or spellID
				local entry = byName[name]
				if entry == nil or cost > entry.cost then
					byName[name] = {
						id = spellID,
						cost = cost
					}
				end
			end
		end
	)

	local list = {}
	for _, entry in pairs(byName) do
		list[#list + 1] = entry
	end

	table.sort(list, function(a, b) return a.cost < b.cost end)
	table.sort(allRanks, function(a, b) return a.cost < b.cost end)
	HealerProtection.manaSpellList = allRanks
	HealerProtection.manaSpellHigh = list[#list] and list[#list].id or nil
	HealerProtection.manaSpellsLow = {}
	for i = 1, math.min(3, #list) do
		HealerProtection.manaSpellsLow[i] = list[i].id
	end

	HealerProtection.manaSpellsDirty = false
end

function HealerProtection:GetManaThresholdSpell(percent)
	local list = HealerProtection.manaSpellList
	if list == nil or #list == 0 or maxManaPeak <= 0 then return nil end
	local target = maxManaPeak * percent / 100
	local best, bestDiff = nil, nil
	for _, entry in ipairs(list) do
		local diff = math.abs(entry.cost - target)
		if bestDiff == nil or diff < bestDiff then
			best = entry.id
			bestDiff = diff
		end
	end

	return best
end

function HealerProtection:GetManaResetSpell(percent)
	local list = HealerProtection.manaSpellList
	if list == nil or #list == 0 or maxManaPeak <= 0 then return HealerProtection.manaSpellHigh end
	local triggerID = HealerProtection:GetManaThresholdSpell(percent)
	local triggerCost = 0
	for _, entry in ipairs(list) do
		if entry.id == triggerID then
			triggerCost = entry.cost
			break
		end
	end

	local target = maxManaPeak * (percent + 20) / 100
	local fallback = nil
	for _, entry in ipairs(list) do
		if entry.cost > triggerCost then
			if entry.cost >= target then return entry.id end
			fallback = entry.id
		end
	end

	return fallback or HealerProtection.manaSpellHigh
end

function HealerProtection:AreLowSpellsOutOfMana()
	local spells = HealerProtection.manaSpellsLow
	if spells == nil or #spells == 0 then return nil end
	for _, spellID in ipairs(spells) do
		local noMana = HealerProtection:IsSpellOutOfMana(spellID)
		if noMana ~= true then return noMana end
	end

	return true
end

function HealerProtection:IsSpellOutOfMana(spellID)
	if spellID == nil then return nil end
	local isUsable = C_Spell and C_Spell.IsSpellUsable or IsUsableSpell
	if type(isUsable) ~= "function" then return nil end
	local ok, usable, noMana = pcall(isUsable, spellID)
	if not ok then return nil end
	local usableSecret = HealerProtection:IsSecret(usable)
	local noManaSecret = HealerProtection:IsSecret(noMana)
	if not noManaSecret and noMana == true then return true end
	if not usableSecret and not noManaSecret and usable == true then return false end

	return nil
end

function HealerProtection:PrintChat()
	local _channel = HealerProtection:GetCurrentChannel()
	if not HealerProtection:CanWriteToChat(_channel) then
		ClearAggro()
		isdrinkingeating = false

		return
	end

	if HealerProtection:IsLoaded() then
		local roleToken = HealerProtection:GetRole("player")
		if HealerProtection:DBGV("showasnothealer", false) == false and (roleToken == "DAMAGER" or roleToken == "TANK") and not isNotHealerWarning then
			isNotHealerWarning = true
			HealerProtection:MSG("You are not a Healer.")
		end

		if (roleToken == "HEALER" or HealerProtection:DBGV("showasnothealer", false)) and not HealerProtection:DBGV("printnothing", false) then
			if PublicCall(UnitIsDeadOrGhost, "player") ~= true then
				isdead = false
				if HealerProtection:DBGV("AGGRO", true) then
					local status = HealerProtection:GetAggroStatus()
					local hpperc = HealerProtection:GetPublicHealthPercent()
					local healthOk = HealerProtection:IsSecretClient() or hpperc == nil or hpperc < HealerProtection:DBGV("AGGROPercentage", 50)
					if status ~= nil then
						if status > 0 and healthOk then
							aggro = true
							if not aggroAnnounced then
								local wantChat = HealerProtection:DBGV("showaggrochat", true)
								local wantEmote = HealerProtection:DBGV("showaggroemote", true) and not isChanneling
								if not ((wantChat or wantEmote) and HealerProtection:IsChatLocked()) then
									aggroAnnounced = true
									if (wantChat or wantEmote) and HealerProtection:AllowedTo() and CanAnnounce("AGGRO") then
										if wantChat then
											HealerProtection:ToChatAlert("AGGRO", nil, "{rt8} %s", "LID_ihaveaggro")
										end

										if wantEmote then
											HealerProtection:Emote("helpme")
										end
									end
								end
							end
						elseif status == 0 and aggro then
							aggro = false
							aggroAnnounced = false
						end
					else
						aggro = false
						aggroAnnounced = false
					end

					if warning_aggro then
						if aggro then
							warning_aggro:Show()
						else
							warning_aggro:Hide()
						end
					end
				else
					ClearAggro()
				end

				-- MANA Logic
				local _, powerToken, _, _, _ = UnitPowerType("player")
				if powerToken == "MANA" then
					local mana = HealerProtection:PublicNumber("player", UnitPower)
					local manamax = HealerProtection:PublicNumber("player", UnitPowerMax)
					if manamax ~= nil and (manamax > maxManaPeak or not InCombatLockdown()) then
						maxManaPeak = manamax
					end

					local manadrained = manamax ~= nil and IsMaxManaDrained(manamax)
					local manaperc = nil
					if mana ~= nil and manamax ~= nil and manamax > 0 then
						manaperc = HealerProtection:MathR((mana / manamax) * 100, 1)
					end

					local healthperc = HealerProtection:GetPublicHealthPercent()
					if manaperc == nil then
						if HealerProtection.manaSpellsDirty and not InCombatLockdown() then
							HealerProtection:ScanManaSpells()
						end

						local oomPerc = HealerProtection:DBGV("OOMPercentage", 10)
						local nearPerc = HealerProtection:DBGV("NEAROOMPercentage", 30)
						local oomSpell = HealerProtection:GetManaThresholdSpell(oomPerc)
						local nearSpell = HealerProtection:GetManaThresholdSpell(nearPerc) or HealerProtection.manaSpellHigh
						if oom and HealerProtection:IsSpellOutOfMana(HealerProtection:GetManaResetSpell(oomPerc)) == false then
							oom = false
						end

						if nearoom and HealerProtection:IsSpellOutOfMana(HealerProtection:GetManaResetSpell(nearPerc)) == false then
							nearoom = false
						end

						local oomNow
						if oomSpell then
							oomNow = HealerProtection:IsSpellOutOfMana(oomSpell)
						else
							oomNow = HealerProtection:AreLowSpellsOutOfMana()
						end

						if HealerProtection:DBGV("OOM", true) and not oom and oomNow then
							local wantChat = HealerProtection:DBGV("showoomchat", true)
							local wantEmote = HealerProtection:DBGV("showoomemote", true) and not isChanneling
							if not ((wantChat or wantEmote) and HealerProtection:IsChatLocked()) then
								oom = true
								if (wantChat or wantEmote) and HealerProtection:AllowedTo() and CanAnnounce("OOM") then
									if wantChat then
										HealerProtection:ToChatAlert("OOM", nil, "%s", "LID_outofmana")
									end

									if wantEmote then
										HealerProtection:Emote("oom")
									end
								end
							end
						end

						if HealerProtection:DBGV("NEAROOM", true) and not oom and not nearoom and HealerProtection:IsSpellOutOfMana(nearSpell) then
							local wantChat = HealerProtection:DBGV("shownearoomchat", true)
							local wantEmote = HealerProtection:DBGV("shownearoomemote", true) and not isChanneling
							if not ((wantChat or wantEmote) and HealerProtection:IsChatLocked()) then
								nearoom = true
								if (wantChat or wantEmote) and HealerProtection:AllowedTo() and CanAnnounce("NEAROOM") then
									if wantChat then
										HealerProtection:ToChatAlert("NEAROOM", nil, "%s", "LID_nearoutofmana")
									end

									if wantEmote then
										HealerProtection:Emote("incoming")
									end
								end
							end
						end
					end

					-- OOM
					if manaperc ~= nil and HealerProtection:DBGV("OOM", true) and not manadrained then
						if manaperc <= HealerProtection:DBGV("OOMPercentage", 10) and not oom then
							local wantChat = HealerProtection:DBGV("showoomchat", true)
							local wantEmote = HealerProtection:DBGV("showoomemote", true) and not isChanneling
							if not ((wantChat or wantEmote) and HealerProtection:IsChatLocked()) then
								oom = true
								if (wantChat or wantEmote) and HealerProtection:AllowedTo() and CanAnnounce("OOM") then
									if wantChat then
										HealerProtection:ToChatAlert("OOM", {["mana"] = manaperc}, "(%s) %s", "LID_xmana", manaperc, "LID_outofmana")
									end

									if wantEmote then
										HealerProtection:Emote("oom")
									end
								end
							end
						elseif manaperc > HealerProtection:DBGV("OOMPercentage", 10) + 20 and oom then
							oom = false
						end
					end

					-- Near OOM
					if manaperc ~= nil and HealerProtection:DBGV("NEAROOM", true) and not oom and not manadrained then
						if manaperc <= HealerProtection:DBGV("NEAROOMPercentage", 30) and not nearoom then
							local wantChat = HealerProtection:DBGV("shownearoomchat", true)
							local wantEmote = HealerProtection:DBGV("shownearoomemote", true) and not isChanneling
							if not ((wantChat or wantEmote) and HealerProtection:IsChatLocked()) then
								nearoom = true
								if (wantChat or wantEmote) and HealerProtection:AllowedTo() and CanAnnounce("NEAROOM") then
									if wantChat then
										HealerProtection:ToChatAlert("NEAROOM", {["mana"] = manaperc}, "(%s) %s", "LID_xmana", manaperc, "LID_nearoutofmana")
									end

									if wantEmote then
										HealerProtection:Emote("incoming")
									end
								end
							end
						elseif manaperc > HealerProtection:DBGV("NEAROOMPercentage", 30) + 20 and nearoom then
							nearoom = false
						end
					end

					-- Near Death
					if healthperc ~= nil and HealerProtection:DBGV("NEARDEATH", true) then
						if healthperc <= HealerProtection:DBGV("NEARDEATHPercentage", 30) and not neardeath then
							local wantChat = HealerProtection:DBGV("showneardeathchat", true)
							local wantEmote = HealerProtection:DBGV("showneardeathemote", true) and not isChanneling
							if not ((wantChat or wantEmote) and HealerProtection:IsChatLocked()) then
								neardeath = true
								if (wantChat or wantEmote) and HealerProtection:AllowedTo() and CanAnnounce("NEARDEATH") then
									if wantChat then
										HealerProtection:ToChatAlert("NEARDEATH", {["health"] = healthperc}, "%s (%s)", "LID_neardeath", nil, "LID_xhealth", healthperc)
									end

									if wantEmote then
										HealerProtection:Emote("flee")
									end
								end
							end
						elseif healthperc > HealerProtection:DBGV("NEARDEATHPercentage", 30) + 20 and neardeath then
							neardeath = false
						end
					end
				end

				if HealerProtection:DBGV("DRINKINGEATING", true) then
					local active = HealerProtection:IsUnitDrinking()
					if active and not isdrinkingeating then
						local wantChat = HealerProtection:DBGV("showdrinkingeatingchat", true)
						local wantEmote = HealerProtection:DBGV("showdrinkingeatingemote", true) and not isChanneling
						if not ((wantChat or wantEmote) and HealerProtection:IsChatLocked()) then
							isdrinkingeating = true
							if (wantChat or wantEmote) and HealerProtection:AllowedTo() and CanAnnounce("DRINKINGEATING") then
								if wantChat then
									HealerProtection:ToChatAlert("DRINKINGEATING", nil, "%s", "LID_drinkingeating")
								end

								if wantEmote then
									HealerProtection:Emote("drink")
								end
							end
						end
					elseif not active and isdrinkingeating then
						isdrinkingeating = false
					end
				else
					isdrinkingeating = false
				end
			else
				ClearAggro()
				isdrinkingeating = false
				if PublicCall(UnitIsDead, "player") == true and not isdead then
					local wantChat = HealerProtection:DBGV("deathmessage", true)
					if not (wantChat and HealerProtection:IsChatLocked()) then
						isdead = true
						if wantChat then
							HealerProtection:ToChatAlert("HEALERDEAD", nil, "%s", "LID_healerisdead")
						end
					end
				end
			end
		else
			ClearAggro()
			isdrinkingeating = false
		end
	end
end
