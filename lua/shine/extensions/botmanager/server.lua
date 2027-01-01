local Plugin = ...

Plugin.HasConfig = true
Plugin.ConfigName = "BotManager.json"
Plugin.DefaultConfig =
{
	MaxBots = 12,
	CommanderBots = false,
	CommanderBotsStartDelay = 180,
	LoginCommanderBotAtLogout = false,
	AllowPlayersToReplaceComBots = true,
	BotTickRate = 6,
}
Plugin.CheckConfig = true

Plugin.ConfigMigrationSteps = {
	{
		VersionTo = "0.3",
		Apply = function( Config )
			-- 10 was the old default, the game itself has used 6 since 2020.
			if Config.BotTickRate == 10 then
				Config.BotTickRate = 6
			end
		end
	}
}

function Plugin:Initialise()
	self.Enabled = true

	self.MaxBots = self.Config.MaxBots
	self.CommanderBots = self.Config.CommanderBots

	self.StartTime = nil
	self.StartDelayDone = false

	self.BotFreeChairs = {}
	self:MarkHumanChairs()

	self:SetBotTickRate()

	-- Shine only calls OnFirstThink the first time a plugin is enabled.
	self:SetMaxBots( self.MaxBots, self.CommanderBots )

	self:CreateCommands()

	return true
end

-- Plugins load before PlayerBrain.lua, which sets these globals itself. OnFirstThink calls this again.
function Plugin:SetBotTickRate()
	if not kPlayerBrainTickrate or self.OldBrainTickrate then return end

	self.OldBrainTickrate = kPlayerBrainTickrate
	self.OldBrainTickFrametime = kPlayerBrainTickFrametime
	kPlayerBrainTickrate = self.Config.BotTickRate
	kPlayerBrainTickFrametime = 1 / kPlayerBrainTickrate
end

--Fix shine kicking bots
function Plugin:VerifyCommanderTable()
	for i = #gCommanderBots, 1, -1 do
		local bot = gCommanderBots[i]
		local status = pcall(function() return bot:GetIsPlayerCommanding() end)
		if status == false then
			bot:Disconnect()
		end
	end

	return #gCommanderBots
end

function Plugin:CheckGameStart( Gamerules )
	if Gamerules:GetGameState() > kGameState.WarmUp then return end

	-- The controller removes all bots once the teams are empty, so the next players get the full delay.
	if #gServerBots == 0 then
		self.StartDelayDone = false
	end

	local StartDelay = self.Config.CommanderBotsStartDelay or 0
	if self:VerifyCommanderTable() == 0 or self.StartDelayDone or StartDelay <= 0 then
		self.StartTime = nil
		return
	end

	self.StartTime = self.StartTime or Shared.GetTime() + StartDelay

	if Shared.GetTime() >= self.StartTime then
		self.StartTime = nil
		self.StartDelayDone = true
	end

	return self.StartTime
end

function Plugin:SetGameState( Gamerules, State )
	if State == kGameState.PreGame then
		self.StartDelayDone = true
	elseif State == kGameState.Countdown then
		self.StartDelayDone = false
	elseif State == kGameState.NotStarted then
		self.BotFreeChairs = {}
		self:UpdateCommanderFlags( Gamerules.botTeamController )
	elseif State == kGameState.Started then
		self:MarkHumanChairs()
		self:UpdateCommanderFlags( Gamerules.botTeamController )
	end
end

-- Chairs are marked when a human takes them. Leaving the team or the server skips OnCommanderLogout.
function Plugin:MarkHumanChairs()
	local Gamerules = GetGamerules and GetGamerules()
	if not Gamerules or Gamerules:GetGameState() ~= kGameState.Started then return end
	if self.Config.LoginCommanderBotAtLogout then return end

	for Team = 1, 2 do
		local Commander = Gamerules:GetTeam( Team ):GetCommander()
		if Commander and not Commander:GetIsVirtual() then
			self.BotFreeChairs[ Team ] = true
		end
	end
end

function Plugin:UpdateCommanderFlags( Controller )
	Controller.addCommander1 = self.CommanderBots and not self.BotFreeChairs[ 1 ]
	Controller.addCommander2 = self.CommanderBots and not self.BotFreeChairs[ 2 ]
end

-- Runs once a player sits in the chair.
function Plugin:OnCommanderLogin( CommandStructure, Commander )
	local Gamerules = GetGamerules()
	if Commander:GetIsVirtual() or self.Config.LoginCommanderBotAtLogout
	or Gamerules:GetGameState() ~= kGameState.Started then
		return
	end

	self.BotFreeChairs[ CommandStructure:GetTeamNumber() ] = true
	self:UpdateCommanderFlags( Gamerules.botTeamController )
end

function Plugin:OnCommanderEjected( Commander )
	if Commander:GetIsVirtual() then
		self.BotFreeChairs[ Commander:GetTeamNumber() ] = true
	end
end

