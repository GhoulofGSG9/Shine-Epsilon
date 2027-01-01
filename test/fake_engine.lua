--[[
    Stand-in for the Spark server engine, as globals. Real Shine and the real plugins run on top of it.
    Only what they use is here. Anything else is nil, so new code that needs more stops with its name.
]]

local Paths = dofile( "test/paths.lua" )

local Engine = {
    Time = 100,
    MaxPlayers = 24,
    MaxSpectators = 4,
    MapName = "ns2_test",
    -- Installed mods as { ID, Title }, and the IDs of those the server runs.
    Mods = {},
    ActiveMods = {},
    -- Files in config://, as text by path.
    Files = {},
    Clients = {},
    Entities = {},
    -- What the code did to the outside.
    Messages = {},
    Sent = {},
    Requests = {},
    ConsoleCommands = {}
}

json = Paths.LoadJSON()

-- ---------------------------------------------------------------- files

local Mounts = { Paths.Plugins.."/", Paths.Shine.."/" }
local RealOpen, RealLoadFile = io.open, loadfile
Engine.Root, Engine.ShineRoot = Mounts[ 1 ], Mounts[ 2 ]
Engine.Open, Engine.LoadFile = RealOpen, RealLoadFile

local function Resolve( Path )
    for i = 1, #Mounts do
        local File = RealOpen( Mounts[ i ]..Path, "rb" )
        if File then
            File:close()
            return Mounts[ i ]..Path
        end
    end
end

function io.open( Path, Mode )
    if not Path:find( "^config://" ) then
        assert( not Mode or Mode:find( "^r" ), "the code may only write to config://" )
        local Real = Resolve( Path )
        if not Real then return nil, Path..": No such file or directory" end
        return RealOpen( Real, Mode )
    end

    local Writing = ( Mode or "r" ):find( "^[wa]" )
    if not Writing and not Engine.Files[ Path ] then
        return nil, Path..": No such file or directory"
    end
    if Writing and not ( Mode:find( "^a" ) and Engine.Files[ Path ] ) then
        Engine.Files[ Path ] = ""
    end

    return {
        read = function() return Engine.Files[ Path ] end,
        write = function( self, ... )
            Engine.Files[ Path ] = Engine.Files[ Path ]..table.concat( { ... } )
            return self
        end,
        close = function() return true end
    }
end

function loadfile( Path )
    local Real = Resolve( Path )
    if not Real then return nil, "cannot open "..Path end
    return RealLoadFile( Real )
end

-- Lower case paths, as the engine gives them. Shine's own plugins are left out: Shine loads every plugin
-- it finds, and they would need far more of the game than is here. A test that needs one names it in
-- Engine.StockPlugins before it starts the server.
Engine.StockPlugins = {}

