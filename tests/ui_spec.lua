-- Exercise the actual addon UI glue against a minimal WoW frame/event simulation.
local frames, tickers, messages = {}, {}, {}
local ctrl, combat, now, held = false, false, 0, nil
local inventory = {[0] = {}, [1] = {}, [5] = {}}
local bagSizes = {[0] = 25, [1] = 4, [5] = 4}
local reagent = false
local scans = 0
local itemSerial = 0
local function item(count, id)
    itemSerial = itemSerial + 1
    return {itemID = id or 42, hyperlink = "item:" .. (id or 42),
        stackCount = count, guid = "Item-" .. itemSerial, iconFileID = 123}
end
local function eq(actual, expected)
    assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
local Frame = {}
Frame.__index = Frame
function Frame:SetScript(event, fn) self.scripts[event] = fn end
function Frame:GetScript(event) return self.scripts[event] end
function Frame:HookScript(event, fn)
    local old = self.scripts[event]
    self.scripts[event] = function(...)
        if old then old(...) end
        fn(...)
    end
end
function Frame:Fire(event, ...) if self.scripts[event] then self.scripts[event](self, ...) end end
function Frame:Show()
    if not self.shown then self.shown = true; self:Fire("OnShow") end
end
function Frame:Hide()
    if self.shown then self.shown = false; self:Fire("OnHide") end
end
function Frame:IsShown() return self.shown and (not self.parent or self.parent:IsShown()) end
function Frame:SetShown(shown) if shown then self:Show() else self:Hide() end end
function Frame:SetText(text) self.text = text; self:Fire("OnTextChanged") end
function Frame:GetText() return self.text or "" end
function Frame:SetEnabled(enabled) self.enabled = enabled end
function Frame:Enable() self.enabled = true end
function Frame:Disable() self.enabled = false end
function Frame:EnableMouse(enabled) self.mouseEnabled = enabled end
function Frame:SetFocus() self.focus = true end
function Frame:ClearFocus() self.focus = false end
function Frame:HasFocus() return not not self.focus end
function Frame:GetID() return self.id or 0 end
function Frame:GetBagID() return self.bag end
function Frame:GetFrameLevel() return self.level or 10 end
function Frame:SetFrameLevel(level) self.level = level end
for _, method in ipairs({"SetSize", "SetPoint", "SetFrameStrata", "SetClampedToScreen",
    "SetMovable", "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "SetWidth",
    "SetJustifyH", "SetJustifyV", "SetAutoFocus", "SetMaxLetters", "HighlightText",
    "SetTextColor", "SetTexture", "SetAllPoints", "RegisterForClicks", "SetOwner",
    "SetBagItem", "AddLine"}) do Frame[method] = function() end end
local function MakeFrame(name, parent)
    local frame = setmetatable({scripts = {}, shown = true, parent = parent, enabled = true}, Frame)
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end
function Frame:CreateTexture() return MakeFrame(nil, self) end
function Frame:CreateFontString() return MakeFrame(nil, self) end
function CreateFrame(_, name, parent, template)
    local frame = MakeFrame(name, parent)
    if template == "BasicFrameTemplateWithInset" then frame.TitleText = MakeFrame(nil, frame) end
    return frame
