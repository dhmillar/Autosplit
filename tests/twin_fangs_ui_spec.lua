-- Tests actual map entry, controls, roster changes and raid wire handshake.
local frames, timers, sent, chat = {}, {}, {}, {}
local Frame = {}
Frame.__index = function(_, k) return Frame[k] or function() end end
function Frame:SetScript(k, v) self.scripts[k] = v end
function Frame:Fire(k, ...) if self.scripts[k] then return self.scripts[k](self, ...) end end
function Frame:RegisterEvent(k) self.events[k] = true end
function Frame:SetText(v) self.text = v end
function Frame:GetText() return self.text end
function Frame:GetParent() return rawget(self,"parent") end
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
function Frame:StartMoving() self.moving=true end
function Frame:StopMovingOrSizing() self.moving=false end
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
local shift=false
function IsShiftKeyDown() return shift end
local function eq(a,b) if a~=b then error(tostring(a).." ~= "..tostring(b),2) end end
local function find(text, kind)
    for _, f in ipairs(frames) do if f.kind == kind and (not text or text==f.text) then return f end end
    error("Missing "..tostring(text))
end
local addon = {}
assert(loadfile("SszorakModel.lua"))("Autosplit", addon)
assert(loadfile("SszorakMap.lua"))("Autosplit", addon)

