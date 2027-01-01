return {
    behavior = "After a round ns2panel gets the new skill of every player, but nothing about bots",
    run = function( h )
        h:Given( "a server with an ns2panel token, a player and a bot" )
        h:StartServer{ ns2panel = { AuthToken = "secret", PlayerSkillReport = { Enabled = true, MaxSubmitRetries = 1, SubmitTimeout = 5 } } }
        h.Engine.Connect{ SteamID = 77, Team = kTeam1Index }
        h.Engine.Connect{ Team = kTeam2Index, Virtual = true }
        local Before = #h.Engine.Requests

        h:When( "the game has the results of a round" )
        h.Engine.Fire( "ProcessRoundStatsCompleted" )
        h:Then( "one report is sent", #h.Engine.Requests == Before + 1, "%d are", #h.Engine.Requests - Before )
        local Request = h.Engine.Requests[ #h.Engine.Requests ]
        h:Then( "it goes to ns2panel", Request.URL:find( "/api/player-skill-report", 1, true ), "%s", Request.URL )
        h:Then( "it is about the player", json.decode( Request.Params.player ).steam_id == 77 )

        h:When( "the plugin is off and another round ends" )
        Shine:UnloadExtension( "ns2panel" )
        h.Engine.Fire( "ProcessRoundStatsCompleted" )
        h:Then( "nothing is sent", #h.Engine.Requests == Before + 1, "%d are", #h.Engine.Requests - Before - 1 )
    end
}
