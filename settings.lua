local AddonName, HealerProtection = ...
local hpset = nil
local DEFAULT_WIDTH = 700
local DEFAULT_HEIGHT = 540
local MIN_WIDTH = 580
local MIN_HEIGHT = 300

function HealerProtection:ToggleSettings()
	if hpset == nil then return end
	hpset:Toggle()
end

local function GetSettingsTitle()
	return string.format("|T%s:16:16:0:0|t HealerProtection by |cff55d2ffD4KiR |T132115:16:16:0:0|t v%s", HealerProtection:GetAddonIcon(), HealerProtection:GetVersion())
end

local function GetCollapsed(key)
	if key == nil then return nil end
	if type(HPTABPC) ~= "table" then return nil end
	if type(HPTABPC["COLLAPSED"]) ~= "table" then return nil end
	return HPTABPC["COLLAPSED"][key]
end

local function SetCollapsed(key, collapsed)
	if key == nil then return end
	if type(HPTABPC) ~= "table" then return end
	if type(HPTABPC["COLLAPSED"]) ~= "table" then HPTABPC["COLLAPSED"] = {} end
	if collapsed then
		HPTABPC["COLLAPSED"][key] = true
	else
		HPTABPC["COLLAPSED"][key] = nil
	end
end

local function AddCategory(key, level, labelKey, navIcon, navSection)
	hpset:AddCategory({
		["label"] = labelKey or ("LID_" .. key),
		["key"] = key,
		["search"] = key,
		["level"] = level or 1,
		["navIcon"] = navIcon,
		["navSection"] = navSection
	})
end

local LABELS = {
	["AGGRO"] = "aggro",
	["OOM"] = "outofmana",
	["NEAROOM"] = "nearoutofmana",
	["NEARDEATH"] = "neardeath",
	["DRINKINGEATING"] = "drinkingeating",
}

local function AddCheckbox(key, default, func)
	local label = LABELS[key] or key
	local search = key
	if label ~= key then search = key .. " " .. label end
	return hpset:AddCheckbox({
		["label"] = "LID_" .. label,
		["search"] = search,
		["value"] = HealerProtection:DBGV(key, default),
		["func"] = function(value)
			HealerProtection:DBSV(key, value)
			if func then func() end
			hpset:UpdateDependencies()
		end
	})
end

local function AddSlider(key, default, min, max, step, decimals, func)
	return hpset:AddSlider({
		["label"] = "LID_" .. key,
		["search"] = key,
		["value"] = HealerProtection:DBGV(key, default),
		["min"] = min,
		["max"] = max,
		["step"] = step,
		["decimals"] = decimals,
		["func"] = function(value)
			HealerProtection:DBSV(key, value)
			if func then func() end
		end
	})
end

local function AddEditbox(key, default)
	return hpset:AddEditbox({
		["label"] = "LID_" .. key,
		["search"] = key,
		["value"] = HealerProtection:DBGV(key, default),
		["maxLetters"] = 20,
		["func"] = function(value) HealerProtection:DBSV(key, value) end
	})
end

local function AddAlertChild(control, reqControl, key)
	hpset:AddRequirement(control, reqControl)
	hpset:AddDependency(control, function() return HealerProtection:DBGV(key, true) == true end, 1)
	return control
end

local customMessageBoxes = {}
local function RefreshCustomMessagePlaceholders()
	local manaReadable = HealerProtection:PublicNumber("player", UnitPowerMax) ~= nil
	for _, box in ipairs(customMessageBoxes) do
		box.hpPlaceholder:SetText(HealerProtection:GetCustomMessageDefault(box.hpMessageId, manaReadable))
		box.hpPlaceholder:SetShown(box:GetText() == "")
	end
end

