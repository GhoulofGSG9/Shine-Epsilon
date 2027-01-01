return {
    behavior = "In warm-up each team gets extra buildings that can not be hurt or moved, and they go when the round starts",
    run = function( h )
        h:Given( "a server with pregameplus and a building a player placed" )
        h:StartServer{ pregameplus = {} }
        local Rules = GetGamerules()

        h:When( "warm-up starts" )
        Rules:SetGameState( kGameState.WarmUp )
        local Crag, Mac = GetEntities( "Crag" )[ 1 ], GetEntities( "MAC" )[ 1 ]
        h:Then( "the aliens have crags and the marines a MAC",
            Crag and Crag:GetTeamNumber() == kTeam2Index and Mac and Mac:GetTeamNumber() == kTeam1Index )
        h:Then( "they stay where they are", Crag:GetMaxSpeed() == 0 and Mac:GetMoveSpeed() == 0
            and TeleportMixin.GetCanTeleport( GetEntities( "Shift" )[ 1 ] ) == false )

        local Placed = CreateEntity( "crag", Vector(), kTeam2Index )
        h:Then( "buildings of players can be hurt", CanEntityDoDamageTo( nil, Placed ) == true )
        h:Then( "the extra ones can not", CanEntityDoDamageTo( nil, Crag ) ~= true )

        h:When( "the round starts" )
        Rules:SetGameState( kGameState.Started )
        h:Then( "the extra buildings are gone", #GetEntities( "MAC" ) == 0 and #GetEntities( "Crag" ) == 1,
            "%d MACs and %d crags", #GetEntities( "MAC" ), #GetEntities( "Crag" ) )
    end
}
