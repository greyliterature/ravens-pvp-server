local function AddHook()
    hook.Add("CreateClientsideRagdoll", "NoRagdolls", function(_, ragdoll)
        ragdoll:SetNoDraw(true) -- the ragdoll is really a serverside networked entity or something, so i can't figure out a way to do ragdoll:Remove() without it erroring
    end)
end

local function RemoveHook()
    hook.Remove("CreateClientsideRagdoll", "NoRagdolls")
end

local ragdollconvar = CreateClientConVar("rv_extras_noragdolls", "0", true, false, "Hide player ragdolls.")
local ragdollvalue = ragdollconvar:GetBool()

if ragdollvalue == true then --  
    AddHook()
else
    RemoveHook() -- autorefresh
end 

cvars.AddChangeCallback("rv_extras_noragdolls", function(_, _, new)
    if new == "1" then 
        AddHook()
    else
        RemoveHook()
    end
end, "rv_extras_noragdolls")
