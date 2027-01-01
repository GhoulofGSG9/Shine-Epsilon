-- What a plugin needs in its config before it starts at all.
local CONFIGS = {
    discordrelay = { ServerName = "one", Token = "secret" },
    ns2panel = { AuthToken = "secret" }
}

return {
    behavior = "Every plugin starts with its default config, sees players come and go, and unloads, without an error",
    run = function( h )
        h:Given( "a server without plugins" )
        h:StartServer()
        -- extendedshuffle depends on it. Shine only asks for it in the config.
        Shine.Config.ActiveExtensions.voterandom = true

        local Files, Seen = {}, {}
        Shared.GetMatchingFileNames( "lua/shine/extensions/*.lua", true, Files )
        for _, Path in ipairs( Files ) do
            local Name = Path:match( "extensions/([%w_]+)" )
            if not Seen[ Name ] then
                Seen[ Name ] = true
                Seen[ #Seen + 1 ] = Name
            end
        end

        for _, Name in ipairs( Seen ) do
            local Config = CONFIGS[ Name ]
            h:When( Name.." is loaded and a player joins, plays and leaves" )
            local Started, Why = h:LoadPlugin( Name, Config )
            h:Then( Name.." starts", Started, "%s", Why )

            local Client = h.Engine.Connect{ Team = kTeam1Index }
            h.Engine.Receive( Client, "Shine_ClientConfirmConnect", {} )
            GetGamerules():SetGameState( kGameState.WarmUp )
            GetGamerules():SetGameState( kGameState.Started )
            h:Advance( 1 )
            GetGamerules():OnEntityKilled( Client.Player, Client.Player )
            GetGamerules():JoinTeam( Client.Player, kSpectatorIndex )
            GetGamerules():ResetGame()
            h.Engine.Disconnect( Client )
            h:Advance( 1 )

            Shine:UnloadExtension( Name )
            h:Advance( 1 )
            h:Then( Name.." runs without an error", not h.Errors[ 1 ], "%s", h.Errors[ 1 ] )
        end
        h:Then( "the plugins were found", #Seen > 10, "only %d", #Seen )
    end
}
