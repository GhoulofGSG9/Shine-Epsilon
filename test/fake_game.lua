--[[
    Stand-in for the game Lua, which is not public. It has every function Shine and the plugins hook,
    and teams, clients and players that act like the real ones as far as the plugins can tell.
    Whether the real game still has these functions is checked in the game's own repository, by
    lua_test/regression/contracts/mods/shineepsilon.lua, and on a real server by test/engine.
]]

local Engine = ...

kTeamReadyRoom, kTeam1Index, kTeam2Index, kSpectatorIndex = 0, 1, 2, 3
kTeamInvalid, kNeutralTeamType, kMarineTeamType, kAlienTeamType = -1, 0, 1, 2
kGameState = {}
for Index, Name in ipairs{ "NotStarted", "WarmUp", "PreGame", "Countdown", "Started", "Team1Won", "Team2Won", "Draw" } do
    kGameState[ Name ], kGameState[ Index ] = Index, Name
end
kRookieLevel, kRookieMaxSkillTier, kRookieOnlyLevel = 10, 1, 10
kInfantryPortalAttachRange = 10
kPlayerBrainTickrate = 15
kTechDataCostKey, kTechDataUpgradeCost = "costkey", "upgradecost"
kTechId = {}
for Index, Name in ipairs{ "None", "Recycle", "Consume", "Weapons1", "Weapons2", "Weapons3", "Armor1", "Armor2",
    "Armor3", "Onos", "Exosuit", "ClawRailgunExosuit", "LayMines", "Mine", "Welder" } do
    kTechId[ Name ] = Index
end
kVoteCannotStartReason = { VoteAllowedToStart = 1, DisabledByAdmin = 2 }
gCommanderBots = {}
Shared.RegisterNetworkMessage( "VoteCannotStart", { reason = "enum kVoteCannotStartReason" } )
Shared.RegisterNetworkMessage( "ServerAdminPrint", { message = "string (256)" } )
kMaxNameLength, kMaxChatLength = 20, 120

for _, Pair in ipairs{
    "Player Entity", "Spectator Player", "Commander Player", "MarineCommander Commander", "AlienCommander Commander",
    "CommandStructure Entity", "CommandStation CommandStructure", "RecycleMixin Entity", "ConsumeMixin Entity",
    "ConstructMixin Entity", "ScoringMixin Entity", "TeleportMixin Entity", "PlayingTeam Entity", "MarineTeam PlayingTeam",
    "AlienTeam PlayingTeam", "AlienTeamInfo Entity", "Crag Entity", "Shift Entity", "MAC Entity", "InfantryPortal Entity",
    "TechNode Entity", "TechPoint Entity", "GameInfo Entity", "Gamerules Entity", "BotTeamController Entity",
    "NS2Gamerules Gamerules"
} do
    local Name, Base = Pair:match( "(%S+) (%S+)" )
    class( Name )( _G[ Base ] )
end
PlayerRanking = {}

