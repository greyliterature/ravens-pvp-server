--[[---------------------------------------------------
    Shared ULX, https://github.com/CFC-Servers/map_vote/blob/5e6f3bf828dcfc17c9bfd3ad6a460e5ea0670ed5/lua/mapvote/server/modules/rtv.lua#L4
-----------------------------------------------------]]
if SERVER then AddCSLuaFile("mapvote_includes/ulx_mapvote.lua") end
hook.Add("InitPostEntity", "RemoveULXVotemap", function()
    if SERVER then
        if not ULib or not ulx then return end
        for k, v in pairs(ulx.cmdsByCategory["Voting"]) do
            if v.cmd == "ulx votemap" then ulx.cmdsByCategory["Voting"][k] = nil end
        end

        ULib.removeSayCommand("!votemap")
    end

    include("mapvote_includes/ulx_mapvote.lua")
end)

--[[---------------------------------------------------
    Debug vgui
-----------------------------------------------------]]
local debugvgui = false
local mapvote_colortable = nil
if CLIENT and debugvgui == true then
    mapvote_colortable = {}
    mapvote_colortable.color_red = Color(255, 0, 0)
    mapvote_colortable.color_blue = Color(0, 0, 255)
    mapvote_colortable.color_yellow = Color(255, 255, 0)
    mapvote_colortable.color_transparentishpurple = Color(255, 0, 255, 0)
end

--[[---------------------------------------------------
    mapvote_categories
-----------------------------------------------------]]
if SERVER then AddCSLuaFile("mapvote_includes/mapvote_categories.lua") end
--[[---------------------------------------------------
    Shared Modifiers
-----------------------------------------------------]]
if SERVER then
    AddCSLuaFile("mapvote_includes/mapvote_modifiers.lua")
    if file.IsDir("mapvote", "DATA") == false then -- 
        file.CreateDir("ravens/mapvote")
    end
end

local Modifiers = nil
local function UpdateModifiers()
    local oldIncludingForReferencing = _G["IncludingForReferencing"]
    _G["IncludingForReferencing"] = true
    Modifiers = include("mapvote_includes/mapvote_modifiers.lua")
    _G["IncludingForReferencing"] = oldIncludingForReferencing
    for _, tbl in ipairs(Modifiers) do
        if not tbl["SubChoices"]["None"] then tbl["SubChoices"]["None"] = "" end
    end
end

UpdateModifiers()
include("mapvote_includes/mapvote_modifiers.lua")
--[[---------------------------------------------------
    Inits
-----------------------------------------------------]]
if SERVER then
    MapVote = {
        IsInProgress = false,
        IsVoteDeferred = false,
        QueuedVoteTime = 1,
        DefaultDuration = 60,
        CurrentEndDate = 0,
        Config = {
            BlacklistedMaps = {
                ["test_hardware"] = true,
                ["gm_construct"] = true,
                ["gm_flatgrass"] = true,
                ["dm_overwatch"] = true,
                ["dm_resistance"] = true,
                ["dm_runoff"] = true,
            }
        },
        AutoRTVTime = 7200,
        UniversalRateLimit = 0.1,
        VoteCancelRatio = 0.75,
        TrackingTables = {
            PlayerVotes = {},
            PlayerSkipVotes = {},
            MapDict = {},
        },
        GracePeriod = 5.0,
    }

    if MapVote.IsInProgress then -- cancel early if possible to get rid of autorefresh issues
        MapVote.FinishVote("")
    end

    SetGlobal3("Float", "MapVote_Config_GracePeriod", MapVote.GracePeriod)
    SetGlobal3("Float", "MapVote_Config_VoteCancelRatio", MapVote.VoteCancelRatio)
    SetGlobal3("Float", "MapVote_Config_UniversalRateLimit", MapVote.UniversalRateLimit)
elseif CLIENT then
    MapVote = {
        TrackingTables = {
            PlayerVotes = {},
            CategoryVotes = {},
            MapDict = {},
            MapVoteWinnersTable = {},
        }
    }
end

--[[---------------------------------------------------
    Some shared stuff (move more things here later)
-----------------------------------------------------]]
function table.DestroyValues(tbl) -- because i need the string keys of MapVote.TrackingTable to be preserved, but still need to clear the tables
    for k, _ in pairs(tbl) do
        tbl[k] = {}
    end
end

function MapVote.ResetVotes()
    table.DestroyValues(MapVote.TrackingTables)
    if SERVER then MapVote.ResetGlobal3Vars() end
end

