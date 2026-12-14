colortable = {
    color_white = Color(255, 255, 255),
    color_black = Color(0, 0, 0),
    color_transparentblack = Color(0, 0, 0, 250),
    color_transparentgrey = Color(35, 35, 35, 254),
    color_lightred = Color(230, 0, 0),
    color_red = Color(255, 0, 0),
    color_qlred = Color(83, 33, 34),
    color_qllightred = Color(180, 45, 22),
    color_darkred = Color(229, 0, 70),
    color_transparentdarkred = Color(229, 0, 70, 220),
    color_blue = Color(0, 0, 255),
    color_qlblue = Color(30, 30, 85),
    color_orange = Color(255, 128, 0),
    color_511orange = Color(255, 100, 26),
    color_qlorange = Color(237, 169, 73),
    color_yellow = Color(255, 255, 0),
    color_darkyellow = Color(203, 203, 0),
    color_pickle = Color(199, 219, 156),
    color_lightpickle = Color(239, 249, 196),
    color_watermelon = Color(120, 200, 65),
    color_lightgreen = Color(125, 255, 131),
    color_green = Color(0, 255, 0),
    color_cyan = Color(0, 255, 255, 255),
    color_lightblue = Color(188, 188, 255),
    color_dead = Color(255, 24, 35),
    color_magenta = Color(255, 0, 255),
    color_team = Color(24, 162, 35),
    color_kindared = Color(230, 0, 0),
    color_kindagreen = Color(179, 239, 182),
    rv_outlinescolor = nil
}

if CLIENT then
    hook.Add("InitPostEntity", "GetOutlineColor", function()
        colortable.rv_outlinescolor = string.ToColor(GetConVar("rv_outlinescolor"):GetString())
        cvars.AddChangeCallback("rv_outlinescolor", function(convar_name, value_old, value_new)
            colortable.rv_outlinescolor = string.ToColor(value_new)
            return
        end, "rv_outlinescolor_util")
    end)
end

if SERVER then
    util.AddNetworkString("ChatPrint")
    function ColoredChatPrint(text, ply)
        net.Start("ChatPrint", false)
        net.WriteTable(text)
        if IsValid(ply) then
            net.Send(ply)
        else
            net.Broadcast()
        end
    end
elseif CLIENT then
    net.Receive("ChatPrint", function()
        --
        local Text = net.ReadTable()
        timer.Simple(0, function()
            --
            chat.AddText(unpack(Text))
        end)
    end)
end

--local color_white = Color(255,255,255)
local colors = {
    ["0"] = colortable.color_black,
    ["1"] = colortable.color_red,
    ["2"] = colortable.color_green,
    ["3"] = colortable.color_yellow,
    ["4"] = colortable.color_blue,
    ["5"] = colortable.color_cyan,
    ["6"] = colortable.color_magenta,
    ["7"] = colortable.color_white,
    ["8"] = colortable.color_511orange,
}

