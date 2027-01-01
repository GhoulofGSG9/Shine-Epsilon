local function NewServer( h )
    local Team = { MaxPlayers = 2, TooManyMessage = "%s is full", InformAboutFreeSpace = { 3 }, InformMessage = "%s has room" }
    h:StartServer{ enforceteamsizes = { Teams = { Team1 = Team, Team2 = Team } } }
end

return {
    behavior = "Nobody gets into a full team, bots do not count, and spectators hear when a place is free",
    run = function( h )
        h:Given( "a limit of 2 per team, with one player and one bot on the marines" )
        NewServer( h )
        local First = h.Engine.Connect{ Team = kTeam1Index }
        h.Engine.Connect{ Team = kTeam1Index, Virtual = true }

        h:When( "a second player joins the marines" )
        local Second = h.Engine.Connect{ Team = kTeam1Index }
        h:Then( "they get in", Second.Player:GetTeamNumber() == kTeam1Index )

        h:When( "a third player joins the marines" )
        local Third = h.Engine.Connect{ Team = kTeam1Index }
        h:Then( "they stay in the ready room", Third.Player:GetTeamNumber() == kTeamReadyRoom )
        h:Then( "they are told why", h:WasTold( Third, "Marines is full" ) )

        h:When( "they spectate and a marine goes to the ready room" )
        GetGamerules():JoinTeam( Third.Player, kSpectatorIndex )
        GetGamerules():JoinTeam( First.Player, kTeamReadyRoom )
        h:Then( "the spectator hears about the free place", h:WasTold( Third, "Marines has room" ) )

        GetGamerules():JoinTeam( Third.Player, kTeam1Index )
        h:Then( "and can take it", Third.Player:GetTeamNumber() == kTeam1Index )
    end
}
