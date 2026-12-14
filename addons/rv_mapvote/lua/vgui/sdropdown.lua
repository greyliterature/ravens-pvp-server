local debugvgui = false
--
local mapvote_colortable = nil
if CLIENT and debugvgui == true then
    mapvote_colortable = {}
    mapvote_colortable.color_red = Color(255, 0, 0)
    mapvote_colortable.color_blue = Color(0, 0, 255)
    mapvote_colortable.color_yellow = Color(255, 255, 0)
    mapvote_colortable.color_transparentishpurple = Color(255, 0, 255, 0)
end

-- SDropDown
local PANEL = {}
local fontCreated = {}
local function iconFont(size)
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
        outline = true,
    })

    fontCreated[name] = true
    return name
end

local TriangHeight = ScrH() * 0.007
local TriangLength = ScrW() * 0.004
local ExponentialOffset = 0 -- counter approaching
local offset = 0
function PANEL:Init()
    --[[
        figure out what selfs to delete here later, copy pasted from when work on mapvote version
    --]]
    self.avatarSize = 50
    self.maps = {}
    self.rows = {}
    self.FullyMinimized = true
    self.Minimizing = false
    self.Expanding = false
    self.FullyExpanded = false
    self.ExpandedSize = 400 -- size to hold all maps
    self.CategoryTitle = "%PLACEHOLDER_TITLE%"
    self:SetMouseInputEnabled(true)
    --self.MinimizedSize = self:GetTall()
    self.DropDownTriangleTable = {{}, {}, {}}
    self.BackgroundColor = color_white
    -------
    self.Head = vgui.Create("DPanel", self)
    self.Head:Dock(TOP)
    self.Head:SetTall(self:GetTall())
    self.CanExpand = true
    function self.Head.Paint(_, w, h)
        surface.SetDrawColor(color_black)
        surface.DrawRect(0, 0, w, self:GetMinimizedSize() + ExponentialOffset)
        surface.SetDrawColor(self:GetBackgroundColor())
        surface.DrawRect(0, self:GetMinimizedSize() + ExponentialOffset, w, h) -- this math here is wrong possibly, i think its drawing under the minimized box, but it doesnt matter, since its drawn over anyway
        surface.SetDrawColor(color_white)
        draw.SimpleText(self:GetCategoryTitle(), iconFont(23), w * 0.01, (self.MinimizedSize + ExponentialOffset) * 0.5, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if not self.DropDownTriangleTable[1].x then -- simple check
            return
        end

        draw.NoTexture()
        surface.DrawPoly(self.DropDownTriangleTable)
    end

    function self.Head.OnMousePressed(_, mouseCode)
        self:OnMousePressed(mouseCode)
    end

    self.Drop = vgui.Create("DPanel", self)
    self.Drop:Dock(TOP)
    self.Drop:SetTall(0)
    function self.Drop.Paint(_, w, h)
        surface.SetDrawColor(color_black)
        surface.DrawRect(0, 0, w, h)
    end
end

function PANEL:GetMinimizedSize() -- the size of the top dropdown "frame" (not really a frame but looks like one)
    return self.MinimizedSize
end

function PANEL:SetExpandedSize(tallness)
    self.ExpandedSize = tallness + ExponentialOffset
end

function PANEL:PerformLayout(width, tallness)
    self.DropDownTriangleTable[1].x = width * 0.98 + offset
    self.DropDownTriangleTable[2].x = (width - TriangLength) * 0.98 + offset
    self.DropDownTriangleTable[3].x = (width + TriangLength) * 0.98 + offset
    self.DropDownTriangleTable[1].y = (self.MinimizedSize + ExponentialOffset) * 0.5 + TriangHeight * 0.5 + offset
    self.DropDownTriangleTable[2].y = (self.MinimizedSize + ExponentialOffset) * 0.5 - TriangHeight * 0.5 + offset
    self.DropDownTriangleTable[3].y = (self.MinimizedSize + ExponentialOffset) * 0.5 - TriangHeight * 0.5 + offset
end

function PANEL:GetExpandedSize()
    return self.ExpandedSize
end

function PANEL:SetCategory(Category)
    self.Category = category
end

function PANEL:GetCategory()
    return self.Category()
end

local ExpandDuration = 0.4
local MinimizeDuration = 0.4

local function EaseOutCubic(t)
    return 1 - (1 - t) ^ 3
end
local function AnimateValue(start, target, duration, startTime)
    local t = math.Clamp((CurTime() - startTime) / duration, 0, 1)
    return Lerp(EaseOutCubic(t), start, target), t >= 1
end

local VoterGridLineSize = ScrH() * 0.002
function PANEL:Think()
    if not self.FirstThink then -- doing this in PANEL:Init() messes up for some reason
        self.FirstThink = true
        PANEL.oldSetTall = vgui.GetControlTable("DPanel")["SetTall"]
        self.MinimizedSize = self:GetTall() - ExponentialOffset
        self.Head:SetTall(self.MinimizedSize)
        --self:DockPadding(0, self.MinimizedSize, 0, 0)
        self:SetExpandedSize(self.MinimizedSize + self:GetExpandedSize() - ExponentialOffset) -- this leaves some space on the bottom but for now we wont care
        function PANEL:SetTall(tallness, dynamiccall)
            self.oldSetTall(self, tallness)
            if not dynamiccall then -- only set minimizedsize for non dynamic settalls
                self.MinimizedSize = tallness - ExponentialOffset
            end
        end

        local VotesPanel = vgui.Create("DPanel", self.Head)
        VotesPanel:SetPos(self:GetWide() * 0.25)
        VotesPanel:SetWide(self:GetWide() * 0.9 - VotesPanel:GetPos())
        VotesPanel:CenterVertical()
        function VotesPanel.Paint(_, w, h)
            surface.DrawRect(0, (h - VoterGridLineSize) * 0.5, w, VoterGridLineSize)
        end

        self.VoterGrid = vgui.Create("SGrid", VotesPanel)
        self.VoterGrid:Dock(TOP)
        self.VoterGrid:SetOverallAlignment(SGRID_ALIGN_LEFT)
        function self.VoterGrid.Paint(_, w, h)
        end

        if self.VoterQueue then
            for _, ply in ipairs(self.VoterQueue) do
                local Avatar = vgui.Create("AvatarImage", self)
                Avatar:SetPlayer(ply, 184)
                Avatar:SetWide(self.VoterGrid:GetRowHeight())
                self.VoterGrid:AddItem(Avatar)
                self.VoterGrid:SetRowHeight(self.VoterGrid:GetTall())
            end

            self.VoterQueue = nil
        end
    end

    if self.Expanding == true then
        if self.CanExpand == false then
            self.Expanding = false
            return
        end

        local height, finished = AnimateValue(self.AnimationStartHeight, self.ExpandedSize, ExpandDuration, self.ExpandStartTime)
        self.Drop:SetTall(height - self.MinimizedSize)
        self:SetTall(height, true)
        if finished then
            self.Expanding = false
            self.FullyExpanded = true
            self:FullyExpandedHook()
        end
    end

    if self.Minimizing == true then
        self.FullyExpanded = false
        self.Expanding = false
        local height, finished = AnimateValue(self.AnimationStartHeight, self.MinimizedSize, MinimizeDuration, self.ExpandStartTime)
        self.Drop:SetTall(height - self.MinimizedSize)
        self:SetTall(height, true)
        if finished then
            self.Minimizing = false
            self.FullyMinimized = true
            self:FullyMinimizedHook()
        end
    end
end

function PANEL:SetVoters(votertbl)
    if not IsValid(self.VoterGrid) then
        self.VoterQueue = votertbl -- queueing this is needed for now, but can probably fix the underlying code to not require it
        return
    end

    for _, tbl in ipairs(self.VoterGrid.Items) do
        local PanelObject = tbl[1]
        print("REMOVING!!!!!!!!!!")
        if IsValid(PanelObject) then self.VoterGrid:RemoveItem(PanelObject) end
    end

    for _, ply in ipairs(votertbl) do
        local Avatar = vgui.Create("AvatarImage", self)
        Avatar:SetPlayer(ply, 184)
        Avatar:SetWide(self.VoterGrid:GetRowHeight())
        self.VoterGrid:AddItem(Avatar)
        self.VoterGrid:SetRowHeight(self.VoterGrid:GetTall())
    end
end

function PANEL:SetCategoryTitle(title)
    self.CategoryTitle = title
end

function PANEL:GetCategoryTitle(title)
    return self.CategoryTitle
end

function PANEL:GetBackgroundColor()
    return self.BackgroundColor
end

function PANEL:SetBackgroundColor(col)
    self.BackgroundColor = col
end

function PANEL:Paint(w, h)
    -- the child panels handle the painting
end

function PANEL:Expand()
    self.Minimizing = false
    self.Expanding = true
    self.AnimationStartHeight = self:GetTall()
    self.ExpandStartTime = CurTime()
end

function PANEL:Minimize()
    self.Expanding = false
    self.Minimizing = true
    self.AnimationStartHeight = self:GetTall()
    self.ExpandStartTime = CurTime()
end

function PANEL:OnMousePressed(keyCode)
    if keyCode == MOUSE_LEFT then
        if not self.FullyExpanded then
            print("1")
            self:Expand()
        elseif self.FullyExpanded then
            print("2")
            self:Minimize()
        end
    end
end

--[[
local function GetTrueMapIndex(mapname)
    print("GetTrueMapIndex() is inefficient, make it better later")
    for mapIndex, mapName in ipairs(MapVote.GetMapList()) do
        if mapName == mapname then return mapIndex end
    end
end
--]]
function PANEL:SetMaps(maps)
    self.maps = {}
    for i, map in ipairs(maps) do
        self.maps[map] = {
            voters = {}, -- useless table
        }
    end
end

vgui.Register("SDropDown", PANEL, "DPanel")
