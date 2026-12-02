// Syntax-checks every Lua file, then runs the Lua tests with fengari (Lua 5.3; FiveM runs 5.4, so avoid
// <const>/<close> and CfxLua-only syntax):
//   tests/server.test.lua  the server logic against a mocked yecoyz_core, oxmysql and FiveM natives
//   tests/qbox.test.lua    the same on Qbox, against a fake qbx_core with its own job list
// node tests/run.cjs [path to a folder with node_modules/fengari]
const path = require('path'), fs = require('fs'), os = require('os');
const base = process.argv[2] || path.join(os.homedir(), '.cache/luarun');
const { lua, lauxlib, lualib, to_luastring } = require(path.join(base, 'node_modules/fengari'));
const root = path.join(__dirname, '..');

const walk = d => !fs.existsSync(path.join(root, d)) ? [] : fs.readdirSync(path.join(root, d), { withFileTypes: true })
  .flatMap(e => e.isDirectory() ? walk(`${d}/${e.name}`) : e.name.endsWith('.lua') ? [`${d}/${e.name}`] : []);
const files = ['fxmanifest.lua', 'config.lua', ...['shared', 'open', 'server', 'client'].flatMap(walk)];
const source = f => fs.readFileSync(path.join(root, f), 'utf8');

let failed = 0;
for (const f of files) {
  const L = lauxlib.luaL_newstate();
  if (lauxlib.luaL_loadbuffer(L, to_luastring(source(f)), null, to_luastring('@' + f)) !== lua.LUA_OK) {
    failed++; console.log('FAIL', lua.lua_tojsstring(L, -1));
  } else console.log('ok  ', f);
}

function run(test) {
  console.log(`\n${test}`);
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  if (lauxlib.luaL_loadbuffer(L, to_luastring(source(test)), null, to_luastring('@' + test)) !== lua.LUA_OK) {
    console.log('FAIL', lua.lua_tojsstring(L, -1)); return 1;
  }
  lua.lua_newtable(L);
  for (const f of files) {
    lua.lua_pushstring(L, to_luastring(source(f)));
    lua.lua_setfield(L, -2, to_luastring(f));
  }
  if (lua.lua_pcall(L, 1, 1, 0) !== lua.LUA_OK) { console.log('FAIL', lua.lua_tojsstring(L, -1)); return 1; }
  return lua.lua_tointeger(L, -1);
}

// Every server call the web page makes by name must be on the NUI whitelist in client/nui.lua, or it is refused in
// game (the browser mock doesn't go through the whitelist).
{
  const nui = source('client/nui.lua');
  const list = which => new Set([...(nui.match(new RegExp(`local ${which} = \\{([^}]*)\\}`)) || [, ''])[1].matchAll(/(\w+) = true/g)].map(m => m[1]));
  const player = list('PLAYER_CALLS'), admin = list('ADMIN_CALLS');
  const web = d => fs.readdirSync(path.join(root, d), { withFileTypes: true })
    .flatMap(e => e.isDirectory() ? (e.name === 'ui' ? [] : web(`${d}/${e.name}`)) : /\.tsx?$/.test(e.name) && e.name !== 'mock.ts' ? [`${d}/${e.name}`] : []);
  const names = new Set(web('web/src').flatMap(f => [...source(f).matchAll(/\bcall(?:<[^>]*>)?\(\s*'([\w:]+)'/g)].map(m => m[1])));
  console.log('\nNUI whitelist');
  for (const n of names) {
    const a = n.match(/^admin:(\w+)$/);
    if (a ? admin.has(a[1]) : player.has(n)) continue;
    failed++; console.log('FAIL', `'${n}' is called from web/src but missing from the whitelist in client/nui.lua`);
  }
  console.log(`ok   ${names.size} call names`);
}

// Every built UI file must be in the manifest's files list, or the client never gets it (the browser preview reads
// it from disk, so a missing one only shows in game).
{
  const block = (source('fxmanifest.lua').match(/\nfiles \{([^}]*)\}/) || [, ''])[1];
  const globs = [...block.matchAll(/'([^']+)'/g)].map(m => new RegExp('^' + m[1]
    .replace(/[.+^${}()|[\]\\]/g, '\\$&').replace(/\*\*\//g, '\u0000').replace(/\*/g, '[^/]*').replace(/\u0000/g, '(?:.*/)?') + '$'));
  const dist = d => !fs.existsSync(path.join(root, d)) ? [] : fs.readdirSync(path.join(root, d), { withFileTypes: true })
    .flatMap(e => e.isDirectory() ? dist(`${d}/${e.name}`) : [`${d}/${e.name}`]);
  const built = dist('web/dist');
  console.log('\nfxmanifest files');
  for (const f of built) {
    if (globs.some(g => g.test(f))) continue;
    failed++; console.log('FAIL', `${f} is not in the files list in fxmanifest.lua`);
  }
  console.log(`ok   ${built.length} built files`);
}

failed += run('tests/server.test.lua');
failed += run('tests/qbox.test.lua');

console.log(failed ? `\n${failed} failure(s)` : '\nall passed');
process.exit(failed ? 1 : 0);
