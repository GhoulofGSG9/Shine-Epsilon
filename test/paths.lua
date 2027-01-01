-- Where the tests find the plugins, upstream Shine and a JSON library. SHINE and NS2 in the environment
-- win over the folders next to this repository, which may be a worktree in .claude/worktrees.
-- EPSILON points the tests at other plugin code, such as a checkout from before a fix.

local function Exists( Path )
    local File = io.open( Path, "rb" )
    if File then File:close() end
    return File ~= nil
end

local function Find( Variable, Name, Probe )
    local Given = os.getenv( Variable )
    for _, Folder in ipairs( Given and { Given } or { "../"..Name, "../../../../"..Name } ) do
        if Exists( Folder.."/"..Probe ) then return ( Folder:gsub( "\\", "/" ) ) end
    end
end

local Shine = Find( "SHINE", "Shine", "lua/shine/startup.lua" )
if not Shine then
    error( "No checkout of Shine found. Put it next to this repository or set SHINE to its folder.", 0 )
end

local NS2 = Find( "NS2", "ns2", "core/lua/dkjson.lua" )

return {
    Plugins = os.getenv( "EPSILON" ) or ".",
    Shine = Shine,
    NS2 = NS2,
    LoadJSON = function()
        if NS2 then return assert( loadfile( NS2.."/core/lua/dkjson.lua" ) )() end
        local Found, JSON = pcall( require, "dkjson" )
        if not Found then
            error( "No dkjson found. Install lua-dkjson or set NS2 to a checkout of the game Lua.", 0 )
        end
        return JSON
    end
}
