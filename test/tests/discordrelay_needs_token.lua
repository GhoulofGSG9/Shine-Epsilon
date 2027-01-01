return {
    behavior = "Without a token the discordrelay plugin does not start and tells the operator which options to set",
    run = function( h )
        h:Given( "a server without a config for the plugin" )
        h:StartServer()

        h:When( "discordrelay is loaded" )
        local Started, Why = h:LoadPlugin( "discordrelay" )
        h:Then( "it does not start", not Started )
        h:Then( "the message names the options", Why:find( "ServerName and Token", 1, true ), "%s", Why )
        h:Then( "no request is made", #h.Engine.Requests == 0, "%d requests", #h.Engine.Requests )
    end
}
