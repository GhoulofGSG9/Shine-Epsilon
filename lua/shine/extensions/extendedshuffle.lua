--[[
    Shine ExtendedShuffle
    On bootcamp servers the shuffle of Shine only handles rookies, and does not even count anybody else. This plugin
    makes it handle everybody who can play there.
]]
local Plugin = Shine.Plugin( ... )
Plugin.Version = "1.0"

Plugin.HasConfig = false
Plugin.DependsOnPlugins = { "voterandom" }

local REPLACED = {
    "IsRookieModeEnabled", "IsPlayerEligibleForShuffle", "GetTargetsForSorting", "ConsolidateGroupTeamPreferences"
}

-- Players who are on a team already stay there.
local function IsAllowedToPlay( Player )
    local Team = Player:GetTeamNumber()
    return Team == kTeam1Index or Team == kTeam2Index or Player:GetCanPlayBootcamp()
end

function Plugin:Initialise()
    self.Enabled = true

    local IsEnabled, Shuffle = Shine:IsExtensionEnabled( "voterandom" )
    if IsEnabled then
        self:Extend( Shuffle )
    end

    return true
end

-- Shine loads the shuffle plugin after this one.
function Plugin:OnPluginLoad( Name, LoadedPlugin )
    if Name == "voterandom" then
        self:Extend( LoadedPlugin )
    end
end

function Plugin:Extend( Shuffle )
    if self.Shuffle == Shuffle then return end

    self:Restore()

    local Original = {}
    for i = 1, #REPLACED do
        Original[ REPLACED[ i ] ] = Shuffle[ REPLACED[ i ] ]
    end
    self.Shuffle, self.Original = Shuffle, Original

    -- Off, so the shuffle stops skipping everybody who is not a rookie.
    function Shuffle:IsRookieModeEnabled()
        return false
    end

    function Shuffle:IsPlayerEligibleForShuffle( AFKKick, Player, IsRookieMode )
        if not Original.IsPlayerEligibleForShuffle( self, AFKKick, Player, IsRookieMode ) then return false end

        return not Original.IsRookieModeEnabled( self, GetGamerules() ) or IsAllowedToPlay( Player )
    end

    -- The shuffle forces players onto a team, past the skill check of the game.
    function Shuffle:GetTargetsForSorting( ... )
        local Targets, TeamMembers = Original.GetTargetsForSorting( self, ... )
        if Targets and Original.IsRookieModeEnabled( self, GetGamerules() ) then
            Shine.Stream( Targets ):Filter( IsAllowedToPlay )
        end

        return Targets, TeamMembers
    end

    -- Groups of friends get the team most of them prefer. Those who cannot play have no say in that.
    function Shuffle:ConsolidateGroupTeamPreferences( TeamMembers, PlayerGroups, ... )
        if Original.IsRookieModeEnabled( self, GetGamerules() ) then
            Shine.Stream( PlayerGroups ):Filter( function( Group )
                Shine.Stream( Group.Players ):Filter( IsAllowedToPlay )
                return #Group.Players > 1
            end )
        end

        return Original.ConsolidateGroupTeamPreferences( self, TeamMembers, PlayerGroups, ... )
    end
end

function Plugin:Restore()
    if not self.Shuffle then return end

    for i = 1, #REPLACED do
        self.Shuffle[ REPLACED[ i ] ] = self.Original[ REPLACED[ i ] ]
    end
    self.Shuffle, self.Original = nil, nil
end

function Plugin:Cleanup()
    self:Restore()
    self.BaseClass.Cleanup( self )
end

return Plugin