local function AddCustomMessage(info)
	local key = "MSG_" .. info.id
	local holder = hpset:AddEditbox({
		["label"] = "LID_" .. info.label,
		["search"] = "custommessages " .. key .. " " .. info.label,
		["value"] = HealerProtection:DBGV(key, ""),
		["maxLetters"] = 200,
		["added"] = "2026-12-09",
		["func"] = function(value) HealerProtection:DBSV(key, value) end
	})

	local box = holder.control
	box.hpMessageId = info.id
	box.hpPlaceholder = box:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	box.hpPlaceholder:SetPoint("LEFT", box, "LEFT", 0, 0)
	box.hpPlaceholder:SetPoint("RIGHT", box, "RIGHT", -4, 0)
	box.hpPlaceholder:SetJustifyH("LEFT")
	box.hpPlaceholder:SetWordWrap(false)
	box:HookScript("OnTextChanged", function(sel) sel.hpPlaceholder:SetShown(sel:GetText() == "") end)
	box:HookScript("OnShow", RefreshCustomMessagePlaceholders)
	box:HookScript(
		"OnEnter",
		function(sel)
			GameTooltip:SetOwner(sel, "ANCHOR_RIGHT")
			GameTooltip:SetText(HealerProtection:Trans("LID_" .. info.label))
			GameTooltip:AddLine(HealerProtection:Trans("LID_custommessagedefault"), 1, 1, 1, true)
			if info.placeholders ~= "" then
				GameTooltip:AddLine(HealerProtection:Trans("LID_custommessageplaceholders") .. ": " .. info.placeholders, 1, 1, 1, true)
			end

			GameTooltip:Show()
		end
	)

	box:HookScript("OnLeave", function() GameTooltip:Hide() end)
	function holder:ApplyTheme(p)
		if self.Label then self.Label:SetTextColor(unpack(p.labelText or p.text)) end
		if box.hpPlaceholder then box.hpPlaceholder:SetTextColor(unpack(p.muted)) end
	end

	tinsert(customMessageBoxes, box)
end

