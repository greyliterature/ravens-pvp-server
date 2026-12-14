local Modifiers = {
    [1] = {
        ["Title"] = "Gamemode",
        ["SubChoices"] = {
            ["Clan arena"] = "CA",
            ["Capture the flag"] = "CTF",
            ["King of the Hill"] = "KOTH"
        },
        ["Voters"] = {},
    },
    [2] = {
        ["Title"] = "Branch",
        ["SubChoices"] = {
            ["Test"] = "",
        },
        ["Voters"] = {}
    }
}

if _G["IncludingForReferencing"] == true then --
    return Modifiers
end

local ModifiersFile = file.Read("mapvote/modifiers.txt", "DATA")
if not ModifiersFile then return end
local ModifiersTable = util.JSONToTable(ModifiersFile)
if not ModifiersTable then return end
local ModifierCases = {
    ["KOTH"] = function()
        if CLIENT then return end
        SetGamemode("KOTH")
        return
    end
}

hook.Add("InitPostEntity", "ModifierSystem", function()
    for i = 1, #Modifiers do
        local ModifierTitle = tbl["Title"]
        local VotedForModifier = ModifiersTable[ModifierTitle]
        if VotedForModifier and VotedForModifier ~= "" then -- the modifier was voted for in the txt file 
            local Switch = ModifierCases[VotedForModifier]
            if Switch then --
                Switch()
            end
        end
    end
end)
