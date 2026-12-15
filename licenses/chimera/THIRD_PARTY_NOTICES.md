# Avisos de código de terceros

Registro de procedencia del código fuente de Chimera. Se comparó el árbol de
trabajo basado en `main` (`e82fe2f31fe60e9914eb79ef67a0457e90729987`) con las
copias locales de Psych Engine 1.0.4 y Codename Engine 1.0.1 en `CHE_AR/_APIS`.
Los cambios sin commit pueden alterar los bloques comparados; revalidar el diff
antes de incorporarlos a la rama pública.

Una API compatible, un nombre de clase o un formato compartido no bastan para
atribuir código. Las coincidencias de texto se usaron para localizar archivos
que requieren atribución; los casos dudosos se identifican como tales. Los
archivos enumerados bajo Apache License 2.0 conservan esa licencia además de
cualquier cambio propio de Chimera. El texto está en
[`LICENSE-APACHE-2.0`](LICENSE-APACHE-2.0).

## Psych Engine 1.0.4 — Apache License 2.0

| Archivo de Chimera | Archivo de referencia | Procedencia observada |
| --- | --- | --- |
| `source/chimera/backend/ErrorHandledShader.hx` | `source/shaders/ErrorHandledShader.hx` | El fuente declara explícitamente que es un port; la comparación también encontró bloques coincidentes. |
| `source/chimera/backend/Conductor.hx` | `source/backend/Conductor.hx` | Adaptación probable; coincidencia de bloques de código y lógica de timing. |
| `source/chimera/backend/DiscordClient.hx` | `source/backend/Discord.hx` | Adaptación probable de la integración de presencia; conservar atribución Apache. |
| `source/chimera/backend/RGBPalette.hx` | `source/shaders/RGBPalette.hx` | Coincidencia de implementación; conservar atribución Apache. |
| `source/chimera/backend/WiggleEffect.hx` | `source/shaders/WiggleEffect.hx` | Coincidencia de implementación; conservar atribución Apache. |
| `source/chimera/cutscenes/CutsceneHandler.hx` | `source/cutscenes/CutsceneHandler.hx` | Coincidencia alta de bloques; adaptación probable. |
| `source/chimera/cutscenes/DialogueBox.hx` | `source/cutscenes/DialogueBoxPsych.hx` | Coincidencia sustancial; adaptación probable del diálogo de Psych. |
| `source/chimera/cutscenes/DialogueCharacter.hx` | `source/cutscenes/DialogueCharacter.hx` | Coincidencia sustancial; conservar atribución Apache. |
| `source/chimera/substates/CustomSubstate.hx` | `source/psychlua/CustomSubstate.hx` | Adaptación probable del subestado expuesto a scripts. |
| `source/chimera/ui/AttachedSprite.hx` | `source/objects/AttachedSprite.hx` | Adaptación probable; conservar atribución Apache. |
| `source/chimera/ui/DebugLuaText.hx` | `source/psychlua/DebugLuaText.hx` | Coincidencia alta de bloques; conservar atribución Apache. |
| `source/chimera/ui/FPSCounter.hx` | `source/debug/FPSCounter.hx` | Coincidencia de implementación; conservar atribución Apache. |
| `source/chimera/ui/PsychUIBox.hx` | `source/backend/ui/PsychUIBox.hx` | Alta coincidencia de código. |
| `source/chimera/ui/PsychUIButton.hx` | `source/backend/ui/PsychUIButton.hx` | Alta coincidencia de código. |
| `source/chimera/ui/PsychUICheckBox.hx` | `source/backend/ui/PsychUICheckBox.hx` | Coincidencia sustancial de código. |
| `source/chimera/ui/PsychUIDropDownMenu.hx` | `source/backend/ui/PsychUIDropDownMenu.hx` | Alta coincidencia de código. |
| `source/chimera/ui/PsychUIEventHandler.hx` | `source/backend/ui/PsychUIEventHandler.hx` | Muy alta coincidencia de código. |
| `source/chimera/ui/PsychUIInputText.hx` | `source/backend/ui/PsychUIInputText.hx` | Alta coincidencia de código. |
| `source/chimera/ui/PsychUINumericStepper.hx` | `source/backend/ui/PsychUINumericStepper.hx` | Alta coincidencia de código. |
| `source/chimera/ui/PsychUIRadioGroup.hx` | `source/backend/ui/PsychUIRadioGroup.hx` | Alta coincidencia de código. |
| `source/chimera/ui/PsychUISlider.hx` | `source/backend/ui/PsychUISlider.hx` | Alta coincidencia de código. |
| `source/chimera/ui/PsychUITab.hx` | `source/backend/ui/PsychUITab.hx` | Alta coincidencia de código. |