--[[---------------------------------------------------
    Rest
-----------------------------------------------------]]
if SERVER then
    function MapVote.DeferVote(time, err) -- this is used when a vote is started in the middle of something important, like duels. it will then be started when everything is in order using mapvote.releasequeue()
        MapVote.IsVoteDeferred = true
        MapVote.DeferredVoteTime = time
        if err then
            PrintMessage(HUD_PRINTTALK, "Map vote deferred")
            return
        end
    end

    function MapVote.ReleaseQueue()
        MapVote.StartVote(MapVote.DeferredVoteTime)
    end

    local function AutoVoteNone(ply)
        for _, tbl in ipairs(Modifiers) do
            local ModifierTitle = tbl["Title"]
            MapVote.SetPlayerVotedForModifier(ply, ModifierTitle, "None")
        end
    end

    function MapVote.StartVote(time)
        if #player.GetAll() == 0 then return end
        table.DestroyValues(RTV.TrackingTables)
        timer.Remove("MapVote_VoteChanging_GracePeriod")
        local ShouldDeferVote, err = hook.Run("MapVote_ShouldDeferVote")
        if ShouldDeferVote == true then
            MapVote.DeferVote(time, err)
            return
        end

        --
        MapVote.IsVoteDeferred = nil
        file.Write("mapvote/modifiers.txt", "") -- empty file so initpostentity isnt run old modifiers 
        MapVote.ResetVotes()
        for _, ply in player.Iterator() do
            AutoVoteNone(ply)
        end

        local TimeString = os.date("%H:%M:%S", os.time())
        print("MapVote: Starting at " .. CurTime() .. ", " .. TimeString)
        time = time or MapVote.DefaultDuration
        local EndDate = CurTime() + time
        timer.Create("MapVote_VoteFinishTimer", time, 1, function()
            if not MapVote.IsInProgress then return end
            MapVote.FinishVote()
            return
        end)

        MapVote.CurrentEndDate = EndDate
        MapVote.IsInProgress = true
        SetGlobal3("Float", "MapVote_VoteDate", EndDate)
        MapVote.SendMapList()
        print("MapVote: Starting vote that ends in " .. string.NiceTime(EndDate - CurTime()))
        timer.Simple(0, function()
            --
            ChatPrintColor({"COLOR_CSGO_VERYGREEN", "Map vote started"})
        end)
    end

    function MapVote.Start(time)
        MapVote.StartVote(time)
    end

    --timer.Simple(0, function() MapVote.StartVote() end)
    function MapVote.SetAutoRTVTimer(time)
        time = time or MapVote.AutoRTVTime
        local NiceTime = string.NiceTime(time)
        timer.Create("MapVote_AutoRTVTimer", time, 0, function()
            if MapVote.IsInProgress == true then -- in case someone configs it stupidly
                print("MapVote: Map vote already in progress, not autoRTVing")
                return
            end

            PrintMessage(HUD_PRINTTALK, "Changing maps as we've been on the same map for " .. NiceTime)
            MapVote.StartVote()
        end)

        print("MapVote: Made AutoRTVTimer, time: " .. NiceTime)
    end

    if MapVote.AutoRTVTime then --
        MapVote.SetAutoRTVTimer()
    end

    --[[
    local VoterTestTable = {
        ["Bob"] = "gm_construct",
        ["Billy"] = "gm_construct",
        ["Joe"] = "gm_flatgrass",
        ["Rachel"] = "gm_flatgrass",
        ["Johny"] = "test_hardware"
    }
    --]]
    --[[
    [1] = {
        ["Title"] = "Gamemode",
        ["SubChoices"] = {"Clan arena", "Capture the flag", "King of the Hill"},
        ["Voters"] = {},
    },
    [2] = {
        ["Title"] = "Branch",
        ["SubChoices"] = {"Test"},
        ["Voters"] = {}
    }
    --]]
    function MapVote.GetSubChoiceModifierName(SubChoiceName)
        for _, tbl in ipairs(Modifiers) do
            local Title = tbl["Title"]
            if tbl["SubChoices"][SubChoiceName] then return Title end
        end
    end

    function MapVote.GetWinningSubChoice(modifiername)
        local counts = {}
        if not MapVote.TrackingTables.ModifierVotes then return end
        for _, tbl in pairs(MapVote.TrackingTables.ModifierVotes) do
            local VotedForSubChoice = tbl[modifiername]
            if VotedForSubChoice then counts[VotedForSubChoice] = (counts[VotedForSubChoice] or 0) + 1 end
        end

        local Scores = {}
        for _, tbl in pairs(MapVote.TrackingTables.ModifierVotes) do
            local VotedForSubChoice = tbl[modifiername]
            if VotedForSubChoice then Scores[VotedForSubChoice] = (Scores[VotedForSubChoice] or 0) + 1 end
        end

        local RankedScores = {}
        for subchoice, score in pairs(Scores) do
            RankedScores[#RankedScores + 1] = {
                subchoice = subchoice,
                score = score
            }
        end

        table.sort(RankedScores, function(a, b)
            --
            return a.score > b.score
        end)

        local WinningSubChoices = {}
        local HighestScore = (RankedScores[1] and RankedScores[1].score) or 0
        for i = 1, #RankedScores do -- allow ties
            local subchoice = RankedScores[i].subchoice
            local score = RankedScores[i].score
            if score < HighestScore then break end
            WinningSubChoices[#WinningSubChoices + 1] = subchoice
        end
        return WinningSubChoices
    end

    function MapVote.GetWinningMap() -- this is inefficient (but it doesn't really matter)
        local VoterList = VoterTestTable or MapVote.GetVoterList()
        if not VoterList or table.Count(VoterList) == 0 then
            print("MapVote: GetWinningMap(): no one voted!!!")
            return
        end

        local Scores = {}
        for _, mapname in pairs(VoterList) do
            Scores[mapname] = (Scores[mapname] or 0) + 1
        end

        local RankedScores = {}
        for mapname, score in pairs(Scores) do
            RankedScores[#RankedScores + 1] = {
                mapname = mapname,
                score = score
            }
        end

        table.sort(RankedScores, function(a, b)
            --
            return a.score > b.score
        end)

        local WinningMaps = {}
        local HighestScore = RankedScores[1].score
        for i = 1, #RankedScores do -- allow ties
            local mapname = RankedScores[i].mapname
            local score = RankedScores[i].score
            if score < HighestScore then break end
            WinningMaps[#WinningMaps + 1] = mapname
        end
        return WinningMaps
    end

    local FALLBACK_VALUE = 93959132595
    local function ResetModifierNetworkedVars(autorefresh)
        for _, tbl in ipairs(Modifiers) do
            local ModifierTitle = tbl["Title"]
            local SubChoices = tbl["SubChoices"]
            for SubChoice, _ in pairs(SubChoices) do
                if not autorefresh and GetGlobal3("MapVote_Modifier_" .. ModifierTitle .. "_" .. SubChoice, FALLBACK_VALUE) == FALLBACK_VALUE then continue end
                print("Reset global3 for " .. ModifierTitle .. "_" .. SubChoice)
                SetGlobal3("Int", "MapVote_Modifier_" .. ModifierTitle .. "_" .. SubChoice, 0)
            end
        end
    end

    if CurTime() > 15 then -- this is for autorefresh
        ResetModifierNetworkedVars(true)
    end

    function MapVote.ResetGlobal3Vars()
        SetGlobal3("Int", "MapVote_NumberOfCancellers", 0)
        ResetModifierNetworkedVars()
    end

    function MapVote.CancelVote(CanceledMessage)
        MapVote.IsInProgress = false
        SetGlobal3("Float", "MapVote_VoteDate", 0) -- 0 inferred by client as basically not in progress
        --
        net.Start("MapVote_VoteEnded")
        net.WriteBool(true)
        net.Broadcast()
        --
        if CanceledMessage then --
            PrintMessage(HUD_PRINTTALK, CanceledMessage)
            timer.Remove("MapVote_VoteChanging_GracePeriod")
            timer.Remove("MapVote_VoteFinishTimer")
            SetGlobal3("Float", "MapVote_VoteDate", 0) -- 0 inferred by client as basically not in progress
            return
        end
    end

    function MapVote.Cancel() -- alias for stopmapvote ulx command
        MapVote.CancelVote()
    end

    util.AddNetworkString("MapVote_VoteEnded")
    function MapVote.FinishVote()
        if not MapVote.IsInProgress then -- does this check even matter 
            return
        end

        local PlayableMaps = MapVote.GetMapList()
        local FallbackMap = PlayableMaps[math.random(1, #PlayableMaps)]
        local WinningMaps = MapVote.GetWinningMap() -- its a table, since there can be ties
        local RandomWinningMap = (WinningMaps and WinningMaps[math.random(1, #WinningMaps)]) or nil
        local MapChangeText = "MapVote: " .. ((RandomWinningMap == nil and "Falling back ") or "Changing ") .. "map to " .. (RandomWinningMap or FallbackMap)
        local DecidedMap = RandomWinningMap or FallbackMap
        SetGlobal3("String", "MapVote_WinningMap", DecidedMap)
        print(MapChangeText)
        PrintMessage(HUD_PRINTTALK, MapChangeText)
        --net.WriteString(RandomWinningMap or FallbackMap or "") -- this isnt necessary
        local ModifierTableForJSON = {}
        for _, tbl in ipairs(Modifiers) do
            local modifiername = tbl["Title"]
            local WinningSubChoices = MapVote.GetWinningSubChoice(modifiername)
            local RandomWinningSubChoice = (WinningSubChoices and WinningSubChoices[math.random(1, #WinningSubChoices)]) or ""
            local SubChoiceToInternalName = tbl["SubChoices"][RandomWinningSubChoice]
            print("MapVote: Winning subchoice for modifier " .. modifiername .. ": " .. RandomWinningSubChoice .. ", Internal name: " .. (SubChoiceToInternalName or ""))
            ModifierTableForJSON[modifiername] = SubChoiceToInternalName
        end

        print("MapVote: Grace period ending in " .. string.NiceTime(MapVote.GracePeriod))
        timer.Create("MapVote_VoteChanging_GracePeriod", MapVote.GracePeriod, 1, function()
            if not MapVote.IsInProgress then return end
            local TrulyFinishedText = "Changing map, " .. DecidedMap
            PrintMessage(HUD_PRINTTALK, TrulyFinishedText)
            MapVote.IsInProgress = false
            SetGlobal3("Float", "MapVote_VoteDate", 0) -- 0 inferred by client as basically not in progress
            file.Write("mapvote/modifiers.txt", util.TableToJSON(ModifierTableForJSON))
            RunConsoleCommand("changelevel", DecidedMap)
        end)
    end

    MapVote._maps = nil
    function MapVote.GetMapList() -- from cfc version
        --[[
        -- edit 2: there is not much reason to do this, let the server lag a little
        if MapVote._maps then -- edit 1: this return might be a bad idea if there are hotloaded maps, we will hve to see
            --return MapVote._maps
        end
        --]]
        local maps = file.Find("maps/*.bsp", "GAME") -- make this include hotloaded too, and make that its own category
        local ValidMaps = {}
        for _, map in ipairs(maps) do
            local Subbed = map:sub(1, -5) -- strip .bsp
            if MapVote.Config.BlacklistedMaps[Subbed] then
                print("Not adding " .. map .. " to map list, blacklisted")
                continue
            end

            ValidMaps[#ValidMaps + 1] = Subbed
        end

        MapVote._maps = ValidMaps
        return ValidMaps
    end

    function MapVote.GetMapDict()
        if table.Count(MapVote.TrackingTables.MapDict) == 0 then
            for _, map in ipairs(MapVote.GetMapList()) do
                MapVote.TrackingTables.MapDict[map] = true
            end
        end
        return MapVote.TrackingTables.MapDict
    end

    util.AddNetworkString("MapVote_SendMapList")
    function MapVote.SendMapList(ply)
        local maps = MapVote.GetMapList()
        net.Start("MapVote_SendMapList")
        net.WriteTable(maps)
        net[(ply and "Send") or "Broadcast"](ply)
    end

    util.AddNetworkString("MapVote_SendVoters")
    function MapVote.SendVoters(ply)
        net.Start("MapVote_SendVoters")
        local NumVoters = table.Count(MapVote.TrackingTables.PlayerVotes)
        net.WriteUInt(NumVoters, 7)
        for plyy, mapname in pairs(MapVote.TrackingTables.PlayerVotes) do
            net.WritePlayer(plyy)
            net.WriteString(mapname)
        end

        net.Send(ply)
    end

    hook.Add("InitPostEntityStarted", "SendMapVoteToNewPlayers", function(ply, _)
        if MapVote.IsInProgress == true then --
            MapVote.SendMapList(ply)
            MapVote.SendVoters(ply)
        end
    end)

    --[[-------------------------------------------------------
        SV NET STUFF
    ---------------------------------------------------------]]
    local PLAYERMETA = FindMetaTable("Player")
    function MapVote.GetVoterList()
        return MapVote.TrackingTables.PlayerVotes
    end

    util.AddNetworkString("MapVote_votemap_announcement")
    function PLAYERMETA:VoteForMap(MapName, RemoveVote)
        if not MapName then
            -- when a bot is kicked without voting for a map, this function errors. it is functionally 
            -- the same by returning anyway, because if the voter didnt vote, there is nothing to remove
            -- so we dont need any special handling
            return
        end

        local CanVoteForMap = hook.Run("MapVote_CanPlayerVoteForMap", self, MapName, RemoveVote)
        if CanVoteForMap == false then return end
        if MapVote.Config.BlacklistedMaps[MapName] then
            error(self:Nick() .. " tried voting for " .. MapName .. ", which is blacklisted")
            return
        end

        if MapVote.IsInProgress ~= true then
            error(self:Nick() .. " tried voting for " .. MapName .. " but there is not vote in progress")
            return
        end

        if not MapVote.GetMapDict()[MapName] then
            error(self:Nick() .. " tried voting for " .. MapName .. " but it is not a valid map")
            return
        end

        hook.Run("MapVote_PlayerVotedForMap", self, MapName, RemoveVote)
        MapVote.TrackingTables.PlayerVotes[self] = (RemoveVote == false and MapName) or nil
        print(self:Nick() .. ((RemoveVote == false and " voted for ") or " cleared vote of ") .. MapName)
        net.Start("MapVote_votemap_announcement")
        net.WriteBool(RemoveVote)
        net.WriteString(MapName)
        net.WritePlayer(self)
        net.Broadcast()
    end

    hook.Add("PlayerDisconnected", "RemoveVoteOnDisconnect", function(ply)
        ply:VoteForMap(MapVote.TrackingTables.PlayerVotes[ply], true)
        MapVote.TrackingTables.PlayerSkipVotes[ply] = nil
        SetGlobal3("Int", "MapVote_NumberOfCancellers", table.Count(MapVote.TrackingTables.PlayerSkipVotes))
        if #player.GetAll() == 0 then MapVote.Cancel() end
        return
    end)

    function MapVote.GetSubChoiceVoteCount(ModifierTitle, SubChoice)
        local count = 0
        for _, tbl in pairs(MapVote.TrackingTables.ModifierVotes) do
            if tbl[ModifierTitle] == SubChoice then count = count + 1 end
        end
        return count
    end

    util.AddNetworkString("MapVote_YouVotedForModifier")
    local function NetworkPlayerVotedForModifier(ply, ModifierTitle, SubChoiceTitle, RemoveVote)
        net.Start("MapVote_YouVotedForModifier")
        -- the modifiertitle and subchoicetitle could be assumed from the client, but that's annoying logic for little gains
        net.WriteString(ModifierTitle)
        net.WriteString(SubChoiceTitle)
        net.WriteBool((RemoveVote == true and true) or false)
        --
        net.Send(ply)
        print("Networked " .. ModifierTitle .. ", " .. SubChoiceTitle .. " to" .. ply:Nick() .. ", remove vote: " .. tostring(RemoveVote))
    end

    MapVote.TrackingTables.ModifierVotes = {}
    local ModifierVoteTimes = {}
    function MapVote.SetPlayerVotedForModifier(ply, ModifierTitle, SubChoiceTitle)
        MapVote.TrackingTables.ModifierVotes[ply] = MapVote.TrackingTables.ModifierVotes[ply] or {}
        --
        local LastSubChoiceVote = MapVote.TrackingTables.ModifierVotes[ply][ModifierTitle]
        local RemoveOrKeepVote = (LastSubChoiceVote ~= SubChoiceTitle and SubChoiceTitle) or nil
        MapVote.TrackingTables.ModifierVotes[ply][ModifierTitle] = RemoveOrKeepVote
        if LastSubChoiceVote then -- the old vote was changed, so send an update annoucnement
            SetGlobal3("Int", "MapVote_Modifier_" .. ModifierTitle .. "_" .. LastSubChoiceVote, MapVote.GetSubChoiceVoteCount(ModifierTitle, LastSubChoiceVote))
        end

        SetGlobal3("Int", "MapVote_Modifier_" .. ModifierTitle .. "_" .. SubChoiceTitle, MapVote.GetSubChoiceVoteCount(ModifierTitle, SubChoiceTitle))
        NetworkPlayerVotedForModifier(ply, ModifierTitle, SubChoiceTitle, (RemoveOrKeepVote == nil and true) or false)
        print(ply:Nick() .. " voted for modifer " .. ModifierTitle .. ", " .. SubChoiceTitle)
    end

    util.AddNetworkString("MapVote_VoteForModifier")
    net.Receive("MapVote_VoteForModifier", function(_, ply)
        ModifierVoteTimes[ply] = ModifierVoteTimes[ply] or 0
        if ModifierVoteTimes[ply] + MapVote.UniversalRateLimit > CurTime() then
            print("MapVote: " .. ply:Nick() .. " modifier vote rate limited")
            return
        end

        ModifierVoteTimes[ply] = CurTime()
        --
        local ModifierTitle = net.ReadString()
        local VotedForSubChoice = net.ReadString()
        local IsValidModifier = false
        for _, tbl in ipairs(Modifiers) do
            if tbl["Title"] == ModifierTitle and tbl["SubChoices"][VotedForSubChoice] then
                IsValidModifier = true
                break
            end
        end

        if IsValidModifier == false then return end
        MapVote.SetPlayerVotedForModifier(ply, ModifierTitle, VotedForSubChoice)
    end)

    util.AddNetworkString("rv_mapvote_vote_map")
    local PlayerVoteTimes = {}
    net.Receive("rv_mapvote_vote_map", function(_, ply)
        PlayerVoteTimes[ply] = PlayerVoteTimes[ply] or 0
        if PlayerVoteTimes[ply] + MapVote.UniversalRateLimit > CurTime() then
            print("MapVote: " .. ply:Nick() .. " vote rate limited")
            return
        end

        PlayerVoteTimes[ply] = CurTime()
        local RemoveVote = net.ReadBool()
        local MapName = net.ReadString()
        ply:VoteForMap(MapName, RemoveVote)
    end)

    util.AddNetworkString("MapVote_VoteToCancel")
    local PlayerSkipVotesRateLimitTracking = {}
    net.Receive("MapVote_VoteToCancel", function(_, ply)
        if not MapVote.IsInProgress then return end
        PlayerSkipVotesRateLimitTracking[ply] = PlayerSkipVotesRateLimitTracking[ply] or 0
        if MapVote.UniversalRateLimit + PlayerSkipVotesRateLimitTracking[ply] > CurTime() then return end
        PlayerSkipVotesRateLimitTracking[ply] = CurTime()
        MapVote.TrackingTables.PlayerSkipVotes[ply] = (MapVote.TrackingTables.PlayerSkipVotes[ply] == nil and true) or nil -- toggle their cancel
        print("MapVote: " .. ply:Nick() .. ((MapVote.TrackingTables.PlayerSkipVotes[ply] == nil and " un") or " ") .. "voted to cancel the vote")
        SetGlobal3("Int", "MapVote_NumberOfCancellers", table.Count(MapVote.TrackingTables.PlayerSkipVotes))
        if table.Count(MapVote.TrackingTables.PlayerSkipVotes) > MapVote.VoteCancelRatio * #player.GetHumans() then --
            MapVote.CancelVote("Map vote finished because " .. table.Count(MapVote.TrackingTables.PlayerSkipVotes) .. " players voted to cancel")
        end
    end)
elseif CLIENT then
    --[[-------------------------------------------------------
        LOGIC / HELPER STUFF
    ---------------------------------------------------------]]
    function MapVote.GetMapList()
        return MapVote.maps
    end

    function MapVote.GetMapDict()
        if not MapVote.TrackingTables.MapDict or #MapVote.TrackingTables.MapDict == 0 then
            for _, map in ipairs(MapVote.GetMapList()) do
                MapVote.TrackingTables.MapDict[map] = true
            end
        end
        return MapVote.TrackingTables.MapDict
    end

    --[[-------------------------------------------------------
        CL NET STUFF
    ---------------------------------------------------------]]
    local PREFIX_NUM_CHARS = string.len("MapVote_Config_")
    hook.Add("Global3VarChanged", "DynamicConfigNetworking", function(VarType, VarIndex, VarNewValue)
        if string.sub(VarIndex, 1, PREFIX_NUM_CHARS) ~= "MapVote_Config_" then return end
        local subbed = string.sub(VarIndex, PREFIX_NUM_CHARS + 1)
        MapVote[subbed] = tonumber(VarNewValue) -- should tonumber this with an if statement probably
    end)

    local function AddNoneSubChoices()
        for _, tbl in ipairs(Modifiers) do
            local ModifierTitle = tbl["Title"]
            MapVote.TrackingTables.MyModifierVotes[ModifierTitle] = "None"
        end
    end

    local EndDate = 0
    function MapVote.StartVote()
        EndDate = GetGlobal3("MapVote_VoteDate", 0)
        MapVote.ResetVotes()
        AddNoneSubChoices()
        if MapVote.ShouldImmediatelyOpenMenu == true then
            print("If you want the menu to not immediattely open, set rv_mapvote_immediatelyopen_on_votestart 0")
            print("If you want to change the menu keybind, change rv_mapvote_menu_keybind")
            MapVote.OpenMenu(EndDate)
        end

        if not system.HasFocus() and MapVote.ShouldFlashIcon == true then --
            system.FlashWindow()
        end

        if MapVote.StartSound ~= "" then --
            surface.PlaySound(MapVote.StartSound)
        end

        hook.Run("MapVote_VoteStarted")
    end

    --[[
    -- this is actually a bad idea, SendMapList should handle this
    hook.Add("InitGlobal3Vars", "InitVoteStatus", function(VarType, VarIndex, VarNewValue)
        if VarIndex ~= "MapVote_VoteDate" then return end
        EndDate = VarNewValue
        if EndDate < CurTime() then -- could be a stale global3 var
            return
        end

        MapVote.StartVote()
    end)
    
    hook.Add("Global3VarChanged", "UpdateVoteStatus", function(VarType, VarIndex, VarNewValue)
        if VarIndex ~= "MapVote_VoteDate" then return end
        EndDate = VarNewValue
        if EndDate < CurTime() then -- could be a stale global3 var
            return
        end

        MapVote.StartVote()
    end)
    --]]
    net.Receive("MapVote_SendMapList", function(_, _)
        local maps = net.ReadTable() -- make this not bad later
        print("MapVote: got maps")
        --PrintTable(maps)
        MapVote.maps = table.ClearKeys(maps)
        MapVote.StartVote()
    end)

    net.Receive("MapVote_VoteEnded", function(_, _)
        local CancelledEarly = net.ReadBool()
        --local WinningMap = net.ReadString() -- this isnt necessary, there is already the MapVoteWinnersTable which tracks winners, so winning map can be inferred from that
        MapVote.FinishVote(CancelledEarly)
    end)

    hook.Add("Global3VarChanged", "ConfigNetworking", function(VarType, VarIndex, VarNewValue)
        if VarIndex ~= "MapVote_NumberOfCancellers" then return end
        MapVote.UpdateCheckBoxes()
    end)

    --local MapToPanels = {}
    local function UpdateMapVoteWinnersTable()
        MapVote.TrackingTables.MapVoteWinnersTable = {}
        for mapname, tbl in pairs(MapVote.TrackingTables.PlayerVotes) do
            local Count = table.Count(tbl)
            if Count == 0 then continue end
            local NewIndex = table.insert(MapVote.TrackingTables.MapVoteWinnersTable, {})
            MapVote.TrackingTables.MapVoteWinnersTable[NewIndex]["Count"] = Count
            MapVote.TrackingTables.MapVoteWinnersTable[NewIndex]["MapName"] = mapname
        end

        table.sort(MapVote.TrackingTables.MapVoteWinnersTable, function(a, b)
            --
            return a.Count > b.Count
        end)
    end

    hook.Add("MapVote_PlayerVotedForMap", "TrackVoterTable", function(ply, RemoveVote, MapName, panelobject)
        MapVote.TrackingTables.PlayerVotes[MapName] = MapVote.TrackingTables.PlayerVotes[MapName] or {}
        for map, tbl in pairs(MapVote.TrackingTables.PlayerVotes) do -- clear the player's other votes, inefficient maybe, but works
            tbl[ply] = nil
        end

        MapVote.TrackingTables.PlayerVotes[MapName][ply] = (RemoveVote == false and true) or nil
        ----
        UpdateMapVoteWinnersTable()
    end)

    net.Receive("MapVote_SendVoters", function(_, _)
        local NumVoters = net.ReadUInt(7)
        for i = 1, NumVoters do
            local ply = net.ReadPlayer()
            local mapname = net.ReadString()
            if IsValid(ply) then -- fullupdates can make them null
                hook.Run("MapVote_PlayerVotedForMap", ply, false, mapname, nil)
            end
        end

        UpdateMapVoteWinnersTable()
    end)

    local SearchResultsDropdown = nil
    hook.Add("MapVote_PlayerVotedForMap", "SetVotersForDropdown", function(ply, RemoveVote, MapName, MapPanel)
        local Categories = {}
        for _, categorytbl in ipairs(MapVote.Categories) do
            local Title = categorytbl["Title"]
            for _, map in ipairs(categorytbl["Maps"]) do
                if map == MapName then Categories[#Categories + 1] = Title end
            end
        end

        if #Categories == 0 then Categories[1] = "Uncategorized" end
        for category, tbl in pairs(MapVote.TrackingTables.CategoryVotes) do
            if tbl[ply] then
                tbl[ply] = nil
                local DropDown = MapVote.DropDowns[category]
                if not IsValid(DropDown) then continue end
                DropDown:SetVoters(table.GetKeys(tbl))
            end
        end

        for _, Title in ipairs(Categories) do
            MapVote.TrackingTables.CategoryVotes[Title] = MapVote.TrackingTables.CategoryVotes[Title] or {}
            MapVote.TrackingTables.CategoryVotes[Title][ply] = (RemoveVote == false and true) or nil
            local DropDown = MapVote.DropDowns[Title]
            if not IsValid(DropDown) then continue end
            if DropDown == SearchResultsDropdown then continue end
            DropDown:SetVoters(table.GetKeys(MapVote.TrackingTables.CategoryVotes[Title]))
        end
    end)

    --[[-------------------------------------------------------
       MISC VGUI STUFF
    ---------------------------------------------------------]]
    local fontCreated = {}
    function MapVote.iconFont(size) -- https://github.com/greyliterature/map_vote/blob/3e18c15656596f705442bc47dc6283f0027ac770/lua/mapvote/client/vgui/map_icon.lua#L6
        -- no smaller  than 10
        size = math.max(size, 10)
        if fontCreated["MapVote_MapIcon" .. size] then return "MapVote_MapIcon" .. size end
        local name = "MapVote_MapIcon" .. size
        surface.CreateFont(name, {
            font = "Roboto",
            size = size,
            weight = 600,
            antialias = true,
            shadow = true,
            outline = false,
        })

        fontCreated[name] = true
        return name
    end

    --[[-------------------------------------------------------
        FRAME STUFF
    ---------------------------------------------------------]]
    function MapVote.FinishVote(CancelledEarly)
        if IsValid(MapVote.Panel) then MapVote.Panel:Remove() end
        --local WinningMap = nil -- make a loop or function or something to assume this, probably look at MapVoteWinnersTable[1]
        --MapVote.Panel.voteArea:Flash( WinningMap  )
        hook.Run("MapVote_VoteFinished", CancelledEarly)
    end

    MapVote.Categories = include("mapvote_includes/mapvote_categories.lua")
    local MyFavoritesDict = {}
    local function ReadFavorites()
        --[[
        -- this doesnt seem necessary
        if table.Count(MyFavoritesDict) > 0 then -- then we've already read the file, so we dont have to read it again
            local MyFavorites = {}
            for mapname, _ in pairs(MyFavoritesDict) do
            end
            return
        end
        --]]
        if file.Exists("ravens/mapvote/mapfavorites.txt", "DATA") then
            local MyFavorites = {}
            MyFavoritesDict = {}
            for _, line in ipairs(string.Explode("\n", file.Read("ravens/mapvote/mapfavorites.txt", "DATA"))) do
                if line == "" then continue end
                if MyFavoritesDict[line] then -- no repeat favorites, fixes dictionary assumptions being wrong sometimes if
                    -- player has multiple favorites of the same map
                    continue
                end

                MyFavorites[#MyFavorites + 1] = line
                MyFavoritesDict[line] = true
            end

            MapVote.Categories[1]["Maps"] = MyFavorites
        else
            file.CreateDir("ravens/mapvote")
            file.Write("ravens/mapvote/mapfavorites.txt", "")
        end
    end

    ReadFavorites()
    local function UpdateFavorites()
        local NewFileContent = ""
        for mapname, _ in pairs(MyFavoritesDict) do
            NewFileContent = NewFileContent .. mapname .. "\n"
        end

        file.Write("ravens/mapvote/mapfavorites.txt", NewFileContent)
    end

    function MapVote.VoteToCancel()
        net.Start("MapVote_VoteToCancel")
        net.SendToServer()
    end

    local TextMargin = ScrW() * 0.0105
    function MapVote.MakeCheckBoxes(parent, numcheckboxes)
        if not IsValid(parent) then return end
        local NumPlayers = math.ceil((MapVote.PlayerCount or #player.GetHumans()) * GetGlobal3("MapVote_Config_VoteCancelRatio", 0.75))
        local CheckBoxesToMake = numcheckboxes or NumPlayers
        local CheckBoxSize = 32
        local CheckBoxSpacing = ScrW() * 0.0075
        local CheckBoxGrid = vgui.Create("SGrid", parent)
        local TotalGridSize = math.max(CheckBoxSize * 3, CheckBoxSize * CheckBoxesToMake + CheckBoxSpacing * CheckBoxesToMake)
        surface.SetFont(MapVote.iconFont(25))
        local TextW, _ = surface.GetTextSize("Space bar - vote to cancel")
        CheckBoxGrid:SetSize(TotalGridSize, CheckBoxSize)
        CheckBoxGrid:SetPos(parent:GetWide() - TextW - TextMargin * 0.5 - TextMargin - TotalGridSize, (parent:GetTall() - CheckBoxSize) * 0.5)
        CheckBoxGrid:SetRowHeight(CheckBoxSize)
        CheckBoxGrid:SetOverallAlignment(SGRID_ALIGN_RIGHT)
        CheckBoxGrid:SetBackgroundColor(color_transparent)
        function CheckBoxGrid.Paint(_, w, h)
            --surface.SetDrawColor(ColorRand())
            --surface.DrawRect(0, 0, w, h)
        end

        MapVote.CheckBoxes = MapVote.CheckBoxes or {}
        for i = #MapVote.CheckBoxes, 1, -1 do
            if IsValid(MapVote.CheckBoxes[i]) then
                MapVote.CheckBoxes[i]:Remove()
                MapVote.CheckBoxes[i] = nil
            end
        end

        MapVote.CheckBoxes = {}
        for i = 1, CheckBoxesToMake do
            local SpacerPanel = vgui.Create("DPanel", parent)
            SpacerPanel:SetSize(CheckBoxSpacing)
            CheckBoxGrid:AddItem(SpacerPanel)
            function SpacerPanel.Paint(_, w, h)
                --surface.DrawRect(0, 0, w, h)
            end

            local CheckBox = vgui.Create("SCheckBox", parent)
            -- this will break at about 21 players, 
            -- the grid has to be resized vertically to account for more players
            -- however, i dont care, as it wont affect me
            local NumberOfCancellers = GetGlobal3("MapVote_NumberOfCancellers", 0)
            CheckBox:SetBool((i <= NumberOfCancellers and true) or false)
            CheckBox:SetWide(CheckBoxSize)
            CheckBox:SetFunction(nil)
            MapVote.CheckBoxes[#MapVote.CheckBoxes + 1] = CheckBox
            CheckBoxGrid:AddItem(CheckBox)
        end
        --MapVote.CheckBoxGrid = CheckBoxGrid
    end

    function MapVote.UpdateCheckBoxes()
        if not MapVote.CheckBoxes or #MapVote.CheckBoxes == 0 then return end
        for i = 1, #MapVote.CheckBoxes do
            if not IsValid(MapVote.CheckBoxes[i]) then continue end
            local NumberOfCancellers = GetGlobal3("MapVote_NumberOfCancellers", 0)
            if i <= NumberOfCancellers then --
                MapVote.CheckBoxes[i]:SetBool(true)
            else
                MapVote.CheckBoxes[i]:SetBool(false)
            end
        end
    end

    gameevent.Listen("player_disconnect")
    hook.Add("player_disconnect", "UpdateCheckboxes", function()
        MapVote.PlayerCount = #player.GetHumans()
        MapVote.MakeCheckBoxes(MapVote.BottomHeader)
    end)

    local OBVIOUSLY_A_FALLBACK_VALUE = -9999
    gameevent.Listen("player_activate")
    hook.Add("player_activate", "UpdateCheckboxes", function()
        local VoteDate = GetGlobal3("MapVote_VoteDate", OBVIOUSLY_A_FALLBACK_VALUE)
        local GracePeriodTime = GetGlobal3("MapVote_Config_GracePeriod", OBVIOUSLY_A_FALLBACK_VALUE)
        if VoteDate + GracePeriodTime < CurTime() then return end
        MapVote.PlayerCount = MapVote.PlayerCount + 1
        MapVote.MakeCheckBoxes(MapVote.BottomHeader)
        UpdateModifiers()
        MapVote.CreateModifierPanels(nil)
    end)

    MapVote.UpdateCheckBoxes()
    function MapVote.IncrementCancelCheckboxes(increment)
        MapVote.NumberOfCancellers = MapVote.NumberOfCancellers + increment
    end

    MapVote.DropDowns = {} -- "category" = panel
    local Voters = {}
    function MapVote.ChangeVote(ply, mapIndex, voteMult)
        if not IsValid(ply) then return end
        if not IsValid(MapVote.Panel) then return end
        local identifier = ply:SteamID64()
        if ply:IsBot() then
            -- dont use steamid object for bots to allow testing UI locally
            identifier = ply
        end

        --if IsValid(MapVote.Panel.OpenGrid) then MapVote.Panel.OpenGrid:SetVote(identifier, mapIndex, voteMult) end
        local currentMaps = MapVote.GetMapList()
        local mapname = currentMaps[mapIndex]
        local category = MapVote.MapToCategory[mapname] or "Uncategorized"
        local CategoryDropDown = MapVote.DropDowns[category]
        print(mapIndex, "HI!")
        local PlayersLastCategoryDropDown = Voters[identifier]
        if IsValid(PlayersLastCategoryDropDown) then PlayersLastCategoryDropDown:RemoveVote(identifier) end
        Voters[identifier] = CategoryDropDown
        CategoryDropDown:SetVote(identifier, mapIndex, voteMult)
    end

    -- for paint functions
    local function DoNothing()
    end

    -- returns n amount of rows required to fit x number of items under constraint y width
    local function CalculateRowCount(squaresize, width, numitems)
        local columncount = math.floor(width / squaresize)
        columncount = math.max(columncount, 1)
        local rowcount = math.ceil(numitems / columncount)
        return rowcount
    end

    local function RemoveInvalidMaps(Maps)
        local MapDict = MapVote.GetMapDict()
        for j = #Maps, 1, -1 do
            local map = Maps[j]
            if not MapDict[map] then --
                print(map .. " isn't valid, removing from table")
                table.remove(Maps, j)
            end
        end
        return Maps
    end

    --[[---------------------------------------------------
        Modifiers
    -----------------------------------------------------]]
    local function VoteForModifier(ModifierTitle, SubChoiceTitle)
        net.Start("MapVote_VoteForModifier")
        net.WriteString(ModifierTitle)
        net.WriteString(SubChoiceTitle)
        net.SendToServer()
    end

    MapVote.TrackingTables.MyModifierVotes = {}
    net.Receive("MapVote_YouVotedForModifier", function(_, _)
        local VotedForModifier = net.ReadString()
        local VotedForSubChoice = net.ReadString()
        local RemoveVote = net.ReadBool()
        MapVote.TrackingTables.MyModifierVotes[VotedForModifier] = (RemoveVote == false and VotedForSubChoice) or nil
    end)

    -- col
    local color_cod_light_black = Color(35, 35, 35, 254)
    local color_cod_black = Color(0, 0, 0, 254)
    local color_cod_lighter_black = Color(0, 0, 0, 200)
    local color_transparentish_black = Color(0, 0, 0, 155)
    local color_green = Color(0, 128, 0)
    local color_yellow = Color(128, 128, 0)
    local color_yellower = Color(255, 255, 0)
    --
    local SixtyFour = ScrH() * 0.059259999 -- basically 64
    local LastModifiers = {}
    function MapVote.CreateModifierPanels()
        for _, Modifier in ipairs(LastModifiers) do
            if IsValid(Modifier) then
                Modifier:Remove()
                continue
            end
        end

        LastModifiers = {}
        local parent = MapVote.ModifierPanelParent
        if not IsValid(MapVote.ModifierPanelParent) then return end
        local SubChoiceDockMarginHoriz = parent:GetWide() * 0.05
        local SubChoiceDockMarginVert = parent:GetTall() * 0.01
        --local ModifierHeaders = {}
        local SubChoiceSpacerPanelSize = ScrW() * 0.005
        --local ModifierTitleTextMargin = ScrW() * 0.01
        local VoterTextMargin = ScrW() * 0.006
        local SubChoiceTextMargin = ScrW() * 0.005
        local ModifierFontSize = 18
        local HeaderMargin = ScrH() * 0.005
        for _, tbl in ipairs(Modifiers) do
            local ModifierTitle = tbl["Title"] or "N/A"
            local SubChoices = tbl["SubChoices"]
            local ModifierHeader = vgui.Create("DPanel", parent)
            ModifierHeader:DockMargin(0, 0, 0, SubChoiceDockMarginVert)
            ModifierHeader:Dock(TOP)
            ModifierHeader:SetWide(parent:GetWide() - SubChoiceDockMarginHoriz)
            LastModifiers[#LastModifiers + 1] = ModifierHeader
            local TotalSubChoiceTextSize = 0
            surface.SetFont(MapVote.iconFont(ModifierFontSize))
            for SubChoice, _ in ipairs(SubChoices) do
                local TextW, _ = surface.GetTextSize(SubChoice)
                TotalSubChoiceTextSize = TotalSubChoiceTextSize + TextW
            end

            local SubChoiceMargin = ScrH() * 0.005
            --local RowCount = CalculateRowCount(TotalSubChoiceTextSize + SubChoiceRowGap + SubChoiceSpacerPanelSize, ModifierHeader:GetWide(), #SubChoices)
            --local SubChoiceHeight = SixtyFour * 0.5
            --local SubChoiceGridHeight = RowCount * SubChoiceHeight + (RowCount - 1) * SubChoiceRowGap + SubChoiceRowGap
            --ModifierHeader:SetTall(SixtyFour + SubChoiceGridHeight + HeaderMargin)
            --ModifierHeader.SubChoicePanels = {}
            local ModifierHeaderHeight = SixtyFour * 0.5
            function ModifierHeader.Paint(_, w, h)
                surface.SetDrawColor(color_black)
                surface.DrawRect(0, 0, w, ModifierHeaderHeight)
                surface.SetDrawColor(color_cod_lighter_black)
                surface.DrawRect(0, 0, w, h)
                draw.SimpleText(ModifierTitle, MapVote.iconFont(25), SubChoiceTextMargin * 0.5, ModifierHeaderHeight - h * 0.03, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
            end

            local SubChoiceGrid = vgui.Create("SGrid", ModifierHeader)
            SubChoiceGrid:SetY(ModifierHeaderHeight + HeaderMargin)
            SubChoiceGrid:SetWide(ModifierHeader:GetWide())
            --SubChoiceGrid:SetOverallAlignment(SGRID_ALIGN_LEFT)
            function SubChoiceGrid.Paint()
            end

            for SubChoiceTitle, _ in pairs(SubChoices) do
                local SubChoiceRect = vgui.Create("DPanel", SubChoiceGrid)
                local SpacerPanel = vgui.Create("DPanel", SubChoiceGrid)
                surface.SetFont(MapVote.iconFont(ModifierFontSize))
                local MainTextW, _ = surface.GetTextSize(SubChoiceTitle .. " - ")
                local CountTextW, _ = surface.GetTextSize("00")
                SubChoiceRect:SetWide(MainTextW + CountTextW + SubChoiceTextMargin + VoterTextMargin)
                SpacerPanel:SetWide(SubChoiceSpacerPanelSize)
                function SpacerPanel.Paint()
                end

                SubChoiceRect.SubChoiceTitle = SubChoiceTitle
                function SubChoiceRect.Paint(self, w, h)
                    local _, HighestSubChoiceVoteCount = nil, -1
                    for SubChoiceName, _ in pairs(SubChoices) do
                        local VoteCount = GetGlobal3("MapVote_Modifier_" .. ModifierTitle .. "_" .. SubChoiceName, 0)
                        if VoteCount == 0 then continue end
                        if VoteCount > HighestSubChoiceVoteCount then --
                            HighestSubChoice, HighestSubChoiceVoteCount = SubChoiceName, VoteCount
                        end
                    end

                    surface.SetDrawColor(color_cod_black)
                    surface.DrawRect(0, 0, w, h)
                    local title = self.SubChoiceTitle
                    local VoteCount = GetGlobal3("MapVote_Modifier_" .. ModifierTitle .. "_" .. SubChoiceTitle, 0)
                    draw.SimpleText(title .. " - ", MapVote.iconFont(ModifierFontSize), SubChoiceTextMargin, h * 0.5, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    local col = ((MapVote.TrackingTables.MyModifierVotes[ModifierTitle] and MapVote.TrackingTables.MyModifierVotes[ModifierTitle] == SubChoiceTitle and ((VoteCount == HighestSubChoiceVoteCount and color_yellower) or color_yellow)) or (VoteCount == HighestSubChoiceVoteCount and color_green)) or color_white
                    draw.SimpleText(VoteCount, MapVote.iconFont(ModifierFontSize), SubChoiceTextMargin + MainTextW, h * 0.5, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                end

                function SubChoiceRect.OnMousePressed(self, keyCode)
                    if keyCode ~= MOUSE_LEFT then return end
                    VoteForModifier(ModifierTitle, self.SubChoiceTitle)
                end

                --ModifierHeader.SubChoicePanels[#ModifierHeader.SubChoicePanels + 1] = SubChoiceRect
                SubChoiceGrid:AddItem(SubChoiceRect)
                SubChoiceGrid:AddItem(SpacerPanel)
                ModifierHeader:SetTall(ModifierHeaderHeight + SubChoiceGrid:GetTall() + HeaderMargin + SubChoiceMargin)
            end
        end
    end

    local IconSize = ScrH() * 0.15
    local RowGap = ScrH() * 0.005
    local HeaderSize = ScrH() * 0.05
    function MapVote.OpenMenu(EndTime)
        ReadFavorites()
        EndTime = EndTime or GetGlobal3("MapVote_VoteDate", 0)
        MapVote.EndTime = EndTime -- is this necessary?
        if IsValid(MapVote.Panel) then
            MapVote.Panel.RemovingFromLUA = true
            MapVote.Panel:Remove()
        end

        MapVote.MenuOpened = true
        local ScreenPanel = vgui.Create("DFrame") -- this is needed to make the search bar editable, sigh
        ScreenPanel:SetSize(ScrW(), ScrH())
        ScreenPanel:SetMouseInputEnabled(true)
        ScreenPanel:ShowCloseButton(false)
        ScreenPanel:SetTitle("")
        ScreenPanel:SetSizable(false)
        ScreenPanel:SetDraggable(false)
        function ScreenPanel.Paint(_, w, h)
            surface.SetDrawColor(color_transparentish_black)
            surface.DrawRect(0, 0, w, h)
        end

        ScreenPanel:MakePopup()
        function ScreenPanel.OnRemove(self)
            if self.RemovingFromLUA == true then -- this fixes the menu being opened from a new vote but the code setting MenuOpened = nil 
                return
            end

            MapVote.MenuOpened = nil
        end

        function ScreenPanel.OnMousePressed(self, _)
            self:Remove()
        end

        timer.Create("AutoRemoveVotePanel", EndTime - CurTime(), 1, function()
            if not IsValid(ScreenPanel) then return end
            print("removing because of autoremover, end time: " .. EndTime)
            ScreenPanel:Remove()
        end)

        MapVote.Panel = ScreenPanel
        local OuterPanel = vgui.Create("DPanel", ScreenPanel)
        -- always make outer panel hold 6 icons + 2 rowgaps to account for horiz sgrid padding 
        -- and 2 headers
        local WinnersHeaderSize = HeaderSize * 0.5
        local MapVotePanelWidth = IconSize * 6 + RowGap * 5 + RowGap * 2
        local ModifiersPanelWidth = ScrW() * 0.2
        OuterPanel:SetSize(MapVotePanelWidth + ModifiersPanelWidth, ScrH() * 0.5 + HeaderSize * 2 + WinnersHeaderSize)
        OuterPanel:Center()
        if debugvgui == true then --
            OuterPanel:SetPos(math.random(0, ScrW()), math.random(0, ScrH()))
        end

        function OuterPanel.Paint(_, _, _)
        end

        local MapVotePanel = vgui.Create("DPanel", OuterPanel)
        MapVotePanel:Dock(LEFT)
        MapVotePanel:SetWide(MapVotePanelWidth)
        local ModifierPanel = vgui.Create("DPanel", OuterPanel)
        ModifierPanel:Dock(LEFT)
        ModifierPanel:SetWide(ModifiersPanelWidth)
        ModifierPanel:SetTall(OuterPanel:GetTall())
        local ModifierPanelDockMarginHoriz = ModifierPanel:GetWide() * 0.05
        local ModifierPanelDockMarginVert = ModifierPanel:GetTall() * 0.01
        local ModifierOutlineWidth = 7
        ModifierPanel:DockPadding(ModifierPanelDockMarginHoriz, ModifierPanelDockMarginVert + ModifierOutlineWidth, ModifierPanelDockMarginHoriz, ModifierPanelDockMarginVert + ModifierOutlineWidth)
        function ModifierPanel.Paint(_, w, h)
            surface.SetDrawColor(color_cod_light_black)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(color_cod_lighter_black)
            surface.DrawOutlinedRect(0, 0, w, h, ModifierOutlineWidth)
        end

        MapVote.ModifierPanelParent = ModifierPanel
        MapVote.CreateModifierPanels()
        local TopHeader = vgui.Create("DPanel", MapVotePanel)
        TopHeader:Dock(TOP)
        TopHeader:SetTall(HeaderSize)
        function TopHeader.Paint(_, w, h)
            local TimeString = os.date("%M:%S", EndTime - CurTime())
            surface.SetDrawColor(color_cod_black)
            surface.DrawRect(0, 0, w, h)
            draw.SimpleText(TimeString, MapVote.iconFont(40), 0 + TextMargin, h * 0.5, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText("Vote new map", MapVote.iconFont(40), w - TextMargin, h * 0.5, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end

        local WinnersHeader = vgui.Create("DPanel", MapVotePanel)
        WinnersHeader:Dock(TOP)
        WinnersHeader:SetTall(WinnersHeaderSize)
        function WinnersHeader.Paint(_, w, h)
            surface.SetDrawColor(color_cod_black)
            surface.DrawRect(0, 0, w, h)
            if #MapVote.TrackingTables.MapVoteWinnersTable == 0 then return end
            local WinnerConcat = ""
            local MAXWINNERS = 3
            for i, tbl in ipairs(MapVote.TrackingTables.MapVoteWinnersTable) do
                if i > MAXWINNERS then break end
                local MapName = tbl["MapName"]
                local Count = tbl["Count"]
                WinnerConcat = WinnerConcat .. MapName .. ": " .. Count .. ((#MapVote.TrackingTables.MapVoteWinnersTable > 1 and ", ") or "")
            end

            draw.SimpleText("Winners: " .. WinnerConcat, MapVote.iconFont(20), 0 + TextMargin, h * 0.5, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end

        --
        local ScrollPanel = vgui.Create("DScrollPanel", MapVotePanel)
        ScrollPanel:Dock(TOP)
        ScrollPanel:SetWide(MapVotePanel:GetWide())
        ScrollPanel:SetTall(ScrH() * 0.5)
        local ScrollCanvas = ScrollPanel:GetCanvas()
        ScrollCanvas:SetTall(20)
        -- SCROLLPANELS HEIGHT IS WRONG. there is a large margin below the bottom dropdown, which is ugly
        local VBar = ScrollPanel:GetVBar()
        VBar.Paint = DoNothing
        VBar.btnGrip.Paint = DoNothing
        VBar.btnDown.Paint = DoNothing
        VBar.btnUp.Paint = DoNothing
        VBar:SetWide(0) -- fixes annoying docking issues
        local VoteFrame = vgui.Create("DPanel", ScrollPanel)
        VoteFrame:SetSize(ScrollPanel:GetWide(), ScrH() * 0.7)
        VoteFrame:SetY(0, 0)
        VoteFrame:CenterHorizontal()
        VoteFrame:Dock(FILL)
        --VoteFrame:MakePopup()
        function VoteFrame.Paint(_, w, h)
            if debugvgui == true then
                surface.SetDrawColor(mapvote_colortable.color_blue)
                surface.DrawRect(0, 0, w, h)
            end

            surface.SetDrawColor(color_cod_light_black)
            surface.DrawRect(0, 0, w, h)
        end

        local TopDropDock = ScrH() * 0.01
        --[[
        local Categories = {}
        for mapIndex, mapName in ipairs(MapVote.GetMapList()) do
            local category = MapVote.MapToCategory[mapName] or "Uncategorized"
            Categories[category] = Categories[category] or {}
            Categories[category][#Categories[category] + 1] = mapName
        end
        --]]
        local UncategorizedMapsDict = {}
        for map, _ in pairs(MapVote.GetMapDict()) do
            UncategorizedMapsDict[map] = true
        end

        local VoteIcons = {}
        local function MakeDropdown(CategoryTitle, Maps)
            local Dropdown = vgui.Create("SDropDown", VoteFrame)
            Dropdown:Dock(TOP)
            Dropdown:SetWide(VoteFrame:GetWide())
            Dropdown:DockMargin(0, 0, 0, TopDropDock)
            Dropdown:SetTall(SixtyFour * 0.5)
            Dropdown:SetCategoryTitle(CategoryTitle)
            Dropdown:SetBackgroundColor(color_cod_lighter_black)
            Maps = RemoveInvalidMaps(Maps)
            if CategoryTitle ~= "Uncategorized" then
                for _, map in ipairs(Maps) do -- removing from uncategorizedmapsdict, which is how Uncategorized dropdown knows what to  put there
                    UncategorizedMapsDict[map] = nil
                end
            else
                local maptbl = {}
                for map, _ in pairs(UncategorizedMapsDict) do
                    maptbl[#maptbl + 1] = map
                    Maps = maptbl
                end
            end

            Dropdown:SetMaps(Maps)
            local QueuedVoters = MapVote.TrackingTables.CategoryVotes[CategoryTitle]
            if QueuedVoters then --
                Dropdown.QueuedVoters = table.GetKeys(QueuedVoters)
            end

            Dropdown.CanExpand = #Maps > 0
            function Dropdown:FullyExpandedHook()
                if IsValid(self.Grid) then return end
                local Grid = vgui.Create("SGrid", self.Drop)
                Grid:SetOverallAlignment(SGRID_ALIGN_LEFT)
                print(RowGap)
                Grid:DockMargin(RowGap, RowGap, 0, RowGap)
                Grid:SetWide(Dropdown:GetWide())
                Grid:Dock(TOP)
                self.Grid = Grid
                function Grid.Paint(_, w, h)
                    if debugvgui == true then
                        surface.SetDrawColor(mapvote_colortable.color_red)
                        surface.DrawRect(0, 0, w, h)
                    end
                end

                if CategoryTitle == "My Favorites" then -- allows favorites table specifically to be dynamic
                    Maps = MapVote.Categories[1]["Maps"]
                end

                for mapindex, mapname in ipairs(Maps) do
                    local SpacerPanel = vgui.Create("DPanel", row)
                    function SpacerPanel.Paint(_, w, h)
                        if debugvgui == true then
                            surface.SetDrawColor(mapvote_colortable.color_yellow)
                            surface.DrawRect(0, 0, w, h)
                        end
                    end

                    SpacerPanel:SetWide(RowGap)
                    local VoteIcon = vgui.Create("SVoteIcon", Grid) -- requires parent only because of autorefresh being annoying
                    VoteIcon:SetMap(mapname)
                    VoteIcon:GetThumbnail()
                    VoteIcons[#VoteIcons + 1] = VoteIcon
                    if MapVote.TrackingTables.PlayerVotes[mapname] then --
                        VoteIcon.QueuedVoters = true
                    end

                    local AlreadyFavorited = MyFavoritesDict[mapname]
                    local NewHeartImage = (not AlreadyFavorited and "icon16/heart_add.png") or "icon16/heart_delete.png"
                    VoteIcon.QueuedHeartImage = NewHeartImage
                    function VoteIcon.OnHeartPress()
                        AlreadyFavorited = MyFavoritesDict[mapname]
                        if AlreadyFavorited == true then -- removing from favorites
                            MyFavoritesDict[mapname] = nil
                            UpdateFavorites()
                            local CurrentlyInFavoritesCategory = CategoryTitle == "My Favorites"
                            if CurrentlyInFavoritesCategory then --
                                local PanelIndex = 2
                                for j, itemtbl in ipairs(Grid.Items) do
                                    local panel = itemtbl[1]
                                    if panel == VoteIcon then
                                        PanelIndex = j
                                        break
                                    end
                                end

                                local LastSpacerPanel = Grid.Items[PanelIndex + 1][1]
                                Grid:RemoveItem(VoteIcon)
                                Grid:RemoveItem(LastSpacerPanel)
                                print("Removed " .. mapname .. " from favorites")
                            end
                        else -- adding to favorites
                            MyFavoritesDict[mapname] = true
                            UpdateFavorites()
                            print("Added " .. mapname .. " to favorites")
                        end

                        ----
                        MapVote.Categories[1]["Maps"] = table.GetKeys(MyFavoritesDict)
                        ----
                        NewHeartImage = (not AlreadyFavorited and "icon16/heart_delete.png") or "icon16/heart_add.png"
                        for _, icon in ipairs(VoteIcons) do
                            if not IsValid(icon) then -- is this possible?
                                continue
                            end

                            if icon:GetMapName() == mapname then icon.Heart:SetImage(NewHeartImage) end
                        end

                        local FavoritesDropDown = MapVote.DropDowns["My Favorites"]
                        if not IsValid(FavoritesDropDown) then return end
                        local FavoriteMaps = MapVote.Categories[1]["Maps"]
                        -- updating the favorites grid live is too annoying to handle
                        FavoriteMaps = RemoveInvalidMaps(FavoriteMaps)
                        FavoritesDropDown:SetMaps(FavoriteMaps) -- the favorites table was updated
                        local NewRowCount = CalculateRowCount(IconSize + RowGap, FavoritesDropDown:GetWide(), #FavoriteMaps)
                        local NewExpandedSize = NewRowCount * IconSize + (NewRowCount - 1) * RowGap + RowGap
                        FavoritesDropDown:SetExpandedSize(NewExpandedSize + FavoritesDropDown:GetMinimizedSize() + RowGap)
                        FavoritesDropDown.CanExpand = #FavoriteMaps > 0
                        if FavoritesDropDown.CanExpand == false then FavoritesDropDown:Minimize() end
                    end

                    if not self.maps[mapname] then continue end
                    self.maps[mapname].panel = VoteIcon
                    --VoteIcon:DownloadMap()
                    VoteIcon:SetSize(IconSize, IconSize)
                    Grid:SetRowHeight(IconSize)
                    Grid:AddItem(VoteIcon)
                    Grid:AddItem(SpacerPanel)
                end

                Grid:Show()
                ScrollCanvas:SetTall(ScrollCanvas:GetTall() + self:GetExpandedSize())
            end

            function Dropdown:FullyMinimizedHook()
                if IsValid(self.Grid) then
                    print("Removed")
                    self.Grid:Remove()
                end

                ScrollCanvas:SetTall(math.max(VoteFrame:GetTall(), ScrollCanvas:GetTall() - self:GetExpandedSize()))
            end
            return Dropdown, Maps
        end

        local function MakeDropdowns()
            for k, dropdown in pairs(MapVote.DropDowns) do
                dropdown:Remove()
            end

            MapVote.DropDowns = {}
            for i, tbl in ipairs(MapVote.Categories) do
                local Title = tbl["Title"]
                local Maps = tbl["Maps"]
                -- Remove invalid maps (the categories are defined by the client technically, so there can be leftover invalid maps)
                local Dropdown, NewMaps = MakeDropdown(Title, Maps)
                MapVote.DropDowns[Title] = Dropdown
                local RowCount = CalculateRowCount(IconSize + RowGap, Dropdown:GetWide(), #NewMaps)
                local ExpandedSize = RowCount * IconSize + (RowCount - 1) * RowGap + RowGap
                Dropdown:SetExpandedSize(ExpandedSize + RowGap)
            end
        end

        MakeDropdowns()
        local BottomHeader = vgui.Create("DPanel", MapVotePanel)
        BottomHeader:Dock(TOP)
        BottomHeader:SetTall(HeaderSize)
        BottomHeader:SetWide(MapVotePanel:GetWide())
        function BottomHeader.Paint(_, w, h)
            surface.SetDrawColor(color_cod_black)
            surface.DrawRect(0, 0, w, h)
            draw.SimpleText("Space bar - vote to cancel", MapVote.iconFont(25), w - TextMargin, h * 0.5, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end

        MapVote.BottomHeader = BottomHeader
        MapVote.MakeCheckBoxes(BottomHeader, math.ceil(#player.GetHumans() * GetGlobal3("MapVote_VoteCancelRatio", 0.75)))
        function ScreenPanel.OnKeyCodePressed(self, keyCode)
            if keyCode == KEY_SPACE then --
                MapVote.VoteToCancel()
            end
        end

        local SearchBar = vgui.Create("DTextEntry", ScreenPanel)
        SearchBar:SetSize(ScrW() * 0.15, ScrH() * 0.04)
        SearchBar:SetFont(MapVote.iconFont(25))
        SearchBar:SetTextColor(color_white)
        SearchBar:SetPlaceholderColor(color_white)
        SearchBar:SetPlaceholderText("Search...")
        function SearchBar.Paint(self, w, h)
            surface.SetDrawColor(color_black)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(color_cod_lighter_black)
            surface.DrawOutlinedRect(0, 0, w, h, 3)
            --[[if self:HasFocus() then
                surface.SetDrawColor(color_dark)
            else
                surface.SetDrawColor(color_black)
            end
            --]]
            if self:GetText() == "" and not self:HasFocus() then
                draw.SimpleText(self:GetPlaceholderText(), self:GetFont(), 0 + w * 0.03, h * 0.5, self:GetPlaceholderColor(), 0, TEXT_ALIGN_CENTER)
                return
            end

            self:DrawTextEntryText(self:GetTextColor(), self:GetHighlightColor(), self:GetCursorColor())
        end

        function SearchBar.OnEnter(self, value)
            if IsValid(SearchResultsDropdown) then SearchResultsDropdown:Remove() end
            if value == "" then
                MakeDropdowns()
                return
            end

            for _, dropdown in pairs(MapVote.DropDowns) do
                dropdown:Remove()
            end

            MapVote.DropDowns = {}
            local SearchResultMaps = {}
            for mapindex, mapname in ipairs(MapVote.GetMapList()) do
                if string.find(mapname, value) then --
                    SearchResultMaps[#SearchResultMaps + 1] = mapname
                end
            end

            SearchResultsDropdown = MakeDropdown("Search results", SearchResultMaps)
            local RowCount = CalculateRowCount(IconSize + RowGap, SearchResultsDropdown:GetWide(), #SearchResultMaps)
            local ExpandedSize = RowCount * IconSize + (RowCount - 1) * RowGap + RowGap
            SearchResultsDropdown:SetExpandedSize(ExpandedSize + RowGap)
        end

        local oldPaint = SearchBar.Paint
        local DontPaint = function() return end
        SearchBar.Paint = DontPaint
        timer.Simple(0.01, function()
            if not IsValid(ScrollPanel) then return end
            local BottomHeaderX, BottomHeaderY = BottomHeader:LocalToScreen(0, 0)
            SearchBar:SetPos(BottomHeaderX, BottomHeaderY - SearchBar:GetTall())
            SearchBar.Paint = oldPaint -- make it visible after its setposed, makes it so the timer isnt so noticable
        end)

        hook.Run("MapVote_VotePanelOpened")
    end

    --[[---------------------------------------------------
    Convars 
-----------------------------------------------------]]
    CreateConVar("rv_mapvote_start_sound", "npc/crow/alert1.wav", FCVAR_ARCHIVE, "Sound to play when a mapvote starts. Set to \"\" to turn off.")
    MapVote.StartSound = GetConVar("rv_mapvote_start_sound"):GetString()
    cvars.AddChangeCallback("rv_mapvote_start_sound", function(_, _, new)
        MapVote.StartSound = new
        return
    end, "rv_mapvote_start_sound")

    CreateConVar("rv_mapvote_should_flash_icon", "1", FCVAR_ARCHIVE, "Whether or not to flash the GMod icon when a mapvote starts.")
    MapVote.ShouldFlashIcon = GetConVar("rv_mapvote_should_flash_icon"):GetBool()
    cvars.AddChangeCallback("rv_mapvote_should_flash_icon", function(_, _, new)
        MapVote.ShouldFlashIcon = tobool(new)
        return
    end, "rv_mapvote_should_flash_icon")

    CreateConVar("rv_mapvote_menu_keybind", "F3", FCVAR_ARCHIVE, "The keybind for opening the mapvote menu")
    local MenuKeybind = GetConVar("rv_mapvote_menu_keybind"):GetString()
    local MenuKeybindCode = input.GetKeyCode(MenuKeybind)
    MenuKeybindCode = (MenuKeybindCode == BUTTON_CODE_INVALID and KEY_F3) or MenuKeybindCode
    cvars.AddChangeCallback("rv_mapvote_menu_keybind", function(_, _, new)
        MenuKeybind = new
        MenuKeybindCode = input.GetKeyCode(MenuKeybind)
        MenuKeybindCode = (MenuKeybindCode == BUTTON_CODE_INVALID and KEY_F3) or MenuKeybindCode
        print("Menu bind keycode changed to " .. MenuKeybindCode)
    end, "rv_mapvote_menu_keybind")

    CreateConVar("rv_mapvote_immediatelyopen_on_votestart", "1", FCVAR_ARCHIVE, "Whether or not to immediately open the menu when a map vote starts")
    MapVote.ShouldImmediatelyOpenMenu = GetConVar("rv_mapvote_immediatelyopen_on_votestart"):GetBool()
    cvars.AddChangeCallback("rv_mapvote_immediatelyopen_on_votestart", function(_, _, new)
        MapVote.ShouldImmediatelyOpenMenu = tobool(new)
        return
    end, "rv_mapvote_immediatelyopen_on_votestart")

    --[[---------------------------------------------------
    HUD stuff
-----------------------------------------------------]]
    hook.Add("HUDPaint", "MapVoteBindReminder", function()
        if MapVote.MenuOpened == true then return end
        local VoteDate = GetGlobal3("MapVote_VoteDate", OBVIOUSLY_A_FALLBACK_VALUE)
        local GracePeriodTime = GetGlobal3("MapVote_Config_GracePeriod", OBVIOUSLY_A_FALLBACK_VALUE)
        if VoteDate + GracePeriodTime < CurTime() then return end
        local PastVoteDate = VoteDate < CurTime()
        local GracePeriodText = (PastVoteDate == true and "Switching to: " .. GetGlobal3("MapVote_WinningMap", "N/A") .. "... ") or "Ending in "
        local TrueEndingTime = (PastVoteDate == true and VoteDate + GracePeriodTime - CurTime()) or VoteDate - CurTime()
        draw.SimpleText("Press " .. language.GetPhrase(MenuKeybind) .. " to open the map vote menu", MapVote.iconFont(25), ScrW() * 0.5, ScrH() * 0.05, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(GracePeriodText .. math.Truncate(TrueEndingTime, 1) .. " seconds", MapVote.iconFont(25), ScrW() * 0.5, ScrH() * 0.075, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end)

    hook.Add("PlayerButtonDown", "OpenMapVoteMenu", function(_, button)
        if not IsFirstTimePredicted() then return end
        if GetGlobal3("MapVote_VoteDate", 0) < CurTime() then return end
        if button ~= MenuKeybindCode then return end
        MapVote.OpenMenu(EndDate)
    end)
end

--[[---------------------------------------------------
    RTV system
-----------------------------------------------------]]
if SERVER then
    -- would there be any use in this table being global? probably not
    RTV = {
        Ratio = 0.66,
        TrackingTables = {
            RTVVoters = {} -- internally handled
        },
        RequiredUpTime = 120,
        MinimumPlayers = 2,
    }

    local RTVCommands = {
        ["!rtv"] = true,
        ["rtv"] = true,
        ["!rockthevote"] = true,
        ["rockthevote"] = true,
        ["!changemap"] = true,
    }

    local UnRTVCommands = {
        ["unrtv"] = true,
        ["!unrtv"] = true,
    }

    local function CheckIfRTVFulfilled()
        local RTVFulfilled = table.Count(RTV.TrackingTables.RTVVoters) >= math.ceil(#player.GetHumans() * RTV.Ratio)
        print(table.Count(RTV.TrackingTables.RTVVoters), math.ceil(#player.GetHumans() * RTV.Ratio))
        return RTVFulfilled
    end

    local function UnRTV(ply)
        if not RTV.TrackingTables.RTVVoters[ply] then return end
        RTV.TrackingTables.RTVVoters[ply] = nil
        if MapVote.IsInProgress == true then
            ChatPrintColor({"A mapvote is already in progress"}, ply)
            return
        end

        ChatPrintColor({"COLOR_CSGO_GREEN", "Un-RTVed."}, ply)
    end

    hook.Add("PlayerDisconnected", "MapVote_CheckForRTVOnDisconnect", function(ply)
        RTV.TrackingTables.RTVVoters[ply] = nil
        timer.Simple(0.1, function()
            local ShouldStartMapVote = CheckIfRTVFulfilled()
            if ShouldStartMapVote then
                MapVote.StartVote()
                return
            end
        end)
    end)

    local function VoteForRTV(ply)
        if #player.GetAll() < RTV.MinimumPlayers then
            ChatPrintColor({RTV.MinimumPlayers .. " or more players needed to change maps"}, ply)
            return
        end

        if MapVote.IsInProgress == true then
            ChatPrintColor({"A mapvote is already in progress"}, ply)
            return
        end

        if CurTime() < RTV.RequiredUpTime then
            local NiceTime = string.NiceTime(RTV.RequiredUpTime - CurTime())
            ChatPrintColor({"Cannot change maps for another " .. NiceTime}, ply)
            return
        end

        if RTV.TrackingTables.RTVVoters[ply] then
            ChatPrintColor({"COLOR_CSGO_WHITE", "You have already voted to change the map! Count: ", "(", "COLOR_CSGO_GREEN", table.Count(RTV.TrackingTables.RTVVoters), "COLOR_CSGO_WHITE", " / ", "COLOR_CSGO_GREEN", math.ceil(#player.GetAll() * RTV.Ratio), "COLOR_CSGO_WHITE", ")"}, ply)
            return
        end

        RTV.TrackingTables.RTVVoters[ply] = true
        timer.Simple(0, function() ChatPrintColor({"COLOR_CSGO_WHITE", ply:Nick() .. " has voted to change the map ", "COLOR_CSGO_WHITE", "(", "COLOR_CSGO_GREEN", table.Count(RTV.TrackingTables.RTVVoters), "COLOR_CSGO_WHITE", " / ", "COLOR_CSGO_GREEN", math.ceil(#player.GetAll() * RTV.Ratio), "COLOR_CSGO_WHITE", ")"}) end)
        local ShouldStartMapVote = CheckIfRTVFulfilled()
        if ShouldStartMapVote then
            MapVote.StartVote()
            return
        end
    end

    hook.Add("PlayerSay", "MapVote_RTVSystemCommands", function(ply, text, teamChat)
        local lowercase = string.lower(text)
        local split = string.Split(lowercase, " ") --
        local command = split[1]
        if RTVCommands[command] then
            VoteForRTV(ply)
        elseif UnRTVCommands[command] then
            UnRTV(ply)
        end
    end)

    local ConCommandRateLimit = 1
    local ConCommandRateLimitTracking = {}
    concommand.Add("rtv_start", function(ply, cmd, args, argstr)
        ConCommandRateLimitTracking[ply] = ConCommandRateLimitTracking[ply] or 0
        if ConCommandRateLimitTracking[ply] + ConCommandRateLimit > CurTime() then return end
        ConCommandRateLimitTracking[ply] = CurTime()
        ----
        VoteForRTV(ply)
    end)

    concommand.Add("unrtv", function(ply, cmd, args, argstr)
        ConCommandRateLimitTracking[ply] = ConCommandRateLimitTracking[ply] or 0
        if ConCommandRateLimitTracking[ply] + ConCommandRateLimit > CurTime() then return end
        ConCommandRateLimitTracking[ply] = CurTime()
        ----
        UnRTV(ply)
    end)
elseif CLIENT then
    colortable["color_csgo_white"] = Color(252, 252, 252)
    colortable["color_csgo_green"] = Color(173, 254, 91)
    colortable["color_csgo_verygreen"] = Color(65, 246, 45)
    colortable["color_csgo_purple"] = Color(200, 41, 163)
end
