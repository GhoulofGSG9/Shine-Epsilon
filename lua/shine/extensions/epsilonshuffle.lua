--[[
    Shine EpsilonShuffle
    Corrects how the shuffle of Shine searches for balanced teams, which also takes far less time.
    On bootcamp servers that shuffle only handles rookies, and does not even count anybody else. This plugin makes it
    handle everybody who can play there.
]]
local Plugin = Shine.Plugin( ... )
Plugin.Version = "1.1"

Plugin.HasConfig = true
Plugin.ConfigName = "EpsilonShuffle.json"
Plugin.DefaultConfig = {
    -- Keeps the difference in average skill below about 75 where possible, even if that leaves the teams mixed
    -- differently. Without it one very good player on a small server can leave the averages far apart.
    AverageSkillFirst = false
}
Plugin.CheckConfig = true
Plugin.CheckConfigTypes = true
Plugin.DependsOnPlugins = { "voterandom" }

local Abs = math.abs
local Clamp = math.Clamp
local Exp = math.exp
local Max = math.max
local setmetatable = setmetatable
local Sqrt = math.sqrt

local REPLACED = {
    "IsRookieModeEnabled", "IsPlayerEligibleForShuffle", "GetTargetsForSorting", "ConsolidateGroupTeamPreferences",
    "TeamOptimiser", "OptimisationParams", "GetCostForOptimiser", "GetCostFromDiff", "SkillGetters", "ShuffleTeams",
    "NormaliseSkills", "GetOptimalTeamForPlayer", "GetHistoricHappinessWeightForClient"
}

-- The bounds of Shine.
local AVERAGE_BOUND = 75
local STDDEV_BOUND = 150

-- Linear past 600, as infinite costs cannot be compared.
local function GetPenalty( Excess )
    return Exp( Clamp( Excess, 0, 600 ) ) * Max( Excess - 599, 1 )
end

-- Above any other cost. Players without a skill cost nothing, so they could all end up on the same team.
-- Humans come first, as they can be without a skill too.
local UNEVEN_HUMANS_COST = 1e280
local UNEVEN_SKILLED_COST = 1e275

local function GetUnevenCost( Humans, Skilled1, Skilled2 )
    return Max( Abs( Humans[ 1 ] - Humans[ 2 ] ) - 1, 0 ) * UNEVEN_HUMANS_COST
        + Max( Abs( Skilled1 - Skilled2 ) - 1, 0 ) * UNEVEN_SKILLED_COST
end

local function IsHuman( Player )
    local Client = Shine.GetClientForPlayer( Player )
    return Client and not Client:GetIsVirtual()
end

local function ExtendOptimiser( Base )
    local Optimiser = Shine.TypeDef( Base )

    -- Shine sets this in OptimisationParams, where it has no effect as Init sets it too.
    function Optimiser:Init( ... )
        Base.Init( self, ... )
        self.TakeSwapImmediately = true
        self.SkilledAfterSwap, self.HumansAfterSwap = {}, {}

        self.HumanValues = {}
        for i = 1, 2 do
            for j = 1, #self.TeamMembers[ i ] do
                local Player = self.TeamMembers[ i ][ j ]
                self.HumanValues[ Player ] = IsHuman( Player ) and 1 or 0
            end
        end
        self:CountHumans()

        return self
    end

    function Optimiser:CountHumans()
        self.Humans = { 0, 0 }
        for i = 1, 2 do
            for j = 1, #self.TeamMembers[ i ] do
                self.Humans[ i ] = self.Humans[ i ] + self.HumanValues[ self.TeamMembers[ i ][ j ] ]
            end
        end
    end

    -- Shine does not count a player who joins without another one leaving.
    function Optimiser:GetAverage( TeamNumber, TeamSkills, Losing, Gaining )
        local Total, Count = TeamSkills[ TeamNumber ].Total, TeamSkills[ TeamNumber ].Count
        local LosingSkill = Losing and self.RankFunc( Losing, TeamNumber )
        local GainingSkill = Gaining and self.RankFunc( Gaining, TeamNumber )
        if LosingSkill then
            Total, Count = Total - LosingSkill, Count - 1
        end
        if GainingSkill then
            Total, Count = Total + GainingSkill, Count + 1
        end
        self.SkilledAfterSwap[ TeamNumber ] = Count
        self.HumansAfterSwap[ TeamNumber ] = self.Humans[ TeamNumber ]
            - ( Losing and self.HumanValues[ Losing ] or 0 ) + ( Gaining and self.HumanValues[ Gaining ] or 0 )

        return Count == 0 and 0 or Total / Count, Total
    end

    -- Shine takes players without a skill, such as bots, as 0 here, but leaves them out of the average.
    function Optimiser:GetPlayerStats( Players, Average, TeamNumber, GainingPlayer, Index )
        local Sum, Count, PreferenceWeight = 0, 0, 0
        for i = 1, #Players + 1 do
            local Player = Players[ i ]
            if i == Index then
                Player = GainingPlayer
            end

            if Player then
                PreferenceWeight = PreferenceWeight + self:GetTeamPreferenceWeighting( Player, TeamNumber )

                local Skill = self.RankFunc( Player, TeamNumber )
                if Skill then
                    Sum, Count = Sum + ( Skill - Average ) ^ 2, Count + 1
                end
            end
        end

        return Count == 0 and 0 or Sqrt( Sum / Count ), PreferenceWeight
    end

    function Optimiser:CommitSwap()
        local Result = Base.CommitSwap( self )
        for i = 1, 2 do
            local Count = 0
            for j = 1, #self.TeamMembers[ i ] do
                if self.RankFunc( self.TeamMembers[ i ][ j ], i ) then
                    Count = Count + 1
                end
            end

            local Skills = self.TeamSkills[ i ]
            Skills.Count = Count
            Skills.Average = Count == 0 and 0 or Skills.Total / Count
        end
        self:CountHumans()

        return Result
    end

    return Optimiser
