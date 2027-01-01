--[[
    Starts real Shine with real Epsilon plugins on a stand-in engine and gives tests the means to play
    on that server. Everything is global as on a server: run.lua gives each test its own process.
]]

local Engine = dofile( "test/fake_engine.lua" )
assert( Engine.LoadFile( "test/fake_game.lua" ) )( Engine )

local Harness = {
    Engine = Engine,
    -- The folders of the plugins and of Shine, and the real io.open to read their files as text.
    Root = Engine.Root, ShineRoot = Engine.ShineRoot, Open = Engine.Open,
    Steps = {}, Checks = 0, Errors = {}
}

-- A failed check, as opposed to an error in the test or the plugin.
local Failure = {}

function Harness.IsFailure( Err )
    return getmetatable( Err ) == Failure
end

function Harness:Given( Text ) self.Steps[ #self.Steps + 1 ] = "Given "..Text end
function Harness:When( Text ) self.Steps[ #self.Steps + 1 ] = "When "..Text end

-- The text says what must hold, Format what was seen instead.
function Harness:Then( Text, Condition, Format, ... )
    self.Steps[ #self.Steps + 1 ] = "Then "..Text
    self.Checks = self.Checks + 1
    if not Condition then
        local Seen = Format and Text..": "..string.format( Format, ... ) or "not true: "..Text
        error( setmetatable( { Message = Seen }, Failure ), 0 )
    end
end

-- Shine catches errors in plugins and goes on. Here each of them has to end the test.
Engine.OnScriptLoaded = function( Path )
    if Path ~= "lua/shine/lib/debug.lua" then return end
    local BuildErrorHandler = Shine.BuildErrorHandler
    function Shine.BuildErrorHandler( Type )
        local Handler = BuildErrorHandler( Type )
        return function( Err )
            table.insert( Harness.Errors, debug.traceback( Type..": "..tostring( Err ), 2 ) )
            return Handler( Err )
        end
    end
end

local function WriteConfig( Name, Config )
    local ConfigName
    for _, File in ipairs{ Name..".lua", Name.."/server.lua", Name.."/shared.lua" } do
        local Source = io.open( "lua/shine/extensions/"..File, "rb" )
        if Source then
            ConfigName = ConfigName or Source:read( "*a" ):match( "ConfigName = \"(.-)\"" )
            Source:close()
        end
    end
    assert( ConfigName, "the plugin "..Name.." has no config file" )
    Engine.Files[ "config://shine/plugins/"..ConfigName ] = json.encode( Config )
end

-- Starts the server with the given plugins, { name = <what its config file holds> }. Missing options
-- get their defaults. Admins holds the Steam IDs that may use every command.
function Harness:StartServer( Plugins, Admins )
    local Active = {}
    for Name, Config in pairs( Plugins or {} ) do
        Active[ Name ] = true
        if next( Config ) ~= nil then WriteConfig( Name, Config ) end
    end
    Engine.Files[ "config://shine/BaseConfig.json" ] = json.encode{ ActiveExtensions = Active, GetUsersFromWeb = false }

    local Users = {}
    for _, SteamID in ipairs( Admins or {} ) do Users[ tostring( SteamID ) ] = { Group = "Admin" } end
    Engine.Files[ "config://shine/UserConfig.json" ] = json.encode{
        Groups = { Admin = { IsBlacklist = true, Commands = {}, Immunity = 10 } }, Users = Users
    }

    Script.Load "lua/shine/startup.lua"
    Script.Load( Engine.EntryFile )
    Engine.Fire( "MapPreLoad" )
    Engine.Fire( "MapPostLoad" )
    self:Advance( 0.1 )

    for Name in pairs( Active ) do
        assert( Shine:IsExtensionEnabled( Name ), "the plugin "..Name.." did not start:\n"..self:GetLog() )
    end
end

-- Loads a plugin on a running server, like sh_loadplugin. Returns whether it started and why not.
function Harness:LoadPlugin( Name, Config )
    if Config then WriteConfig( Name, Config ) end
    if Shine.Plugins[ Name ] then return Shine:EnableExtension( Name ) end
    return Shine:LoadExtension( Name )
end

function Harness:GetLog()
    return table.concat( Engine.Messages, "\n" )
end

-- Lets time pass. Timers and OnFirstThink run.
function Harness:Advance( Seconds )
    local EndTime = Engine.Time + Seconds
    while Engine.Time < EndTime do
        local Step = math.min( 0.5, EndTime - Engine.Time )
        Engine.Time = Engine.Time + Step
        Engine.Fire( "UpdateServer", Step )
    end
end

-- Runs a console command for a client, or for the server console without one.
function Harness:Command( Client, Name, ... )
    Engine.Fire( "Console_"..Name, Client, ... )
end

-- Whether the client was sent a text. Every network message counts, in any of its fields.
function Harness:WasTold( Client, Text )
    for _, Message in ipairs( Engine.Sent ) do
        if Message.Client == nil or Message.Client == Client then
            for _, Value in pairs( Message.Data ) do
                if type( Value ) == "string" and Value:find( Text, 1, true ) then return true end
            end
        end
    end
    return false
end

return Harness
