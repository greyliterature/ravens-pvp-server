-- SRadioVotable
-- this is based on the ZMOD radio votable ui. I have no screenshots or code to reference, so this is just off of memory.
local PANEL = {}
local RNDX = include("autorun/rndx.lua")
function PANEL:Init()
    self.Options = {}
    self.VotePanel = vgui.Create("SGrid", self)
    self.VotePanel.QueuedItems = {}
    self.VotePanel:SetRowHeight(20)
    --function self.VotePanel.Paint()
    --end
end

local TwentyFive = ScrH() * 0.0234
function PANEL:Paint(w, h)
    RNDX.Draw(TwentyFive, 0, 0, w, h, color_black)
end

function PANEL:InvalidateLayout()
    local Margin = self:GetWide() * 0.07
    local VotePanel = self.VotePanel
    VotePanel:SetWide(self:GetWide() - Margin)
    VotePanel:SetTall(self:GetTall() - Margin)
    VotePanel:SetRowHeight(VotePanel:GetTall())
    VotePanel:SetOverallAlignment(SGRID_ALIGN_CENTER)
    VotePanel:Center() -- is this the proper hook to do this? 
    print("RUNNED")
end

-- a callback on client is relatively useless, but the option is there
function PANEL:AddOption(title, callback)
    local VotePanel = self.VotePanel
    local OptionButton = vgui.Create("DPanel", self)
    self.Options[title] = {
        OptionButton, -- callback can be nil, no problem
        callback
    }

    local ItemWidth = VotePanel:GetWide() / 1
    OptionButton:SetWide(ItemWidth) -- the grid is not sized currently when :AddOption() is called, we have to queue this somehow (we as in do it later)
    function OptionButton.Paint(_, w, h)
        surface.SetDrawColor(ColorRand())
        surface.DrawRect(0, 0, w, h)
        draw.SimpleText(title, "ChatFont", w * 0.5, h * 0.5, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    VotePanel:AddItem(OptionButton)
end

function PANEL:OptionSelected(option)
end

vgui.Register("SRadioVotable", PANEL, "DPanel")
if IsValid(SRadioVotableTest) then SRadioVotableTest:Remove() end
SRadioVotableTest = vgui.Create("SRadioVotable")
SRadioVotableTest:SetSize(ScrW() * 0.26, ScrH() * 0.10)
SRadioVotableTest:SetY(ScrH() * 0.01)
SRadioVotableTest:CenterHorizontal()
SRadioVotableTest:AddOption("Test", function()
    --
    print("HI!")
end)

SRadioVotableTest:AddOption("Test", function()
    --
    print("HI!")
end)
