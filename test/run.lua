--[[
    Runs the tests. From the root of the repository:

        luajit test/run.lua                     every test
        luajit test/run.lua killstreak_counts   only this one
        luajit test/run.lua --spec              also prints the Given, When and Then steps

    Each line is "PASS name", "FAIL name: why", "ERROR name: why" or "WARN name: why". The exit code is 0
    when every test passed, 1 when one failed and 2 when one could not run.

    A test is a file in test/tests that returns { behavior = "<one sentence>", run = function( h ) ... end }, where h
    is the harness in harness.lua. report_only = true turns a FAIL into a WARN, for a known bug that is still open.
    Each test gets its own process, so nothing one of them does reaches the next.
]]

-- These bring their own stand-ins instead of the harness and run as they are. FindTests expects botmanager first.
local SUITES = { "botmanager", "playerinfohub", "readyroomqueue", "userreport", "vacplus" }

local EXIT_CODES = { PASS = 0, WARN = 0, FAIL = 1, ERROR = 2 }
local TEST_FIELDS = { behavior = "string", refs = "string", report_only = "boolean", run = "function" }

local OnWindows = package.config:sub( 1, 1 ) == "\\"

-- Returns whether the command succeeded and what it printed.
local function Execute( Command )
    Command = Command.." 2>&1 && echo EXIT-OK"
    -- cmd.exe takes the first and the last quote away.
    local Pipe = io.popen( OnWindows and '"'..Command..'"' or Command )
    local Output = Pipe:read( "*a" ):gsub( "\r", "" )
    Pipe:close()

    local Printed, Count = Output:gsub( "EXIT%-OK%s*$", "" )
    return Count == 1, ( Printed:gsub( "%s+$", "" ) )
end

local function LuaCommand( Arguments )
    return string.format( '"%s" %s', arg[ -1 ], Arguments )
end

local function FindTests()
    local Names = {}
    local Listing = io.popen( OnWindows and "dir /b test\\tests" or "ls test/tests" )
    for File in Listing:lines() do
        Names[ #Names + 1 ] = File:match( "^(.+)%.lua%s*$" )
    end
    Listing:close()
    assert( #Names > 0, "no tests found, run this from the root of the repository" )

    for i = 1, #SUITES do Names[ #Names + 1 ] = SUITES[ i ] end
    if not dofile( "test/paths.lua" ).NS2 then
        table.remove( Names, #Names - #SUITES + 1 )
        print( "botmanager is left out, it needs the game Lua. Set NS2 to a checkout of it.\n" )
    end
    table.sort( Names )
    return Names
end

-- Runs in the process of the test. Prints the steps, why it did not pass, and the result last.
local function RunTest( Name )
    local Chunk, Err = loadfile( "test/tests/"..Name..".lua" )
    if not Chunk then
        print( Err.."\nERROR" )
        return
    end

    local Test = Chunk()
    for Field, Value in pairs( Test ) do
        assert( type( Value ) == TEST_FIELDS[ Field ], "a test has no field "..Field.." of this type" )
    end
    assert( Test.behavior and Test.run, "a test needs behavior and run" )

    local Harness = dofile( "test/harness.lua" )
    local Passed, Problem = xpcall( function() Test.run( Harness ) end, function( Err )
        return Harness.IsFailure( Err ) and Err or debug.traceback( tostring( Err ), 2 )
    end )

    local Result = "PASS"
    -- An error inside Shine or a plugin counts more than what it led to.
    if Harness.Errors[ 1 ] then
        Result, Problem = "ERROR", Harness.Errors[ 1 ]
    elseif Passed and Harness.Checks == 0 then
        Result, Problem = "ERROR", "the test checked nothing"
    elseif not Passed and Harness.IsFailure( Problem ) then
        Result, Problem = Test.report_only and "WARN" or "FAIL", Problem.Message
    elseif not Passed then
        Result = "ERROR"
    elseif Test.report_only then
        Result, Problem = "FAIL", "the bug is gone, take report_only out of the test"
    end

    print( Test.behavior )
    for i = 1, #Harness.Steps do print( Harness.Steps[ i ] ) end
    if Problem then print( "\n"..Problem ) end
    print( Result )
end

if arg[ 1 ] == "--one" then
    RunTest( arg[ 2 ] )
    return
end

local IsSuite = {}
for i = 1, #SUITES do IsSuite[ SUITES[ i ] ] = true end

local Spec, Names = false, {}
for i = 1, #arg do
    if arg[ i ] == "--spec" then Spec = true else Names[ #Names + 1 ] = arg[ i ] end
end
if #Names == 0 then Names = FindTests() end

local OnGitHub = os.getenv( "GITHUB_ACTIONS" ) == "true"
local Counts = { PASS = 0, FAIL = 0, ERROR = 0, WARN = 0 }
local ExitCode = 0

for _, Name in ipairs( Names ) do
    local Result, Output
    if IsSuite[ Name ] then
        local Succeeded
        Succeeded, Output = Execute( LuaCommand( "test/"..Name.."/run.lua" ) )
        Result = Succeeded and "PASS" or "FAIL"
    else
        local _, Printed = Execute( LuaCommand( "test/run.lua --one "..Name ) )
        Output, Result = Printed:match( "^(.*)\n(%u+)$" )
        if not EXIT_CODES[ Result ] then Output, Result = Printed, "ERROR" end
    end

    Counts[ Result ] = Counts[ Result ] + 1
    ExitCode = math.max( ExitCode, EXIT_CODES[ Result ] )

    print( Result.." "..Name )
    if Spec or Result ~= "PASS" then
        print( ( "    "..Output:gsub( "\n", "\n    " ) ) )
    end
    if OnGitHub and Result ~= "PASS" then
        local Text = ( Output:gsub( "%%", "%%25" ):gsub( "\n", "%%0A" ) )
        print( string.format( "::%s title=%s %s::%s", Result == "WARN" and "warning" or "error", Result, Name, Text ) )
    end
    io.stdout:flush()
end

print( string.format( "\n%d tests: %d passed, %d failed, %d could not run, %d only warn",
    #Names, Counts.PASS, Counts.FAIL, Counts.ERROR, Counts.WARN ) )
os.exit( ExitCode )