local es = frames[#frames]
local registered={}
C_ChatInfo.RegisterAddonMessagePrefix=function(p) registered[p]=true; return 0 end
assert(loadfile("TwinFangsMap.lua"))("Autosplit", addon)
local e=frames[#frames]
assert(e~=es)
es:Fire("OnEvent","PLAYER_LOGIN");e:Fire("OnEvent","PLAYER_LOGIN")
assert(registered.NET_SSZ1 and registered.NET_TF1)
assert(addon.SszorakModel.Capacity==20 and addon.TwinFangsModel.Capacity==5)
for i=3,24 do rows[i]={("Player-2345-%08X"):format(i),"Player"..i,"HomeRealm","MAGE"} end
addon.OpenTwinFangsMap()
assert(NEToolsTwinFangsWindow==nil,"disabled until enabled or shared")
addon.SetTwinFangsEnabled(true)
local twin=NEToolsTwinFangsWindow
local db=AutosplitCharDB.twinFangs
assert(twin:IsShown() and db~=AutosplitCharDB.sszorak)
assert(not next(db.layout or {}),"never automatically places or clears a user’s roster")
local function descendant(f, parent)
    while f do if f==parent then return true end;f=rawget(f,"parent") end
end
local function action(label, parent)
    for _,f in ipairs(frames) do
        if f.kind=="Button" and f.text==label and f:IsVisible() and descendant(f,parent or twin) then return f end
    end
end
assert(not action("Verify"))
local edit,circles=assert(action("Edit")),assert(action("Edit Circles"))
assert(edit.enabled and circles.enabled,"24-party roster may edit five positions")
local canvas
for _,f in ipairs(frames) do
    if f.kind=="Frame" and f.parent==twin and f.w==638 and f.h==602 then canvas=f end
end
assert(canvas,"taller artwork canvas")
local mapModel=addon.TwinFangsModel
local _,top=mapModel.CanvasPoint(0,mapModel.DefaultSpot(3).y)
local _,bottom=mapModel.CanvasPoint(0,mapModel.DefaultSpot(5).y)
assert(math.abs(top-(602-bottom))<3,"original top and new bottom margins should match")
assert(math.abs(bottom-464)<1,"original spot stays on the artwork")
local function markers()
    local out={}
    for _,f in ipairs(frames) do
        if f.kind=="Frame" and f.parent==canvas and f:IsVisible() and rawget(f,"number") then
            out[#out+1]=f
        end
    end
    return out
end
eq(#markers(),5,"five visible empty circles")
for i,marker in ipairs(markers()) do
    eq(marker.alpha,1); assert(marker.w*twin:GetScale()>=24)
    assert(marker.number.fontSize*twin:GetScale()>=16)
    local rgb
    for _,f in ipairs(frames) do
        local col=rawget(f,"rgb")
        if f.kind=="Texture" and f.parent==marker and col and math.max(unpack(col))==1 then rgb=col end
    end
    assert(rgb and (i<=2 and rgb[1]==1 or i>2 and rgb[3]==1))
    local textures=0
    for _,f in ipairs(frames) do
        if f.kind=="Texture" and f.parent==marker then textures=textures+1 end
    end
    eq(textures,1,"an empty circle is a single solid fill, not a layered outline")
end
for _,f in ipairs(frames) do assert(f.text~="Drag map" and f.text~="Map locked") end
canvas:Fire("OnDragStart");eq(twin.moving,true)
canvas:Fire("OnDragStop");eq(twin.moving,false);assert(db.x and db.y)
assert(action("Lock")):Fire("OnClick")
canvas:Fire("OnDragStart");eq(twin.moving,false)
assert(action("Unlock")):Fire("OnClick")
local circleSlider
for _,f in ipairs(frames) do
    if f.kind=="Slider" and descendant(f,twin) then
        assert(rawget(f,"settingKey")~="dimPercent")
        if rawget(f,"settingKey")=="circleScale" then circleSlider=f end
    end
end
assert(circleSlider)
local beforeSize=markers()[1].w
assert(math.abs(beforeSize*twin:GetScale()-31*1.30)<.01)
circleSlider:Fire("OnValueChanged",150)
eq(db.circleScale,150)
assert(math.abs(markers()[1].w-beforeSize*1.5)<.01)
circleSlider:Fire("OnValueChanged",100)
local start=db.geometry[1]
eq(start.x,508);eq(start.y,569)
circles:Fire("OnClick")
canvas:Fire("OnDragStart");eq(twin.moving,false)
local handles={}
for _,f in ipairs(frames) do
    if f.kind=="Button" and f.parent==canvas and f.scripts.OnDragStart and f:IsVisible() then handles[#handles+1]=f end
end
eq(#handles,5)
cursorX,cursorY=100+638*.58,800-513*.68
handles[1]:Fire("OnDragStart");handles[1]:Fire("OnUpdate");handles[1]:Fire("OnDragStop")
eq(db.geometry[1].x,580);eq(db.geometry[1].y,680)
assert(not next(db.layout or {}),"moving a circle must not assign anyone")
cursorX,cursorY=-100,1500
handles[5]:Fire("OnDragStart");handles[5]:Fire("OnDragStop")
eq(db.geometry[5].x,50);eq(db.geometry[5].y,55)
combat=true;e:Fire("OnEvent","PLAYER_REGEN_DISABLED")
cursorX,cursorY=300,320
handles[1]:Fire("OnDragStart");handles[1]:Fire("OnDragStop")
eq(db.geometry[1].x,580)
combat=false;e:Fire("OnEvent","PLAYER_REGEN_ENABLED")
assert(not handles[1]:IsVisible())
edit:Fire("OnClick")
local function rosterButton(guid)
    for _,f in ipairs(frames) do
        local row=rawget(f,"row")
        if row and row.guid==guid and f:IsVisible() and descendant(f,NEToolsTwinFangsRoster) then return f end
    end
end
local raider=assert(rosterButton(rows[20][1]))
local p=db.geometry[1]
cursorX,cursorY=100+638*p.x/1000,800-513*p.y/1000
raider:Fire("OnDragStart");raider:Fire("OnDragStop")
eq(db.layout[rows[20][1]].slot,1)
local savedGuid=rows[20][1]
table.remove(rows,20)
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
assert(db.layout[savedGuid])
assert(not action("Sync Roster"),"Twin Fangs uses manual assignments only")
assert(db.layout[savedGuid],"leaving must not delete an assignment")
local count=0;for _ in pairs(db.layout) do count=count+1 end
eq(count,1)
db.dimPercent=100
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
eq(#markers(),4,"the occupied spot uses its class disk without an outline")
for _,marker in ipairs(markers()) do eq(marker.alpha,1) end
db.dimPercent=30
local assigned
for _,f in ipairs(frames) do
    if f.parent==canvas and rawget(f,"dot") and f:IsVisible() then assigned=f end
end
assert(assigned and not assigned.edge:IsShown())
assert(assigned.number.fontSize*twin:GetScale()>=14 and assigned.badge.w*twin:GetScale()>=21)
eq(assigned.name.text,"Player")
db.size=35;e:Fire("OnEvent","DISPLAY_SIZE_CHANGED")
eq(assigned.name.text,"Player");assert(assigned.name.w*twin:GetScale()>=104)
local accented="\195\137\195\178\195\184\195\167\195\159\195\182"
eq(addon.TwinFangsModel.MapLabel(accented.."name",.35,6),accented)
eq(addon.TwinFangsModel.MapLabel("Short",.35,6),"Short")
eq(addon.SszorakModel.MapLabel("Player20",.35),"Play")
db.size=60;e:Fire("OnEvent","DISPLAY_SIZE_CHANGED")
local function flush()
    while #timers>0 do table.remove(timers,1)() end
end
assert(action("Save Layout")):Fire("OnClick")
NEToolsTwinFangsLayoutName:SetText("Twin trial")
NEToolsTwinFangsLayoutName:Fire("OnEnterPressed")
flush()
local saved=assert(db.layouts["local:twin trial"])
eq(saved.geometry[1].x,580);eq(saved.spots[savedGuid].slot,1)
assert(#sent>0)
for _,packet in ipairs(sent) do eq(packet[1],"NET_TF1");eq(packet[3],"RAID");assert(#packet[2]<=244) end
local function firstGeometry()
    for _,packet in ipairs(sent) do if packet[2]:sub(1,2)=="G:" then return packet end end
end
assert(firstGeometry(),"named sharing must include geometry")
eq(AutosplitCharDB.sszorak.geometry,nil)
circles:Fire("OnClick")
cursorX,cursorY=100+638*.7,800-513*.4
handles[1]:Fire("OnDragStart");handles[1]:Fire("OnDragStop")
eq(db.geometry[1].x,700)
eq(saved.geometry[1].x,580,"saved geometry must be a snapshot")
circles:Fire("OnClick")
assert(action("Load Layout")):Fire("OnClick")
assert(action("Twin trial")):Fire("OnClick")
eq(db.geometry[1].x,580)
assert(action("Load Layout")):Fire("OnClick")
local del
for _,f in ipairs(frames) do
    if f.kind=="Button" and f.text=="X" and rawget(f,"layoutKey")=="local:twin trial" and f:IsVisible() then del=f end
end
assert(del):Fire("OnClick")
eq(popup.id,"NETOOLS_TWIN_FANGS_DELETE_LAYOUT")
StaticPopupDialogs[popup.id].OnAccept(nil,popup.data)
eq(db.layouts["local:twin trial"],nil)
eq(db.geometry[1].x,580);assert(db.layout[savedGuid])
local M=addon.TwinFangsModel
local nextGeometry=M.Geometry(db.geometry);nextGeometry[1]={x=628,y=488}
local packets=assert(M.Encode(db.layout,123,nil,nil,nextGeometry))
self=guidB
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
assert(not action("Edit Circles"),"ordinary raider cannot edit geometry")
local before=db.geometry
local function deliver(prefix,source,list)
    for _,m in ipairs(list) do e:Fire("OnEvent","CHAT_MSG_ADDON",prefix,m,"RAID",source) end
end
deliver("NET_TF1","Player3-HomeRealm",packets)
eq(db.geometry,before,"ordinary raider must not send geometry")
deliver("NET_SSZ1","Leader-OtherRealm",packets)
eq(db.geometry,before,"old map prefix must not reach Twin Fangs")
local bad={unpack(packets)}
for i,m in ipairs(bad) do if m:sub(1,2)=="G:" then bad[i]="G:123:999,999" end end
deliver("NET_TF1","Leader-OtherRealm",bad)
eq(db.geometry,before,"wrong geometry must not persist partial data")
unavailable=rows[3][1]
deliver("NET_TF1","Leader-OtherRealm",packets)
eq(db.geometry[1].x,628);eq(db.geometry[1].y,488)
unavailable=nil
assistant=guidB;e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
assert(action("Edit Circles").enabled,"assistants have the same layout permissions")
local p5x,p5y=db.geometry[5].x,db.geometry[5].y
handles[5]:Fire("OnDragStart");handles[5]:Fire("OnDragStop")
eq(db.geometry[5].x,p5x);eq(db.geometry[5].y,p5y)
shift=true;e:Fire("OnEvent","MODIFIER_STATE_CHANGED","LSHIFT",1)
assert(handles[5]:IsVisible() and not (action("Done Circles")))
handles[5]:Fire("OnDragStart")
cursorX,cursorY=100+638*.23,800-513*.77
shift=false;e:Fire("OnEvent","MODIFIER_STATE_CHANGED","LSHIFT",0)
assert(handles[5]:IsVisible(),"hold an active quick drag when Shift is released")
handles[5]:Fire("OnUpdate");handles[5]:Fire("OnDragStop")
eq(db.geometry[5].x,230);eq(db.geometry[5].y,770)
assert(not handles[5]:IsVisible())
local prior=#sent
unavailable=rows[3][1]
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
local shareButton=assert(action("Share / Update"))
assert(shareButton.enabled,"sharing should work outside Edit with an unrelated unavailable roster member")
shareButton:Fire("OnClick")
flush()
unavailable=nil
assert(#sent>prior and sent[prior+1][1]=="NET_TF1")
local received,named,identities,geometry,pending,complete
for i=prior+1,#sent do
    pending,received,named,identities,geometry=M.Receive(pending,sent[i][2],10)
    if received then complete=received end
end
assert(complete and complete[savedGuid] and complete[savedGuid].slot==1)
eq(identities[savedGuid].name,"Player20-HomeRealm")
eq(identities[savedGuid].class,"MAGE")
for i=1,5 do eq(geometry[i].x,db.geometry[i].x);eq(geometry[i].y,db.geometry[i].y) end
local actual={}
for i=prior+1,#sent do actual[#actual+1]=sent[i][2] end
self=guidA
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
db.geometry[5].x=111
deliver("NET_TF1","Member-HomeRealm",actual)
eq(db.geometry[5].x,230);eq(db.geometry[5].y,770)
eq(db.layoutMembers[savedGuid].name,"Player20-HomeRealm")
eq(db.layout[savedGuid].slot,1)
local check=assert(NEToolsTwinFangsAOECC)
assert(not NEToolsTwinFangsAOECCPossible,"only the stun filter checkbox should exist")
assert(not check:GetChecked(),"filter defaults off")
local known,now={},10
function GetTime() return now end
Enum.SpellBookSpellBank={Player=0}
C_SpellBook={IsSpellKnown=function(id,bank) assert(bank==0);return known[id]==true end}
assert(action("Edit")):Fire("OnClick")
local warlock, priest, shaman, mage, racial = rows[3],rows[5],rows[7],rows[8],rows[9]
warlock[4],priest[4],shaman[4],mage[4],racial[4]="WARLOCK","PRIEST","SHAMAN","MAGE","DRUID"
function UnitRace(u) if unit(u)==racial then return "Tauren","Tauren" end end
assert(rosterButton(warlock[1]) and rosterButton(priest[1]))
local beforeFilter=#sent
check:SetChecked(true);check:Fire("OnClick")
assert(db.ccOnly and #sent==beforeFilter+1)
local query=assert(sent[#sent][2]:match("^X:(%d+)$"))
assert(rosterButton(warlock[1]) and rosterButton(shaman[1]),
    "mixed raid without addon replies must not go blank")
assert(rosterButton(priest[1]) and rosterButton(racial[1]) and not rosterButton(mage[1]))
assert(rosterButton(priest[1]).ccBadge:IsShown(),"unverified row visibly labeled")
local visibleAssigned
for _,f in ipairs(frames) do
    local row=rawget(f,"row")
    if f.parent==canvas and row and row.guid==savedGuid and f:IsVisible() then visibleAssigned=true end
end
assert(visibleAssigned and db.layout[savedGuid].slot==1,"map assignments never filtered")
deliver("NET_TF1",priest[2].."-"..priest[3],{"C:"..query..":1","Y:000000000:1"})
assert(rosterButton(priest[1]).ccBadge:IsShown(),"legacy broad CC and stale packets never verify")
deliver("NET_TF1",warlock[2].."-"..warlock[3],{"Y:"..query..":1"})
deliver("NET_TF1",shaman[2].."-"..shaman[3],{"Y:"..query..":1"})
deliver("NET_TF1",priest[2].."-"..priest[3],{"Y:"..query..":2"})
assert(rosterButton(priest[1]).ccBadge:IsShown(),"a legacy stun-only no cannot rule out an AoE fear")
deliver("NET_TF1",priest[2].."-"..priest[3],{"Y:"..query..":3"})
assert(not rosterButton(priest[1]).ccBadge:IsShown(),"a verified AoE fear qualifies")
deliver("NET_TF1",priest[2].."-"..priest[3],{"Y:"..query..":4"})
assert(rosterButton(warlock[1]) and rosterButton(shaman[1]) and not rosterButton(priest[1]))
local info={}
function GameTooltip:AddLine(line) info[#info+1]=line end
assert(rosterButton(shaman[1])):Fire("OnEnter")
assert(table.concat(info," "):find("AoE fear or stun:",1,true))
local function localSpells(ids,expected)
    known={}
    for _,id in ipairs(ids) do known[id]=true end
    e:Fire("OnEvent","SPELLS_CHANGED")
    eq(not not rosterButton(guidA),expected,table.concat(ids,","))
end
for _,id in ipairs({46968,30283,1122,119381,192058,179057,1234195,191427,279302,109248,20549,255654,5246,5484,207684,8122}) do
    localSpells({id},true)
end
for _,id in ipairs({207167,105421,5782,31661,113724,99,102359,368970,357214,200733,255937,408,217832,107570,357210,403631,371032,436162}) do
    localSpells({id},false)
end
localSpells({107570,436162},true)
localSpells({357210,371032},true)
localSpells({403631,371032},true)
local rank=0
C_ClassTalents={GetActiveConfigID=function() return 17 end}
C_Traits={
    GetConfigInfo=function(config) assert(config==17);return {treeIDs={88}} end,
    GetTreeNodes=function(tree) assert(tree==88);return {100} end,
    GetNodeInfo=function(config,node) assert(config==17 and node==100);return {activeEntry={entryID=900,rank=rank}} end,
    GetEntryInfo=function(_,id) assert(id==900);return {definitionID=3000} end,
    GetDefinitionInfo=function(id) assert(id==3000);return {spellID=371032} end,
}
localSpells({403631},false)
rank=1;localSpells({403631},true)
C_Traits=nil;C_ClassTalents=nil
now=81;localSpells({46968},true)
assert(rosterButton(warlock[1]).ccBadge:IsShown(),"expired proof becomes unverified, not absent")
check:SetChecked(false);check:Fire("OnClick")
assert(rosterButton(priest[1]) and db.layout[savedGuid].slot==1)
self=guidB;assistant=nil
e:Fire("OnEvent","GROUP_ROSTER_UPDATE")
if not NEToolsTwinFangsRoster:IsShown() then NEToolsTwinFangsRosterToggle:Fire("OnClick") end
assert(check:IsVisible() and rosterButton(priest[1]),"ordinary viewers can use the filter")
local beforePeer=#sent
check:SetChecked(true);check:Fire("OnClick")
assert(rosterButton(warlock[1]).ccBadge:IsShown() and not action("Edit") and not action("Share / Update"))
eq(#sent,beforePeer,"ordinary viewer does not send queries")
deliver("NET_TF1",priest[2].."-"..priest[3],{"X:111222333"})
eq(#sent,beforePeer)
deliver("NET_TF1","Leader-OtherRealm",{"X:111222333"})
eq(sent[#sent][2],"Y:111222333:1")
deliver("NET_TF1",warlock[2].."-"..warlock[3],{"Y:111222333:1"})
assert(not rosterButton(warlock[1]).ccBadge:IsShown(),"ordinary member sees verified stun from the officer query")
assert(rosterButton(warlock[1])):Fire("OnDragStart")
assert(rosterButton(warlock[1])):Fire("OnDragStop")
eq(db.layout[savedGuid].slot,1)
deliver("NET_TF1","Leader-OtherRealm",{"X:111222333"})
eq(#sent,beforePeer+1,"deduplicate officer requests")
now=84;known[46968]=nil;known[8122]=true
deliver("NET_TF1","Leader-OtherRealm",{"X:111222334"})
eq(sent[#sent][2],"Y:111222334:3","Psychic Scream reports fear, not stun")
now=88;C_SpellBook=nil;Enum.SpellBookSpellBank=nil
local beforeUnknown=#sent
deliver("NET_TF1","Leader-OtherRealm",{"X:111222335"})
eq(#sent,beforeUnknown,"unreadable spellbook does not send a negative")
assert(AutosplitCharDB.sszorak.enabled~=true and not NEToolsSszorakWindow)
print("Twin Fangs: actual five-circle editor, full-raid assign, circle scaling, no sync, save/load/delete and view-mode sharing passed")
