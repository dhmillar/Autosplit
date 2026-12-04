local _, NE = ...
local LIMIT, POOL, ROW = 80, 27, 24
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
local root, panel, rail, icon, theme
local index, loaded, currentScope, active, scheduled, generation = {}, false, nil, false, false, 0
local offset, pickOffset, selected, filter = 1, 1, nil, ""
local clockWatch,updateWatch
local sizing=false
local HISTORY_DAYS,HISTORY_LIMIT=31,200
local historyOffset,lastHistoryDay,dayKeys,dayLabels=nil,nil,{},{}
local dayParts,calendarMonth={},nil
local raidSample
local SHARE_PREFIX="NEToolsRR1"
local SHARE_POPUP="NETOOLS_RAID_ROSTER_OFFER"
local SIDE_WIDTH=290
local shareReady,busy,serial,nextSend=false,false,0,0
local pending,preview,assembly
local clubEvents={CLUB_MEMBER_PRESENCE_UPDATED=true,CLUB_MEMBER_UPDATED=true,CLUB_MEMBERS_UPDATED=true,
    CLUB_MEMBER_ADDED=true,CLUB_MEMBER_REMOVED=true,CLUB_STREAMS_LOADED=true}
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
local function dayOffset(key)
    if not key then return end
    for i=0,HISTORY_DAYS-1 do if dayKeys[i]==key then return i end end
end
local function historyCalendar(now,wall)
    if not now or not wall or not wall.year or not wall.month or not wall.day then return end
    local day=text(safe(date,"%Y-%m-%d",now))
    if not day or not day:match("^%d%d%d%d%-%d%d%-%d%d$") then return end
    if day~=lastHistoryDay then
        local selectedDay=historyOffset and dayKeys[historyOffset]
        dayKeys,dayLabels,dayParts={},{},{}
        for i=0,HISTORY_DAYS-1 do
            -- Anchor at local noon so daylight-saving changes do not skip days.
            local noon=safe(time,{year=wall.year,month=wall.month,day=wall.day-i,hour=12,min=0,sec=0})
            if type(noon)=="number" and noon>0 then
                dayKeys[i]=text(safe(date,"%Y-%m-%d",noon))
                dayLabels[i]=text(safe(date,"%a, %b %d",noon))
                dayParts[i]=safe(date,"*t",noon)
            end
        end
        dayKeys[0]=day
        if selectedDay then
            historyOffset=dayOffset(selectedDay) or (selectedDay<day and HISTORY_DAYS-1 or 0)
        end
        lastHistoryDay=day
    end
    return day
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
local function raidWindow(day,cfg)
    if not day or not day.year or not day.month or not day.day or not cfg.days[day.wday] then return end
    local function bound(min,nextDay)
        return safe(time,{year=day.year,month=day.month,day=day.day+nextDay,
            hour=math.floor(min/60),min=min%60,sec=0})
    end
    local start,stop=bound(cfg.from,0),bound(cfg.to,cfg.to<cfg.from and 1 or 0)
    if type(start)=="number" and type(stop)=="number" and stop>start then return start,stop end
end
local function lastRaidOffset()
    local now,wall=clock()
    if not now then return 0 end
    historyCalendar(now,wall)
    local cfg=raidHours()
    for i=0,HISTORY_DAYS-1 do
        local _,stop=raidWindow(dayParts[i],cfg)
        if stop and now>=stop then return i end
    end
    return 0
end
local function duration(seconds)
    if type(seconds)~="number" or seconds<1 then return "0m" end
    if seconds<60 then return "<1m" end
    local minutes=math.floor(seconds/60)
    if minutes<60 then return ("%dm"):format(minutes) end
    return ("%dh %02dm"):format(math.floor(minutes/60),minutes%60)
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
    if rail and rail.calendar and rail.calendar:IsShown() then rail.calendar:UpdateMonth() end
    return true
end
local function guild()
    if safe(IsInGuild)~=true then return end
    local name,_,_,realm=safe(GetGuildInfo,"player")
    name=text(name); if not name then return end
    local id=safe(C_Club and C_Club.GetGuildClubId)
    local clubKey=plain(id) and ((type(id)=="number" and id>=1 and ("%.0f"):format(id))
        or type(id)=="string" and id:match("^%d+$")) or nil
    realm=text(realm) or text(safe(GetNormalizedRealmName)) or ""
    local legacy=name:lower().."@"..realm:gsub("[%s']",""):lower()
    return clubKey and "club:"..clubKey or legacy, name, legacy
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
local function clubSnapshot()
    local club=safe(C_Club and C_Club.GetGuildClubId)
    if not plain(club) or not club then return end
    local ids=safe(C_Club.GetClubMembers,club)
    if not plain(ids) or type(ids)~="table" or #ids<1 or #ids>2000 then return end
    local presence=Enum and Enum.ClubMemberPresence
    local fresh,valid={},0
    for _,member in ipairs(ids) do
        local data=plain(member) and safe(C_Club.GetMemberInfo,club,member)
        if plain(data) and type(data)=="table" then
            local name=text(data.name)
            local key,short=character(name)
            if key then
                local state,classID=data.presence,data.classID
                local online=presence and plain(state) and state~=nil and
                    (state==presence.Online or state==presence.Away or state==presence.Busy) or false
                local known=online or presence and plain(state) and state~=nil and
                    (state==presence.Offline or state==presence.OnlineMobile) or false
                local class=plain(classID) and type(classID)=="number" and safe(C_CreatureInfo and C_CreatureInfo.GetClassInfo,classID)
                local file=plain(class) and type(class)=="table" and text(class.classFile)
                if fresh[key] and fresh[key].guid~=text(data.guid) then
                    -- Same exact identity is not trusted if two members disagree.
                    fresh[key].known,fresh[key].online=false,false
                else
                    fresh[key]={key=key,short=short,name=name,online=online,known=known,class=file or nil,guid=text(data.guid)}
                end
                valid=valid+1
            end
        end
    end
    return fresh,valid==#ids
end
local function addGroupPresence(fresh)
    local function observe(unit)
        local member=safe(UnitIsInMyGuild,unit)
        if not plain(member) or member~=true then return end
        local name,realm=safe(UnitFullName,unit)
        local connected=safe(UnitIsConnected,unit)
        if not (text(name) and plain(connected) and type(connected)=="boolean") then return end
        local _,class=safe(UnitClass,unit)
        local guid=text(safe(UnitGUID,unit))
        if not name:find("-",1,true) then
            if plain(realm) and type(realm)=="string" then
                if realm=="" then realm=text(safe(GetNormalizedRealmName)) end
                if text(realm) then name=name.."-"..realm end
            end
        end
        local key,short=character(name)
        if not key then return end
        for k,r in pairs(fresh) do
            if k~=key and guid and r.guid==guid then
                if key==short and k~=short then key,name=k,r.name;break end
                fresh[k]=nil
            end
        end
        local prior=fresh[key]
        fresh[key]={key=key,short=short,name=name,guid=guid or prior and prior.guid,
            known=true,online=connected,class=text(class) or prior and prior.class,group=true}
    end
    observe("player")
    local inRaid,n=safe(IsInRaid),safe(GetNumGroupMembers)
    if not plain(inRaid) or not plain(n) or type(n)~="number" then return end
    local count=math.min(n,inRaid and 40 or 5)
    for i=1,count do observe((inRaid and "raid" or "party")..i) end
