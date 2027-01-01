return {
    behavior = "Emoji go to Discord with their full names, and are drawn when they come from Discord",
    run = function( h )
        h:Given( "a server with the relay and Shine's improved chat" )
        h:StartServer{ discordrelay = { ServerName = "one", Token = "secret", SendMapStart = false } }
        local Requests = h.Engine.Requests

        -- The stand-in can't run Shine's own plugins.
        local File = h.Open( h.ShineRoot.."lua/shine/extensions/improvedchat/server.lua", "rb" )
        local Source = File:read( "*a" )
        File:close()
        h:Then( "Shine still has what the plugin uses", Source:find( "function Plugin.ApplyEmojiFilters( Text, AllowedEmoji )", 1, true )
            and Source:find( "return FinalText, FinalLogText", 1, true ) and Source:find( "ParseEmojiInChat = true", 1, true ) )
        local Config = { ParseEmojiInChat = true }
        Shine.Plugins.improvedchat = {
            Enabled = true, Config = Config,
            ApplyEmojiFilters = function( Text ) return Text, ( Text:gsub( ":e012:", ":cold_face:" ) ) end
        }

        h:When( "a player picks an emoji in the chat, which Shine sends with a short name" )
        Server.AddChatToHistory( "brr :e012: 10:30", "Skulk", 42, kTeam1Index, false )
        local Event = json.decode( table.remove( Requests ).Params.events )[ 1 ]
        local Text = Event.text
        h:Then( "Discord gets the full name", Text == "brr :cold_face: 10:30", "%s", Text )

        h:Then( "the relay gets the Steam ID for the profile picture", Event.steam_id == 42, "%s", Event.steam_id )

        local Drawn
        Shine.Plugins.discordrelay.NotifyRichText = function( _, Targets, _, Options )
            h:Then( "the message goes to everyone", Targets == nil )
            Drawn = Options.ParseEmoji
        end
        local function Receive()
            table.remove( Requests ).Reply( '{"ok":true,"messages":[{"id":"1","source":"Discord","name":"Ann","text":":cold_face:"}]}' )
        end

        h:When( "someone in Discord uses an emoji" )
        Receive()
        h:Then( "the players see it drawn", Drawn == true, "%s", Drawn )

        h:When( "the admin has emoji turned off" )
        Config.ParseEmojiInChat = false
        Receive()
        h:Then( "it stays text", Drawn == false, "%s", Drawn )
    end
}