Además, estos archivos de Chimera declaran en comentarios que partes de su
código se portaron desde Psych Engine. La atribución cubre esos bloques, no el
archivo completo:

| Archivo de Chimera | Bloque portado | Referencia de Psych |
| --- | --- | --- |
| `source/chimera/scripts/HScriptManager.hx` | Funciones de texto, extra (guardado por mod, archivos, input), shaders y reflexión expuestas a scripts; utilidades Lua integradas como métodos | `source/psychlua/TextFunctions.hx`, `ExtraFunctions.hx`, `ShaderFunctions.hx`, `ReflectionFunctions.hx`, `LuaUtils.hx` |
| `source/chimera/scripts/LuaSounds.hx` | Sonidos con tag de la API Lua | `source/psychlua/FunkinLua.hx` |
| `source/chimera/scripts/LuaUtils.hx` | Resto de utilidades Lua | `source/psychlua/LuaUtils.hx` |
| `source/chimera/backend/ShaderManager.hx` | `ErrorHandledRuntimeShader` | `source/shaders/ErrorHandledShader.hx` |

Los archivos con coincidencias parciales se atribuyen de forma conservadora
hasta completar la revisión manual de cada función y su historial. El resto
de la capa Psych implementa compatibilidad y no se atribuye como derivado solo
por exponer los mismos callbacks o nombres.

## Codename Engine 1.0.1 — Apache License 2.0

| Archivo de Chimera | Archivo de referencia | Procedencia observada |
| --- | --- | --- |
| `source/chimera/backend/GraphicCacheSprite.hx` | `source/funkin/backend/system/GraphicCacheSprite.hx` | El fuente declara explícitamente que fue portado. |
| `source/chimera/codename/CnFunkinSprite.hx` | `source/funkin/backend/FunkinSprite.hx` | Adaptador que declara implementar un subconjunto de esa clase; revisar la derivación completa antes de distribuir binarios. |
| `source/chimera/objects/Character.hx` | `source/funkin/game/Character.hx` | Un bloque declarado como portado: registro de `Conductor.songPosition` de la última animación de canto. |
| `source/chimera/scripts/HScriptManager.hx` | Pull request #1044 de Codename | Optimización declarada en el fuente como tomada de esa PR. |
| `source/chimera/states/PlayState.hx` | `source/funkin/backend/system/GraphicCacheSprite.hx` | Precarga de gráficos a GPU declarada como portada de Codename. |

La mayoría de los demás archivos de `source/chimera/codename/` son fachadas,
adaptadores y compatibilidad propios de Chimera. Los nombres de propiedades y
eventos compartidos no se consideran por sí solos código incorporado.

## Referencias sin atribución de código por ahora

Kade Engine, Leather Engine, Voiid Chronicles y V-Slice también aparecen en
`CREDITS.md` como referencias de compatibilidad o investigación. No se
compararon aquí sus repositorios fuente; este registro no les atribuye código
derivado. Si se añade código de esas fuentes, debe documentarse por archivo y
conservar la licencia aplicable.

Este registro identifica rutas y fuentes candidatas; no conserva una
correspondencia línea a línea ni decide la procedencia de assets o archivos
generados. Los archivos nuevos sin commit se registran en la auditoría interna
de `CHE_AR/_notas` y deben volver a compararse antes de integrarlos.

## Assets de terceros incluidos

El código Apache 2.0 de Psych, Codename y Funkin' no licencia sus gráficos,
música ni sonidos. Los assets siguientes no son propios de Chimera:

| Archivo | Origen | Licencia / estado |
| --- | --- | --- |
| `assets/fonts/HTF.ttf` | Road Rage 1.010, The Road Rage Project Authors (diseño de Robert E. Leuschke) | SIL OFL 1.1; aviso y `OFL.txt` en `licenses/road-rage/`. |
| `assets/fonts/vcr.ttf` | VCR OSD Mono 1.001, Riciery Leal (MrManet), descargada de dafont y renombrada sin modificar | "100% Free" según dafont; detalle en `licenses/vcr-osd-mono/`. |

Los demás gráficos, sonidos y música de `assets/` y `art/` son de m28KING
(ver `CREDITS.md`). Los sonidos `missnote1-3.ogg` y `hitsound.ogg` y la música
`gameOver.ogg` son de m28KING, no de Psych ni de terceros, y también lo son las
pistas `freakyMenu.ogg`, `breakfast.ogg`, `Tea Time.ogg`, `pause.ogg`, `shop.ogg` y `menu.ogg`. El layout multikey (`MultikeyLayoutData.hx`) y el GLSL de
`LegacyShaderEffects.hx` son de m28KING; la API `add*Effect` usa nombres de forks
de Psych solo por compatibilidad.