end
local function snapshot()
    local scope=guild()
    if not scope then return {},false end
    local modern,authoritative=clubSnapshot()
    local fresh={}
    local n=safe(GetNumGuildMembers)
    if not (plain(n) and type(n)=="number" and n>0 and n<=2000) then n=0 end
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
    -- The same GUID connects a Club API's short name to a
    -- realm-qualified legacy entry. Never alias two different GUIDs.
    local byGUID={}
    for key,info in pairs(fresh) do if info.guid then byGUID[info.guid]=key end end
    local legacyComplete=n>0 and count==n
    for key,info in pairs(modern or {}) do
        local alias=info.guid and byGUID[info.guid]
        if alias and alias~=key and info.key==info.short and alias~=info.short then
            info.key,info.name=alias,fresh[alias].name
        end
        if not fresh[info.key] or info.known then fresh[info.key]=info end
    end
    -- A full unprotected guild snapshot is best; the unit connection
    -- can be newer for characters WoW explicitly identifies in our guild.
    addGroupPresence(fresh)
    return fresh,authoritative or legacyComplete
end
local function lookup(name)
    local key,short=character(name)
    if not key then return end
    if key~=short then return index[key],false,true end
    local found
    for _,r in pairs(index) do
        if r.short==short then if found then return nil,true end;found=r end
    end
    if found and found.known then return found,false,loaded or found.group==true end
end
local function recordRaidTime(storage,scope,now,wall)
    if not storage or not historyCalendar(now,wall) then raidSample=nil;return end
    local cfg=raidHours()
    local begin,stop=raidWindow(dayParts[0],cfg)
    local key=dayKeys[0]
    if not begin or now<begin then
        begin,stop=raidWindow(dayParts[1],cfg);key=dayKeys[1]
    end
    local active=begin and now>=begin and now<stop
    local prior=raidSample
    if not active and not prior then return end
    local current={}
    for _,display in ipairs(storage.members) do
        local r,_,confirmed=lookup(display)
        if confirmed and r and r.key~=r.short and r.known then current[r.key]=r end
    end
    local function save(day,source,previous,seconds)
        if not day then return end
        if type(storage.raidHistory)~="table" then storage.raidHistory={} end
        if type(storage.raidHistory[day])~="table" then storage.raidHistory[day]={} end
        local rows=storage.raidHistory[day]
        for id,r in pairs(source) do
            local earlier=previous and previous[id]
            if not previous or (earlier and earlier.online and r.online) then
                local entry=rows[id]
                if type(entry)~="table" then
                    entry={name=r.name,class=r.class,seconds=0,online=r.online==true};rows[id]=entry
                end
                if r.online then entry.online=true end
                if seconds then entry.seconds=(tonumber(entry.seconds) or 0)+seconds end
            end
        end
    end
    if prior and prior.scope==scope and now>prior.at and now-prior.at<=75 then
        -- Only credit adjacent online observations, clipped to the actual raid.
        local beginNow,endNow=raidWindow(prior.parts,cfg)
        if beginNow==prior.begin and endNow==prior.stop then
            local seconds=math.min(now,prior.stop)-math.max(prior.at,prior.begin)
            if seconds>0 then save(prior.key,current,prior.members,seconds) end
        end
    end
    if active then
        save(key,current)
        raidSample={scope=scope,at=now,begin=begin,stop=stop,key=key,members=current,
            parts=key==dayKeys[0] and dayParts[0] or dayParts[1]}
    else raidSample=nil end
end
local function lastSeen(storage,info)
    local seen=storage and storage.lastSeen and info and storage.lastSeen[info.key]
    local now=clock()
    if not now or type(seen)~="number" or seen>now then return end
    local sameDay=safe(date,"%Y-%m-%d",seen)==safe(date,"%Y-%m-%d",now)
    local label=text(safe(date,sameDay and "%I:%M %p" or "%m/%d %I:%M %p",seen))
    return label and label:gsub("^0","") or nil
end
local function clampOffset(n,visible,offset)
    return math.max(1,math.min(offset,math.max(1,n-visible+1)))
end
local function label(p,points,x,y,width,s)
    return theme.Font(theme.Text(p,"GameFontHighlight",x,y,width,s),points,.88,.80,.66)
end
local function Enabled(b,v) b:SetEnabled(v and true or false) end
local function memberRows(p,cx,cy,w,cb)
    local rows={}
    for i=1,POOL do
        local b=theme.Button(p,"",cx,cy-(i-1)*ROW,w,function(self)
            if self.row then cb(self.row) end
        end)
        b:SetHeight(23)
        local n=label(b,13,8,-4,w-133,"")
        n:SetWordWrap(false)
        local status=label(b,11,w-121,-6,113,"")
        status:ClearAllPoints();status:SetPoint("TOPRIGHT",-8,-6);status:SetJustifyH("RIGHT")
        status:SetWordWrap(false)
        b.rosterName,b.rosterStatus=n,status
        b:HookScript("OnEnter",function(self)
            if GameTooltip and self.row then
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(self.row.name)
                if self.row.detail then GameTooltip:AddLine(self.row.detail,.9,.82,.60,true) end
                GameTooltip:Show()
            end
        end)
        b:HookScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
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
local INVITE_POPUP="NETOOLS_ROSTER_INVITE_ONLINE"
local inviteOffer,inviteJob
local function inviteNote(s)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("NE Tools Raid Roster: "..s) end
end
local function fullUnit(unit)
    local n,r=safe(UnitFullName,unit)
    n=text(n)
    if not n then return end
    if not n:find("-",1,true) then
        r=text(r) or text(safe(GetNormalizedRealmName))
        if not r then return end
        n=n.."-"..r
    end
    local key,short=character(n)
    if key~=short then return key end
