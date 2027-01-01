return {
    behavior = "Three kills in a row are announced to everyone, and dying starts the count again",
    run = function( h )
        h:Given( "two players on different teams" )
        h:StartServer{ killstreak = { Streaks = { [ "3" ] = { Text = "%s is on a triple kill!" } } } }
        local Ada = h.Engine.Connect{ Name = "Ada", Team = kTeam1Index }
        local Bob = h.Engine.Connect{ Name = "Bob", Team = kTeam2Index }
        local function Kill( Attacker, Victim )
            GetGamerules():OnEntityKilled( Victim.Player, Attacker.Player )
        end

        h:When( "Ada kills twice, dies, and kills twice again" )
        Kill( Ada, Bob )
        Kill( Ada, Bob )
        Kill( Bob, Ada )
        Kill( Ada, Bob )
        Kill( Ada, Bob )
        h:Then( "nothing is announced", not h:WasTold( Bob, "triple kill" ) )

        h:When( "Ada kills a third time" )
        Kill( Ada, Bob )
        h:Then( "everyone hears of it", h:WasTold( Bob, "Ada is on a triple kill!" ) and h:WasTold( Ada, "Ada is on a triple kill!" ) )
    end
}
