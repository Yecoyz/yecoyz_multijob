-- Hooks for your server. Change these to fit your scripts; the rest of the resource calls them.
OpenServer = {}

-- Called before a player switches job from the menu. Return false and a message to stop it, for example while the
-- player is cuffed or in jail. The message is shown to the player as it is.
---@param source integer
---@param fromJob string the job they work now
---@param toJob string the job they want to work
---@return boolean allowed
---@return string? message
function OpenServer.CanSwitch(source, fromJob, toJob)
    -- Example (ox_lib / qbx handcuffs):
    -- if Player(source).state.isCuffed then return false, 'You can not do that while cuffed.' end
    return true
end

-- Called after a switch went through (the new job is set).
---@param source integer
---@param fromJob string
---@param toJob string
function OpenServer.OnSwitched(source, fromJob, toJob)
end

-- Called before a player takes a job from Find work (Config.JobCenter). Return false and a message to stop it,
-- for example to ask for a driver's licence for taxi.
---@param source integer
---@param job string
---@return boolean allowed
---@return string? message
function OpenServer.CanTakeJob(source, job)
    return true
end