function Plugin:BotManagerCommanderLogin( Gamerules, CommandStructure )
	if not self.CommanderBots or self.Config.AllowPlayersToReplaceComBots then return end

	-- NS2Gamerules:OnCommanderLogin kicks the commander bot before it decides, so stop it from running.
	if Gamerules.botTeamController:GetCommanderBot( CommandStructure:GetTeamNumber() ) then
		return false
	end
end

function Plugin:FillEmptyChairs( Gamerules )
	if not self.CommanderBots or not self.Config.LoginCommanderBotAtLogout then return end
	if Gamerules:GetGameState() >= kGameState.Team1Won then return end

	Gamerules.botTeamController:EnsureRebalanceCallback()
end

function Plugin:BotManagerCommanderLogout( Gamerules )
	self:FillEmptyChairs( Gamerules )
end

function Plugin:ClientDisconnect()
	-- The chair is only free after the player entity is gone.
	self:SimpleTimer( 1, function()
		self:FillEmptyChairs( GetGamerules() )
	end )
end

--Filter bots for voterandom
function Plugin:PreShuffleOptimiseTeams ( TeamMembers )
	for i = 1, 2 do
		for j = #TeamMembers[i], 1, -1 do
			local Player = TeamMembers[i][j]
			local Client = Player:GetClient()

			if not Client or Client:GetIsVirtual() then
				--remove the player's entry in the table
				table.remove(TeamMembers[i], j)
			end
		end
	end
end

function Plugin:OnFirstThink()
	local SetupClassHook = Shine.Hook.SetupClassHook
	SetupClassHook( "NS2Gamerules", "OnCommanderLogin", "BotManagerCommanderLogin", "ActivePre" )
	SetupClassHook( "NS2Gamerules", "OnCommanderLogout", "BotManagerCommanderLogout", "PassivePost" )

	self:SetBotTickRate()
	self:SetMaxBots(self.MaxBots, self.CommanderBots)
end

function Plugin:SetMaxBots(bots, com)
	local Gamerules = GetGamerules and GetGamerules()

	if not Gamerules or not Gamerules.SetMaxBots then return end

	-- SetMaxBots allows commander bots for both teams, so hold the update until the flags are right.
	local Controller = Gamerules.botTeamController
	Controller:RunLocked( Gamerules.SetMaxBots, Gamerules, bots, com )
	self:UpdateCommanderFlags( Controller )
	Controller:UpdateBots()
end

function Plugin:CreateCommands()
	local function MaxBots( _, Number, SaveIntoConfig )
		self:SetMaxBots( Number, self.CommanderBots )

		self.MaxBots = Number

		if SaveIntoConfig then
			self.Config.MaxBots = Number
			self:SaveConfig()
		end
	end
	local ShowNewsCommand = self:BindCommand( "sh_maxbots", "maxbots", MaxBots )
	ShowNewsCommand:AddParam{ Type = "number", Min = 0, Error = "Please specify the amount of bots you want to set.", Help = "Maximum number of bots"  }
	ShowNewsCommand:AddParam{ Type = "boolean", Default = false, Help = "true = save change", Optional = true  }
	ShowNewsCommand:Help( "Sets the maximum amount of bots currently allowed at this server." )

	local function ComBots( _, Enable, SaveIntoConfig )
		self.CommanderBots = Enable
		self.BotFreeChairs = {}
		self:SetMaxBots( self.MaxBots, Enable )

		if SaveIntoConfig then
			self.Config.CommanderBots = Enable
			self:SaveConfig()
		end
	end
	local ShowNewsCommand = self:BindCommand( "sh_enablecombots", "enablecombots", ComBots )
	ShowNewsCommand:AddParam{ Type = "boolean", Error = "Please specify if you want to enable commander bots", Help = "true = add commander bots"  }
	ShowNewsCommand:AddParam{ Type = "boolean", Default = false, Help = "true = save change", Optional = true  }
	ShowNewsCommand:Help( "Sets if teams should be filled with commander bots or not" )

end

-- Same choice as NS2Gamerules:OnCreate.
function Plugin:RestoreServerBots()
	local Gamerules = GetGamerules and GetGamerules()
	if not Gamerules or not Gamerules.SetMaxBots then return end

	if Server.IsDedicated() and Gamerules.gameInfo:GetRookieMode() then
		Gamerules:SetMaxBots( Server.GetConfigSetting( "rookie_only_bots" ) or 0, true )
		return
	end

	Gamerules:SetMaxBots( Server.IsDedicated() and Server.GetConfigSetting( "filler_bots" ) or 0, false )

	if self.CommanderBots then
		Gamerules.botTeamController:RemoveCommanderBots()
	end
end

function Plugin:Cleanup()
	self:RestoreServerBots()

	if self.OldBrainTickrate then
		kPlayerBrainTickrate = self.OldBrainTickrate
		kPlayerBrainTickFrametime = self.OldBrainTickFrametime
		self.OldBrainTickrate = nil
	end

	self.BaseClass.Cleanup( self )
	self.Enabled = false
end


