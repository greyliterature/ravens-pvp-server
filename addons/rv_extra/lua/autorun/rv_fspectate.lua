if SERVER then 
    hook.Add("FSpectate_canTeleport", "NoFSpectateTeleport", function(ply)
        return false -- no one should have access to it, it's useless and people will just misclick it and be confused
    end)
end
