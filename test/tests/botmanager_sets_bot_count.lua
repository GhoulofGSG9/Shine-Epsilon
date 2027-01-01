return {
    behavior = "An admin can change the number of bots, and the change is only kept when asked for",
    run = function( h )
        h:Given( "a server with botmanager and 6 bots in its config" )
        h:StartServer{ botmanager = { MaxBots = 6 } }
        h:Then( "the game gets 6 bots without commanders",
            GetGamerules().MaxBots == 6 and not GetGamerules().CommanderBots, "%s bots", GetGamerules().MaxBots )

        h:When( "an admin sets 10 bots for now" )
        h:Command( nil, "sh_maxbots", "10" )
        h:Then( "the game gets 10 bots", GetGamerules().MaxBots == 10, "%s bots", GetGamerules().MaxBots )
        h:Then( "the config still says 6", Shine.Plugins.botmanager.Config.MaxBots == 6 )

        h:When( "an admin sets 8 bots and saves" )
        h:Command( nil, "sh_maxbots", "8", "true" )
        local Saved = json.decode( h.Engine.Files[ "config://shine/plugins/BotManager.json" ] )
        h:Then( "the config file says 8", Saved.MaxBots == 8, "it says %s", Saved.MaxBots )

        h:When( "the plugin is unloaded" )
        Shine:UnloadExtension( "botmanager" )
        h:Then( "its bots leave", GetGamerules().MaxBots == 0, "%s bots", GetGamerules().MaxBots )
    end
}
