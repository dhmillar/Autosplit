local _, Autosplit = ...
local giveaway = Autosplit.Giveaway
local window, minimapButton
local PositionMinimap
local ICON = "Interface\\AddOns\\Autosplit\\Icon"
local DEFAULT_MINIMAP_ANGLE = 220
local WINDOW_WIDTH, WINDOW_HEIGHT = 1078, 764

local function Text(parent, font, x, y, width, text)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    label:SetText(text or "")
    return label
end

local function Surface(frame, r,g,b)
    local white = "Interface\\Buttons\\WHITE8X8"
    frame:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1,insets={left=1,right=1,top=1,bottom=1}})
    frame:SetBackdropColor(r,g,b,.99)
    frame:SetBackdropBorderColor(.39,.31,.20,1)
end
local function Font(label, points, r,g,b)
    label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", points, "")
    if r then label:SetTextColor(r,g,b) end
    return label
end
local function Accent(parent, layer, r,g,b,a)
    local t = parent:CreateTexture(nil,layer)
    t:SetColorTexture(r,g,b,a)
    return t
end
local function Button(parent, text, x, y, width, callback)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    Surface(button,.093,.081,.060)
    button:SetSize(width, 27)
    button:SetPoint("TOPLEFT", x, y)
    local caption = Font(button:CreateFontString(nil,"OVERLAY","GameFontHighlight"),13,.88,.79,.62)
    caption:SetAllPoints()
    caption:SetJustifyH("CENTER")
    button:SetFontString(caption)
    button:SetText(text)
    button:SetScript("OnClick", callback)
    button:SetScript("OnEnter",function(self) self:SetBackdropBorderColor(.85,.66,.35,1) end)
    button:SetScript("OnLeave",function(self) self:SetBackdropBorderColor(.39,.31,.20,1) end)
    button:SetScript("OnDisable",function() caption:SetTextColor(.54,.49,.42) end)
    button:SetScript("OnEnable",function() caption:SetTextColor(.88,.79,.62) end)
    return button
end
Autosplit.RosterTheme={Text=Text,Font=Font,Surface=Surface,Button=Button,Icon=ICON}
local function Page(root)
    local page = CreateFrame("Frame",nil,root,"BackdropTemplate")
    page:SetPoint("TOPLEFT",198,-86)
    page:SetPoint("BOTTOMRIGHT",-16,16)
    Surface(page,.072,.064,.051)
    return page
end
local function RailButton(rail, name, y, click)
    local tab = Button(rail,name,12,y,146,click)
    tab:SetHeight(38)
    local stripe = Accent(tab,"ARTWORK",.92,.70,.35,1)
    stripe:SetPoint("TOPLEFT",1,-1); stripe:SetPoint("BOTTOMLEFT",1,1); stripe:SetWidth(3)
    tab:SetScript("OnLeave", function(self)
        if self.selected then self:SetBackdropBorderColor(.76,.58,.31,1)
        else self:SetBackdropBorderColor(.39,.31,.20,1) end
    end)
    function tab:SetSelected(selected)
        self.selected = selected
        stripe:SetShown(selected)
        self:SetBackdropColor(selected and .24 or .093,selected and .17 or .081,selected and .086 or .060,1)
        self:GetScript("OnLeave")(self)
    end
    return tab
end
local function ItemTooltip(button, entry)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if entry and entry.info then
        GameTooltip:SetBagItem(entry.bag, entry.slot)
        GameTooltip:AddLine("Click: select giveaway item", 0.35, 0.84, 1)
        GameTooltip:AddLine("Ctrl-click: split into singles", 0.7, 0.8, 0.9)
    else
        GameTooltip:AddLine("Empty bag slot")
    end
    GameTooltip:Show()
end

