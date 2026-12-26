-- Offline tests for the player info hub and the playtime checks that use it. Run from the repo root:
--   C:\Git\ns2-engine\utils\lua\luajit.exe test\playerinfohub\run.lua [root of the plugin code]
-- Uses the request code of the upstream Shine checkout at C:\Git\Shine.

local ROOT = ( arg[ 1 ] or "." ).."/lua/shine/"
local SHINE = "C:/Git/Shine/"
local PLAYTIME_1000H = '{"response":{"games":[{"playtime_forever":60000}]}}'

json = dofile( "C:/Git/ns2/core/lua/dkjson.lua" ) or require "dkjson"
kTeamReadyRoom, kSpectatorIndex = 0, 3
PROFILE = function() end
IPAddressToString = function() return "203.0.113.7" end

function table.ShallowMerge( From, To )
    for Key, Value in pairs( From ) do
        if To[ Key ] == nil then To[ Key ] = Value end
    end
    return To
end

function table.Build( Base, ... )
    for _, Key in ipairs{ ... } do
        Base[ Key ] = Base[ Key ] or {}
        Base = Base[ Key ]
    end
    return Base
end

local Now, Timers, Requests, Events, Prints, Kicks

local function NewTimer( Delay, Func )
    local Timer = { At = Now + Delay, Func = Func, Destroy = function( self ) self.Dead = true end }
    Timers[ #Timers + 1 ] = Timer
    return Timer
end

local function Advance( Seconds )
    for _ = 1, Seconds do
        Now = Now + 1
        for i = 1, #Timers do
            local Timer = Timers[ i ]
            if not Timer.Dead and Timer.At <= Now then
                Timer.Dead = true
                Timer.Func()
            end
        end
    end
end

local function Load( Path, ... )
    return assert( loadfile( Path ) )( ... )
end

local Client = { GetUserId = function() return 42 end }
local Player = { GetClient = function() return Client end, GetSteamId = function() return 42 end }
Client.GetControllingPlayer = function() return Player end

-- Sets up a fresh server on which the given data was requested.
local function NewHub( HasKey )
    Now, Timers, Requests, Events, Prints, Kicks = 0, {}, {}, {}, {}, {}

    Server = { GetClientAddress = function() return 1 end }
    Shared = {
        SendHTTPRequest = function( URL, _, Params, Callback )
            Requests[ #Requests + 1 ] = { URL = URL, Reply = Callback or Params }
        end
    }
    GetHiveDataBySteamId = function() return { time_played = 3600, level = 5, skill = 1500 } end
    Script = { Load = function( Path )
        if Path:find( "external_apis", 1, true ) then Load( SHINE..Path ) end
    end }
    Shine = {
        Timer = { Simple = NewTimer, Create = function( _, Delay, _, Func ) return NewTimer( Delay, Func ) end },
        Hook = {
            Add = function() end, SetupClassHook = function() end, SetupGlobalHook = function() end,
            Call = function( Name, _, Data ) Events[ #Events + 1 ] = { Name = Name, Data = Data } end
        },
        TypeCheck = function() end,
        AssertAtLevel = assert,
        IsType = function( Value, Type ) return type( Value ) == Type end,
        IsCallable = function( Value ) return type( Value ) == "function" end,
        BuildErrorHandler = function() return function( Err ) error( Err, 0 ) end end,
        NS2IDTo64 = function( ID ) return "76561"..( ID + 197960265728 ) end,
        IsValidClient = function( _, Target ) return Target ~= nil end,
        GetAllClients = function() return {} end,
        GetHumanPlayerCount = function() return 10 end,
        HasAccess = function() return false end,
        NotifyDualColour = function() end,
        NotifyColour = function() end,
        Print = function( _, Message ) Prints[ #Prints + 1 ] = Message end
    }

    Load( SHINE.."lua/shine/lib/query.lua" )
    Load( ROOT.."core/server/playerinfohub.lua" )
    if HasKey then Shine.ExternalAPIHandler:GetAPI( "Steam" ).GlobalRequestParams.key = "KEY" end

    -- The stats of the game are already there when the player connects.
    Shine.PlayerInfoHub.HiveQueue[ 42 ] = false

    return Shine.PlayerInfoHub
end

local function NewPlugin( Name )
    local Plugin = {
        CreateTimer = function( _, Timer ) Kicks[ Timer ] = true end,
        DestroyTimer = function( _, Timer ) Kicks[ Timer ] = nil end,
        TimerExists = function( _, Timer ) return Kicks[ Timer ] end,
        Print = function() end
    }
    Load( ROOT.."extensions/hiveteamrestriction/server.lua", Plugin )
    if Name == "norookies" then Load( ROOT.."extensions/norookies/server.lua", Plugin ) end
    Plugin.Config = Plugin.DefaultConfig
    Plugin:Initialise()
    return Plugin
end

local Passed, Failed = 0, 0
local function Test( Name, Func )
    local Ok, Err = pcall( Func )
    if Ok then Passed = Passed + 1 else Failed = Failed + 1 end
    print( ( Ok and "  ok   " or "  FAIL " )..Name..( Ok and "" or "\n         "..tostring( Err ) ) )
end

for _, Name in ipairs{ "norookies", "hiveteamrestriction" } do
    local function Connect( HasKey )
        local Hub = NewHub( HasKey )
        local Plugin = NewPlugin( Name )
        Hub:OnConnect( Client )
        return Plugin
    end

    Test( Name..": unknown Steam playtime blocks nobody", function()
        local Plugin = Connect( false )
        assert( Plugin:JoinTeam( nil, Player, 1 ) ~= false, "blocked without a Steam key" )

        Plugin = Connect( true )
        Requests[ 1 ].Reply( "<html>503</html>" )
        assert( Plugin:JoinTeam( nil, Player, 1 ) ~= false, "blocked after an error page" )
        assert( not next( Kicks ), "a kick is pending" )
    end )

    Test( Name..": known Steam playtime still counts", function()
        local Plugin = Connect( true )
        Requests[ 1 ].Reply( '{"response":{}}' )
        assert( Plugin:JoinTeam( nil, Player, 1 ) == false, "a rookie has to be blocked" )

        Plugin = Connect( true )
        Requests[ 1 ].Reply( PLAYTIME_1000H )
        assert( Plugin:JoinTeam( nil, Player, 1 ) ~= false, "a veteran has to pass" )
    end )

    Test( Name..": a slow Steam answer is waited for", function()
        local Hub = NewHub( true )
        local Plugin = NewPlugin( Name )
        Hub:OnConnect( Client )
        Advance( 6 )
        assert( #Requests == 2, "the request has to be retried" )
        assert( not Hub:GetIsRequestFinished( 42, Plugin.PrintName ), "still pending" )
        assert( #Events == 0 or Events[ #Events ].Name ~= "OnReceiveSteamData", "no event before the last attempt" )

        Requests[ 2 ].Reply( PLAYTIME_1000H )
        assert( Hub:GetIsRequestFinished( 42, Plugin.PrintName ), "finished" )
        assert( Plugin:JoinTeam( nil, Player, 1 ) ~= false and not next( Kicks ), "a veteran has to pass" )
    end )
end

Test( "a missing Steam key is logged once", function()
    local Hub = NewHub( false )
    Hub:Request( "Test", { "STEAMPLAYTIME", "STEAMBANS", "STEAMBADGES" } )
    Hub:OnConnect( Client )
    Hub:OnConnect( { GetUserId = function() return 43 end } )
    assert( #Prints == 1 and Prints[ 1 ]:find( "BaseConfig.json", 1, true ), #Prints.." messages" )

    Hub = NewHub( true )
    Hub:Request( "Test", "STEAMBANS" )
    Hub:OnConnect( Client )
    assert( #Prints == 0, "no message with a key" )
end )

Test( "a refused Steam key is logged once", function()
    local Hub = NewHub( true )
    Hub:Request( "Test", { "STEAMPLAYTIME", "STEAMBANS" } )
    Hub:OnConnect( Client )
    Requests[ 1 ].Reply( "<html>Forbidden</html>" )
    Requests[ 2 ].Reply( "<html>Forbidden</html>" )
    assert( #Prints == 1 and Prints[ 1 ]:find( "API key", 1, true ), #Prints.." messages" )
end )

Test( "the location of the player is looked up, not the one of the server", function()
    local function LookUp()
        local Hub = NewHub( false )
        Hub:Request( "Test", "GEODATA" )
        Hub:OnConnect( Client )
        assert( Requests[ 1 ].URL == "http://ip-api.com/json/203.0.113.7", Requests[ 1 ].URL )
        return Hub
    end

    local Hub = LookUp()
    Requests[ 1 ].Reply( '{"status":"success","countryCode":"SE"}' )
    assert( Hub:GetGeoData( 42 ).countryCode == "SE" )

    for _, Body in ipairs{ '{"status":"fail"}', "<html>", "" } do
        Hub = LookUp()
        Requests[ 1 ].Reply( Body )
        assert( Hub:GetGeoData( 42 ) == 0, "no location for: "..Body )
    end

    Hub = LookUp()
    Events = {}
    Advance( 20 )
    local GeoEvents = 0
    for i = 1, #Events do
        if Events[ i ].Name == "OnReceiveGeoData" then GeoEvents = GeoEvents + 1 end
    end
    assert( Hub:GetGeoData( 42 ) == -1 and GeoEvents == 1, "one event after the last timeout" )
end )

print( string.format( "\n%d passed, %d failed", Passed, Failed ) )
os.exit( Failed > 0 and 1 or 0 )
