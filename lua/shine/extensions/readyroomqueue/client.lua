local Plugin = ...

local VoteMenu = Shine.VoteMenu

local Exp = math.exp
local Max = math.max
local Min = math.min
local Sqrt = math.sqrt
local StringFormat = string.format

Plugin.SeedPrefType = table.AsEnum{
    "ASK", "ALWAYS", "NEVER"
}

Plugin.HasConfig = true
Plugin.ConfigName = "ReadyRoomQueue.json"
Plugin.DefaultConfig = {
    SeedPref = Plugin.SeedPrefType.ASK,
    SeedPrefAsked = false
}
Plugin.CheckConfig = true
Plugin.CheckConfigTypes = true

do
    local Validator = Shine.Validator()
    Validator:AddFieldRule( "SeedPref", Validator.InEnum( Plugin.SeedPrefType, Plugin.DefaultConfig.SeedPref ) )
    Plugin.ConfigValidator = Validator
end

Plugin.SeedRescoreInterval = 60
Plugin.MaxSeedCandidates = 10
Plugin.MaxSeedBootcampCandidates = 5

--[[
    Ranks a seed candidate. The formula is GMSBEntry.lua's UpdateServerRanking
    (ns2/lua/menu2/NavBar/Screens/ServerBrowser/GMSBEntry.lua), so a seed target ranks the way the server
    browser would rank it. With Seed set, the factors that judge the server's current population are
    neutral, because the whole group arrives together, and passworded, blocked or too distant servers score 0.
]]
function Plugin.ScoreCandidate( In )
    if In.Seed and ( In.Passworded or In.Blocked or In.Ping > In.MaxPing ) then
        return 0
    end

    local Players = In.Players
    local MaxPlayer = In.MaxPlayers - In.Reserved

    local Viability = 1 / ( 1 + Exp( -0.5 * ( Players - 12 ) ) )
    local DViability = ( 201.714 * Exp( 0.5 * Players ) ) / ( 403.429 + Exp( 0.5 * Players ) ) ^ 2
    local Player = 0.5 * Viability + 0.5 * DViability * Max( 0, Min( MaxPlayer, 24 ) - Players - 1 )

    local Ping = 1 / ( 1 + Exp( 1 / 40 * ( In.Ping - 150 ) ) )

    local PerfScore = In.PerfScore * In.PerfQuality / 100
    local Perf = 1 / ( 1 + Exp( -PerfScore / 5 ) )

    local Fav = In.Favorite and 2 or 1
    local Ranked = In.Mode == "ns2" and In.Ranked and 1.5 or 1
    local History = In.Historical and In.Now - In.LastConnect <= 600 and 0.5 or 1
    local Arcade = In.Mode == "ns2" and 1 or 0.6

    local Skill, Empty, Blocked, Full, Joinable, Friend, RookieOnly = 1, 1, 1, 1, 1, 1, 1

    if not In.Seed then
        local SkillDistance = Sqrt( ( In.ServerSkill - In.PlayerSkill ) ^ 2 + In.ServerSkillDeviation ^ 2 )
        Skill = ( Players < 2 or In.PlayerSkill == -1 ) and 1
            or Exp( -0.1 * SkillDistance * Sqrt( Players - 1 ) / 346.41 )
        Empty = Players > 0 and 1 or 0.5
        Blocked = In.Blocked and 0.000001 or 1
        Full = Players >= MaxPlayer and not In.Favorite and 0.5 or 1
        Joinable = ( not In.Passworded or In.Favorite or In.Friends ) and 1 or 0.02
        Friend = In.Friends and 1.2 or 1

        RookieOnly = Joinable == 1 and 0.3 or 1
        if In.RookieOnly then
            if In.CanPlayBootcamp then
                RookieOnly = 1 + ( 1 / Exp( 0.125 * ( In.PlayerLevel - kRookieOnlyLevel ) ) )
            end
        elseif In.PlayerLevel == -1 or In.PlayerLevel > kRookieOnlyLevel or not In.CanPlayBootcamp then
            RookieOnly = 1
        end
    end

    return Player * Ping * Perf * Skill * Full * Joinable * Empty * Fav * Blocked * Friend * RookieOnly
        * Ranked * History * Arcade
