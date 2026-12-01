local addon = {}
assert(loadfile("SszorakModel.lua"))("Autosplit", addon)
local M = addon.SszorakModel
local function eq(a,b,text) assert(a == b, (text or "") .. " " .. tostring(a) .. " ~= " .. tostring(b)) end
local roster = {}
for i = 1, 40 do roster[i] = {guid = ("Player-1234-%08X"):format(i)} end
local original = M.Reconcile(roster)
eq(original[roster[40].guid].slot,40)
original[roster[1].guid].x = 777
roster[1],roster[40] = roster[40],roster[1]
local layout = M.Reconcile(roster, original)
eq(layout[roster[40].guid].x,777,"Identity, not roster index")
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
local reused = M.Reconcile({roster[40],{guid="Player-12-ABCDEF"}}, original)
eq(reused[roster[40].guid].x,777)
eq(reused["Player-12-ABCDEF"].slot,2)
