-- Names Shine no longer has, where the plugins get along with nil.
local GONE = { IsNS2Combat = true }

-- Compares text, so it also covers client code and rare branches that no test runs.
local function ReadAll( h, Root )
    local Files, Sources = {}, {}
    Shared.GetMatchingFileNames( "lua/shine/*.lua", true, Files )
    for _, Path in ipairs( Files ) do
        local File = h.Open( Root..Path, "rb" )
        if File then
            Sources[ #Sources + 1 ] = { Path = Path, Text = "\n"..File:read( "*a" ):gsub( "%-%-%[%[.-%]%]", "" ):gsub( "%-%-[^\n]*", "" ) }
            File:close()
        end
    end
    return Sources
end

-- Adds the names a file gives to Shine ( Shine.Name ) and to any object ( Object.Name, Object:Name ).
local function AddDefinitions( Sources, OfShine, OfAny )
    for _, Source in ipairs( Sources ) do
        for Owner, Name in Source.Text:gmatch( "([%w_]+)[.:]([%w_]+)%s*=[^=]" ) do
            OfAny[ Name ] = true
            if Owner == "Shine" or Owner == "self" then OfShine[ Name ] = true end
        end
        for Owner, Name in Source.Text:gmatch( "function%s+([%w_.]+)[.:]([%w_]+)" ) do
            OfAny[ Name ] = true
            if Owner == "Shine" then OfShine[ Name ] = true end
        end
    end
end

return {
    behavior = "Shine still has every function and table the plugins take from it, on the server and on the client",
    run = function( h )
        h.Engine.StockPlugins.voterandom = true
        h:Given( "the code of the plugins and of Shine" )
        local Plugins, Upstream = ReadAll( h, h.Root ), ReadAll( h, h.ShineRoot )
        local OfShine, OfAny = {}, {}
        AddDefinitions( Plugins, OfShine, OfAny )
        AddDefinitions( Upstream, OfShine, OfAny )

        local Missing, Count = {}, 0
        local function Check( Name, Known, Use, Path )
            Count = Count + 1
            if not Known[ Name ] and not GONE[ Name ] then Missing[ #Missing + 1 ] = Use..Name.." in "..Path end
        end
        for _, Source in ipairs( Plugins ) do
            for Name in Source.Text:gmatch( "%f[%w_]Shine[.:]([%w_]+)" ) do
                Check( Name, OfShine, "Shine.", Source.Path )
            end
            for Name in Source.Text:gmatch( "%f[%w_]self:([%w_]+)" ) do
                Check( Name, OfAny, "self:", Source.Path )
            end
        end

        h:Then( "uses of Shine were found", Count > 200, "only %d", Count )
        h:Then( "Shine or the plugins define all of them", #Missing == 0, "nothing defines\n%s", table.concat( Missing, "\n" ) )
    end
}
