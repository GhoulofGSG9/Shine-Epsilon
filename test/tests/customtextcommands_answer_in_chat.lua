return {
    behavior = "A command from the config answers the player who wrote it in chat",
    run = function( h )
        h:Given( "a server with the command !discord" )
        h:StartServer{ customtextcommands = { Commands = { discord = "Join us at example.org" } } }
        local Writer, Other = h.Engine.Connect(), h.Engine.Connect()

        h:When( "a player writes !discord" )
        Shine.Hook.Call( "PlayerSay", Writer, { message = "!discord" } )
        h:Then( "they get the text", h:WasTold( Writer, "Join us at example.org" ) )
        h:Then( "nobody else does", not h:WasTold( Other, "Join us at example.org" ) )
    end
}
