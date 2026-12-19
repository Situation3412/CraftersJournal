local _, ES = ...

---------------------------------------------------------------------------
-- Diario de oro (openspec add-gold-book): por personaje y día (fecha del PC), el oro
-- que tenía la última vez que se vio ese día y lo ganado (inc) y gastado (out) por
-- categoría. Lo sube la app de Windows (formato en docs/GOLD_FORMATS.md) para un
-- futuro libro de oro con gráficas. Sin ventana en el addon.
--
--   CraftersJournalDB.goldBook = { v = 1, chars = { [ES:CharKey()] = {
--     name, realmKey, class, level,
--     days = { ["AAAA-MM-DD"] = { gold = cobre, inc = { [cat] = cobre }, out = { [cat] = cobre } } } } } }
--
-- La categoría sale del contexto, como Accountant Classic: la acción reciente (cobrar
-- el correo, mandar un correo, reparar todo) o la ventana abierta (o cerrada hace un
-- momento). Si nada lo dice, "other": mejor «otro» que un motivo equivocado.
-- Del chat no se escucha nada (en mazmorras sus textos son «secretos», ver
-- Ledger.Readable) y, como Farm.lua sin sesión, ni LOOT_CLOSED ni CHAT_MSG_*: el botín
-- se sabe por LOOT_OPENED / LOOT_SLOT_CLEARED recientes (LOOT_GRACE).
-- Se apunta siempre (simplify-addon-options, Bruno 18-12: su opción «Guardar el historial
-- de oro» se quitó; sin ventana en el addon, no había nada que ver al apagarla).
---------------------------------------------------------------------------
local GoldBook = {}
ES.GoldBook = GoldBook

GoldBook.VERSION = 1
GoldBook.KEEP_DAYS = 120  -- días que se guardan
GoldBook.ACTION_TTL = 5   -- s que vale una acción (cobrar, mandar, reparar) para el siguiente cambio
GoldBook.WINDOW_GRACE = 2 -- s que una ventana cerrada sigue contando (el dinero llega después)
GoldBook.LOOT_GRACE = 10  -- s que cuenta el botín tras abrirlo o recoger algo (sin LOOT_CLOSED)
GoldBook.CATEGORIES = { "ah", "mail", "vendor", "repair", "trainer", "taxi", "trade", "loot", "quest", "other" }
local VALID = {}
for _, c in ipairs(GoldBook.CATEGORIES) do VALID[c] = true end
GoldBook.VALID = VALID

-- Ventanas: [ventana] = true abierta, o el momento en que se cerró
local windows = {}
-- Acción reciente: { cat =, t = }
local action
local last -- último GetMoney visto (nil: sin referencia aún)
GoldBook.windows = windows -- (pruebas)

local function Now() return GetTime and GetTime() or time() end

function GoldBook.Enabled()
  return ES.db ~= nil
end

function GoldBook.Day(when)
  local fmt = date or (os and os.date)
  return fmt and fmt("%Y-%m-%d", when or time()) or nil
end

local function Money()
  local m = GetMoney and GetMoney()
  if type(m) == "number" and m >= 0 then return math.floor(m) end
end

-- Lo guardado, con su forma (y lo roto fuera)
function GoldBook.Root()
  local db = ES.db
  if not db then return nil end
  local root = db.goldBook
  if type(root) ~= "table" or root.v ~= GoldBook.VERSION or type(root.chars) ~= "table" then
    root = { v = GoldBook.VERSION, chars = {} }
    db.goldBook = root
  end
  return root
end

-- Quita los días de más de KEEP_DAYS y lo que no tiene la forma
function GoldBook.Prune(now)
  local root = GoldBook.Root()
  if not root then return end
  local cutoff = GoldBook.Day((now or time()) - GoldBook.KEEP_DAYS * 86400)
  for key, c in pairs(root.chars) do
    if type(key) ~= "string" or type(c) ~= "table" or type(c.days) ~= "table" then
      root.chars[key] = nil
    else
      local any = false
      for d, day in pairs(c.days) do
        local ok = type(d) == "string" and d:match("^%d%d%d%d%-%d%d%-%d%d$") and type(day) == "table"
          and (cutoff == nil or d >= cutoff)
        if ok then
          for _, side in ipairs({ "inc", "out" }) do
            if day[side] ~= nil and type(day[side]) ~= "table" then day[side] = nil end
            for cat, v in pairs(day[side] or {}) do
              if not VALID[cat] or type(v) ~= "number" or v < 0 then day[side][cat] = nil end
            end
          end
          if day.gold ~= nil and (type(day.gold) ~= "number" or day.gold < 0) then day.gold = nil end
          any = true
        else
          c.days[d] = nil
        end
      end
      if not any then root.chars[key] = nil end
    end
  end
end

-- El personaje de ahora (y su ficha al día), o nil si el juego aún no da el GUID
local function Char()
  local key = ES.CharKey and ES:CharKey()
  local root = key and GoldBook.Root()
  if not root then return nil end
  local c = root.chars[key]
  if type(c) ~= "table" then
    c = { days = {} }
    root.chars[key] = c
  end
  if type(c.days) ~= "table" then c.days = {} end
  c.name = UnitName and UnitName("player") or c.name
  local realm = ES.RealmKey and ES:RealmKey()
  if type(realm) == "string" and realm ~= "" and not (ES.Keys and ES.Keys.IsPending and ES.Keys.IsPending(realm)) then
    c.realmKey = realm
  end
  local _, class = UnitClass and UnitClass("player")
  if type(class) == "string" and class ~= "" then c.class = class end
  local level = UnitLevel and UnitLevel("player")
  if type(level) == "number" and level > 0 then c.level = level end
  return c
