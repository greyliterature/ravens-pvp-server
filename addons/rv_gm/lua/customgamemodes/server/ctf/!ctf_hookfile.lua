local GamemodeData = include("../../gamemodedata.lua")
if not GamemodeData[game.GetMap()] then --
    return false, "There is no Gamemode data for this map"
end

if not GamemodeData[game.GetMap()].Flags then --
    return false, "There is no Flags data for this map"
end
