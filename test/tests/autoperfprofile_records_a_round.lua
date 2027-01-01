return {
    behavior = "The server records performance from the start of a round",
    run = function( h )
        h:Given( "a server with autoperfprofile" )
        h:StartServer{ autoperfprofile = {} }
        h:Then( "nothing is recorded before the round", #h.Engine.ConsoleCommands == 0 )

        h:When( "a round starts" )
        GetGamerules():SetGameState( kGameState.Started )
        h:Then( "the recording starts", h.Engine.ConsoleCommands[ 1 ] == "p_logall" )

        h:When( "the plugin is unloaded" )
        Shine:UnloadExtension( "autoperfprofile" )
        h:Then( "the recording ends", h.Engine.ConsoleCommands[ 2 ] == "p_endlog" )
    end
}
