return {
    behavior = "Each finished round adds one line with length, winner and skill to the log of the map",
    run = function( h )
        h:Given( "a server with mapstats" )
        h:StartServer{ mapstats = {} }
        local Rules = GetGamerules()
        local Skills = { [ kTeam1Index ] = 1500.4, [ kTeam2Index ] = 1700 }
        Rules.playerRanking = { GetAveragePlayerSkill = function( _, teamtype ) return Skills[ teamtype ] or 1600 end }

        h:When( "the marines win after 90 seconds and the next round is a draw" )
        Rules.gameStartTime = Shared.GetTime() - 90
        Rules:EndGame( Rules:GetTeam1() )
        Rules:EndGame()

        local Log = h.Engine.Files[ "config://shine/logs/mapstats/ns2_test.txt" ] or ""
        local Lines = {}
        for Line in Log:gmatch( "[^\r\n]+" ) do Lines[ #Lines + 1 ] = Line end
        h:Then( "the log has a header and two rounds", #Lines == 3, "it is:\n%s", Log )
        h:Then( "the first names length, winner, alien and marine skill", Lines[ 2 ]:find( "01:30 Marines 1700 1500$" ), "%s", Lines[ 2 ] )
        h:Then( "the second is a draw", Lines[ 3 ]:find( " Draw", 1, true ), "%s", Lines[ 3 ] )
    end
}
