return {
    behavior = "A player gets the flag of their country, and the neutral one if the game has no badge for it",
    run = function( h )
        h:Given( "a game that has badges for Sweden and for unknown countries" )
        local Given = {}
        function GiveBadge( ID, Badge )
            if Badge ~= "SE" and Badge ~= "UNO" then return false end
            Given[ ID ] = Badge
            return true
        end
        function SetFormalBadgeName() end
        h:StartServer{ epsilonbadges = { SteamBadges = false } }

        local function JoinFrom( Answer )
            local Client = h.Engine.Connect()
            h:Advance( 1 )
            local Request = table.remove( h.Engine.Requests )
            h:Then( "the address of the player is looked up", Request and Request.URL:find( "203.0.113.7", 1, true ) )
            Request.Reply( json.encode( Answer ) )
            return Given[ Client:GetUserId() ]
        end

        h:When( "a player from Sweden joins" )
        local Badge = JoinFrom{ status = "success", countryCode = "SE", country = "Sweden" }
        h:Then( "they get the flag of Sweden", Badge == "SE", "they get %s", Badge )

        h:When( "a player from a country without a badge joins" )
        Badge = JoinFrom{ status = "success", countryCode = "AQ", country = "Antarctica" }
        h:Then( "they get the neutral one", Badge == "UNO", "they get %s", Badge )
    end
}
