local addon = {}
assert(loadfile("SszorakModel.lua"))("Autosplit", addon)
local M = addon.SszorakModel
local function eq(a,b,text) assert(a == b, (text or "") .. " " .. tostring(a) .. " ~= " .. tostring(b)) end
local roster = {}
for i = 1, M.Capacity do roster[i] = {guid = ("Player-1234-%08X"):format(i)} end
local original = M.Reconcile(roster)
eq(original[roster[20].guid].slot,20)
original[roster[1].guid].x = 777
roster[1],roster[20] = roster[20],roster[1]
local layout = M.Reconcile(roster, original)
eq(layout[roster[20].guid].x,777,"Identity, not roster index")
local packets = assert(M.Encode(layout,42))
local pending, result
for i,packet in ipairs(packets) do
    assert(#packet <= 244)
    pending,result = M.Receive(pending,packet,5)
    if i < #packets then eq(result,nil,"No partial commit") end
end
for guid,slot in pairs(layout) do
    eq(result[guid].slot,slot.slot)
    eq(result[guid].x,slot.x)
    eq(result[guid].y,slot.y)
end
pending = M.Receive(nil,packets[1],0)
pending,result = M.Receive(pending,packets[#packets],1)
eq(result,nil,"Missing rows do not commit")
pending = M.Receive(nil,packets[1],0)
for i=2,#packets do pending,result = M.Receive(pending,packets[i],13) end
eq(result,nil,"Expired packets do not commit")
pending = M.Receive(nil,"B:2:1",1)
pending = M.Receive(pending,"D:2:Player-1-01,1,9999,888",2)
eq(pending,nil,"Invalid coordinate aborts")
pending = M.Receive(nil,"B:2:2",1)
pending = M.Receive(pending,"D:2:Player-1-01,1,111,222;Player-1-02,1,333,444",2)
eq(pending,nil,"Duplicate numbered spot aborts")
local reused = M.Reconcile({roster[20],{guid="Player-12-ABCDEF"}}, original)
eq(reused[roster[20].guid].x,777)
eq(reused["Player-12-ABCDEF"].slot,2)


eq(M.DefaultSpot(21),nil,"No 21st marker")
eq(M.Receive(nil,"B:9:21",0),nil,"Oversize network snapshot rejected")
roster[21] = {guid="Player-12-00123456"}
eq(next(M.Reconcile(roster,original)),nil,"Oversize roster not silently truncated")
local name = "ABCDEFGHIJKL"
eq(M.MapLabel(name,.25),"ABCD")
eq(M.MapLabel(name,.60),"ABCDE")
eq(M.MapLabel(name,.70),"ABCDEF")
eq(M.MapLabel(name,.80),"ABCDEFG")
eq(M.MapLabel(name,.90),name)
eq(M.MapLabel("Bob",.25),"Bob")
local umlaut = string.char(195,133)
eq(M.MapLabel("One"..umlaut.."Six",.25),"One"..umlaut)

local playerA,playerB,newPlayer = "Player-123-000000AA","Player-123-000000BB","Player-123-000000CC"
local saved={[playerA]=M.DefaultSpot(5),[playerB]=M.DefaultSpot(17)}
local synced, added=M.SyncRoster({{guid=playerA},{guid=newPlayer}},saved)
eq(added,1)
eq(synced[playerA].slot,5)
eq(synced[newPlayer].slot,17)
eq(synced[playerB],nil)
eq(saved[playerB].slot,17)
local emptyName = M.LayoutName("  ")
eq(emptyName,nil)
eq(M.LayoutName("  Mythic: Run One  "),"Mythic: Run One")
local staged,result,storedName
for _,data in ipairs(M.Encode(saved,192,"Mythic: Run One")) do
    staged,result,storedName=M.Receive(staged,data,9)
end
eq(storedName,"Mythic: Run One")
eq(result[playerB].slot,17)
local identity = {[playerA]={name="Café-HomeRealm",class="PALADIN"},
    [playerB]={name="Absent-OtherRealm",class="MAGE"},
    [newPlayer]={name="Stranger",class="MAGE"}}
local received; staged = nil
for _, packet in ipairs(M.Encode(saved,193,"Full team",identity)) do
    assert(#packet <= 244)
    staged,result,storedName,received = M.Receive(staged,packet,9)
end
eq(received[playerA].name,identity[playerA].name)
eq(received[playerB].class,"MAGE")
eq(received[newPlayer],nil)
eq(M.Member("|Hlink","MAGE"),nil)
staged = nil
for _, packet in ipairs(M.Encode(saved,194,"Full team",identity)) do
    if not packet:match("^I:") then
        staged,result,storedName,received = M.Receive(staged,packet,9)
    end
end
eq(result[playerB].slot,17,"Position packets remain independent of labels")
eq(next(received),nil)

local minX,minY,maxX,maxY=1e9,1e9,0,0
for slot=1,M.Capacity do
    local p=M.DefaultSpot(slot)
    local x,y=M.CanvasPoint(p.x,p.y)
    minX,minY,maxX,maxY=math.min(minX,x),math.min(minY,y),math.max(maxX,x),math.max(maxY,y)
end
local margin = minY - 26.5
for _, other in ipairs({minX-26.5,M.CanvasWidth-maxX-26.5,M.CanvasHeight-maxY-26.5}) do
    assert(math.abs(other-margin)<1,"Map border is not even around the outer circles")
end
