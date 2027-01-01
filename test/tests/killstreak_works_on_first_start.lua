return {
    behavior = "Streaks are announced from the first start, when the plugin has only just written its config",
    run = function( h )
        h:Given( "a server that runs killstreak for the first time" )
        h:StartServer{ killstreak = {} }
        local Ada = h.Engine.Connect{ Name = "Ada", Team = kTeam1Index }
        local Bob = h.Engine.Connect{ Name = "Bob", Team = kTeam2Index }

        h:When( "a player kills three times" )
        for _ = 1, 3 do GetGamerules():OnEntityKilled( Bob.Player, Ada.Player ) end
        h:Then( "everyone hears of it", h:WasTold( Bob, "Ada is on a triple kill!" ), "nothing is announced" )
    end
}
