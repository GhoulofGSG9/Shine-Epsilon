-- Offline tests for the botmanager plugin. Run them from the repo root:
--   luajit test/botmanager/run.lua
-- Uses the game's own bot controller from the ns2 checkout and the config code of Shine.

local Paths = dofile( "test/paths.lua" )
local PluginFolder = Paths.Plugins.."/lua/shine/extensions/botmanager/"
local ControllerFile = Paths.NS2.."/ns2/lua/bots/BotTeamController.lua"

local Now, Callbacks, Hooks, Humans, Chairs, Gamerules, Controller, ServerConfig

kTeam1Index, kTeam2Index = 1, 2
kGameState = { NotStarted = 1, WarmUp = 2, PreGame = 3, Countdown = 4, Started = 5, Team1Won = 6 }

function PROFILE() end
function Log( Text, ... ) error( string.format( Text, ... ) ) end
function class( Name )
    _G[ Name ] = setmetatable( {}, { __call = function( Class ) return setmetatable( {}, { __index = Class } ) end } )
end

Shared = { GetTime = function() return Now end }
Server = {
    IsDedicated = function() return true end,
    GetConfigSetting = function( Name ) return ServerConfig[ Name ] end
}

local function RemoveValue( List, Value )
    for i = #List, 1, -1 do
        if List[ i ] == Value then table.remove( List, i ) end
    end
end

function OnConsoleAddBots( _, Amount, Team, Type )
    for _ = 1, Amount do
        local Bot = { Commander = Type == "com" }
        function Bot:GetTeamNumber() return Team end
        function Bot:isa( Class ) return Class == "CommanderBot" and self.Commander end
        function Bot:GetIsPlayerCommanding() return true end
        function Bot:Disconnect()
            RemoveValue( gServerBots, self )
            RemoveValue( gCommanderBots, self )
        end
        table.insert( gServerBots, Bot )
        if Bot.Commander then table.insert( gCommanderBots, Bot ) end
    end
end

