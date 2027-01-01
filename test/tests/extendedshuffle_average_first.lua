return {
    behavior = "With AverageSkillFirst one very good player does not leave the average skill of small teams far apart",
    run = function( h )
        h.Engine.StockPlugins.voterandom = true
        h:StartServer{ extendedshuffle = { AverageSkillFirst = true }, voterandom = {} }
        local _, Shuffle = Shine:IsExtensionEnabled( "voterandom" )
        math.randomseed( 1 )

        h:Given( "servers with 12 players, one of them far better than the rest" )
        h:When( "the teams are shuffled" )
        local Worst = 0
        for _ = 1, 50 do
            while #h.Engine.Clients > 0 do h.Engine.Disconnect( h.Engine.Clients[ 1 ] ) end
            for i = 1, 12 do
                local Player = h.Engine.Connect().Player
                Player.Team, Player.Skill, Player.SkillOffset = i % 2 + 1, i == 1 and 3500 or math.random( 0, 1800 ), 0
            end
            Shuffle:ShuffleTeams()

            local Stats = Shuffle:GetTeamStats()
            Worst = math.max( Worst, math.abs( Stats[ 1 ].Average - Stats[ 2 ].Average ) )
        end
        h:Then( "the averages differ by less than what Shine lets players vote against", Worst < 75, "%s", Worst )
    end
}
