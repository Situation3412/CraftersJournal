# Formato del diario de oro

El diario de oro que guarda el addon (`GoldBook.lua`, openspec `add-gold-book`) para un futuro libro de oro con gráficas en la web. La app de Windows de Crafter's Journal lo **lee** de los SavedVariables y lo sube al servidor (formato A6, documentado en `CraftersJournal-Services`). La app nunca lo escribe: el juego sobrescribe el archivo al salir. Lo fija el addon: si hay que cambiarlo, se cambia aquí primero y con `v` nueva.

Las pruebas que lo comprueban: `tools/tests/categories/gold.lua`.

## Dónde

Archivo: `WTF\Account\<cuenta>\SavedVariables\CraftersJournal.lua`, dentro de la global `CraftersJournalDB`, en `goldBook`. Es de la cuenta: lleva los personajes de todos los reinos que hayan entrado con el addon.

```lua
CraftersJournalDB = {
  -- ... lo demás del addon ...
  noGoldBook = true,           -- (solo si el jugador desactivó «Guardar el historial de oro»)
  goldBook = {
    v = 1,                     -- versión de este formato
    chars = {
      ["Bruno-Player-5826-0A1B2C3D"] = {   -- ES:CharKey(): "<nombre>-<GUID>"
        name = "Bruno",
        realmKey = "gm14-Horde",           -- la AH: "gm<modo>-<bando>" (puede faltar)
        class = "WARRIOR",                 -- token de UnitClass, en inglés (puede faltar)
        level = 60,                        -- el último visto
        days = {
          ["2026-12-13"] = {               -- fecha del PC (hora local), "AAAA-MM-DD"
            gold = 1234567,                -- cobre: el último GetMoney() visto ese día
            inc = { vendor = 5300, ah = 120000 },  -- cobre ganado por categoría
            out = { repair = 2200, taxi = 300 },   -- cobre gastado por categoría (positivo)
          },
        },
      },
    },
  },
}
```

- `inc` y `out` pueden faltar (día sin movimientos) y sus categorías solo salen si hubo algo.
- `gold` puede faltar en un día raro (lo guardado roto se limpia, pero la app no debe fallar). Sin `gold`, la app no sube ese día.
- Solo los **últimos 120 días**: lo más viejo se borra al entrar y al cambiar de día.
- La clave de `chars` (`ES:CharKey()`) no debe cambiar: el servidor identifica al personaje por ella (nombre y `realmKey` van como datos).
- Los totales del día son **absolutos**: la app puede subir el mismo día varias veces (el servidor lo sustituye).

## Categorías

| Clave | Qué |
| --- | --- |
| `ah` | Con la Casa de Subastas abierta (depósitos, compras, anuncios cancelados) y el dinero cobrado del correo con factura de la AH (`GetInboxInvoiceInfo`: ventas, pujas devueltas) |
| `mail` | Otro dinero del correo, franqueo al mandar (`SendMail`), contra reembolso y cualquier cambio con el buzón abierto |
| `vendor` | Con un vendedor abierto: vender y comprar |
| `repair` | Reparar todo (`RepairAllItems`) o reparar un objeto con el vendedor en modo reparar |
| `trainer` | Con un instructor abierto |
| `taxi` | Con el mapa de vuelos abierto |
| `trade` | Comercio con otro jugador |
| `loot` | Botín: hasta 10 s después de abrir el botín (`LOOT_OPENED`) o recoger algo (`LOOT_SLOT_CLEARED`) |
| `quest` | Recompensa de misión (`QUEST_COMPLETE`/`QUEST_TURNED_IN`) |
| `other` | Todo lo demás: mejor «otro» que un motivo equivocado |

Cómo se decide: primero la acción reciente (cobrar un correo, mandar uno, reparar todo: vale 5 s y solo para el primer cambio de dinero), después la ventana abierta o cerrada hace menos de 2 s, en este orden: comercio, AH, vuelos, instructor, buzón, vendedor, misión, botín. Del chat no se escucha nada (ni `LOOT_CLOSED`): fuera de una sesión de farmeo el addon no oye el botín ni el chat.

Al entrar al juego solo se apunta `gold`: la diferencia con la sesión anterior no se sabe de qué es y no se cuenta.
