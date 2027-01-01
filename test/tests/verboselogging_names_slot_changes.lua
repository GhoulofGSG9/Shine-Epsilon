return {
    behavior = "The log names every player who changes between a player and a spectator slot",
    run = function( h )
        h:Given( "a server with verboselogging" )
        h:StartServer{ verboselogging = {} }
        local Client = h.Engine.Connect{ Name = "Ada" }

        h:When( "a player takes a spectator slot and goes back" )
        Client.Player:SetIsSpectator( true )
        Client.Player:SetIsSpectator( false )
        Shine:SaveLog()
        local Log = {}
        for Path, Text in pairs( h.Engine.Files ) do
            if Path:find( "^config://shine/logs/" ) then Log[ #Log + 1 ] = Text end
        end
        Log = table.concat( Log )
        h:Then( "the log has both", Log:find( "Ada.-now using a Spectator slot.-Ada.-now using a Player slot" ), "%s", Log )
    end
}
