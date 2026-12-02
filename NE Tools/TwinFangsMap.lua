local _, addon = ...
-- Hard area control only. Check learned spells, not class guesses, PvP-only
-- talents, interrupts, simple slows, cooldown state or resource availability.
-- Ability IDs are deliberately kept out of the raid protocol; only yes/no
-- travels to clients participating in the current raid.
local areaCC={
    46968,5246,           -- Warrior: Shockwave / Intimidating Shout
    5484,30283,           -- Warlock: Howl of Terror / Shadowfury
    119381,              -- Monk: Leg Sweep
    192058,              -- Shaman: Capacitor Totem
    179057,207684,       -- Demon Hunter: Chaos Nova / Sigil of Misery
    207167,              -- Death Knight: Blinding Sleet
    8122,105421,         -- Priest: Psychic Scream; Paladin: Blinding Light
    31661,113724,        -- Mage: Dragon's Breath / Ring of Frost
    99,                  -- Druid: Incapacitating Roar
    368970,             -- Evoker: Tail Swipe
    109248,             -- Hunter: Binding Shot
    20549,255654,       -- Racials: War Stomp / Bull Rush
}
local function knowsAreaCC()
    local book=C_SpellBook
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local api=book and book.IsSpellKnown
    for _,id in ipairs(areaCC) do
        do
            local ok,known
            if api then ok,known=pcall(api,id,bank)
            elseif IsPlayerSpell then ok,known=pcall(IsPlayerSpell,id) end
            if ok and (not issecretvalue or not issecretvalue(known)) and known==true then return true end
        end
    end
    return false
end

local function newCCFilter()
    local eligible,answered={},{}
    local nonce,queried
    local serial=0
    local F={}
    function F.Reset()
        eligible,answered={},{}
        nonce,queried=nil,nil
    end
    function F.Allows(row)
        if row.absent then return false end
        if row.own then return knowsAreaCC() end
        local record=eligible[row.guid]
        return record and record.ok and GetTime()-record.at<=70
    end
    function F.Query(send,force)
        local now=GetTime()
        if queried and now-queried<(force and 3 or 30) then return end
        serial=(serial+1)%1000
        nonce=tostring(math.random(100000,999999)*1000+serial)
        queried=now
        send("Q:"..nonce)
    end
    function F.Incoming(message,row,canAsk,wants,send)
        local kind,tag,flag=message:match("^([QC]):(%d+):?(%d?)$")
        if not kind then return false end
        if not row or row.own or #tag~=9 then return true end
        local now=GetTime()
        if kind=="Q" and flag=="" and canAsk and not InCombatLockdown() then
            local prior=answered[row.guid]
            if prior and (prior.tag==tag or now-prior.at<2) then return true end
            answered[row.guid]={tag=tag,at=now}
            send("C:"..tag..":"..(knowsAreaCC() and "1" or "0"))
        elseif kind=="C" and wants and tag==nonce and queried and now-queried<=20
            and (flag=="1" or flag=="0") then
            local before=F.Allows(row)
            eligible[row.guid]={ok=flag=="1",at=now}
            return true,(not not before)~=(flag=="1")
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
