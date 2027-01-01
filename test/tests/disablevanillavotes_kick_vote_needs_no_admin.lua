return {
    behavior = "Players can start a kick vote only while no admin is online",
    run = function( h )
        h:Given( "a server with disablevanillavotes" )
        h:StartServer( { disablevanillavotes = {} }, { 42 } )
        local Voter = h.Engine.Connect()
        h.Engine.Receive( Voter, "Shine_ClientConfirmConnect", {} )

        h:When( "a player starts a kick vote without an admin online" )
        StartVote( "VoteKickPlayer", Voter, {} )
        h:Then( "the vote starts", h.Engine.Vote == "VoteKickPlayer" )

        h:When( "an admin is online" )
        h.Engine.Vote = nil
        local Admin = h.Engine.Connect{ SteamID = 42 }
        h.Engine.Receive( Admin, "Shine_ClientConfirmConnect", {} )
        StartVote( "VoteKickPlayer", Voter, {} )
        h:Then( "no vote starts", h.Engine.Vote == nil )
        h:Then( "the player is told whom to ask", h:WasTold( Voter, "contact a server operator" ) )

        h:When( "the admin leaves" )
        h.Engine.Disconnect( Admin )
        StartVote( "VoteKickPlayer", Voter, {} )
        h:Then( "the vote starts again", h.Engine.Vote == "VoteKickPlayer" )
    end
}