function HealerProtection:InitSetting()
	HPTAB = HPTAB or {}
	HPTAB["WHATSNEW"] = HPTAB["WHATSNEW"] or {}
	HPTABPC = HPTABPC or {}
	HPTABPC["MMBTNTAB"] = HPTABPC["MMBTNTAB"] or {}
	if HPTABPC["MMBTN"] == nil then
		HPTABPC["MMBTN"] = HealerProtection:GetWoWBuild() ~= "RETAIL"
	end

	HealerProtection:InitLanguage({
		["getDB"] = function() return HPTAB end,
		["key"] = "LANGUAGE",
		["onChange"] = function() RefreshCustomMessagePlaceholders() end
	})

	HealerProtection:InitAddonDesign({
		["getDB"] = function() return HPTAB end,
		["key"] = "DESIGN",
		["default"] = "modern"
	})

	if HealerProtection.CreateUIWhatsNew then
		HealerProtection.WhatsNew = HealerProtection:CreateUIWhatsNew({
			["name"] = "HealerProtectionWhatsNew",
			["title"] = GetSettingsTitle(),
			["db"] = HPTAB["WHATSNEW"],
			["since"] = "2026-12-28",
			["getSettings"] = function() return hpset end
		})
	end

	local function OnSlash(args)
		if type(args) == "string" and string.lower(strtrim(args)) == "debug" then
			HealerProtection:ToggleDebug()
		else
			HealerProtection:ToggleSettings()
		end
	end

	HealerProtection:AddSlash("hp", OnSlash)
	HealerProtection:AddSlash("healerprotection", OnSlash)
	customMessageBoxes = {}
	hpset = HealerProtection:CreateUIWindow(
		{
			["name"] = "HealerProtectionSettings",
			["pTab"] = {"CENTER"},
			["width"] = math.max(MIN_WIDTH, HealerProtection:DBGV("WINDOWWIDTH", DEFAULT_WIDTH)),
			["height"] = math.max(MIN_HEIGHT, HealerProtection:DBGV("WINDOWHEIGHT", DEFAULT_HEIGHT)),
			["minWidth"] = MIN_WIDTH,
			["minHeight"] = MIN_HEIGHT,
			["navigation"] = "pages",
			["navWidth"] = 192,
			["design"] = HealerProtection:GetDesign(),
			["onResize"] = function(width, height)
				HealerProtection:DBSV("WINDOWWIDTH", width)
				HealerProtection:DBSV("WINDOWHEIGHT", height)
			end,
			["getCollapsed"] = function(key) return GetCollapsed(key) end,
			["setCollapsed"] = function(key, collapsed) SetCollapsed(key, collapsed) end,
			["title"] = GetSettingsTitle()
		}
	)

	hpset:SetFrameLevel(110)
	hpset:SuspendLayout()
	hpset:AddSearch()
	hpset:AddDiscordFooter("https://discord.gg/GsfjVk8Ugn")

	AddCategory("alerts", 1, "LID_alerts", "Interface\\Icons\\Spell_Holy_PowerWordShield", "LID_NAV_ALERTS")
	AddCheckbox("deathmessage", true)
	AddCheckbox("notinsight", false)
	AddSlider("REPEATCOOLDOWN", 20, 0, 120, 1, 0)
	AddCategory("aggro", 2)
	local aggroCb = AddCheckbox("AGGRO", true)
	AddAlertChild(AddCheckbox("showaggrochat", true), aggroCb, "AGGRO")
	AddAlertChild(AddCheckbox("showaggroemote", true), aggroCb, "AGGRO")
	if not HealerProtection:IsSecretClient() then
		AddAlertChild(AddSlider("AGGROPercentage", 50, 20, 100, 1, 0), aggroCb, "AGGRO")
	end

	AddCategory("outofmana", 2)
	local oomCb = AddCheckbox("OOM", true)
	AddAlertChild(AddCheckbox("showoomchat", true), oomCb, "OOM")
	AddAlertChild(AddCheckbox("showoomemote", true), oomCb, "OOM")
	local manaReadable = HealerProtection:PublicNumber("player", UnitPowerMax) ~= nil
	if manaReadable then
		AddAlertChild(AddSlider("OOMPercentage", 10, 1, 30, 1, 0), oomCb, "OOM")
	end

	AddAlertChild(AddCheckbox("IGNOREMAXMANADRAIN", true), oomCb, "OOM")
	AddCategory("nearoutofmana", 2)
	local nearOomCb = AddCheckbox("NEAROOM", true)
	AddAlertChild(AddCheckbox("shownearoomchat", true), nearOomCb, "NEAROOM")
	AddAlertChild(AddCheckbox("shownearoomemote", true), nearOomCb, "NEAROOM")
	if manaReadable then
		AddAlertChild(AddSlider("NEAROOMPercentage", 50, 10, 50, 1, 0), nearOomCb, "NEAROOM")
	end

	AddCategory("neardeath", 2)
	local nearDeathCb = AddCheckbox("NEARDEATH", true)
	AddAlertChild(AddCheckbox("showneardeathchat", true), nearDeathCb, "NEARDEATH")
	AddAlertChild(AddCheckbox("showneardeathemote", true), nearDeathCb, "NEARDEATH")
	AddAlertChild(AddSlider("NEARDEATHPercentage", 50, 5, 40, 1, 0), nearDeathCb, "NEARDEATH")
	AddCategory("drinkingeating", 2)
	local drinkCb = AddCheckbox("DRINKINGEATING", true)
	AddAlertChild(AddCheckbox("showdrinkingeatingchat", true), drinkCb, "DRINKINGEATING")
	AddAlertChild(AddCheckbox("showdrinkingeatingemote", true), drinkCb, "DRINKINGEATING")

	AddCategory("output", 1, "LID_output", "Interface\\Icons\\INV_Misc_Note_01", "LID_NAV_CHAT")
	hpset:AddDropdown(
		{
			["label"] = "LID_channelchat",
			["search"] = "channelchat",
			["value"] = HealerProtection:DBGV("channelchat", "AUTO"),
			["choices"] = {
				{
					["value"] = "AUTO",
					["label"] = "LID_AUTO"
				},
				{
					["value"] = "PARTY",
					["label"] = "LID_PARTY"
				},
				{
					["value"] = "RAID",
					["label"] = "LID_RAID"
				},
				{
					["value"] = "INSTANCE_CHAT",
					["label"] = "LID_INSTANCE_CHAT"
				},
				{
					["value"] = "YELL",
					["label"] = "LID_YELL"
				},
				{
					["value"] = "SAY",
					["label"] = "LID_SAY"
				},
			},
			["func"] = function(value) HealerProtection:DBSV("channelchat", value) end
		}
	)

	AddEditbox("prefix", "[Healer Protection]")
	AddEditbox("suffix", "")
	AddCategory("language", 2)
	hpset:AddDropdown(
		{
			["label"] = "LID_LANGMODE",
			["search"] = "LANGMODE",
			["value"] = HealerProtection:GetLangMode(),
			["choices"] = {
				{
					["value"] = "BOTH",
					["label"] = "LID_englishandtranslation"
				},
				{
					["value"] = "ENGLISH",
					["label"] = "LID_showonlyenglish"
				},
				{
					["value"] = "TRANSLATION",
					["label"] = "LID_showonlytranslation"
				},
			},
			["func"] = function(value)
				HealerProtection:DBSV("LANGMODE", value)
				RefreshCustomMessagePlaceholders()
			end
		}
	)

	AddCategory("custommessages", 1, "LID_custommessages", "Interface\\Icons\\INV_Scroll_03", "LID_NAV_CHAT")
	for _, info in ipairs(HealerProtection.CUSTOMMESSAGES) do
		AddCustomMessage(info)
	end

	RefreshCustomMessagePlaceholders()

	AddCategory("visibility", 1, "LID_visibility", "Interface\\Icons\\Spell_Holy_SenseUndead", "LID_NAV_BEHAVIOR")
	AddCheckbox("showasnothealer", false)
	AddCheckbox("showinraids", true)
	AddCheckbox("showinbgs", false)
	AddCheckbox("showoutsideofinstance", false)

	AddCategory("GENERAL", 1, "LID_GENERAL", "Interface\\Icons\\Trade_Engineering", "LID_NAV_ADDON")
	hpset:AddAddonGeneralSettings({
		["getDB"] = function() return HPTAB end,
		["mmBtnName"] = "HealerProtection",
		["mmBtnKey"] = "MMBTN",
		["mmBtnDefault"] = HealerProtection:GetWoWBuild() ~= "RETAIL",
		["getMMBtn"] = function() return HPTABPC["MMBTN"] ~= false end,
		["setMMBtn"] = function(value)
			HPTABPC["MMBTN"] = value
			if value then
				HealerProtection:ShowMMBtn("HealerProtection")
			else
				HealerProtection:HideMMBtn("HealerProtection")
			end
		end,
		["getComp"] = function() return HPTABPC["ADDONCOMPARTMENT"] ~= false end,
		["setComp"] = function(value)
			HPTABPC["ADDONCOMPARTMENT"] = value
			HealerProtection:SetAddonCompartmentEnabled("HealerProtection", value)
		end,
		["designAdded"] = "2026-12-28",
		["compAdded"] = "2026-12-28",
		["whatsNew"] = HealerProtection.WhatsNew,
		["whatsNewAdded"] = "2026-12-28"
	})

	AddCheckbox("printnothing", false)
	hpset:UpdateDependencies()
	hpset:ResumeLayout()

	if HealerProtection.WhatsNew then
		C_Timer.After(2, function()
			if HealerProtection.WhatsNew and not InCombatLockdown() then HealerProtection.WhatsNew:ShowIfNew() end
		end)
	end