function FindColorInText(text, ignorecolor)
    --local SplitText = string.Split(text, "")
    text = utf8.force(text)
    local ColorFound = false
    local ColoredText = {}
    local SplitText = {}
    for _, c in utf8.codes(text) do
        SplitText[#SplitText + 1] = utf8.char(c)
    end

    for i = 1, #SplitText do
        local LastCharacter = SplitText[i - 1]
        local Character = SplitText[i]
        local NextCharacter = SplitText[i + 1]
        if NextCharacter and colors[NextCharacter] and (Character == "^" and string.find(NextCharacter, "%d")) then
            if ignorecolor ~= true then --
                ColoredText[#ColoredText + 1] = colors[NextCharacter]
            end

            ColorFound = true
            continue
        end

        if LastCharacter and colors[Character] and (LastCharacter == "^" and string.find(Character, "%d")) then --
            continue
        end

        ColoredText[#ColoredText + 1] = Character
    end
    return (ColorFound == true and ColoredText) or nil
end

-- part of this function's code is possibly from https://github.com/Be1zebub, but I can't find out which part of it is borrowed, or from what repository. Probably from this repository: https://github.com/Be1zebub/Small-GLua-Things
-- just in case here is the license:
--[[
MIT License

Copyright (c) 2021-2025 Beelzebub

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
-]]
local WebhookRateLimit = 5
local LastTime = 0
local LastAvailableTime = nil
function SendWebhook(WebhookLink, content, WebhookName, ForceOriginalFormatting)
    local toJson = util.TableToJSON(content)
    if ForceOriginalFormatting == nil then toJson = string.Replace(toJson, "`", "\\\\`") end
    if CurTime() > LastTime + WebhookRateLimit then
        LastTime = CurTime()
        print("Sending content to " .. WebhookName)
        reqwest({
            method = "post",
            type = "application/json; charset=utf-8",
            headers = {
                ["User-Agent"] = WebhookName,
            },
            url = WebhookLink,
            body = toJson,
            failed = function(error)
                --
                ErrorNoHalt("SendWebhook HTTP Errored: ", error, "\n")
            end,
            success = function(code, response)
                if code ~= 204 then --
                    ErrorNoHalt("SendWebhook HTTP Errored: ", code, response, "\n")
                end
            end
        })
    else
        LastAvailableTime = (LastAvailableTime and LastAvailableTime + WebhookRateLimit) or (CurTime() + WebhookRateLimit)
        timer.Simple(LastAvailableTime + WebhookRateLimit - CurTime(), function()
            print("Sending content to " .. WebhookName)
            reqwest({
                method = "post",
                type = "application/json; charset=utf-8",
                headers = {
                    ["User-Agent"] = WebhookName,
                },
                url = WebhookLink,
                body = toJson,
                failed = function(error)
                    --
                    ErrorNoHalt("SendWebhook HTTP Errored: ", error, "\n")
                end,
                success = function(code, response)
                    if code ~= 204 then --
                        ErrorNoHalt("SendWebhook HTTP Errored: ", code, response, "\n")
                    end
                end
            })
        end)
    end
end

function GetDeveloperMode()
    return GetConVar("developer"):GetBool() == true
end

QueuedFunctions = {}
function MakeQueue(func, RateLimit, identifier)
    QueuedFunctions[identifier] = QueuedFunctions[identifier] or {}
    QueuedFunctions[identifier].QueueCount = ((QueuedFunctions[identifier].QueueCount and QueuedFunctions[identifier].QueueCount) or 0) + 1
    QueuedFunctions[identifier].LastTime = (QueuedFunctions[identifier].LastTime and QueuedFunctions[identifier].LastTime) or 0
    if CurTime() > QueuedFunctions[identifier].LastTime + RateLimit then
        QueuedFunctions[identifier].LastTime = CurTime()
        QueuedFunctions[identifier].LastAvailableTime = CurTime() + RateLimit
        QueuedFunctions[identifier].QueueCount = QueuedFunctions[identifier].QueueCount - 1
        --print(QueuedFunctions[identifier].QueueCount .. " more queued functions with identifier " .. "\"" .. identifier .. "\"" .. " left.") 
        func()
    else
        QueuedFunctions[identifier].LastAvailableTime = (QueuedFunctions[identifier].LastAvailableTime and QueuedFunctions[identifier].LastAvailableTime + RateLimit) or (CurTime() + RateLimit)
        timer.Simple(QueuedFunctions[identifier].LastAvailableTime + RateLimit - CurTime(), function()
            QueuedFunctions[identifier].QueueCount = QueuedFunctions[identifier].QueueCount - 1
            if GetDeveloperMode() then print(QueuedFunctions[identifier].QueueCount .. " more queued functions with identifier " .. "\"" .. identifier .. "\"" .. " left.") end
            func()
        end)
    end
end

if SERVER or CLIENT and not team.NewGetScore then -- this is just for labelling
    local oldGetScore = team.GetScore
    function team.NewGetScore(teamindex)
        local DoesTeamExist = team.Valid(teamindex)
        if DoesTeamExist == false then
            ErrorNoHaltWithStack("Tried to get score of team index that does not exist! Index: " .. (teamindex or "N/A"))
            return
        end
        return oldGetScore(teamindex)
    end

    team.GetScore = team.NewGetScore
end

if SERVER then
    util.AddNetworkString("SetUpTeam")
    util.AddNetworkString("SendMultipleTeams")
    if not team.NewSetUp then
        local Teams = {}
        local oldTeamSetUp = team.SetUp
        function team.NewSetUp(...)
            local args = {...}
            print(unpack(args))
            oldTeamSetUp(unpack(args))
            Teams[#Teams + 1] = args
            net.Start("SetUpTeam")
            net.WriteUInt(args[1], 16)
            net.WriteString(args[2])
            net.WriteColor(args[3])
            net.WriteBool(args[4])
            net.Broadcast()
        end

        function team.SetUp(...)
            team.NewSetUp(...)
        end
    end

    --team.SetUp(1003, "red", color_white, true)
    function SendTeams(ply)
        if not IsValid(ply) then return end
        timer.Simple(1, function()
            if not IsValid(ply) then return end
            for i, v in pairs(team.GetAllTeams()) do
                local teamnumber = i
                print("Sending " .. ply:Nick() .. " " .. string.format([[team.SetUp(%s, team.GetName(%s), team.GetColor(%s), team.Joinable(%s))]], teamnumber, teamnumber, teamnumber, teamnumber))
                net.Start("SetUpTeam")
                net.WriteUInt(teamnumber, 16)
                net.WriteString(team.GetName(teamnumber))
                net.WriteColor(Color(255, 255, 100, 255), true)
                net.WriteBool(team.Joinable(teamnumber))
                net.Send(ply)
            end
        end)
    end

    local function SendAllTeams(ply)
        net.Start("SendMultipleTeams")
        net.WriteUInt(table.Count(team.GetAllTeams()), 16)
        for i, v in pairs(team.GetAllTeams()) do
            local teamnumber = i
            net.WriteUInt(teamnumber, 16)
            net.WriteString(team.GetName(teamnumber))
            net.WriteColor(team.GetColor(teamnumber), true)
            net.WriteBool(team.Joinable(teamnumber))
        end

        net.Send(ply)
    end

    hook.Add("PlayerInitialSpawn", "SendTeamsOnInitialSpawn", function(ply, trans)
        --
        SendAllTeams(ply)
    end)
end

if CLIENT then
    net.Receive("SendMultipleTeams", function(len, ply)
        local NumberOfKeys = net.ReadUInt(16)
        for i = 1, NumberOfKeys do
            local TeamNumber = net.ReadUInt(16)
            local TeamName = net.ReadString()
            local TeamColor = net.ReadColor()
            local TeamJoinable = net.ReadBool()
            team.SetUp(TeamNumber, TeamName, TeamColor, TeamJoinable)
            print(TeamNumber, TeamName, TeamColor, TeamJoinable)
        end
    end)

    net.Receive("SetUpTeam", function()
        team.SetUp(net.ReadUInt(16), net.ReadString(), net.ReadColor(true), net.ReadBool())
        return
    end)
end

_G["SetGlobal3Vars"] = {} -- shared for SetGlobal3* and GetGlobal3*
function GetGlobal3(VarIndex, Fallback) -- the type probably doesn't matter to exist clientside
    local tbl = _G["SetGlobal3Vars"][VarIndex] -- just value on CLIENT, {VarValue, VarType} on SERVER
    if CLIENT then
        if tbl == nil then return Fallback end
        return tbl
    elseif SERVER then
        if not tbl or tbl[1] == nil then return Fallback end
        return _G["SetGlobal3Vars"][VarIndex][1]
    end
end

local GetBitCount = nil
if SERVER then
    GetBitCount = function(x, IntType)
        if IntType ~= "UInt" and IntType ~= "Int" then return end
        if type(x) ~= "number" then return end
        if x >= 0 and IntType == "UInt" then
            if x == 0 then return 1 end
            return math.floor(math.log(x, 2)) + 1
        elseif x < 0 and IntType == "UInt" then
            ErrorNoHalt("x is not an unsigned integer, but is assigned as such")
        end

        if IntType == "Int" then
            if x == 0 then return 2 end
            return math.floor(math.log(math.abs(x), 2)) + 2
        end
    end

    util.AddNetworkString("Global3VarChange")
    function SetGlobal3(VarType, VarIndex, VarNewValue)
        _G["SetGlobal3Vars"][VarIndex] = {VarNewValue, VarType}
        net.Start("Global3VarChange")
        net.WriteString(VarType)
        net.WriteString(VarIndex)
        local BitCount = ((VarType == "Int" or VarType == "UInt") and GetBitCount(VarNewValue, VarType)) or 0
        net.WriteUInt(BitCount, 6) -- 6, because 5 bits can only go to 31, the UInt and Int can go only up to 32 bits.
        net["Write" .. VarType](VarNewValue, BitCount)
        net.Broadcast()
    end

    --SetGlobal3("Int", "MyCoolInt", 30)
    util.AddNetworkString("InitGlobal3Vars")
    hook.Add("InitPostEntityStarted", "InitGlobal3OnIPE", function(ply)
        net.Start("InitGlobal3Vars")
        local NumberOfKeys = table.Count(SetGlobal3Vars)
        local NumKeysBitCount = GetBitCount(NumberOfKeys, "UInt")
        net.WriteUInt(NumKeysBitCount, 6)
        net.WriteUInt(NumberOfKeys, NumKeysBitCount)
        for VarIndex, tbl in pairs(SetGlobal3Vars) do
            local VarValue = tbl[1]
            local VarType = tbl[2]
            local BitCount = ((VarType == "Int" or VarType == "UInt") and GetBitCount(VarValue, VarType)) or 0
            net.WriteString(VarIndex)
            net.WriteString(VarType)
            net.WriteUInt(BitCount, 6)
            net["Write" .. VarType](VarValue, BitCount)
        end

        net.Send(ply)
    end)

    util.AddNetworkString("Global3VarUnnetwork")
    function UnnetworkGlobal3(VarIndex) -- because every single VarIndex is networked to players on InitPostEntityStarted, it is good practice to destroy unused global3s.
        net.Start("Global3VarUnnetwork")
        net.WriteString(VarIndex)
        net.Broadcast()
        _G["SetGlobal3Vars"][VarIndex] = nil
    end
    --[[
    SetGlobal3("Int", "TestUnnetworking", 1)
    print(GetGlobal3("TestUnnetworking", 2000)) -- output: 1, on client and server
    UnnetworkGlobal3("TestUnnetworking")
    print(GetGlobal3("TestUnnetworking", 2000)) -- output: 2000, client and server
    --]]
elseif CLIENT then
    net.Receive("Global3VarChange", function(len, ply)
        local VarType = net.ReadString()
        local VarIndex = net.ReadString()
        local BitCount = net.ReadUInt(6)
        local VarNewValue = net["Read" .. VarType](BitCount)
        _G["SetGlobal3Vars"][VarIndex] = VarNewValue
        hook.Run("Global3VarChanged", VarType, VarIndex, VarNewValue)
    end)

    net.Receive("InitGlobal3Vars", function(len, ply)
        local NumKeysBitCount = net.ReadUInt(6)
        local NumberOfKeys = net.ReadUInt(NumKeysBitCount)
        for i = 1, NumberOfKeys do
            local VarIndex = net.ReadString()
            local VarType = net.ReadString()
            local BitCount = net.ReadUInt(6)
            local VarValue = net["Read" .. VarType](BitCount)
            SetGlobal3Vars[VarIndex] = VarValue
            hook.Run("Global3VarChanged", VarType, VarIndex, VarValue, true)
        end
    end)

    net.Receive("Global3VarUnnetwork", function(_, _)
        local VarIndex = net.ReadString()
        SetGlobal3Vars[VarIndex] = nil
    end)
    --[[
    hook.Add("Global3VarChanged", "Global3VarChanged_example", function(VarType, VarIndex, VarNewValue, init)
        if init == true then
            print("Global3Var received for first time:", VarType, VarIndex, VarNewValue)
        else
            print("Global3Var Changed: ", VarType, VarIndex, VarNewValue)
        end

        PrintTable(SetGlobal3Vars)
    end)
    --]]
end

local NW3Vars = {}
local ENTITYMETA = FindMetaTable("Entity")
function ENTITYMETA:GetNW3Var(VarIndex, fallback)
    local EntIndex = self:EntIndex()
    if NW3Vars[EntIndex] and NW3Vars[EntIndex][VarIndex] then
        return NW3Vars[EntIndex][VarIndex]
    else
        return fallback
    end
end

if SERVER then
    util.AddNetworkString("NW3VarChanged")
    function ENTITYMETA:SetNW3Var(VarType, VarIndex, VarNewValue)
        --self["NW3_" .. VarIndex] = {VarNewValue, VarType}
        local EntIndex = self:EntIndex()
        NW3Vars[EntIndex] = NW3Vars[EntIndex] or {}
        if NW3Vars[EntIndex][VarIndex] and NW3Vars[EntIndex][VarIndex] and NW3Vars[EntIndex][VarIndex][1] == VarNewValue then -- if the nw3var is already set and it is the exact same number, don't needlessly send a new net message to everyone 
            print("Duplicate NW3Var ", VarType, VarIndex, VarNewValue, " returning")
            return
        end

        NW3Vars[EntIndex][VarIndex] = {VarNewValue, VarType}
        net.Start("NW3VarChanged")
        net.WriteUInt(EntIndex, MAX_EDICT_BITS)
        net.WriteString(VarType)
        net.WriteString(VarIndex)
        local BitCount = ((VarType == "Int" or VarType == "UInt") and GetBitCount(VarNewValue, VarType)) or 0
        net.WriteUInt(BitCount, 6) -- 6, because 5 bits can only go to 31, the UInt and Int can go only up to 32 bits.
        net["Write" .. VarType](VarNewValue, BitCount)
        net.Broadcast()
    end

    util.AddNetworkString("InitNW3Vars")
    hook.Add("InitPostEntityStarted", "InitNW3Vars", function(ply)
        local NumEnts = table.Count(NW3Vars)
        net.WriteUInt(NumEnts, MAX_EDICT_BITS)
        for entindex, tbl in pairs(NW3Vars) do
            local NumVarIndexes = table.Count(tbl)
            net.WriteUInt(NumVarIndexes, 8) -- if you use this code to write more than 255 VarIndexes you're probably doing something wrong
            net.WriteUInt(entindex, MAX_EDICT_BITS)
            for VarIndex, innertbl in pairs(tbl) do
                local VarValue, VarType = innertbl[1], innertbl[2]
                net.WriteString(VarType)
                net.WriteString(VarIndex)
                local BitCount = ((VarType == "Int" or VarType == "UInt") and GetBitCount(VarNewValue, VarType)) or 0
                net.WriteUInt(BitCount, 6) -- 6, because 5 bits can only go to 31, the UInt and Int can go only up to 32 bits.
                net["Write" .. VarType](VarValue, BitCount)
                net.Send(ply)
            end
        end
    end)
elseif CLIENT then
    net.Receive("NW3VarChanged", function(_, _)
        local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
        local VarType = net.ReadString()
        local VarIndex = net.ReadString()
        local BitCount = net.ReadUInt(6)
        local VarValue = net["Read" .. VarType](BitCount)
        NW3Vars[EntIndex] = NW3Vars[EntIndex] or {}
        NW3Vars[EntIndex][VarIndex] = VarValue
        hook.Run("NW3VarSet", EntIndex, VarIndex, VarValue)
    end)

    net.Receive("InitNW3Vars", function(_, _)
        local NumEnts = net.ReadUInt(MAX_EDICT_BITS)
        for i = 1, NumEnts do
            local NumVarIndexes = net.ReadUInt(8)
            local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
            for j = 1, NumVarIndexes do
                local VarIndex = net.ReadString()
                local BitCount = net.ReadUInt(6)
                local VarValue = net["Read" .. VarType](VarValue, BitCount)
                NW3Vars[EntIndex] = NW3Vars[EntIndex] or {}
                NW3Vars[EntIndex][VarIndex] = VarValue
                hook.Run("NW3VarSet", EntIndex, VarIndex, VarValue, true)
            end
        end
    end)
    --[[
    hook.Add("NW3VarSet", "NW3VarChanged_example", function(EntIndex, VarIndex, VarValue, init)
        print(EntIndex, VarIndex, VarValue, init)
        return
    end)
    --]]
end

if SERVER then
    util.AddNetworkString("InitPostEntityStarted")
    local Accounted = {}
    net.Receive("InitPostEntityStarted", function(len, ply)
        if Accounted[ply] then
            -- ply:Ban() 
            return
        end

        Accounted[ply] = true
        hook.Run("InitPostEntityStarted", ply)
    end)
elseif CLIENT then
    hook.Add("InitPostEntity", "InitPostEntityStarted", function()
        net.Start("InitPostEntityStarted")
        net.SendToServer()
    end)
end

if SERVER then
    local PLAYERMETA = FindMetaTable("Player")
    util.AddNetworkString("ChatPrintColor")
    local function WriteColorTable(messagetbl)
        local NumKeys = #messagetbl
        net.WriteUInt(NumKeys, 7)
        for i = 1, NumKeys do
            net.WriteString(messagetbl[i])
        end
    end

    function PLAYERMETA:ChatPrintColor(messagetbl)
        net.Start("ChatPrintColor", true)
        WriteColorTable(messagetbl)
        net.Send(self)
    end

    function ChatPrintColor(messagetbl, ply)
        if IsValid(ply) then
            ply:ChatPrintColor(messagetbl)
            return
        end

        net.Start("ChatPrintColor")
        WriteColorTable(messagetbl)
        net.Broadcast()
    end
elseif CLIENT then
    net.Receive("ChatPrintColor", function(_, _)
        local tbl = {}
        local NumKeys = net.ReadUInt(7)
        for i = 1, NumKeys do
            local word = net.ReadString()
            local lower = string.lower(word)
            if string.upper(word) == word and colortable[lower] then
                tbl[#tbl + 1] = colortable[lower] -- the word is a coded color
            elseif word == "COLOR_WHITE" or word == "COLOR_BLACK" then
                tbl[#tbl + 1] = (word == "COLOR_WHITE" and color_white) or color_black
            else
                tbl[#tbl + 1] = word -- its just a word
            end
        end

        chat.AddText(unpack(tbl))
    end)
end

if SERVER then
    local DEBUGGING_HOOKS = false -- YOU SHOULD TURN THIS OFF, 99.9% OF THE TIME. JUST DEBUGGING IT FOR A SPECIFIC USE
    if DEBUGGING_HOOKS == true then
        local WhitelistedHooks = {
            ["OnLuaError"] = true,
        }

        if not hook.oldRun then hook.oldRun = hook.Run end
        function hook.Run(eventname, ...)
            if DEBUGGING_HOOKS ~= true then return hook.oldRun(eventname, ...) end
            local hooktable = hook.GetTable() -- oh god...
            if not hooktable[eventname] and not WhitelistedHooks[eventname] then ErrorNoHaltWithStack("Hook does not exist but is being ran: \n", eventname, ...) end
            return hook.oldRun(eventname, ...)
        end
    end
end

if SERVER then
    local RavenTables = {
        "player_plratings_ca", -- these should not be hardcoded, maybe theres a sql function to do player_plratings* ? 
        "player_plratings_ctf",
        "player_plratings_hardpoint",
        "player_plratings_koth",
        "weapon_deaths",
        "weapon_kills",
        "match_data",
        "player_glickos",
        "player_info",
    }

    function util.ClearCustomSQL()
        for _, tablename in ipairs(RavenTables) do
            sql.QueryTyped("DELETE FROM " .. tablename)
        end
    end
end

print("rv_util loaded :)")