local function CreateBagButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(38, 38)
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.04, 0.06, 0.09, 0.95)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 2, -2)
    button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    button.count:SetPoint("BOTTOMRIGHT", -2, 2)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouseButton)
        if not button.entry or not button.entry.info then return end
        if IsControlKeyDown() then
            Autosplit.OpenQuantity(button.entry.bag, button.entry.slot)
        elseif mouseButton == "LeftButton" then
            giveaway:SelectBag(button.entry.bag, button.entry.slot)
        end
    end)
    button:SetScript("OnEnter", function() ItemTooltip(button, button.entry) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

local function RefreshInventory()
    local entries = giveaway:Inventory()
    local y, column, previousBag = -6, 0, nil
    local labelIndex = 0
    for index, entry in ipairs(entries) do
        if entry.bag ~= previousBag then
            if previousBag ~= nil then y = y - 46 end
            labelIndex = labelIndex + 1
            local label = window.bagLabels[labelIndex]
            if not label then
                label = Text(window.bagContent, "GameFontNormalSmall", 0, 0, 460)
                window.bagLabels[labelIndex] = label
            end
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 4, y)
            label:SetText(C_Container.GetBagName(entry.bag) or ("Bag " .. entry.bag))
            label:Show()
            previousBag, column, y = entry.bag, 0, y - 22
        end
        local button = window.bagButtons[index]
        if not button then
            button = CreateBagButton(window.bagContent)
            window.bagButtons[index] = button
        end
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 4 + column * 44, y)
        button.entry = entry
        button.icon:SetTexture(entry.info and entry.info.iconFileID)
        button.icon:SetDesaturated(entry.info and entry.info.isLocked or false)
        button.count:SetText(entry.info and entry.info.stackCount > 1 and entry.info.stackCount or "")
        button:Show()
        column = column + 1
        if column == 10 then column, y = 0, y - 44 end
    end
    for index = #entries + 1, #window.bagButtons do window.bagButtons[index]:Hide() end
    for index = labelIndex + 1, #window.bagLabels do window.bagLabels[index]:Hide() end
    window.bagContent:SetHeight(math.max(440, -y + 48))
end

local function RefreshRemaining()
    local count, unresolved = 0, 0
    local inRaid, hasItem = IsInRaid(), giveaway.db.item ~= nil
    if inRaid and hasItem then
        for _, member in ipairs(giveaway:Roster()) do
            local record = giveaway.engine:Recipient(member.guid, member.name)
            if not record and member.name ~= "Unknown" and member.name:find("%S") then
                count = count + 1
                local label = window.rosterLabels[count]
                if not label then
                    label = Text(window.rosterContent, "GameFontHighlightSmall", 0, -(count - 1) * 20, 290)
                    window.rosterLabels[count] = label
                    label:SetHeight(18)
                    label:SetWordWrap(false)
                end
                label:SetText(member.name)
                label:Show()
            elseif record and record.state ~= "served" then
                unresolved = unresolved + 1
            end
        end
    end
    for index = count + 1, #window.rosterLabels do window.rosterLabels[index]:Hide() end
    window.rosterContent:SetHeight(math.max(108, count * 20))
    window.rosterTitle:SetText(("Remaining players: %d"):format(count))
    window.remainingEmpty:SetText(not inRaid and "Join a raid to see remaining players."
        or not hasItem and "Choose a giveaway item first."
        or unresolved > 0 and "No eligible players. Check Unconfirmed."
        or "No eligible players remaining.")
    window.remainingEmpty:SetShown(count == 0)
end