-- Hooked functions no test needs to do anything. The parameters are those of the game: Shine passes
-- on only as many arguments as the function it hooks has.
function Player:OnProcessMove( input ) end
function Player:GetGameStarted() end
function Spectator:OnProcessMove( input ) end
function Commander:Eject() end
function MarineCommander:ProcessTechTreeActionForEntity( techNode, position, normal, pickVec, orientation, entity, trace, targetId ) end
function AlienCommander:ProcessTechTreeActionForEntity( techNode, position, normal, pickVec, orientation, entity, trace, targetId ) end
function CommandStructure:LoginPlayer( player, forced ) end
function CommandStructure:OnCommanderLogin( commanderPlayer, forced ) end
function CommandStructure:Logout() end
function RecycleMixin:OnResearch( researchId ) end
function RecycleMixin:OnResearchComplete( researchId ) end
function RecycleMixin:OnResearchCancel( researchId ) end
function ConsumeMixin:OnResearch( researchId ) end
function ConsumeMixin:OnResearchComplete( researchId ) end
function ConsumeMixin:OnResearchCancel( researchId ) end
function ConstructMixin:OnInitialized() end
function ScoringMixin:SetPlayerLevel( playerLevel ) end
function ScoringMixin:AddScore( points, res, wasKill ) end
function ScoringMixin:AddKill() end
function ScoringMixin:AddDeaths() end
function ScoringMixin:AddAssistKill() end
function TeleportMixin:GetCanTeleport() return true end
function PlayingTeam:VoteToEjectCommander( votingPlayer, targetCommander ) end
function PlayingTeam:GetCommander() return self.Commander end
function PlayingTeam:VoteToGiveUp( votingPlayer ) end
function MarineTeam:AddPlayer( player ) end
function AlienTeam:UpdateBioMassLevel() end
function AlienTeamInfo:OnUpdate( deltaTime ) end
function BotTeamController:UpdateBots() end
function Crag:GetMaxSpeed() return 1 end
function Shift:GetMaxSpeed() return 1 end
function MAC:GetMoveSpeed() return 1 end
function MAC:OnUse( player, elapsedTime, useSuccessTable ) end
function InfantryPortal:FillQueueIfFree() end
function TechNode:GetResearched() return GetWarmupActive() end
function TechNode:GetHasTech() return GetWarmupActive() end
function TechPoint:GetChooseWeight() return 0 end
function TechPoint:GetTeamNumberAllowed() return 0 end
function Gamerules:GetCanJoinPlayingTeam( player ) return true end
function NS2Gamerules:EndGame( winningTeam, autoConceded ) end
function NS2Gamerules:OnEntityKilled( targetEntity, attacker, doer, point, direction ) end
function NS2Gamerules:OnCommanderLogin( commandStructure, newCommander ) end
function NS2Gamerules:OnCommanderLogout( commandStructure, oldCommander ) end
function NS2Gamerules:UpdatePregame( timePassed ) end
function NS2Gamerules:UpdateWarmUp() end
function NS2Gamerules:UpdateToReadyRoom( force ) end
function NS2Gamerules:CheckGameStart() end
function NS2Gamerules:CastVoteByPlayer( voteTechId, player ) end
function NS2Gamerules:ResetGame() end
function NS2Gamerules:GetCanPlayerHearPlayer( listenerPlayer, speakerPlayer, channelType ) end
function NS2Gamerules:GetWarmUpPlayerLimit() return 8 end
function PlayerRanking.EndGameStatsResults() end
function RemoveAllObstacles() end
function MapCycle_CycleMap( currentMap, attempts ) end
function MapCycle_ChangeMap( mapName ) end
function MapCycle_TestCycleMap() end
function Badges_OnClientBadgeRequest( clientId, msg ) return true end
function Badges_FetchBadges( clientId, response ) end
function StatsUI_SaveRoundStats( winningTeam ) end
function PrecacheAssetIfExists( path ) end
function GetHiveDataBySteamId( steamId ) end
function SetRandomOrientation( entity ) end
function GetHasReservedSlotAccess( userId ) return false end
function CanEntityDoDamageTo( attacker, target, cheats, devMode, friendlyFire, damageType ) return false end
function GetWarmupActive() return GetGamerules():GetGameState() == kGameState.WarmUp end
function Player:GetGameStarted() return GetGamerules():GetGameStarted() or GetWarmupActive() and not self:isa( "Commander" ) end
function LookupTechData( techId, fieldName, default )
    if fieldName ~= kTechDataCostKey then return default end
    return GetWarmupActive() and 0 or 30
end
-- Classes here get the functions their base has when they are made, and this one comes later.
Commander.GetGameStarted = Player.GetGameStarted
function ModularExo_GetIsConfigValid( config, teamNumber ) return true, nil, GetWarmupActive() and 0 or 50, "exo.dds" end
function HasMixin( entity, name ) return entity.Mixins ~= nil and entity.Mixins[ name ] == true end

function GetStartVoteAllowed( voteName, client ) return kVoteCannotStartReason.VoteAllowedToStart end
function StartVote( voteName, client, data ) Engine.Vote = voteName end

