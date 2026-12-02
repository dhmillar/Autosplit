local _, addon = ...
-- The extra floor below the original 513px projection does not change saved or shared spot coordinates.
local model=addon.NewEncounterMapModel({
    width=638, height=602, coordinateHeight=513,
    starts={{50.78,56.92},{82.45,85.38},{15.99,26.51},{82.60,27.29},{14.73,90.45}},
})
addon.TwinFangsModel=model
addon.NewEncounterMap({
    model=model, geometry=true, rosterLimit=40, prefix="NET_TF1",
    dbKey="twinFangs", storageKey="TwinFangs", frameKey="NEToolsTwinFangs", eventKey="TWIN_FANGS",
    name="Twin Fangs Map", command="twinfangs", art="TwinFangsArena",
})
