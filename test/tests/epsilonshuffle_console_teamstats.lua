return {
    behavior = "Players and the server console can look at the team stats",
    run = function( h )
        h.Engine.StockPlugins.voterandom = true
        h:StartServer{ epsilonshuffle = {}, voterandom = {} }
        local TeamStats = Shine.Commands.sh_teamstats.Func
        local _, Shuffle = Shine:IsExtensionEnabled( "voterandom" )

        h:Given( "a player who got the team they wanted last round" )
        local Client = h.Engine.Connect{ Name = "Happy" }
        Client.Player.Team = kTeam1Index
        Shuffle.HappinessHistory = { { [ tostring( Client:GetUserId() ) ] = true } }

        h:When( "the server console runs sh_teamstats" )
        local OK, Why = pcall( TeamStats )
        h:Then( "there is no error", OK, "%s", Why )
        h:Then( "it prints the stats", h:GetLog():find( "Team stats:", 1, true )
            and h:GetLog():find( "weighting multiplier: 1.", 1, true ), "%s", h:GetLog() )

        h:When( "the player runs it" )
        TeamStats( Client )
        h:Then( "their own weight still counts", h:WasTold( Client, "weighting multiplier: 0.5." ) )
    end
}
