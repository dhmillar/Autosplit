local _, addon = ...
-- Class capability is a fallback, not proof of somebody else's active talents.
-- Area stuns, fears, disorients, roots and knock-ups; not single-target kicks,
-- ordinary slows, PvP-only talents, or whether a spell is off cooldown.
local classCC={
    WARRIOR={"Shockwave / Intimidating Shout",46968,5246},
    WARLOCK={"Shadowfury / Howl of Terror",30283,5484},
    MONK={"Leg Sweep",119381},
    SHAMAN={"Capacitor Totem",192058},
    DEMONHUNTER={"Chaos Nova / Sigil of Misery",179057,207684},
    DEATHKNIGHT={"Blinding Sleet",207167},
    PRIEST={"Psychic Scream",8122},
    PALADIN={"Blinding Light",105421},
    MAGE={"Dragon's Breath / Ring of Frost",31661,113724},
    DRUID={"Incapacitating Roar / Mass Entanglement",99,102359},
    EVOKER={"Tail Swipe / Wing Buffet",368970,357214},
    HUNTER={"Binding Shot",109248},
    -- Blizzard restored area Blind via Airborne Irritant in 12.0.5.
    ROGUE={"Blind with Airborne Irritant",200733},
}
local racialCC={Tauren={"War Stomp",20549},HighmountainTauren={"Bull Rush",255654},
    Dracthyr={"Wing Buffet",357214}}
local areaCC={}
for _,entry in pairs(classCC) do
    for i=2,#entry do areaCC[#areaCC+1]=entry[i] end
end
for _,entry in pairs(racialCC) do areaCC[#areaCC+1]=entry[2] end

local function checkKnown(api,id,bank)
    if not api then return end
    local ok,known
    if bank~=nil then ok,known=pcall(api,id,bank) else ok,known=pcall(api,id) end
    if ok and (not issecretvalue or not issecretvalue(known)) and type(known)=="boolean" then return known end
end
local function knowsAreaCC()
    local book=C_SpellBook
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local uncertain
    for _,id in ipairs(areaCC) do
        local known
        if bank~=nil and book then known=checkKnown(book.IsSpellKnown,id,bank) end
        if known==true then return true end
        local player=checkKnown(IsPlayerSpell,id)
        if player==true then return true end
        if known~=false and player~=false then uncertain=true end
    end
    if not uncertain then return false end
end
local function classAbility(row)
    return classCC[row.class] or racialCC[row.race]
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
        if row.own then return knowsAreaCC() end
        local record=eligible[row.guid]
        if record and GetTime()-record.at<=70 then return record.ok end
    end
    function F.Allows(row,includePossible)
        if row.absent then return false end
        local known=confirmed(row)
        if known~=nil then return known end
        return includePossible==true and (classAbility(row)~=nil or not row.class)
    end
    function F.Explain(row)
        if row.absent then return end
        local known=confirmed(row)
        if known==true then return "AoE CC: learned ability confirmed.", true end
        if known==false then return "AoE CC: no learned ability reported.", false end
        local ability=classAbility(row)
        if ability then return "Possible AoE CC: "..ability[1].." (talents not verified).", false end
        return "AoE CC: class or talents unavailable.", false
    end
    function F.Query(send,force)
        local now=GetTime()
        if queried and now-queried<(force and 3 or 30) then return end
        serial=(serial+1)%1000
        nonce=tostring(math.random(100000,999999)*1000+serial)
        queried=now
        send("Q:"..nonce)
    end
    function F.Incoming(message,row,canAsk,send)
        local kind,tag,flag=message:match("^([QC]):(%d+):?(%d?)$")
        if not kind then return false end
        if not row or row.own or #tag~=9 then return true end
        local now=GetTime()
        if kind=="Q" and flag=="" and canAsk then
            -- Read-only viewers can use replies to an authenticated raid
            -- officer's query. They still do not send their own queries.
            observedNonce,observedAt=tag,now
            if InCombatLockdown() then return true end
            local prior=answered[row.guid]
            if prior and (prior.tag==tag or now-prior.at<2) then return true end
            answered[row.guid]={tag=tag,at=now}
            local known=knowsAreaCC()
            -- 1 is backward-compatible positive proof. 2 means a negative
            -- from the updated ability table. Old 0 meant an incomplete scan.
            if known~=nil then send("C:"..tag..":"..(known and "1" or "2")) end
        elseif kind=="C" and ((tag==nonce and queried and now-queried<=20)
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