end

local HPloaded = false
local HPSETUP = false
function HealerProtection:IsLoaded()
	return HPloaded
end

function HealerProtection:IsSetup()
	return HPSETUP
end

function HealerProtection:SetSetup(val)
	HPSETUP = val
end

local fra = CreateFrame("FRAME")
fra:RegisterEvent("PLAYER_LOGIN")
fra:RegisterEvent("ADDON_LOADED")
function fra:OnEvent(event, addonName)
	if event == "ADDON_LOADED" then
		if addonName == AddonName then
			fra:UnregisterEvent("ADDON_LOADED")
			HPTAB = HPTAB or {}
			HPTABPC = HPTABPC or {}
			HPTABPC["MMBTNTAB"] = HPTABPC["MMBTNTAB"] or {}
			if HPTABPC["MMBTN"] == nil then
				HPTABPC["MMBTN"] = HealerProtection:GetWoWBuild() ~= "RETAIL"
			end

			HealerProtection:SetVersion()
			HealerProtection:CreateMinimapButton(
				{
					["name"] = "HealerProtection",
					["icon"] = HealerProtection:GetAddonIcon(),
					["dbtab"] = HPTABPC,
					["addoncompEnabled"] = HPTABPC["ADDONCOMPARTMENT"] ~= false,
					["vTT"] = {{string.format("|T%s:16:16:0:0|t HealerProtection", HealerProtection:GetAddonIcon()), "v" .. HealerProtection:GetVersion()}, {HealerProtection:Trans("LID_LEFTCLICK"), HealerProtection:Trans("LID_OPENSETTINGS")}, {HealerProtection:Trans("LID_RIGHTCLICK"), HealerProtection:Trans("LID_OPENSETTINGS")}, {HealerProtection:Trans("LID_SHIFTRIGHTCLICK"), HealerProtection:Trans("LID_HIDEMINIMAPBUTTON")}},
					["funcL"] = function()
						HealerProtection:ToggleSettings()
					end,
					["funcR"] = function()
						HealerProtection:ToggleSettings()
					end,
					["funcSR"] = function()
						HPTABPC["MMBTN"] = not HPTABPC["MMBTN"]
						if HPTABPC["MMBTN"] then
							HealerProtection:ShowMMBtn("HealerProtection")
						else
							HealerProtection:HideMMBtn("HealerProtection")
						end

						if hpset and hpset.SyncMMBtn then hpset:SyncMMBtn("HealerProtection", HPTABPC["MMBTN"]) end
					end,
					["dbkey"] = "MMBTN"
				}
			)
		end
	elseif event == "PLAYER_LOGIN" then
		HPloaded = true
		HPTAB = HPTAB or {}
		HPTABPC = HPTABPC or {}
		C_Timer.After(
			0,
			function()
				HealerProtection:SetSetup(true)
				HealerProtection:Setup()
			end
		)

		fra:UnregisterEvent("PLAYER_LOGIN")
	end
end

fra:SetScript("OnEvent", fra.OnEvent)
