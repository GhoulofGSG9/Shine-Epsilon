return {
    behavior = "The default password comes back some minutes after the server got empty, and not while someone is there",
    run = function( h )
        h:Given( "a server that resets its password after 10 minutes" )
        h:StartServer{ passwordreset = { ResetTime = 10, DefaultPassword = "open", StartPassword = "start" } }
        h:Then( "it starts with its own password", h.Engine.Password == "start", "%s", h.Engine.Password )
        h.Engine.Password = "match"

        h:When( "the last player leaves, and another visits after 9 minutes" )
        h.Engine.Disconnect( h.Engine.Connect() )
        h:Advance( 9 * 60 )
        h.Engine.Disconnect( h.Engine.Connect() )
        h:Advance( 9 * 60 )
        h:Then( "the 10 minutes start again", h.Engine.Password == "match", "the password is %s", h.Engine.Password )
        h:Advance( 2 * 60 )
        h:Then( "after them it is the default one", h.Engine.Password == "open", "it is %s", h.Engine.Password )

        h:When( "someone stays on the server" )
        h.Engine.Password = "match"
        h.Engine.Connect()
        h.Engine.Disconnect( h.Engine.Connect() )
        h:Advance( 20 * 60 )
        h:Then( "the password stays", h.Engine.Password == "match", "it is %s", h.Engine.Password )
    end
}
