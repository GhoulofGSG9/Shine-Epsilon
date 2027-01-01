return {
    behavior = "Without a token the ns2panel plugin does not start and tells the operator where to get one",
    run = function( h )
        h:Given( "a server" )
        h:StartServer()

        h:When( "ns2panel is loaded without a token" )
        local Started, Why = h:LoadPlugin( "ns2panel" )
        h:Then( "it does not start", not Started )
        h:Then( "the message names the page with the tokens", Why:find( "https://ns2panel.com/user/api-tokens", 1, true ), "%s", Why )

        h.Engine.Connect()
        h:Then( "nothing is sent", #h.Engine.Requests == 0 )
    end
}
