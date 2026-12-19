-- Diario de oro (GoldBook.lua, openspec add-gold-book): saldo diario por personaje,
-- ingresos y gastos por categoría según el contexto, poda de 120 días y la opción.
-- Formato: docs/GOLD_FORMATS.md (lo lee la app de Windows)

local GB = ES.GoldBook
local DAY = 86400
local T0 = 1765800000 -- (mediados de diciembre de 2025: fechas de verdad para date())

-- Empieza el día con el personaje dentro y `money` de cobre
local function Start(money)
  NOW = T0
  MONEY = money or 100000
  GB.Reset()
  FireEvent("PLAYER_ENTERING_WORLD")
end

local function Change(delta)
  MONEY = MONEY + delta
  FireEvent("PLAYER_MONEY")
end

local function Today()
  local c = ES.db.goldBook.chars[ES:CharKey()]
  return c and c.days[GB.Day()], c
end

-- Ganchos como los del juego (hooksecurefunc no está en la API simulada)
local function Hooks()
  hooksecurefunc = function(t, name, fn)
    if type(t) == "string" then t, name, fn = _G, t, name end
    local orig = t[name]
    t[name] = function(...) local r = { orig(...) } fn(...) return unpack(r) end
  end
  TakeInboxMoney = function() end
  AutoLootMailItem = function() end
  SendMail = function() end
  RepairAllItems = function() end
  GB.hooked = nil
  GB.Install()
end

test("al entrar: el saldo del día, sin ingresos ni gastos", function()
  Start(120000)
  local day, c = Today()
  expect(day, "no hay día de hoy")
  expect_eq(day.gold, 120000, "oro del día")
  expect_eq(next(day.inc or {}), nil, "ingresos al entrar")
  expect_eq(next(day.out or {}), nil, "gastos al entrar")
  expect_eq(ES.db.goldBook.v, 1, "versión del formato")
  expect_eq(c.name, "Bruno", "nombre")
  expect_eq(c.level, 60, "nivel")
  expect(type(c.realmKey) == "string" and c.realmKey:match("^gm"), "realmKey: %s", tostring(c.realmKey))
end)

