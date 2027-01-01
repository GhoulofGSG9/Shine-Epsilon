return {
    behavior = "With AverageSkillFirst one very good player does not leave the average skill of small teams far apart",
    run = function( h )
        h.Engine.StockPlugins.voterandom = true
        h:StartServer{ extendedshuffle = { AverageSkillFirst = true }, voterandom = {} }
        local _, Shuffle = Shine:IsExtensionEnabled( "voterandom" )
        math.randomseed( 1 )

        -- The difference of the best of all possible teams.
        local function GetBest( Skills, Total )
            local Best = math.huge
            local function Pick( Index, Picked, Sum )
                if Picked == 6 then
                    Best = math.min( Best, math.abs( Total - 2 * Sum ) / 6 )
                elseif Index <= 12 then
                    Pick( Index + 1, Picked + 1, Sum + Skills[ Index ] )
                    Pick( Index + 1, Picked, Sum )
                end
            end
            Pick( 1, 0, 0 )
            return Best
        end

        h:Given( "servers with 12 players, one of them far better than the rest" )
        h:When( "the teams are shuffled" )
        local Worst = 0
        for _ = 1, 50 do
            while #h.Engine.Clients > 0 do h.Engine.Disconnect( h.Engine.Clients[ 1 ] ) end
            local Skills, Total = {}, 0
            for i = 1, 12 do
                local Player = h.Engine.Connect().Player
                Player.Team, Player.Skill, Player.SkillOffset = i % 2 + 1, i == 1 and 3500 or math.random( 0, 1800 ), 0
                Skills[ i ], Total = Player.Skill, Total + Player.Skill
            end
            Shuffle:ShuffleTeams()

            local Stats = Shuffle:GetTeamStats()
            local Difference = math.abs( Stats[ 1 ].Average - Stats[ 2 ].Average )
            Worst = math.max( Worst, Difference - math.max( GetBest( Skills, Total ), 75 ) )
        end
        h:Then( "the averages differ by about 75 or less, or by as little as possible", Worst < 5, "%s more", Worst )
    end
}
