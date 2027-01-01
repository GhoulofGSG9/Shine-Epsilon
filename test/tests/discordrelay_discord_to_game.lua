return {
    behavior = "Messages from Discord are shown to everyone once, also after the relay was away",
    run = function( h )
        h:Given( "a server with the relay set up" )
        h:StartServer{ discordrelay = { ServerName = "one", Token = "secret", SendMapStart = false } }
        local Requests = h.Engine.Requests

        h:When( "someone writes in Discord" )
        h:Then( "one request waits for messages", #Requests == 1 and Requests[ 1 ].Params.ack == "0", "%d requests", #Requests )
        table.remove( Requests ).Reply( '{"ok":true,"messages":[{"id":"1798761600000","source":"Discord","name":"Ann","text":"100% hi"}]}' )
        local Shown = {}
        for _, Message in ipairs( h.Engine.Sent ) do
            if Message.Name == "Shine_ChatCol" then Shown[ #Shown + 1 ] = Message end
        end
        h:Then( "it is shown once", #Shown == 1, "%d times", #Shown )
        h:Then( "with the name and text", Shown[ 1 ].Data.Prefix == "(Discord) Ann: " and Shown[ 1 ].Data.Message == "100% hi",
            "%s %s", Shown[ 1 ].Data.Prefix, Shown[ 1 ].Data.Message )
        h:Then( "the next request confirms it", #Requests == 1 and Requests[ 1 ].Params.ack == "1798761600000" )

        h:When( "the relay fails for a while" )
        for _, Delay in ipairs{ 5, 10, 20, 40, 60, 60 } do
            table.remove( Requests ).Reply( "" )
            h:Advance( Delay - 1 )
            h:Then( "the plugin waits "..Delay.." seconds", #Requests == 0, "%d requests", #Requests )
            h:Advance( 1.5 )
            h:Then( "and then asks again", #Requests == 1, "%d requests", #Requests )
        end
        local _, Complaints = h:GetLog():gsub( "did not accept a request", "" )
        h:Then( "the log says so once", Complaints == 1, "%d times", Complaints )

        h:When( "the plugin is reloaded while a request waits" )
        local Old = table.remove( Requests )
        Shine:UnloadExtension( "discordrelay" )
        h:LoadPlugin( "discordrelay" )
        Old.Reply( '{"ok":true,"messages":[]}' )
        h:Then( "only the new request waits", #Requests == 1, "%d requests", #Requests )
    end
}
