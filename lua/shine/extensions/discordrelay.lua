--[[
    Shine Discord relay plugin
    Needs the relay service: ns2-discord-relay
]]

local Plugin = Shine.Plugin(...)

Plugin.Version = "1.1"
Plugin.HasConfig = true

Plugin.ConfigName = "DiscordRelay.json"
Plugin.DefaultConfig = {
    URL = "http://127.0.0.1:8750",
    ServerName = "",
    Token = "",
    SendJoinLeave = true,
    SendMapStart = true
}
Plugin.CheckConfig = true
Plugin.CheckConfigTypes = true

local MAX_QUEUED_EVENTS = 50
-- Only counts answers, so nothing is dropped because the relay is down.
local MAX_REJECTIONS = 3
local MIN_RETRY_DELAY = 5
local MAX_RETRY_DELAY = 60
-- The relay answers a poll after 20 seconds at the latest. The engine drops requests that stay silent for 30.
local POLL_TIMEOUT = 28
local SEND_TIMEOUT = 10
-- Everyone reconnects after a map change.
local JOIN_GRACE_TIME = 60

local SOURCE_COLOUR = Colour(114 / 255, 137 / 255, 218 / 255)
local TEXT_COLOUR = Colour(181 / 255, 172 / 255, 229 / 255)

local function GetEmojiPlugin()
    local Enabled, ImprovedChat = Shine:IsExtensionEnabled("improvedchat")
    return Enabled and ImprovedChat.Config.ParseEmojiInChat and ImprovedChat or nil
end

function Plugin:Initialise()
    if self.Config.ServerName == "" or self.Config.Token == "" then
        return false, "Please set ServerName and Token in DiscordRelay.json to the values from the relay's config."
    end

    self.Enabled = true
    self.JoinedClients = {}
    self:Start()

    return true
end

function Plugin:OnFirstThink()
    -- The game calls this after all chat filters and gags, unlike PlayerSay.
    Shine.Hook.SetupGlobalHook("Server.AddChatToHistory", "PostAddChatToHistory", "PassivePost")

    if self.Config.SendMapStart then
        self:Send({ type = "map", text = Shared.GetMapName() })
    end
end

function Plugin:OnResume()
    self:Start()
end

function Plugin:Cleanup()
    self.Run = nil
    self.BaseClass.Cleanup(self)
end

-- Replies and timers of an older run are ignored, so a reload can't leave two poll loops behind.
function Plugin:Start()
    local Queue = self.Run and self.Run.Queue or {}
    self.Run = { Queue = Queue, LastID = "0", RetryDelay = MIN_RETRY_DELAY }
    self:Poll(self.Run)
    self:Flush(self.Run)
end

function Plugin:Post(Run, Path, Params, Timeout, OnSuccess, OnFailure)
    Params.server = self.Config.ServerName
    Params.token = self.Config.Token

    local function OnReply(Body)
        if self.Run ~= Run then return end

        local Reply = Body and json.decode(Body)
        if type(Reply) == "table" and Reply.ok then
            if Run.Failed then
                Shine:Print("[DiscordRelay] Connected to the relay again.")
            end
            Run.Failed = false
            Run.RetryDelay = MIN_RETRY_DELAY
            OnSuccess(Reply)
            return
        end

        if not Run.Failed then
            Shine:Print("[DiscordRelay] The relay at %s did not accept a request, retrying. Reply: %s", true,
                self.Config.URL, Body and Body ~= "" and Body or "none")
        end
        Run.Failed = true
        self:SimpleTimer(Run.RetryDelay, function() OnFailure(Body ~= nil and Body ~= "") end)
        Run.RetryDelay = math.min(Run.RetryDelay * 2, MAX_RETRY_DELAY)
    end

    Shine.TimedHTTPRequest(self.Config.URL .. Path, "POST", Params,
        self:WrapCallback(OnReply), self:WrapCallback(function() OnReply() end), Timeout)
end