end

-- The server browser's own files: older versions stored a list of entries, newer ones an address set.
local function LoadAddressSet( FileName )
    local Loaded = LoadConfigFile( FileName ) or {}
    if #Loaded == 0 then return Loaded end

    local Set = {}
    for i = 1, #Loaded do
        if Loaded[ i ].address then
            Set[ Loaded[ i ].address ] = true
        end
    end

    return Set
end

local function LoadHistory()
    local History = {}
    local Loaded = LoadConfigFile( "HistoryServers.json" ) or {}

    for i = 1, #Loaded do
        local Entry = Loaded[ i ]
        if Entry.address and Entry.lastConnect then
            History[ Entry.address ] = Entry
        end
    end

    return History
end

function Plugin:Initialise()
    self:AddClientSetting( "SeedPref", "sh_seedpref", {
        Type = "Radio",
        Options = self.SeedPrefType,
        Description = "SEED_PREF_DESCRIPTION",
        CommandMessage = "Seed queue preference set to: %s",
        OnChange = function( self )
            self:SendSeedPref()
            self:UpdateSeedScoring()
        end
    } )

    return true
end

function Plugin:SendSeedPref()
    if not self.SeedURL then return end

    self:SendNetworkMessage( "SeedPref", { Pref = self.Config.SeedPref:lower() }, true )
end

function Plugin:ReceiveSeedActive( Data )
    if Data.URL == "" then
        self.SeedURL = nil
        self:DestroyTimer( "SeedRescore" )
        self:CloseSeedOffer()
        return
    end

    self.SeedURL = Data.URL
    self:SendSeedPref()

    if not self.Config.SeedPrefAsked then
        self.Config.SeedPrefAsked = true
        self:SaveConfig( true )
        self:Notify( self:GetPhrase( "SEED_PREF_ASK" ) )
    end

    self:UpdateSeedScoring()
end

function Plugin:IsSeedOptedOut()
    return self.Config.SeedPref == self.SeedPrefType.NEVER
end

-- Opted out players never contact the coordinator or ping its candidates.
function Plugin:UpdateSeedScoring()
    if not self.SeedURL or self:IsSeedOptedOut() then
        self:DestroyTimer( "SeedRescore" )
        self:CloseSeedOffer()
        return
    end

    if self:TimerExists( "SeedRescore" ) then return end

    -- The server forgets the scores of a player that opted out, so score the list again from scratch.
    self.SeedVersion = nil
    self:RefreshSeedCandidates()
    self:CreateTimer( "SeedRescore", self.SeedRescoreInterval, -1, function()
        self:RefreshSeedCandidates()
    end )
end

function Plugin:RefreshSeedCandidates()
    local URL = self.SeedURL
    if not URL or self:IsSeedOptedOut() then return end

    Shared.SendHTTPRequest( URL.."/seedqueue/candidates", "GET", {}, function( Body )
        if self.SeedURL ~= URL or type( Body ) ~= "string" then return end

        local Ok, Data = pcall( json.decode, Body )
        if not Ok or type( Data ) ~= "table" or type( Data.candidates ) ~= "table" then return end

        if Data.version == nil or Data.version ~= self.SeedVersion then
            self.SeedVersion = Data.version
            self.SeedScored = {}
            self.SeedPings = {}
        end

        -- Also retries candidates whose refresh never called back, the engine drops it on failure.
        self:ScoreSeedCandidates( Data )
    end )
end

