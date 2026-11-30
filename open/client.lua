-- Hooks for your server on the client.
OpenClient = {}

-- Whether the menu may open right now (the /jobs command and key). Return false to block it, e.g. while dead.
---@return boolean
function OpenClient.CanOpen()
    return not IsEntityDead(PlayerPedId())
end

-- Called when the menu opens and closes, e.g. to hide your HUD.
function OpenClient.OnOpen() end
function OpenClient.OnClose() end
