# Testing

| Test | Command, from the root of this repository | When |
| --- | --- | --- |
| Lua tests, about 5 seconds, no game needed | `luajit test/run.lua [NAME ...]` | Before every merge |
| Every plugin on a real server, about 25 seconds, Windows | `test\engine\run.ps1 -Server <server.exe>` | Before a release, and after a new build of the game |

GitHub runs the Lua tests for every pull request.

## Setup

- LuaJIT: `winget install DEVCOM.LuaJIT`, or `apt install luajit lua-dkjson`.
- A checkout of [Shine](https://github.com/Person8880/Shine) next to this repository, or its folder in `SHINE`.
- On Windows a checkout of the game Lua (`ns2`) next to this repository, or its folder in `NS2`. The Lua tests take `dkjson.lua` from it, and the bot controller for `botmanager`. The engine test needs all of it.

## Lua tests

Each test starts the real Shine and the real plugin. Only the engine and the game are replaced, in `fake_engine.lua` and `fake_game.lua`.

- `PASS`: the plugin does what the test says.
- `FAIL`: the plugin is wrong.
- `ERROR`: the test could not run, or a plugin threw an error. If a name is missing in the stand-in, add it there, with the parameters the game has.
- `WARN`: a known bug, see `report_only`. It does not fail the run.

`--spec` prints the steps of every test. The exit code is 0 when all is well, 1 after a `FAIL` and 2 after an `ERROR`.

Three tests look at all plugins at once: `every_lua_file_compiles`, `every_plugin_runs` and `shine_has_what_plugins_use`. New plugins are included without further work.

`botmanager`, `playerinfohub`, `readyroomqueue`, `userreport` and `vacplus` are suites with stand-ins of their own. The runner starts them too, and calls it a `FAIL` if they could not run. `botmanager` is left out where there is no game Lua, such as on GitHub.

### Add a test

Put a file into `test/tests`. Its name is the name of the test.

```lua
return {
    behavior = "The password is reset when nobody is left on the server",
    run = function( h )
        h:Given( "a server with a password for a match" )
        h:StartServer{ passwordreset = { MinPlayer = 1, ResetTime = 10, DefaultPassword = "open" } }
        h.Engine.Password = "match"

        h:When( "the last player leaves and 10 minutes go by" )
        h.Engine.Disconnect( h.Engine.Connect() )
        h:Advance( 10 * 60 )
        h:Then( "the password is the default one", h.Engine.Password == "open", "it is %s", h.Engine.Password )
    end
}
```

- State the behavior in one sentence that a server admin understands.
- A bug fix comes with a test that fails before the fix. `EPSILON=<folder>` runs the tests against other plugin code, such as a checkout from before the fix.
- Break the plugin on purpose once. The test must turn red.
- What a stand-in returns must be what the game returns. Look it up in the game Lua, not in the plugin.
- `report_only = true` marks a test for a bug that is not fixed yet. Once the bug is fixed the test fails until you remove that line.

### Update Shine

GitHub tests against the commit of Shine in `.github/workflows/tests.yml`. Run the tests with a current checkout of Shine, then change the commit there. If a test fails because Shine changed, change the plugin and not Shine.

## Engine test

`test\engine\run.ps1` starts a hidden dedicated server with Shine, all plugins and a small test mod. It plays a short round with each plugin and looks for errors. It also checks a few things that need a real map. It sends no web requests and does not touch the configs of your server.

- `-Server` has to fit the Lua in `-Game`, which is `..\ns2` if you leave it out. A server that is too old stops the test with script errors.
- `-Game` needs a `directories.txt` that points to the installed game.
- It does not start while another server runs.

## Not covered

- What players see: menus, HUD and the scoreboard. Test those in the game.
- Whether the game still has the functions the plugins hook. The Lua tests check that against the stand-in only. The engine test and the contract `shineepsilon.lua` in the game's own tests check the real game.
- Answers of real web services.
