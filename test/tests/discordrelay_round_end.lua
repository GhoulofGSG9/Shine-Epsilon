return {
    behavior = "Discord gets the team of each chat line, and the winner, map and player count when a round ends",
    run = function( h )
        h:Given( "a server with the relay set up, two players and a bot" )
        h:StartServer{ discordrelay = { ServerName = "one", Token = "secret", SendMapStart = false } }
        local Requests = h.Engine.Requests
        local Rules = GetGamerules()
        h.Engine.Connect{ Team = kTeam1Index }
        h.Engine.Connect{ Team = kTeam2Index }
        h.Engine.Connect{ Team = kTeam2Index, Virtual = true }

        local function TakeEvent()
            for i = 1, #Requests do
                if Requests[ i ].URL:find( "/events", 1, true ) then
                    local Request = table.remove( Requests, i )
                    Request.Reply( '{"ok":true}' )
                    return json.decode( Request.Params.events )[ 1 ]
                end
            end
            return {}
        end

        h:When( "an alien writes in the public chat" )
        Server.AddChatToHistory( "gg", "Skulk", 42, kTeam2Index, false )
        local Event = TakeEvent()
        h:Then( "the message has the team", Event.type == "chat" and Event.team == kTeam2Index, "%s %s", Event.type, Event.team )

        h:When( "the game ends a round that never started" )
        Rules:EndGame( Rules:GetTeam1() )
        h:Then( "nothing is sent", TakeEvent().type == nil )

        h:When( "the aliens win a round" )
        Rules:SetGameState( kGameState.Started )
        Rules:EndGame( Rules:GetTeam2() )
        Event = TakeEvent()
        h:Then( "the round end is sent with the winner", Event.type == "round" and Event.team == kTeam2Index, "%s %s", Event.type, Event.team )
        h:Then( "with the map", Event.text == Shared.GetMapName(), "%s", Event.text )
        h:Then( "and the players", Event.players == 2 and Event.slots == h.Engine.MaxPlayers, "%s/%s", Event.players, Event.slots )

        h:When( "a round ends in a draw" )
        Rules:EndGame()
        Event = TakeEvent()
        h:Then( "no team is named", Event.type == "round" and Event.team == 0, "%s %s", Event.type, Event.team )
    end
}
