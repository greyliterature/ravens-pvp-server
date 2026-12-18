local Path = "vguishared"
local files, _ = file.Find(Path .. "/*", "LUA")
for _, FileName in ipairs(files) do
    local FilePath = Path .. "/" .. FileName
    local FileContents = file.Read(FilePath, "LUA")
    -- preprocessors if they were AWESOME:
    if CLIENT then
        include(FilePath)
        continue
    end

    local HasServer = string.find(FileContents, "SERVER")
    if HasServer then --
        include(FilePath)
    end

    local HasClient = string.find(FileContents, "CLIENT")
    if HasClient then --
        AddCSLuaFile(FilePath)
    end
end
