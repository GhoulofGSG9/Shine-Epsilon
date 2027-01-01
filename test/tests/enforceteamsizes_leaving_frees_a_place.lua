return {
    behavior = "Spectators hear that a place is free when a player of a full team leaves the server",
    run = function( h )
        h:Given( "a marine team with room for one player, who is there, and a spectator" )
        local Team = { MaxPlayers = 1, TooManyMessage = "%s is full", InformAboutFreeSpace = { 3 }, InformMessage = "%s has room" }
        h:StartServer{ enforceteamsizes = { Teams = { Team1 = Team, Team2 = Team } } }
        local Marine = h.Engine.Connect{ Team = kTeam1Index }
        local Spectator = h.Engine.Connect{ Team = kSpectatorIndex }

        h:When( "the marine leaves the server" )
        h.Engine.Disconnect( Marine )
        h:Then( "the spectator hears about the free place", h:WasTold( Spectator, "Marines has room" ) )

        h:When( "a bot leaves an alien team with one player" )
        h.Engine.Connect{ Team = kTeam2Index }
        h.Engine.Disconnect( h.Engine.Connect{ Team = kTeam2Index, Virtual = true } )
        h:Then( "nobody hears of it, bots take no place", not h:WasTold( Spectator, "Aliens has room" ) )
    end
}