test("categorías por la ventana abierta", function()
  Start(1000000)
  local cases = {
    { "MERCHANT_SHOW", "MERCHANT_CLOSED", 50, "vendor" },
    { "MERCHANT_SHOW", "MERCHANT_CLOSED", -30, "vendor" },
    { "TRAINER_SHOW", "TRAINER_CLOSED", -900, "trainer" },
    { "TAXIMAP_OPENED", "TAXIMAP_CLOSED", -200, "taxi" },
    { "TRADE_SHOW", "TRADE_CLOSED", 5000, "trade" },
    { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", -700, "ah" },
    { "MAIL_SHOW", "MAIL_CLOSED", -30, "mail" },
    { "LOOT_OPENED", "LOOT_SLOT_CLEARED", 12, "loot" },
    { "QUEST_COMPLETE", "QUEST_FINISHED", 450, "quest" },
  }
  for _, k in ipairs(cases) do
    FireEvent(k[1])
    Change(k[3])
    FireEvent(k[2])
    NOW = NOW + 20 -- (pasa la gracia de la ventana cerrada y la del botín)
  end
  local day = Today()
  expect_eq(day.inc.vendor, 50, "inc.vendor")
  expect_eq(day.out.vendor, 30, "out.vendor")
  expect_eq(day.out.trainer, 900, "out.trainer")
  expect_eq(day.out.taxi, 200, "out.taxi")
  expect_eq(day.inc.trade, 5000, "inc.trade")
  expect_eq(day.out.ah, 700, "out.ah")
  expect_eq(day.out.mail, 30, "out.mail")
  expect_eq(day.inc.loot, 12, "inc.loot")
  expect_eq(day.inc.quest, 450, "inc.quest")
  expect_eq(day.gold, MONEY, "oro al final")
  expect_eq(day.inc.other, nil, "nada en other")
end)

test("sin contexto: other; la ventana cerrada hace un momento aún cuenta", function()
  Start(1000000)
  Change(-123)
  FireEvent("TRADE_SHOW")
  FireEvent("TRADE_CLOSED")
  NOW = NOW + 1
  Change(800) -- (el dinero del comercio llega tras cerrarse)
  NOW = NOW + 10
  Change(77)
  local day = Today()
  expect_eq(day.out.other, 123, "out.other")
  expect_eq(day.inc.trade, 800, "inc.trade (tras cerrar)")
  expect_eq(day.inc.other, 77, "inc.other")
end)

test("botín sin LOOT_CLOSED ni chat: LOOT_OPENED reciente; misión entregada sin ventana", function()
  Start(1000000)
  FireEvent("LOOT_OPENED")
  NOW = NOW + 3 -- (despojo a mano: el dinero llega al pulsar la moneda)
  Change(35)
  NOW = NOW + 30
  Change(5) -- (pasado el margen del botín: other)
  NOW = NOW + 10
  FireEvent("QUEST_TURNED_IN", 123, 0, 2500)
  Change(2500)
  local day = Today()
  expect_eq(day.inc.loot, 35, "inc.loot")
  expect_eq(day.inc.other, 5, "inc.other pasado el margen")
  expect_eq(day.inc.quest, 2500, "inc.quest")
  -- Sin sesión de farmeo nadie escucha el chat ni LOOT_CLOSED (Farm.lua, textos secretos)
  local f = CreateFrame("Frame")
  for _, e in ipairs({ "LOOT_CLOSED", "CHAT_MSG_MONEY", "CHAT_MSG_LOOT" }) do
    expect_eq(FireEvent(e, "x"), 0, "marcos que escuchan " .. e)
  end
  local _ = f
end)

test("correo: con factura de la AH es ah, sin ella mail; mandar y reparar", function()
  Start(1000000)
  Hooks()
  local invoice = { [1] = "seller", [2] = nil }
  GetInboxInvoiceInfo = function(i) return invoice[i] end
  FireEvent("MAIL_SHOW")
  TakeInboxMoney(1)
  Change(40000)
  AutoLootMailItem(2)
  Change(1500)
  SendMail("Otro", "hola", "")
  Change(-30)
  FireEvent("MAIL_CLOSED")
  NOW = NOW + 10
  FireEvent("MERCHANT_SHOW")
  RepairAllItems()
  Change(-2200)
  Change(90) -- (la acción solo vale para el primer cambio: esto es vender)
  FireEvent("MERCHANT_CLOSED")
  local day = Today()
  expect_eq(day.inc.ah, 40000, "inc.ah (factura)")
  expect_eq(day.inc.mail, 1500, "inc.mail (sin factura)")
  expect_eq(day.out.mail, 30, "out.mail (mandar)")
  expect_eq(day.out.repair, 2200, "out.repair")
  expect_eq(day.inc.vendor, 90, "inc.vendor tras reparar")
end)

test("cada día el suyo: el oro es el último visto de ese día", function()
  Start(500000)
  Change(1000)
  NOW = NOW + DAY
  Change(-400)
  local _, c = Today()
  local d1, d2 = GB.Day(T0), GB.Day(T0 + DAY)
  expect(d1 ~= d2, "dos días distintos")
  expect_eq(c.days[d1].gold, 501000, "oro del día 1")
  expect_eq(c.days[d1].inc.other, 1000, "inc del día 1")
  expect_eq(c.days[d2].gold, 500600, "oro del día 2")
  expect_eq(c.days[d2].out.other, 400, "out del día 2")
  expect_eq(c.days[d2].inc, nil, "sin ingresos el día 2")
end)

test("poda: fuera lo de más de 120 días y lo roto", function()
  Start(1000)
  local key = ES:CharKey()
  local root = ES.db.goldBook
  local c = root.chars[key]
  local old, kept = GB.Day(T0 - 130 * DAY), GB.Day(T0 - 100 * DAY)
  c.days[old] = { gold = 5 }
  c.days[kept] = { gold = 6, inc = { vendor = 3, bogus = 9 }, out = "roto" }
  c.days["ayer"] = { gold = 1 }
  root.chars["Otro-Player-1-2"] = { days = { [old] = { gold = 1 } } }
  root.chars["Roto"] = "x"
  GB.Prune(T0)
  expect_eq(c.days[old], nil, "día de hace 130")
  expect(c.days[kept], "día de hace 100")
  expect_eq(c.days[kept].inc.vendor, 3, "categoría buena")
  expect_eq(c.days[kept].inc.bogus, nil, "categoría desconocida")
  expect_eq(c.days[kept].out, nil, "out roto")
  expect_eq(c.days["ayer"], nil, "clave que no es fecha")
  expect_eq(root.chars["Otro-Player-1-2"], nil, "personaje sin días que guardar")
  expect_eq(root.chars["Roto"], nil, "personaje roto")
end)

test("lo guardado roto o de otra versión se rehace al arrancar", function()
  local db = Fixtures.State("scan")
  db.goldBook = { v = 99, chars = "x" }
  NOW = T0
  Boot(db)
  RunTimers()
  expect_eq(ES.db.goldBook.v, 1, "versión")
  expect(type(ES.db.goldBook.chars) == "table", "chars")
  expect(Today(), "día de hoy apuntado al entrar")
end, { boot = false })

-- (simplify-addon-options, Bruno 18-12) Sin opción: se apunta siempre, aunque quedara
-- guardada apagada de antes (sin ventana en el addon, no había nada que ver al apagarla)
test("sin opción: se apunta siempre, aunque estuviera apagada", function()
  Start(1000000)
  for _, o in ipairs(ES.OPTIONS) do expect(o.key ~= "noGoldBook", "sigue la opción del historial de oro") end
  ES.db.noGoldBook = true
  FireEvent("MERCHANT_SHOW")
  Change(500)
  local day = Today()
  expect_eq(day.inc and day.inc.vendor, 500, "con lo guardado de antes no se apunta")
  expect_eq(day.gold, MONEY, "oro al día")
  ES.db.noGoldBook = nil
end)
