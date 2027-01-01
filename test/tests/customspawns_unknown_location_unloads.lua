return {
    behavior = "A config that names a place the map does not have turns the plugin off and says why",
    run = function( h )
        h:Given( "a map config with a typo in a name" )
        h.Engine.Files[ "config://shine/plugins/customspawns/ns2_test.json" ] = json.encode{
            { name = "Hubb", team = "marines", enemyspawns = { "Cargo" } }
        }
        h:StartServer{ customspawns = { Maps = { ns2_test = true } } }

        h:When( "a round starts" )
        GetGamerules():ResetGame()
        h:Then( "the log names the place", h:GetLog():find( "Hubb in the given mapconfig is not a valid spawn", 1, true ) )
        h:Then( "the plugin is off", not Shine:IsExtensionEnabled( "customspawns" ) )
    end
}