local function RefreshAttempts()
    local history = giveaway.engine:Attempts()
    for index, record in ipairs(history) do
        local row = window.historyRows[index]
        if not row then
            row = {
                name = Text(window.historyContent, "GameFontHighlightSmall", 0, -(index - 1) * 40, 290),
                item = Text(window.historyContent, "GameFontNormalSmall", 0, -(index - 1) * 40 - 18, 290),
            }
            row.name:SetHeight(18)
            row.name:SetWordWrap(false)
            row.item:SetHeight(18)
            row.item:SetWordWrap(false)
            window.historyRows[index] = row
        end
        local clock = record.timestamp and date("%H:%M", record.timestamp) or "--:--"
        row.name:SetText(clock .. "  " .. record.name)
        local amount = "Unconfirmed; requested " .. (record.requestedQuantity or record.quantity or 1) .. " x "
        row.item:SetText(amount .. (record.link or ("Item " .. record.itemID)))
        row.name:Show()
        row.item:Show()
    end
    for index = #history + 1, #window.historyRows do
        window.historyRows[index].name:Hide()
        window.historyRows[index].item:Hide()
    end
    window.historyEmpty:SetShown(#history == 0)
    window.historyContent:SetHeight(math.max(108, #history * 40))
    window.rosterTitle:SetText(("Unconfirmed attempts: %d"):format(#history))
end

local function RefreshLists()
    local attempts = window.listMode == "unconfirmed"
    window.historyScroll:SetShown(attempts)
    window.rosterScroll:SetShown(not attempts)
    window.remainingTab:SetEnabled(attempts)
    window.attemptsTab:SetEnabled(not attempts)
    if attempts then RefreshAttempts() else RefreshRemaining() end
end

local function SelectList(mode)
    window.listMode = mode
    window.historyScroll:SetVerticalScroll(0)
    window.rosterScroll:SetVerticalScroll(0)
    RefreshLists()
end

function Autosplit.RefreshWindow(forceQuantity)
    if not window or not window:IsShown() or window.section ~= "autosplit" then return end
    local db = giveaway.db
    RefreshInventory()
    RefreshLists()
    window.selection.icon:SetTexture(db.item and db.item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    window.itemName:SetText(db.item and (db.item.link or ("Item " .. db.item.itemID)) or "Drop an item here, or click it in your bags")
    local busy = giveaway.engine.active or Autosplit.TradeBusy
    if busy or forceQuantity == true then window.quantity:ClearFocus() end
    window.quantity:EnableMouse(not busy)
    if not window.quantity:HasFocus() and not giveaway.engine.invalidQuantity then
        window.syncingQuantity = true
        window.quantity:SetText(tostring(db.quantity))
        window.syncingQuantity = false
    end
    window.stock:SetText(db.item and ("In bags: %d  |  Give: %d per person"):format(giveaway:Count(db.item), db.quantity) or "No item selected")
    window.toggle:SetText(db.enabled and "Pause giveaway" or "Resume giveaway")
    window.toggle:SetEnabled(db.item ~= nil and not giveaway.engine.active and not Autosplit.TradeBusy)
    window.clear:SetEnabled(db.item ~= nil and not giveaway.engine.active and not Autosplit.TradeBusy)
    window.state:SetText(giveaway.engine.invalidQuantity and "|cffffcc66Enter a valid quantity|r"
        or db.enabled and "|cff6fdf96Giveaway ON|r" or "|cff9aa6b3Giveaway paused|r")
    window.status:SetText(giveaway.status)
    window.night:SetText("Night: " .. giveaway:Night() .. "  |  Resets at 6 a.m. local")
end

local function RefreshGeneral()
    local visible = not giveaway.db.minimapHidden
    window.minimapVisibility:SetText(visible and "Hide minimap button" or "Show minimap button")
    if minimapButton then minimapButton:SetShown(visible) end
end
local function RefreshRaidTools()
    if window.sszorakEnabled and Autosplit.SszorakStatus then
        local enabled, shared = Autosplit.SszorakStatus()
        window.sszorakEnabled:SetChecked(enabled)
        window.sszorakOpen:SetEnabled(enabled or shared)
    end
    if window.twinFangsEnabled and Autosplit.TwinFangsStatus then
        local enabled, shared = Autosplit.TwinFangsStatus()
        window.twinFangsEnabled:SetChecked(enabled)
        window.twinFangsOpen:SetEnabled(enabled or shared)
    end
end
function Autosplit.RefreshSszorakSettings()
    if window and window:IsShown() and window.section == "raid" then RefreshRaidTools() end
end
Autosplit.RefreshTwinFangsSettings = Autosplit.RefreshSszorakSettings
local function RefreshSection()
    if window.section == "general" then RefreshGeneral()
    elseif window.section == "raid" then RefreshRaidTools()
    elseif window.section == "roster" then
        local enabled=Autosplit.IsRaidRosterEnabled and Autosplit.IsRaidRosterEnabled()
        window.rosterEnabled:SetChecked(enabled==true)
        window.rosterOpen:SetEnabled(enabled==true)
        if Autosplit.GetRaidRosterIconSize then window.rosterIconSize:SetValue(Autosplit.GetRaidRosterIconSize()) end
        if Autosplit.GetRaidRosterSchedule then
            local days,from,to=Autosplit.GetRaidRosterSchedule()
            for day,check in pairs(window.rosterRaidDays) do check:SetChecked(days[day]) end
            window.rosterRaidStart:SetText(from);window.rosterRaidEnd:SetText(to)
        end
    else Autosplit.RefreshWindow() end
end
local function SelectSection(section)
    if window.section == section then return end
    if window.section == "autosplit" then window.quantity:ClearFocus() end
    window.section = section
    for _, id in ipairs({"general","autosplit","raid","roster"}) do
        window.pages[id]:SetShown(id == section)
        window.tabs[id]:SetSelected(id == section)
    end
    RefreshSection()
end
local function CreateWindow()
    if window then return end
    giveaway:Initialize()
    window = CreateFrame("Frame", "AutosplitMainWindow", UIParent, "BackdropTemplate")
    window:Hide()
    window:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
    Surface(window,.036,.031,.024)
    window:SetBackdropBorderColor(.60,.47,.28,1)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window.TitleText = Font(Text(window,"GameFontNormalLarge",77,-15,470,"NE Tools"),24,.98,.88,.70)
    Font(Text(window,"GameFontHighlightSmall",79,-45,350,"Settings"),13,.76,.69,.57)
    local portrait = window:CreateTexture(nil,"ARTWORK")
    portrait:SetSize(45,45); portrait:SetPoint("TOPLEFT",19,-14); portrait:SetTexture(ICON)
    local divider = Accent(window,"ARTWORK",.50,.38,.21,.9)
    divider:SetPoint("TOPLEFT",16,-72); divider:SetPoint("TOPRIGHT",-16,-72); divider:SetHeight(1)
    local close = Button(window,"X",0,0,34,function() window:Hide() end)
    close:ClearAllPoints(); close:SetPoint("TOPRIGHT",-15,-15); close:SetSize(34,32)
    tinsert(UISpecialFrames, "AutosplitMainWindow")

    local rail = CreateFrame("Frame",nil,window,"BackdropTemplate")
    rail:SetPoint("TOPLEFT",16,-86); rail:SetPoint("BOTTOMLEFT",16,16); rail:SetWidth(170)
    Surface(rail,.063,.056,.044)
    window.categoryRail = rail
    Font(Text(rail,"GameFontHighlightSmall",14,-14,143,"CATEGORIES"),12,.82,.69,.48)
    window.generalTab = RailButton(rail,"General",-38,function() SelectSection("general") end)
    window.autosplitTab = RailButton(rail,"Autosplit",-87,function() SelectSection("autosplit") end)
    window.raidTab = RailButton(rail,"Raid Tools",-136,function() SelectSection("raid") end)
    window.rosterTab = RailButton(rail,"Raid Roster",-185,function() SelectSection("roster") end)
    window.tabs = {general=window.generalTab, autosplit=window.autosplitTab, raid=window.raidTab, roster=window.rosterTab}

    local general, tools, panel, roster = Page(window), Page(window), Page(window), Page(window)
    window.generalPanel, window.raidPanel, window.autosplitPanel = general, tools, panel
    window.pages = {general=general, autosplit=panel, raid=tools, roster=roster}
    Font(Text(roster,"GameFontNormalLarge",18,-15,400,"Raid Roster"),20,.98,.88,.70)
    Font(Text(roster,"GameFontHighlightSmall",19,-44,740,"Build a persistent list from your current guild. Online characters use their class colors."),13,.78,.72,.61)
    local rosterCard=CreateFrame("Frame",nil,roster,"BackdropTemplate")
    rosterCard:SetPoint("TOPLEFT",18,-76);rosterCard:SetSize(475,153);Surface(rosterCard,.11,.091,.063)
    window.rosterEnabled=CreateFrame("CheckButton","NEToolsEnableRaidRosterList",rosterCard,"UICheckButtonTemplate")
    window.rosterEnabled:SetPoint("TOPLEFT",13,-12)
    Font(Text(rosterCard,"GameFontHighlight",45,-19,360,"Enable Raid Roster List"),15,.97,.86,.65)
    window.rosterEnabled:SetScript("OnClick",function(self)
        if Autosplit.SetRaidRosterEnabled then Autosplit.SetRaidRosterEnabled(self:GetChecked()) end
        RefreshSection()
    end)
    window.rosterOpen=Button(rosterCard,"Open Raid Roster",15,-55,174,function()
        if Autosplit.OpenRaidRoster then Autosplit.OpenRaidRoster() end
    end)
    local sizeLabel=Font(Text(rosterCard,"GameFontHighlight",15,-92,350,"RR Icon Size"),13,.88,.79,.62)
    local size=CreateFrame("Slider","NEToolsRaidRosterIconSize",rosterCard,"OptionsSliderTemplate")
    size:SetPoint("TOPLEFT",16,-116);size:SetSize(260,17)
    size:SetMinMaxValues(24,80);size:SetValueStep(1);size:SetObeyStepOnDrag(true)
    size:SetScript("OnValueChanged",function(_,value)
        if not Autosplit.GetRaidRosterIconSize then return end
        if value~=Autosplit.GetRaidRosterIconSize() then Autosplit.SetRaidRosterIconSize(value) end
        sizeLabel:SetText(("RR Icon Size: %d px"):format(Autosplit.GetRaidRosterIconSize()))
    end)
    window.rosterIconSize=size
    local schedule=CreateFrame("Frame",nil,roster,"BackdropTemplate")
    schedule:SetPoint("TOPLEFT",18,-244);schedule:SetSize(560,181);Surface(schedule,.11,.091,.063)
    Font(Text(schedule,"GameFontHighlight",15,-12,490,"Raid Hours"),16,.97,.86,.65)
    Font(Text(schedule,"GameFontHighlightSmall",15,-36,520,"Uses your PC time. Offline raiders show when they were last seen during raid hours."),12,.79,.72,.63)
    window.rosterRaidDays={}
    for i,d in ipairs({{2,"Mon"},{3,"Tue"},{4,"Wed"},{5,"Thu"},{6,"Fri"},{7,"Sat"},{1,"Sun"}}) do
        local x=12+(i-1)*74
        local check=CreateFrame("CheckButton",nil,schedule,"UICheckButtonTemplate");check:SetPoint("TOPLEFT",x,-58)
        Font(Text(schedule,"GameFontHighlight",x+28,-65,42,d[2]),12,.88,.79,.62)
        window.rosterRaidDays[d[1]]=check
    end
    local function hour(label,x)
        Font(Text(schedule,"GameFontHighlight",x,-103,80,label),12,.88,.79,.62)
        local edit=CreateFrame("EditBox",nil,schedule,"InputBoxTemplate")
        edit:SetPoint("TOPLEFT",x+37,-98);edit:SetSize(95,24);edit:SetMaxLetters(12);edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
        return edit
    end
    window.rosterRaidStart,window.rosterRaidEnd=hour("Start",15),hour("End",166)
    local feedback=Font(Text(schedule,"GameFontHighlightSmall",15,-142,520,""),12,.79,.72,.63)
    window.rosterRaidFeedback=feedback
    window.rosterRaidSave=Button(schedule,"Save Raid Hours",326,-97,150,function()
        if not Autosplit.SetRaidRosterSchedule then return end
        local chosen={}
        for day,check in pairs(window.rosterRaidDays) do chosen[day]=check:GetChecked()==true end
        local ok,reason=Autosplit.SetRaidRosterSchedule(chosen,window.rosterRaidStart:GetText(),window.rosterRaidEnd:GetText())
        if ok then
            RefreshSection()
            feedback:SetText("Raid hours saved.")
        else feedback:SetText(reason) end
    end)
    Font(Text(general,"GameFontNormalLarge",18,-15,400,"General"),20,.98,.88,.70)
    Font(Text(general,"GameFontHighlightSmall",19,-43,760,"Launcher and display preferences."),13,.78,.72,.61)
    local launcher = CreateFrame("Frame",nil,general,"BackdropTemplate")
    launcher:SetPoint("TOPLEFT",18,-76)
    launcher:SetPoint("TOPRIGHT",-18,-76)
    launcher:SetHeight(117)
    Surface(launcher,.11,.091,.063)
    Font(Text(launcher,"GameFontHighlight",13,-13,450,"Minimap button"),16,.97,.86,.65)
    Font(Text(launcher,"GameFontHighlightSmall",13,-39,760,
        "Drag the NE icon around the minimap to move it. Use /ne to open settings even when the icon is hidden."),13,.78,.72,.61)
    window.minimapVisibility = Button(launcher, "Hide minimap button", 13, -70, 175, function()
        giveaway.db.minimapHidden = not giveaway.db.minimapHidden
        RefreshGeneral()
    end)
    window.minimapReset = Button(launcher, "Reset position", 197, -70, 138, function()
        giveaway.db.minimapAngle = DEFAULT_MINIMAP_ANGLE
        if minimapButton then PositionMinimap() end
    end)

    Font(Text(tools,"GameFontNormalLarge",18,-15,400,"Raid Tools"),20,.98,.88,.70)
    Font(Text(tools,"GameFontHighlightSmall",19,-43,760,"Encounter planning and raid assignments."),13,.78,.72,.61)
    local mapCard = CreateFrame("Frame",nil,tools,"BackdropTemplate")
    mapCard:SetPoint("TOPLEFT",18,-76); mapCard:SetPoint("TOPRIGHT",-18,-76); mapCard:SetHeight(182)
    Surface(mapCard,.11,.091,.063)
    Font(Text(mapCard,"GameFontNormalLarge",15,-13,415,"Sszorak Map"),18,.97,.86,.65)
    Font(Text(mapCard,"GameFontHighlightSmall",15,-44,644,"20-player Mythic assignment map"),13,.82,.70,.49)
    Font(Text(mapCard,"GameFontHighlightSmall",15,-68,655,
        "Raid leaders and assistants assign spots and share the plan. Everyone else sees the shared map with their own spot highlighted."),13,.78,.72,.61)
    Font(Text(mapCard,"GameFontHighlightSmall",15,-100,655,
        "Use /ne sszorak to open the map directly."),13,.78,.72,.61)
    if Autosplit.SszorakStatus then
        local check = CreateFrame("CheckButton",nil,mapCard,"UICheckButtonTemplate")
        check:SetPoint("TOPLEFT",10,-132); check:SetSize(29,29)
        window.sszorakEnabled = check
        Font(Text(mapCard,"GameFontHighlight",44,-140,200,"Enable Sszorak Map"),14,.93,.87,.76)
        check:SetScript("OnClick",function(self)
            Autosplit.SetSszorakEnabled(self:GetChecked())
            RefreshRaidTools()
        end)
        window.sszorakOpen = Button(mapCard,"Open Map",242,-133,118,Autosplit.OpenSszorakMap)
    end

    local twinCard=CreateFrame("Frame",nil,tools,"BackdropTemplate")
    twinCard:SetPoint("TOPLEFT",18,-272); twinCard:SetPoint("TOPRIGHT",-18,-272); twinCard:SetHeight(182)
    Surface(twinCard,.11,.091,.063)
    Font(Text(twinCard,"GameFontNormalLarge",15,-13,415,"Twin Fangs Map"),18,.97,.86,.65)
    Font(Text(twinCard,"GameFontHighlightSmall",15,-44,644,"Five-circle raid assignment map"),13,.82,.70,.49)
    Font(Text(twinCard,"GameFontHighlightSmall",15,-68,655,
        "Raid leaders and assistants can assign players, move the circles, and share the layout."),13,.78,.72,.61)
    Font(Text(twinCard,"GameFontHighlightSmall",15,-100,655,
        "Use /ne twinfangs to open the map directly."),13,.78,.72,.61)
    if Autosplit.TwinFangsStatus then
        local check=CreateFrame("CheckButton",nil,twinCard,"UICheckButtonTemplate")
        check:SetPoint("TOPLEFT",10,-132); check:SetSize(29,29)
        window.twinFangsEnabled=check
        Font(Text(twinCard,"GameFontHighlight",44,-140,200,"Enable Twin Fangs Map"),14,.93,.87,.76)
        check:SetScript("OnClick",function(self)
            Autosplit.SetTwinFangsEnabled(self:GetChecked())
            RefreshRaidTools()
        end)
        window.twinFangsOpen=Button(twinCard,"Open Map",242,-133,118,Autosplit.OpenTwinFangsMap)
    end

    Font(Text(panel,"GameFontNormalLarge",18,-12,415,"Autosplit"),20,.98,.88,.70)
    Text(panel, "GameFontNormalLarge", 20, -42, 440, "Your bags")
    Text(panel, "GameFontHighlightSmall", 20, -68, 455, "Click an item to give it away. Ctrl-click a stack to split it.")

    local bagScroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    bagScroll:SetPoint("TOPLEFT", 18, -95)
    bagScroll:SetSize(454, 490)
    window.bagContent = CreateFrame("Frame", nil, bagScroll)
    window.bagContent:SetSize(448, 490)
    bagScroll:SetScrollChild(window.bagContent)
    window.bagButtons, window.bagLabels, window.rosterLabels = {}, {}, {}

    Text(panel, "GameFontNormalLarge", 520, -42, 320, "Raid giveaway")
    window.state = Text(panel, "GameFontHighlight", 520, -70, 320)
    window.selection = CreateFrame("Button", nil, panel)
    window.selection:SetSize(54, 54)
    window.selection:SetPoint("TOPLEFT", 520, -99)
    window.selection:SetNormalTexture("Interface\\Buttons\\UI-Quickslot2")
    window.selection:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    window.selection.icon = window.selection:CreateTexture(nil, "ARTWORK")
    window.selection.icon:SetPoint("TOPLEFT", 5, -5)
    window.selection.icon:SetPoint("BOTTOMRIGHT", -5, 5)
    window.selection:SetScript("OnReceiveDrag", function() giveaway:SelectCursor() end)
    window.selection:SetScript("OnClick", function() giveaway:SelectCursor() end)
    window.selection:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if giveaway.db.item then GameTooltip:SetHyperlink(giveaway.db.item.link or ("item:" .. giveaway.db.item.itemID))
        else GameTooltip:AddLine("Drop an inventory item to select it") end
        GameTooltip:Show()
    end)
    window.selection:SetScript("OnLeave", function() GameTooltip:Hide() end)
    window.itemName = Text(panel, "GameFontNormal", 587, -101, 245)
    window.itemName:SetHeight(22)
    window.itemName:SetWordWrap(false)
    Text(panel, "GameFontHighlightSmall", 587, -134, 70, "Quantity:")
    window.quantity = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    window.quantity:SetSize(74, 24)
    window.quantity:SetPoint("TOPLEFT", 658, -126)
    window.quantity:SetAutoFocus(false)
    window.quantity:SetMaxLetters(7)
    window.quantity:SetScript("OnTextChanged", function(self)
        if not window.syncingQuantity then giveaway:SetQuantity(self:GetText()) end
    end)
    window.quantity:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    window.quantity:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        self:SetText(tostring(giveaway.db.quantity))
    end)
    window.stock = Text(panel, "GameFontHighlightSmall", 520, -167, 320)
    window.toggle = Button(panel, "Pause giveaway", 520, -194, 166, function() giveaway:ToggleEnabled() end)
    window.clear = Button(panel, "Clear item", 696, -194, 134, function() giveaway:Select(nil) end)
    local details = Text(panel, "GameFontHighlightSmall", 520, -236, 310,
        "When a raid member opens trade, the selected quantity is added automatically. Finish with WoW's Trade button.\n\nEach person gets one giveaway tonight, even after a reload or item change.")
    details:SetHeight(92)
    details:SetJustifyV("TOP")
    window.listMode = "remaining"
    window.remainingTab = Button(panel, "Remaining players", 520, -332, 150, function() SelectList("remaining") end)
    window.attemptsTab = Button(panel, "Unconfirmed", 730, -332, 100, function() SelectList("unconfirmed") end)
    window.rosterTitle = Text(panel, "GameFontNormal", 520, -371, 310)
    local rosterScroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    rosterScroll:SetPoint("TOPLEFT", 520, -395)
    rosterScroll:SetSize(292, 108)
    window.rosterScroll = rosterScroll
    window.rosterContent = CreateFrame("Frame", nil, rosterScroll)
    window.rosterContent:SetSize(290, 108)
    rosterScroll:SetScrollChild(window.rosterContent)
    window.remainingEmpty = Text(window.rosterContent, "GameFontDisableSmall", 0, -4, 290)
    window.historyScroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    window.historyScroll:SetPoint("TOPLEFT", 520, -395)
    window.historyScroll:SetSize(292, 108)
    window.historyContent = CreateFrame("Frame", nil, window.historyScroll)
    window.historyContent:SetSize(290, 108)
    window.historyScroll:SetScrollChild(window.historyContent)
    window.historyRows = {}
    window.historyEmpty = Text(window.historyContent, "GameFontDisableSmall", 0, -4, 290, "No unconfirmed trades tonight.")
    window.status = Text(panel, "GameFontHighlightSmall", 520, -520, 310)
    window.status:SetHeight(64)
    window.status:SetJustifyV("TOP")
    window.night = Text(panel, "GameFontDisableSmall", 20, -610, 805)
    SelectSection("autosplit")
    window:SetScript("OnShow", function()
        local w,h = UIParent:GetWidth(),UIParent:GetHeight()
        if type(w) == "number" and type(h) == "number" and w > 320 and h > 240 then
            window:SetScale(math.min(1,(w-24)/WINDOW_WIDTH,(h-24)/WINDOW_HEIGHT))
        end
        RefreshSection()
    end)
end

function Autosplit.ToggleWindow()
    CreateWindow()
    window:SetShown(not window:IsShown())
end

PositionMinimap = function()
    local angle = math.rad(giveaway.db.minimapAngle or DEFAULT_MINIMAP_ANGLE)
    local radius = Minimap:GetWidth() / 2 + 8
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function CreateMinimap()
    if minimapButton or not Minimap then return end
    giveaway:Initialize()
    minimapButton = CreateFrame("Button", "AutosplitMinimapButton", Minimap)
    minimapButton:SetSize(32, 32)
    minimapButton:SetFrameStrata("MEDIUM")
    minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 10)
    minimapButton:SetNormalTexture(ICON)
    minimapButton:SetPushedTexture(ICON)
    minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    minimapButton:RegisterForDrag("LeftButton")
    minimapButton:SetScript("OnClick", function()
        CreateWindow()
        if window:IsShown() and window.section == "general" then
            window:Hide()
        else
            SelectSection("general")
            window:Show()
        end
    end)
    minimapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("NE Tools", 0.35, 0.84, 1)
        GameTooltip:AddLine("Click: open General\nDrag: move around minimap\n/netools: open menu", 1, 1, 1)
        GameTooltip:Show()
    end)
    minimapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    minimapButton:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            local centerX, centerY = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            giveaway.db.minimapAngle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX))
            PositionMinimap()
        end)
    end)
    minimapButton:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    PositionMinimap()
    minimapButton:SetShown(not giveaway.db.minimapHidden)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