function Plugin:ScoreSeedCandidates( Data )
    if not Client.RefreshServer then return end

    local URL = self.SeedURL
    local Scored = self.SeedScored
    local Version = tostring( Data.version )
    local Favorites = LoadAddressSet( "FavoriteServers.json" )
    local Blocked = LoadAddressSet( "BlockedServers.json" )
    local History = LoadHistory()
    local GroupSize = tonumber( Data.groupSize ) or 12
    local MaxPing = tonumber( Data.maxPing ) or 150

    local function SendScore( Address, Score )
        Scored[ Address ] = true
        self:SendNetworkMessage( "SeedScore", { Address = Address, Score = Score, Version = Version }, true )
    end

    local function ScoreCandidate( Candidate, CanPlay )
        local Address = type( Candidate ) == "table" and Candidate.address

        if type( Address ) == "string" and not Scored[ Address ] then
            -- A 0 is sent too, any score for a new candidate list replaces the old list's scores.
            if Blocked[ Address ] or not CanPlay then
                SendScore( Address, 0 )
            else
                Client.RefreshServer( Address, function( Info )
                    if self.SeedURL ~= URL or self.SeedScored ~= Scored or type( Info ) ~= "table" then return end

                    self.SeedPings[ Address ] = Info.ping

                    local HistoryEntry = History[ Address ]
                    local Score = self.ScoreCandidate{
                        Seed = true,
                        Players = GroupSize,
                        MaxPlayers = tonumber( Candidate.maxPlayers ) or Info.maxPlayers or 0,
                        Reserved = tonumber( Candidate.reserved ) or Info.numReservedSlots or 0,
                        Ping = tonumber( Info.ping ) or 999,
                        MaxPing = MaxPing,
                        PerfScore = tonumber( Info.performanceScore ) or 0,
                        PerfQuality = tonumber( Info.performanceQuality ) or 0,
                        Mode = Info.mode,
                        Ranked = Candidate.ranked == true,
                        Passworded = Info.requiresPassword == true,
                        Favorite = Favorites[ Address ] == true,
                        Blocked = false,
                        Historical = HistoryEntry ~= nil,
                        LastConnect = HistoryEntry and tonumber( HistoryEntry.lastConnect ) or 0,
                        Now = Shared.GetSystemTime()
                    }

                    SendScore( Address, Score )
                end )
            end
        end
    end

    for i = 1, Min( #Data.candidates, self.MaxSeedCandidates ) do
        ScoreCandidate( Data.candidates[ i ], true )
    end

    local Bootcamps = Data.bootcampCandidates
    if type( Bootcamps ) ~= "table" or #Bootcamps == 0 then return end

    local Player = Client.GetLocalPlayer()
    local Skill = Player and Player.GetPlayerSkill and Player:GetPlayerSkill() or -1
    -- Until the skill has loaded, leave these servers unscored. The next refresh tries them again.
    if Skill < 0 then return end

    -- Same rule as ScoringMixin:GetCanPlayBootcamp, which only the server has.
    local CanPlayBootcamp = GetPlayerSkillTier( Skill, false, Player:GetAdagradSum() ) <= kRookieMaxSkillTier
    for i = 1, Min( #Bootcamps, self.MaxSeedBootcampCandidates ) do
        ScoreCandidate( Bootcamps[ i ], CanPlayBootcamp )
    end
end

function Plugin:CloseSeedOffer()
    self.SeedOffer = nil
    self:DestroyTimer( "SeedOfferExpire" )
    Shine.ScreenText.Remove( "SeedOffer" )
end

function Plugin:ReceiveSeedOffer( Data )
    if not self.SeedURL or self:IsSeedOptedOut() then return end

    self.SeedOffer = Data

    local Ping = self.SeedPings and self.SeedPings[ Data.Address ]
    local Text = self:GetInterpolatedPhrase( "SEED_OFFER", {
        Count = Data.Count,
        Name = Data.Name,
        Ping = Ping or "?"
    } )

    -- ScreenText formats the remaining time into the text.
    Shine.ScreenText.Add( "SeedOffer", {
        X = 0.5, Y = 0.3,
        Text = Text:gsub( "%%", "%%%%" ).." %s",
        Duration = Data.Time,
        R = 255, G = 160, B = 0,
        Alignment = 1,
        Size = 2,
        FadeIn = 0.5
    } )

    self:CreateTimer( "SeedOfferExpire", Data.Time + 15, 1, function()
        self:CloseSeedOffer()
    end )

    if not VoteMenu.Visible then
        Shine.OpenVoteMenu()
    end
    VoteMenu:SetPage( "SeedOffer" )

    Client.WindowNeedsAttention()
end

function Plugin:AnswerSeedOffer( Accept )
    if not self.SeedOffer or self.SeedOffer.Answered then return end

    self.SeedOffer.Answered = true
    Shine.ScreenText.Remove( "SeedOffer" )

    self:SendNetworkMessage( "SeedAnswer", { Accept = Accept }, true )
    self:Notify( self:GetPhrase( Accept and "SEED_ACCEPTED" or "SEED_DECLINED" ) )
end

function Plugin:ReceiveSeedClosed( Data )
    if not self.SeedOffer then return end

    self:CloseSeedOffer()
    self:Notify( self:GetPhrase( "SEED_CLOSED_"..Data.Reason:upper() ) )
end

function Plugin:Cleanup()
    Shine.ScreenText.Remove( "SeedOffer" )

    self.SeedURL = nil
    self.SeedVersion = nil
    self.SeedOffer = nil

    return self.BaseClass.Cleanup( self )
end

VoteMenu:AddPage( "SeedOffer", function( self )
    self:AddBottomButton( Plugin:GetPhrase( "BACK" ), function()
        self:SetPage( "Main" )
    end )

    if Plugin.SeedOffer and not Plugin.SeedOffer.Answered then
        self:AddSideButton( Plugin:GetPhrase( "SEED_YES" ), function()
            Plugin:AnswerSeedOffer( true )
            return true
        end )
        self:AddSideButton( Plugin:GetPhrase( "SEED_NO" ), function()
            Plugin:AnswerSeedOffer( false )
            return true
        end )
    end

    -- Main only links here while an offer is open.
    self:AddSideButton( Plugin:GetPhrase( "SEED_PREF_BUTTON" ), function()
        self:SetPage( "SeedPref" )
    end )
end )

VoteMenu:AddPage( "SeedPref", function( self )
    self:AddBottomButton( Plugin:GetPhrase( "BACK" ), function()
        self:SetPage( "Main" )
    end )

    for i = 1, #Plugin.SeedPrefType do
        local Pref = Plugin.SeedPrefType[ i ]
        self:AddSideButton( Plugin:GetPhrase( Pref ), function()
            Shared.ConsoleCommand( "sh_seedpref "..Pref )
            return true
        end )
    end
end )

VoteMenu:EditPage( "Main", function( self )
    if not Plugin.Enabled or not Plugin.SeedURL then return end

    local Pending = Plugin.SeedOffer and not Plugin.SeedOffer.Answered
    self:AddSideButton( Plugin:GetPhrase( Pending and "SEED_OFFER_BUTTON" or "SEED_PREF_BUTTON" ), function()
        self:SetPage( Pending and "SeedOffer" or "SeedPref" )
    end )
end )

function Plugin:OnFirstThink()
    if not GUIScoreboard or not GUIScoreboard.UpdateTeam then return end

    -- Same hook name and mode as voterandom, so whichever plugin sets it up first, the method is wrapped only once.
    Shine.Hook.SetupClassHook( "GUIScoreboard", "UpdateTeam", "OnGUIScoreboardUpdateTeam", "PassivePost" )
end

function Plugin:GetQueuePositions()
    local QueueOrder = self.dt.QueueOrder
    if QueueOrder ~= self.QueueOrder then
        self.QueueOrder = QueueOrder
        self.QueuePositions = {}

        local Position = 0
        for Entry in QueueOrder:gmatch( "[^,]+" ) do
            Position = Position + 1

            local ClientID = tonumber( Entry )
            if ClientID then
                self.QueuePositions[ ClientID ] = Position
            end
        end
    end

    return self.QueuePositions
end

-- Runs after vanilla has filled in the rows. The text must stay "Queue: N" in English, other scoreboard mods
-- match it with the pattern "^Queue: %d+$".
function Plugin:OnGUIScoreboardUpdateTeam( Scoreboard, Team )
    if type( Team ) ~= "table" or Team.TeamNumber ~= kTeamReadyRoom or type( Team.PlayerList ) ~= "table" then
        return
    end

    local QueuePositions = self:GetQueuePositions()

    for i = 1, #Team.PlayerList do
        local Row = Team.PlayerList[ i ]
        local Position = type( Row ) == "table" and QueuePositions[ Row.ClientIndex ]
        if Position and Row.Status and Row.Status.SetText then
            Row.Status:SetText( StringFormat( "Queue: %d", Position ) )
        end
    end
end

function Plugin:ReceiveQueueLeft()
    self:Notify( self:GetPhrase( "QUEUE_LEAVE" ) )

    Client.WindowNeedsAttention()
end