function Plugin:Poll(Run)
    if self.Run ~= Run then return end

    local function PollAgain()
        self:Poll(Run)
    end

    self:Post(Run, "/poll", { ack = Run.LastID }, POLL_TIMEOUT, function(Reply)
        local Messages = Reply.messages
        if type(Messages) ~= "table" then
            self:SimpleTimer(MAX_RETRY_DELAY, PollAgain)
            return
        end

        if #Messages > 0 then
            Run.LastID = Messages[#Messages].id
        end
        -- Before the messages are shown, so that an error there can't end the loop.
        PollAgain()

        for _, Message in ipairs(Messages) do
            if Message.info then
                self:SendInfo()
            else
                self:NotifyRichText(nil, {
                    SOURCE_COLOUR, string.format("(%s) %s: ", Message.source, Message.name),
                    TEXT_COLOUR, Message.text
                }, { ParseEmoji = GetEmojiPlugin() ~= nil })
            end
        end
    end, PollAgain)
end

local function GetModNames()
    local Titles = {}
    for Mod = 1, Server.GetNumMods() do
        Titles[Server.GetModId(Mod)] = Server.GetModTitle(Mod)
    end

    local Names = {}
    for Mod = 1, Server.GetNumActiveMods() do
        Names[Mod] = Titles[Server.GetActiveModId(Mod)] or "?"
    end
    return Names
end

-- Answers a message with the info mark, which is !info in Discord. Lists go as text with one name in each line, as an empty table has no fixed JSON form.
function Plugin:SendInfo()
    local Gamerules = GetGamerules()
    if not Gamerules then return end

    local Teams = { [kTeamReadyRoom] = {}, [kTeam1Index] = {}, [kTeam2Index] = {}, [kSpectatorIndex] = {} }
    local Rookies = 0
    for _, Player in ipairs(Shine.GetAllPlayers()) do
        local Names = Teams[Player:GetTeamNumber()]
        if Names then
            Names[#Names + 1] = Player:GetName()
            Rookies = Rookies + (Player:GetIsRookie() and 1 or 0)
        end
    end

    self:Send({
        type = "info",
        info = {
            name = Server.GetName(),
            map = Shared.GetMapName(),
            state = kGameState[Gamerules:GetGameState()],
            seconds = Gamerules:GetGameStarted() and math.floor(Shared.GetTime() - Gamerules.gameStartTime) or 0,
            players = Server.GetNumPlayersTotal(),
            slots = Server.GetMaxPlayers(),
            rookies = Rookies,
            version = Shared.GetBuildNumber(),
            marines = table.concat(Teams[kTeam1Index], "\n"),
            aliens = table.concat(Teams[kTeam2Index], "\n"),
            ready_room = table.concat(Teams[kTeamReadyRoom], "\n"),
            spectators = table.concat(Teams[kSpectatorIndex], "\n"),
            mods = table.concat(GetModNames(), "\n")
        }
    })
end

function Plugin:Send(Event)
    local Run = self.Run
    if not Run then return end

    table.insert(Run.Queue, Event)
    if #Run.Queue > MAX_QUEUED_EVENTS then
        table.remove(Run.Queue, 1)
    end

    self:Flush(Run)
end

-- One request at a time, as parallel ones can arrive out of order.
function Plugin:Flush(Run)
    if self.Run ~= Run or Run.Sending or #Run.Queue == 0 then return end

    local Batch = json.encode(Run.Queue)
    local Rejections = 0
    Run.Queue = {}
    Run.Sending = true

    local function SendNext()
        Run.Sending = false
        self:Flush(Run)
    end

    local function Try()
        if self.Run ~= Run then return end

        self:Post(Run, "/events", { events = Batch }, SEND_TIMEOUT, SendNext, function(WasRejected)
            Rejections = Rejections + (WasRejected and 1 or 0)
            if Rejections < MAX_REJECTIONS then return Try() end

            Shine:Print("[DiscordRelay] Dropped messages the relay does not accept.")
            SendNext()
        end)
    end
    Try()
end

function Plugin:PostAddChatToHistory(Message, PlayerName, SteamID, TeamNumber, TeamOnly)
    -- Admin and plugin messages have no Steam ID.
    if TeamOnly or SteamID == 0 then return end

    local ImprovedChat = GetEmojiPlugin()
    if ImprovedChat then
        -- Chat holds short emoji names like :e012:, the second result has the full ones.
        local _, FullText = ImprovedChat.ApplyEmojiFilters(Message)
        Message = FullText or Message
    end

    self:Send({ type = "chat", name = PlayerName, text = Message, steam_id = SteamID, team = TeamNumber })
end

function Plugin:EndGame(Gamerules, WinningTeam)
    -- The game calls this outside of a round too, and ignores it then.
    if Gamerules:GetGameState() ~= kGameState.Started then return end

    self:Send({
        type = "round",
        team = WinningTeam and WinningTeam:GetTeamNumber() or 0,
        text = Shared.GetMapName(),
        players = Server.GetNumPlayersTotal(),
        slots = Server.GetMaxPlayers()
    })
end

function Plugin:SendPlayerEvent(Type, Client)
    if not self.Config.SendJoinLeave or Client:GetIsVirtual() then return end

    local Player = Client:GetControllingPlayer()
    if not Player then return end

    self:Send({ type = Type, name = Player:GetName() })
end

function Plugin:ClientConfirmConnect(Client)
    -- The client sends this, so a modified one can repeat it.
    if self.JoinedClients[Client] then return end
    self.JoinedClients[Client] = true

    if Shared.GetTime() < JOIN_GRACE_TIME then return end

    self:SendPlayerEvent("join", Client)
end

function Plugin:ClientDisconnect(Client)
    self.JoinedClients[Client] = nil
    self:SendPlayerEvent("leave", Client)
end

return Plugin