local settingsCategory
local function RegisterSettings()
    if settingsCategory or not Settings or not Settings.RegisterCanvasLayoutCategory
        or not Settings.RegisterAddOnCategory then return end
    local panel=CreateFrame("Frame","NEToolsSettingsPanel")
    local title=panel:CreateFontString(nil,"ARTWORK","GameFontNormalLarge")
    title:SetPoint("TOPLEFT",24,-26)
    title:SetText("NE Tools")
    local description=panel:CreateFontString(nil,"ARTWORK","GameFontHighlight")
    description:SetPoint("TOPLEFT",title,"BOTTOMLEFT",0,-12)
    description:SetText("Open NE Tools to manage settings, item splitting and raid maps.")
    local function launchButton(label,x,section)
        local launch=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
        launch:SetSize(152,28)
        launch:SetPoint("TOPLEFT",description,"BOTTOMLEFT",x,-22)
        launch:SetText(label)
        launch:SetScript("OnClick",function()
            if SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel) end
            CreateWindow()
            SelectSection(section)
            window:Show()
        end)
        return launch
    end
    panel.openGeneral=launchButton("Open NE Tools",0,"general")
    panel.openRaid=launchButton("Open Raid Tools",166,"raid")
    settingsCategory=Settings.RegisterCanvasLayoutCategory(panel,"NE Tools")
    Settings.RegisterAddOnCategory(settingsCategory)
end
events:SetScript("OnEvent", function()
    RegisterSettings()
    CreateMinimap()
end)
