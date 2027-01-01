return {
    behavior = "A message the relay can't handle holds up the chat only for a moment, a relay that is down loses nothing",
    run = function( h )
        h:Given( "a server with the relay set up" )
        h:StartServer{ discordrelay = { ServerName = "one", Token = "secret", SendMapStart = false } }
        local Requests = h.Engine.Requests

        -- Waits for the next request with messages. Returns their texts and the request.
        local function TakeTexts()
            for _ = 1, 200 do
                for i = 1, #Requests do
                    if Requests[ i ].URL:find( "/events", 1, true ) then
                        local Request, Texts = table.remove( Requests, i ), {}
                        for i, Event in ipairs( json.decode( Request.Params.events ) ) do Texts[ i ] = Event.text end
                        return table.concat( Texts, "," ), Request
                    end
                end
                h:Advance( 0.5 )
            end
            return "nothing"
        end
        local function Say( Text ) Server.AddChatToHistory( Text, "Skulk", 42, kTeam1Index, false ) end

        h:When( "the relay answers a message with an error three times" )
        Say( "bad" )
        Say( "good" )
        local Texts, Request
        for _ = 1, 3 do
            Texts, Request = TakeTexts()
            h:Then( "the message is tried", Texts == "bad", "%s", Texts )
            Request.Reply( "Internal Server Error" )
        end
        Texts, Request = TakeTexts()
        h:Then( "the next one gets its turn", Texts == "good", "%s", Texts )
        h:Then( "the log says that one was dropped", h:GetLog():find( "Dropped messages", 1, true ) )

        h:When( "the relay does not answer ten times in a row, while 120 messages are written" )
        for i = 1, 120 do Say( tostring( i ) ) end
        for _ = 1, 10 do
            Request.Reply( "" )
            Texts, Request = TakeTexts()
            h:Then( "the message is kept", Texts == "good", "%s", Texts )
        end
        Request.Reply( '{"ok":true}' )
        Texts, Request = TakeTexts()
        local _, Commas = Texts:gsub( ",", "" )
        h:Then( "the newest 50 follow", Commas == 49 and Texts:find( "^71," ) and Texts:find( ",120$" ), "%s", Texts )
    end
}