function OnConsoleRemoveBots( _, Amount )
    for _ = 1, Amount do gServerBots[ #gServerBots ]:Disconnect() end
end

function GetEntitiesForTeam( _, Team ) return { Chairs[ Team ] } end
function GetGamerules() return Gamerules end

local function CallHook( Name, ... )
    for _, Hook in ipairs( Hooks ) do
        if Hook.Method == Name then return Plugin[ Hook.Name ]( Plugin, ... ) end
    end
end

local function NewGamerules( RookieMode )
    local Rules = { State = kGameState.NotStarted, gameInfo = { GetRookieMode = function() return RookieMode end } }
    function Rules:GetTeam( Team )
        return {
            ForEachPlayer = function( _, Func )
                for _ = 1, Humans[ Team ] do Func( { GetIsVirtual = function() return false end } ) end
            end,
            GetCommander = function()
                return Chairs[ Team ].occupied and { GetIsVirtual = function() return false end }
            end
        }
    end
    function Rules:AddTimedCallback( Func ) Callbacks[ #Callbacks + 1 ] = Func end
    function Rules:SetMaxBots( Max, Com ) Controller:SetMaxBots( Max, Com ) end
    function Rules:GetGameState() return self.State end
    function Rules:SetState( State )
        self.State = State
        if Plugin.SetGameState then Plugin:SetGameState( self, State ) end
    end
    return Rules
end

local function Run( Seconds )
    for _ = 1, Seconds * 20 do
        Now = Now + 0.05
        for i = #Callbacks, 1, -1 do
            if not Callbacks[ i ]() then table.remove( Callbacks, i ) end
        end
    end
end

-- A join or leave is what makes the game run the controller.
local function JoinOrLeave( Team1, Team2 )
    Humans = { Team1, Team2 }
    Controller:UpdateBots()
    Run( 5 )
end

local function TakeChair( Team )
    if CallHook( "OnCommanderLogin", Gamerules, Chairs[ Team ], {} ) == false then return false end
    local Bot = Controller:GetCommanderBot( Team )
    if Bot then Bot:Disconnect() end
    Chairs[ Team ].occupied = true
    Controller:EnsureRebalanceCallback()
    if Plugin.OnCommanderLogin then
        Plugin:OnCommanderLogin( Chairs[ Team ], { GetIsVirtual = function() return false end } )
    end
    Run( 5 )
    return true
end

local function LeaveChair( Team, IsBot )
    Chairs[ Team ].occupied = false
    CallHook( "OnCommanderLogout", Gamerules, Chairs[ Team ], { GetIsVirtual = function() return IsBot or false end } )
    Run( 5 )
end

-- JoinTeam replaces the player, then runs the controller. OnCommanderLogout is not called.
local function LeaveTeamFromChair( Team )
    Chairs[ Team ].occupied = false
    Humans[ Team ] = Humans[ Team ] - 1
    Controller:UpdateBots()
    Run( 5 )
end

-- The disconnect handler runs the controller while the commander still exists.
local function DisconnectFromChair( Team )
    if Plugin.ClientDisconnect then Plugin:ClientDisconnect( {} ) end
    Humans[ Team ] = Humans[ Team ] - 1
    Controller:UpdateBots()
    Chairs[ Team ].occupied = false
    Run( 5 )
end

local function HasCommanderBot( Team ) return Controller:GetCommanderBot( Team ) ~= nil end

local function Start( Config, RookieMode )
    Now, Callbacks, Hooks, Humans = 0, {}, {}, { 0, 0 }
    gServerBots, gCommanderBots = {}, {}
    ServerConfig = { filler_bots = 4, rookie_only_bots = 8 }
    kPlayerBrainTickrate, kPlayerBrainTickFrametime = nil, nil
    Chairs = {}
    for Team = 1, 2 do Chairs[ Team ] = { GetTeamNumber = function() return Team end } end

    assert( loadfile( ControllerFile ) )()
    Controller = BotTeamController()

    Shine = {
        Plugin = function()
            Plugin = { dt = {}, Commands = {}, BaseClass = { Cleanup = function() end } }
            function Plugin:AddDTVar() end
            function Plugin:SaveConfig() end
            function Plugin:SimpleTimer( Delay, Func )
                local Due = Now + Delay
                Callbacks[ #Callbacks + 1 ] = function()
                    if Now < Due then return true end
                    Func()
                end
            end
            function Plugin:BindCommand( Name, _, Func )
                self.Commands[ Name ] = Func
                return { AddParam = function() end, Help = function() end }
            end
            return Plugin
        end,
        Hook = { SetupClassHook = function( Class, Method, Name )
            Hooks[ #Hooks + 1 ] = { Class = Class, Method = Method, Name = Name }
        end }
    }
    assert( loadfile( PluginFolder.."shared.lua" ) )( "botmanager" )
    assert( loadfile( PluginFolder.."server.lua" ) )( Plugin )

    Plugin.Config = {}
    for Key, Value in pairs( Plugin.DefaultConfig ) do Plugin.Config[ Key ] = Value end
    for Key, Value in pairs( Config or {} ) do Plugin.Config[ Key ] = Value end

    -- Plugins load before the bot files and before the map has gamerules.
    Gamerules = nil
    Plugin:Initialise()
    kPlayerBrainTickrate, kPlayerBrainTickFrametime = 6, 1 / 6
    Gamerules = NewGamerules( RookieMode )
    Gamerules.botTeamController = Controller
    Plugin:OnFirstThink()
end

local Failed = 0
local function Test( Name, Func )
    local OK, Err = pcall( Func )
    if not OK then Failed = Failed + 1 end
    print( ( OK and "PASS  " or "FAIL  " )..Name..( OK and "" or "\n      "..tostring( Err ) ) )
end

Test( "Given takeovers are off, when a player uses the chair of a commander bot, then the bot stays", function()
    Start { CommanderBots = true, AllowPlayersToReplaceComBots = false }
    JoinOrLeave( 1, 1 )
    assert( HasCommanderBot( 1 ), "setup" )
    assert( not TakeChair( 1 ), "the player got the chair" )
    assert( HasCommanderBot( 1 ), "the bot is gone" )
end )

Test( "Given takeovers are on or the bot was voted in, when a player uses the chair, then they get it", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    assert( TakeChair( 1 ), "takeovers on" )

    Start { CommanderBots = false, AllowPlayersToReplaceComBots = false }
    JoinOrLeave( 1, 1 )
    OnConsoleAddBots( nil, 1, 1, "com" )
    assert( TakeChair( 1 ), "voted in" )
end )

Test( "Given login at logout is off, when a commander leaves mid-round, then no bot takes over until the next round", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    Gamerules:SetState( kGameState.Started )
    TakeChair( 1 )
    LeaveChair( 1 )
    JoinOrLeave( 1, 2 )
    assert( not HasCommanderBot( 1 ), "a bot took the chair" )
    assert( HasCommanderBot( 2 ), "the other team lost its bot" )
    Gamerules:SetState( kGameState.Team1Won )
    Gamerules:SetState( kGameState.NotStarted )
    JoinOrLeave( 1, 1 )
    assert( HasCommanderBot( 1 ), "no bot in the next round" )
end )

Test( "Given login at logout is on, when a commander leaves mid-round, then a bot takes over without a join", function()
    Start { CommanderBots = true, LoginCommanderBotAtLogout = true }
    JoinOrLeave( 1, 1 )
    Gamerules:SetState( kGameState.Started )
    TakeChair( 1 )
    assert( not HasCommanderBot( 1 ), "setup" )
    LeaveChair( 1 )
    assert( HasCommanderBot( 1 ), "the chair stayed empty" )
    assert( #gServerBots == 10, "team sizes changed" )
end )

Test( "Given login at logout is off, when a commander changes team or disconnects, then no bot takes over", function()
    for _, Leave in ipairs { LeaveTeamFromChair, DisconnectFromChair } do
        Start { CommanderBots = true }
        JoinOrLeave( 2, 1 )
        Gamerules:SetState( kGameState.Started )
        TakeChair( 1 )
        Leave( 1 )
        JoinOrLeave( 1, 2 )
        assert( not HasCommanderBot( 1 ) )
    end
end )

Test( "Given login at logout is on, when a commander changes team or disconnects, then a bot takes over", function()
    for _, Leave in ipairs { LeaveTeamFromChair, DisconnectFromChair } do
        Start { CommanderBots = true, LoginCommanderBotAtLogout = true }
        JoinOrLeave( 2, 1 )
        Gamerules:SetState( kGameState.Started )
        TakeChair( 1 )
        Leave( 1 )
        assert( HasCommanderBot( 1 ) )
    end
end )

Test( "Given a human took the chair before the round, when they leave it mid-round, then no bot takes over", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    TakeChair( 1 )
    Gamerules:SetState( kGameState.Started )
    LeaveChair( 1 )
    JoinOrLeave( 1, 2 )
    assert( not HasCommanderBot( 1 ) and HasCommanderBot( 2 ) )
end )

Test( "Given a chair stays empty this round, when sh_maxbots runs, then it stays empty, sh_enablecombots fills it", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    Gamerules:SetState( kGameState.Started )
    TakeChair( 1 )
    LeaveChair( 1 )
    Plugin.Commands.sh_maxbots( nil, 8, false )
    Run( 5 )
    assert( not HasCommanderBot( 1 ), "sh_maxbots" )
    Plugin.Commands.sh_enablecombots( nil, true, false )
    Run( 5 )
    assert( HasCommanderBot( 1 ), "sh_enablecombots" )
end )

Test( "Given a commander bot was voted out, when the other chair or sh_maxbots changes, then it stays out", function()
    Start { CommanderBots = true, LoginCommanderBotAtLogout = true }
    JoinOrLeave( 1, 1 )
    Gamerules:SetState( kGameState.Started )
    if Plugin.OnCommanderEjected then
        Plugin:OnCommanderEjected( { GetIsVirtual = function() return true end, GetTeamNumber = function() return 1 end } )
    end
    Controller:RemoveCommanderBot( 1 )
    TakeChair( 2 )
    Plugin.Commands.sh_maxbots( nil, 12, false )
    Run( 5 )
    assert( not HasCommanderBot( 1 ), "the bot is back" )
    Gamerules:SetState( kGameState.NotStarted )
    JoinOrLeave( 1, 1 )
    assert( HasCommanderBot( 1 ), "no bot in the next round" )
end )

Test( "Given a login was refused by another plugin, when the bot is lost later, then a new bot may come", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    Gamerules:SetState( kGameState.Started )
    CallHook( "OnCommanderLogin", Gamerules, Chairs[ 1 ], {} )
    Controller:GetCommanderBot( 1 ):Disconnect()
    JoinOrLeave( 1, 1 )
    assert( HasCommanderBot( 1 ) )
end )

Test( "Given a human commands, when the plugin is reloaded and they leave, then no bot takes over", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    Gamerules:SetState( kGameState.Started )
    TakeChair( 1 )
    Plugin:Cleanup()
    Plugin:Initialise()
    LeaveChair( 1 )
    JoinOrLeave( 1, 2 )
    assert( not HasCommanderBot( 1 ) and HasCommanderBot( 2 ) )
end )

Test( "Given a round runs, when a commander bot logs out, then the team may still get a new one", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    Gamerules:SetState( kGameState.Started )
    Controller:GetCommanderBot( 1 ):Disconnect()
    LeaveChair( 1, true )
    JoinOrLeave( 1, 1 )
    assert( HasCommanderBot( 1 ) )
end )

Test( "Given the start delay ran out, when the round does not start at once, then the delay does not repeat", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    assert( Plugin:CheckGameStart( Gamerules ), "no delay at all" )
    Now = Now + 179
    assert( Plugin:CheckGameStart( Gamerules ), "delay too short" )
    Now = Now + 1
    assert( not Plugin:CheckGameStart( Gamerules ), "delay too long" )
    Now = Now + 1
    assert( not Plugin:CheckGameStart( Gamerules ), "delay repeats" )
end )

Test( "Given pregame was reached, when a commander leaves, then the start is not delayed again", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    Gamerules:SetState( kGameState.PreGame )
    Gamerules:SetState( kGameState.NotStarted )
    assert( not Plugin:CheckGameStart( Gamerules ) )
end )

Test( "Given the delay ran once, when a new round or new players come, then it runs again", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    for _, State in ipairs { "PreGame", "NotStarted", "Countdown", "Started", "Team1Won", "NotStarted" } do
        Gamerules:SetState( kGameState[ State ] )
    end
    assert( Plugin:CheckGameStart( Gamerules ), "new round" )
    Now = Now + 180
    assert( not Plugin:CheckGameStart( Gamerules ), "setup" )
    JoinOrLeave( 0, 0 )
    assert( #gServerBots == 0, "setup" )
    Plugin:CheckGameStart( Gamerules )
    JoinOrLeave( 1, 1 )
    assert( Plugin:CheckGameStart( Gamerules ), "new players" )
end )

Test( "Given a bot tick rate, when the plugin loads and unloads, then rate and frame time change together", function()
    Start()
    assert( kPlayerBrainTickrate == 6, "default is not the game's" )
    Start { BotTickRate = 12 }
    assert( kPlayerBrainTickrate == 12 and kPlayerBrainTickFrametime == 1 / 12, "load" )
    Plugin:Cleanup()
    assert( kPlayerBrainTickrate == 6 and kPlayerBrainTickFrametime == 1 / 6, "unload" )
end )

Test( "Given a config from 0.2, when it migrates, then only the old default tick rate changes", function()
    Start()
    for Old, New in pairs { [ 10 ] = 6, [ 15 ] = 15 } do
        local Config = { BotTickRate = Old }
        for _, Step in ipairs( assert( Plugin.ConfigMigrationSteps, "no migration" ) ) do Step.Apply( Config ) end
        assert( Config.BotTickRate == New, Old )
    end
end )

Test( "Given players are on the teams, when the plugin is reloaded, then the bots come back", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    Plugin:Cleanup()
    Run( 10 )
    Plugin:Initialise()
    Run( 10 )
    assert( #gServerBots == 10 and #gCommanderBots == 2, #gServerBots )
end )

Test( "Given players are on the teams, when the plugin unloads, then the server's own bot setting applies", function()
    Start { CommanderBots = true }
    JoinOrLeave( 1, 1 )
    Plugin:Cleanup()
    Run( 10 )
    assert( #gCommanderBots == 0, "commander bots stay" )
    assert( Controller.MaxBots == 4, "filler_bots" )

    Start( { CommanderBots = true }, true )
    Plugin:Cleanup()
    assert( Controller.MaxBots == 8 and Controller.addCommander1, "rookie_only_bots" )
end )

Test( "Given commander bots were enabled without saving, when sh_maxbots runs, then they stay enabled", function()
    Start()
    Plugin.Commands.sh_enablecombots( nil, true, false )
    Plugin.Commands.sh_maxbots( nil, 8, false )
    assert( Controller.addCommander1 and Controller.MaxBots == 8 )
end )

print( Failed == 0 and "botmanager: all tests passed" or "botmanager: "..Failed.." failed" )
os.exit( Failed == 0 and 0 or 1 )
