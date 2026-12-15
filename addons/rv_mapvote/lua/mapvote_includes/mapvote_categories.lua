MapVote = MapVote or {}
local Categories = {
    [1] = {
        ["Title"] = "My Favorites",
        ["Maps"] = {},
    },
}

local UncategorizedCategory = {
    ["Title"] = "Uncategorized",
    ["Maps"] = {}
}

table.insert(MapVote.Categories, UncategorizedCategory)
return Categories
