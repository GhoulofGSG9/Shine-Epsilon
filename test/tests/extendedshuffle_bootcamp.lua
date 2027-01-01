return {
    behavior = "On a bootcamp server the shuffle handles everybody who can play there, and nobody else",
    run = function( h )
        h.Engine.StockPlugins.voterandom = true
        h:StartServer{ extendedshuffle = {}, voterandom = {} }
        function Player:GetCanPlayBootcamp() return self.CanPlay or false end

        local IsLoaded, Shuffle = Shine:IsExtensionEnabled( "voterandom" )
        h:Then( "the shuffle plugin of Shine runs", IsLoaded )
        h:Then( "it is extended, although it loads later", Shine.Plugins.extendedshuffle.Shuffle == Shuffle )

        local function Connect( Name, Team, IsRookie, CanPlay )
            local Client = h.Engine.Connect{ Name = Name }
            Client.Player.Team, Client.Player.IsRookie, Client.Player.CanPlay = Team, IsRookie, CanPlay
            return Client
        end

        local function Names( List )
            local Out = {}
            for i = 1, #List do Out[ i ] = List[ i ]:GetName() end
            table.sort( Out )
            return table.concat( Out, " " )
        end

        h:Given( "a bootcamp server with rookies, players who know the game, and waiting players who are too skilled" )
        GetGamerules().gameInfo.rookieMode = true
        local Waiting = Connect( "RookieWaiting", kTeamReadyRoom, true, true )
        local Veteran = Connect( "VeteranWaiting", kTeamReadyRoom, false, true )
        local Expert = Connect( "ExpertWaiting", kTeamReadyRoom, false, false )
        Connect( "ExpertRookieWaiting", kTeamReadyRoom, true, false )
        Connect( "RookieMarine", kTeam1Index, true, true )
        Connect( "VeteranMarine", kTeam1Index, false, true )
        Shuffle.FriendGroups = {
            { Clients = { Waiting, Veteran, Expert } },
            { Clients = { Expert, Waiting } }
        }

        Shuffle.TeamPreferences[ Veteran ], Shuffle.TeamPreferences[ Expert ] = 2, 1

        h:When( "the plugin is unloaded" )
        Shine:UnloadExtension( "extendedshuffle" )
        local _, Teams = Shuffle:GetTargetsForSorting()
        h:Then( "the shuffle leaves out the veteran on the marines", Names( Teams[ 1 ] ) == "RookieMarine",
            "%s", Names( Teams[ 1 ] ) )

        h:When( "the plugin is loaded and teams get shuffled" )
        local Started, Why = h:LoadPlugin( "extendedshuffle" )
        h:Then( "it starts", Started, "%s", Why )
        local Targets, TeamMembers = Shuffle:GetTargetsForSorting()
        h:Then( "both marines are shuffled", Names( TeamMembers[ 1 ] ) == "RookieMarine VeteranMarine",
            "%s", Names( TeamMembers[ 1 ] ) )
        h:Then( "only waiting players who can play are put on a team", Names( Targets ) == "RookieWaiting VeteranWaiting",
            "%s", Names( Targets ) )
        local Groups = TeamMembers.PlayerGroups
        h:Then( "groups of friends lose those who cannot play", #Groups == 1
            and Names( Groups[ 1 ].Players ) == "RookieWaiting VeteranWaiting", "%d groups", #Groups )
        h:Then( "those who cannot play have no say in the team of the group",
            TeamMembers.TeamPreferences[ Waiting.Player ] == 2 and TeamMembers.TeamPreferences[ Veteran.Player ] == 2,
            "%s", TeamMembers.TeamPreferences[ Waiting.Player ] )
        h:Then( "a waiting veteran counts for the vote, an expert does not",
            Shuffle:IsPlayerEligibleForShuffle( nil, Veteran.Player, Shuffle:IsRookieModeEnabled( GetGamerules() ) )
            and not Shuffle:IsPlayerEligibleForShuffle( nil, Expert.Player, Shuffle:IsRookieModeEnabled( GetGamerules() ) ) )

        h:When( "it is not a bootcamp server" )
        GetGamerules().gameInfo.rookieMode = false
        h:Then( "everybody is shuffled", #Shuffle:GetTargetsForSorting() == 4, "%d", #Shuffle:GetTargetsForSorting() )

        h:When( "the shuffle plugin is reloaded" )
        GetGamerules().gameInfo.rookieMode = true
        Shine:UnloadExtension( "voterandom" )
        h:Then( "it starts again", ( Shine:EnableExtension( "voterandom" ) ) )
        h:Then( "it is still extended", #Shuffle:GetTargetsForSorting() == 2, "%d", #Shuffle:GetTargetsForSorting() )
        h:Then( "nothing went wrong", not h.Errors[ 1 ], "%s", h.Errors[ 1 ] )
    end
}
