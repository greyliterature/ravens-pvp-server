MapVote = MapVote or {}
MapVote.Categories = {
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
return MapVote.Categories