end

local function Today(c)
  local d = GoldBook.Day()
  if not d then return nil end
  local day = c.days[d]
  if type(day) ~= "table" then
    day = {}
    c.days[d] = day
    if GoldBook.prunedFor ~= d then GoldBook.prunedFor = d GoldBook.Prune() end
  end
  return day
end

-- ¿Ventana abierta, o cerrada hace un momento?
local function Open(w)
  local s = windows[w]
  if s == true then return true end
  local grace = w == "loot" and GoldBook.LOOT_GRACE or GoldBook.WINDOW_GRACE
  return type(s) == "number" and Now() - s <= grace
end

-- La categoría de un cambio de dinero (delta > 0 entra, < 0 sale)
function GoldBook.Category(delta)
  if action and Now() - action.t <= GoldBook.ACTION_TTL then return action.cat end
  if Open("trade") then return "trade" end
  if Open("ah") then return "ah" end
  if Open("taxi") then return "taxi" end
  if Open("trainer") then return "trainer" end
  if Open("mail") then return "mail" end
  if Open("merchant") then
    if delta < 0 and InRepairMode and InRepairMode() then return "repair" end
    return "vendor"
  end
  if Open("quest") then return "quest" end
  if Open("loot") then return "loot" end
  return "other"
end

-- Apunta el dinero de ahora (al entrar: sin delta)
function GoldBook.Record(baseline)
  if not GoldBook.Enabled() then last = nil return end
  local m = Money()
  if not m then return end
  local c = Char()
  if not c then return end
  local day = Today(c)
  if not day then return end
  if not baseline and last then
    local delta = m - last
    if delta ~= 0 then
      local cat = GoldBook.Category(delta)
      local side = delta > 0 and "inc" or "out"
      day[side] = type(day[side]) == "table" and day[side] or {}
      day[side][cat] = (day[side][cat] or 0) + math.abs(delta)
      action = nil -- (la acción solo vale para el primer cambio)
    end
  end
  day.gold = m
  last = m
end

-- Una acción con su categoría (el siguiente cambio de dinero es de ella)
function GoldBook.Action(cat)
  if VALID[cat] then action = { cat = cat, t = Now() } end
end

-- Se cobra el correo i: con factura de la AH (venta, compra ganada, puja devuelta) es
-- "ah"; si no, "mail". La factura se lee antes de que el servidor borre el correo
function GoldBook.OnTakeMail(index)
  if not GoldBook.Enabled() then return end
  local cat = "mail"
  if GetInboxInvoiceInfo and type(index) == "number" then
    local ok, invoiceType = pcall(GetInboxInvoiceInfo, index)
    if ok and type(invoiceType) == "string" and invoiceType ~= "" then cat = "ah" end
  end
  GoldBook.Action(cat)
end

-- Los ganchos (una vez: hooksecurefunc no se quita; con la opción apagada no hacen nada)
function GoldBook.Install()
  if GoldBook.hooked or not hooksecurefunc then return end
  GoldBook.hooked = true
  if TakeInboxMoney then hooksecurefunc("TakeInboxMoney", function(i) GoldBook.OnTakeMail(i) end) end
  if AutoLootMailItem then hooksecurefunc("AutoLootMailItem", function(i) GoldBook.OnTakeMail(i) end) end
  if SendMail then hooksecurefunc("SendMail", function() GoldBook.Action("mail") end) end
  if RepairAllItems then hooksecurefunc("RepairAllItems", function() GoldBook.Action("repair") end) end
end

-- Para pruebas: olvida lo de la sesión
function GoldBook.Reset()
  for k in pairs(windows) do windows[k] = nil end
  action, last = nil, nil
  GoldBook.prunedFor = nil
end

local OPEN = {
  MERCHANT_SHOW = "merchant", TRAINER_SHOW = "trainer", TAXIMAP_OPENED = "taxi", TRADE_SHOW = "trade",
  MAIL_SHOW = "mail", AUCTION_HOUSE_SHOW = "ah", QUEST_COMPLETE = "quest",
}
local CLOSE = {
  MERCHANT_CLOSED = "merchant", TRAINER_CLOSED = "trainer", TAXIMAP_CLOSED = "taxi", TRADE_CLOSED = "trade",
  MAIL_CLOSED = "mail", AUCTION_HOUSE_CLOSED = "ah", QUEST_FINISHED = "quest",
  -- (sin ventana que se cierre: cuentan como recién cerradas)
  LOOT_OPENED = "loot", LOOT_SLOT_CLEARED = "loot", QUEST_TURNED_IN = "quest",
}
GoldBook.OPEN, GoldBook.CLOSE = OPEN, CLOSE

do
  local f = CreateFrame("Frame")
  ES.SafeRegister(f, "PLAYER_ENTERING_WORLD")
  ES.SafeRegister(f, "PLAYER_MONEY")
  for e in pairs(OPEN) do ES.SafeRegister(f, e) end
  for e in pairs(CLOSE) do ES.SafeRegister(f, e) end
  f:SetScript("OnEvent", function(_, event)
    if not ES.db then return end
    if event == "PLAYER_MONEY" then
      GoldBook.Record(false)
    elseif event == "PLAYER_ENTERING_WORLD" then
      GoldBook.Install()
      if GoldBook.prunedFor == nil then GoldBook.prunedFor = GoldBook.Day() GoldBook.Prune() end
      GoldBook.Record(true)
    elseif OPEN[event] then
      windows[OPEN[event]] = true
    elseif CLOSE[event] then
      -- (QUEST_FINISHED también llega al cerrar sin entregar: da igual, solo es la gracia)
      windows[CLOSE[event]] = Now()
    end
  end)
end

GoldBook.Install()
