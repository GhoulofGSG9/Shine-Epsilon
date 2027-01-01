local function Placeholders( Phrase )
    local Names = {}
    for Name in Phrase:gmatch( "{([%w_]+)" ) do Names[ Name ] = true end
    return Names
end

return {
    behavior = "Every phrase a plugin shows exists in English, and translations only use phrases and values English has",
    run = function( h )
        local function ReadPhrases( Plugin, Language )
            local File = h.Open( h.Root.."locale/shine/extensions/"..Plugin.."/"..Language..".json", "rb" )
            if not File then return end
            local Phrases, _, Err = json.decode( File:read( "*a" ) )
            File:close()
            h:Then( Plugin.."/"..Language..".json is valid", type( Phrases ) == "table", "%s", Err )
            return Phrases
        end

        h:Given( "the code and the language files of each plugin" )
        local Files, Checked = {}, 0
        Shared.GetMatchingFileNames( "lua/shine/extensions/*.lua", true, Files )
        for _, Path in ipairs( Files ) do
            local Plugin = Path:match( "extensions/([%w_]+)" )
            local English = ReadPhrases( Plugin, "enGB" ) or {}

            local File = io.open( Path, "rb" )
            local Code = File:read( "*a" )
            File:close()
            for _, Call in ipairs{ "Phrase", "Translated" } do
                for Start in Code:gmatch( Call.."%w*()%(" ) do
                    for Key, Next in Code:match( "^%b()", Start ):gmatch( "\"(%u[%u%d_]+)\"(%.?)" ) do
                        -- "REASON_"..Reason is only the start of a key.
                        if Next == "" then
                            Checked = Checked + 1
                            h:Then( Path.." finds "..Key, English[ Key ], "enGB.json does not have it" )
                        end
                    end
                end
            end

            -- Keys also go through variables. The reasons of userreport get a prefix there.
            for Key, Next in Code:gmatch( "\"(%u[%u%d]*_[%u%d_]+)\"(%.?)" ) do
                if next( English ) and Next == "" then
                    h:Then( Path.." finds "..Key, English[ Key ] or English[ "REASON_"..Key ], "enGB.json does not have it" )
                end
            end
        end
        h:Then( "phrases were found", Checked > 20, "only %d", Checked )

        for _, Plugin in ipairs{ "readyroomqueue", "userreport" } do
            local English = ReadPhrases( Plugin, "enGB" )
            for _, Language in ipairs{ "deDE", "esES", "frFR", "itIT", "nlNL", "plPL", "ruRU" } do
                for Key, Phrase in pairs( ReadPhrases( Plugin, Language ) or {} ) do
                    local Name = Language.." "..Key
                    h:Then( Name.." is still in use", English[ Key ], "enGB.json does not have it" )
                    local Known = Placeholders( English[ Key ] )
                    for Value in pairs( Placeholders( Phrase ) ) do
                        h:Then( Name.." gets a value for "..Value, Known[ Value ], "the English phrase does not use it" )
                    end
                end
            end
        end
    end
}
