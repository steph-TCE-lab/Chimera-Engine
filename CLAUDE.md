# Chimera Engine — reglas para Claude Code

Motor FNF en Haxe/HaxeFlixel. Objetivo: máxima compatibilidad de mods (prioridad Psych > V-Slice > Codename; ante conflicto replicar Psych) y rendimiento, SIN modificar archivos de mods de terceros.

## Versiones reales (no asumir otras)
flixel 6.1.2 (no 5.7), openfl 9.3.3, hxcpp 4.3.2, flxanimate 4.0.0, hxCodec 3.0.2, linc_luajit 0.0.7, flixel-addons (FlxSkewedSprite).
Verificar que un método/API exista (leer el fuente de la haxelib) antes de usarlo. Si hay duda, decirlo.

## Reglas de trabajo
- Respuestas en español, breves, sin relleno.
- Antes de editar: backup `tar czf _notas/backup_fuentes/rNNN_antes.tgz source/` (NNN = siguiente ronda).
- Al terminar cada ronda: registrar en `_notas/faltantes_DGG.txt` (hecho, pendientes nuevos, bugs, incertidumbres).
- Si una tarea no es segura (API dudosa, riesgo de romper), anotarla en faltantes_DGG.txt y tomar otro pendiente.
- Estilo: el existente. camelCase, `trace('[Clase] msg')`, try-catch en callbacks de scripts. Comentarios solo si aclaran lógica no obvia. Marcar cambios con `// Ronda NNN: ...`.
- Sin dependencias nuevas sin preguntar.
- El usuario compila y prueba en Windows; reporta en `_notas/TESTED.txt` y `bin/windows/bin/crash/` (crash logs y `efectos_<song>_<fecha>.txt`).
- No compilar salvo que se pida (el usuario compila con `lime test windows`).

## Mapa rápido (source/chimera/)
- scripts/HScriptManager.hx — carga HScript/Lua, shims Psych, alias HUD.
- scripts/CustomInterp.hx — get/set/fcall compat (PlayState, proxies).
- scripts/PsychShims.hx — PsychAnimate, WeekData, Highscore, FileSystem sandbox, proxies.
- codename/ — CnFunkinSprite, CnGame, CnScriptPack.
- objects/Character.hx — offsets Codename (globalOffset), playSingAnim, etc.
- objects/SwagCamera.hx — render() override aplica filtros efectivos (neutral/F8/F9).
- states/PlayState.hx — extras de personajes, botplay, cutscenes, precache, EffectGuard, F8/F9/F10.
- backend/EffectGuard.hx, EffectReport.hx — guardia de filtros + reporte en crash/.

## Siguiente tarea (ronda 173) — Boxing Match (Wii-Funkim-bside) pantalla negra + crash F10
Causa: `HScriptManager.loadScriptFromString` (~l.2105) con `callOnCreate=true` solo llama `onCreate`, nunca `onCreatePost`. El path Lua (~l.1951-1995) sí lo agenda con `new flixel.util.FlxTimer().start(0, ...)`.
`mods/Wii-Funkim-bside/custom_events/Split Screen.hx` crea camLeft/camRight en onCreatePost → quedan null → su onUpdate asigna `cameras = [camGame, camLeft, camRight]` → FlxSprite.draw con cámara null → negro + crash en `PlayState._drawProfiled` (~l.2555, sin try/catch).
Fix:
1. En loadScriptFromString, tras onCreate exitoso, agendar onCreatePost igual que el path Lua (chequear isActive).
2. `CustomInterp.set` con `f == "cameras"` y valor Array: filtrar nulls.
3. try/catch en `basic.draw()` de `_drawProfiled` como en el draw normal.
Luego: registrar ronda 173 y pedir probar Boxing Match con y sin F10.

## Otros pendientes
- Hitches GC ~55 ms en canciones pesadas (FD VIP): evaluar menos basura por frame; `HXCPP_GC_GENERATIONAL` / `cpp.vm.Gc.setMinimumFreeSpace` solo preguntando.
- VC: créditos de canción mal ubicados (falta captura + ¿downscroll?).
- Banger: imagen mal ubicada (falta captura). Balas no disparan anim shoot de dad.
- VC: cortes del shader espejo (falta captura).
- Voyage: loops de anim en stage y crashes (faltan nombres de canción + logs).
- Publicación GitHub: solo al llegar a ≥90% compat / ~99% rendimiento. Nombre propio, LICENSE, créditos de terceros.
