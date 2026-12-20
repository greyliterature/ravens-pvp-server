local GamemodeData = include("../../gamemodedata.lua")
if not GamemodeData[game.GetMap()] then --
    return false, "There is no Gamemode data for this map"
end

if not GamemodeData[game.GetMap()].Hills then --
    return false, "There is no Hills data for this map"
end
