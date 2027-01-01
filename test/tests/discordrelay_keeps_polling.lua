return {
    behavior = "Discord stays connected to the game after an error, an odd reply, and a suspend of the plugin",
    run = function( h )
        h:Given( "a server with the relay set up" )
        h:StartServer{ discordrelay = { ServerName = "one", Token = "secret", SendMapStart = false } }
        local Requests = h.Engine.Requests
        local Relay = Shine.Plugins.discordrelay

        local function Take( Path )
            for i = 1, #Requests do
                if Requests[ i ].URL:find( Path, 1, true ) then return table.remove( Requests, i ) end
            end
        end
        local function CountPolls()
            local Count = 0
            for i = 1, #Requests do
                if Requests[ i ].URL:find( "/poll", 1, true ) then Count = Count + 1 end
            end
            return Count
        end

        h:When( "showing a message fails" )
        local NotifyRichText = Relay.NotifyRichText
        Relay.NotifyRichText = function() error( "broken chat mod" ) end
        Take( "/poll" ).Reply( '{"ok":true,"messages":[{"id":"7","source":"Discord","name":"Ann","text":"hi"}]}' )
        Relay.NotifyRichText = NotifyRichText
        h:Then( "the error is seen", #h.Errors == 1 and h.Errors[ 1 ]:find( "broken chat mod", 1, true ) )
        table.remove( h.Errors )
        h:Then( "the next request confirms the message", CountPolls() == 1 and Requests[ 1 ].Params.ack == "7" )

        h:When( "something else than the relay answers" )
        Take( "/poll" ).Reply( '{"ok":true}' )
        h:Then( "the plugin does not ask again at once", CountPolls() == 0 )
        h:Advance( 61 )
        h:Then( "but it does later", CountPolls() == 1 )

        h:When( "the plugin is suspended while chat waits, and the request is answered meanwhile" )
        Server.AddChatToHistory( "a", "Skulk", 42, kTeam1Index, false )
        Server.AddChatToHistory( "b", "Skulk", 42, kTeam1Index, false )
        Take( "/events" )
        Relay:Suspend()
        Take( "/poll" ).Reply( '{"ok":true,"messages":[]}' )
        h:Then( "it stays quiet", CountPolls() == 0 and not Take( "/events" ) )
        Relay:Resume()
        h:Then( "it polls again after the resume", CountPolls() == 1, "%d polls", CountPolls() )
        local Request = Take( "/events" )
        h:Then( "and sends the chat that waited", Request and json.decode( Request.Params.events )[ 1 ].text == "b" )
    end
}
