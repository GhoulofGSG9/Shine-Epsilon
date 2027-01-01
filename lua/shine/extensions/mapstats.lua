local Plugin = Shine.Plugin( ... )

Plugin.Version = "1.0"
Plugin.HasConfig = true

Plugin.ConfigName = "Mapstats.json"
Plugin.DefaultConfig = {
	Ignore = {}
}
Plugin.CheckConfig = true

function Plugin:Initialise()
	self.Enabled = true
	local mapname = Shared.GetMapName()

	if self.Config.Ignore[mapname] then
		return false, "The mapstats plugin was set to ignore the current map"
	end

	self.Logpath = string.format("config://shine/logs/mapstats/%s.txt", mapname)
	return true
end

function Plugin:EndGame( Gamerules, WinningTeam )
	local Log = Shine.ReadFile(self.Logpath) or "Date Roundtime Winner AlienSkill MarineSkill"
	local PlayerRanking = Gamerules.playerRanking

	local Entry = table.concat({
		Shine.GetDate(),
		string.DigitalTime(Shared.GetTime() - Gamerules.gameStartTime),
		WinningTeam and Shine:GetTeamName(WinningTeam:GetTeamNumber(), true) or "Draw",
		string.format("%.0f", PlayerRanking:GetAveragePlayerSkill(kTeam2Index)),
		string.format("%.0f", PlayerRanking:GetAveragePlayerSkill(kTeam1Index)),
	}, " ")

	Log = table.concat({Log, Entry}, "\r\n")
	Shine.WriteFile(self.Logpath, Log)
end

return Plugin

