-- Runs every plugin on a real server: real engine, map, entities and Shine, no fakes.
-- run.ps1 starts the server with this mod and reads the ENGINETEST lines from its log.

local Passed, Failed = 0, 0

local function Report( OK, Name, Why )
    -- Errors of the engine are tables.
    if type( Why ) == "table" then Why = table.ToString( Why ):gsub( "%s+", " " ) end
    Passed, Failed = Passed + ( OK and 1 or 0 ), Failed + ( OK and 0 or 1 )
    Shared.Message( string.format( "ENGINETEST|%s|%s%s", OK and "PASS" or "FAIL", Name, OK and "" or " "..tostring( Why ) ) )
end

local function Wait( Seconds )
    local EndTime = Shared.GetTime() + Seconds
    while Shared.GetTime() < EndTime do coroutine.yield() end
end

-- The main thread runs the action, the engine loses the message of an error in a coroutine.
local function Try( Action, ... )
    return coroutine.yield( Action, ... )
end

local Rules

-- Runs the action with the plugin loaded and one virtual player on the server.
local function TestPlugin( Name, Test, Action )
    EpsilonEngineTest.Problems = {}
    local Client
    local OK, Why = Try( function()
        if Shine.Plugins[ Name ] then
            assert( Shine:EnableExtension( Name ) )
        else
            assert( Shine:LoadExtension( Name ) )
        end
        Client = Server.AddVirtualClient()
    end )
    Wait( 0.1 )
    if OK then
        OK, Why = Try( Action, Shine.Plugins[ Name ], Client )
    end
    Wait( 0.1 )
    local CleanedUp, Problem = Try( function()
        if Client then Server.DisconnectClient( Client, "done" ) end
        Shine:UnloadExtension( Name )
        Rules:SetGameState( kGameState.NotStarted )
        Rules:ResetGame()
    end )
    if OK and not CleanedUp then OK, Why = false, Problem end
    Wait( 0.1 )
    Report( OK and not EpsilonEngineTest.Problems[ 1 ], Test, Why or EpsilonEngineTest.Problems[ 1 ] )
end

local function PlayRound( _, Client )
    Rules:SetGameState( kGameState.WarmUp )
    Rules:JoinTeam( Client:GetControllingPlayer(), kTeam1Index )
    Rules:SetGameState( kGameState.Started )
    Rules:RespawnPlayer( Client:GetControllingPlayer() )
    Client:GetControllingPlayer():Kill()
    Rules:JoinTeam( Client:GetControllingPlayer(), kSpectatorIndex )
    Rules:JoinTeam( Client:GetControllingPlayer(), kTeamReadyRoom )
    Rules:EndGame( Rules:GetTeam1() )
end

