if SERVER then
elseif CLIENT then
    -- SRadioVotable
    -- this is based on the ZMOD radio votable ui. I have no screenshots or code to reference, so this is just off of memory.
    local PANEL = {}
    local RNDX = include("autorun/rndx.lua")
    --
    local LastRadioVotable = nil
    local CurrentVoteKeys = {}
    local function SRadioVotableTrackInput(_, button)
        if not IsFirstTimePredicted() then return end
        if not input.IsKeyDown(KEY_LALT) then
            -- everything is a combination of KEY_LALT + KEY_x
            -- this will cause issues later when implementing overflow, so check this comment later
            return
        end

        local OptionCallback = CurrentVoteKeys[button]
        if OptionCallback then --
            OptionCallback()
            return -- this should really return in bindpress!
        end
    end

    local function SRadioVotable(Created)
        if Created == true then
            print("Radio votable created")
            hook.Add("PlayerButtonDown", "SRadioVotableTrackInput", SRadioVotableTrackInput)
        else
            print("Radio votable removed")
            hook.Remove("PlayerButtonDown", "SRadioVotableTrackInput")
        end
    end

    -- options MUST have unique titles
    function PANEL:Init()
        if IsValid(LastRadioVotable) then -- cant vote on multiple radios, would cause weird bugs
            LastRadioVotable:Remove()
        end

        CurrentVoteKeys = {} -- clear keys table
        --
        LastRadioVotable = self
        self.Options = {}
        self.QueuedItems = {}
        local VotePanel = vgui.Create("SGrid", self)
        VotePanel:SetOverallAlignment(SGRID_ALIGN_CENTER)
        function VotePanel.Paint(_, w, h)
            --surface.SetDrawColor(ColorRand())
            --surface.DrawRect(0, 0, w, h)
        end

        function self:OnRemove()
            SRadioVotable(false)
        end

        SRadioVotable(true)
        self.VotePanel = VotePanel
    end

    local TwentyFive = ScrH() * 0.0234
    function PANEL:Paint(w, h)
        RNDX.Draw(TwentyFive * 0.75, 0, 0, w, h, color_black)
    end

    local SpacerSize = ScrW() * 0.005
    function PANEL:PerformLayout(w, h)
        local VotePanel = self.VotePanel
        if not IsValid(VotePanel) then return end
        if #self.QueuedItems == 0 then return end
        local Margin = math.floor(w * 0.05)
        local VotePanelWidth = w - Margin
        local RowHeight = h - Margin
        VotePanel:SetWide(VotePanelWidth)
        VotePanel:SetTall(RowHeight)
        VotePanel:SetRowHeight(RowHeight)
        local OptionsCount = table.Count(self.Options)
        local SpacerCount = math.max(OptionsCount - 1, 0)
        local ItemWidth = math.floor((VotePanelWidth - SpacerSize * SpacerCount) / OptionsCount)
        for i = 1, #self.QueuedItems do
            local QueuedItem = self.QueuedItems[i]
            QueuedItem:SetWide((QueuedItem.IsSpacer and SpacerSize) or ItemWidth)
            VotePanel:AddItem(QueuedItem)
        end

        self.QueuedItems = {}
        VotePanel:Center()
    end

    -- a callback on client is relatively useless, but the option is there
    local color_zmod_grey = Color(58, 58, 58)
    local color_zmod_selected = Color(83, 83, 83)
    function PANEL:AddOption(title, callback)
        local VotePanel = self.VotePanel
        local OptionButton = vgui.Create("DPanel", VotePanel)
        callback = callback or function()
            self:SelectOption(title)
            return
        end

        self.Options[title] = OptionButton
        local OptionButtonKey = KEY_1 + table.Count(CurrentVoteKeys) -- key_1, key_2, ... key_m
        CurrentVoteKeys[OptionButtonKey] = callback
        if OptionButtonKey > KEY_9 then
            error("You should really stop adding options, or implement using CTRL for overflow!!")
            return
        end

        function OptionButton.Paint(_, w, h)
            surface.SetDrawColor(color_black)
            --surface.DrawRect(0, 0, w, h)
            --print(selfself._IsSelected)
            RNDX.Draw(TwentyFive * 0.75, 0, 0, w, h, (self.SelectedButton == OptionButton and color_zmod_selected) or color_zmod_grey)
            RNDX.DrawOutlined(TwentyFive * 0.75, 0, 0, w, h, color_white, 1)
            draw.SimpleText(title, "ChatFont", w * 0.5, h * 0.5, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        if table.Count(self.Options) > 1 then
            local SpacerPanel = vgui.Create("DPanel", VotePanel)
            SpacerPanel.IsSpacer = true
            SpacerPanel.Paint = function() end
            self.QueuedItems[#self.QueuedItems + 1] = SpacerPanel
        end

        self.QueuedItems[#self.QueuedItems + 1] = OptionButton
        VotePanel:Center()
    end

    function PANEL:SelectOption(title)
        print("Option selected: " .. title)
        local OptionButton = self.Options[title]
        self.SelectedButton = OptionButton -- for highlighting in .paint
        self:OptionSelected(title)
    end

    function PANEL:OptionSelected(title)
        -- a hook
    end

    vgui.Register("SRadioVotable", PANEL, "DPanel")
    local SRadioVotableTest = vgui.Create("SRadioVotable")
    SRadioVotableTest:SetSize(ScrW() * 0.26, ScrH() * 0.10)
    SRadioVotableTest:SetY(ScrH() * 0.01)
    SRadioVotableTest:CenterHorizontal()
    local NumOptions = 2
    for i = 1, NumOptions do
        SRadioVotableTest:AddOption("Option" .. i)
    end
end
