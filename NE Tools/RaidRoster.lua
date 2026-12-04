local _, NE = ...
local LIMIT, PAGE = 80, 12
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
local root, panel, rail, icon, theme
local index, loaded, currentScope, active, scheduled, generation = {}, false, nil, false, false, 0
local offset, pickOffset, selected, filter = 1, 1, nil, ""
local clockWatch,updateWatch
local function plain(x)
    return not issecretvalue or not issecretvalue(x)
end
local function text(x)
    return plain(x) and type(x)=="string" and x~="" and x or nil
end
local function safe(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q=pcall(fn,...)
    if ok then return a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q end
end
local function character(value)
    value=text(value)
    if not value or #value>100 or value:find("[%c|]") then return end
    local name,realm=value:match("^([^%-]+)%-(.+)$")
    name=name or value
    if name:find("%s") or name:find("%d") or name:find("[%p]") then return end
    realm=realm and realm:gsub("[%s']","")
    if realm and (realm=="" or realm:find("[|%c]")) then return end
    return (name..(realm and "-"..realm or "")):lower(),name:lower()
end
local function db()
    if type(NEToolsRosterDB)~="table" then NEToolsRosterDB={} end
    local d=NEToolsRosterDB
    if type(d.guilds)~="table" then d.guilds={} end
    if type(d.guildAliases)~="table" then d.guildAliases={} end
    return d
end
local function minutes(value)
    value=text(value)
    if not value then return end
    local h,m,suffix=value:lower():match("^%s*(%d%d?):(%d%d)%s*([ap]m)%s*$")
    if not h then h,m=value:match("^%s*(%d%d?):(%d%d)%s*$") end
    h,m=tonumber(h),tonumber(m)
    if not h or not m or m>59 or h>23 or suffix and (h<1 or h>12) then return end
    if suffix then h=h%12+(suffix=="pm" and 12 or 0) end
    return h*60+m
end
local function clock()
    local epoch=safe(GetServerTime) or safe(time)
    if not plain(epoch) or type(epoch)~="number" or epoch<1 then return end
    local wall=safe(date,"*t",epoch)
    if type(wall)=="table" and type(wall.wday)=="number" and type(wall.hour)=="number" and type(wall.min)=="number" then
        return epoch,wall
    end
end
local function raidHours()
    local d=db()
    if type(d.schedule)=="table" and type(d.schedule.days)=="table"
        and type(d.schedule.from)=="number" and type(d.schedule.to)=="number"
        and d.schedule.from>=0 and d.schedule.from<1440 and d.schedule.to>=0 and d.schedule.to<1440
        and d.schedule.from~=d.schedule.to then return d.schedule end
    return {days={[2]=true,[3]=true,[5]=true},from=20*60+15,to=22*60+30}
end
local function raidTime()
    local now,wall=clock()
    if not now then return end
    local at=wall.hour*60+wall.min
    local cfg=raidHours()
    if cfg.from<cfg.to then
        if cfg.days[wall.wday] and at>=cfg.from and at<cfg.to then return now end
    elseif cfg.days[wall.wday] and at>=cfg.from
        or cfg.days[(wall.wday+5)%7+1] and at<cfg.to then return now end
end
function NE.GetRaidRosterSchedule()
    local cfg=raidHours()
    local copy={}
    for i=1,7 do copy[i]=cfg.days[i]==true end
    local function hhmm(n) return ("%02d:%02d"):format(math.floor(n/60),n%60) end
    return copy,hhmm(cfg.from),hhmm(cfg.to)
end
function NE.SetRaidRosterSchedule(days,startAt,endAt)
    local from,to=minutes(startAt),minutes(endAt)
    if not from or not to or from==to then return false,"Enter different start and end times (HH:MM or 8:15 PM)." end
    local secure,any={},false
    for i=1,7 do secure[i]=days[i]==true;any=any or secure[i] end
    if not any then return false,"Choose at least one raid day." end
    db().schedule={days=secure,from=from,to=to}
    if updateWatch and root and root:IsShown() then updateWatch(true) end
    return true
end
local function guild()
    if safe(IsInGuild)~=true then return end
    local name,_,_,realm=safe(GetGuildInfo,"player")
    name=text(name); if not name then return end
    local id=safe(C_Club and C_Club.GetGuildClubId)
    if not plain(id) or type(id)~="number" or id<1 then id=nil end
    realm=text(realm) or text(safe(GetNormalizedRealmName)) or ""
    local legacy=name:lower().."@"..realm:gsub("[%s']",""):lower()
    return id and "club:"..("%.0f"):format(id) or legacy, name, legacy
end
local function guildDB()
    local scope,name,legacy=guild()
    if not scope then return end
    local d=db()
    if scope~=legacy then d.guildAliases[legacy]=scope else scope=d.guildAliases[legacy] or scope end
    local set=d.guilds[scope] or d.guilds[legacy]
    if type(set)~="table" then set={} end
    if type(set.members)~="table" then set.members={} end
    d.guilds[scope]=set
    -- Never leave an unscoped guild snapshot, or overwrite a prior user's edits.
    local seed=NEToolsPrivateRosterSeed
    if not set.seeded and type(seed)=="table" and text(seed.guild) and name:lower()==seed.guild:lower()
        and type(seed.names)=="table" then
        if #set.members==0 then
            local seen={}
            for i=1,math.min(#seed.names,LIMIT) do
                local display=seed.names[i]
                local key=character(display)
                if key and not seen[key] then set.members[#set.members+1]=display;seen[key]=true end
            end
        end
        set.seeded=true
    end
    return set,scope,name
end
local function snapshot()
    local scope=guild()
    local fresh={}
    local n=safe(GetNumGuildMembers)
    if not (scope and plain(n) and type(n)=="number" and n>0 and n<=2000) then return {},false end
    local count=0
    for i=1,n do
        local name,_,_,_,_,_,_,_,online,_,class,_,_,mobile,_,_,guid=safe(GetGuildRosterInfo,i)
        if text(name) and not name:find("-",1,true) then
            local realm=text(safe(GetNormalizedRealmName))
            if realm then name=name.."-"..realm end
        end
        local key,short=character(name)
        if key and not fresh[key] then
            fresh[key]={key=key,short=short,name=name,online=plain(online) and online==true and not (plain(mobile) and mobile==true),
                known=plain(online) and type(online)=="boolean",class=text(class),guid=text(guid)}
            count=count+1
        end
    end
    return fresh,count==n
end
local function lookup(name)
    local key,short=character(name)
    if not key then return end
    if index[key] then return index[key] end
    if key~=short then return end
    local found
    for _,r in pairs(index) do
        if r.short==short then if found then return nil,true end;found=r end
    end
    return loaded and found or nil
end
local function lastSeen(storage,info)
    local seen=storage and storage.lastSeen and info and storage.lastSeen[info.key]
    local now=clock()
    if not now or type(seen)~="number" or seen>now then return end
    local sameDay=safe(date,"%Y-%m-%d",seen)==safe(date,"%Y-%m-%d",now)
    local label=text(safe(date,sameDay and "%I:%M %p" or "%m/%d %I:%M %p",seen))
    return label and label:gsub("^0","") or nil
end
local function clampPage(n,s) return math.max(1,math.min(s,math.max(1,1+PAGE*math.floor((n-1)/PAGE)))) end
local function label(p,points,x,y,width,s)
    return theme.Font(theme.Text(p,"GameFontHighlight",x,y,width,s),points,.88,.80,.66)
end
local function Enabled(b,v) b:SetEnabled(v and true or false) end
local function memberRows(p,cx,cy,w,cb)
    local rows={}
    for i=1,PAGE do
        local b=theme.Button(p,"",cx,cy-(i-1)*24,w,function(self)
            if self.row then cb(self.row) end
        end)
        b:SetHeight(23)
        local n=label(b,13,8,-4,w-133,"")
        local status=label(b,11,w-121,-6,113,"")
        status:SetJustifyH("RIGHT")
        b.rosterName,b.rosterStatus=n,status
        rows[i]=b
    end
    return rows
end
local function showRow(b,r)
    b.row=r
    b:SetShown(r~=nil)
    if not r then return end
    local info=r.info
    local color=info and info.online and RAID_CLASS_COLORS and RAID_CLASS_COLORS[info.class]
    if color then b.rosterName:SetTextColor(color.r,color.g,color.b)
    elseif info and info.online then b.rosterName:SetTextColor(.93,.86,.71)
    else b.rosterName:SetTextColor(.56,.55,.53) end
    b.rosterName:SetText(r.name)
    b.rosterStatus:SetText(r.status)
    b.rosterStatus:SetTextColor(info and info.online and .50 or .57,info and info.online and .83 or .56,.57)
    b:SetBackdropColor(r.selected and .26 or .093,r.selected and .18 or .081,r.selected and .10 or .060,1)
end
local render
render=function()
    if not (root and panel:IsShown()) then return end
    local storage,scope,name=guildDB()
    if scope~=currentScope then
        index,loaded,currentScope,selected={},false,scope,nil
        offset,pickOffset=1,1
    end
    local rows,choices,present={}, {}, {}
    local online=0
    for i,display in ipairs(storage and storage.members or {}) do
        local info,ambiguous=lookup(display)
        if info then present[info.key]=true end
        if info and info.online then online=online+1 end
        local status=ambiguous and "Ambiguous" or info and info.online and "Online"
          or info and info.known and (lastSeen(storage,info) or "Offline") or loaded and not info and "Not in guild" or "Unknown"
        rows[#rows+1]={slot=i,info=info,name=info and info.name or display,status=status,selected=i==selected}
    end
    table.sort(rows,function(a,b)
        local ao,bo=a.info and a.info.online or false,b.info and b.info.online or false
        if ao~=bo then return ao end
        return a.name:lower()<b.name:lower()
    end)
    panel.summary:SetText(name and ("%s  |  %d online / %d selected"):format(name,online,#rows) or "Guild roster unavailable")
    panel.seenLegend:SetShown(#rows>0)
    panel.empty:SetShown(#rows==0)
    panel.empty:SetText(not storage and "Join a guild to build a roster." or not loaded and "Waiting for guild roster data..."
        or "Open the gear menu to add guild members.")
    offset=clampPage(#rows,offset)
    for i,b in ipairs(panel.rows) do showRow(b,rows[offset+i-1]) end
    Enabled(panel.prev,offset>1);Enabled(panel.next,offset+PAGE<=#rows)
    panel.page:SetText(#rows>0 and ("%d–%d / %d"):format(offset,math.min(offset+PAGE-1,#rows),#rows) or "0 / 0")
    if not rail:IsShown() then return end
    for key,r in pairs(index) do
        if not present[key] and r.name:lower():find(filter,1,true) then
            choices[#choices+1]={info=r,name=r.name,status="Add +"}
        end
    end
    table.sort(choices,function(a,b)
        if a.info.online~=b.info.online then return a.info.online end
        return a.info.key<b.info.key
    end)
    pickOffset=clampPage(#choices,pickOffset)
    for i,b in ipairs(rail.rows) do
        showRow(b,choices[pickOffset+i-1]);Enabled(b,storage and #rows<LIMIT)
    end
    Enabled(rail.prev,pickOffset>1);Enabled(rail.next,pickOffset+PAGE<=#choices)
    Enabled(rail.remove,storage and selected and storage.members[selected])
    rail.info:SetText(#rows>=LIMIT and "Roster is full." or not loaded and "Guild data is loading."
        or #choices==0 and "No matching guild members." or ("%d matching guild members"):format(#choices))
end
local function refresh()
    local storage,scope=guildDB()
    if currentScope~=scope then selected=nil;offset,pickOffset=1,1 end
    currentScope=scope
    index,loaded=snapshot()
    local stamp=raidTime()
    if storage and stamp then
        if type(storage.lastSeen)~="table" then storage.lastSeen={} end
        for _,name in ipairs(storage.members) do
            local r=lookup(name)
            if r and r.known and r.online then storage.lastSeen[r.key]=stamp end
        end
    end
    render()
end
local function activate(wanted)
    if active==wanted then return end
    active=wanted;generation=generation+1;scheduled=false
    if wanted then
        events:RegisterEvent("GUILD_ROSTER_UPDATE");events:RegisterEvent("PLAYER_GUILD_UPDATE")
        events:RegisterEvent("CLUB_MEMBER_PRESENCE_UPDATED")
        refresh()
        local fn=C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster
        safe(fn)
    else
        events:UnregisterEvent("GUILD_ROSTER_UPDATE");events:UnregisterEvent("PLAYER_GUILD_UPDATE")
        events:UnregisterEvent("CLUB_MEMBER_PRESENCE_UPDATED")
        index,loaded,currentScope={},false,nil
    end
end
local function updateEvent()
    if not active or scheduled then return end
    scheduled=true
    local token=generation
    local function run()
        if token~=generation or not active then return end
        scheduled=false
        local scope=guild()
        if scope~=currentScope then selected=nil;offset,pickOffset=1,1 end
        refresh()
    end
    if C_Timer and C_Timer.After then C_Timer.After(.15,run) else run() end
end
updateWatch=function(resample)
    local visible=root and root:IsShown() and db().enabled
    local within=visible and raidTime()
    local previouslyActive=active
    activate(visible and (not db().minimized or within~=nil) and true or false)
    if not visible then
        if clockWatch then clockWatch:Cancel();clockWatch=nil end
        return
    end
    if resample and within and previouslyActive then refresh() end
    if not clockWatch and C_Timer and C_Timer.NewTicker then
        clockWatch=C_Timer.NewTicker(30,function() updateWatch(true) end)
    end
end
function NE.GetRaidRosterIconSize()
    return math.floor(math.max(24,math.min(80,tonumber(db().iconSize) or 44))+.5)
end
local function layout()
    if not root then return end
    local d=db()
    local mini=d.minimized==true
    panel:SetShown(not mini);icon:SetShown(mini)
    rail:SetShown(not mini and d.controls==true)
    local size=NE.GetRaidRosterIconSize()
    icon:SetSize(size,size)
    icon.rrPlate:SetSize(math.ceil(size*.66),math.ceil(size*.39))
    local font=STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    icon.rrText:SetFont(font,math.max(9,math.floor(size*.34)),"OUTLINE")
    local width,height=mini and size or (rail:IsShown() and 654 or 364),mini and size or 424
    root:SetSize(width,height)
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    if plain(w) and plain(h) and type(w)=="number" and type(h)=="number" and w>100 and h>100 then
        root:SetScale(math.min(1,(w-24)/width,(h-24)/height))
    end
    updateWatch(false)
    render()
end
function NE.SetRaidRosterIconSize(size)
    size=tonumber(size)
    if not size or size~=size then return end
    db().iconSize=math.floor(math.max(24,math.min(80,size))+.5)
    if root and root:IsShown() and db().minimized then layout() end
end
local function collapse(on)
    db().minimized=on
    selected=nil
    layout()
end
local function make()
    if root then return end
    theme=NE.RosterTheme
    root=CreateFrame("Frame","NEToolsRaidRosterWindow",UIParent)
    root:Hide();root:SetFrameStrata("HIGH");root:SetClampedToScreen(true);root:SetMovable(true)
    root:SetPoint("TOPLEFT",UIParent,"TOPLEFT",80,-160)
    tinsert(UISpecialFrames,"NEToolsRaidRosterWindow")
    root:SetScript("OnHide",function() updateWatch(false) end)
    local function move(f)
        f:EnableMouse(true);f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart",function() root:StartMoving() end)
        f:SetScript("OnDragStop",function() root:StopMovingOrSizing() end)
    end
    panel=CreateFrame("Frame",nil,root,"BackdropTemplate")
    panel:SetPoint("TOPLEFT",0,0);panel:SetSize(356,424);theme.Surface(panel,.036,.031,.024)
    local header=CreateFrame("Frame",nil,panel);header:SetPoint("TOPLEFT",0,0);header:SetSize(250,49);move(header)
    local art=header:CreateTexture(nil,"ARTWORK");art:SetPoint("TOPLEFT",12,-9);art:SetSize(29,29);art:SetTexture(theme.Icon)
    label(header,17,48,-13,186,"Raid Roster")
    panel.summary=label(panel,12,12,-46,332,"")
    panel.empty=label(panel,13,12,-104,332,"")
    panel.seenLegend=label(panel,10,12,-411,332,"Offline times: last seen during raid hours (PC time)")
    local g=theme.Button(panel,"",307,-9,35,function()
        db().controls=not db().controls;layout()
    end)
    local gear=g:CreateTexture(nil,"ARTWORK");gear:SetSize(17,17);gear:SetPoint("CENTER")
    if safe(C_Texture and C_Texture.GetAtlasInfo,"common-icon-settings") then gear:SetAtlas("common-icon-settings")
    else gear:SetTexture("Interface\\Buttons\\UI-OptionsButton") end
    panel.gear=g
    panel.minimize=theme.Button(panel,"–",267,-9,34,function() collapse(true) end)
    panel.rows=memberRows(panel,12,-72,332,function(r)
        if not rail:IsShown() then db().controls=true end
        selected=r.slot;layout()
    end)
    panel.prev=theme.Button(panel,"Previous",12,-380,82,function() offset=offset-PAGE;render() end)
    panel.next=theme.Button(panel,"Next",263,-380,81,function() offset=offset+PAGE;render() end)
    panel.page=label(panel,12,104,-387,140,"");panel.page:SetJustifyH("CENTER")
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel",function(_,delta) offset=offset+(delta<0 and PAGE or -PAGE);render() end)
    rail=CreateFrame("Frame",nil,root,"BackdropTemplate")
    rail:SetPoint("TOPLEFT",364,0);rail:SetSize(290,424);theme.Surface(rail,.063,.056,.044)
    label(rail,15,12,-12,260,"Roster settings")
    label(rail,12,12,-36,260,"Find a guild member and click to add")
    local search=CreateFrame("EditBox",nil,rail,"InputBoxTemplate")
    search:SetPoint("TOPLEFT",14,-57);search:SetSize(264,23);search:SetAutoFocus(false);search:SetMaxLetters(70)
    search:SetScript("OnTextChanged",function(self) filter=(self:GetText() or ""):lower();pickOffset=1;render() end)
    search:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    rail.search=search
    rail.rows=memberRows(rail,12,-86,266,function(r)
        local storage,scope=guildDB()
        local info=scope==currentScope and index[r.info.key]
        if not storage or not info or #storage.members>=LIMIT then return end
        for _,entry in ipairs(storage.members) do
            local current=lookup(entry)
            if current and current.key==info.key or character(entry)==info.key then return end
        end
        storage.members[#storage.members+1]=info.name
        selected=#storage.members;render()
    end)
    rail.prev=theme.Button(rail,"‹",12,-375,29,function() pickOffset=pickOffset-PAGE;render() end)
    rail.next=theme.Button(rail,"›",45,-375,29,function() pickOffset=pickOffset+PAGE;render() end)
    rail.remove=theme.Button(rail,"Remove selected",133,-375,145,function()
        local storage,scope=guildDB()
        if scope==currentScope and storage and selected and storage.members[selected] then
            local info=lookup(storage.members[selected])
            if info and storage.lastSeen then storage.lastSeen[info.key]=nil end
            table.remove(storage.members,selected);selected=nil;render()
        end
    end)
    rail.info=label(rail,10,12,-404,265,"")
    icon=theme.Button(root,"",0,0,44,function() collapse(false) end)
    icon:SetSize(44,44);move(icon)
    local cover=icon:CreateTexture(nil,"ARTWORK");cover:SetPoint("TOPLEFT",1,-1);cover:SetPoint("BOTTOMRIGHT",-1,1)
    cover:SetTexture(theme.Icon)
    -- Reuse the exact NE minimap art in the launcher and cover only its
    -- center monogram with the roster's own letters, not a second caption.
    local plate=icon:CreateTexture(nil,"ARTWORK",nil,1);plate:SetPoint("CENTER",0,0)
    plate:SetColorTexture(.038,.073,.130,1)
    local rr=theme.Font(icon:CreateFontString(nil,"OVERLAY","GameFontNormal"),14,.76,.92,1)
    rr:SetPoint("CENTER",0,0);rr:SetText("RR")
    icon.rrPlate,icon.rrText=plate,rr
    icon:SetScript("OnEnter",function(self)
        if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Open Raid Roster");GameTooltip:Show() end
    end)
    icon:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    root.details,root.options,root.minimizedIcon=panel,rail,icon
end
function NE.IsRaidRosterEnabled() return db().enabled==true end
function NE.OpenRaidRoster()
    if not NE.IsRaidRosterEnabled() then return end
    make();root:Show();layout()
end
function NE.SetRaidRosterEnabled(enabled)
    local d=db();d.enabled=enabled==true
    if d.enabled then d.minimized=false;NE.OpenRaidRoster()
    elseif root then root:Hide() end
end
events:SetScript("OnEvent",function(_,e,club)
    if e=="CLUB_MEMBER_PRESENCE_UPDATED" then
        local own=safe(C_Club and C_Club.GetGuildClubId)
        if not plain(club) or not plain(own) or not own or club~=own then return end
    end
    if e=="PLAYER_LOGIN" then if NE.IsRaidRosterEnabled() then NE.OpenRaidRoster() end
    else updateEvent() end
end)
