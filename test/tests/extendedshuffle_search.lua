return {
    behavior = "The shuffle finds balanced teams with few tries, and never makes them worse",
    run = function( h )
        h.Engine.StockPlugins.voterandom = true
        h:StartServer{ extendedshuffle = {}, voterandom = {} }
        local _, Shuffle = Shine:IsExtensionEnabled( "voterandom" )
        math.randomseed( 1 )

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

        -- One run of the search. The shuffle does several and takes the best, which hides most mistakes of a single one.
        local function Search( TeamMembers )
            local function Rank( Skill ) return Skill end
            local Optimiser = Shuffle.TeamOptimiser( TeamMembers, Shuffle:ComputeTeamSkills( TeamMembers, Rank ), Rank )
            table.ShallowMerge( Shuffle.OptimisationParams, Optimiser, true )

            local Swaps, CommitSwap = 0, Optimiser.CommitSwap
            function Optimiser:CommitSwap()
                Swaps = Swaps + self.SwapCount
                return CommitSwap( self )
            end
            Optimiser:Optimise()
            return Optimiser.CurrentPotentialState.AverageDiffBefore, Swaps
        end

        h:Given( "small teams, half of them with one player more on one side" )
        h:When( "a single search runs, and then another one on its result" )
        local WrongAverages, SwappedAgain = 0, 0
        for i = 1, 200 do
            local TeamMembers = { {}, {} }
            for j = 1, 5 + i % 6 do
                local Members = TeamMembers[ ( i + j ) % 2 + 1 ]
                Members[ #Members + 1 ] = math.floor( 4000 * math.random() ^ 3 ) + j / 100
            end

            local Difference = Search( TeamMembers )
            local Expected = math.abs( table.Average( TeamMembers[ 1 ] ) - table.Average( TeamMembers[ 2 ] ) )
            if math.abs( Difference - Expected ) > 1e-6 then WrongAverages = WrongAverages + 1 end

            local _, Swaps = Search( TeamMembers )
            SwappedAgain = SwappedAgain + Swaps
        end
        h:Then( "it knows the real averages of the teams", WrongAverages == 0, "%d of 200 wrong", WrongAverages )
        h:Then( "the second search swaps nobody", SwappedAgain == 0, "%d swaps", SwappedAgain )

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

        h:Given( "a marine with a skill of 3000 and an alien with 500" )
        FillServer( 0 )
        local Marine, Alien = Connect( 3000, 1 ).Player, Connect( 500, 2 ).Player
        h:When( "a player with 2000 joins" )
        local Team = Shuffle:GetOptimalTeamForPlayer( Connect( 2000, kTeamReadyRoom ).Player, { Marine }, { Alien },
            Shuffle.SkillGetters.GetHiveSkill )
        h:Then( "the weaker team gets the player", Team == 2, "%s", Team )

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
