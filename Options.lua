local _, ns = ...

-- Settings panel, in the Blizzard Settings API.

local Settings = Settings
local CreateSettingsButtonInitializer = CreateSettingsButtonInitializer
local SettingsPanel = SettingsPanel

function ns.OpenSettings()
	if not ns.settingsCategory then
		ns.InitOptions()
	end
	if not ns.settingsCategory then
		ns.Print("Couldn't open settings.")
		return
	end
	Settings.OpenToCategory(ns.settingsCategory:GetID())
end

function ns.InitOptions()
	if ns.settingsCategory then
		return
	end
	local category = Settings.RegisterVerticalLayoutCategory("Gear Stats")
	ns.settingsCategory = category
	local optionSettings = {}

	local enableSetting = Settings.RegisterAddOnSetting(
		category,
		"GS_ENABLED",
		"enabled",
		ns.db,
		Settings.VarType.Boolean,
		"Enable Gear Stats",
		ns.defaults.enabled
	)
	enableSetting:SetValueChangedCallback(function()
		ns.SetEnabled()
	end)
	optionSettings.enabled = enableSetting
	Settings.CreateCheckbox(
		category,
		enableSetting,
		"Shortens stat lines on items and shows what Strength, Agility, attack power, and mana per 5 seconds are worth."
	)

	local function GateOn(initializer)
		if not initializer then
			return
		end
		if initializer.AddModifyPredicate then
			initializer:AddModifyPredicate(function()
				return enableSetting:GetValue()
			end)
		end
		if initializer.AddEvaluateStateCVar then
			initializer:AddEvaluateStateCVar("GS_ENABLED")
		end
	end

	local shortenSetting = Settings.RegisterAddOnSetting(
		category,
		"GS_SHORTEN",
		"shorten",
		ns.db,
		Settings.VarType.Boolean,
		"Shorten stat lines",
		ns.defaults.shorten
	)
	optionSettings.shorten = shortenSetting
	local shortenCheckbox = Settings.CreateCheckbox(
		category,
		shortenSetting,
		"Turns a long stat sentence into a short line."
	)

	local valuesSetting = Settings.RegisterAddOnSetting(
		category,
		"GS_SHOW_VALUES",
		"showValues",
		ns.db,
		Settings.VarType.Boolean,
		"Show stat values",
		ns.defaults.showValues
	)
	optionSettings.showValues = valuesSetting
	local valuesCheckbox = Settings.CreateCheckbox(
		category,
		valuesSetting,
		"Shows attack power and armor for Strength and Agility, the Strength or Agility behind attack power, and the Spirit behind mana per 5 seconds."
	)

	GateOn(shortenCheckbox)
	GateOn(valuesCheckbox)

	local minimapSetting = Settings.RegisterAddOnSetting(
		category,
		"GS_SHOW_MINIMAP",
		"showMinimapButton",
		ns.db,
		Settings.VarType.Boolean,
		"Minimap button",
		ns.defaults.showMinimapButton
	)
	minimapSetting:SetValueChangedCallback(function()
		ns.UpdateMinimapButton()
	end)
	optionSettings.showMinimapButton = minimapSetting
	Settings.CreateCheckbox(
		category,
		minimapSetting,
		"Button on the minimap. Opens settings. Stays available when the addon is off."
	)

	local layout = SettingsPanel:GetLayout(category)
	layout:AddInitializer(CreateSettingsButtonInitializer(
		"Reset settings",
		"Reset",
		function()
			ns.ResetAllSettings()
		end,
		"Restore Gear Stats settings to their defaults.",
		true
	))

	ns.AddProfileShareButtons(category)

	Settings.RegisterAddOnCategory(category)

	function ns.ResetAllSettings()
		local db = ns.db
		local defaults = ns.defaults
		if not db or not defaults then
			return
		end
		for key, setting in pairs(optionSettings) do
			local value = defaults[key]
			if value ~= nil and setting:GetValue() ~= value then
				setting:SetValue(value)
			end
		end
		ns.Print("Settings reset.")
	end
end

function _G.GearStats_OnAddonCompartmentClick()
	ns.OpenSettings()
end

function _G.GearStats_OnAddonCompartmentEnter(_, menuButton)
	GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
	GameTooltip:AddLine("Gear Stats")
	GameTooltip:AddLine("Click for settings.", 1, 1, 1)
	GameTooltip:Show()
end

function _G.GearStats_OnAddonCompartmentLeave()
	GameTooltip:Hide()
end

_G.SLASH_GEARSTATS1 = "/gs"
_G.SLASH_GEARSTATS2 = "/gearstats"
_G.SlashCmdList.GEARSTATS = function(msg)
	msg = (msg and msg:match("^%s*(.-)%s*$") or ""):lower()
	if msg == "help" then
		ns.Print("/gs opens settings. /gs reset restores defaults.")
		return
	end
	if msg == "reset" then
		ns.InitOptions()
		if ns.ResetAllSettings then
			ns.ResetAllSettings()
		end
		return
	end
	ns.OpenSettings()
end
