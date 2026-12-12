local function GetAllSubFiles(directory, path, filetype, subfiles) -- https://wiki.facepunch.com/gmod/Global.include#example
    subfiles = subfiles or {}
    directory = directory .. "/"
    local files, directories = file.Find(directory .. "*", path)
    for _, v in ipairs(files) do
        if string.EndsWith(v, filetype) then --
            subfiles[#subfiles + 1] = directory .. v
        end
    end

    for _, v in ipairs(directories) do
        GetAllSubFiles(directory .. v, path, filetype, subfiles)
    end
    return subfiles
end

rv_GamemodeTimers = {}
function AddGamemodeTimer(timername, timerdelay, timerreps, timerfunc)
    timer.Create(timername, timerdelay, timerreps, timerfunc)
    rv_GamemodeTimers[#rv_GamemodeTimers + 1] = timername
    print("Added timer", timername)
end

function RemoveLastGamemodesTimers()
    if #rv_GamemodeTimers == 0 then return end
    for i = #rv_GamemodeTimers, 1, -1 do
        local name = rv_GamemodeTimers[i]
        timer.Remove(name)
        print("removed timer ", timername)
        rv_GamemodeTimers[i] = nil
    end
end

rv_GamemodeHooks = {}
function AddGamemodeHook(hookname, identifier, func)
    if not hookname then
        error("no hookname")
    elseif not identifier then
        error("no identifier")
    end

    hook.Add(hookname, identifier, func)
    for i = 1, #rv_GamemodeHooks do
        if rv_GamemodeHooks[i][1] == hookname and rv_GamemodeHooks[i][2] == identifier then -- the hook is already in the table, stop spamming entries into the table
            return
        end
    end

    rv_GamemodeHooks[#rv_GamemodeHooks + 1] = {hookname, identifier}
    print("added hook", hookname, identifier)
end

local function RemoveLastGamemodesHooks()
    if #rv_GamemodeHooks == 0 then return end
    for i = #rv_GamemodeHooks, 1, -1 do
        local hookname = rv_GamemodeHooks[i][1]
        local identifier = rv_GamemodeHooks[i][2]
        hook.Remove(hookname, identifier)
        print("removed hook ", hookname, identifier)
        rv_GamemodeHooks[hookname] = nil
    end
end

GamemodeEntities = {}
function RemoveLastGamemodesEntities()
    for i = #GamemodeEntities, 1, -1 do
        if IsValid(GamemodeEntities[i]) then --
            GamemodeEntities[i]:RemoveCallOnRemove("rv_gm.CallOnRemove")
            GamemodeEntities[i]:Remove()
        end

        GamemodeEntities[i] = nil
    end
end

--[[------------------------------
    init 
--------------------------------]]
local path = "customgamemodes/client"
for _, filename in ipairs(GetAllSubFiles(path, "LUA", ".lua")) do
    if SERVER then
        print("AddCSLuaFile(" .. filename .. ")")
        AddCSLuaFile(filename)
    end
end

--[[------------------------------
        SetGamemode
--------------------------------]]
local function CanPlayGamemode(GamemodeName)
    local HookPath = "customgamemodes/server/" .. GamemodeName .. "/" .. "!" .. GamemodeName .. "_hookfile.lua" -- can we play this game?
    if not file.Exists(HookPath, "LUA") then --
        return true, nil
    end

    local ShouldPlayGamemode, err = include(HookPath)
    return ShouldPlayGamemode, err
end

local GamemodeVars = include("customgamemodes/gamemodevars.lua")
rv_gm = rv_gm or {}
rv_gm.CurrentGamemode = "FFA" -- this file shouldnt be included anywhere, so it should be fine to do this on every single run
local VotedForModes = {}
AddCSLuaFile("customgamemodes/gamemodevars.lua")
if SERVER then
    util.AddNetworkString("SendNewGamemode")
    function SetGamemode(NewGamemode, RoundLimit, Ranked)
        for _, ply in player.Iterator() do
            ply.VotedForMode = nil
        end

        VotedForModes = {}
        NewGamemode = string.lower(NewGamemode)
        local InitPath = "customgamemodes/server/" .. NewGamemode .. "/" .. "!" .. NewGamemode .. "_init.lua"
        local CanSetGamemode, err = CanPlayGamemode(NewGamemode)
        if err then PrintMessage(HUD_PRINTTALK, "Can't set gamemode because " .. err) end
        if file.Exists(InitPath, "LUA") and hook.Run("CanPlayGamemode", NewGamemode) ~= false and select(1, CanPlayGamemode(NewGamemode)) ~= false then --
            GamemodeVars.CurrentGamemode[2] = NewGamemode
            SetGlobal3("Bool", "RankedMatch", Ranked == true)
            SetGlobal3("String", "CurrentGamemode", NewGamemode)
            GamemodeVars.RoundLimit[2] = RoundLimit or 10
            GamemodeVars.RankedMatch[2] = Ranked == true
            RemoveLastGamemodesTimers()
            RemoveLastGamemodesHooks()
            RemoveLastGamemodesEntities()
            rv_gm.CurrentGamemode = NewGamemode
            print("Setting gamemode to " .. rv_gm.CurrentGamemode)
            include(InitPath)
        end
    end
    --SetGamemode("ca", 10)
elseif CLIENT then
    local function GamemodeInit()
        RemoveLastGamemodesHooks()
        RemoveLastGamemodesTimers()
        local CurrentGamemode = GetGlobal3("CurrentGamemode", "FFA") --string.lower(GamemodeVars.CurrentGamemode[2])
        local InitPath = "customgamemodes/client/" .. CurrentGamemode .. "/" .. "!" .. CurrentGamemode .. "_init.lua"
        print(InitPath)
        if file.Exists(InitPath, "LUA") then --
            include(InitPath)
        end
    end

    hook.Add("Global3VarChanged", "GamemodeInit", function(VarType, VarIndex, VarNewValue, init)
        if VarIndex ~= "CurrentGamemode" then return end
        GamemodeInit()
    end)
end

--[[------------------------------
    VoteGamemode
--------------------------------]]
local function IsValidGamemode(GamemodeName)
    if not GamemodeName then return false end
    local ValidGamemode = file.IsDir("customgamemodes/server/" .. GamemodeName, "LUA")
    return ValidGamemode
end

local VoteRatio = 0.75
local function CeilInt(x) -- math.ceil does not round up for integers
    return math.floor(x) + 1
end

local ChangeModeRateLimit = 60 -- seconds
local LastModeChange = 0
hook.Add("PlayerSay", "VotemodeCommands", function(sender, text, teamChat)
    text = string.lower(text)
    local exploded = string.Explode(" ", text)
    local command = exploded[1]
    local args = exploded
    if #args > 1 then table.remove(args, 1) end
    table.RemoveByValue(args, "")
    if rv_gm.IsMatchInProgress == true then return end
    if command == "!votemode" and IsValidGamemode(args[1]) == true then --
        if LastModeChange + ChangeModeRateLimit > CurTime() then
            timer.Simple(0, function()
                --
                sender:ChatPrint("Please wait " .. math.floor((LastModeChange + ChangeModeRateLimit) - CurTime()) .. " seconds before voting to change mode.")
            end)
            return
        end

        if #player.GetAll() < 2 then
            timer.Simple(0, function()
                --
                sender:ChatPrint("2 or more players are required to change modes.")
            end)
            return
        end

        local VotedForMode = args[1]
        local ShouldPlayGamemode, err = CanPlayGamemode(VotedForMode)
        if ShouldPlayGamemode == false then
            if err then --
                sender:ChatPrint("Can't vote for this gamemode because " .. err)
            end
            return
        end

        local OldVotedForMode = sender.VotedForMode
        if OldVotedForMode == VotedForMode then return end
        if OldVotedForMode and VotedForModes[OldVotedForMode] then --
            VotedForModes[OldVotedForMode] = VotedForModes[OldVotedForMode] - 1
        end

        sender.VotedForMode = VotedForMode
        VotedForModes[VotedForMode] = (VotedForModes[VotedForMode] or 0) + 1
        local VoteRequirement = CeilInt(VoteRatio * #player.GetAll())
        local ModeVotes = VotedForModes[VotedForMode]
        timer.Simple(0, function()
            --
            PrintMessage(HUD_PRINTTALK, sender:Nick() .. " has voted to change mode to " .. args[1] .. ". (" .. ModeVotes .. " / " .. VoteRequirement .. ")")
        end)

        if VotedForModes[VotedForMode] >= VoteRequirement then --
            VotedForModes[VotedForMode] = 0
            sender.VotedForMode = nil
            LastModeChange = CurTime()
            SetGamemode(VotedForMode, 10)
        end
    end
end)

hook.Add("PlayerDisconnected", "DiscountVotesOnDisconnect", function(ply)
    if ply.VotedForMode and VotedForModes[ply.VotedForMode] then --
        VotedForModes[ply.VotedForMode] = VotedForModes[ply.VotedForMode] - 1
    end

    local team1_players = #team.GetPlayers(1)
    local team2_players = #team.GetPlayers(2)
    if team1_players > 0 and team2_players > 0 then return end
    if rv_gm.CurrentGamemode ~= "FFA" then -- this should check if the team is teambased, checking team1 and team2 players always is not a good idea, (what if its FFAKOTH? what then)
        SetGamemode("FFA")
    end
end)
