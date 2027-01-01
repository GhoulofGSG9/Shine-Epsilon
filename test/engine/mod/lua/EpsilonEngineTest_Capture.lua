-- Loads before Shine (see Priority in the entry file), so Shine and the plugins get these functions.

if not Server then return end

EpsilonEngineTest = { Problems = {} }

-- Shine catches errors in plugins and only logs them.
local Message = Shared.Message
function Shared.Message( Text, ... )
    if Text:find( "%a+ error: " ) or Text:find( "Attempted to hook", 1, true ) then
        table.insert( EpsilonEngineTest.Problems, Text:match( "[^\n]+" ) )
    end
    return Message( Text, ... )
end

-- The plugins must not talk to real web services from a test.
function Shared.SendHTTPRequest() end
