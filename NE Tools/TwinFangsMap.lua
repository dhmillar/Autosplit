local _, addon = ...
-- Retail Midnight 12.1.5: PvE abilities that can stun multiple enemies.
-- See README's Twin Fangs spell audit. No fears, disorients, roots, knockbacks,
-- PvP-only talents, or creature-type-only effects such as Wake of Ashes.
local areaStuns={
    46968,                -- Warrior: Shockwave
    30283,1122,           -- Warlock: Shadowfury / Summon Infernal's impact (Destruction)
    119381,               -- Monk: Leg Sweep
    192058,               -- Shaman: Capacitor Totem
    179057,1234195,191427, -- Demon Hunter: Chaos Nova / Void Nova / Havoc Metamorphosis (cast)
    279302,               -- Frost Death Knight: Frostwyrm's Fury
    109248,               -- Hunter: Binding Shot (stuns when enemies cross the tether)
    20549,255654,         -- Racial: War Stomp / Bull Rush
}
local riderTalents={
    { talent=436162, casts={107570} },          -- Mountain Thane Storm Bolts requires Storm Bolt
    { talent=371032, casts={357210,403631} },   -- Terror of the Skies + Deep Breath or Breath of Eons
}
local function read(api,want,...)
    if not api then return end
    local ok,v=pcall(api,...)
    if ok and (not issecretvalue or not issecretvalue(v)) and type(v)==want then return v end
end
local function knows(id)
    local book=C_SpellBook
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local learned
    if bank~=nil and book then learned=read(book.IsSpellKnown,"boolean",id,bank) end
    if learned==true then return true end
    local player=read(IsPlayerSpell,"boolean",id)
    if player==true then return true end
    if learned==false or player==false then return false end
end
local function selectedTalent(id)
    -- Passive modifiers may not appear in the spellbook. Check the player's
    -- active talent choices, not an unselected entry or a remote inspection.
    local traits=C_Traits
    local class=C_ClassTalents
    if not traits or not class then return end
    local config=read(class.GetActiveConfigID,"number")
    local info=config and read(traits.GetConfigInfo,"table",config)
    if not info or type(info.treeIDs)~="table" then return end
    for _,tree in ipairs(info.treeIDs) do
        local nodes=read(traits.GetTreeNodes,"table",tree)
        for _,node in ipairs(nodes or {}) do
            local detail=read(traits.GetNodeInfo,"table",config,node)
            local active=detail and detail.activeEntry
            if active and type(active.rank)=="number" and active.rank>0 then
                local entry=read(traits.GetEntryInfo,"table",config,active.entryID)
                local def=entry and read(traits.GetDefinitionInfo,"table",entry.definitionID)
                if def and (not issecretvalue or not issecretvalue(def.spellID)) and def.spellID==id then return true end
            end
        end
    end
end
local function knowsAreaStun()
    local uncertain
    for _,id in ipairs(areaStuns) do
        local known=knows(id)
        if known==true then return true end
        if known==nil then uncertain=true end
    end
    for _,conditional in ipairs(riderTalents) do
        for _,id in ipairs(conditional.casts) do
            local cast=knows(id)
            if cast==true and (knows(conditional.talent)==true or selectedTalent(conditional.talent)) then return true end
            if cast==nil then uncertain=true end
        end
    end
    if not uncertain then return false end
end

local function newCCFilter()
    local eligible,answered={},{}
    local nonce,queried,observedNonce,observedAt
    local serial=0
    local F={}
    function F.Reset()
        eligible,answered={},{}
        nonce,queried,observedNonce,observedAt=nil,nil,nil,nil
    end
    local function confirmed(row)
        if row.own then return knowsAreaStun() end
        local record=eligible[row.guid]
        if record and GetTime()-record.at<=70 then return record.ok end
    end
    function F.Allows(row)
        return not row.absent and confirmed(row)==true
    end
    function F.Explain(row)
        if not row.absent and confirmed(row)==true then return "AoE stun: learned ability confirmed.", true end
    end
    function F.Query(send,force)
        local now=GetTime()
        if queried and now-queried<(force and 3 or 30) then return end
        serial=(serial+1)%1000
        nonce=tostring(math.random(100000,999999)*1000+serial)
        queried=now
        send("X:"..nonce)
    end
    function F.Incoming(message,row,canAsk,send)
        local kind,tag,flag=message:match("^([XY]):(%d+):?(%d?)$")
        if not kind then return false end
        if not row or row.own or #tag~=9 then return true end
        local now=GetTime()
        if kind=="X" and flag=="" and canAsk then
            -- Read-only viewers can use replies to an authenticated raid
            -- officer's query. They still do not send their own queries.
            observedNonce,observedAt=tag,now
            if InCombatLockdown() then return true end
            local prior=answered[row.guid]
            if prior and (prior.tag==tag or now-prior.at<2) then return true end
            answered[row.guid]={tag=tag,at=now}
            local known=knowsAreaStun()
            -- Stun-only packets are separate from old broad CC replies.
            if known~=nil then send("Y:"..tag..":"..(known and "1" or "2")) end
        elseif kind=="Y" and ((tag==nonce and queried and now-queried<=20)
            or (tag==observedNonce and observedAt and now-observedAt<=20))
            and (flag=="1" or flag=="2") then
            eligible[row.guid]={ok=flag=="1",at=now}
            return true,true
        end
        return true
    end
    return F
end
-- The extra floor below the original 513px projection does not change saved or shared spot coordinates.
local model=addon.NewEncounterMapModel({
    width=638, height=602, coordinateHeight=513,
    starts={{50.78,56.92},{82.45,85.38},{15.99,26.51},{82.60,27.29},{14.73,90.45}},
})
addon.TwinFangsModel=model
addon.NewEncounterMap({
    model=model, geometry=true, rosterLimit=40, prefix="NET_TF1", ccFilter=newCCFilter(),
    dbKey="twinFangs", storageKey="TwinFangs", frameKey="NEToolsTwinFangs", eventKey="TWIN_FANGS",
    name="Twin Fangs Map", command="twinfangs", art="TwinFangsArena",
})
