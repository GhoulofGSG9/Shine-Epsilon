return {
    behavior = "The shuffle finds balanced teams with few tries, and never makes them worse",
    run = function( h )
        h.Engine.StockPlugins.voterandom = true
        h:StartServer{ extendedshuffle = {}, voterandom = {} }
        local _, Shuffle = Shine:IsExtensionEnabled( "voterandom" )
        math.randomseed( 1 )

        -- Shine takes its own shuffle for changed here, because of the path the tests load it from.
        local Original = Shine.Plugins.extendedshuffle.Original
        local StockShuffle = Original.ShuffleTeams
        function Original.ShuffleTeams( ... )
            StockShuffle( ... )
            Shuffle.LastShuffleTeamLookup.IsFunctionChanged = false
        end

        local function Connect( Skill, Team, Virtual )
            local Client = h.Engine.Connect{ Virtual = Virtual }
            Client.Player.Team, Client.Player.Skill, Client.Player.SkillOffset = Team, Skill, 0
            return Client
        end

        -- Many beginners and few good players, like on a public server.
        local function FillServer( Count )
            while #h.Engine.Clients > 0 do h.Engine.Disconnect( h.Engine.Clients[ 1 ] ) end
            for i = 1, Count do Connect( math.floor( 4000 * math.random() ^ 3 ), i % 2 + 1 ) end
        end

        local function GetDifferences()
            local Averages, Deviations = {}, {}
            for Team = 1, 2 do
                local Skills = {}
                for _, Client in ipairs( h.Engine.Clients ) do
                    if Client.Player.Team == Team and not Client.Virtual then Skills[ #Skills + 1 ] = Client.Player.Skill end
                end
                Deviations[ Team ], Averages[ Team ] = math.StandardDeviation( Skills )
            end
            return math.abs( Averages[ 1 ] - Averages[ 2 ] ), math.abs( Deviations[ 1 ] - Deviations[ 2 ] )
        end

        h:Given( "servers with 8 to 25 players on two teams" )
        h:When( "the teams are shuffled, and then shuffled again" )
        local Worse = 0
        for i = 1, 90 do
            FillServer( 8 + i % 18 )
            local Before = Shuffle:GetCostFromDiff( GetDifferences() )
            for _ = 1, 2 do
                Shuffle:ShuffleTeams()
                local After = Shuffle:GetCostFromDiff( GetDifferences() )
                if After > Before + 1e-3 then Worse = Worse + 1 end
                Before = After
            end
        end
        h:Then( "no shuffle makes the teams worse", Worse == 0, "%d of 180 did", Worse )
        h:Then( "players are told that the shuffle is not the one of Shine", Shuffle:GetTeamStats().IsFunctionChanged )

        local function NewMember( Skill, Virtual )
            local Client = { GetIsVirtual = function() return Virtual == true end }
            return { Skill = Skill, Virtual = Virtual, GetClient = function() return Client end }
        end

        local function NewSkill() return math.floor( 4000 * math.random() ^ 3 ) end

        local function Rank( Member ) return Member.Skill end

        -- One run of the search. The shuffle does several and takes the best, which hides most mistakes of a single one.
        local function Search( TeamMembers )
            local Optimiser = Shuffle.TeamOptimiser( TeamMembers, Shuffle:ComputeTeamSkills( TeamMembers, Rank ), Rank )
            table.ShallowMerge( Shuffle.OptimisationParams, Optimiser, true )

            local Swaps, CommitSwap = 0, Optimiser.CommitSwap
            function Optimiser:CommitSwap()
                Swaps = Swaps + self.SwapCount
                return CommitSwap( self )
            end
            Optimiser:Optimise()
            return Optimiser.CurrentPotentialState.AverageDiffBefore, Swaps, Optimiser
        end

        h:Given( "small teams, half of them with one player more on one side" )
        h:When( "a single search runs, and then another one on its result" )
        local WrongAverages, SwappedAgain = 0, 0
        for i = 1, 200 do
            local TeamMembers = { {}, {} }
            for j = 1, 5 + i % 6 do
                local Members = TeamMembers[ ( i + j ) % 2 + 1 ]
                Members[ #Members + 1 ] = NewMember( NewSkill() )
            end

            local Difference = Search( TeamMembers )
            local Skills = Shuffle:ComputeTeamSkills( TeamMembers, Rank )
            local Expected = math.abs( Skills[ 1 ].Average - Skills[ 2 ].Average )
            if math.abs( Difference - Expected ) > 1e-6 then WrongAverages = WrongAverages + 1 end

            local _, Swaps = Search( TeamMembers )
            SwappedAgain = SwappedAgain + Swaps
        end
        h:Then( "it knows the real averages of the teams", WrongAverages == 0, "%d of 200 wrong", WrongAverages )
        h:Then( "the second search swaps nobody", SwappedAgain == 0, "%d swaps", SwappedAgain )

        h:Given( "teams in which all bots and all humans without a skill start on the same side" )
        h:When( "a single search runs" )
        local WrongCounts, UnevenHumans, UnevenSkilled = 0, 0, 0
        for i = 1, 200 do
            local TeamMembers = { {}, {} }
            for j = 1, 6 do
                TeamMembers[ 1 ][ j ] = NewMember( NewSkill() )
                TeamMembers[ 2 ][ j ] = NewMember( j > 1 + i % 5 and NewSkill() or nil, j <= i % 4 )
                if TeamMembers[ 2 ][ j ].Virtual then TeamMembers[ 2 ][ j ].Skill = nil end
            end

            local _, _, Optimiser = Search( TeamMembers )
            local Humans, Skilled = { 0, 0 }, { 0, 0 }
            for Team = 1, 2 do
                for _, Member in ipairs( TeamMembers[ Team ] ) do
                    if not Member.Virtual then Humans[ Team ] = Humans[ Team ] + 1 end
                    if Member.Skill then Skilled[ Team ] = Skilled[ Team ] + 1 end
                end
                if Optimiser.TeamSkills[ Team ].Count ~= Skilled[ Team ] or Optimiser.Humans[ Team ] ~= Humans[ Team ] then
                    WrongCounts = WrongCounts + 1
                end
            end
            if math.abs( Humans[ 1 ] - Humans[ 2 ] ) > 1 then UnevenHumans = UnevenHumans + 1 end
            if math.abs( Skilled[ 1 ] - Skilled[ 2 ] ) > 1 then UnevenSkilled = UnevenSkilled + 1 end
        end
        h:Then( "it knows how many humans and players with a skill each team has", WrongCounts == 0, "%d wrong", WrongCounts )
        h:Then( "both teams get as many humans, or one more", UnevenHumans == 0, "%d of 200 uneven", UnevenHumans )
        h:Then( "both teams get as many players with a skill, or one more", UnevenSkilled == 0, "%d of 200 uneven", UnevenSkilled )

        h:Given( "a server with 36 players" )
        FillServer( 36 )
        local Tries, SimulateSwap = 0, Shuffle.TeamOptimiser.SimulateSwap
        function Shuffle.TeamOptimiser:SimulateSwap( ... )
            Tries = Tries + 1
            return SimulateSwap( self, ... )
        end
        h:When( "the teams are shuffled" )
        Shuffle:ShuffleTeams()
        Shuffle.TeamOptimiser.SimulateSwap = nil
        h:Then( "few swaps are tried, as the server stands still meanwhile", Tries < 20000, "%d", Tries )

        h:Given( "servers with 18 players of about the same skill and a bot as commander" )
        h:When( "the teams are shuffled" )
        local Deviations = {}
        for i = 1, 31 do
            FillServer( 0 )
            for j = 1, 18 do Connect( math.random( 1900, 2100 ), j % 2 + 1 ) end
            Connect( nil, 2, true ).bot = { isa = function( _, Name ) return Name == "CommanderBot" end }
            Shuffle:ShuffleTeams()
            _, Deviations[ i ] = GetDifferences()
        end
        table.sort( Deviations )
        h:Then( "the bot does not count as a player without any skill", Deviations[ 16 ] < 10, "%s", Deviations[ 16 ] )

        Shuffle.Config.ApplyToBots = true
        local function CountUneven( Prepare, Mode )
            local Uneven = 0
            for _ = 1, 40 do
                FillServer( 10 )
                for i = 1, 6 do Connect( nil, i % 2 + 1, true ) end
                Shuffle.TeamPreferences = {}
                if Prepare then
                    for i, Client in ipairs( h.Engine.Clients ) do Prepare( i, Client, Client.Player ) end
                end
                Shuffle:ShuffleTeams( nil, Mode )

                local Counts = { 0, 0 }
                for _, Client in ipairs( h.Engine.Clients ) do
                    if not Client.Virtual then Counts[ Client.Player.Team ] = Counts[ Client.Player.Team ] + 1 end
                end
                if Counts[ 1 ] ~= 5 then Uneven = Uneven + 1 end
            end
            return Uneven
        end

        h:Given( "servers with 10 players and 6 bots, which take part in the shuffle" )
        h:When( "the teams are shuffled" )
        local Uneven = CountUneven()
        h:Then( "each team has 5 of the players", Uneven == 0, "not in %d of 40", Uneven )

        h:Given( "8 of the players on the team that all of them want, and 5 whose skill is not loaded" )
        h:When( "the teams are shuffled" )
        Uneven = CountUneven( function( Index, Client, Player )
            Player.Team = ( Index <= 8 or Index > 14 ) and 1 or 2
            if Index <= 5 then Player.Skill, Player.SkillOffset = nil, nil end
            if Index <= 10 then Shuffle.TeamPreferences[ Client ] = 1 end
        end )
        h:Then( "each team has 5 of the players", Uneven == 0, "not in %d of 40", Uneven )

        h:Given( "3 of the players in the ready room" )
        h:When( "the teams are shuffled by kills and deaths, which Shine only looks up for the ready room" )
        Uneven = CountUneven( function( Index, _, Player )
            if Index <= 3 then Player.Team = kTeamReadyRoom end
            if Index <= 10 then Player.totalKills, Player.totalDeaths = math.random( 0, 20 ), math.random( 1, 20 ) end
        end, Shuffle.ShuffleMode.KDR )
        h:Then( "each team has 5 of the players", Uneven == 0, "not in %d of 40", Uneven )

        h:Given( "8 of the players on one team, and one in the ready room who has not killed anybody yet" )
        h:When( "the teams are shuffled by kills and deaths" )
        Uneven = CountUneven( function( Index, _, Player )
            Player.Team = ( Index <= 8 or Index > 14 ) and 1 or 2
            if Index == 10 then Player.Team, Player.totalKills, Player.totalDeaths = kTeamReadyRoom, 0, 0 end
        end, Shuffle.ShuffleMode.KDR )
        h:Then( "each team has 5 of the players", Uneven == 0, "not in %d of 40", Uneven )
        Shuffle.TeamPreferences = {}

        h:Given( "a marine with a skill of 3000 and an alien with 500" )
        FillServer( 0 )
        local Marine, Alien = Connect( 3000, 1 ).Player, Connect( 500, 2 ).Player
        h:When( "a player with 2000 joins" )
        local Team = Shuffle:GetOptimalTeamForPlayer( Connect( 2000, kTeamReadyRoom ).Player, { Marine }, { Alien },
            Shuffle.SkillGetters.GetHiveSkill )
        h:Then( "the weaker team gets the player", Team == 2, "%s", Team )

        h:Given( "5 marines with a bot as commander and 6 aliens, all with the same skill" )
        FillServer( 0 )
        local Marines, Aliens = { Connect( nil, 1, true ).Player }, {}
        for i = 1, 5 do Marines[ i + 1 ] = Connect( 2000, 1 ).Player end
        for i = 1, 6 do Aliens[ i ] = Connect( 2000, 2 ).Player end
        h:When( "players with a lower or a higher skill join" )
        local OnAliens = 0
        for _, Skill in ipairs{ 200, 1000, 1500, 3000 } do
            Team = Shuffle:GetOptimalTeamForPlayer( Connect( Skill, kTeamReadyRoom ).Player,
                table.QuickCopy( Marines ), table.QuickCopy( Aliens ), Shuffle.SkillGetters.GetHiveSkill )
            if Team ~= 1 then OnAliens = OnAliens + 1 end
        end
        h:Then( "the marines get them, as they have one human less", OnAliens == 0, "%d of 4 did not", OnAliens )

        h:Given( "two marines and two aliens with the same skill, which is not loaded for one marine" )
        Marines = { Connect( 1500, 1 ).Player, Connect( nil, 1 ).Player }
        Aliens = { Connect( 1500, 2 ).Player, Connect( 1500, 2 ).Player }
        h:When( "a better player joins" )
        local Joining = Connect( 2200, kTeamReadyRoom ).Player
        Team = Shuffle:GetOptimalTeamForPlayer( Joining, table.QuickCopy( Marines ), table.QuickCopy( Aliens ),
            Shuffle.SkillGetters.GetHiveSkill )
        h:Then( "the marines do not count as the weaker team", Team == 2, "%s", Team )

        h:When( "a player joins whose own skill is not loaded" )
        Team = Shuffle:GetOptimalTeamForPlayer( Connect( nil, kTeamReadyRoom ).Player, { Connect( 3000, 1 ).Player },
            { Connect( 500, 2 ).Player }, Shuffle.SkillGetters.GetHiveSkill )
        h:Then( "no team is better", Team == nil, "%s", Team )

        h:When( "no skill of the marines is loaded" )
        Team = Shuffle:GetOptimalTeamForPlayer( Joining, { Marines[ 2 ] }, { Aliens[ 1 ] },
            Shuffle.SkillGetters.GetHiveSkill )
        h:Then( "no team is better", Team == nil, "%s", Team )

        h:Given( "a marine commander with a field skill of 3000" )
        local Commander = Connect( 3000, 1 ).Player
        function Commander:isa( Name ) return Name == "Commander" end
        Commander.CommanderSkill, Commander.CommanderSkillOffset = 0, 0
        h:When( "this player has no commander skill yet" )
        local Skill = Shuffle.SkillGetters.GetHiveSkill( Commander, 1, true, true )
        h:Then( "the field skill counts", Skill == 3000, "%s", Skill )
        h:When( "this player has a commander skill of 1200" )
        Commander.CommanderSkill = 1200
        Skill = Shuffle.SkillGetters.GetHiveSkill( Commander, 1, true, true )
        h:Then( "the commander skill counts", Skill == 1200, "%s", Skill )
        Skill = Shuffle.SkillGetters.GetHiveSkill( Commander, 1, true, false )
        h:Then( "the field skill counts if the server does not use commander skill", Skill == 3000, "%s", Skill )
        Commander.Team = 2
        Skill = Shuffle.SkillGetters.GetHiveSkill( Commander, 2, true, true, { BlendAlienCommanderAndFieldSkills = true } )
        h:Then( "an alien counts with the average of both if the server wants that", Skill == 2100, "%s", Skill )

        h:When( "the skill of a player is not loaded yet" )
        local Loading = h.Engine.Connect().Player
        h:Then( "it is unknown for both teams", Shuffle.SkillGetters.GetHiveSkill( Loading, 1, true, true ) == nil
            and Shuffle.SkillGetters.GetHiveSkill( Loading, 2, true, true ) == nil )

        h:When( "the plugin is unloaded" )
        local Optimiser, Getters = Shuffle.TeamOptimiser, Shuffle.SkillGetters
        Shine:UnloadExtension( "extendedshuffle" )
        h:Then( "Shine has its own shuffle back",
            Shuffle.TeamOptimiser ~= Optimiser and Shuffle.SkillGetters ~= Getters
            and Shuffle.OptimisationParams.TakeSwapImmediately )
    end
}