local KnownFiles
local function GetKnownFiles()
    if KnownFiles then return KnownFiles end
    KnownFiles = {}

    local OnWindows = package.config:sub( 1, 1 ) == "\\"
    for i = 1, #Mounts do
        local Folder = Mounts[ i ].."lua/shine"
        local Command = OnWindows and 'dir /b /s /a-d "'..Folder:gsub( "/", "\\" )..'"' or 'find "'..Folder..'" -type f'
        local Listing = io.popen( Command )
        for Line in Listing:lines() do
            local Path = Line:gsub( "%s+$", "" ):gsub( "\\", "/" ):match( ".*/(lua/shine/.*)$" )
            local StockPlugin = i > 1 and Path and Path:match( "^lua/shine/extensions/([%w_]+)" )
            if Path and ( not StockPlugin or Engine.StockPlugins[ StockPlugin ] ) and not KnownFiles[ Path ] then
                KnownFiles[ Path ] = true
                KnownFiles[ #KnownFiles + 1 ] = Path
            end
        end
        Listing:close()
    end
    table.sort( KnownFiles )

    return KnownFiles
end

local function GetMatchingFileNames( Pattern, Recursive, Out )
    if Pattern:find( "^config://" ) then
        if Engine.Files[ Pattern ] then Out[ #Out + 1 ] = Pattern end
        return
    end

    local Folder, Extension = Pattern:match( "^(.*/)%*(%.%w+)$" )
    assert( Folder, "the stand-in does not know the file pattern "..Pattern )
    for _, Path in ipairs( GetKnownFiles() ) do
        local Rest = Path:sub( 1, #Folder ) == Folder and Path:sub( #Folder + 1 )
        if Rest and Rest:sub( -#Extension ) == Extension and ( Recursive or not Rest:find( "/", 1, true ) ) then
            Out[ #Out + 1 ] = Path
        end
    end
end

-- ---------------------------------------------------------------- classes and entities

local Derived = {}

function class( Name )
    local Class = { __className = Name }
    Class.__index = Class
    _G[ Name ] = Class
    setmetatable( Class, { __call = function() return setmetatable( {}, Class ) end } )

    return function( Base )
        getmetatable( Class ).__index = Base
        Derived[ Base.__className ] = Derived[ Base.__className ] or {}
        table.insert( Derived[ Base.__className ], Name )
    end
end

class "Entity"
Entity.Propagate_Always = 1
function Entity:isa( Name )
    local Class = self.__class
    while Class do
        if Class.__className == Name then return true end
        Class = getmetatable( Class ).__index
    end
    return false
end
function Entity:GetId() return self.__id end
function Entity:GetClassName() return self.__class.__className end
function Entity:OnCreate() end
function Entity:SetPropagate() end
function Entity:SetUpdates() end

-- Objects the engine has destroyed, such as the client of a player who left.
local Destroyed = {}
function Engine.Destroy( Object ) Destroyed[ Object ] = true end
function debug.isvalid( Object ) return not Destroyed[ Object ] end

-- An object of the engine is userdata. Shine relies on that: it takes a table of players for a list.
function Engine.NewObject( Class, Fields )
    Fields = setmetatable( Fields or {}, Class )
    Fields.__class = Class

    local Object = newproxy( true )
    local Meta = getmetatable( Object )
    Meta.__index, Meta.__newindex = Fields, Fields
    return Object
end

function Engine.NewEntity( Class, Fields )
    local New = Engine.NewObject( Class, Fields )
    New.__id = #Engine.Entities + 1
    Engine.Entities[ New.__id ] = New
    New:OnCreate()
    return New
end

for _, Name in ipairs{ "Vector", "Angles" } do
    class( Name )( Entity )
end
getmetatable( Vector ).__call = function( _, X, Y, Z )
    return setmetatable( { x = X or 0, y = Y or 0, z = Z or 0 }, Vector )
end
Vector.__add = function( A, B ) return Vector( A.x + B.x, A.y + B.y, A.z + B.z ) end
Vector.__sub = function( A, B ) return Vector( A.x - B.x, A.y - B.y, A.z - B.z ) end
Vector.__mul = function( A, Scale ) return Vector( A.x * Scale, A.y * Scale, A.z * Scale ) end
function Vector:GetLengthSquaredXZ() return self.x ^ 2 + self.z ^ 2 end

-- Shine tells a colour from a text by its type, which is cdata.
local ColorType = require( "ffi" ).typeof( "struct { float r, g, b, a; }" )
function Color( R, G, B, A ) return ColorType( R, G, B, A or 1 ) end

-- ---------------------------------------------------------------- events, scripts and network

local EventCallbacks = {}
Event = {
    Hook = function( Name, Callback )
        EventCallbacks[ Name ] = EventCallbacks[ Name ] or {}
        table.insert( EventCallbacks[ Name ], Callback )
    end,
    RemoveHook = function( Name, Callback )
        for Index, Known in ipairs( EventCallbacks[ Name ] or {} ) do
            if Known == Callback then return table.remove( EventCallbacks[ Name ], Index ) end
        end
    end
}

-- Runs an engine event, such as ClientConnect or Console_sh_help.
function Engine.Fire( Name, ... )
    local Callbacks = assert( EventCallbacks[ Name ], "nothing listens to the engine event "..Name )
    for _, Callback in ipairs( { unpack( Callbacks ) } ) do
        Callback( ... )
    end
end

local LoadedScripts = {}
Script = {
    includes = LoadedScripts,
    Load = function( Path, Reload )
        if LoadedScripts[ Path ] and not Reload then return end
        LoadedScripts[ Path ] = true
        assert( loadfile( Path ) )()
        if Engine.OnScriptLoaded then Engine.OnScriptLoaded( Path ) end
    end,
    GetDerivedClasses = function( Name ) return Derived[ Name ] end
}

ModLoader = {
    -- Instead of running before its target, the hooked file waits for the harness.
    SetupFileHook = function( _, Path ) Engine.EntryFile = Path end,
    GetModInfo = function() end
}

local MessageTypes, MessageCallbacks = {}, {}

Shared = {
    GetTime = function() return Engine.Time end,
    GetSystemTime = function() return 1700000000 + math.floor( Engine.Time ) end,
    GetSystemTimeReal = function() return Engine.Time end,
    GetMapName = function() return Engine.MapName end,
    GetBuildNumber = function() return 348 end,
    GetCheatsEnabled = function() return false end,
    GetDevMode = function() return false end,
    GetThunderdomeEnabled = function() return false end,
    GetEntity = function( ID ) return Engine.Entities[ ID ] or nil end,
    GetMatchingFileNames = GetMatchingFileNames,
    Message = function( Text ) table.insert( Engine.Messages, tostring( Text ) ) end,
    ConsoleCommand = function( Command ) table.insert( Engine.ConsoleCommands, Command ) end,
    LinkClassToMap = function() end,
    RegisterNetworkMessage = function( Name, Definition ) MessageTypes[ Name ] = Definition or {} end,
    SendHTTPRequest = function( URL, Method, Params, Callback, ... )
        assert( select( "#", ... ) == 0, "Shared.SendHTTPRequest takes at most 4 arguments" )
        if type( Params ) == "function" then Params, Callback = nil, Params end
        table.insert( Engine.Requests, { URL = URL, Method = Method, Params = Params, Reply = Callback } )
    end
}

local function CheckMessage( Name, Data )
    local Definition = MessageTypes[ Name ] or error( "network message "..tostring( Name ).." was never registered", 3 )
    for Field in pairs( Definition ) do
        if Data[ Field ] == nil then
            error( "network message "..Name.." was sent without its field "..tostring( Field ), 3 )
        end
    end
end

local Tags = {}
Server = {
    AddRestrictedFileHashes = function() end,
    AddTag = function( Tag ) Tags[ Tag ] = true end,
    IsDedicated = function() return true end,
    GetName = function() return "Test server" end,
    GetPort = function() return 27015 end,
    GetTickrate = function() return 30 end,
    GetFrameRate = function() return 30 end,
    GetNumMods = function() return #Engine.Mods end,
    GetModId = function( Index ) return Engine.Mods[ Index ].ID end,
    GetModTitle = function( Index ) return Engine.Mods[ Index ].Title end,
    GetNumActiveMods = function() return #Engine.ActiveMods end,
    GetActiveModId = function( Index ) return Engine.ActiveMods[ Index ] end,
    GetMaxPlayers = function() return Engine.MaxPlayers end,
    GetMaxSpectators = function() return Engine.MaxSpectators end,
    GetReservedSlotLimit = function() return 0 end,
    GetConfigSetting = function() end,
    GetClientAddress = function() return "203.0.113.7" end,
    GetClientById = function( ID )
        for _, Client in ipairs( Engine.Clients ) do
            if Client:GetId() == ID then return Client end
        end
    end,
    GetNumClientsTotal = function() return #Engine.Clients end,
    -- Bots and players in a spectator slot do not count.
    GetNumPlayersTotal = function()
        local Count = 0
        for _, Client in ipairs( Engine.Clients ) do
            if not Client:GetIsVirtual() and not Client:GetIsSpectator() then Count = Count + 1 end
        end
        return Count
    end,
    GetNumSpectators = function() return Engine.NumSpectators or 0 end,
    SetPassword = function( Password ) Engine.Password = Password end,
    DisconnectClient = function( Client ) Engine.Disconnect( Client ) end,
    CreateEntity = function( MapName )
        for _, Name in ipairs( Derived.Entity ) do
            if _G[ Name ].kMapName == MapName then return Engine.NewEntity( _G[ Name ] ) end
        end
    end,
    HookNetworkMessage = function( Name, Callback ) MessageCallbacks[ Name ] = Callback end,
    SendNetworkMessage = function( Target, Name, Data )
        -- Without a target the message goes to everyone.
        if type( Target ) == "string" then Target, Name, Data = nil, Target, Name end
        CheckMessage( Name, Data or {} )
        -- The real call wants a client or a player and knows both.
        local Client = Target and ( Target.GetClient and Target:GetClient() or Target )
        table.insert( Engine.Sent, { Client = Client, Name = Name, Data = Data or {} } )
    end
}

function Engine.Receive( Client, Name, Data )
    CheckMessage( Name, Data )
    assert( MessageCallbacks[ Name ], "the server does not listen to the network message "..Name )( Client, Data )
end

Locale = { ResolveString = function( Key ) return Key end }
IPAddressToString = tostring
PROFILE = function() end
Print = function( Format, ... )
    local Text = select( "#", ... ) > 0 and string.format( Format, ... ) or Format
    if Text:find( "Attempted to hook", 1, true ) then
        error( Text.." If the game still has it, add it to test/fake_game.lua.", 2 )
    end
    Shared.Message( Text )
end

-- Part of the engine's Lua, beside the standard library.
function math.round( Value, Places )
    local Scale = 10 ^ ( Places or 0 )
    return math.floor( Value * Scale + 0.5 ) / Scale
end

return Engine
