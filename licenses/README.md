# Licencias del paquete Chimera

Estos textos se copiaron sin modificar de las versiones locales fijadas en
`DEPENDENCIES.lock.json`. `chimera/` contiene las licencias y avisos del
proyecto que deben acompañar el ejecutable. `manifests/` registra los hashes
de runtime observados en la compilación Windows Release.

## Textos incluidos

| Carpeta | Componente | Observación |
| --- | --- | --- |
| `chimera/` | Chimera, atribuciones Psych/Codename | Copias de `LICENSE.md`, `LICENSE-APACHE-2.0` y `THIRD_PARTY_NOTICES.md`. |
| `hxcodec/` | hxCodec 3.0.2 | MPL-2.0 del binding; los binarios de VLC que trae tienen su propia licencia (ver `vlc/`). |
| `vlc/` | LibVLC 3.0.18 (VideoLAN) | LGPL 2.1 (`COPYING.LIB.txt`, de VLC 3.0.18), crédito, enlaces a la fuente exacta y `PLUGINS.md` con la licencia de cada plugin conservado y quitado. |
| `linc-openal/`, `openal-soft/`, `openal-android/` | linc_openal y sus runtimes | MIT para el binding; el LGPL del OpenAL Soft y el LGPL-3.0 del runtime Android son textos separados. |
| `linc-luajit/`, `lua/` | linc_luajit / LuaJIT | MIT y atribución Lua PUC-Rio. |
| `hxdiscord-rpc/`, `discord-rpc/`, `rapidjson/` | Discord RPC y RapidJSON | Avisos de las capas usadas por hxdiscord_rpc. |
| `lime/` | Lime 8.3.2 | MIT del paquete Lime; no resuelve las dependencias incluidas dentro de su runtime nativo. |
| `hxcpp/`, `pcre2-10.42/`, `mbedtls-2.9.0/`, `zlib-1.2.11/` | Runtime nativo hxcpp | Licencias de hxcpp y sus componentes que aparecen en el build limpio. |
| `systools/` | systools 1.1.0 | Texto conservado para la dependencia declarada; `systools.ndll` no aparece en la salida Windows C++ auditada. |
| `road-rage/` | Fuente Road Rage (`assets/fonts/HTF.ttf`) | SIL OFL 1.1; `OFL.txt` copiado del repositorio oficial de la fuente. |
| `vcr-osd-mono/` | Fuente VCR OSD Mono (`assets/fonts/vcr.ttf`) | "100% Free" según dafont; el paquete del autor no trae archivo de licencia. |
| `actuate/` | actuate 1.9.0 | MIT; `LICENSE.md` copiado sin modificar de la haxelib instalada. |
| `box2d/` | box2d 1.2.4 | MIT; `LICENSE.md` copiado sin modificar de la haxelib instalada. |
| `flixel/` | flixel 6.2.0 | MIT; `LICENSE.md` copiado sin modificar de la haxelib instalada. |
| `flxanimate/` | flxanimate 4.0.0 | MIT; `LICENSE.md` copiado sin modificar de la haxelib instalada. |
| `flixel-addons/` | flixel-addons 4.0.2 | MIT; `LICENSE.md` copiado sin modificar de la haxelib instalada. |
| `flixel-ui/` | flixel-ui 2.6.5 | MIT; `LICENSE.md` copiado sin modificar de la haxelib instalada. |
| `openfl/` | openfl 9.5.2 | MIT; `LICENSE.md` copiado sin modificar de la haxelib instalada. |
| `hxaudio/` | hxaudio 0.1.0 | MIT; `LICENSE` copiado sin modificar de la haxelib instalada. |
| `flixel-waveform/` | flixel-waveform 2.1.2 | MIT; `LICENSE` copiado sin modificar de la haxelib instalada. |
| `haxe-stdlib/` | Biblioteca estándar de Haxe 4.3.7 | `LICENSE.txt` copiado sin modificar de la carpeta de instalación de Haxe. |
| `portaudio/` | PortAudio (dentro de grig.audio 0.0.5) | Licencia permisiva tipo MIT; `LICENSE.txt` copiado sin modificar del código fuente de grig.audio. |

### Sin licencia local (pendiente)

- Sin fichero LICENSE en la haxelib instalada; solo declaran licencia en `haxelib.json`: grig.audio 0.0.5 (MIT), tjson 1.4.0 (BSD), hxtea 1.2.0 (BSD), hscript 2.7.0 (MIT), haxe-gif 0.3.3 (MIT), format 3.8.0 (BSD), stb_ogg_sound 0.0.2 ("Public"), tink_core 1.26.0 (MIT). Hace falta el texto de cada autor.
- grig.audio incluye `src/grig/audio/cpp/portaudio/portaudio/LICENSE.txt`, que es de PortAudio y no de la haxelib; ya copiado en `portaudio/`.
- No instaladas en este equipo, así que no hay licencia que copiar: hscript-iris 1.1.3, layout 1.2.1, newgrounds 1.1.5, SScript 21.0.1, TeaScript 1.0.1.

## Bloqueos de redistribución detectados

- Resuelto (2026-12-12): el payload VLC se reduce al compilar a `libvlc.dll`,
  `libvlccore.dll` y 75 plugins LGPL. `manifests/windows-hxcodec-vlc-payload.json`
  fija el SHA-256 y la licencia de cada uno, y `vlc/` trae la LGPL 2.1 y los
  enlaces a la fuente exacta de VLC 3.0.18.
- `lime.ndll` de Lime 8.3.2 contiene cadenas de OpenAL Soft y no importa
  `OpenAL32.dll`. La instalación local no proporciona la versión exacta ni
  la fuente de esa implementación. `manifests/windows-openal-link-evidence.json`
  conserva la evidencia; el texto LGPL de `linc_openal` es solo referencia
  hasta identificar el componente exacto usado por Lime.

Los hashes hacen reproducible la identificación de los archivos revisados,
pero no sustituyen la procedencia, el copyright ni las condiciones de licencia
de cada proveedor. Revisar `THIRD_PARTY_NOTICES.md` antes de distribuir.
