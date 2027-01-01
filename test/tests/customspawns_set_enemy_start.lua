local SPAWNS = {
    { name = "Hub", team = "marines", enemyspawns = { "Cargo" } },
    { name = "Cargo", team = "aliens", enemyspawns = { "Hub" } }
}

return {
    behavior = "The aliens start where the config pairs them with the marine start",
    run = function( h )
        h:Given( "a map whose config only allows Hub against Cargo" )
        h.Engine.Files[ "config://shine/plugins/customspawns/ns2_test.json" ] = json.encode( SPAWNS )
        h:StartServer{ customspawns = { Maps = { ns2_test = true } } }

        h:When( "a round starts and the game picks the starts" )
        GetGamerules():ResetGame()
        local Marines = GetGamerules():ChooseTechPoint( GetEntities( "TechPoint" ), kTeam1Index )
        local Aliens = GetGamerules():ChooseTechPoint( GetEntities( "TechPoint" ), kTeam2Index )

        h:Then( "the marines start in Hub", Marines:GetLocationName() == "Hub", "they start in %s", Marines:GetLocationName() )
        h:Then( "the aliens start in Cargo", Aliens:GetLocationName() == "Cargo", "they start in %s", Aliens:GetLocationName() )

        local Allowed = {}
        for _, TechPoint in ipairs( GetEntities( "TechPoint" ) ) do
            Allowed[ TechPoint:GetLocationName() ] = TechPoint:GetTeamNumberAllowed()
        end
        h:Then( "only these two are open, each for its team",
            Allowed.Hub == 1 and Allowed.Cargo == 2 and Allowed.Nest == 3 and Allowed.Vault == 3 )
    end
}
