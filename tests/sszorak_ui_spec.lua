-- Tests actual map entry, controls, roster changes and raid wire handshake.
local frames, timers, sent, chat = {}, {}, {}, {}
local Frame = {}
Frame.__index = function(_, k) return Frame[k] or function() end end
function Frame:SetScript(k, v) self.scripts[k] = v end
function Frame:Fire(k, ...) if self.scripts[k] then return self.scripts[k](self, ...) end end
function Frame:RegisterEvent(k) self.events[k] = true end
function Frame:SetText(v) self.text = v end
function Frame:GetText() return self.text end
function Frame:SetChecked(v) self.checked=v end
function Frame:GetChecked() return self.checked end
function Frame:SetEnabled(v) self.enabled = v end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false; self:Fire("OnHide") end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() local parent = rawget(self,"parent"); return self.shown and (not parent or parent:IsVisible()) end
function Frame:SetWidth(v) self.w = v end
function Frame:SetPoint(...) self.point = {...} end
function Frame:SetSize(w,h) self.w, self.h = w,h end
function Frame:SetHeight(v) self.h = v end
function Frame:GetFrameLevel() return 10 end
function Frame:GetSize() return self.w, self.h end
function Frame:GetWidth() return rawget(self,'w') or 200 end
function Frame:GetHeight() return rawget(self,'h') or 200 end
function Frame:GetLeft() return 100 end
function Frame:GetTop() return 800 end
function Frame:SetScale(s) self.scale = s end
function Frame:GetScale() return self.scale end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:SetFont(_,size) self.fontSize = size end
function Frame:SetVerticalScroll(v) self.scroll = v end
function Frame:SetScrollChild(c) self.child=c end
function Frame:GetScrollChild() return self.child end
function Frame:GetVerticalScroll() return rawget(self,'scroll') or 0 end
function Frame:GetEffectiveScale() return self.scale end
function Frame:GetCenter() return 500, 400 end
function Frame:SetVertexColor(r,g,b) self.rgb = {r,g,b} end
local function make(kind, name, parent)
    local f = setmetatable({kind=kind,parent=parent,scripts={},events={},shown=true,scale=1}, Frame)
    frames[#frames+1] = f
    if name then _G[name] = f end
    return f
end
function Frame:CreateTexture() return make("Texture", nil, self) end
function Frame:CreateFontString() return make("FontString", nil, self) end
function CreateFrame(kind, name, parent, template)
    local f = make(kind, name, parent)
    f.template = template or false
    if template == "BasicFrameTemplateWithInset" then f.TitleText = f:CreateFontString(); f.CloseButton = make("Button", nil, f) end
    return f
end
UIParent = make("Root")
UIParent:SetSize(1600,900)
GameTooltip = make("Tooltip")
local popup
StaticPopupDialogs = {}
function StaticPopup_Show(id,name,_,data) popup = {id=id,name=name,data=data} end
function StaticPopup_Hide(id) if popup and popup.id == id then popup = nil end end
UISpecialFrames = {}
tinsert = table.insert
DEFAULT_CHAT_FRAME = {AddMessage = function(_, text) chat[#chat+1] = text end}
RAID_CLASS_COLORS = {MAGE = {r=.3,g=.7,b=1}, HUNTER={r=.6,g=.9,b=.4}}
Enum = {RegisterAddonMessagePrefixResult = {Success=0, DuplicatePrefix=1},SendAddonMessageResult={Success=0}}
C_ChatInfo = {RegisterAddonMessagePrefix=function(p) assert(p=="NET_SSZ1"); return 0 end,
    SendAddonMessage=function(p,m,c) sent[#sent+1] = {p,m,c}; return 0 end}
C_Timer = {After=function(_, f) timers[#timers+1] = f end}
local guidA, guidB = "Player-1234-00000001", "Player-1235-00000002"
local rows = {{guidA,"Leader","OtherRealm","HUNTER"},{guidB,"Member","HomeRealm","MAGE"}}
local raid, leader, self, combat, secret, assistant, unavailable = true, guidA, guidA, false, {}, nil, nil
function IsInRaid() return raid end
function GetNumGroupMembers() return #rows end
function GetNormalizedRealmName() return "HomeRealm" end
function GetTime() return 10 end
function InCombatLockdown() return combat end
function issecretvalue(v) return v == secret end
function UnitIsGroupLeader(u) if u == "player" then return leader == self end; local i=tonumber(u:match("%d+")); return i and rows[i] and rows[i][1]==leader or false end
function UnitIsGroupAssistant(u) if u == "player" then return assistant == self end; local i=tonumber(u:match("%d+")); return i and rows[i] and rows[i][1]==assistant or false end
local function unit(u) return rows[tonumber(u:match("%d+"))] end
function UnitGUID(u) if u == "player" then return self end; local g=unit(u)[1]; if g~=unavailable then return g end end
function UnitFullName(u) local r=unit(u); return r[2],r[3] end
function GetRaidRosterInfo(i)
    local r=rows[i]
    return r[2].."-"..r[3], r[1]==leader and 2 or (r[1]==assistant and 1 or 0), 1, 90, nil, r[4]
end
local cursorX, cursorY = 568, 511
function GetCursorPosition() return cursorX, cursorY end
local function eq(a,b) if a~=b then error(tostring(a).." ~= "..tostring(b),2) end end
local function find(text, kind)
    for _, f in ipairs(frames) do if f.kind == kind and (not text or text==f.text) then return f end end
    error("Missing "..tostring(text))
end
local addon = {}
assert(loadfile("SszorakModel.lua"))("Autosplit", addon)
assert(loadfile("SszorakMap.lua"))("Autosplit", addon)
local e = frames[#frames]
e:Fire("OnEvent","PLAYER_LOGIN")
eq(addon.SszorakStatus(),false)
addon.OpenSszorakMap()
eq(NEToolsSszorakWindow,nil)
addon.SetSszorakEnabled(true)
local window = NEToolsSszorakWindow
eq(window:IsShown(),true)
eq(window.template,false)
eq(window.scale,.60)
eq(window.h,535)
eq(find("Name size","FontString").text,"Name size")
assert(find("13 pt","FontString"))
local edit = find("Edit","Button")
local slider = find(nil,"Slider")
for _,f in ipairs(frames) do
    assert(f.kind~="Button" or f.text~="Compact","Compact must not be a separate control")
end
local panel = NEToolsSszorakRoster
eq(panel:IsShown(),true)
local toggle = NEToolsSszorakRosterToggle
eq(toggle:IsShown(),true)
local close = NEToolsSszorakClose
eq(close.point[1],"TOPRIGHT")
eq(close.point[4],-2)
eq(close.point[5],-2)
eq(panel.point[3],"TOPRIGHT")
eq(panel.point[4],0)
toggle:Fire("OnClick"); eq(panel:IsShown(),false)
toggle:Fire("OnClick"); eq(panel:IsShown(),true)
slider:Fire("OnValueChanged",35)
eq(math.floor(window.w * window.scale + .5),169)
slider:Fire("OnValueChanged",60)
eq(window.scale,.60)
local save = find("Save Layout","Button")
local share = find("Share / Update","Button")
eq(share.enabled,false)
eq(save.enabled,true)
edit:Fire("OnClick")
eq(share.enabled,true)
eq(edit.text,"Done Editing")
local empty20 = find(20,"FontString").parent
eq(empty20:IsShown(),true)
local empty1 = find(1,"FontString").parent
eq(empty1:IsShown(),false)
for i=3,20 do rows[i] = {("Player-1234-%08X"):format(i),"Player"..i,"HomeRealm","MAGE"} end
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(empty20:IsShown(),true)
local sync=find("Sync Roster","Button")
sync:Fire("OnClick")
eq(empty20:IsShown(),false)
eq(share.enabled,true)
rows[21] = {"Player-1234-00000015","Extra","HomeRealm","MAGE"}
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(share.enabled,false)
eq(save.enabled,false)
share:Fire("OnClick")
eq(#sent,0)
eq(empty20:IsShown(),false)
for i=21,3,-1 do rows[i]=nil end
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(empty20:IsShown(),false)
local verify=find("Verify","Button")
eq(verify.enabled,true)
verify:Fire("OnClick")
eq(empty20:IsShown(),true)
edit:Fire("OnClick")
local function rosterButton(guid)
    for _,f in ipairs(frames) do
        if f.kind == "Button" and f.scripts.OnDragStart and type(f.row)=="table" and f.row.guid==guid
            and f.parent.parent.kind == "ScrollFrame" then return f end
    end
    error("missing roster button")
end
local function dropAt(guid, slot)
    local target = addon.SszorakModel.DefaultSpot(slot)
    local x,y = addon.SszorakModel.CanvasPoint(target.x,target.y)
    cursorX = 100 + x
    cursorY = 800 - y
    local b = rosterButton(guid)
    b:Fire("OnDragStart"); b:Fire("OnDragStop")
end
local function flush()
    while #timers > 0 do table.remove(timers,1)() end
end
local function saveNamed(name)
    save:Fire("OnClick")
    eq(NEToolsSszorakSave:IsShown(),true)
    eq(NEToolsSszorakSave.parent,UIParent)
    eq(NEToolsSszorakLayoutName.point[3],-69)
    NEToolsSszorakLayoutName:SetText(name)
    NEToolsSszorakLayoutName:Fire("OnEnterPressed")
    eq(NEToolsSszorakSave:IsShown(),false)
    flush()
end
dropAt(guidA,2)
saveNamed("First team")
local point = AutosplitCharDB.sszorak.layout[guidA]
eq(point.slot,2); eq(point.x,528); eq(point.y,831)
eq(AutosplitCharDB.sszorak.layout[guidB].slot,1)
cursorX,cursorY=5,5
local outside=rosterButton(guidA)
outside:Fire("OnDragStart"); outside:Fire("OnDragStop")
saveNamed("First team")
eq(AutosplitCharDB.sszorak.layout[guidA].slot,2)
dropAt(guidA,1)
slider:Fire("OnMouseDown")
slider:Fire("OnValueChanged",105)
eq(AutosplitCharDB.sszorak.size,105)
eq(window.scale,.60)
slider:Fire("OnMouseUp")
eq(window.scale,1.05)
local nameSlider
for _, f in ipairs(frames) do if f.kind=="Slider" and f~=slider then nameSlider=f;break end end
assert(nameSlider)
nameSlider:Fire("OnValueChanged",19)
eq(AutosplitCharDB.sszorak.nameSize,19)
eq(rosterButton(guidA).name.fontSize,19)
find("Unlock","Button"):Fire("OnClick")
eq(AutosplitCharDB.sszorak.unlocked,true)
local grip
for _, f in ipairs(frames) do if f.kind=="Frame" and f.parent==window and f.scripts.OnDragStart and f:IsShown() then grip=f end end
grip:Fire("OnDragStart");grip:Fire("OnDragStop")
assert(AutosplitCharDB.sszorak.x and AutosplitCharDB.sszorak.y)
local namedPackets=sent
sent={}
share:Fire("OnClick")
while #timers > 0 do table.remove(timers,1)() end
assert(#sent>=3)
for _, p in ipairs(sent) do eq(p[1],"NET_SSZ1");eq(p[3],"RAID") end
addon.SetSszorakEnabled(false)
self=guidB
AutosplitCharDB.sszorak.layouts={}
for _, p in ipairs(sent) do e:Fire("OnEvent","CHAT_MSG_ADDON",p[1],p[2],p[3],"Leader-WrongRealm") end
local _, shared=addon.SszorakStatus();eq(shared,false)
for i=1,#sent-1 do local p=sent[i];e:Fire("OnEvent","CHAT_MSG_ADDON",p[1],p[2],p[3],"Leader-OtherRealm") end
_,shared=addon.SszorakStatus();eq(shared,false)
local p=sent[#sent]
e:Fire("OnEvent","CHAT_MSG_ADDON",p[1],p[2],p[3],"Leader-OtherRealm")
_,shared=addon.SszorakStatus();eq(shared,true)
addon.OpenSszorakMap()
eq(window:IsShown(),true)
eq(share:IsShown(),false)
eq(toggle:IsShown(),true)
eq(panel:IsShown(),false)
assert(find("2/20 assigned  |  Your spot: 2","FontString"))
eq(verify:IsShown(),false)
eq(rosterButton(guidA).alpha,.70)
eq(rosterButton(guidB).alpha,1)
local function mapMarker(guid)
    for _,f in ipairs(frames) do
        if f.kind=="Button" and type(f.row)=="table" and f.row.guid==guid and f~=rosterButton(guid) then return f end
    end
    error("missing map marker")
end
eq(mapMarker(guidA).alpha,.70)
eq(mapMarker(guidB).alpha,1)
local mapMarkerParent = mapMarker(guidA).parent
local dim
for _, f in ipairs(frames) do if f.kind=="Slider" and f.settingKey=="dimPercent" then dim=f end end
assert(dim)
dim:Fire("OnValueChanged",0)
eq(mapMarker(guidA).alpha,1)
dim:Fire("OnValueChanged",100)
eq(mapMarker(guidA).alpha,0)
eq(mapMarker(guidB).alpha,1)
dim:Fire("OnValueChanged",30)
eq(mapMarker(guidA).alpha,.70)
slider:Fire("OnValueChanged",35)
eq(mapMarker(guidA).name:IsShown(),true)
eq(mapMarker(guidB).name:IsShown(),true)
eq(mapMarker(guidA).name.text,"Lead")
eq(mapMarker(guidB).name.text,"Memb")
eq(mapMarker(guidA).alpha,.70)
eq(mapMarker(guidB).alpha,1)
eq(rosterButton(guidB).parent.parent:IsShown(),false)
toggle:Fire("OnClick")
eq(panel:IsShown(),true)
eq(find("Map Settings","FontString").parent,panel)
slider:Fire("OnMouseDown")
slider:Fire("OnValueChanged",100)
eq(math.floor(window.w * window.scale + .5),169)
slider:Fire("OnMouseUp")
eq(window.scale,1.0)
eq(mapMarker(guidA).name.text,"Leader")
toggle:Fire("OnClick")
eq(mapMarker(guidA).dot.rgb[1],.6)
eq(mapMarker(guidB).dot.rgb[1],.3)
toggle:Fire("OnClick")
eq(panel:IsShown(),true)
eq(find("Map Settings","FontString").parent,panel)
eq(rosterButton(guidB).parent.parent:IsShown(),false)
eq(share:IsShown(),false)
for _, row in ipairs(namedPackets) do
    e:Fire("OnEvent","CHAT_MSG_ADDON",row[1],row[2],row[3],"Leader-OtherRealm")
end
eq(AutosplitCharDB.sszorak.layouts[guidA..":first team"].name,"First team")
eq(AutosplitCharDB.sszorak.layouts[guidA..":first team"].members[guidB].name,"Member-HomeRealm")
find("Load Layout","Button"):Fire("OnClick")
eq(NEToolsSszorakLoad:IsShown(),true)
find("First team  (Leader)","Button"):Fire("OnClick")
eq(NEToolsSszorakLoad:IsShown(),false)
eq(mapMarker(guidB).number.text,1)
for _, row in ipairs(sent) do
    e:Fire("OnEvent","CHAT_MSG_ADDON",row[1],row[2],row[3],"Leader-OtherRealm")
end
eq(mapMarker(guidB).number.text,2)
nameSlider:Fire("OnValueChanged",17)
eq(AutosplitCharDB.sszorak.nameSize,17)
toggle:Fire("OnClick")
eq(panel:IsShown(),false)
eq(mapMarker(guidB).name.text,"Member")
slider:Fire("OnValueChanged",60)
eq(mapMarker(guidB).name.text,"Membe")
eq(rosterButton(guidB).name.text,"Member")
slider:Fire("OnValueChanged",105)
eq(mapMarker(guidB).name.text,"Member")
e:Fire("OnEvent","CHAT_MSG_ADDON",secret,p[2],p[3],secret)
assistant=guidB
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
addon.SetSszorakEnabled(true)
eq(share.enabled,false)
eq(save.enabled,true)
edit:Fire("OnClick")
eq(share.enabled,true)
eq(rosterButton(guidA).alpha,1)
eq(rosterButton(guidB).alpha,1)
dropAt(guidB,5)
saveNamed("First team")
eq(AutosplitCharDB.sszorak.layout[guidB].slot,5)
local layout = {}
layout[guidA]=addon.SszorakModel.DefaultSpot(6)
layout[guidB]=addon.SszorakModel.DefaultSpot(7)
for _,packet in ipairs(assert(addon.SszorakModel.Encode(layout,123))) do
    e:Fire("OnEvent","CHAT_MSG_ADDON","NET_SSZ1",packet,"RAID","Leader-OtherRealm")
end
saveNamed("First team")
eq(AutosplitCharDB.sszorak.layout[guidA].slot,6)
eq(AutosplitCharDB.sszorak.layout[guidB].slot,5)
local start=#sent
share:Fire("OnClick")
while #timers>0 do table.remove(timers,1)() end
assert(#sent>start)
self=guidA
for i=start+1,#sent do
    local row=sent[i]
    e:Fire("OnEvent","CHAT_MSG_ADDON",row[1],row[2],row[3],"Member-HomeRealm")
end
assert(find("Layout updated by Member. Your unsent moves are kept.","FontString"))
edit:Fire("OnClick")
slider:Fire("OnValueChanged",35)
eq(math.floor(window.w * window.scale + .5),169)
eq(share.enabled,false)
eq(rosterButton(guidA).alpha,1)
eq(rosterButton(guidB).alpha,.70)
slider:Fire("OnValueChanged",105)
eq(window.scale,1.05)
eq(share.enabled,false)
eq(rosterButton(guidB).alpha,.70)
edit:Fire("OnClick")
eq(share.enabled,true)
self=guidB
assistant=nil
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(share:IsShown(),false)
eq(toggle:IsShown(),true)
eq(panel:IsShown(),false)
start=#sent
share:Fire("OnClick")
eq(#sent,start)
raid=false;e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
_,shared=addon.SszorakStatus();eq(shared,true)


-- A saved plan retains absent names until the leader presses Verify.
raid=true; self=guidA; rows[2]={"Player-1235-00000090","Replacement","HomeRealm","MAGE"}
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
addon.SetSszorakEnabled(true)
find("Load Layout","Button"):Fire("OnClick")
find("First team  (Leader)","Button"):Fire("OnClick")
eq(empty1:IsShown(),false)
eq(mapMarker(guidB).row.name,"Member-HomeRealm")
eq(mapMarker(guidB).dot.rgb[1],.3)
eq(mapMarker(guidA).number.text,2)
eq(rosterButton(rows[2][1]).number.text,"--")
local packetsBeforeVerify = #sent
local namedPlan = AutosplitCharDB.sszorak.layouts[guidA..":first team"]
unavailable = rows[2][1]
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(verify.enabled,false)
verify:Fire("OnClick")
eq(empty1:IsShown(),false)
unavailable = nil
combat = true
e:Fire("OnEvent","PLAYER_REGEN_DISABLED")
eq(verify.enabled,false)
verify:Fire("OnClick")
eq(empty1:IsShown(),false)
combat = false
e:Fire("OnEvent","PLAYER_REGEN_ENABLED")
eq(verify.enabled,true)
verify:Fire("OnClick")
eq(empty1:IsShown(),true)
eq(mapMarker(guidA).number.text,2)
eq(rosterButton(rows[2][1]).number.text,"--")
eq(AutosplitCharDB.sszorak.layout[guidB],nil)
assert(namedPlan.spots[guidB], "Verify must not rewrite the named save")
eq(#sent,packetsBeforeVerify)
edit:Fire("OnClick")
find("Sync Roster","Button"):Fire("OnClick")
eq(empty1:IsShown(),false)
eq(mapMarker(guidA).number.text,2)
eq(mapMarker(rows[2][1]).number.text,1)
save:Fire("OnClick")
NEToolsSszorakLayoutName:SetText("  ")
NEToolsSszorakLayoutName:Fire("OnEnterPressed")
eq(NEToolsSszorakSave:IsShown(),true)

-- A different raid session and an incomplete roster must not erase the current plan.
raid=false; e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
local beforeRaidChange = AutosplitCharDB.sszorak.layout
raid=true; unavailable=rows[2][1]
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
addon.SetSszorakEnabled(true)
eq(mapMarker(guidA).alpha,1)
eq(mapMarker(rows[2][1]).number.text,1)
eq(AutosplitCharDB.sszorak.layout,beforeRaidChange)
eq(share.enabled,false)
local shortPanel = panel.h
local beforeLocalSave=#sent
eq(save.enabled,true)
saveNamed("Partial roster")
eq(#sent,beforeLocalSave)
eq(AutosplitCharDB.sszorak.layouts["local:partial roster"].name,"Partial roster")
eq(find("Load Layout","Button").point[1],"TOPLEFT")
eq(find("Load Layout","Button").point[3],-219)
unavailable=nil
for i=3,20 do rows[i] = {("Player-1234-%08X"):format(i),"Player"..i,"HomeRealm","MAGE"} end
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(rosterButton(rows[20][1]).number.text,"--")
assert(panel.h > shortPanel,"Roster grows only when it needs rows")
for i=20,3,-1 do rows[i]=nil end
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
assert(panel.h < 430,"Roster footer follows the last row")

NEToolsSszorakSave:Hide()
local layouts = AutosplitCharDB.sszorak.layouts
local function deleteFor(key)
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.text == "X" and f.layoutKey == key and f:IsVisible() then
            eq(f.point[1],"LEFT")
            eq(f.point[2].layoutKey,key)
            eq(f.point[3],"RIGHT")
            return f
        end
    end
end
local localKey, sharedKey = "local:first team", guidA..":first team"
find("Load Layout","Button"):Fire("OnClick")
local delete = assert(deleteFor(localKey))
delete:Fire("OnClick")
eq(popup.name,"First team")
assert(layouts[localKey], "X must ask before deleting")
local canceled = popup
StaticPopup_Hide(canceled.id)
assert(layouts[localKey], "Cancel preserves the saved layout")
-- If the saved entry is refreshed while the dialog is open, do not delete its replacement.
delete:Fire("OnClick")
local stale = popup
local original = layouts[localKey]
layouts[localKey] = {name=original.name, spots=original.spots}
StaticPopupDialogs[stale.id].OnAccept(nil,stale.data)
assert(layouts[localKey], "Stale confirmation must not remove a newer copy")
local liveLayout, packetCount = AutosplitCharDB.sszorak.layout, #sent
delete:Fire("OnClick")
local confirmed = popup
StaticPopupDialogs[confirmed.id].OnAccept(nil,confirmed.data)
eq(layouts[localKey],nil)
assert(layouts[sharedKey], "Same-named shared layout is a separate row")
assert(layouts["local:partial roster"], "Other entries are untouched")
eq(AutosplitCharDB.sszorak.layout,liveLayout)
eq(#sent,packetCount)
eq(deleteFor(localKey),nil)
-- A regular raid member has the same local delete control for their copy.
self = guidB
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
if not panel:IsShown() then toggle:Fire("OnClick") end
find("Load Layout","Button"):Fire("OnClick")
assert(deleteFor(sharedKey)):Fire("OnClick")
confirmed = popup
StaticPopupDialogs[confirmed.id].OnAccept(nil,confirmed.data)
eq(layouts[sharedKey],nil)
eq(#sent,packetCount)
self = guidA
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
NEToolsSszorakLoad:Hide()
-- A verification that clears every assignment remains empty after a reload.
local departed, legacy, unknown = "Player-999-000005AA","Player-999-000005BB","Player-999-000005CC"
layouts["local:all departed"] = {name="All departed",
    spots={[departed]=addon.SszorakModel.DefaultSpot(1),[legacy]=addon.SszorakModel.DefaultSpot(2),
        [unknown]=addon.SszorakModel.DefaultSpot(3)},
    members={[departed]={name="Dormant-OtherRealm",class="HUNTER"}}}
AutosplitCharDB.sszorak.members = {}
function GetPlayerInfoByGUID(guid)
    if guid==legacy then return "Mage","MAGE","Human","Human",2,"Legacy","HomeRealm" end
end
raid=false
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
if not panel:IsShown() then toggle:Fire("OnClick") end
find("Load Layout","Button"):Fire("OnClick")
find("All departed","Button"):Fire("OnClick")
eq(empty1:IsShown(),false)
local function assertSavedToken(guid, slot, name, classRed)
    for _, f in ipairs(frames) do
        if f.kind=="Button" and f.parent==mapMarkerParent and type(f.row)=="table" and f.row.guid==guid then
            eq(f.number.text,slot)
            eq(f.row.name,name)
            eq(f.dot.rgb[1],classRed)
            return
        end
    end
    error("Missing saved token: "..name)
end
assertSavedToken(departed,1,"Dormant-OtherRealm",.6)
assertSavedToken(legacy,2,"Legacy-HomeRealm",.3)
assertSavedToken(unknown,3,"Unknown player",.52)
eq(layouts["local:all departed"].members[legacy].name,"Legacy-HomeRealm")
e:Fire("OnEvent","PLAYER_LOGIN")
e:Fire("OnEvent","PLAYER_ENTERING_WORLD")
assertSavedToken(departed,1,"Dormant-OtherRealm",.6)
assertSavedToken(legacy,2,"Legacy-HomeRealm",.3)
raid=true
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
assertSavedToken(departed,1,"Dormant-OtherRealm",.6)
verify:Fire("OnClick")
eq(empty1:IsShown(),true)
eq(next(AutosplitCharDB.sszorak.layout),nil)
e:Fire("OnEvent","PLAYER_LOGIN")
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(empty1:IsShown(),true)
eq(next(AutosplitCharDB.sszorak.layout),nil)
assert(layouts["local:all departed"].spots[departed])
assert(not AutosplitCharDB.sszorak.dismissed)
window:Hide()
e:Fire("OnEvent","PLAYER_ENTERING_WORLD")
eq(window:IsShown(),true)
eq(#UISpecialFrames,0)
NEToolsSszorakClose:Fire("OnClick")
eq(AutosplitCharDB.sszorak.dismissed,true)
e:Fire("OnEvent","PLAYER_ENTERING_WORLD")
e:Fire("OnEvent","PLAYER_LOGIN")
eq(window:IsShown(),false)
addon.OpenSszorakMap()
eq(window:IsShown(),true)
eq(AutosplitCharDB.sszorak.dismissed,nil)
window:Hide()
e:Fire("OnEvent","PLAYER_LOGIN")
eq(window:IsShown(),true)
addon.SetSszorakEnabled(false)
e:Fire("OnEvent","PLAYER_ENTERING_WORLD")
eq(window:IsShown(),false)
