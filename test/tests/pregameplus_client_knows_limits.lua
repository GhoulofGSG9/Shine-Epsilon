return {
    behavior = "The game of a player knows the limits of pregameplus too, so menus show what the server allows",
    run = function( h )
        -- Returns the functions the plugin hooks on one side.
        local function GetHooks( Side )
            local Hooks = {}
            local function Add( Class, Method, Name )
                Hooks[ type( Name ) == "string" and Class.."."..Method or Class ] = true
            end
            local Plugin = {}
            Shine = { Plugin = function() return Plugin end, Hook = {
                SetupClassHook = function( Class, Method, Name ) Add( Class, Method, Name ) end,
                SetupGlobalHook = function( Function ) Add( Function ) end
            } }
            assert( h.Engine.LoadFile( h.Root.."lua/shine/extensions/pregameplus/shared.lua" ) )( "pregameplus" )
            assert( h.Engine.LoadFile( h.Root.."lua/shine/extensions/pregameplus/"..Side..".lua" ) )( Plugin )
            -- The files hook some things when they load. Only the limits count here.
            Hooks = {}
            Plugin:OnFirstThink()
            return Hooks
        end

        h:Given( "what pregameplus hooks on a server" )
        local OnServer = GetHooks( "server" )
        h:Then( "that includes the prices", OnServer.LookupTechData )

        h:When( "a player joins" )
        Server = nil
        local OnClient = GetHooks( "client" )
        for Name in pairs( OnServer ) do
            -- Only the server updates the team info.
            if Name ~= "AlienTeamInfo.OnUpdate" then
                h:Then( "their game hooks "..Name, OnClient[ Name ] )
            end
        end
    end
}