## Bibliotecas nativas y runtimes

La revisión se hizo contra las copias instaladas localmente en Haxelib el
2026-11-06 y el build Windows Release del checkout aislado r507, repetido con
los avisos y manifiestos r508.

| Componente | Licencia observada | Uso y distribución comprobados |
| --- | --- | --- |
| hxCodec 3.0.2 | MPL-2.0 | El texto exacto está en `licenses/hxcodec/LICENSE` y se copia al build. Su `include.xml` incluye el payload VLC de Windows. |
| LibVLC 3.0.18 (VideoLAN y autores de VLC) | LGPL-2.1-or-later (`licenses/vlc/COPYING.LIB.txt`) | `libvlc.dll`, `libvlccore.dll` y 75 plugins, idénticos por SHA-256 a hxCodec 3.0.2 (`licenses/manifests/windows-hxcodec-vlc-payload.json`). Cada plugin declara su licencia en la propia DLL: los 75 conservados son LGPL; los 34 GPL y otros 255 LGPL que el juego no usa se quitan al compilar (`tools/vlc/vlc-plugins.txt`). FFmpeg dentro de `avcodec`/`swscale` declara LGPL 2.1 o posterior. Fuente de esta versión exacta: https://download.videolan.org/pub/videolan/vlc/3.0.18/vlc-3.0.18.tar.xz (etiqueta https://code.videolan.org/videolan/vlc/-/tree/3.0.18). Detalle en `licenses/vlc/`. |
| linc_openal | MIT para el binding | El XML del paquete declara `OpenAL32.lib`, que `dumpbin` identifica como import library. El Build.xml generado no la referencia y no hay importación de `OpenAL32.dll` en EXE ni en `lime.ndll`. |
| OpenAL Soft | GNU Library GPL v2 (`lib/openal-soft/COPYING`) | `lime.ndll` coincide con el binario preinstalado de Lime 8.3.2 y contiene cadenas de OpenAL Soft, pero no importa `OpenAL32.dll`. La versión, fuente y modo de enlace exactos siguen sin comprobarse; ver `licenses/manifests/windows-openal-link-evidence.json`. |
| openal-android | LGPL-3.0 (`lib/openal-android/LICENSE.md`) | Implementación Android vendorizada por el submódulo fijado. Su texto se incluye en el repositorio; no forma parte del build Windows auditado. |
| linc_luajit / LuaJIT | MIT | El runtime LuaJIT y el binding se integran en el target C++; sus textos y la atribución PUC-Rio se incluyen en `licenses/`. |
| hxdiscord_rpc / Discord RPC | MIT | El código RPC se compila desde fuente en el ejecutable; se incluyen los avisos de ambas capas. |
| RapidJSON | MIT para las cabeceras | Discord RPC incluye sus cabeceras; el texto completo de la copia vendorizada se incluye en `licenses/rapidjson/license.txt`. |
| systools 1.1.0 | LGPL-2.1 | La dependencia está declarada, pero `systools.ndll` no aparece en la salida C++ Windows revisada. Se conserva el texto para el paquete de fuentes. |
| Lime 8.3.2 | MIT | `lime.ndll` de Windows x64 se copia a la salida y su SHA-256 se registra en `DEPENDENCIES.lock.json`. Sus dependencias nativas transitivas requieren procedencia separada. |
| hxcpp 4.3.2 | BSD | Runtime C++ integrado en el ejecutable; el texto se incluye en `licenses/hxcpp/LICENSE.txt`. |
| PCRE2 10.42 (hxcpp) | BSD | Código compilado en el build limpio; texto en `licenses/pcre2-10.42/LICENCE`. |
| mbedTLS 2.9.0 (hxcpp) | Apache-2.0 | Código compilado en el build limpio; texto en `licenses/mbedtls-2.9.0/LICENSE`. |
| zlib 1.2.11 (hxcpp) | Licencia zlib | Código compilado en el build limpio; aviso incluido desde el README de la copia exacta. |
| PortAudio (dentro de grig.audio 0.0.5) | Licencia permisiva tipo MIT | Código de audio usado vía grig.audio; texto en `licenses/portaudio/LICENSE.txt`. |

Los textos de licencia identificados se incluyen en `licenses/` y el build
copia esa carpeta junto al ejecutable. El manifiesto fija el hash y la
licencia declarada de cada archivo VLC distribuido; `licenses/vlc/PLUGINS.md`
lista los plugins conservados y quitados. El informe de auditoría registra las
rutas, evidencias, límites y resultado de compilación.
