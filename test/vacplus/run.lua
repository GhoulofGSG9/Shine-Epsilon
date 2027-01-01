-- Offline test for the limited account check in vacplus. Run it from the repo root:
--   luajit test/vacplus/run.lua
-- Uses the response cache of upstream Shine.

local Paths = dofile( "test/paths.lua" )

local Requests, Commands, Clients = {}, {}, {}

function table.ShallowMerge( From, To )
    for Key, Value in pairs( From ) do
        if To[ Key ] == nil then To[ Key ] = Value end
    end
    return To
end

function table.Build( Base, ... )
    for i = 1, select( "#", ... ) do
        local Key = select( i, ... )
        Base[ Key ] = Base[ Key ] or {}
        Base = Base[ Key ]
    end
    return Base
end

json = { decode = function() error( "the profile page is not JSON" ) end }
Shared = { ConsoleCommand = function( Command ) Commands[ #Commands + 1 ] = Command end }
Server = {}

Shine = {
    PlayerInfoHub = { Request = function() end, RemoveRequest = function() end },
    Hook = { Add = function() end },
    BuildErrorHandler = function() return error end,
    Plugin = function() return { Print = function() end, BaseClass = { Cleanup = function() end } } end,
    IsCallable = function( Value ) return type( Value ) == "function" end,
    TypeCheck = function() end,
    LoadJSONFile = function() return false end,
    SaveJSONFile = function() end,
    NS2IDTo64 = function( ID ) return string.format( "76561%s", ID + 197960265728 ) end,
    GetAllClients = function() return Clients end,
    IsValidClient = function( _, Client ) return Client.Valid end,
    HasAccess = function( _, Client ) return Client.Immune or false end,
    HTTPRequestWithRetry = function( URL, _, Callbacks )
        Requests[ #Requests + 1 ] = { URL = URL, Callbacks = Callbacks }
    end
}

assert( loadfile( Paths.Shine.."/lua/shine/lib/external_apis.lua" ) )()

local function NewClient( ID, Immune )
    return { Valid = true, Immune = Immune, GetUserId = function() return ID end }
end

local function NewPlugin( Enabled )
    local Plugin = assert( loadfile( Paths.Plugins.."/lua/shine/extensions/vacplus.lua" ) )()
    Plugin.Config = Plugin.DefaultConfig
    Plugin.Config.CheckLimitedAccounts = Enabled
    Plugin:Initialise()
    return Plugin
end

local function Page( Flag, Name )
    return string.format( "<profile>\r\n\t<steamID><![CDATA[%s]]></steamID>\r\n\t<isLimitedAccount>%s</isLimitedAccount>\r\n</profile>",
        Name or "Player", Flag )
end

local function Reset()
    Requests, Commands = {}, {}
end

local Plugin = assert( loadfile( Paths.Plugins.."/lua/shine/extensions/vacplus.lua" ) )()
assert( Plugin.DefaultConfig.CheckLimitedAccounts == true, "has to be on by default" )
assert( Plugin.DefaultConfig.CheckMissingProfiles == false, "has to be off by default" )

NewPlugin( false ):ClientConnect( NewClient( 1 ) )
assert( #Requests == 0, "off must not ask Steam" )

Plugin = NewPlugin( true )

Plugin:ClientConnect( NewClient( 689348149 ) )
assert( Requests[ 1 ].URL == "https://steamcommunity.com/profiles/76561198649613877?xml=1", Requests[ 1 ].URL )
Requests[ 1 ].Callbacks.OnSuccess( Page( 1 ) )
assert( #Commands == 1 and Commands[ 1 ]:find( "^sh_kick 689348149 " ), "limited account has to be kicked" )

Reset()
Plugin:ClientConnect( NewClient( 689348149 ) )
assert( #Requests == 1, "a limited account must not be cached" )
Requests[ 1 ].Callbacks.OnSuccess( Page( 0 ) )
Plugin:ClientConnect( NewClient( 689348149 ) )
assert( #Commands == 0 and #Requests == 1, "a full account may play and is cached" )

Reset()
Plugin:ClientConnect( NewClient( 3 ) )
Requests[ 1 ].Callbacks.OnSuccess( Page( 1, "<isLimitedAccount>0</isLimitedAccount>" ) )
assert( #Commands == 1, "a player name must not hide the flag" )

for _, Body in ipairs{ "", "<html>Too many requests</html>", Page( "" ) } do
    Reset()
    Plugin:ClientConnect( NewClient( 4 ) )
    Requests[ 1 ].Callbacks.OnSuccess( Body, "error", 1 )
    assert( #Commands == 0, "no answer has to let the player in" )
end
Reset()
Plugin:ClientConnect( NewClient( 4 ) )
assert( #Requests == 1, "no answer must not be cached" )
Requests[ 1 ].Callbacks.OnFailure()
assert( #Commands == 0, "a timeout has to let the player in" )

-- As Steam answers for an account that never set up its profile.
local MissingProfile = "<?xml version=\"1.0\"?><profile>\r\n\t<steamID64>76561198649613877</steamID64>\r\n\t<steamID><![CDATA[]]></steamID>"
    .."\r\n\t<privacyMessage>This user has not yet set up their Steam Community profile.<br /></privacyMessage>\r\n</profile>"
for _, Kicks in ipairs{ 0, 1 } do
    Reset()
    Plugin.Config.CheckMissingProfiles = Kicks == 1
    Plugin:ClientConnect( NewClient( 9 ) )
    assert( #Requests == 1, "a missing profile must not be cached" )
    Requests[ 1 ].Callbacks.OnSuccess( MissingProfile )
    assert( #Commands == Kicks, "a missing profile is only kicked if the option is on" )
end

Reset()
local LateAdmin = NewClient( 10 )
Plugin:ClientConnect( LateAdmin )
LateAdmin.Immune = true
Requests[ 1 ].Callbacks.OnSuccess( Page( 1 ) )
assert( #Commands == 0, "no kick if access was granted during the request" )

Reset()
local LiveChange = NewPlugin( false )
LiveChange.Config.CheckLimitedAccounts = true
LiveChange:ClientConnect( NewClient( 11 ) )
assert( #Requests == 1, "the option can be turned on while the plugin runs" )

Reset()
Plugin:ClientConnect( NewClient( 5, true ) )
Plugin:ClientConnect( NewClient( 0 ) )
assert( #Requests == 0, "immune players and bots are not checked" )

Reset()
local Leaver = NewClient( 6 )
Plugin:ClientConnect( Leaver )
Leaver.Valid = false
Requests[ 1 ].Callbacks.OnSuccess( Page( 1 ) )
Plugin:ClientConnect( NewClient( 7 ) )
Plugin:Cleanup()
Requests[ 2 ].Callbacks.OnSuccess( Page( 1 ) )
assert( #Commands == 0, "no kick after the player left or the plugin was unloaded" )

Reset()
Clients = { NewClient( 8 ) }
NewPlugin( true )
assert( #Requests == 1, "loading the plugin checks players who are already here" )

if arg[ 1 ] then
    local File = assert( io.open( arg[ 1 ], "rb" ) )
    print( "account type:", Plugin:GetAccountType( File:read( "*a" ) ) )
    File:close()
end

print( "vacplus: all tests passed" )