end

-- Players who are on a team already stay there.
local function IsAllowedToPlay( Player )
    local Team = Player:GetTeamNumber()
    if Team == kTeam1Index or Team == kTeam2Index then return true end

    if Player.GetCanPlayBootcamp then return Player:GetCanPlayBootcamp() end

    -- Build 347 has no such function, its check for joining a team compares the tier.
    return Player:GetSkillTier() <= kRookieMaxSkillTier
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

    Shuffle.TeamOptimiser = ExtendOptimiser( Original.TeamOptimiser )

    local StdDevBound = self.Config.AverageSkillFirst and math.huge or STDDEV_BOUND
    local function GetTeamCost( AverageDiff, StdDiff, TeamPreferenceWeight, PlayWithFriendsWeight )
        return AverageDiff * GetPenalty( AverageDiff - AVERAGE_BOUND )
            + StdDiff * GetPenalty( StdDiff - StdDevBound )
            + TeamPreferenceWeight + PlayWithFriendsWeight
    end

    function Shuffle:GetCostForOptimiser( Optimiser )
        local State = Optimiser.CurrentPotentialState
        return GetTeamCost( State.AverageDiffBefore, State.StdDiffBefore, State.TeamPreferenceWeighting,
            State.PlayWithFriendsWeighting )
            + GetUnevenCost( Optimiser.Humans, Optimiser.TeamSkills[ 1 ].Count, Optimiser.TeamSkills[ 2 ].Count )
    end

    function Shuffle:GetCostFromDiff( AverageDiff, StdDiff )
        return GetTeamCost( AverageDiff, StdDiff, 0, 0 )
    end

    Shuffle.OptimisationParams = {
        SwapPassesRequirements = function( Optimiser, ... )
            local Skilled = Optimiser.SkilledAfterSwap
            local Cost = GetTeamCost( ... ) + GetUnevenCost( Optimiser.HumansAfterSwap, Skilled[ 1 ], Skilled[ 2 ] )
            local CurrentCost = Optimiser.CurrentPotentialState.Cost or Shuffle:GetCostForOptimiser( Optimiser )
            -- Rounding errors are no improvement.
            return Cost < CurrentCost - 1e-6, Cost
        end
    }

    -- Skill and offset are both -1 until the game has loaded them, which adds up to a valid 0 for aliens.
    Shuffle.SkillGetters = setmetatable( {
        GetHiveSkill = function( Player, TeamNumber, TeamSkillEnabled, CommanderSkillEnabled, ... )
            if Player.GetPlayerSkill and ( Player:GetPlayerSkill() or 0 ) < 0 then return nil end

            -- It starts at 0 and rises by at most 250 a round, so this only helps until the first win as commander.
            local HasCommanderSkill = Player.GetCommanderSkill and ( Player:GetCommanderSkill() or 0 ) > 0

            return Original.SkillGetters.GetHiveSkill( Player, TeamNumber, TeamSkillEnabled,
                CommanderSkillEnabled and HasCommanderSkill, ... )
        end
    }, { __index = Original.SkillGetters } )

    -- For players who join later. Shine takes everybody without a skill, such as bots, as 0 here.
    function Shuffle:GetOptimalTeamForPlayer( Player, Team1Players, Team2Players, SkillGetter )
        local Humans1 = Shine.Stream.Of( Team1Players ):Filter( IsHuman ):AsTable()
        local Humans2 = Shine.Stream.Of( Team2Players ):Filter( IsHuman ):AsTable()
        if #Humans1 ~= #Humans2 then
            return #Humans1 < #Humans2 and 1 or 2
        end
        if SkillGetter( Player, 1 ) == nil then return nil end

        local function HasSkill( TeamPlayer )
            return SkillGetter( TeamPlayer, 1 ) ~= nil
        end
        local Skilled1 = Shine.Stream( Humans1 ):Filter( HasSkill ):AsTable()
        local Skilled2 = Shine.Stream( Humans2 ):Filter( HasSkill ):AsTable()
        if #Skilled1 == 0 or #Skilled2 == 0 then return nil end

        return Original.GetOptimalTeamForPlayer( self, Player, Skilled1, Skilled2, SkillGetter )
    end

    -- Shine asks for the server console too when it runs sh_teamstats.
    function Shuffle:GetHistoricHappinessWeightForClient( Client )
        return Client and Original.GetHistoricHappinessWeightForClient( self, Client ) or 1
    end

    -- Shine divides by the highest score, which is 0 if nobody has scored yet.
    function Shuffle:NormaliseSkills( ScoreTable, Highest )
        return Original.NormaliseSkills( self, ScoreTable, Highest > 0 and Highest or 1 )
    end

    -- Makes sh_teamstats tell players that the shuffle is not the one of Shine, which its author asks for.
    function Shuffle:ShuffleTeams( ... )
        Original.ShuffleTeams( self, ... )
        if self.LastShuffleTeamLookup then
            self.LastShuffleTeamLookup.IsFunctionChanged = true
        end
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
