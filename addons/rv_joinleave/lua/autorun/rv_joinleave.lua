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
gameevent.Listen("player_connect_client")
hook.Add("player_connect_client", "ConnectMessage", function(data)
    MsgC(JoinColor, "Player " .. data.name .. " has joined the game " .. "( " .. data.networkid .. " )\n")
    if CLIENT then --
        UserIDToData[data.userid] = UserIDToData[data.userid] or {}
        UserIDToData[data.userid]["Nick"] = data.name
        UserIDToData[data.userid]["SteamID32"] = data.networkid
        UserIDToData[data.userid]["IsBot"] = tobool(data.bot)
        chat.AddText(JoinColor, "Player " .. data.name .. " has joined the game " .. "( " .. data.networkid .. " )")
    end
end)

gameevent.Listen("player_activate")
hook.Add("player_activate", "SpawnMessage", function(data)
    if CLIENT and not IsValid(LocalPlayer()) then -- called too early, on initial spawn
        return
    end

    local DataTable = (CLIENT and UserIDToData[data.userid]) or nil
    local IsBot = (CLIENT and UserIDToData[data.userid]["IsBot"])
    PrintTable(DataTable)
    if IsBot == true then 
        return
    end

    if CLIENT and not IsValid(Player(data.userid)) then --  likely called during a transition, let the server handle it
        return
    end

    local Nick = (CLIENT and DataTable and DataTable["Nick"]) or Player(data.userid):Nick()
    local SteamID32 = (CLIENT and DataTable and DataTable["SteamID32"]) or Player(data.userid):SteamID()
    if CLIENT and GetConVar("rv_joinleave_use_steam_nicknames"):GetBool() == true then
        local FriendNickname = steamworks.GetPlayerName(util.SteamIDTo64(SteamID32))
        if FriendNickname and FriendNickname ~= "[unknown]" and FriendNickname ~= "" and FriendNickname ~= Nick then --
            Nick = FriendNickname .. "*"
        end
    end

    MsgC(JoinColor, "Player " .. Nick .. " has spawned " .. "( " .. SteamID32 .. " )\n")
    if CLIENT then
        chat.AddText(JoinColor, "Player " .. Nick .. " has spawned " .. "( " .. SteamID32 .. " )")
        ----
        if GetConVar("rv_joinleave_joinsound_enable"):GetBool() == true then --
            surface.PlaySound(GetConVar("rv_joinleave_joinsound"):GetString())
            if GetConVar("rv_joinleave_joinsound_flash"):GetBool() == true and not system.HasFocus() then -- 
                system.FlashWindow()
            end
        end
    end
end)

hook.Add("PlayerInitialSpawn", "SpawnMessage", function(ply, trans)
    local SpawnMessageTable = {JoinColor, "Player " .. ply:Nick() .. " has spawned " .. "( " .. ply:SteamID() .. " )"}
    if ply:IsBot() == true then -- bots dont run player_activate, so it has to be handled serverside
        ColoredChatPrint(SpawnMessageTable)
    else -- so ply knows that they spawned (kind of useful info)
        ColoredChatPrint(SpawnMessageTable, ply)
    end

    if trans ~= true then return end
    ColoredChatPrint(SpawnMessageTable) -- if the player spawned from a transition they won't have the player's nick OR datatable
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
