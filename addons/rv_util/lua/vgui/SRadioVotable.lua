if SERVER then
    local CurrentVoteKeys = {}
    local IsRadioVotablePresent = false
    local AltDown = {}
    util.AddNetworkString("SRadioVotable_OptionChosen")
    local function NetworkOptionChosen(ply, title)
        net.Start("SRadioVotable_OptionChosen")
        net.WriteString(title)
        net.Send(ply)
    end

    local OptionsTable = {}
    local function SRadioVotableTrackInput(ply, button)
        if IsRadioVotablePresent == false then return end
        if not IsFirstTimePredicted() then return end
        if AltDown[ply] == nil then
            -- everything is a combination of KEY_LALT + KEY_x
            -- this will cause issues later when implementing overflow, so check this comment later
            return
        end

        local OptionIndex = CurrentVoteKeys[button]
        if OptionIndex then --
            NetworkOptionChosen(ply, OptionsTable[OptionIndex])
            return -- this should really return in bindpress too!
        end
    end

    local function SRadioVotableTrack_LALT(ply, button, down)
        if button ~= KEY_LALT then return end
        AltDown[ply] = (down == true and true) or nil
    end

    local function SRadioVotable(Created)
        IsRadioVotablePresent = true
        if Created == true then
            print("Radio votable created")
            hook.Add("PlayerButtonDown", "SRadioVotableTrack_LALT", function(ply, button)
                SRadioVotableTrack_LALT(ply, button, true)
                return
            end)

            hook.Add("PlayerButtonUp", "SRadioVotableTrack_LALT", function(ply, button)
                SRadioVotableTrack_LALT(ply, button, false)
                return
            end)

            hook.Add("PlayerButtonDown", "SRadioVotableTrackInput", SRadioVotableTrackInput)
        else
            print("Radio votable removed")
            hook.Remove("PlayerButtonDown", "SRadioVotableTrack_LALT")
            hook.Remove("PlayerButtonUp", "SRadioVotableTrack_LALT")
            hook.Remove("PlayerButtonDown", "SRadioVotableTrackInput")
        end
    end

    local CurrentRadioButtonCount = 0
    local function RegisterVoteKeys()
        print(KEY_1, KEY_2, "keys")
        for i = 1, CurrentRadioButtonCount do
            local VoteKey = KEY_1 + i - 1 -- key_1, key_2, ... key_m
            if VoteKey > KEY_9 then
                error("You should really stop adding options, or implement using CTRL for overflow!!")
                break
            end

            print("Vote key: " .. VoteKey)
            print("i: " .. i)
            CurrentVoteKeys[VoteKey] = i
        end
    end

    util.AddNetworkString("SendcastRadioVotable")
    local function SendRadioVotable(ply, tbl) -- options MUST have unique titles
        OptionsTable = tbl
        CurrentRadioButtonCount = #OptionsTable
        SRadioVotable(true)
        RegisterVoteKeys()
        ----
        net.Start("SendcastRadioVotable")
        local NumOptions = table.Count(OptionsTable)
        net.WriteUInt(NumOptions, 4)
        for i = 1, NumOptions do
            net.WriteString(OptionsTable[i])
        end

        net[(ply and "Send") or "Broadcast"]()
    end

    local Options = {"Option1", "Option2"}
    timer.Simple(0, function() SendRadioVotable(nil, Options) end)
elseif CLIENT then
    -- SRadioVotable
    -- this is based on the ZMOD radio votable ui. I have no screenshots or code to reference, so this is just off of memory.
    local PANEL = {}
    local RNDX = include("autorun/rndx.lua")
    --
    _G["LastRadioVotable"] = nil
    function PANEL:Init()
        if IsValid(LastRadioVotable) then -- cant vote on multiple radios, would cause weird bugs
            LastRadioVotable:Remove()
        end

        IsRadioVotablePresent = true
        CurrentVoteKeys = {} -- clear keys table
        --
        LastRadioVotable = self
        print("hii")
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
    local SelectedTitle = nil
    function PANEL:AddOption(title)
        local VotePanel = self.VotePanel
        local OptionButton = vgui.Create("DPanel", VotePanel)
        self.Options[title] = OptionButton
        function OptionButton.Paint(_, w, h)
            surface.SetDrawColor(color_black)
            RNDX.Draw(TwentyFive * 0.75, 0, 0, w, h, (SelectedTitle == title and color_zmod_selected) or color_zmod_grey)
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

    vgui.Register("SRadioVotable", PANEL, "DPanel")
    net.Receive("SRadioVotable_OptionChosen", function(_, _)
        SelectedTitle = net.ReadString()
        print("Selected title: " .. SelectedTitle)
        return
    end)
end

if CLIENT then
    net.Receive("SendCastRadioVotable", function(_, _)
        local SRadioVotableTest = vgui.Create("SRadioVotable")
        SRadioVotableTest:SetSize(ScrW() * 0.26, ScrH() * 0.10)
        SRadioVotableTest:SetY(ScrH() * 0.01)
        SRadioVotableTest:CenterHorizontal()
        local NumOptions = net.ReadUInt(4)
        CurrentRadioButtonCount = NumOptions
        for i = 1, NumOptions do
            local Option = net.ReadString()
            SRadioVotableTest:AddOption(Option)
        end
    end)
end
