-- Farmeo padre (farm-parent-groups): un spot es zona + actividad + tipo de farmeo. Los sátiros
-- y los elementales de Felwood son dos tarjetas, cada una con sus farmeos. A3 trae `group` (la
-- clave) y `groupName` (el nombre) en cada farmeo; sin ellos, toda la zona, como antes.

local FELWOOD = 1448
local LIGHT_LEATHER = 2318

local function Farm(group, groupName, sessions)
  return { mapID = FELWOOD, activity = "mobs", weekly = false, players = 3, sessions = sessions or 3, hours = 4,
    minLevel = 50, maxLevel = 55, moneyPerHour = 9000, items = { { LIGHT_LEATHER, 12 } },
    group = group, groupName = groupName }
end

local function Community(farms)
  CraftersJournalCommunity = { v = 1, generated = NOW - 3600, sharing = true, member = true, uploadedThrough = 0,
    week = "2026-W49", total = #farms, farms = farms }
end

local function Keys()
  local out = {}
  for _, s in ipairs(ES.FarmData.Spots({ source = "community" })) do out[#out + 1] = s.key end
  table.sort(out)
  return table.concat(out, " ")
end

test("A3: group y groupName se leen; una clave mala o sin clave, toda la zona", function()
  Community({ Farm("jadefire", "  Jadefire\n Satyr "), Farm("Mal Clave", "No"), Farm(nil, "Sin clave"), Farm(7) })
  local farms = ES.FarmData.Read().farms
  expect_eq(farms[1].group, "jadefire", "clave")
  expect_eq(farms[1].groupName, "Jadefire Satyr", "nombre limpio")
  for i = 2, 4 do
    expect_eq(farms[i].group, nil, "sin clave buena " .. i)
    expect_eq(farms[i].groupName, nil, "sin nombre " .. i)
  end
end)

test("sátiros y oozes de Felwood: dos tarjetas con su clave y su nombre", function()
  Community({ Farm("jadefire", "Jadefire Satyr", 2), Farm("ooze", "Cursed Ooze", 1) })
  expect_eq(Keys(), FELWOOD .. ":mobs:jadefire " .. FELWOOD .. ":mobs:ooze", "claves")
  local s = ES.FarmData.Spot(FELWOOD .. ":mobs:jadefire")
  expect(s, "el spot por su clave")
  expect_eq(s.groupName, "Jadefire Satyr", "nombre")
  expect_eq(s.community.sessions, 2, "sus farmeos")
  -- El nombre del padre sale junto a la actividad (tarjeta, tooltip y detalle)
  local name = ES.FarmUI.ActivitiesName(s)
  -- (farm-qa-fixes 4) en español, el nombre de QuestieDB
  expect(name:find("Sátiro Fuego de Jade", 1, true), "en la línea de la actividad: %s", name)
  local d = ES.FarmUI.Detail(s.key)
  expect(d and d.zone:find("Sátiro Fuego de Jade", 1, true), "en el título del detalle")
end)

test("con una app de antes (sin group), varios de la misma zona no se pisan", function()
  Community({ Farm(nil, nil, 2), Farm(nil, nil, 1) })
  local spots = ES.FarmData.Spots({ source = "community" })
  expect_eq(#spots, 2, "dos tarjetas")
  expect(spots[1].key ~= spots[2].key, "claves distintas")
end)

test("sin padre: la clave de siempre y el nombre de siempre", function()
  Community({ Farm(nil, nil, 2) })
  expect_eq(Keys(), FELWOOD .. ":mobs", "clave de toda la zona")
  local s = ES.FarmData.Spot(FELWOOD .. ":mobs")
  expect_eq(s.groupName, nil, "sin nombre")
  expect(not ES.FarmUI.ActivitiesName(s):find(ES.SEP, 1, true), "sin separador de más")
end)
