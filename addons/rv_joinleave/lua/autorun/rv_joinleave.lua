local JoinColor = Color(161, 255, 161, 255)
if CLIENT then
    CreateClientConVar("rv_joinleave_use_steam_nicknames", 1, true, false, "Whether or not to use steam nicknames for friends' joins.", 0, 1)
    CreateClientConVar("rv_joinleave_joinsound_enable", 0, true, false, "Whether or not to play a sound when someone spawns into the server.", 0, 1)
    CreateClientConVar("rv_joinleave_joinsound_flash", 0, true, false, "Whether or not to flash the Gmod icon when someone spawns into the server.", 0, 1)
    CreateClientConVar("rv_joinleave_joinsound", "garrysmod/balloon_pop_cute.wav", true, false, "The sound to play when someone spawns.")
    hook.Add("ChatText", "SuppressJoinLeave", function(index, name, text, type)
        if type == "joinleave" then -- 
            return true
        end
    end)
end

local UserIDToData = {}
gameevent.Listen("player_connect")
hook.Add("player_connect", "ConnectMessage", function(data)
    MsgC(JoinColor, "Player " .. data.name .. " has joined the game " .. "( " .. data.networkid .. " )\n")
    if CLIENT then --
        UserIDToData[data.userid] = UserIDToData[data.userid] or {}
        UserIDToData[data.userid]["Nick"] = data.name
        UserIDToData[data.userid]["SteamID32"] = data.networkid
        chat.AddText(JoinColor, "Player " .. data.name .. " has joined the game " .. "( " .. data.networkid .. " )")
    end
end)

gameevent.Listen("player_activate")
hook.Add("player_activate", "SpawnMessage", function(data)
    if CLIENT and not IsValid(LocalPlayer()) then -- called too early, on initial spawn
        return
    end

    local DataTable = (CLIENT and UserIDToData[data.userid]) or nil
    local Nick = (SERVER and Player(data.userid):Nick()) or (DataTable and DataTable["Nick"]) or Player(data.userid):Nick()
    local SteamID32 = (SERVER and Player(data.userid):SteamID()) or (DataTable and DataTable["SteamID32"]) or Player(data.userid):SteamID()
    if GetConVar("rv_joinleave_use_steam_nicknames"):GetBool() == true then
        local FriendNickname = steamworks.GetPlayerName(util.SteamIDTo64(SteamID32))
        if FriendNickname and FriendNickname ~= "[unknown]" and FriendNickname ~= "" then --
            Nick = FriendNickname .. "*"
        end
    end

    MsgC(JoinColor, "Player " .. Nick .. " has spawned " .. "( " .. SteamID32 .. " )\n")
    if CLIENT then
        chat.AddText(JoinColor, "Player " .. Nick .. " has spawned " .. "( " .. SteamID32 .. " )")
        ----
        if GetConVar("rv_joinleave_joinsound_enable"):GetBool() == true then --
            surface.PlaySound(GetConVar("rv_joinsound"):GetString())
            if GetConVar("rv_joinleave_joinsound_flash"):GetBool() == true and not system.HasFocus() then -- 
                system.FlashWindow()
            end
        end
    end
end)

gameevent.Listen("player_disconnect")
hook.Add("player_disconnect", "DisconnectMessage", function(data)
    MsgC(JoinColor, "Player " .. data.name .. " left the game " .. "(" .. "[ " .. data.networkid .. " ] " .. data.reason .. ")" .. "\n")
    if CLIENT then --
        chat.AddText(JoinColor, "Player " .. data.name .. " left the game " .. "(" .. "[ " .. data.networkid .. " ] " .. data.reason .. ")")
        UserIDToData[data.userid] = nil
    end
    --Player Bot19 left the game (Kicked from server)
end)
