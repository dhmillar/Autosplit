-- Tests actual map entry, controls, roster changes and raid wire handshake.
local frames, timers, sent, chat = {}, {}, {}, {}
local Frame = {}
Frame.__index = function(_, k) return Frame[k] or function() end end
function Frame:SetScript(k, v) self.scripts[k] = v end
function Frame:Fire(k, ...) if self.scripts[k] then return self.scripts[k](self, ...) end end
function Frame:RegisterEvent(k) self.events[k] = true end
function Frame:SetText(v) self.text = v end
function Frame:SetEnabled(v) self.enabled = v end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false; self:Fire("OnHide") end
function Frame:IsShown() return self.shown end
function Frame:SetPoint(...) self.point = {...} end
function Frame:SetSize(w,h) self.w, self.h = w,h end
function Frame:SetHeight(v) self.h = v end
function Frame:GetFrameLevel() return 10 end
function Frame:GetSize() return self.w, self.h end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:GetLeft() return 100 end
function Frame:GetTop() return 800 end
function Frame:SetScale(s) self.scale = s end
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
local raid, leader, self, combat, secret, assistant = true, guidA, guidA, false, {}, nil
function IsInRaid() return raid end
function GetNumGroupMembers() return #rows end
function GetNormalizedRealmName() return "HomeRealm" end
function GetTime() return 10 end
function InCombatLockdown() return combat end
function issecretvalue(v) return v == secret end
function UnitIsGroupLeader() return leader == self end
function UnitIsGroupAssistant() return assistant == self end
local function unit(u) return rows[tonumber(u:match("%d+"))] end
function UnitGUID(u) if u == "player" then return self end; return unit(u)[1] end
function UnitFullName(u) local r=unit(u); return r[2],r[3] end
function GetRaidRosterInfo(i)
    local r=rows[i]
    return r[2].."-"..r[3], r[1]==leader and 2 or (r[1]==assistant and 1 or 0), 1, 90, nil, r[4]
end
function GetCursorPosition() return 568, 511 end
local function eq(a,b) assert(a==b,tostring(a).. " ~= "..tostring(b)) end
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
eq(math.floor(window.w * window.scale + .5),174)
eq(window.h,558)
eq(find("Share / Update","Button"):IsShown(),false)
find("Expand","Button"):Fire("OnClick")
eq(window.scale,.9)
local save = find("Save Layout","Button")
local share = find("Share / Update","Button")
eq(share.enabled,true)
local empty20 = find(20,"FontString").parent
eq(empty20:IsShown(),true)
local empty1 = find(1,"FontString").parent
eq(empty1:IsShown(),false)
for i=3,20 do rows[i] = {("Player-1234-%08X"):format(i),"Player"..i,"HomeRealm","MAGE"} end
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(empty20:IsShown(),false)
eq(share.enabled,true)
rows[21] = {"Player-1234-00000015","Extra","HomeRealm","MAGE"}
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(share.enabled,false)
eq(save.enabled,false)
share:Fire("OnClick")
eq(#sent,0)
eq(empty20:IsShown(),true)
for i=21,3,-1 do rows[i]=nil end
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(empty20:IsShown(),true)
local marker
for _, f in ipairs(frames) do if f.scripts.OnDragStart and f.kind=="Button" then marker=f;break end end
assert(marker)
marker:Fire("OnDragStart"); marker:Fire("OnDragStop")
save:Fire("OnClick")
local point = AutosplitCharDB.sszorak.layout[guidA]
eq(point.x,701); eq(point.y,605)
local slider = find(nil,"Slider")
slider:Fire("OnValueChanged",105)
eq(AutosplitCharDB.sszorak.size,105)
eq(window.scale,1.05)
find("Unlock","Button"):Fire("OnClick")
eq(AutosplitCharDB.sszorak.unlocked,true)
local grip
for _, f in ipairs(frames) do if f.kind=="Frame" and f.parent==window and f.scripts.OnDragStart and f:IsShown() then grip=f end end
grip:Fire("OnDragStart");grip:Fire("OnDragStop")
assert(AutosplitCharDB.sszorak.x and AutosplitCharDB.sszorak.y)
share:Fire("OnClick")
while #timers > 0 do table.remove(timers,1)() end
assert(#sent>=3)
for _, p in ipairs(sent) do eq(p[1],"NET_SSZ1");eq(p[3],"RAID") end
addon.SetSszorakEnabled(false)
self=guidB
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
assert(find("2/20 assigned  |  Your spot: 2","FontString"))
e:Fire("OnEvent","CHAT_MSG_ADDON",secret,p[2],p[3],secret)
assistant=guidB
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
addon.SetSszorakEnabled(true)
eq(share.enabled,true)
local assistantCursorMarker
for _,f in ipairs(frames) do
    if f.kind=="Button" and f.scripts.OnDragStart and type(f.row)=="table" and f.row.guid==guidB then assistantCursorMarker=f end
end
assert(assistantCursorMarker)
assistantCursorMarker:Fire("OnDragStart"); assistantCursorMarker:Fire("OnDragStop")
save:Fire("OnClick")
eq(AutosplitCharDB.sszorak.layout[guidB].x,701)
local layout = addon.SszorakModel.Copy(AutosplitCharDB.sszorak.layout)
layout[guidA].x=433;layout[guidB].x=222
for _,packet in ipairs(assert(addon.SszorakModel.Encode(layout,123))) do
    e:Fire("OnEvent","CHAT_MSG_ADDON","NET_SSZ1",packet,"RAID","Leader-OtherRealm")
end
save:Fire("OnClick")
eq(AutosplitCharDB.sszorak.layout[guidA].x,433)
eq(AutosplitCharDB.sszorak.layout[guidB].x,701)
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
find("Compact","Button"):Fire("OnClick")
eq(math.floor(window.w * window.scale + .5),174)
eq(share:IsShown(),false)
find("Expand","Button"):Fire("OnClick")
eq(window.scale,1.05)
eq(share:IsShown(),true)
self=guidB
assistant=nil
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(share:IsShown(),false)
start=#sent
share:Fire("OnClick")
eq(#sent,start)
raid=false;e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
_,shared=addon.SszorakStatus();eq(shared,false)