local function Run()
    Wait( 2 )
    if not Shine or not Shine.LoadExtension then
        return Report( false, "shine_loaded", "Shine is not running on this server" )
    end
    Rules = GetGamerules()
    Shine.SaveJSONFile( { AuthToken = "engine-test" }, Shine.Config.ExtensionDir.."NS2Panel.json" )
    Shine.SaveJSONFile( { ServerName = "one", Token = "engine-test" }, Shine.Config.ExtensionDir.."DiscordRelay.json" )

    local Names = assert( loadfile( "lua/EpsilonEngineTest_Plugins.lua" ) )()
    assert( #Names > 0, "run.ps1 listed no plugins" )
    for i = 1, #Names do
        TestPlugin( Names[ i ], Names[ i ]..": a round without an error", PlayRound )
    end

    TestPlugin( "enforceteamsizes", "enforceteamsizes: a full team refuses players", function( Plugin, Client )
        -- The virtual player counts as a bot.
        Plugin.Config.IgnoreBots = false
        Plugin.Config.Teams.Team1.MaxPlayers = 0
        Rules:JoinTeam( Client:GetControllingPlayer(), kTeam1Index )
        assert( Client:GetControllingPlayer():GetTeamNumber() == kTeamReadyRoom, "the player got in" )
        Rules:JoinTeam( Client:GetControllingPlayer(), kTeam2Index )
        assert( Client:GetControllingPlayer():GetTeamNumber() == kTeam2Index, "the other team refused them too" )
    end )

    TestPlugin( "enforceteamsizes", "enforceteamsizes: spectators hear when a marine leaves the server", function( Plugin, Client )
        Plugin.Config.IgnoreBots = false
        Plugin.Config.Teams.Team1.MaxPlayers = 1
        local Marine = Server.AddVirtualClient()
        Rules:JoinTeam( Marine:GetControllingPlayer(), kTeam1Index )
        Rules:JoinTeam( Client:GetControllingPlayer(), kSpectatorIndex )
        local Told = 0
        local Notify = Plugin.Notify
        Plugin.Notify = function( ... ) Told = Told + 1 return Notify( ... ) end
        Server.DisconnectClient( Marine, "done" )
        Plugin.Notify = Notify
        assert( Told == 1, "they were told "..Told.." times" )
    end )

    TestPlugin( "pregameplus", "pregameplus: extra buildings come with warm-up and go with the round", function()
        local function Count() return #GetEntities( "MAC" ) + #GetEntities( "Crag" ) end
        -- With a player on the server the game may have started warm-up already.
        Rules:SetGameState( kGameState.Started )
        local Before = Count()
        Rules:SetGameState( kGameState.WarmUp )
        assert( Count() == Before + 3, "warm-up added "..Count() - Before.." MACs and crags, not 3" )
        Rules:SetGameState( kGameState.Started )
        assert( Count() == Before, Count() - Before.." of them are still there" )
    end )

    TestPlugin( "pregameplus", "pregameplus: the limits of the config hold in warm-up", function( Plugin, Client )
        Rules:SetGameState( kGameState.WarmUp )
        Rules:JoinTeam( Client:GetControllingPlayer(), kTeam1Index )
        local TechTree = Rules:GetTeam1():GetTechTree()
        local ExoConfig = {}
        for Slot, Data in pairs( kExoModuleSlotsData ) do ExoConfig[ Slot ] = kExoModuleTypes.None end
        ExoConfig[ kExoModuleSlots.LeftArm ] = kExoModuleTypes.Claw
        ExoConfig[ kExoModuleSlots.RightArm ] = kExoModuleTypes.Minigun

        local function Check( Price, HasTech )
            local Mines = LookupTechData( kTechId.LayMines, kTechDataCostKey )
            local IsValid, Reason, Exo = ModularExo_GetIsConfigValid( ExoConfig, kTeam1Index )
            assert( Mines == Price, "mines cost "..tostring( Mines ) )
            assert( IsValid and Exo == Price, "an exo costs "..tostring( Exo or Reason ) )
            assert( TechTree:GetHasTech( kTechId.Weapons3 ) == HasTech, "weapon level 3 is wrong" )
            assert( TechTree:GetHasTech( kTechId.Weapons1 ), "weapon level 1 is missing" )
        end
        Check( 0, true )
        Plugin.dt.AllowMines, Plugin.dt.AllowOnosExo, Plugin.dt.WeaponLevel = false, false, 1
        Check( 999, false )
    end )

    TestPlugin( "extraips", "extraips: one more infantry portal at the player count", function( Plugin )
        local function CountAfterReset( MinPlayers )
            Plugin.Config.MinPlayers = { MinPlayers }
            Rules:ResetGame()
            return #GetEntities( "InfantryPortal" )
        end
        local Without, With = CountAfterReset( 99 ), CountAfterReset( 1 )
        assert( With == Without + 1, With.." portals with the plugin, "..Without.." without" )
    end )

    TestPlugin( "discordrelay", "discordrelay: the round end and the info for Discord are complete", function( Plugin, Client )
        local Sent, Send = {}, Plugin.Send
        Plugin.Send = function( _, Event ) Sent[ Event.type ] = Event end
        Rules:JoinTeam( Client:GetControllingPlayer(), kTeam2Index )
        Rules:SetGameState( kGameState.Started )
        Plugin:SendInfo()
        Rules:EndGame( Rules:GetTeam2() )
        Plugin.Send = Send

        local Round, Info = Sent.round, Sent.info and Sent.info.info
        assert( Round and Round.team == kTeam2Index and Round.text == Shared.GetMapName(), "no round end for the aliens" )
        -- The virtual player does not count.
        assert( Round.players == 0 and Round.slots == Server.GetMaxPlayers(), "the round end has no player count" )
        assert( Info and Info.state == "Started" and Info.seconds >= 0, "the info has no state" )
        assert( Info.name == Server.GetName() and Info.version == Shared.GetBuildNumber(), "the info has no server" )
        assert( Info.aliens == Client:GetControllingPlayer():GetName(), "the aliens are "..tostring( Info.aliens ) )
        -- The test mods come from a folder, so the server runs no Workshop mod.
        assert( Info.mods == "", "the mods are "..tostring( Info.mods ) )
    end )
end

local Test = coroutine.create( Run )
local Results = {}
Event.Hook( "UpdateServer", function()
    if not Test then return end

    local OK, Action, Plugin, Client = coroutine.resume( Test, unpack( Results ) )
    Results = {}
    if not OK then
        Report( false, "engine_test", Action )
    elseif Action then
        Results = { pcall( Action, Plugin, Client ) }
    end
    if coroutine.status( Test ) == "dead" then
        Test = nil
        Shared.Message( string.format( "ENGINETEST|DONE|%d passed, %d failed", Passed, Failed ) )
    end
end )
