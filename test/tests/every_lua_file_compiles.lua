return {
    behavior = "No Lua file has a syntax error, also in client code that no test loads",
    run = function( h )
        h:Given( "every Lua file of the plugins" )
        local Files = {}
        Shared.GetMatchingFileNames( "lua/shine/*.lua", true, Files )

        local Count = 0
        for _, Path in ipairs( Files ) do
            -- The listing has Shine's files too.
            local File = h.Open( h.Root..Path, "rb" )
            if File then
                File:close()
                Count = Count + 1
                local Compiled, Err = loadfile( Path )
                h:Then( Path.." compiles", Compiled, "%s", Err )
            end
        end
        h:Then( "the plugins were found", Count > 20, "only %d files", Count )
    end
}