local function FindEntities( Matches )
    local Found = {}
    for ID = 1, #Engine.Entities do
        local Entity = Engine.Entities[ ID ]
        if Entity and Matches( Entity ) then Found[ #Found + 1 ] = Entity end
    end
    return Found
end

function GetEntities( Name )
    return FindEntities( function( Entity ) return Entity:isa( Name ) end )
end
function GetEntitiesForTeam( Name, Team )
    return FindEntities( function( Entity ) return Entity:isa( Name ) and Entity:GetTeamNumber() == Team end )
end
function GetEntitiesWithMixin( Name )
    return FindEntities( function( Entity ) return HasMixin( Entity, Name ) end )
end

Crag.kMapName, Shift.kMapName, MAC.kMapName = "crag", "shift", "mac"
local BuildingClasses = { crag = Crag, shift = Shift, mac = MAC }

function CreateEntity( mapName, origin, teamNumber )
    return Engine.NewEntity( BuildingClasses[ mapName ], {
        Origin = origin, Team = teamNumber, Mixins = { Construct = true, Live = true }
    } )
end
function DestroyEntity( entity )
    -- Not nil, or the count of entities would be wrong.
    Engine.Entities[ entity:GetId() ] = false
    Engine.Destroy( entity )
end

function Entity:GetTeamNumber() return self.Team end
function Entity:GetOrigin() return self.Origin end
function Entity:GetCoords() return { xAxis = Vector( 1, 0, 0 ), zAxis = Vector( 0, 0, 1 ) } end
function Entity:SetConstructionComplete() end
function Entity:SetIsAlive() end
function TechPoint:GetLocationName() return self.Location end

-- ---------------------------------------------------------------- clients and players

class "ServerClient"( Entity )
function ServerClient:GetUserId() return self.SteamID end
function ServerClient:GetId() return self.ClientID end
function ServerClient:GetIsVirtual() return self.Virtual == true end
function ServerClient:GetIsSpectator() return self.SpectatorSlot == true end
function ServerClient:GetControllingPlayer() return self.Player end

function Player:GetClient() return self.Client end
function Player:GetName() return self.Name end
function Player:SetName( Name ) self.Name = Name end
function Player:GetTeamNumber() return self.Team end
function Player:GetSteamId() return self.Client.SteamID end
function Player:GetIsVirtual() return self.Client:GetIsVirtual() end
function Player:GetPlayerLevel() return 1 end
function Player:GetPlayerSkill() return self.Skill or -1 end
function Player:GetPlayerSkillOffset() return self.SkillOffset or -1 end
function Player:GetCommanderSkill() return self.CommanderSkill or -1 end
function Player:GetCommanderSkillOffset() return self.CommanderSkillOffset or -1 end
function Player:SetRookie( IsRookie ) self.IsRookie = IsRookie end
function Player:GetIsRookie() return self.IsRookie or false end
function Player:GetTotalXP() return 0 end
function Player:GetIsSpectator() return self.Client:GetIsSpectator() end
function Player:SetIsSpectator( IsSpectator )
    if self.Client:GetIsSpectator() == IsSpectator then return end
    self.Client.SpectatorSlot = IsSpectator
    Engine.NumSpectators = ( Engine.NumSpectators or 0 ) + ( IsSpectator and 1 or -1 )
end

local NextClientID = 0

-- Options: SteamID, Name, Team, Virtual.
function Engine.Connect( Options )
    Options = Options or {}
    NextClientID = NextClientID + 1

    local Client = Engine.NewObject( ServerClient, {
        ClientID = NextClientID,
        SteamID = Options.Virtual and 0 or Options.SteamID or 1000 + NextClientID,
        Virtual = Options.Virtual
    } )
    Client.Player = Engine.NewEntity( Player, {
        Client = Client, Name = Options.Name or "Player "..NextClientID, Team = kTeamReadyRoom
    } )
    table.insert( Engine.Clients, Client )
    Engine.Fire( "ClientConnect", Client )

    if Options.Team then
        GetGamerules():JoinTeam( Client.Player, Options.Team )
    end
    return Client
end

-- The game calls this for each chat message it lets through, Shine for its own messages.
function Server.AddChatToHistory( Message, PlayerName, SteamID, TeamNumber, TeamOnly ) end

-- The game hears of it before Shine does, and takes the player off the team.
function Engine.Disconnect( Client )
    GetGamerules():OnClientDisconnect( Client )
    Engine.Fire( "ClientDisconnect", Client )
    for Index, Known in ipairs( Engine.Clients ) do
        if Known == Client then table.remove( Engine.Clients, Index ) end
    end
    DestroyEntity( Client.Player )
    Engine.Destroy( Client )
end

-- ---------------------------------------------------------------- teams and rules

function PlayingTeam:GetTeamNumber() return self.Number end
function PlayingTeam:GetTeamType() return self.Number end
function PlayingTeam:GetInitialTechPoint() return self.startTechPoint end
function PlayingTeam:GetPlayers()
    local Players = {}
    for _, Client in ipairs( Engine.Clients ) do
        if Client.Player.Team == self.Number then Players[ #Players + 1 ] = Client.Player end
    end
    return Players
end
-- Players, rookies and bots, like Team:GetNumPlayers().
function PlayingTeam:GetNumPlayers()
    local Players, Bots = self:GetPlayers(), 0
    for _, Player in ipairs( Players ) do
        Bots = Bots + ( Player:GetIsVirtual() and 1 or 0 )
    end
    return #Players, 0, Bots
end
function MarineTeam:SpawnInitialStructures( techPoint )
    self.startTechPoint, self.spawnedInfantryPortal = techPoint, 0
    self:SpawnInfantryPortal( techPoint )
end
function MarineTeam:SpawnInfantryPortal( techPoint )
    self.spawnedInfantryPortal = ( self.spawnedInfantryPortal or 0 ) + 1
end

NS2Gamerules.resetProtectedEntities = {}

local Rules = Engine.NewObject( NS2Gamerules, { gameState = kGameState.NotStarted, gameStartTime = 0, Teams = {
    [ 0 ] = Engine.NewObject( PlayingTeam, { Number = 0 } ),
    Engine.NewObject( MarineTeam, { Number = 1 } ),
    Engine.NewObject( AlienTeam, { Number = 2 } ),
    Engine.NewObject( PlayingTeam, { Number = 3 } )
} } )
Rules.team1, Rules.team2 = Rules.Teams[ 1 ], Rules.Teams[ 2 ]

-- The map has a start for each team and two free places.
for Number, Location in ipairs{ "Hub", "Nest", "Vault", "Cargo" } do
    local TechPoint = Engine.NewEntity( TechPoint, { Location = Location, Origin = Vector( Number * 50, 0, 0 ) } )
    if Number <= 2 then Rules.Teams[ Number ].startTechPoint = TechPoint end
end

local GameInfoEntity = Engine.NewObject( GameInfo, { rookieMode = false } )
function GameInfo:GetWarmUpActive() return GetGamerules():GetGameState() == kGameState.WarmUp end
function GameInfo:GetRookieMode() return self.rookieMode end
function GetGameInfoEntity() return GameInfoEntity end
Rules.gameInfo = GameInfoEntity

function GetGamerules() return Rules end

function NS2Gamerules:GetTeam( Number ) return self.Teams[ Number ] end
function NS2Gamerules:GetTeam1() return self.Teams[ 1 ] end
function NS2Gamerules:GetTeam2() return self.Teams[ 2 ] end
function NS2Gamerules:GetGameState() return self.gameState end
function NS2Gamerules:SetGameState( state ) self.gameState = state end
function NS2Gamerules:GetGameStarted() return self.gameState == kGameState.Started end
function NS2Gamerules:ChooseTechPoint( techPoints, teamNumber ) return table.remove( techPoints, 1 ) end
function NS2Gamerules:OnClientDisconnect( client ) client.Player.Team = kTeamInvalid end
Rules.botTeamController = {
    RunLocked = function( _, Func, ... ) return Func( ... ) end,
    UpdateBots = function() end,
    RemoveCommanderBots = function() end
}
function NS2Gamerules:SetMaxBots( newMax, com )
    self.MaxBots, self.CommanderBots = newMax, com
end
function NS2Gamerules:JoinTeam( player, newTeamNumber, force )
    if player.Team == newTeamNumber then return false, player end
    player.Team = newTeamNumber
    return true, player
end
