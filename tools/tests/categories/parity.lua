-- La ruta que exportas (Export.lua) sale igual en la web (export-route-parity). Para cada
-- profesión y varias situaciones de un personaje de verdad (1-300 desde cero, 150 con Oficial,
-- lo de tus bolsas, un personaje con recetas, los iconos de la ruta, AH neutral, reputación,
-- misiones hechas y Minería), se calcula la ruta como la página de la profesión, se exporta
-- con Export.Encode y se rehace como la web: el código decodificado, el contexto y las
-- opciones que arma la web (CraftersJournal-Services, server/src/routes/routes.tsx,
-- sharedInputs) y el motor de tools/engine. Pasos, rangos, recetas, de dónde se aprenden,
-- fabricaciones, compra y totales tienen que salir idénticos al cobre.
--
-- Cada caso guarda en la instantánea (tools/tests/snapshots/parity.json) su código y la ruta
-- del addon: `npm run engine:sync` la copia al servidor, y su prueba
-- (test/route-parity.test.ts) la rehace con la web de verdad (decodeRoute, sharedInputs y el
-- motor en Lua para Node). Si la ruta cambia a propósito: --update-snapshots y engine:sync.

local function Read(path)
  local f = io.open(ADDON_DIR .. "/" .. path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end
local Engine = assert(loadstring(Read("tools/engine/load.lua"), "=tools/engine/load.lua"))()

-- El código como lo lee la web (server/src/engine/share.ts, decodeRoute)
local function Decode(code)
  local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
  local body = code:sub(#ES.RouteExport.PREFIX + 1)
  local bits, out = {}, {}
  for i = 1, #body do
    local v = B64:find(body:sub(i, i), 1, true) - 1
    for k = 5, 0, -1 do bits[#bits + 1] = math.floor(v / 2 ^ k) % 2 end
  end
  for i = 1, #bits - 7, 8 do
    local n = 0
    for k = 0, 7 do n = n * 2 + bits[i + k] end
    out[#out + 1] = string.char(n)
  end
  local f = {}
  for part in (table.concat(out) .. "|"):gmatch("([^|]*)|") do f[#f + 1] = part end
  local r = { prof = f[1], from = tonumber(f[2]), to = tonumber(f[3]), faction = f[4] == "H" and "Horde" or "Alliance",
    class = f[5] ~= "" and f[5] or nil, choice = {}, via = {}, known = {}, bags = {}, have = {}, prices = {},
    at = tonumber(f[10]), scanAt = tonumber(f[13]), cap = tonumber(f[16]), flags = f[17] or "",
    standing = {}, quests = {}, unlocked = {}, nfields = #f }
  for id, a, b in f[8]:gmatch("(%d+):(%d+)%-(%d+)") do
    for l = tonumber(a), tonumber(b) do r.choice[l] = tonumber(id) end
  end
  for id, w in (f[9] or ""):gmatch("(%d+):([cb])") do r.via[tonumber(id)] = w == "c" and "craft" or "buy" end
  for id in (f[11] or ""):gmatch("%d+") do r.known[tonumber(id)] = true end
  for id, n in (f[12] or ""):gmatch("(%d+):(%d+)") do r.bags[tonumber(id)] = tonumber(n) end
  for id, n in (f[15] or ""):gmatch("(%d+):(%d+)") do r.have[tonumber(id)] = tonumber(n) end
  for id, min, med, qty, lad in (f[14] or ""):gmatch("(%d+):(%d+):(%d*):(%d*):([%d_]*)") do
    local ladder = {}
    for n in lad:gmatch("%d+") do ladder[#ladder + 1] = tonumber(n) end
    r.prices[tonumber(id)] = { minUnit = tonumber(min), median = tonumber(med), quantity = tonumber(qty),
      ladder = #ladder > 0 and ladder or nil }
  end
  for id, n in (f[18] or ""):gmatch("(%d+):(%d+)") do r.standing[tonumber(id)] = tonumber(n) end
  for u, id in (f[19] or ""):gmatch("(u?)(%d+)") do
    if u == "u" then r.unlocked[tonumber(id)] = true else r.quests[tonumber(id)] = true end
  end
  return r
end

-- La ruta como la rehace la web (routes.tsx, sharedInputs): nivel 60, la hora de quien la
-- mira (días después), los precios del código y lo que dice del personaje
local FLAGS = { q = "noQuests", l = "noLimited", v = "noVendors", a = "noAHRecipes", g = "noGreen", f = "useFavor", n = "neutral" }
local function Web(r, now)
  local bags = {}
  for id, n in pairs(r.have) do bags[id] = n end
  for id, n in pairs(r.bags) do bags[id] = math.max(bags[id] or 0, n) end
  local engine = Engine.New(Read)
  engine.SetContext({ faction = r.faction, class = r.class, level = 60, now = now,
    scan = { time = r.scanAt or r.at or now, items = r.prices },
    known = next(r.known) and r.known or nil, bags = next(bags) and bags or nil,
    standing = next(r.standing) and r.standing or nil, quests = next(r.quests) and r.quests or nil,
    db = next(r.unlocked) and { unlockSeen = { web = r.unlocked } } or nil })
  local o = { forced = r.choice, via = r.via, owned = next(r.bags) and r.bags or nil, cap = r.cap }
  for ch in r.flags:gmatch(".") do o[FLAGS[ch]] = true end
  if o.noGreen then o.craftWeight = ES.Planner.FEWER_CRAFTS_WEIGHT end
  return engine.Summary(engine.Plan(r.prof, r.from, r.to, o)), engine
end

-- Las diferencias (las 8 primeras), con la ruta de la tabla
local function Diffs(a, b, path, out)
  if #out >= 8 then return out end
  if type(a) ~= type(b) then
    out[#out + 1] = path .. ": addon " .. tostring(a) .. " / web " .. tostring(b)
  elseif type(a) ~= "table" then
    if a ~= b then out[#out + 1] = path .. ": addon " .. tostring(a) .. " / web " .. tostring(b) end
  else
    for k, v in pairs(a) do Diffs(v, b[k], path .. "." .. tostring(k), out) end
    for k, v in pairs(b) do
      if a[k] == nil and #out < 8 then out[#out + 1] = path .. "." .. tostring(k) .. ": solo en la web (" .. tostring(v) .. ")" end
    end
  end
  return out
end

-- Las situaciones. from/cap: tu nivel y tu tope en la profesión; to: el objetivo
local CASES = {
  { name = "1-300", from = 1, cap = 75, to = 300 },
  { name = "150-300 con Oficial", from = 150, cap = 150, to = 300 },
  -- «Usar lo de las bolsas», con materiales de un paso y la receta del primero sabida; Horda
  { name = "225-300 con bolsas", from = 225, cap = 225, to = 300, bags = true, horde = true },
  -- Nivel 20: Artesano pide nivel 35 (la web lo dice igual)
  { name = "1-300 nivel 20", from = 1, cap = 75, to = 300, level = 20, profs = { Cooking = true, FirstAid = true } },
  -- Lo guardado de un jugador (recetas sabidas, historial de precios, lista de compra)
  { name = "180-300 con recetas", from = 180, cap = 225, to = 300, state = "full" },
  -- Los iconos de la ruta apagados: sin verdes, sin misiones, sin stock limitado, sin recetas de la AH
  { name = "100-300 iconos", from = 100, cap = 150, to = 300,
    settings = { noGreen = true, useQuests = false, noLimited = true, noAHRecipes = true } },
  { name = "150-300 AH neutral", from = 150, cap = 150, to = 300, neutral = true },
  { name = "150-300 exaltado", from = 150, cap = 150, to = 300, exalted = true },
  { name = "150-300 misiones hechas", from = 150, cap = 150, to = 300, questsDone = true },
  -- Con Minería: la ruta funde el mineral en vez de comprar las barras
  { name = "1-300 con Minería", from = 1, cap = 75, to = 300, mining = true, profs = { Blacksmithing = true, Engineering = true } },
}

-- Cuándo se exporta (una hora de verdad: la web no lee horas de antes de 2001) y cuándo se mira
-- en la web: dos días después
local AT = 1797000000
local LATER = AT + 2 * 86400

for _, prof in ipairs(Engine.PROFESSIONS) do
  for _, c in ipairs(CASES) do
    if not c.profs or c.profs[prof] then
      test("Paridad: " .. prof .. " " .. c.name, function()
        if c.horde then FACTION = "Horde" end
        if c.level then UnitLevel = function() return c.level end end
        if c.exalted then GetFactionInfoByID = function(id) return "F" .. id, "", 8 end end
        Boot(c.state or "scan")
        SKILLS[ES.Data[prof].skillLine] = { c.from, c.cap }
        ES.db.prof = ES.db.prof or {}
        ES.db.prof[prof] = ES.db.prof[prof] or {}
        for k, v in pairs(c.settings or {}) do ES.db.prof[prof][k] = v end
        if c.neutral then ES.IsNeutralAH = function() return true end end
        if c.questsDone then for id in pairs(ES.Data.Quests or {}) do QUESTS_DONE[id] = true end end
        if c.mining then
          SKILLS[ES.Data.Mining.skillLine] = { 300, 300 }
          for id in pairs(ES.Data.Mining.recipes) do KNOWN_SPELLS[id] = true end
        end
        if c.bags then
          ES.db.prof[prof].useBags = true
          local first = PlanRoute(prof, c.from, c.to)
          local st = expect(first.steps[2] or first.steps[1], "sin pasos")
          for _, rg in ipairs(st.recipe.r) do BAGS[rg[1]] = 30 end
          KNOWN_SPELLS[first.steps[1].id] = true
        end
        if ES.CheckLearned then ES.CheckLearned() end
        -- La ruta de la página de la profesión, con su objetivo: la que exporta el botón
        OpenPage(prof)
        local page = ProfessionPage(prof)
        page.toBox._text = tostring(c.to)
        if page.toBox._scripts.OnEnterPressed then page.toBox._scripts.OnEnterPressed(page.toBox) end
        RunTimers()
        local key, plan = ES.RouteExport.CurrentRoute()
        expect(key == prof and plan, "la página no tiene ruta que exportar")
        if c.mining then expect(plan.ctx.opts.foreignProducers, "la ruta no funde: la prueba no prueba nada") end
        if c.bags then expect(plan.owned and plan.owned[1], "la ruta no usa las bolsas: la prueba no prueba nada") end
        local code = ES.RouteExport.Encode(prof, plan, { faction = FACTION, class = select(2, UnitClass("player")),
          region = "eu", ah = "", at = AT })
        local r = Decode(code)
        -- La ruta del addon, resumida por el motor con lo que ve el juego
        local game = Engine.New(Read)
        local skills = {}
        for line, sk in pairs(SKILLS) do skills[line] = { sk[1], sk[2] } end
        game.SetContext({ faction = FACTION, class = select(2, UnitClass("player")), realm = ES:RealmKey(),
          level = UnitLevel("player"), now = NOW, scan = ES:CurrentScan(), bags = BAGS, known = KNOWN_SPELLS,
          skills = skills, quests = QUESTS_DONE, db = ES.db })
        local a = game.Summary(plan)
        local b, web = Web(r, LATER)
        local d = Diffs(a, b, prof, {})
        expect(#d == 0, "la web da otra ruta:\n      %s", table.concat(d, "\n      "))
        expect(#web.errors == 0, "errores del motor: %s", web.errors[1] or "")
        note("%d pasos · %d rangos · neto %s · código de %d caracteres", #a.steps, #a.ranks, ES.Money(a.net), #code)
        -- Para la prueba del servidor: el código, cuándo se mira y lo que tiene que dar
        snapshot(prof .. " " .. c.name, { code = code, now = LATER, route = a })
      end, { boot = false })
    end
  end
end
