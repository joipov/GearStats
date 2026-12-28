local ADDON_NAME, ns = ...

-- The addon's single event frame and the tooltip post-call. Snapshot reads
-- are coalesced onto one timer.

local C_Timer = C_Timer
local GetTime = GetTime

-- Shortest gap between two event-driven reads. Aura and stat events arrive in
-- bursts, and each read walks the player's buffs.
local REFRESH_GAP = 0.25

local eventFrame = CreateFrame("Frame")

local FEATURE_EVENTS = {
	"PLAYER_ENTERING_WORLD",
	{ "UNIT_AURA", "player" },
	{ "UNIT_STATS", "player" },
	"PLAYER_EQUIPMENT_CHANGED",
	"PLAYER_LEVEL_UP",
	"PLAYER_TALENT_UPDATE",
	"TRAIT_CONFIG_UPDATED",
	"PLAYER_REGEN_ENABLED",
}

local function SetEventsRegistered(events, active)
	for i = 1, #events do
		local entry = events[i]
		if type(entry) == "table" then
			if active then
				eventFrame:RegisterUnitEvent(entry[1], entry[2])
			else
				eventFrame:UnregisterEvent(entry[1])
			end
		elseif active then
			eventFrame:RegisterEvent(entry)
		else
			eventFrame:UnregisterEvent(entry)
		end
	end
end

local function Print(message)
	print("|cff8b5cf6Joipov|r Gear Stats: " .. tostring(message or ""))
end

ns.Print = Print

function ns.Welcome()
	local title = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Title") or "Gear Stats"
	local version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?"
	print(string.format("|cff8b5cf6Joipov|r %s (|cff22d3eev%s|r). Type |cffffffff/gs|r to open settings.", title, version))
end

local refreshQueued = false
local nextRefreshAt = 0

local function RunRefresh()
	refreshQueued = false
	nextRefreshAt = GetTime() + REFRESH_GAP
	if ns.db and ns.db.enabled then
		ns.RefreshSnapshot()
	end
end

-- A lone event is read on the next frame. Events inside the gap share one
-- read at its end, so the last change is never missed.
local function QueueRefresh()
	if refreshQueued then
		return
	end
	refreshQueued = true
	C_Timer.After(math.max(0, nextRefreshAt - GetTime()), RunRefresh)
end

local function MarkTalentsDirty()
	ns.talentsDirty = true
	QueueRefresh()
end

function ns.SetEnabled()
	local on = ns.db and ns.db.enabled
	SetEventsRegistered(FEATURE_EVENTS, on)
	if on then
		ns.talentsDirty = true
		ns.RefreshSnapshot()
	end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
	if name ~= ADDON_NAME then
		return
	end
	eventFrame:UnregisterEvent("ADDON_LOADED")
	_G.GearStatsDB = ns.LoadDB(_G.GearStatsDB)
	ns.db = _G.GearStatsDB
	ns.InitOptions()
	eventFrame:RegisterEvent("PLAYER_LOGIN")
end

function handlers.PLAYER_LOGIN()
	ns.CreateMinimapButton()
	ns.Welcome()
	ns.SetEnabled()
end

handlers.PLAYER_ENTERING_WORLD = MarkTalentsDirty
handlers.PLAYER_LEVEL_UP = MarkTalentsDirty
handlers.PLAYER_TALENT_UPDATE = MarkTalentsDirty
handlers.TRAIT_CONFIG_UPDATED = MarkTalentsDirty

handlers.UNIT_AURA = QueueRefresh
handlers.UNIT_STATS = QueueRefresh
handlers.PLAYER_EQUIPMENT_CHANGED = QueueRefresh
handlers.PLAYER_REGEN_ENABLED = QueueRefresh

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local handler = handlers[event]
	if handler then
		handler(...)
	end
end)
eventFrame:RegisterEvent("ADDON_LOADED")

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, ns.OnItemTooltip)
if Enum.TooltipDataType.Spell then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, function(tooltip)
		if ns.db and ns.db.enabled and ns.TooltipHasGearLine(tooltip) then
			ns.OnItemTooltip(tooltip)
		end
	end)
end
