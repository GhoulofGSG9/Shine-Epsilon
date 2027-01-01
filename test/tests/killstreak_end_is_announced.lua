return {
    behavior = "Ending a streak of five is announced with both names, and a sentry's kill counts for its owner",
    run = function( h )
        h:Given( "Ada with five kills, the last one by her sentry" )
        h:StartServer{ killstreak = { Streaks = { [ "3" ] = { Text = "%s is on a triple kill!" }, [ "5" ] = { Text = "%s is on multikill!" } } } }
        local Ada = h.Engine.Connect{ Name = "Ada", Team = kTeam1Index }
        local Bob = h.Engine.Connect{ Name = "Bob", Team = kTeam2Index }
        for _ = 1, 4 do GetGamerules():OnEntityKilled( Bob.Player, Ada.Player ) end
        local Sentry = h.Engine.NewEntity( Entity, { GetOwner = function() return Ada.Player end } )
        GetGamerules():OnEntityKilled( Bob.Player, Sentry )
        h:Then( "the five kills were announced", h:WasTold( Bob, "Ada is on multikill!" ) )

        h:When( "Bob kills Ada" )
        GetGamerules():OnEntityKilled( Ada.Player, Bob.Player )
        h:Then( "everyone hears who ended it", h:WasTold( Ada, "Ada has been stopped by Bob" ) )

        h:When( "Ada kills Bob after his single kill" )
        GetGamerules():OnEntityKilled( Bob.Player, Ada.Player )
        h:Then( "that is no streak to stop", not h:WasTold( Ada, "Bob has been stopped" ) )
    end
}
