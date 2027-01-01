local function Texts( Request )
    local Out = {}
    for i, Event in ipairs( json.decode( Request.Params.events ) ) do
        Out[ i ] = Event.type..":"..( Event.text or Event.name )
    end
    return table.concat( Out, "," )
end

return {
    behavior = "Discord gets public chat, the map and who comes and goes, but no team chat, bots or server messages",
    run = function( h )
        h:Given( "a server with the relay set up, right after a map change" )
        h.Engine.Time = 0
        h:StartServer{ discordrelay = { ServerName = "one", Token = "secret" } }
        local Requests = h.Engine.Requests

        local function TakeEvents()
            for i = 1, #Requests do
                if Requests[ i ].URL:find( "/events", 1, true ) then
                    local Request = table.remove( Requests, i )
                    return Texts( Request ), Request
                end
            end
            return "nothing"
        end

        local Sent, Request = TakeEvents()
        h:Then( "the map is reported", Sent == "map:"..Shared.GetMapName(), "%s", Sent )
        h:Then( "with the name and token of the server", Request.Params.server == "one" and Request.Params.token == "secret" )
        Request.Reply( '{"ok":true}' )

        h:When( "there is team chat and a message of an admin" )
        Server.AddChatToHistory( "rush now", "Skulk", 42, kTeam2Index, true )
        Server.AddChatToHistory( "restart soon", "Admin", 0, kTeamReadyRoom, false )
        Sent = TakeEvents()
        h:Then( "nothing is sent", Sent == "nothing", "%s", Sent )

        h:When( "the relay is down while two players write" )
        Server.AddChatToHistory( "a", "Skulk", 42, kTeam2Index, false )
        Server.AddChatToHistory( "b", "Skulk", 42, kTeam2Index, false )
        Sent = TakeEvents()
        h:Then( "one request is made at a time", Sent == "chat:a" and TakeEvents() == "nothing", "%s", Sent )
        h:Advance( 16 )
        Sent, Request = TakeEvents()
        h:Then( "the first message is sent again", Sent == "chat:a", "%s", Sent )
        Request.Reply( '{"ok":true}' )
        Sent, Request = TakeEvents()
        h:Then( "and the second one after it", Sent == "chat:b", "%s", Sent )
        Request.Reply( '{"ok":true}' )

        h:When( "a player and a bot join right after the map change" )
        h.Engine.Receive( h.Engine.Connect(), "Shine_ClientConfirmConnect", {} )
        h.Engine.Receive( h.Engine.Connect{ Virtual = true }, "Shine_ClientConfirmConnect", {} )
        Sent = TakeEvents()
        h:Then( "nothing is sent", Sent == "nothing", "%s", Sent )

        h:When( "a player joins later and leaves" )
        h:Advance( 60 )
        local Bot = h.Engine.Connect{ Virtual = true }
        h.Engine.Receive( Bot, "Shine_ClientConfirmConnect", {} )
        h.Engine.Disconnect( Bot )
        Sent = TakeEvents()
        h:Then( "nothing is sent about a bot", Sent == "nothing", "%s", Sent )
        local Client = h.Engine.Connect{ Name = "Gorge" }
        h.Engine.Receive( Client, "Shine_ClientConfirmConnect", {} )
        h.Engine.Receive( Client, "Shine_ClientConfirmConnect", {} )
        Sent, Request = TakeEvents()
        h:Then( "the join is sent", Sent == "join:Gorge", "%s", Sent )
        Request.Reply( '{"ok":true}' )
        Sent = TakeEvents()
        h:Then( "only once, even if the client repeats it", Sent == "nothing", "%s", Sent )
        h.Engine.Disconnect( Client )
        Sent, Request = TakeEvents()
        h:Then( "the leave is sent", Sent == "leave:Gorge", "%s", Sent )
        Request.Reply( '{"ok":true}' )

        h:When( "the admin turns joins and leaves off" )
        Shine.Plugins.discordrelay.Config.SendJoinLeave = false
        Client = h.Engine.Connect()
        h.Engine.Receive( Client, "Shine_ClientConfirmConnect", {} )
        h.Engine.Disconnect( Client )
        Sent = TakeEvents()
        h:Then( "nothing is sent", Sent == "nothing", "%s", Sent )
    end
}
