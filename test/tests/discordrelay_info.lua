return {
    behavior = "When Discord asks for info, the relay gets the map, the round, the players of each team and the mods",
    run = function( h )
        h:Given( "a server with two mods, in a round that runs for 90 seconds" )
        h.Engine.Mods = { { ID = "a1", Title = "Shine" }, { ID = "b2", Title = "Not in use" }, { ID = "c3", Title = "Epsilon" } }
        h.Engine.ActiveMods = { "a1", "c3", "gone" }
        h:StartServer{ discordrelay = { ServerName = "one", Token = "secret", SendMapStart = false } }
        local Requests = h.Engine.Requests
        local Rules = GetGamerules()
        Rules:SetGameState( kGameState.Started )
        Rules.gameStartTime = Shared.GetTime() - 90.5

        h:Given( "two marines, one of them a rookie, an alien and a spectator" )
        h.Engine.Connect{ Name = "Al", Team = kTeam1Index }
        h.Engine.Connect{ Name = "Bo", Team = kTeam1Index }.Player:SetRookie( true )
        h.Engine.Connect{ Name = "Skulk", Team = kTeam2Index }
        h.Engine.Connect{ Name = "Watcher", Team = kSpectatorIndex }

        local function Take( Path )
            for i = 1, #Requests do
                if Requests[ i ].URL:find( Path, 1, true ) then return table.remove( Requests, i ) end
            end
        end

        h:When( "somebody writes in Discord" )
        Take( "/poll" ).Reply( '{"ok":true,"messages":[{"id":"1","source":"Discord","name":"Ann","text":"hi"}]}' )
        h:Then( "nothing is sent", Take( "/events" ) == nil )

        h:When( "somebody asks for info in Discord" )
        local Shown = #h.Engine.Sent
        Take( "/poll" ).Reply( '{"ok":true,"messages":[{"id":"2","source":"Discord","name":"Ann","text":"!info","info":true}]}' )
        local Request = Take( "/events" )
        local Event = Request and json.decode( Request.Params.events )[ 1 ] or {}
        local Info = Event.info or {}
        h:Then( "the info is sent", Event.type == "info", "%s", Event.type )
        h:Then( "the question is not shown in the game", #h.Engine.Sent == Shown, "%d messages", #h.Engine.Sent - Shown )
        h:Then( "with the server and the map", Info.name == Server.GetName() and Info.map == Shared.GetMapName(), "%s %s", Info.name, Info.map )
        h:Then( "the round and its time", Info.state == "Started" and Info.seconds == 90, "%s %s", Info.state, Info.seconds )
        h:Then( "the player count", Info.players == 4 and Info.slots == h.Engine.MaxPlayers, "%s/%s", Info.players, Info.slots )
        h:Then( "the rookies and the build", Info.rookies == 1 and Info.version == Shared.GetBuildNumber(), "%s %s", Info.rookies, Info.version )
        h:Then( "the marines", Info.marines == "Al\nBo", "%s", Info.marines )
        h:Then( "the aliens and spectators", Info.aliens == "Skulk" and Info.spectators == "Watcher", "%s %s", Info.aliens, Info.spectators )
        h:Then( "an empty ready room", Info.ready_room == "", "%s", Info.ready_room )
        h:Then( "the mods the server runs", Info.mods == "Shine\nEpsilon\n?", "%s", Info.mods )
        local Poll = Take( "/poll" )
        h:Then( "and the next request confirms the question", Poll ~= nil and Poll.Params.ack == "2" )

        h:When( "the round is over" )
        Rules:SetGameState( kGameState.Team1Won )
        Request.Reply( '{"ok":true}' )
        Poll.Reply( '{"ok":true,"messages":[{"id":"3","source":"Discord","name":"Ann","text":"!info","info":true}]}' )
        Info = json.decode( Take( "/events" ).Params.events )[ 1 ].info
        h:Then( "no time is sent", Info.state == "Team1Won" and Info.seconds == 0, "%s %s", Info.state, Info.seconds )
    end
}
