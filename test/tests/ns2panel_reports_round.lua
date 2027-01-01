return {
    behavior = "The stats of a round are sent to ns2panel once, and again when there is no answer",
    run = function( h )
        h:Given( "a server with an ns2panel token" )
        h:StartServer{ ns2panel = { AuthToken = "secret" } }
        function CHUDGetLastRoundStats() return { ServerInfo = { name = "Test server" } } end

        h:When( "the game saves the stats of a round" )
        StatsUI_SaveRoundStats( GetGamerules():GetTeam1() )
        local Request = h.Engine.Requests[ 1 ] or {}
        h:Then( "they go to ns2panel", Request.URL == "https://ns2panel.com/new-round" and Request.Method == "POST", "%s", Request.URL )
        h:Then( "with the token and the stats",
            Request.Params.authToken == "secret" and json.decode( Request.Params.stats ).ServerInfo.name == "Test server" )

        h:When( "ns2panel does not answer for 6 seconds, then does" )
        h:Advance( 6 )
        h:Then( "they are sent again", #h.Engine.Requests == 2, "%d requests", #h.Engine.Requests )
        h.Engine.Requests[ 2 ].Reply( "{}" )
        h:Advance( 30 )
        h:Then( "and then no more", #h.Engine.Requests == 2, "%d requests", #h.Engine.Requests )
    end
}
