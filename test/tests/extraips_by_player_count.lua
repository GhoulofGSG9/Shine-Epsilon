return {
    behavior = "The marines get one more infantry portal for each player count in the config",
    run = function( h )
        h:Given( "extra portals at 3 and at 5 players" )
        h:StartServer{ extraips = { MinPlayers = { 3, 5 } } }
        local Marines = GetGamerules():GetTeam1()
        local function StartRound()
            Marines:SpawnInitialStructures( GetEntities( "TechPoint" )[ 1 ] )
            return Marines.spawnedInfantryPortal
        end

        for Players, Expected in ipairs{ 1, 1, 2, 2, 3 } do
            h.Engine.Connect()
            h:When( "a round starts with "..Players.." players" )
            local Portals = StartRound()
            h:Then( "the marines have "..Expected, Portals == Expected, "they have %d", Portals )
        end
    end
}
