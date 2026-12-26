-- Offline tests for the user report plugin. Run from the repo root:
--   C:\Git\ns2-engine\utils\lua\luajit.exe test\userreport\run.lua [root of the plugin code]
-- Uses the UTF-8 library of the upstream Shine checkout at C:\Git\Shine.

local ROOT = ( arg[ 1 ] or "." ).."/lua/shine/extensions/userreport/"

local Files, Clients, SharerAnswers = {}, {}, {}

function math.Clamp( Value, Low, High ) return math.max( Low, math.min( High, Value ) ) end

function table.AsEnum( Table )
    local Result = {}
    for i = 1, #Table do Result[ i ], Result[ Table[ i ] ] = Table[ i ], i end
    return Result
end

local function Copy( Value )
    if type( Value ) ~= "table" then return Value end
    local Result = {}
    for Key, Child in pairs( Value ) do Result[ Key ] = Copy( Child ) end
    return Result
end

local Time = 0
Shared = { GetTime = function() return Time end }
Shine = {
    TypeCheck = function() end,
    IsType = function( Value, Type ) return type( Value ) == Type end,
    -- nil stands for a file that is not valid JSON, like Shine does.
    LoadJSONFile = function( Path )
        if Files[ Path ] == "broken" then return nil end
        return Files[ Path ] and Copy( Files[ Path ] ) or false
    end,
    SaveJSONFile = function( Data, Path ) Files[ Path ] = Copy( Data ) end,
    GetClientName = function( Client ) return Client.Name end,
    GetClientInfo = function( Client ) return Client.Name end,
    GetClientByNS2ID = function( ID ) return Clients[ ID ] end,
    HasAccess = function( _, Client, Permission ) return Client.Access == Permission end,
    GetPermission = function( _, Client, Permission ) return Client.Access == Permission end,
    GetClientsWithAccess = function( _, Permission )
        local Result = {}
        for _, Client in pairs( Clients ) do
            if Client.Access == Permission then Result[ #Result + 1 ] = Client end
        end
        return Result
    end,
    NotifyCommandError = function( _, Client ) if Client then Client.Errors = ( Client.Errors or 0 ) + 1 end end
}

if not pcall( dofile, "C:/Git/Shine/lua/shine/lib/utf8.lua" ) or not string.UTF8Sub then
    print( "the UTF-8 library did not load completely" )
end

local function NewServer()
    local Server = { Sent = {}, Reactions = {}, Commands = {} }
    local Plugin
    Shine.Plugin = function()
        Plugin = {
            BindCommand = function( _, Name, _, Func )
                Server.Commands[ Name ] = Func
                return { AddParam = function() end, Help = function() end }
            end,
            Print = function() end,
            NotifyTranslated = function() end,
            NotifyTranslatedError = function() end,
            SendNetworkMessage = function( _, Target, Name, Data )
                Server.Sent[ #Server.Sent + 1 ] = { Target = Target, Name = Name, Data = Data }
            end,
            SendTranslatedNotify = function( _, Targets, Name )
                Server.Sent[ #Server.Sent + 1 ] = { Targets = Targets, Name = Name }
            end
        }
        return Plugin
    end
    local ExternalAPIHandler = {
        GetCachedValue = function() end,
        HasAPIKey = function() return true end,
        PerformRequest = function( _, _, _, _, Callbacks ) SharerAnswers[ #SharerAnswers + 1 ] = Callbacks.OnSuccess end
    }
    Shine.ExternalAPIHandler = ExternalAPIHandler

    assert( loadfile( ROOT.."shared.lua" ) )( "userreport" )
    assert( loadfile( ROOT.."server.lua" ) )( Plugin )
    Plugin.WrapCallback = function( _, Callback ) return Callback end
    Plugin.Config = Plugin.DefaultConfig
    for i = 1, #Plugin.AutoReactions do
        local Reaction = Plugin.AutoReactions[ i ]
        Reaction.Apply = function() Server.Reactions[ #Server.Reactions + 1 ] = Reaction.Name end
    end
    Server.Loaded = Plugin:Initialise()
    Server.Plugin = Plugin

    function Server.Report( Reporter, Target )
        Time = Time + 100
        Plugin:ReceiveReport( Reporter, {
            TargetID = tostring( Target.ID ), Reasons = Plugin:ReasonsToMask( Plugin.Reasons ), Details = "text"
        } )
    end

    function Server.List( Client )
        Server.Sent = {}
        Plugin:ReceiveRequestReportPage( Client, {
            Page = 1, MaxResults = 30, Filter = "", SortColumn = 1, SortAscending = true
        } )
        local IDs = {}
        for i = 1, #Server.Sent do
            if Server.Sent[ i ].Name == "ReportData" then IDs[ #IDs + 1 ] = Server.Sent[ i ].Data.ID end
        end
        return table.concat( IDs, "," )
    end

    return Server
end

local function NewClient( ID, Access )
    local Client = { ID = ID, Name = "P"..ID, Access = Access }
    function Client:GetUserId() return ID end
    function Client:GetIsVirtual() return false end
    Clients[ ID ] = Client
    return Client
end

local PATH = "config://shine/UserReports.json"
local Passed, Failed = 0, 0
local function Test( Name, Func )
    Files, Clients, SharerAnswers = {}, {}, {}
    local Ok, Err = pcall( Func )
    if Ok then Passed = Passed + 1 else Failed = Failed + 1 end
    print( ( Ok and "  ok   " or "  FAIL " )..Name..( Ok and "" or "\n         "..tostring( Err ) ) )
end

Test( "players can not trigger reactions against an admin", function()
    local Server = NewServer()
    local Admin, Victim = NewClient( 1, "sh_deletereport" ), NewClient( 2 )
    for i = 10, 12 do
        Server.Report( NewClient( i ), Admin )
    end
    assert( #Server.Reactions == 0, "reactions against the admin: "..table.concat( Server.Reactions, "," ) )

    for i = 20, 22 do
        Server.Report( NewClient( i ), Victim )
    end
    assert( #Server.Reactions > 0, "normal players still get them" )
end )

Test( "a reported admin does not learn who reported them", function()
    local Server = NewServer()
    local Admin, Other = NewClient( 1, "sh_deletereport" ), NewClient( 2, "sh_deletereport" )
    Server.Report( NewClient( 10 ), Admin )

    for i = 1, #Server.Sent do
        local Message = Server.Sent[ i ]
        assert( Message.Name ~= "NEW_REPORT" or #Message.Targets == 1 and Message.Targets[ 1 ] == Other,
            "only the other admin gets the notice" )
    end

    assert( Server.List( Admin ) == "", "the report must be hidden from its target" )
    assert( Server.List( Other ) == "1", "the other admin sees it" )

    local Delete = Server.Commands.sh_deletereport
    Delete( Admin, 1 )
    assert( Admin.Errors == 1 and #Files[ PATH ].Reports == 1, "the target can not delete it" )
    Delete( nil, 1 )
    assert( #Files[ PATH ].Reports == 0, "the server console can" )
end )

Test( "servers sharing a config folder keep each other's reports", function()
    local First, Second = NewServer(), NewServer()
    local A, B = NewClient( 1 ), NewClient( 2 )
    First.Report( A, B )
    Second.Report( B, A )
    assert( #Files[ PATH ].Reports == 2, #Files[ PATH ].Reports.." reports in the file" )
    assert( Files[ PATH ].Reports[ 1 ].ID ~= Files[ PATH ].Reports[ 2 ].ID, "IDs have to differ" )

    SharerAnswers[ 1 ]( 77 )
    assert( #Files[ PATH ].Reports == 2 and Files[ PATH ].Reports[ 1 ].SharerID == 77, "a late answer keeps both" )

    First.Commands.sh_deletereport( nil, 2 )
    assert( #Files[ PATH ].Reports == 1 and Files[ PATH ].Reports[ 1 ].ID == 1, "the right one is deleted" )
end )

Test( "a broken file disables the plugin on load and loses nothing later", function()
    Files[ PATH ] = "broken"
    assert( NewServer().Loaded == false, "must not load" )

    Files[ PATH ] = nil
    local Server = NewServer()
    local A, B = NewClient( 1 ), NewClient( 2 )
    Server.Report( A, B )
    Files[ PATH ] = "broken"
    Server.Report( B, A )
    assert( #Files[ PATH ].Reports == 2, "the known reports are kept" )
end )

Test( "long tooltips are wrapped", function()
    Shine.GUI = { Layout = { Units = {} } }
    local Client = { WrapTooltip = function( _, Text ) return Text end }
    Client.GetInterpolatedPhrase = function( _, Key, Data ) return Data.Details and "Details: "..Data.Details or Key end
    assert( loadfile( ROOT.."client.lua" ) )( Client )

    local function Check( Details )
        local Text = Client:BuildTooltip( { SharerID = "", Details = Details } )
        for Line in Text:gmatch( "[^\n]+" ) do
            assert( string.UTF8Length( Line ) <= 70, "line too long: "..Line )
        end
        return Text
    end

    local Words = ( "word " ):rep( 50 ):sub( 1, -2 )
    assert( select( 2, Check( Words ):gsub( "word", "" ) ) == 50, "no word may get lost" )
    assert( select( 2, Check( ( "\208\182" ):rep( 127 ) ):gsub( "\208\182", "" ) ) == 127, "a long word is split between characters" )
    Check( "short" )
    Check( ( "x" ):rep( 100 ).."\208" )
end )

print( string.format( "\n%d passed, %d failed", Passed, Failed ) )
os.exit( Failed > 0 and 1 or 0 )