end
local function groupState()
    if not C_PartyInfo or type(C_PartyInfo.InviteUnit)~="function"
        or not C_Timer or type(C_Timer.After)~="function" then return end
    local combat=safe(InCombatLockdown)
    if not plain(combat) or combat~=false then return end
    local n,raid=safe(GetNumGroupMembers),safe(IsInRaid)
    if not plain(n) or not plain(raid) or type(n)~="number" or type(raid)~="boolean"
        or n<0 or n>40 then return end
    if LE_PARTY_CATEGORY_INSTANCE and safe(IsInGroup,LE_PARTY_CATEGORY_INSTANCE)==true then return end
    if safe(C_PartyInfo.CanInvite)~=true then return end
    if n>0 and safe(UnitIsGroupLeader,"player")~=true
        and (not raid or safe(UnitIsGroupAssistant,"player")~=true) then return end
    local self=fullUnit("player")
    if not self then return end
    local members={[self]=true}
    local count=raid and n or math.max(0,n-1)
    for i=1,count do
        local key=fullUnit((raid and "raid" or "party")..i)
        if not key then return end
        members[key]=true
    end
    return {raid=raid,n=n,members=members,self=self}
end
local function getEligible(storage,group)
    local eligible,seen={},{}
    for _,display in ipairs(storage.members) do
        local info,_,confirmed=lookup(display)
        if confirmed and info and info.known and info.online and info.key~=info.short
            and not group.members[info.key] and not seen[info.key] then
            seen[info.key]=true;eligible[#eligible+1]=info.key
        end
    end
    table.sort(eligible)
    return eligible
end
local function finishInvites(job,reason)
    if inviteJob~=job then return end
    inviteJob=nil
    inviteNote(("%d invite requests submitted. %s"):format(job.sent,reason or ""))
end
local function inviteStep(job)
    if inviteJob~=job then return end
    local storage,scope=guildDB()
    local group=groupState()
    if not NE.IsRaidRosterEnabled() or not group or scope~=job.scope
        or group.self~=job.self or currentScope~=scope then
        return finishInvites(job,"Stopped because the group or invite permissions changed.")
    end
    if job.anchor and not group.members[job.anchor] then
        return finishInvites(job,"Stopped because the original group changed.")
    end
    local free=40-math.max(1,group.n)
    if free<1 then return finishInvites(job,"The raid is full.") end
    if job.waiting then
        if group.n==0 and job.wait<120 then
            job.wait=job.wait+1;return C_Timer.After(.5,function() inviteStep(job) end)
        end
        if not group.members[job.waiting] then
            return finishInvites(job,"The first player did not join. Try again once a group is formed.")
        end
        job.anchor,job.waiting=job.waiting,nil
    end
    if group.n>0 and not group.raid then
        if not job.converting then
            if type(C_PartyInfo.ConvertToRaid)~="function"
                or safe(C_PartyInfo.AllowedToDoPartyConversion,true)~=true then
                return finishInvites(job,"Convert the party to a raid first.")
            end
            local ok,result=pcall(C_PartyInfo.ConvertToRaid)
            if not ok or result==false then return finishInvites(job,"WoW blocked raid conversion.") end
            job.converting,job.wait=true,0
        end
        if job.wait>=40 then return finishInvites(job,"The party was not converted to a raid.") end
        job.wait=job.wait+1;return C_Timer.After(.5,function() inviteStep(job) end)
    end
    local eligible={}
    for _,key in ipairs(getEligible(storage,group)) do eligible[key]=true end
    while job.next<=#job.targets and job.sent<job.cap do
        local key=job.targets[job.next];job.next=job.next+1
        if eligible[key] then
            local ok,result=pcall(C_PartyInfo.InviteUnit,index[key].name)
            if not ok or result==false then return finishInvites(job,"WoW blocked an invite request.") end
            job.sent=job.sent+1
            if group.n==0 then
                job.waiting,job.wait=key,0
            end
            return C_Timer.After(.5,function() inviteStep(job) end)
        end
    end
    finishInvites(job)
end
local function showInvite()
    if inviteJob or inviteOffer or not StaticPopup_Show or not StaticPopupDialogs then return end
    local group=groupState()
    if not group then inviteNote("Invites are unavailable in your current group or location.");return end
    local storage,scope=guildDB()
    if not storage or scope~=currentScope then return end
    index,loaded=snapshot()
    local names=getEligible(storage,group)
    local cap=math.min(#names,40-math.max(1,group.n))
    if cap<1 then inviteNote("No eligible online roster members can be invited.");return end
    local offer={targets=names,cap=cap,scope=scope,self=group.self,
        group=group,sent=0,next=1}
    inviteOffer=offer
    if not StaticPopup_Show(INVITE_POPUP,tostring(cap),nil,offer) then inviteOffer=nil end
end
if StaticPopupDialogs then
    StaticPopupDialogs[INVITE_POPUP]={
        text="Invite up to %s online roster members to a raid? If solo, the first player must accept before the remaining invites go out.",
        button1="Invite",button2=CANCEL or "Cancel",timeout=0,hideOnEscape=true,
        OnCancel=function(_,offer) if inviteOffer==offer then inviteOffer=nil end end,
        OnAccept=function(_,offer)
            if not offer or inviteOffer~=offer then return end
            inviteOffer=nil
            local group=groupState()
            if not group or group.self~=offer.self or group.n~=offer.group.n
                or group.raid~=offer.group.raid then inviteNote("Group changed. Open the invite prompt again.");return end
            for key in pairs(offer.group.members) do
                if not group.members[key] then inviteNote("Group changed. Open the invite prompt again.");return end
                if key~=group.self then offer.anchor=key end
            end
            index,loaded=snapshot()
            inviteJob=offer;inviteStep(offer)
        end,
    }
end
local function clearOffer(offer)
    if not offer or pending~=offer then return false end
    pending,preview=nil,nil
    pickOffset=1
    if StaticPopup_Hide then StaticPopup_Hide(SHARE_POPUP) end
    return true
end
local function acceptOffer(offer)
    if not offer or offer~=pending or not NE.IsRaidRosterEnabled() then return end
    local storage,scope=guildDB()
    if not storage or offer.scope~=scope then
        clearOffer(offer);render();return
    end
    local seen,additions={},{}
    local function mark(display)
        local key=character(display)
        local info,_,confirmed=lookup(display)
        if key then seen[key]=true end
        if confirmed and info then seen[info.key]=true end
    end
    for _,display in ipairs(storage.members) do mark(display) end
    for _,display in ipairs(offer.names) do
        local key=character(display)
        local info,_,confirmed=lookup(display)
        if not seen[key] and not (confirmed and info and seen[info.key]) then
            additions[#additions+1]=display;mark(display)
        end
    end
    clearOffer(offer)
    if #storage.members+#additions>LIMIT then
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("NE Tools Raid Roster: Not enough room. Your roster was not changed.") end
        render();return
    end
    for _,display in ipairs(additions) do storage.members[#storage.members+1]=display end
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(("NE Tools Raid Roster: %d new names added."):format(#additions)) end
    render()
end
if StaticPopupDialogs then
    StaticPopupDialogs[SHARE_POPUP]={
        text="%s sent you a Raid Roster (%s names).\n\nAccept and add missing names to your roster? Your existing names will stay.",
        button1=YES or "Yes",
        button2=NO or "No",
        timeout=0,
        hideOnEscape=true,
        OnAccept=function(_,offer) acceptOffer(offer) end,
        OnCancel=function(_,offer) if clearOffer(offer) then render() end end,
    }
end
local function stamp()
    return safe(GetTime) or safe(GetServerTime) or 0
end
local function notice(message)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("NE Tools Raid Roster: "..message) end
end
local function shareRoster()
    local storage,scope=guildDB()
    if not shareReady or busy or not storage or #storage.members==0 or not active then return end
    if safe(InCombatLockdown)==true then notice("Try sending again after combat.");return end
    if stamp()<nextSend then notice("Wait a few seconds before sending again.");return end
    local chunks,buf,seen={},"",{}
    for _,display in ipairs(storage.members) do
        local k=character(display)
        if not k or display:find("[,~]") then notice("A character name could not be shared.");return end
        if not seen[k] then
            seen[k]=true
            if #buf+#display+1>205 then chunks[#chunks+1]=buf;buf="" end
            buf=buf~="" and buf..","..display or display
        end
    end
    if buf~="" then chunks[#chunks+1]=buf end
    if #chunks==0 or #chunks>LIMIT then return end
    serial=serial+1
    local id=("%d.%d"):format(math.floor(stamp()*1000),serial)
    busy=true;nextSend=stamp()+10
    render()
    local function send(i)
        local _,nowScope=guildDB()
        if not NE.IsRaidRosterEnabled() or nowScope~=scope or safe(InCombatLockdown)==true then
            busy=false;notice("Send interrupted.");render();return
        end
        local payload=("%s~%d~%d~%s"):format(id,i,#chunks,chunks[i])
        local ok,result=pcall(C_ChatInfo.SendAddonMessage,SHARE_PREFIX,payload,"GUILD")
        local success=Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success
        if not ok or result==false or type(result)=="number" and result~=(success or 0) then
            busy=false;notice("Could not send to the guild.");render();return
        end
        if i<#chunks then C_Timer.After(.25,function() send(i+1) end)
        else busy=false;notice("Roster sent to the guild for review.");render() end
    end
    send(1)
end
local function receive(prefix,payload,channel,sender)
    if not shareReady or not NE.IsRaidRosterEnabled() or not plain(channel) or channel~="GUILD"
        or not plain(prefix) or prefix~=SHARE_PREFIX then return end
    payload,sender=text(payload),text(sender)
    if not payload or #payload>255 or not character(sender) then return end
    local player,realm=safe(UnitFullName,"player")
    player,realm=text(player),text(realm) or text(safe(GetNormalizedRealmName))
    if player and (character(sender)==character(realm and player.."-"..realm or player)
        or character(sender)==character(player)) then return end
    local _,scope=guildDB()
    if not scope then return end
    local id,i,n,body=payload:match("^(%d+%.%d+)~(%d+)~(%d+)~([^~]+)$")
    i,n=tonumber(i),tonumber(n)
    if not id or #id>28 or not i or not n or i<1 or i>n or n>LIMIT or #body>205 then return end
    if body:sub(1,1)=="," or body:sub(-1)=="," or body:find(",,",1,true) then return end
    if pending and pending.scope==scope then return end
    local now=stamp()
    if assembly and (now-assembly.started>30 or assembly.scope~=scope) then assembly=nil end
    if i==1 and not assembly then assembly={sender=sender,id=id,n=n,next=1,started=now,scope=scope,names={},seen={}} end
    local a=assembly
    if not a or a.sender~=sender or a.id~=id or a.n~=n or a.next~=i then return end
    for name in body:gmatch("[^,]+") do
        local key=character(name)
        if not key or a.seen[key] or #a.names>=LIMIT then assembly=nil;return end
        a.seen[key]=true;a.names[#a.names+1]=name
    end
    a.next=i+1
    if i==n then
        assembly=nil;pending=a
        local popup=StaticPopup_Show and StaticPopupDialogs and
            StaticPopup_Show(SHARE_POPUP,sender,tostring(#a.names),a)
        if not popup then notice(sender.." sent a roster. Open Raid Roster settings to review it.") end
        render()
    end
end
local function scrollControl(p,isPicker,top,bottom)
    local slider=CreateFrame("Slider",nil,p)
    slider:SetOrientation("VERTICAL");slider:SetWidth(13);slider:SetValueStep(1);slider:SetObeyStepOnDrag(true)
    slider:SetPoint("TOPRIGHT",-5,-top);slider:SetPoint("BOTTOMRIGHT",-5,bottom)
    slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    local thumb=slider:GetThumbTexture()
    if thumb then thumb:SetSize(13,17) end
    slider:SetScript("OnValueChanged",function(_,value)
        if p.settingScroll then return end
        local v=math.floor(value+.5)
        if isPicker then
            if v==pickOffset then return end
            pickOffset=v
        else
            if v==offset then return end
            offset=v
        end
        render()
    end)
    p.scroll=slider
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel",function(_,delta)
        local change=delta<0 and 2 or -2
        if isPicker then pickOffset=pickOffset+change else offset=offset+change end
        render()
    end)
end
local function showList(p,rows,at,allowAdd)
    local visible=p.visibleRows or 12
    at=clampOffset(#rows,visible,at)
    local upper=math.max(1,#rows-visible+1)
    p.settingScroll=true
    p.scroll:SetMinMaxValues(1,upper);p.scroll:SetValue(at);p.scroll:SetShown(upper>1)
    p.settingScroll=false
    for i,b in ipairs(p.rows) do
        showRow(b,i<=visible and rows[at+i-1] or nil)
        if allowAdd~=nil then Enabled(b,allowAdd) end
    end
    return at
end
render=function()
    if not (root and panel:IsShown()) then return end
    local storage,scope,name=guildDB()
    if scope~=currentScope then
        index,loaded,currentScope,selected={},false,scope,nil
        offset,pickOffset,historyOffset=1,1,nil
    end
    local rows,choices,present={}, {}, {}
    local online,offline=0,0
    for i,display in ipairs(storage and storage.members or {}) do
        local info,ambiguous=lookup(display)
        if info then present[info.key]=true end
        if info and info.known then
            if info.online then online=online+1 else offline=offline+1 end
        end
        local seen=info and info.known and not info.online and lastSeen(storage,info)
        local status=info and info.known and (info.online and "Online" or seen and ("Offline  "..seen) or "Offline") or ""
        rows[#rows+1]={slot=i,info=info,name=info and info.name or display,status=status,selected=i==selected,
            detail=ambiguous and "More than one realm. Remove this row and select the exact character from the guild list."
                or not (info and info.known) and "Waiting for verified guild presence." or nil}
    end
    table.sort(rows,function(a,b)
        local ao,bo=a.info and a.info.online or false,b.info and b.info.online or false
        if ao~=bo then return ao end
        return a.name:lower()<b.name:lower()
    end)
    local counts=("%d online / %d offline"):format(online,offline)
    if not loaded and #rows>0 and online+offline==0 then counts=counts.." (checking)" end
    panel.summary:SetText(name and (name.."  |  "..counts) or "Guild roster unavailable")
    panel.empty:SetShown(#rows==0)
    panel.empty:SetText(not storage and "Join a guild to build a roster." or not loaded and "Waiting for guild roster data..."
        or "Open the gear menu to add guild members.")
    offset=showList(panel,rows,offset)
    if pending and pending.scope~=scope then clearOffer(pending) end
    if not rail:IsShown() then return end
    local history=historyOffset~=nil
    rail.history:SetText(history and "Back" or "History")
    rail.older:SetShown(history)
    rail.newer:SetShown(history)
    rail.historyDate:SetShown(history)
    rail.calendarButton:SetShown(history)
    if not history then calendarMonth=nil;rail.calendar:Hide() end
    rail.search:SetShown(not history and not pending)
    rail.review:SetShown(not history and pending and not preview or false)
    rail.dismiss:SetShown(not history and pending~=nil)
    rail.send:SetShown(not history and not preview)
    rail.remove:SetShown(not history and not preview)
    rail.import:SetShown(not history and preview==true)
    if history then
        local key=dayKeys[historyOffset]
        local day=key and storage and type(storage.history)=="table" and storage.history[key]
        local online,offline,dayOnline,dayOffline,dayOnly=0,0,0,0,0
        local raid=key and storage and type(storage.raidHistory)=="table" and storage.raidHistory[key]
        local entries={}
        if type(day)=="table" then for id,entry in pairs(day) do entries[id]=entry end end
        if type(raid)=="table" then
            for id,entry in pairs(raid) do if not entries[id] then entries[id]=entry end end
        end
        for id,entry in pairs(entries) do
                if type(entry)=="table" and character(entry.name) then
                    -- Previous releases saved only online sightings (no flag).
                    local timed=type(raid)=="table" and raid[id]
                    local hasRaid=type(timed)=="table"
                    local dayEntry=type(day)=="table" and day[id]
                    local dayPresent=type(dayEntry)=="table" and dayEntry.online~=false
                    if hasRaid then
                        if timed.online==true then online=online+1 else offline=offline+1 end
                    else
                        dayOnly=dayOnly+1
                        if dayPresent then dayOnline=dayOnline+1 else dayOffline=dayOffline+1 end
                    end
                    local present=(hasRaid and timed.online==true) or (not hasRaid and dayPresent)
                    local dayStatus=type(dayEntry)~="table" and "No day record."
                        or dayPresent and "Seen online that day." or "Seen offline that day."
                    choices[#choices+1]={name=entry.name,historyDayOnly=not hasRaid,
                        status=hasRaid and ((present and "Online" or "Offline").." · "..duration(timed.seconds))
                            or (present and "Seen online" or "Seen offline"),
                        detail=hasRaid and (dayStatus.." Status and time reflect scheduled raid samples.")
                            or (dayStatus.." No raid samples for this player."),
                        info={online=present,class=text(entry.class)}}
                end
        end
        local hasTimed=online+offline>0
        if hasTimed then
            for _,row in ipairs(choices) do
                if row.historyDayOnly then row.status="Day only" end
            end
        end
        table.sort(choices,function(a,b)
            if hasTimed and a.historyDayOnly~=b.historyDayOnly then return not a.historyDayOnly end
            if a.info.online~=b.info.online then return a.info.online end
            return a.name:lower()<b.name:lower()
        end)
        rail.historyDate:SetText(dayLabels[historyOffset] or key or "Date unavailable")
        Enabled(rail.older,historyOffset<HISTORY_DAYS-1)
        Enabled(rail.newer,historyOffset>0)
        local summary
        if #choices==0 then summary="No observations for this day"
        elseif hasTimed then
            summary=("Raid: %d online / %d offline"):format(online,offline)
            if dayOnly>0 then summary=summary..(" / %d day only"):format(dayOnly) end
        else summary=("Day: %d online / %d offline"):format(dayOnline,dayOffline) end
        rail.hint:SetText(summary)
        pickOffset=showList(rail,choices,pickOffset,false)
        if calendarMonth then rail.calendar:UpdateMonth() end
        return
    end
    rail.hint:SetText(preview and ("Roster from "..pending.sender) or "Find a guild member and click to add")
    if preview then
        for _,display in ipairs(pending.names) do
            choices[#choices+1]={name=display,status="",detail="Add missing names without replacing your roster."}
        end
        pickOffset=showList(rail,choices,pickOffset,false)
        return
    end
    Enabled(rail.send,shareReady and active and storage and #rows>0 and not busy)
    for key,r in pairs(index) do
        if not present[key] and r.name:lower():find(filter,1,true) then
            choices[#choices+1]={info=r,name=r.name,status="Add +"}
        end
    end
    table.sort(choices,function(a,b)
        if a.info.online~=b.info.online then return a.info.online end
        return a.info.key<b.info.key
    end)
    pickOffset=showList(rail,choices,pickOffset,storage~=nil and #rows<LIMIT)
    Enabled(rail.remove,storage and selected and storage.members[selected])
end
local function refresh()
    local storage,scope=guildDB()
    if currentScope~=scope then selected,historyOffset=nil,nil;offset,pickOffset=1,1 end
    currentScope=scope
    index,loaded=snapshot()
    if storage and loaded then
        for i,name in ipairs(storage.members) do
            local key,short=character(name)
            if key and key==short then
                local r=lookup(name)
                if r and r.key~=short then storage.members[i]=r.name end
            end
        end
    end
    local now,wall=clock()
    local day=historyCalendar(now,wall)
    local seenToday,size
    if storage and day then
        if type(storage.history)~="table" then storage.history={} end
        if storage.historyPruned31On~=day and dayKeys[HISTORY_DAYS-1] then
            local function prune(tbl)
                if type(tbl)~="table" then return end
                for key in pairs(tbl) do
                    if type(key)~="string" or key<dayKeys[HISTORY_DAYS-1] or key>day then tbl[key]=nil end
                end
            end
            prune(storage.history);prune(storage.raidHistory)
            storage.historyPruned31On=day
        end
        seenToday=type(storage.history[day])=="table" and storage.history[day] or {}
        size=0
        for _ in pairs(seenToday) do size=size+1 end
    end
    local stamp=raidTime()
    recordRaidTime(storage,scope,now,wall)
    if storage and (stamp or seenToday) then
        if stamp and type(storage.lastSeen)~="table" then storage.lastSeen={} end
        for _,name in ipairs(storage.members) do
            local r,_,confirmed=lookup(name)
            if confirmed and r and r.known then
                if stamp and r.online then storage.lastSeen[r.key]=stamp end
                if seenToday and r.key~=r.short then
                    local prior=seenToday[r.key]
                    if (not prior and size<HISTORY_LIMIT)
                        or (type(prior)=="table" and prior.online==false and r.online) then
                        seenToday[r.key]={name=r.name,class=r.class,online=r.online==true}
                        storage.history[day]=seenToday
                        if not prior then size=size+1 end
                    end
                end
            end
        end
    end
    render()
end
local function activate(wanted)
    if active==wanted then return end
    active=wanted;generation=generation+1;scheduled=false
    if wanted then
        events:RegisterEvent("GUILD_ROSTER_UPDATE");events:RegisterEvent("PLAYER_GUILD_UPDATE")
        events:RegisterEvent("GROUP_ROSTER_UPDATE");events:RegisterEvent("UNIT_CONNECTION")
        for e in pairs(clubEvents) do events:RegisterEvent(e) end
        refresh()
        local fn=C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster
        safe(fn)
    else
        events:UnregisterEvent("GUILD_ROSTER_UPDATE");events:UnregisterEvent("PLAYER_GUILD_UPDATE")
        events:UnregisterEvent("GROUP_ROSTER_UPDATE");events:UnregisterEvent("UNIT_CONNECTION")
        for e in pairs(clubEvents) do events:UnregisterEvent(e) end
        index,loaded,currentScope={},false,nil;raidSample=nil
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
    activate(visible and true or false)
    if not visible then
        if clockWatch then clockWatch:Cancel();clockWatch=nil end
        return
    end
    if resample and active and previouslyActive then
        local now=clock()
        local day=now and text(safe(date,"%Y-%m-%d",now))
        if within or raidSample or not loaded or day and day~=lastHistoryDay then refresh() end
    end
    if not clockWatch and C_Timer and C_Timer.NewTicker then
        clockWatch=C_Timer.NewTicker(30,function() updateWatch(true) end)
    end
end
function NE.GetRaidRosterIconSize()
    return math.floor(math.max(24,math.min(80,tonumber(db().iconSize) or 44))+.5)
end
local function remembered(key)
    local v=db()[key]
    if type(v)=="number" and v==v and v>-3000 and v<3000 then return v end
end
local function memoPosition(mini)
    local left,top=safe(root.GetLeft,root),safe(root.GetTop,root)
    local s,parent=safe(root.GetEffectiveScale,root),safe(UIParent.GetEffectiveScale,UIParent)
    local pLeft,pTop=safe(UIParent.GetLeft,UIParent),safe(UIParent.GetTop,UIParent)
    if type(left)~="number" or type(top)~="number" or type(s)~="number"
        or type(parent)~="number" or parent<=0 or type(pTop)~="number" or type(pLeft)~="number" then return end
    local prefix=mini and "icon" or "panel"
    db()[prefix.."X"],db()[prefix.."Y"]=left*s/parent-pLeft,top*s/parent-pTop
end
local function anchor(mini,scale)
    if sizing then return end
    local prefix=mini and "icon" or "panel"
    local x=remembered(prefix.."X") or remembered("panelX") or 80
    local y=remembered(prefix.."Y") or remembered("panelY") or -160
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    if type(w)=="number" and w>0 then x=math.max(0,math.min(x,w-root:GetWidth()*scale)) end
    if type(h)=="number" and h>0 then y=math.min(0,math.max(y,-h+root:GetHeight()*scale)) end
    root:ClearAllPoints()
    root:SetPoint("TOPLEFT",UIParent,"TOPLEFT",x/scale,y/scale)
end
local function resizeContents(total,height)
    local width=math.max(330,total-(rail:IsShown() and SIDE_WIDTH or 0))
    panel:SetSize(width,height)
    rail:SetHeight(height)
    local function rowGeometry(container,parentWidth,start,footer)
        container.visibleRows=math.max(1,math.min(POOL,math.floor((height-start-footer)/ROW)))
        for i,b in ipairs(container.rows) do
            b:ClearAllPoints();b:SetPoint("TOPLEFT",12,-start-(i-1)*ROW)
            b:SetSize(parentWidth-33,ROW-1);b.rosterName:SetWidth(parentWidth-169)
        end
    end
    rowGeometry(panel,width,72,14)
    rowGeometry(rail,SIDE_WIDTH,86,44)
    render()
    panel.summary:SetWidth(width-65)
    panel.empty:SetWidth(width-24)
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
    local side=rail:IsShown() and SIDE_WIDTH or 0
    local width=mini and size or math.max(330,math.min(710,remembered("panelWidth") or 356))+side
    local height=mini and size or math.max(397,math.min(680,remembered("panelHeight") or 424))
    root:SetResizable(not mini);root.grip:SetShown(not mini)
    if not mini then root:SetResizeBounds(330+side,397,710+side,680) end
    root:SetSize(width,height)
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    local scale=1
    if plain(w) and plain(h) and type(w)=="number" and type(h)=="number" and w>100 and h>100 then
        scale=math.min(1,(w-24)/width,(h-24)/height)
    end
    root:SetScale(scale);anchor(mini,scale)
    if not mini then resizeContents(width,height) end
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
    local d=db()
    if d.minimized and not d.iconX or not d.minimized and not d.panelX then
        memoPosition(d.minimized==true)
    end
    d.minimized=on
    selected=nil
    layout()
end
local function make()
    if root then return end
    theme=NE.RosterTheme
    root=CreateFrame("Frame","NEToolsRaidRosterWindow",UIParent)
    root:Hide();root:SetFrameStrata("HIGH");root:SetClampedToScreen(true);root:SetMovable(true)
    root:SetPoint("TOPLEFT",UIParent,"TOPLEFT",80,-160)
    -- Do not add this persistent launcher to Escape's special frames.
    root:SetScript("OnHide",function()
        updateWatch(false)
        if not (db().enabled and not root:IsShown()) then return end
        local function keepLauncher()
            if db().enabled and not root:IsShown() then
                sizing=false;root:StopMovingOrSizing();db().minimized=true
                root:Show();layout()
            end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0,keepLauncher) else keepLauncher() end
    end)
    local function move(f)
        f:EnableMouse(true);f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart",function() root:StartMoving() end)
        f:SetScript("OnDragStop",function()
            root:StopMovingOrSizing()
            memoPosition(db().minimized==true);layout()
        end)
    end
    panel=CreateFrame("Frame",nil,root,"BackdropTemplate")
    panel:SetPoint("TOPLEFT",0,0);panel:SetSize(356,424);theme.Surface(panel,.036,.031,.024)
    local header=CreateFrame("Frame",nil,panel);header:SetPoint("TOPLEFT",0,0);header:SetSize(250,49);move(header)
    local art=header:CreateTexture(nil,"ARTWORK");art:SetPoint("TOPLEFT",12,-9);art:SetSize(29,29);art:SetTexture(theme.Icon)
    label(header,17,48,-13,186,"Raid Roster")
    panel.summary=label(panel,12,12,-46,332,"")
    panel.empty=label(panel,13,12,-104,332,"")
    scrollControl(panel,false,72,14)
    local g=theme.Button(panel,"",307,-9,35,function()
        db().controls=not db().controls;layout()
    end)
    local gear=g:CreateTexture(nil,"ARTWORK");gear:SetSize(17,17);gear:SetPoint("CENTER")
    if safe(C_Texture and C_Texture.GetAtlasInfo,"common-icon-settings") then gear:SetAtlas("common-icon-settings")
    else gear:SetTexture("Interface\\Buttons\\UI-OptionsButton") end
    panel.gear=g
    g:ClearAllPoints();g:SetPoint("TOPRIGHT",-14,-9)
    local invite=theme.Button(panel,"",0,0,35,showInvite)
    invite:ClearAllPoints();invite:SetPoint("TOP",g,"BOTTOM",0,-4);invite:SetHeight(25)
    local add=invite:CreateTexture(nil,"ARTWORK");add:SetSize(17,17);add:SetPoint("CENTER")
    add:SetTexture("Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon")
    invite:SetScript("OnEnter",function(self)
        if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Invite online roster members to raid");GameTooltip:Show() end
    end)
    invite:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    panel.invite=invite
    panel.minimize=theme.Button(panel,"–",267,-9,34,function() collapse(true) end)
    panel.minimize:ClearAllPoints();panel.minimize:SetPoint("RIGHT",g,"LEFT",-5,0)
    panel.rows=memberRows(panel,12,-72,332,function(r)
        if not rail:IsShown() then db().controls=true end
        selected=r.slot;layout()
    end)
    -- No page controls or footer text: mouse wheel and scrollbar share
    -- one continuously scrolling, virtualized list.
    rail=CreateFrame("Frame",nil,root,"BackdropTemplate")
    rail:SetPoint("TOPLEFT",panel,"TOPRIGHT",0,0);rail:SetSize(SIDE_WIDTH,424);theme.Surface(rail,.063,.056,.044)
    label(rail,15,12,-12,160,"Roster settings")
    rail.history=theme.Button(rail,"History",202,-7,75,function()
        if historyOffset==nil then historyOffset=lastRaidOffset() else historyOffset=nil end
        calendarMonth=nil;rail.calendar:Hide()
        pickOffset=1;render()
    end)
    rail.older=theme.Button(rail,"<",12,-54,27,function()
        if historyOffset and historyOffset<HISTORY_DAYS-1 then historyOffset=historyOffset+1;pickOffset=1;render() end
    end)
    rail.newer=theme.Button(rail,">",246,-54,27,function()
        if historyOffset and historyOffset>0 then historyOffset=historyOffset-1;pickOffset=1;render() end
    end)
    rail.historyDate=label(rail,13,45,-62,194,"")
    rail.historyDate:ClearAllPoints()
    rail.historyDate:SetPoint("LEFT",rail.older,"RIGHT",12,0)
    rail.historyDate:SetPoint("RIGHT",rail.newer,"LEFT",-12,0)
    rail.historyDate:SetJustifyH("CENTER")
    rail.historyDate:SetWordWrap(false)
    local cal=CreateFrame("Frame",nil,rail,"BackdropTemplate")
    cal:SetPoint("TOPLEFT",9,-86);cal:SetSize(272,244);cal:SetFrameLevel(rail:GetFrameLevel()+25)
    cal:EnableMouse(true);theme.Surface(cal,.037,.034,.029);cal:Hide()
    rail.calendar=cal
    local month=label(cal,14,45,-9,180,"")
    month:SetJustifyH("CENTER");month:SetWordWrap(false)
    local function switch(delta)
        if calendarMonth then calendarMonth=calendarMonth+delta;cal:UpdateMonth() end
    end
    cal.prev=theme.Button(cal,"<",10,-5,28,function()switch(-1)end)
    cal.next=theme.Button(cal,">",233,-5,28,function()switch(1)end)
    cal.buttons={}
    for i,day in ipairs({"Su","Mo","Tu","We","Th","Fr","Sa"}) do
        local mark=label(cal,11,10+(i-1)*36,-37,34,day)
        mark:SetJustifyH("CENTER")
    end
    for i=1,42 do
        local b=theme.Button(cal,"",10+((i-1)%7)*36,-53-math.floor((i-1)/7)*27,34,function(self)
            local offset=dayOffset(self.dayKey)
            if offset then
                historyOffset=offset;calendarMonth=nil;cal:Hide();pickOffset=1;render()
            end
        end)
        local raidMark=b:CreateTexture(nil,"ARTWORK")
        raidMark:SetHeight(2)
        raidMark:SetPoint("BOTTOMLEFT",4,3);raidMark:SetPoint("BOTTOMRIGHT",-4,3)
        raidMark:SetColorTexture(.93,.70,.34,1);raidMark:Hide()
        b.raidMark=raidMark
        b:SetHeight(24);cal.buttons[i]=b
    end
    local legend=label(cal,11,10,-224,252,"Gold = scheduled raid night")
    legend:SetJustifyH("CENTER");legend:SetTextColor(.93,.76,.46)
    local function monthKey(d) return d and (d.year*12+d.month-1) end
    function cal:UpdateMonth()
        local first,last=monthKey(dayParts[HISTORY_DAYS-1]),monthKey(dayParts[0])
        if not calendarMonth or not first or not last then cal:Hide();return end
        calendarMonth=math.max(first,math.min(last,calendarMonth))
        local y,m=math.floor(calendarMonth/12),calendarMonth%12+1
        local t=safe(time,{year=y,month=m,day=1,hour=12})
        local d=t and safe(date,"*t",t)
        if not d or not d.wday then cal:Hide();return end
        month:SetText(safe(date,"%B %Y",t) or ("%d/%d"):format(m,y))
        local byDay,night={},{}
        local schedule=raidHours()
        for off=0,HISTORY_DAYS-1 do
            local parts=dayParts[off]
            if monthKey(parts)==calendarMonth then
                byDay[parts.day]=dayKeys[off]
                night[parts.day]=schedule.days[parts.wday]==true
            end
        end
        for i,b in ipairs(cal.buttons) do
            local day=i-d.wday+1
            b.dayKey=byDay[day]
            b:SetShown(b.dayKey~=nil)
            b.raidMark:SetShown(b.dayKey~=nil and night[day]==true)
            if b.dayKey then
                b:SetText(tostring(day))
                if b.dayKey==dayKeys[historyOffset] then b:SetBackdropColor(.30,.22,.12,1)
                else b:SetBackdropColor(.093,.081,.060,1) end
            end
        end
        Enabled(cal.prev,calendarMonth>first);Enabled(cal.next,calendarMonth<last)
        cal:Show()
    end
    rail.calendarButton=theme.Button(rail,"Date",0,0,37,function()
        if cal:IsShown() then calendarMonth=nil;cal:Hide();return end
        calendarMonth=monthKey(dayParts[historyOffset or 0])
        cal:UpdateMonth()
    end)
    rail.calendarButton:ClearAllPoints()
    rail.calendarButton:SetPoint("RIGHT",rail.newer,"LEFT",-7,0)
    rail.calendarButton:SetHeight(23)
    rail.calendarButton:SetScript("OnEnter",function(self)
        if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Choose a date");GameTooltip:Show() end
    end)
    rail.calendarButton:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    rail.historyDate:ClearAllPoints()
    rail.historyDate:SetPoint("LEFT",rail.older,"RIGHT",12,0)
    rail.historyDate:SetPoint("RIGHT",rail.calendarButton,"LEFT",-8,0)
    rail.hint=label(rail,12,12,-36,260,"Find a guild member and click to add")
    rail.hint:SetWordWrap(false)
    local search=CreateFrame("EditBox",nil,rail,"InputBoxTemplate")
    search:SetPoint("TOPLEFT",14,-57);search:SetSize(264,23);search:SetAutoFocus(false);search:SetMaxLetters(70)
    search:SetScript("OnTextChanged",function(self) filter=(self:GetText() or ""):lower();pickOffset=1;render() end)
    search:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    rail.search=search
    rail.rows=memberRows(rail,12,-86,266,function(r)
        local storage,scope=guildDB()
        local info=scope==currentScope and index[r.info.key]
        if not storage or not info or #storage.members>=LIMIT then return end
        for i,entry in ipairs(storage.members) do
            local current,_,confirmed=lookup(entry)
            if character(entry)==info.key or confirmed and current and current.key==info.key then return end
            if not confirmed and current and current.key==info.key and character(entry)==info.short then
                -- The officer chose an exact guild character for this
                -- provisional name. Resolve it rather than adding a duplicate.
                storage.members[i]=info.name;selected=i;render();return
            end
        end
        storage.members[#storage.members+1]=info.name
        selected=#storage.members;render()
    end)
    scrollControl(rail,true,86,44)
    rail.remove=theme.Button(rail,"Remove selected",133,-375,145,function()
        local storage,scope=guildDB()
        if scope==currentScope and storage and selected and storage.members[selected] then
            local info=lookup(storage.members[selected])
            if info and storage.lastSeen then storage.lastSeen[info.key]=nil end
            table.remove(storage.members,selected);selected=nil;render()
        end
    end)
    rail.remove:ClearAllPoints();rail.remove:SetPoint("BOTTOMLEFT",12,9)
    rail.send=theme.Button(rail,"Send",0,0,86,shareRoster)
    rail.send:ClearAllPoints();rail.send:SetPoint("LEFT",rail.remove,"RIGHT",6,0)
    rail.send:SetScript("OnEnter",function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText("Send character names to guildmates using NE Tools. They choose whether to add them.")
            GameTooltip:Show()
        end
    end)
    rail.send:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    rail.review=theme.Button(rail,"Review shared roster",12,-55,162,function()
        if pending then preview=true;pickOffset=1;render() end
    end)
    rail.dismiss=theme.Button(rail,"Dismiss",180,-55,90,function()
        if clearOffer(pending) then render() end
    end)
    rail.import=theme.Button(rail,"Add missing names",0,0,163,function()
        if preview then acceptOffer(pending) end
    end)
    rail.import:ClearAllPoints();rail.import:SetPoint("BOTTOMLEFT",12,9)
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
    local grip=CreateFrame("Button",nil,root)
    grip:SetSize(16,16);grip:SetPoint("BOTTOMRIGHT",-1,1)
    grip:SetFrameLevel(root:GetFrameLevel()+20)
    local corner=grip:CreateTexture(nil,"OVERLAY");corner:SetAllPoints()
    corner:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetScript("OnMouseDown",function(_,button)
        if button~="LeftButton" or db().minimized or sizing then return end
        sizing=true;root:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp",function(_,button)
        if button~="LeftButton" or not sizing then return end
        root:StopMovingOrSizing();sizing=false
        db().panelWidth=root:GetWidth()-(rail:IsShown() and SIDE_WIDTH or 0)
        db().panelHeight=root:GetHeight()
        memoPosition(false);layout()
    end)
    root:SetScript("OnSizeChanged",function(_,w,h)
        if sizing and w and h then resizeContents(w,h) end
    end)
    root.grip=grip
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
    else
        clearOffer(pending);assembly=nil;historyOffset=nil
        inviteOffer,inviteJob=nil,nil
        if StaticPopup_Hide then StaticPopup_Hide(INVITE_POPUP) end
        if root then root:Hide() end
    end
end
events:SetScript("OnEvent",function(_,e,club,...)
    if e=="CHAT_MSG_ADDON" then receive(club,...);return end
    if e=="PLAYER_LOGIN" and C_ChatInfo and C_Timer and C_Timer.After
        and C_ChatInfo.RegisterAddonMessagePrefix and C_ChatInfo.SendAddonMessage then
        local ok,result=pcall(C_ChatInfo.RegisterAddonMessagePrefix,SHARE_PREFIX)
        local codes=Enum and Enum.RegisterAddonMessagePrefixResult
        shareReady=ok and (result==true or result==nil or result==(codes and codes.Success or 0)
            or codes and codes.DuplicatePrefix~=nil and result==codes.DuplicatePrefix)
        if shareReady then events:RegisterEvent("CHAT_MSG_ADDON") end
    end
    if clubEvents[e] then
        local own=safe(C_Club and C_Club.GetGuildClubId)
        if not plain(club) or not plain(own) or not own or club~=own then return end
    end
    if e=="PLAYER_LOGIN" or e=="PLAYER_ENTERING_WORLD" then
        if NE.IsRaidRosterEnabled() then NE.OpenRaidRoster();updateEvent() end
    else updateEvent() end
end)
