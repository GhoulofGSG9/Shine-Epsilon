return {
    behavior = "In warm-up all is free, except for what the config of pregameplus does not allow",
    run = function( h )
        local Node = h.Engine.NewObject( TechNode, { techId = kTechId.Weapons2 } )
        local Chief = h.Engine.NewObject( Commander, {} )
        local function Price( Id ) return LookupTechData( Id, kTechDataCostKey, 0 ) end
        local function ExoPrice() return ( select( 3, ModularExo_GetIsConfigValid( {} ) ) ) end

        h:Given( "a server that allows no mines, onos, exos and commanding, and weapon level 1" )
        h:StartServer{ pregameplus = { AllowMines = false, AllowOnosExo = false, AllowCommanding = false, PregameWeaponLevel = 1 } }
        h:Then( "before warm-up the prices are those of the game", Price( kTechId.LayMines ) == 30 and ExoPrice() == 50 )

        h:When( "warm-up starts" )
        GetGamerules():SetGameState( kGameState.WarmUp )
        h:Then( "nobody can pay for mines", Price( kTechId.LayMines ) == 999, "they cost %s", Price( kTechId.LayMines ) )
        h:Then( "nor for an onos", Price( kTechId.Onos ) == 999, "it costs %s", Price( kTechId.Onos ) )
        h:Then( "nor for an exo", ExoPrice() == 999, "it costs %s", ExoPrice() )
        h:Then( "the rest is free", Price( kTechId.Welder ) == 0, "a welder costs %s", Price( kTechId.Welder ) )
        h:Then( "weapon level 2 is not there", not Node:GetHasTech() and not Node:GetResearched() )
        h:Then( "commanders can not act", not Chief:GetGameStarted() )

        h:When( "an admin allows all of it" )
        local Allowed = Shine.Plugins.pregameplus.dt
        Allowed.AllowMines, Allowed.AllowOnosExo, Allowed.AllowCommanding, Allowed.WeaponLevel = true, true, true, 3
        h:Then( "all is free", Price( kTechId.LayMines ) == 0 and Price( kTechId.Onos ) == 0 and ExoPrice() == 0 )
        h:Then( "weapon level 2 is there and commanders can act", Node:GetHasTech() and Chief:GetGameStarted() )

        h:When( "the round starts" )
        GetGamerules():SetGameState( kGameState.Started )
        h:Then( "the prices are those of the game", Price( kTechId.LayMines ) == 30 and ExoPrice() == 50 )
    end
}
