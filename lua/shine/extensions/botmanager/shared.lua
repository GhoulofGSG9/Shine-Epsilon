--[[
    Shine BotManager
]]
local Plugin = Shine.Plugin( ... )
Plugin.Version = "0.3"

function Plugin:Initialise()
	self.Enabled = true
	return true
end

return Plugin