end
UIParent = MakeFrame()
GameTooltip = MakeFrame()
DEFAULT_CHAT_FRAME = {AddMessage = function(_, text) messages[#messages + 1] = text end}
NUM_BAG_SLOTS, NUM_REAGENTBAG_SLOTS, NUM_CONTAINER_FRAMES = 4, 1, 6
Enum = {BagIndex = {ReagentBag = 5}}
UISpecialFrames, SlashCmdList = {}, {}
tinsert = table.insert
bit = {band = function(a, b) return a == b and a or 0 end}
GetTime = function() return now end
InCombatLockdown = function() return combat end
IsControlKeyDown = function() return ctrl end
SpellIsTargeting = function() return false end
GetCursorInfo = function() if held then return "item", held.itemID end end
ItemLocation = {CreateFromBagAndSlot = function(_, bag, slot) return {bag = bag, slot = slot} end}
C_Item = {
    GetItemGUID = function(location)
        local info = inventory[location.bag] and inventory[location.bag][location.slot]
        return info and info.guid
    end,
    GetItemInfo = function() return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,reagent end,
    GetItemFamily = function() return 0 end,
}
C_Container = {
    GetContainerNumSlots = function(bag) return bagSizes[bag] or 0 end,
    GetContainerNumFreeSlots = function(bag) return 4, bag == 1 and 32 or 0 end,
    GetContainerItemInfo = function(bag, slot)
        scans = scans + 1
        return inventory[bag] and inventory[bag][slot]
    end,
    SplitContainerItem = function(bag, slot, count)
        eq(count, 1); assert(not held)
        inventory[bag][slot].stackCount = inventory[bag][slot].stackCount - 1
        held = item(1)
    end,
    PickupContainerItem = function(bag, slot)
        assert(not inventory[bag][slot]); inventory[bag][slot] = held; held = nil
    end,
}
C_Timer = {NewTicker = function(_, fn)
    local ticker = {fn = fn, Cancel = function(self) self.cancelled = true end}
    tickers[#tickers + 1] = ticker
    return ticker
end}
function Frame:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
local function Event(event)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events[event] then frame:Fire("OnEvent", event) end
    end
end
function hooksecurefunc(object, method, callback)
    local original = object[method]
    object[method] = function(...)
        original(...)
        callback(...)
    end
end
local normalClicks = 0
local bagFrame = MakeFrame("ContainerFrame1", UIParent)
bagFrame.Items = {}
function bagFrame:UpdateItemSlots() end
local sourceButton = MakeFrame(nil, bagFrame)
sourceButton.bag, sourceButton.id = 0, 1
sourceButton:SetScript("OnClick", function() normalClicks = normalClicks + 1 end)
bagFrame.Items[1] = sourceButton
local baganatorButton = MakeFrame(nil, UIParent)
baganatorButton.bag, baganatorButton.id = 0, 1
local listener
Baganator = {API = {Skins = {
    RegisterListener = function(fn) listener = fn end,
    GetAllFrames = function() return {{regionType = "ItemButton", region = baganatorButton}} end,
}}}
inventory[0][1] = item(20)
local addon = {}
assert(loadfile("Engine.lua"))("Autosplit", addon)
assert(loadfile("Autosplit.lua"))("Autosplit", addon)
assert(SLASH_AUTOSPLIT4 == "/ne", "Native shortcut must open NE Tools")
Event("PLAYER_LOGIN")
local function Shield(button)
    for _, frame in ipairs(frames) do
        if frame.parent == button and frame:GetScript("OnClick") then return frame end
    end
    error("missing shield")
end
local function Drain()
    for _ = 1, 5000 do
        local active = false
        for _, ticker in ipairs(tickers) do
            if not ticker.cancelled then active = true; now = now + 0.1; ticker.fn() end
        end
        if not active then return end
    end
    error("ticker did not stop")
end
local tests = 0
local function test(name, fn) fn(); tests = tests + 1; print("PASS " .. name) end

test("normal bag clicks are untouched and Ctrl shields start hidden", function()
    eq(Shield(sourceButton):IsShown(), false)
    sourceButton:Fire("OnClick", "RightButton"); eq(normalClicks, 1)
end)
test("Ctrl-left-click opens popup defaulted to the full stack", function()
    ctrl = true; Event("MODIFIER_STATE_CHANGED")
    assert(Shield(sourceButton):IsShown())
    Shield(sourceButton):Fire("OnClick", "LeftButton")
    assert(AutosplitQuantityDialog:IsShown())
    eq(AutosplitQuantityDialog.quantity:GetText(), "20")
    eq(AutosplitQuantityDialog.split:GetText(), "Split")
    eq(normalClicks, 1)
end)
test("invalid popup input disables Split", function()
    for _, text in ipairs({"", "0", "21", "-1", "1.5", "2e1", "abc"}) do
        AutosplitQuantityDialog.quantity:SetText(text)
        eq(AutosplitQuantityDialog.split.enabled, false)
    end
end)
test("Split button produces two singles and leaves eighteen", function()
    AutosplitQuantityDialog.quantity:SetText("2")
    assert(AutosplitQuantityDialog.split.enabled)
    AutosplitQuantityDialog.split:Fire("OnClick")
    Drain()
    eq(inventory[0][1].stackCount, 18)
    eq(inventory[0][2].stackCount, 1); eq(inventory[0][3].stackCount, 1)
    eq(next(inventory[1]), nil); eq(next(inventory[5]), nil)
    eq(AutosplitQuantityDialog.split.enabled, false)
end)
test("Ctrl-right-click resets default to the current stack count", function()
    Event("BAG_UPDATE_DELAYED")
    Shield(sourceButton):Fire("OnClick", "RightButton")
    eq(AutosplitQuantityDialog.quantity:GetText(), "18")
end)
test("Baganator live buttons use the same popup", function()
    assert(listener)
    assert(Shield(baganatorButton):IsShown())
    Shield(baganatorButton):Fire("OnClick", "LeftButton")
    eq(AutosplitQuantityDialog.quantity:GetText(), "18")
end)
test("new pooled bag buttons acquire Ctrl support", function()
    local new = MakeFrame(nil, bagFrame); new.bag, new.id = 0, 1
    bagFrame.Items[2] = new; bagFrame:UpdateItemSlots()
    assert(Shield(new):IsShown())
end)
test("reagent bag space is used only for crafting reagents", function()
    reagent = true
    Shield(sourceButton):Fire("OnClick", "LeftButton")
    AutosplitQuantityDialog.quantity:SetText("1")
    AutosplitQuantityDialog.quantity:Fire("OnEnterPressed"); Drain()
    eq(inventory[5][1].stackCount, 1); eq(inventory[0][1].stackCount, 17)
    reagent = false
end)
test("popup close stops an active split", function()
    Shield(sourceButton):Fire("OnClick", "LeftButton")
    AutosplitQuantityDialog.split:Fire("OnClick")
    local countAfterFirst = inventory[0][1].stackCount
    AutosplitQuantityDialog:Hide(); Drain()
    eq(inventory[0][1].stackCount, countAfterFirst)
end)
test("combat rejects popup without running normal item click", function()
    combat = true
    Shield(sourceButton):Fire("OnClick", "RightButton")
    eq(AutosplitQuantityDialog:IsShown(), false); eq(normalClicks, 1)
    assert(messages[#messages]:find("combat")); combat = false
end)
test("Ctrl release hides shields", function()
    ctrl = false; Event("MODIFIER_STATE_CHANGED")
    eq(Shield(sourceButton):IsShown(), false)
end)
test("idle bag events perform no inventory scans or active polling", function()
    local before = scans
    Event("BAG_UPDATE_DELAYED"); eq(scans, before)
    for _, ticker in ipairs(tickers) do eq(ticker.cancelled, true) end
end)
print(("UI integration: %d tests passed"):format(tests))

-- Load the giveaway controller and menu in the same environment as the real splitter.
for _, method in ipairs({"SetColorTexture", "SetTexCoord", "SetHighlightTexture", "SetPushedTexture",
    "SetDesaturated", "SetHeight", "ClearAllPoints", "SetScrollChild", "SetHyperlink",
    "SetWordWrap", "SetVerticalScroll"}) do
    Frame[method] = function() end
end
function Frame:SetNormalTexture(texture) self.normalTexture = texture end
function Frame:SetSize(width, height) self.width, self.height = width, height end
function Frame:GetWidth() return self.width or 140 end
function Frame:GetCenter() return 100, 100 end
function Frame:GetEffectiveScale() return 1 end
Minimap = MakeFrame("Minimap", UIParent)
TradeFrame = MakeFrame("TradeFrame", UIParent); TradeFrame:Hide()
local raid, extraRaider = true, false
local npcGUID, npcName = "Player-Raider", "Raider-Realm"
local outgoing, gold = {}, 0
local epoch = os.time({year = 2026, month = 10, day = 26, hour = 23, min = 0, sec = 0})
date = function(format, timestamp) return os.date(format, timestamp) end
time = function() return epoch end
IsInRaid = function() return raid end
GetNumGroupMembers = function() return extraRaider and 3 or 2 end
UnitGUID = function(unit)
    if unit == "player" or unit == "raid1" then return "Player-Self" end
    if unit == "raid2" then return "Player-Raider" end
    if unit == "raid3" and extraRaider then return "Player-New" end
    if unit == "NPC" then return npcGUID end
end
GetUnitName = function(unit) return unit == "NPC" and npcName or unit == "raid2" and "Raider-Realm" or unit == "raid3" and "New-Realm" or "Self-Realm" end
UnitIsUnit = function(a, b) return UnitGUID(a) == UnitGUID(b) end
C_Container.GetBagName = function(bag) return "Bag " .. bag end
C_Item.GetItemIconByID = function() return 123 end
local fullAcceptCalls = 0
AcceptTrade = function() fullAcceptCalls = fullAcceptCalls + 1; error("Acceptance must use Blizzard's protected UI") end
C_SecureTransfer = {AcceptTrade = AcceptTrade}
GetTradePlayerItemInfo = function(slot)
    local info = outgoing[slot]
    if info then return "Item", 123, info.stackCount, 1, "", nil, false, info.itemID end
end
GetTradePlayerItemLink = function(slot) return outgoing[slot] and outgoing[slot].hyperlink end
GetPlayerTradeMoney = function() return gold end
ClickTradeButton = function(slot) assert(held); assert(not outgoing[slot]); outgoing[slot] = held; held = nil end
ClearCursor = function() held = nil end
GetCursorInfo = function() if held then return "item", held.itemID, held.hyperlink end end
C_Container.PickupContainerItem = function(bag, slot)
    if held then
        assert(not inventory[bag][slot]); inventory[bag][slot] = held; held = nil
    else held = inventory[bag][slot]; inventory[bag][slot] = nil end
end
local raidSplitAmounts = {}
C_Container.SplitContainerItem = function(bag, slot, quantity)
    assert(not held); assert(quantity >= 1 and quantity < inventory[bag][slot].stackCount)
    raidSplitAmounts[#raidSplitAmounts + 1] = quantity
    inventory[bag][slot].stackCount = inventory[bag][slot].stackCount - quantity
    held = item(quantity, inventory[bag][slot].itemID)
end
assert(loadfile("RaidEngine.lua"))("Autosplit", addon)
assert(loadfile("RaidGiveaway.lua"))("Autosplit", addon)
local mapEnabled, mapShared, mapOpens = false, false, 0
function addon.SszorakStatus() return mapEnabled, mapShared end
function addon.SetSszorakEnabled(value) mapEnabled = not not value end
function addon.OpenSszorakMap() mapOpens = mapOpens + 1 end
local twinEnabled,twinOpens=false,0
function addon.TwinFangsStatus() return twinEnabled,false end
function addon.SetTwinFangsEnabled(value) twinEnabled=not not value end
function addon.OpenTwinFangsMap() twinOpens=twinOpens+1 end
function Frame:SetMinMaxValues(lo,hi) self.lo,self.hi=lo,hi end
function Frame:SetValueStep() end
function Frame:SetObeyStepOnDrag() end
function Frame:SetValue(v) self.value=v;self:Fire("OnValueChanged",v) end
function Frame:EnableMouseWheel() end
function Frame:SetChecked(value) self.checked = value end
function Frame:GetChecked() return self.checked end
function Frame:GetHeight() return self.height or 720 end
function Frame:SetScale(value) self.scale = value end
for _, method in ipairs({"SetBackdrop","SetBackdropColor","SetBackdropBorderColor","SetFont","SetFontString"}) do
    Frame[method] = function() end
end
UIParent.width = 1180
local settingsCount, settingsEntry = 0, nil
Settings={
    RegisterCanvasLayoutCategory=function(panel,name) return {panel=panel,name=name} end,
    RegisterAddOnCategory=function(entry) settingsCount=settingsCount+1;settingsEntry=entry end,
}
assert(loadfile("RaidWindow.lua"))("Autosplit", addon)
Event("PLAYER_LOGIN")
Event("PLAYER_LOGIN")
assert(settingsCount==1 and settingsEntry.name=="NE Tools")
assert(settingsEntry.panel==NEToolsSettingsPanel)
local raidTests = 0
local function raidTest(name, fn) fn(); raidTests = raidTests + 1; print("PASS " .. name) end
LE_GAME_ERR_TRADE_COMPLETE, ERR_TRADE_COMPLETE = 100, "Trade complete."
LE_GAME_ERR_TRADE_CANCELLED, ERR_TRADE_CANCELLED = 101, "Trade cancelled."
local function FireTradeInfo(id, message)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events.UI_INFO_MESSAGE then frame:Fire("OnEvent", "UI_INFO_MESSAGE", id, message) end
    end
end
local function OpenTrade()
    outgoing = {}; gold = 0; TradeFrame:Show(); Event("TRADE_SHOW")
    for _ = 1, 100 do
        local active = addon.Giveaway.engine.active
        if not active or active.phase ~= "placing" then return end
        now = now + 0.05
        for _, ticker in ipairs(tickers) do if not ticker.cancelled then ticker.fn() end end
    end
    error("Placement did not settle")
end
local function CloseTrade(completed)
    if not completed then FireTradeInfo(LE_GAME_ERR_TRADE_CANCELLED, ERR_TRADE_CANCELLED) end
    TradeFrame:Hide(); outgoing = {}; Event("TRADE_CLOSED")
    if completed then FireTradeInfo(LE_GAME_ERR_TRADE_COMPLETE, ERR_TRADE_COMPLETE) end
end
_G.CloseTrade = function() CloseTrade(false) end

raidTest("minimap button uses the stable NE artwork path", function()
    assert(AutosplitMinimapButton)
    eq(AutosplitMinimapButton.normalTexture, "Interface\\AddOns\\Autosplit\\Icon")
end)
raidTest("/as opens the menu with inventory and selection slot", function()
    eq(SLASH_AUTOSPLIT1, "/autosplit")
    eq(SLASH_AUTOSPLIT2, "/as")
    eq(SLASH_AUTOSPLIT3, "/netools")
    SlashCmdList.AUTOSPLIT("")
    assert(AutosplitMainWindow:IsShown())
    assert(AutosplitMainWindow.selection:GetScript("OnReceiveDrag"))
    assert(#AutosplitMainWindow.bagButtons > 0)
    eq(AutosplitMainWindow.bagButtons[1].entry.bag, 0)
    eq(AutosplitMainWindow.quantity:GetText(), "1")
end)
raidTest("/as defaults to remaining players with an explicit no-item state", function()
    eq(AutosplitMainWindow.listMode, "remaining")
    eq(AutosplitMainWindow.remainingTab:GetText(), "Remaining players")
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Remaining players: 0")
    eq(AutosplitMainWindow.remainingEmpty:GetText(), "Choose a giveaway item first.")
    eq(AutosplitMainWindow.remainingEmpty:IsShown(), true)
end)
raidTest("minimap click opens General, even from Autosplit", function()
    local window = AutosplitMainWindow
    local before = scans
    AutosplitMinimapButton:Fire("OnClick")
    eq(window:IsShown(), true)
    eq(window.generalPanel:IsShown(), true)
    eq(window.autosplitPanel:IsShown(), false)
    eq(scans, before)
    AutosplitMinimapButton:Fire("OnClick"); eq(window:IsShown(), false)
    AutosplitMinimapButton:Fire("OnClick"); eq(window:IsShown(), true)
    eq(window.generalPanel:IsShown(), true)
    window.autosplitTab:Fire("OnClick")
end)
raidTest("WoW Options AddOns entry opens General and Raid Tools", function()
    local p=settingsEntry.panel
    eq(p.openGeneral:GetText(),"Open NE Tools")
    eq(p.openRaid:GetText(),"Open Raid Tools")
    p.openGeneral:Fire("OnClick")
    assert(AutosplitMainWindow:IsShown())
    eq(AutosplitMainWindow.section,"general")
    p.openRaid:Fire("OnClick")
    eq(AutosplitMainWindow.section,"raid")
end)
raidTest("Raid Tools has its own category and map controls", function()
    local w = AutosplitMainWindow
    eq(w.raidTab:GetText(), "Raid Tools")
    eq(w.raidTab.parent, w.categoryRail)
    assert(w.scale < 1, "settings should fit the 720px test display")
    w.generalTab:Fire("OnClick")
    eq(w.sszorakEnabled:IsShown(),false)
    eq(w.raidPanel:IsShown(),false)
    local before=scans
    w.raidTab:Fire("OnClick")
    eq(w.raidTab.selected,true)
    eq(w.raidPanel:IsShown(),true)
    eq(w.generalPanel:IsShown(),false)
    eq(w.autosplitPanel:IsShown(),false)
    eq(w.sszorakEnabled:IsShown(),true)
    eq(w.sszorakEnabled:GetChecked(),false)
    eq(w.sszorakOpen.enabled,false)
    mapShared=true
    addon.RefreshSszorakSettings()
    eq(w.sszorakOpen.enabled,true)
    w.sszorakOpen:Fire("OnClick")
    eq(mapOpens,1)
    mapShared=false
    w.sszorakEnabled:SetChecked(true)
    w.sszorakEnabled:Fire("OnClick")
    eq(mapEnabled,true)
    eq(w.sszorakOpen.enabled,true)
    eq(w.twinFangsEnabled:IsShown(),true)
    eq(w.twinFangsOpen.enabled,false)
    w.twinFangsEnabled:SetChecked(true)
    w.twinFangsEnabled:Fire("OnClick")
    eq(w.twinFangsOpen.enabled,true)
    w.twinFangsOpen:Fire("OnClick")
    SlashCmdList.AUTOSPLIT("twinfangs")
    eq(twinOpens,2)
    eq(mapOpens,1)
    eq(scans,before)
    AutosplitMinimapButton:Fire("OnClick")
    eq(w.generalPanel:IsShown(),true)
    eq(w.raidPanel:IsShown(),false)
    w.autosplitTab:Fire("OnClick")
end)
raidTest("General separates display settings without scanning Autosplit bags", function()
    local window = AutosplitMainWindow
    eq(window.TitleText:GetText(), "NE Tools")
    eq(window.generalTab:GetText(), "General")
    eq(window.autosplitTab:GetText(), "Autosplit")
    eq(window.autosplitPanel:IsShown(), true)
    eq(window.generalPanel:IsShown(), false)
    window.attemptsTab:Fire("OnClick")
    eq(window.historyContent:IsShown(), true)
    eq(window.historyEmpty:IsShown(), true)
    window.quantity:SetFocus()
    local before = scans
    window.generalTab:Fire("OnClick")
    eq(window.generalPanel:IsShown(), true)
    eq(window.autosplitPanel:IsShown(), false)
    eq(window.quantity:IsShown(), false)
    eq(window.quantity:HasFocus(), false)
    eq(window.selection:IsShown(), false)
    eq(window.historyScroll:IsShown(), false)
    eq(window.historyContent:IsShown(), false)
    eq(window.historyEmpty:IsShown(), false)
    Event("BAG_UPDATE_DELAYED")
    addon.RefreshWindow(true)
    eq(scans, before)
    window.autosplitTab:Fire("OnClick")
    eq(window.generalPanel:IsShown(), false)
    eq(window.selection:IsShown(), true)
    assert(scans > before)
    eq(window.historyContent:IsShown(), true)
    window.remainingTab:Fire("OnClick")
end)
raidTest("General can hide, restore, and reset the minimap launcher without changing raid options", function()
    local window = AutosplitMainWindow
    local db = addon.Giveaway.db
    local enabled, item, quantity = db.enabled, db.item, db.quantity
    window.generalTab:Fire("OnClick")
    eq(window.minimapVisibility:GetText(), "Hide minimap button")
    window.minimapVisibility:Fire("OnClick")
    eq(db.minimapHidden, true)
    eq(AutosplitMinimapButton:IsShown(), false)
    eq(window.minimapVisibility:GetText(), "Show minimap button")
    db.minimapAngle = 47
    window.minimapReset:Fire("OnClick")
    eq(db.minimapAngle, 220)
    SlashCmdList.AUTOSPLIT(""); eq(window:IsShown(), false)
    SlashCmdList.AUTOSPLIT(""); eq(window:IsShown(), true)
    eq(window.generalPanel:IsShown(), true)
    window.minimapVisibility:Fire("OnClick")
    eq(db.minimapHidden, false)
    eq(AutosplitMinimapButton:IsShown(), true)
    eq(db.enabled, enabled); eq(db.item, item); eq(db.quantity, quantity)
    window.autosplitTab:Fire("OnClick")
end)
raidTest("bag view selects an item without moving or consuming it", function()
    local before = addon.Giveaway:Count({itemID = 42})
    AutosplitMainWindow.bagButtons[1]:Fire("OnClick", "LeftButton")
    eq(addon.Giveaway.db.item.itemID, 42); eq(addon.Giveaway.db.enabled, true)
    eq(addon.Giveaway:Count({itemID = 42}), before)
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Remaining players: 1")
    eq(AutosplitMainWindow.rosterLabels[1]:GetText(), "Raider-Realm")
end)
raidTest("dropping an item onto the selection slot returns it to the bags", function()
    local before = addon.Giveaway:Count({itemID = 42})
    held = item(1)
    AutosplitMainWindow.selection:Fire("OnReceiveDrag")
    eq(held, nil); eq(addon.Giveaway.db.item.itemID, 42)
    eq(addon.Giveaway:Count({itemID = 42}), before)
end)
raidTest("incoming raid trade stages exactly one item and never auto-accepts", function()
    OpenTrade()
    eq(outgoing[1].stackCount, 1); eq(outgoing[1].itemID, 42)
    eq(outgoing[2], nil); eq(gold, 0); eq(fullAcceptCalls, 0)
    eq(addon.TradeBusy, true)
end)
raidTest("splitter and giveaway item changes are blocked during trade", function()
    local chosen = addon.Giveaway.db.item
    addon.OpenQuantity(0, 1); eq(AutosplitQuantityDialog:IsShown(), false)
    addon.Giveaway:Select(nil); eq(addon.Giveaway.db.item, chosen)
end)
raidTest("trade completion records delivered and stops settlement timer", function()
    for _, frame in ipairs(frames) do
        if frame.events and frame.events.TRADE_ACCEPT_UPDATE then frame:Fire("OnEvent", "TRADE_ACCEPT_UPDATE", 1, 1) end
    end
    CloseTrade(true); Drain()
    eq(addon.Giveaway.engine:Recipient(npcGUID).state, "served")
    eq(addon.TradeBusy, false)
    eq(AutosplitMainWindow.toggle.enabled, true)
end)
raidTest("confirmed recipient disappears from the remaining list but stays in the saved ledger", function()
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Remaining players: 0")
    eq(AutosplitMainWindow.rosterLabels[1]:IsShown(), false)
    eq(AutosplitMainWindow.remainingEmpty:GetText(), "No eligible players remaining.")
    eq(addon.Giveaway.engine:History()[1].name, "Raider-Realm")
end)
raidTest("joining and leaving updates only eligible players in the current raid", function()
    extraRaider = true; Event("GROUP_ROSTER_UPDATE")
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Remaining players: 1")
    eq(AutosplitMainWindow.rosterLabels[1]:GetText(), "New-Realm")
    extraRaider = false; Event("GROUP_ROSTER_UPDATE")
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Remaining players: 0")
    eq(AutosplitMainWindow.rosterLabels[1]:IsShown(), false)
    raid = false; Event("GROUP_ROSTER_UPDATE")
    eq(AutosplitMainWindow.remainingEmpty:GetText(), "Join a raid to see remaining players.")
    raid = true; Event("GROUP_ROSTER_UPDATE")
end)
raidTest("remaining and unconfirmed tabs are distinct", function()
    AutosplitMainWindow.attemptsTab:Fire("OnClick")
    eq(AutosplitMainWindow.historyScroll:IsShown(), true)
    eq(AutosplitMainWindow.rosterScroll:IsShown(), false)
    AutosplitMainWindow.remainingTab:Fire("OnClick")
    eq(AutosplitMainWindow.historyScroll:IsShown(), false)
    eq(AutosplitMainWindow.rosterScroll:IsShown(), true)
end)
raidTest("repeat trade from the same raid member adds nothing", function()
    OpenTrade(); eq(outgoing[1], nil); CloseTrade(); Drain()
end)
raidTest("non-raid trade adds nothing", function()
    npcGUID = "Player-Outsider"; npcName = "Other-Realm"
    OpenTrade(); eq(outgoing[1], nil); CloseTrade(); Drain()
end)
raidTest("pause and clear retain recipient history", function()
    addon.Giveaway:ToggleEnabled(); eq(addon.Giveaway.db.enabled, false)
    addon.Giveaway:Select(nil)
    eq(addon.Giveaway.engine:Recipient("Player-Raider").state, "served")
end)
raidTest("night lasts across midnight and rolls over at six local", function()
    epoch = os.time({year = 2026, month = 10, day = 27, hour = 1, min = 0, sec = 0})
    eq(addon.Giveaway:Night(), "2026-10-26")
    epoch = os.time({year = 2026, month = 10, day = 27, hour = 6, min = 0, sec = 0})
    eq(addon.Giveaway:Night(), "2026-10-27")
end)
raidTest("a new raid night makes a previously served raider eligible again", function()
    addon.Giveaway:Select({itemID=42, link="item:42"})
    addon.RefreshWindow()
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Remaining players: 1")
    eq(AutosplitMainWindow.rosterLabels[1]:GetText(), "Raider-Realm")
end)
raidTest("a partial stack is verified in the free general bag slot before trade", function()
    inventory = {[0] = {[1] = item(20)}, [1] = {}, [5] = {}}
    for slot = 2, 24 do inventory[0][slot] = item(1, 99) end
    for slot = 1, 4 do inventory[1][slot] = item(1, 99); inventory[5][slot] = item(1, 99) end
    npcGUID, npcName = "Player-Raider", "Raider-Realm"
    addon.Giveaway:SelectBag(0, 1)
    OpenTrade()
    eq(inventory[0][1].stackCount, 19); eq(outgoing[1].stackCount, 1)
end)
raidTest("cancelled giveaway returns stock and releases recipient reservation", function()
    local returned = outgoing[1]
    CloseTrade()
    inventory[0][1].stackCount = inventory[0][1].stackCount + returned.stackCount
    Drain()
    eq(inventory[0][1].stackCount, 20)
    eq(addon.Giveaway.engine:Recipient(npcGUID), nil)
end)
raidTest("bound and locked copies are skipped without touching inventory", function()
    inventory[0][1].isBound = true
    OpenTrade(); eq(outgoing[1], nil); CloseTrade(); Drain()
    inventory[0][1].isBound = false; inventory[0][1].isLocked = true
    OpenTrade(); eq(outgoing[1], nil); CloseTrade(); Drain()
    eq(inventory[0][1].stackCount, 20); inventory[0][1].isLocked = false
end)
raidTest("party mode and manual outgoing gold disable raid automation", function()
    raid = false
    OpenTrade(); eq(outgoing[1], nil); CloseTrade(); Drain(); raid = true
    outgoing = {}; gold = 10000; TradeFrame:Show(); Event("TRADE_SHOW")
    eq(outgoing[1], nil); eq(gold, 10000); CloseTrade(); Drain(); gold = 0
end)
local function PrepareQuantity(stacks, quantity)
    epoch = epoch + 86400
    inventory = {[0] = {}, [1] = {}, [5] = {}}
    for slot, count in ipairs(stacks) do inventory[0][slot] = item(count) end
    raidSplitAmounts = {}
    addon.Giveaway:SelectBag(0, 1)
    AutosplitMainWindow.quantity:SetText(tostring(quantity))
end
local function ReturnOfferAndCancel()
    local count = 0
    for _, info in pairs(outgoing) do count = count + info.stackCount end
    CloseTrade()
    if count > 0 then
        if inventory[0][1] then inventory[0][1].stackCount = inventory[0][1].stackCount + count
        else inventory[0][1] = item(count) end
    end
    Drain()
end
raidTest("quantity one splits exactly one from a twenty stack", function()
    PrepareQuantity({20}, 1); OpenTrade()
    eq(outgoing[1].stackCount, 1); eq(inventory[0][1].stackCount, 19)
    eq(raidSplitAmounts[1], 1); eq(fullAcceptCalls, 0)
    ReturnOfferAndCancel()
end)
raidTest("edited quantity splits three from a twenty stack", function()
    PrepareQuantity({20}, 3); OpenTrade()
    eq(outgoing[1].stackCount, 3); eq(inventory[0][1].stackCount, 17)
    eq(raidSplitAmounts[1], 3); eq(addon.Giveaway.engine.active.quantity, 3)
    ReturnOfferAndCancel()
end)
raidTest("an exact-size source is left intact and the quantity is split from a larger stack", function()
    PrepareQuantity({5, 20}, 5); OpenTrade()
    eq(outgoing[1].stackCount, 5); eq(inventory[0][1].stackCount, 5)
    eq(inventory[0][2].stackCount, 15); eq(raidSplitAmounts[1], 5)
    ReturnOfferAndCancel()
end)
raidTest("quantity spanning stacks offers the exact total and records that quantity", function()
    PrepareQuantity({4, 3}, 5); OpenTrade()
    eq(outgoing[1].stackCount, 3); eq(outgoing[2].stackCount, 2)
    eq(inventory[0][1].stackCount, 1); eq(inventory[0][2].stackCount, 1); eq(raidSplitAmounts[1], 3)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events.TRADE_ACCEPT_UPDATE then frame:Fire("OnEvent", "TRADE_ACCEPT_UPDATE", 1, 1) end
    end
    CloseTrade(true); Drain()
    eq(addon.Giveaway.engine:History()[1].quantity, 5)
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Remaining players: 0")
    eq(fullAcceptCalls, 0)
end)
raidTest("insufficient stock makes no partial outgoing offer", function()
    PrepareQuantity({4}, 5); OpenTrade()
    eq(outgoing[1], nil); eq(inventory[0][1].stackCount, 4)
    eq(addon.Giveaway.engine:Recipient(npcGUID), nil)
    ReturnOfferAndCancel()
end)
raidTest("more than six required trade slots is refused before pickup", function()
    PrepareQuantity({1,1,1,1,1,1,1}, 7); OpenTrade()
    eq(outgoing[1], nil); eq(#raidSplitAmounts, 0)
    eq(addon.Giveaway:Count({itemID = 42}), 7)
    ReturnOfferAndCancel()
end)
raidTest("six-stack quantity fits the six tradable slots", function()
    PrepareQuantity({1,1,1,1,1,1}, 6); OpenTrade()
    for slot = 1, 6 do eq(outgoing[slot].stackCount, 1) end
    eq(outgoing[7], nil); eq(#raidSplitAmounts, 0)
    ReturnOfferAndCancel()
end)
raidTest("invalid quantity text blocks the trade until corrected", function()
    PrepareQuantity({20}, 1)
    for _, value in ipairs({"", "0", "-1", "1.5", "2e1", "abc"}) do
        AutosplitMainWindow.quantity:SetFocus()
        AutosplitMainWindow.quantity:SetText(value)
        OpenTrade(); eq(outgoing[1], nil); eq(inventory[0][1].stackCount, 20)
        ReturnOfferAndCancel()
    end
    AutosplitMainWindow.quantity:SetText("2"); OpenTrade()
    eq(outgoing[1].stackCount, 2); ReturnOfferAndCancel()
end)
raidTest("quantity changes are blocked during an open trade", function()
    PrepareQuantity({20}, 3); OpenTrade()
    eq(AutosplitMainWindow.quantity.mouseEnabled, false)
    eq(addon.Giveaway:SetQuantity("8"), nil); eq(addon.Giveaway.db.quantity, 3)
    eq(outgoing[1].stackCount, 3); ReturnOfferAndCancel()
end)
raidTest("new item selection resets even a focused quantity editor to one", function()
    PrepareQuantity({20}, 8); inventory[0][2] = item(5, 99)
    AutosplitMainWindow.quantity:SetFocus()
    addon.Giveaway:SelectBag(0, 2)
    eq(addon.Giveaway.db.quantity, 1); eq(AutosplitMainWindow.quantity:GetText(), "1")
    eq(AutosplitMainWindow.quantity:HasFocus(), false)
end)
raidTest("same-item reselection keeps the chosen quantity", function()
    PrepareQuantity({20}, 4); addon.Giveaway:SelectBag(0, 1)
    eq(addon.Giveaway.db.quantity, 4); eq(AutosplitMainWindow.quantity:GetText(), "4")
end)
raidTest("minimap drag registers updates only during drag", function()
    GetCursorPosition = function() return 200, 200 end
    AutosplitMinimapButton:Fire("OnDragStart")
    assert(AutosplitMinimapButton:GetScript("OnUpdate"))
    AutosplitMinimapButton:Fire("OnUpdate")
    assert(addon.Giveaway.db.minimapAngle)
    AutosplitMinimapButton:Fire("OnDragStop")
    eq(AutosplitMinimapButton:GetScript("OnUpdate"), nil)
end)
raidTest("unconfirmed tab shows a reserved recipient without claiming delivery", function()
    local ledger = addon.Giveaway.engine:Ledger()
    ledger["Player-Unconfirmed"] = {state="uncertain", name="Unconfirmed-Realm", itemID=42,
        link="item:42", quantity=1, requestedQuantity=1, timestamp=epoch}
    AutosplitMainWindow.attemptsTab:Fire("OnClick")
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Unconfirmed attempts: 1")
    assert(AutosplitMainWindow.historyRows[1].name:GetText():find("Unconfirmed-Realm",1,true))
    assert(AutosplitMainWindow.historyRows[1].item:GetText():find("Unconfirmed; requested 1",1,true))
    eq(#addon.Giveaway.engine:History(), 0)
    ledger["Player-Unconfirmed"] = nil
end)
raidTest("unconfirmed aliases are kept out of remaining players until verified", function()
    addon.Giveaway:Select({itemID=42, link="item:42"})
    local ledger = addon.Giveaway.engine:Ledger()
    ledger["Player-Alias"] = {state="uncertain", name="Raider-Realm", itemID=42,
        link="item:42", quantity=1, requestedQuantity=1, timestamp=epoch}
    AutosplitMainWindow.remainingTab:Fire("OnClick")
    eq(AutosplitMainWindow.rosterTitle:GetText(), "Remaining players: 0")
    eq(AutosplitMainWindow.remainingEmpty:GetText(), "No eligible players. Check Unconfirmed.")
    ledger["Player-Alias"] = nil
end)
raidTest("hidden giveaway window and idle bags do not scan inventory", function()
    AutosplitMainWindow:Hide()
    local before = scans; Event("BAG_UPDATE_DELAYED"); eq(scans, before)
    for _, ticker in ipairs(tickers) do eq(ticker.cancelled, true) end
end)
raidTest("a saved hidden minimap preference applies when WoW loads the launcher", function()
    local db = addon.Giveaway.db
    db.minimapHidden = true
    local previous = AutosplitMinimapButton
    assert(loadfile("RaidWindow.lua"))("Autosplit", addon)
    Event("PLAYER_LOGIN")
    assert(AutosplitMinimapButton ~= previous)
    eq(AutosplitMinimapButton:IsShown(), false)
    SlashCmdList.AUTOSPLIT("")
    eq(AutosplitMainWindow:IsShown(), true)
    AutosplitMainWindow.generalTab:Fire("OnClick")
    eq(AutosplitMainWindow.minimapVisibility:GetText(), "Show minimap button")
end)
print(("Raid UI integration: %d tests passed"):format(raidTests))

do
local guildOn, club, req, reads=true,390,0,0
local roster={{"Alpha-Home",true,"MAGE",false},{"Beta-Other",false,"PRIEST",false},{"Gamma-Home",true,"DRUID",true}}
function IsInGuild() return guildOn end
function GetGuildInfo() return "Night Eternal",nil,nil,"Home" end
function GetNormalizedRealmName() return "Home" end
function GetNumGuildMembers() return #roster end
C_Club={GetGuildClubId=function()return club end}
C_GuildInfo={GuildRoster=function()req=req+1 end}
function GetGuildRosterInfo(i)
    reads=reads+1
    local r=roster[i]
    if r then return r[1],nil,nil,80,nil,nil,nil,nil,r[2],nil,r[3],nil,nil,r[4] end
end
RAID_CLASS_COLORS={MAGE={r=.25,g=.78,b=.92},PRIEST={r=1,g=1,b=1},DRUID={r=1,g=.49,b=.04}}
NEToolsPrivateRosterSeed={guild="Night Eternal",names={"Alpha","Beta","Gamma","Alpha"}}
NEToolsRosterDB=nil
function Frame:UnregisterEvent(e) if self.events then self.events[e]=nil end end
function Frame:SetWordWrap(flag) self.wordWrap=flag end
function Frame:SetResizable(flag) self.resizable=flag end
function Frame:SetResizeBounds(w,h,maxW,maxH) self.bounds={w,h,maxW,maxH} end
function Frame:StartSizing(point) self.startedSizing=point end
function Frame:SetOrientation(o) self.orientation=o end
function Frame:SetThumbTexture() self.thumb=self:CreateTexture() end
function Frame:GetThumbTexture() return self.thumb end
function Frame:GetEffectiveScale() return self.scale or 1 end
function Frame:GetLeft() return self.left or 0 end
function Frame:GetTop() return self.top or 740 end
function Frame:SetPoint(...) self.anchor={...} end
function Frame:SetTextColor(r,g,b)self.color={r,g,b}end
local packets,shareNow={},10
function GetTime() return shareNow end
C_Timer.After=function(_,fn) fn() end
C_ChatInfo={
    RegisterAddonMessagePrefix=function(prefix) eq(prefix,"NEToolsRR1");return true end,
    SendAddonMessage=function(prefix,body,dist)
        packets[#packets+1]={prefix,body,dist};return true
    end,
}
local popup,blockedPopup
StaticPopupDialogs={}
function StaticPopup_Show(key,sender,count,data)
    if blockedPopup then return end
    local d=assert(StaticPopupDialogs[key])
    popup={key=key,data=data,body=d.text:format(sender,count),dialog=d}
    return popup
end
function StaticPopup_Hide(key) if popup and popup.key==key then popup=nil end end
assert(loadfile("RaidRoster.lua"))("Autosplit",addon)
Event("PLAYER_LOGIN")
local w=AutosplitMainWindow
w.rosterTab:Fire("OnClick")
assert(w.pages.roster:IsShown() and not w.pages.raid:IsShown())
eq(w.rosterEnabled:GetChecked(),false)
assert(not NEToolsRaidRosterWindow and req==0)
w.rosterIconSize:SetValue(33);eq(addon.GetRaidRosterIconSize(),33)
w.rosterEnabled:SetChecked(true);w.rosterEnabled:Fire("OnClick")
local r=assert(NEToolsRaidRosterWindow)
assert(r:IsShown() and not r.options:IsShown() and not r.minimizedIcon:IsShown())
eq(req,1)
eq(r.width,356)
eq(#NEToolsRosterDB.guilds["club:390"].members,3)
eq(r.details.rows[1].rosterName:GetText(),"Alpha-Home")
eq(r.details.rows[1].rosterName.color[1],.25)
eq(r.details.rows[1].rosterStatus:GetText(),"Online")
eq(r.details.rows[2].rosterStatus:GetText(),"Offline")
eq(r.details.rows[3].rosterStatus:GetText(),"Offline") -- mobile only
eq(r.details.summary:GetText(),"Night Eternal  |  1 online / 2 offline")
r.details.gear:Fire("OnClick");assert(r.options:IsShown());eq(r.width,646)
r.details.rows[2]:Fire("OnClick");r.options.remove:Fire("OnClick")
eq(#NEToolsRosterDB.guilds["club:390"].members,2)
r.options.search:SetText("bet");eq(r.options.rows[1].rosterName:GetText(),"Beta-Other")
r.options.rows[1]:Fire("OnClick")
eq(#NEToolsRosterDB.guilds["club:390"].members,3)
r.options.remove:Fire("OnClick") -- remove it again; seed must not restore it
eq(#NEToolsRosterDB.guilds["club:390"].members,2)
r.details.minimize:Fire("OnClick");eq(r.width,33)
assert(r.minimizedIcon:IsShown() and not r.details:IsShown())
eq(r.minimizedIcon.rrText:GetText(),"RR")
w.rosterIconSize:SetValue(68);eq(r.width,68);eq(r.minimizedIcon.width,68)
local before=reads
roster[1][2]=false
Event("GUILD_ROSTER_UPDATE")
assert(reads>before,"minimized roster must collect history")
r.minimizedIcon:Fire("OnClick")
eq(req,1)
eq(r.details.rows[1].rosterStatus:GetText(),"Offline")
eq(#NEToolsRosterDB.guilds["club:390"].members,2)
roster[1][2]=true;Event("GUILD_ROSTER_UPDATE")
eq(r.details.rows[1].rosterStatus:GetText(),"Online")
w.rosterIconSize:SetValue(51);eq(r.width,646) -- icon only
local original=GetNumGuildMembers
function GetNumGuildMembers() return 0 end
Event("GUILD_ROSTER_UPDATE")
eq(r.details.rows[1].rosterStatus:GetText(),"")
eq(r.details.summary:GetText(),"Night Eternal  |  0 online / 0 offline (checking)")
GetNumGuildMembers=original
club=nil;Event("GUILD_ROSTER_UPDATE");eq(#NEToolsRosterDB.guilds["club:390"].members,2)
local stamp,weekday,hour,minute=200001,5,20,14
local priorDate=date
function GetServerTime() return stamp end
date=function(fmt,value)
    if fmt=="*t" then return {wday=weekday,hour=hour,min=minute} end
    if fmt=="%Y-%m-%d" then return "2026-12-03" end
    if fmt=="%I:%M %p" then return value==200002 and "08:15 PM" or "08:30 PM" end
    return os.date(fmt,value)
end
local days,from,to=addon.GetRaidRosterSchedule()
assert(days[2] and days[3] and days[5] and not days[4] and not days[6])
eq(from,"20:15");eq(to,"22:30")
assert(not addon.SetRaidRosterSchedule(days,"wrong","22:30"))
assert(not addon.SetRaidRosterSchedule({},from,to))
assert(not addon.SetRaidRosterSchedule(days,from,from))
club=390;Event("GUILD_ROSTER_UPDATE")
local cache=NEToolsRosterDB.guilds["club:390"]
assert(not cache.lastSeen)
r.details.minimize:Fire("OnClick")
assert(r.minimizedIcon:IsShown())
local ticking=tickers[#tickers]
stamp,minute=200002,15;ticking.fn() -- begins on the verified raid window
eq(cache.lastSeen["alpha-home"],200002)
roster[1][2]=false
stamp,minute=200003,16;Event("GUILD_ROSTER_UPDATE") -- still observes while collapsed
eq(cache.lastSeen["alpha-home"],200002)
r.minimizedIcon:Fire("OnClick")
eq(r.details.rows[1].rosterStatus:GetText(),"Offline  8:15 PM")
stamp,hour,minute=200006,22,30;roster[1][2]=true;Event("GUILD_ROSTER_UPDATE")
eq(cache.lastSeen["alpha-home"],200002) -- end excluded
w.rosterRaidStart:SetText("11:00 PM");w.rosterRaidEnd:SetText("1:00 AM");w.rosterRaidSave:Fire("OnClick")
eq(w.rosterRaidFeedback:GetText(),"Raid hours saved.")
stamp,weekday,hour,minute=200020,6,0,45;ticking.fn()
eq(cache.lastSeen["alpha-home"],200020) -- belongs to Thursday's overnight window
stamp,minute,hour=200030,0,1;ticking.fn()
eq(cache.lastSeen["alpha-home"],200020)
date=priorDate;GetServerTime=nil
-- Replay the user-facing failure: the legacy guild count includes cold
-- rows, but Retail Communities provides the complete authoritative list.
club=390
local priorRosterCount=GetNumGuildMembers
function GetNumGuildMembers()return #roster+1 end
roster[1][2]=true
Event("GUILD_ROSTER_UPDATE")
eq(r.details.rows[1].rosterStatus:GetText(),"Online")
assert(r.details.summary:GetText():find("1 online /",1,true))
Enum.ClubMemberPresence={Online=1,Offline=2,Away=3,Busy=4,OnlineMobile=5}
local clubIDs={101,102,103}
C_Club.GetClubMembers=function(id) eq(id,390);return clubIDs end
C_Club.GetMemberInfo=function(id,member)
    local ix=member-100
    if ix==4 then return {name="Alpha-Other",guid="Player-4",classID=1,presence=1} end
    local q=roster[ix]
    if q then return {name=q[1],presence=q[4] and 5 or q[2] and (ix==1 and 3 or 1) or 2,
        guid="Player-"..ix,classID=ix} end
end
C_CreatureInfo={GetClassInfo=function(id)return {classFile=roster[id][3]} end}
local function clubEvent()
 for _,f in ipairs(frames) do
  if f.events and f.events.CLUB_MEMBER_PRESENCE_UPDATED then f:Fire("OnEvent","CLUB_MEMBER_PRESENCE_UPDATED",390,101) end
 end
end
clubEvent()
eq(r.details.rows[1].rosterStatus:GetText(),"Online")
eq(r.details.rows[1].rosterName.color[1],.25)
eq(r.details.rows[2].rosterStatus:GetText(),"Offline")
eq(r.details.rows[1].rosterName.wordWrap,false)
clubIDs={101,102,103,104};clubEvent()
-- The seed already resolved on the complete earlier snapshot. A guest on
-- another realm cannot take over that persisted choice.
eq(cache.members[1],"Alpha-Home")
eq(r.details.rows[1].rosterStatus:GetText(),"Online")
cache.members[1]="Alpha";clubEvent()
eq(r.details.rows[1].rosterStatus:GetText(),"")
assert(r.details.rows[1].row.detail:find("More than one realm",1,true))
eq(r.details.summary:GetText(),"Night Eternal  |  0 online / 1 offline")
clubIDs={101,102,103};clubEvent()
eq(r.details.rows[1].rosterStatus:GetText(),"Online")
eq(cache.members[1],"Alpha-Home")
-- A same-guild, explicitly connected live raid unit can corroborate a
-- cold guild/Communities feed while an unrelated raid member cannot.
local priorFull,priorGuild,priorConnection,priorClass,priorGUID=UnitFullName,UnitIsInMyGuild,UnitIsConnected,UnitClass,UnitGUID
local priorNum=GetNumGroupMembers
clubIDs={};function GetNumGuildMembers() return 0 end
function GetNumGroupMembers() return 2 end
function UnitFullName(u) if u=="raid1" then return "Alpha","Home" elseif u=="raid2" then return "Gamma","Home" end end
function UnitIsInMyGuild(u) return u=="raid1" end
function UnitIsConnected(u) return u=="raid1" or u=="raid2" end
function UnitClass() return "Mage","MAGE" end
function UnitGUID(u) return u=="raid1" and "Player-alpha" or "Player-other" end
Event("GROUP_ROSTER_UPDATE")
eq(r.details.rows[1].rosterStatus:GetText(),"Online")
eq(r.details.rows[2].rosterStatus:GetText(),"")
GetNumGroupMembers=priorNum
UnitFullName,UnitIsInMyGuild,UnitIsConnected,UnitClass,UnitGUID=priorFull,priorGuild,priorConnection,priorClass,priorGUID
clubIDs={101,102,103};clubEvent()
GetNumGuildMembers=priorRosterCount
-- Drag the bottom-right corner, then move the minimized icon away.
r.left,r.top=210,620
r.grip:Fire("OnMouseDown","LeftButton")
eq(r.startedSizing,"BOTTOMRIGHT")
r:SetSize(802,545);r:Fire("OnSizeChanged",802,545)
r.grip:Fire("OnMouseUp","LeftButton")
eq(NEToolsRosterDB.panelWidth,512);eq(NEToolsRosterDB.panelHeight,545)
eq(r.details.width,512)
eq(r.options.anchor[1],"TOPLEFT");eq(r.options.anchor[2],r.details)
eq(r.options.anchor[3],"TOPRIGHT");eq(r.options.anchor[4],0);eq(r.options.anchor[5],0)
eq(r.details.width+r.options.width,r.width)
r.details.gear:Fire("OnClick");eq(r.width,512);eq(r.details.width,512)
r.details.gear:Fire("OnClick");eq(r.width,802);eq(r.details.width,512)
r.details.minimize:Fire("OnClick")
assert(not r.grip:IsShown() and not r.resizable)
r.left,r.top=335,440;r.minimizedIcon:Fire("OnDragStop")
local savedIconX=NEToolsRosterDB.iconX
assert(savedIconX~=NEToolsRosterDB.panelX)
r.minimizedIcon:Fire("OnClick")
assert(r.grip:IsShown() and r.resizable)
eq(r.width,802);eq(r.height,545);eq(r.anchor[4],210)
eq(NEToolsRosterDB.iconX,savedIconX)
assert(not r.details.prev and not r.details.next and not r.details.page and not r.details.seenLegend)
local originalMembers=cache.members
local newMembers={}
for i=1,24 do newMembers[i]="Roster"..string.char(64+i).."-Home" end
cache.members=newMembers
Event("GUILD_ROSTER_UPDATE")
eq(r.details.rows[1].rosterName:GetText(),"RosterA-Home")
assert(r.details.scroll:IsShown() and r.details.visibleRows>12)
r.details:Fire("OnMouseWheel",-1)
eq(r.details.rows[1].rosterName:GetText(),"RosterC-Home")
r.details.scroll:SetValue(5)
eq(r.details.rows[1].rosterName:GetText(),"RosterE-Home")
cache.members=originalMembers
Event("GUILD_ROSTER_UPDATE")
eq(r.details.scroll.value,1)
for _,name in ipairs(UISpecialFrames) do assert(name~="NEToolsRaidRosterWindow") end
r:Hide()
assert(r:IsShown() and r.minimizedIcon:IsShown(),"enabled RR cannot go missing")
Event("PLAYER_ENTERING_WORLD")
assert(r:IsShown() and r.minimizedIcon:IsShown(),"zone transition must preserve minimized state")
r.minimizedIcon:Fire("OnClick")
eq(r.width,802);eq(r.height,545);eq(r.anchor[4],210)
-- Share round-trip via UI and guild addon events, without actual network use.
C_Timer.After=function(_,fn) fn() end
function UnitFullName(unit) if unit=="player" then return "Self","Home" end end
local function Receive(packet,sender,channel)
    for _,frame in ipairs(frames) do
        if frame.events and frame.events.CHAT_MSG_ADDON then
            frame:Fire("OnEvent","CHAT_MSG_ADDON",packet[1],packet[2],channel or packet[3],sender)
        end
    end
end
if not r.options:IsShown() then r.details.gear:Fire("OnClick") end
local stored=cache.members
cache.members=newMembers
Event("GUILD_ROSTER_UPDATE")
r.options.send:Fire("OnClick")
assert(#packets>=2)
eq(r.options.send.anchor[2],r.options.remove)
for _,packet in ipairs(packets) do
    eq(packet[1],"NEToolsRR1");eq(packet[3],"GUILD")
    assert(#packet[2]<=255)
    Receive(packet,"Other-Home","RAID");Receive(packet,"Self-Home")
end
assert(not r.options.review:IsShown())
cache.members={"RosterA-Home","Keepme-Home"}
Receive(packets[#packets],"Other-Home")
assert(not r.options.review:IsShown())
Receive(packets[1],"Other-Home")
assert(not r.options.review:IsShown())
for i=2,#packets do Receive(packets[i],"Other-Home") end
assert(r.options.review:IsShown() and popup)
eq(popup.dialog.button1,"Yes");eq(popup.dialog.button2,"No")
assert(popup.body:find("Other-Home",1,true) and popup.body:find("24 names",1,true))
eq(#cache.members,2)
local denied=popup
denied.dialog.OnCancel(nil,denied.data)
assert(not popup and not r.options.review:IsShown())
eq(#cache.members,2);eq(cache.members[1],"RosterA-Home");eq(cache.members[2],"Keepme-Home")
denied.dialog.OnAccept(nil,denied.data)
eq(#cache.members,2)
for _,packet in ipairs(packets) do Receive(packet,"Second-Home") end
assert(popup and popup.body:find("Second-Home",1,true))
popup.dialog.OnAccept(nil,popup.data)
assert(not popup)
eq(#cache.members,25)
blockedPopup=true
Receive({"NEToolsRR1","43.1~1~1~Reviewme-Home","GUILD"},"Other-Home")
assert(not popup and r.options.review:IsShown())
r.options.review:Fire("OnClick")
assert(r.options.import:IsShown())
eq(r.options.rows[1].rosterName:GetText(),"Reviewme-Home")
eq(#cache.members,25)
r.options.import:Fire("OnClick")
eq(cache.members[26],"Reviewme-Home")
table.remove(cache.members)
blockedPopup=false
eq(cache.members[1],"RosterA-Home");eq(cache.members[2],"Keepme-Home")
assert(not r.options.review:IsShown())
Receive({"NEToolsRR1","44.1~1~1~Nope,,Other","GUILD"},"Other-Home")
assert(not r.options.review:IsShown())
Receive({"NEToolsRR1","45.1~1~1~Skipme-Home","GUILD"},"Other-Home")
r.options.dismiss:Fire("OnClick")
eq(#cache.members,25)
assert(not r.options.review:IsShown())
cache.members=stored
print("PASS guild roster send, recipient review, merge, dismiss and channel guards")
-- The invite button must require an explicit confirmation and a real raid.
local inviteCalls,queue={},{}
local count,inRaid,canInvite,conversions=0,false,true,0
local friend="Alpha"
local oldAfter=C_Timer.After
C_Timer.After=function(_,fn) queue[#queue+1]=fn end
local function pulse() assert(#queue>0);table.remove(queue,1)() end
function GetNumGroupMembers() return count end
function IsInRaid() return inRaid end
function UnitIsGroupLeader() return true end
function UnitFullName(unit)
    if unit=="player" or unit=="raid1" then return "Self","Home" end
    if unit=="party1" or unit=="raid2" then return friend,"Home" end
end
C_PartyInfo={
 CanInvite=function() return canInvite end,
 InviteUnit=function(who) inviteCalls[#inviteCalls+1]=who end,
 AllowedToDoPartyConversion=function(toRaid) return toRaid end,
 ConvertToRaid=function() conversions=conversions+1 end,
}
local split=C_Club.GetClubMembers
C_Club.GetClubMembers=nil
roster={{"Alpha-Home",true,"MAGE",false},{"Beta-Other",false,"PRIEST",false},
 {"Gamma-Home",true,"DRUID",true},{"Other-Home",true,"MAGE",false},{"Self-Home",true,"MAGE",false}}
GetNumGuildMembers=function() return #roster end
cache.members={"Alpha-Home","Beta-Other","Gamma-Home","Other-Home","Self-Home","Other-Home"}
eq(r.details.invite.anchor[2],r.details.gear)
r.details.invite:Fire("OnClick")
assert(popup and popup.body:find("up to 2 online roster members",1,true))
eq(#inviteCalls,0)
local prompt=popup;prompt.dialog.OnCancel(nil,prompt.data);StaticPopup_Hide(prompt.key)
eq(#inviteCalls,0)
r.details.invite:Fire("OnClick")
prompt=popup;prompt.dialog.OnAccept(nil,prompt.data);StaticPopup_Hide(prompt.key)
eq(#inviteCalls,1);eq(inviteCalls[1],"Alpha-Home")
pulse();eq(#inviteCalls,1);eq(conversions,0)
count=2;pulse();eq(conversions,1);eq(#inviteCalls,1)
inRaid=true;pulse()
eq(#inviteCalls,2);eq(inviteCalls[2],"Other-Home")
pulse();eq(#queue,0)
-- A declined join or demotion must never leak into another group.
count,inRaid=0,false
r.details.invite:Fire("OnClick")
prompt=popup;prompt.dialog.OnAccept(nil,prompt.data);StaticPopup_Hide(prompt.key)
eq(#inviteCalls,3)
count,friend=2,"Unrelated";pulse()
eq(#inviteCalls,3);eq(#queue,0)
canInvite=false
r.details.invite:Fire("OnClick")
assert(not popup);eq(#inviteCalls,3)
cache.members=stored;C_Club.GetClubMembers=split;C_Timer.After=oldAfter
print("PASS explicit invite confirmation, online-only roster, solo bootstrap, conversion, duplicates and group guards")
-- Local-day history uses observed exact roster names, not inferred logins.
local historyTime=os.time({year=2026,month=12,day=5,hour=0,min=1,sec=0})
local priorTime=time
time=function(parts) if parts then return os.time(parts) end return historyTime end
GetServerTime=function() return historyTime end
C_Club.GetClubMembers=nil
count,inRaid=0,false
cache.history={["2026-11-01"]={ancient={name="Ancient-Home"}},["2026-11-08"]={retained={name="Kept-Home"}},["2026-12-04"]={legacy={name="Legacy-Home"}}}
cache.historyPrunedOn=nil
cache.members={"Alpha-Home","Beta-Other","Gamma-Home","Other-Home"}
r.details.minimize:Fire("OnClick")
Event("GUILD_ROSTER_UPDATE")
assert(cache.history["2026-12-05"]["alpha-home"])
assert(cache.history["2026-12-05"]["other-home"])
eq(cache.history["2026-12-05"]["gamma-home"].online,false)
eq(cache.history["2026-12-05"]["beta-other"].online,false)
roster[2][2]=true;Event("GUILD_ROSTER_UPDATE")
eq(cache.history["2026-12-05"]["beta-other"].online,true)
roster[2][2]=false;Event("GUILD_ROSTER_UPDATE")
eq(cache.history["2026-12-05"]["beta-other"].online,true)
assert(not cache.history["2026-11-01"] and cache.history["2026-11-08"])
roster[1][2]=false
historyTime=os.time({year=2026,month=12,day=6,hour=0,min=1,sec=0})
tickers[#tickers].fn()
assert(cache.history["2026-12-06"]["other-home"])
eq(cache.history["2026-12-06"]["alpha-home"].online,false)
r.minimizedIcon:Fire("OnClick")
if not r.options:IsShown() then r.details.gear:Fire("OnClick") end
assert(addon.SetRaidRosterSchedule({[2]=true,[3]=true,[5]=true},"20:15","22:30"))
local function at(h,m,s)
 return os.time({year=2026,month=12,day=3,hour=h,min=m,sec=s})
end
local decSix=historyTime
local decFourHistory,decFiveHistory,decSixHistory=cache.history["2026-12-04"],cache.history["2026-12-05"],cache.history["2026-12-06"]
cache.raidHistory=nil
local function sample(t,online)
 historyTime=t;roster[1][2]=online;Event("GUILD_ROSTER_UPDATE")
end
roster[2][2]=true;roster[4][2]=false
sample(at(20,9,0),true)
roster[2][2]=false;roster[4][2]=true
sample(at(20,15,0),true)
roster[4][2]=false
sample(at(20,15,30),true)
sample(at(20,16,0),false)
sample(at(20,18,0),true)
sample(at(20,18,30),true)
sample(at(20,21,0),true)
sample(at(22,29,50),true)
sample(at(22,30,10),true)
eq(cache.raidHistory["2026-12-03"]["alpha-home"].seconds,70)
eq(cache.raidHistory["2026-12-03"]["beta-other"].seconds,0)
historyTime=decSix;roster[1][2]=false;Event("GUILD_ROSTER_UPDATE")
cache.history["2026-12-04"],cache.history["2026-12-05"],cache.history["2026-12-06"]=decFourHistory,decFiveHistory,decSixHistory
cache.history["2026-12-03"]["dayonly-home"]={name="Dayonly-Home",class="DRUID"}
assert(cache.history["2026-12-03"]["beta-other"].online)
assert(not cache.raidHistory["2026-12-03"]["beta-other"].online)
assert(cache.raidHistory["2026-12-03"]["other-home"].online)
eq(cache.raidHistory["2026-12-03"]["other-home"].seconds,0)
r.options.history:Fire("OnClick")
eq(r.options.history:GetText(),"Back")
assert(r.options.historyDate:GetText():find("Dec 03",1,true))
eq(r.options.rows[1].rosterStatus:GetText(),"Online · 1m")
local foundOffline
for _,b in ipairs(r.options.rows) do
 if b:IsShown() and b.rosterName:GetText()=="Beta-Other" then
    eq(b.rosterStatus:GetText(),"Offline · 0m");foundOffline=true;break
 end
end
assert(foundOffline)
local state={}
for _,button in ipairs(r.options.rows) do
 if button:IsShown() then state[button.rosterName:GetText()]=button.rosterStatus:GetText() end
end
eq(state["Other-Home"],"Online · 0m")
eq(state["Dayonly-Home"],"Day only")
assert(r.options.hint:GetText():find("Raid: ",1,true))
assert(r.options.hint:GetText():find(" / 1 day only",1,true))

r.options.calendarButton:Fire("OnClick")
local cal=r.options.calendar
assert(cal:IsShown() and cal.prev.enabled and not cal.next.enabled)
local decThreeButton
for _,b in ipairs(cal.buttons) do if b.dayKey=="2026-12-03" then decThreeButton=b;break end end
assert(decThreeButton and decThreeButton.raidMark:IsShown())
local function marked(key)
 for _,b in ipairs(cal.buttons) do if b.dayKey==key then return b.raidMark:IsShown() end end
end
eq(marked("2026-12-04"),false)
assert(addon.SetRaidRosterSchedule({[6]=true},"20:15","22:30"))
eq(marked("2026-12-03"),false);eq(marked("2026-12-04"),true)
assert(addon.SetRaidRosterSchedule({[2]=true,[3]=true,[5]=true},"20:15","22:30"))
historyTime=os.time({year=2026,month=12,day=7,hour=0,min=1,sec=0})
tickers[#tickers].fn()
assert(r.options.historyDate:GetText():find("Dec 03",1,true),"selected date shifted at midnight")
eq(decThreeButton.dayKey,"2026-12-03")
decThreeButton:Fire("OnClick")
assert(r.options.historyDate:GetText():find("Dec 03",1,true) and not cal:IsShown())
r.options.calendarButton:Fire("OnClick")
cal.prev:Fire("OnClick")
assert(cal:IsShown() and cal.next.enabled and not cal.prev.enabled)
eq(marked("2026-11-30"),true);eq(marked("2026-11-29"),false)
cal.next:Fire("OnClick")
local picked
for _,b in ipairs(cal.buttons) do
 if b:IsShown() and b:GetText()=="6" then b:Fire("OnClick");picked=true;break end
end
assert(picked and not cal:IsShown())
assert(r.options.historyDate:GetText():find("Dec 06",1,true))
eq(r.options.rows[1].rosterName:GetText(),"Other-Home")
eq(r.options.rows[2].rosterStatus:GetText(),"Seen offline")
eq(r.options.historyDate.anchor[1],"RIGHT");eq(r.options.historyDate.anchor[2],r.options.calendarButton)
eq(r.options.historyDate.anchor[3],"LEFT");eq(r.options.historyDate.anchor[4],-8)
eq(r.options.historyDate.wordWrap,false);eq(r.options.hint.wordWrap,false)
r.options.older:Fire("OnClick")
eq(r.options.rows[1].rosterName:GetText(),"Alpha-Home")
r.options.older:Fire("OnClick")
eq(r.options.rows[1].rosterName:GetText(),"Legacy-Home")
eq(r.options.rows[1].rosterStatus:GetText(),"Seen online")
for i=1,28 do r.options.older:Fire("OnClick") end
r.options.older:Fire("OnClick")
assert(not r.options.older.enabled and r.options.hint:GetText()=="No observations for this day")
r.options.history:Fire("OnClick")
assert(r.options.search:IsShown() and not r.options.historyDate:IsShown())
assert(addon.SetRaidRosterSchedule({[2]=true},"23:00","01:00"))
local midnight=os.time({year=2026,month=12,day=8,hour=0,min=0,sec=0})
sample(midnight-20,true);sample(midnight+20,true)
eq(cache.raidHistory["2026-12-07"]["alpha-home"].seconds,40)
assert(not cache.raidHistory["2026-12-08"],"overnight duration belongs to the raid start date")
cache.members=stored;time=priorTime;GetServerTime=nil
print("PASS month calendar, prior raid default, bounded online raid minutes, overnight day retention and offline history")


guildOn=false;Event("PLAYER_GUILD_UPDATE")
assert(r.details.empty:IsShown())
w.rosterEnabled:SetChecked(false);w.rosterEnabled:Fire("OnClick")
assert(not r:IsShown())
before=reads;Event("GUILD_ROSTER_UPDATE");eq(reads,before)
print("PASS Raid Roster settings, editable private seed, live color, cold guild states, RR icon size and minimization")
end
