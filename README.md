# Chimera Engine v1.0.1

> **Primera versión pública (v1.0.0).** El ejecutable para Windows de 64 bits
> está en la página de *Releases* del repositorio como
> `Chimera Engine v1.zip`: descomprimir, añadir mods en `mods/` y abrir
> `ChimeraEngine.exe`. Para compilar desde el código, ver más abajo.

> **Aviso de compatibilidad.** Chimera intenta correr contenido de varios
> engines a la vez (Psych, Codename, V-Slice, Leather/Voiid), así que algunos
> mods pueden fallar o comportarse distinto por diferencias entre esos
> sistemas. El soporte de **V-Slice** todavía no está completo: es el sistema
> más nuevo y hay poca información accesible sobre cómo funciona por dentro.
> Si un mod falla, abre un issue con los datos de la sección *Bugs conocidos*.

Motor de Friday Night Funkin' escrito en **Haxe / HaxeFlixel**, diseñado con un
objetivo concreto: **correr mods de otros engines sin modificarlos**, con foco
en rendimiento y sin sacrificar calidad.

Prioridad de compatibilidad: **Psych Engine** > **V-Slice** > **Codename Engine**.
Ante conflicto de comportamiento, se replica Psych.

- **Versión actual:** `1.0.1`
- **Autor:** m28KING
- **Plataforma verificada:** Windows 10/11 de 64 bits. Otros destinos requieren
  su propio entorno de compilación y pruebas; no se consideran verificados por
  esta guía.

---

## Qué hace diferente a Chimera

Existen varios motores de FNF (Psych, Codename, Kade, V-Slice oficial). La
mayoría de los mods están escritos para uno específico. Chimera intenta
**ejecutarlos todos** sin que el modder tenga que adaptar nada:

- **Psych Engine 0.6.3 / 0.7.3 / 1.0.4** — cobertura casi completa.
- **Codename Engine** — cobertura completa (incluye `modchart.xml`, XMLs de
  stages y personajes, HScript extendido).
- **Kade Engine** — API de modcharts por actores.
- **Leather Engine / Voiid Chronicles** — modcharts y helpers de actores.
- **V-Slice (Funkin' oficial)** — soporte parcial (~50%). Charts, stages y
  personajes simples funcionan; scripts `.hxc` avanzados pueden no cargar.

Chimera incluye controles de coste de scripts, partículas, texturas y efectos.
El rendimiento real depende del equipo, el mod y los efectos que active cada
canción.

---

## Cómo compilar

Chimera se distribuye como **código fuente**. Necesitás instalar Haxe y Lime
para compilarlo.

### Requisitos

- **Haxe 4.3.7** — https://haxe.org/download/
- **Lime** — `haxelib install lime` (después de instalar Haxe)
- **HaxeFlixel** — se instala con las dependencias del proyecto (ver abajo)
- **Compilador C++** (para build nativo):
  - Windows: Visual Studio 2022 con "Desktop development with C++"
  - Linux/macOS: `g++` o `clang`

### Paso a paso

```bash
# Clonar el repo
git clone https://github.com/steph-TCE-lab/Chimera-Engine.git
cd Chimera-Engine

# Versiones del entorno local usado para la revisión (2026-11-06).
haxelib install lime 8.3.2
haxelib install openfl 9.5.2
haxelib install flixel 6.2.0
haxelib install flixel-addons 4.0.2
haxelib install flixel-ui 2.6.5
haxelib install flxanimate 4.0.0
haxelib install actuate 1.9.0
haxelib install box2d 1.2.4
haxelib install hscript 2.7.0
haxelib install tjson 1.4.0
haxelib install hxtea 1.2.0
haxelib install systools 1.1.0
haxelib install grig.audio 0.0.5
haxelib install hxaudio 0.1.0
haxelib install flixel-waveform 2.1.2
haxelib install haxe-gif 0.3.3
haxelib install hxdiscord_rpc 1.3.0
haxelib install hxCodec 3.0.2

# Bindings instalados desde Git; revisiones exactas: DEPENDENCIES.lock.json.
haxelib git linc_openal https://github.com/snowkit/linc_openal
haxelib git linc_luajit https://github.com/nebulazorua/linc_luajit
```

Después de instalar los bindings, fija sus revisiones con PowerShell:

```powershell
$luaPath = (haxelib path linc_luajit | Select-Object -First 1).Trim()
git -C $luaPath checkout --detach 58429d4b5c934d50b3895ca99b3ac37d0c8dd93d

$openalPath = (haxelib path linc_openal | Select-Object -First 1).Trim()
git -C $openalPath checkout --detach 8626b4d8b10dfd33e41cea5debd186cd0e993c25
git -C $openalPath submodule update --init --recursive
```

### Versiones observadas

Las dependencias directas de Haxelib están fijadas por versión en
`Project.xml`. Los dos bindings instalados desde Git se fijan por SHA en
[`DEPENDENCIES.lock.json`](DEPENDENCIES.lock.json); no llevan atributo
`version` en el XML porque Haxelib no resuelve el checkout Git como una
versión publicada. El lock también registra el toolchain y las versiones
transitivas observadas. Los runtimes nativos de LibVLC/OpenAL todavía dependen
del paquete de runtime de cada plataforma.

```
actuate:            1.9.0
box2d:              1.2.4
flixel:             6.2.0
flixel-addons:      4.0.2
flixel-ui:          2.6.5
flxanimate:         4.0.0
flixel-waveform:    2.1.2
grig.audio:         0.0.5
haxe-gif:           0.3.3
hscript:            2.7.0
hxaudio:            0.1.0
hxCodec:            3.0.2
hxdiscord_rpc:      1.3.0
hxtea:              1.2.0
linc_luajit:        git 0.0.6 (commit en `DEPENDENCIES.lock.json`)
linc_openal:        git (commit y submódulo en `DEPENDENCIES.lock.json`)
systools:           1.1.0
tjson:              1.4.0
```

**Dependencias transitivas** observadas (instaladas automáticamente):

```
format:             3.8.0
hscript-iris:       1.1.3
hxcpp:              4.3.2
layout:             1.2.1
lime:               8.3.2
newgrounds:         1.1.5
openfl:             9.5.2
SScript:            21.0.1
stb_ogg_sound:      0.0.2
TeaScript:          1.0.1
tink_core:          1.26.0
```

**Solo para desarrollo** (no van al build final):

```
flixel-tools, lime-samples
```

### Compilar

```bash
# Build de desarrollo (con consola de debug visible)
lime test windows -debug

# Build de release (sin consola, optimizado)
lime test windows -release

# Build limpio (si algo falla, o cambiaste Project.xml)
lime test windows -release -clean
```

---

## Cómo instalar mods

Chimera carga mods desde la carpeta `mods/` en la raíz del proyecto, con el
mismo formato que Psych Engine, Codename y V-Slice:

```
Chimera-Engine/
├── mods/
│   ├── MiMod/
│   │   ├── pack.json           (metadatos: nombre, autor, versión)
│   │   ├── songs/              (canciones y sus charts)
│   │   ├── characters/         (personajes)
│   │   ├── stages/             (escenarios)
│   │   ├── custom_events/      (scripts de eventos)
│   │   ├── custom_notetypes/   (tipos de notas custom)
│   │   ├── scripts/            (scripts globales)
│   │   └── shaders/            (shaders GLSL)
│   └── OtroMod/
└── bin/
```

Con acceso a internet, el motor también puede descargar mods portables desde
el gestor integrado. Esto puede fallar si los creadores del mod incluyen
ejecutables o si el engine no puede filtrar algunos archivos por falta de
información.

### Estructuras soportadas

- **Psych:** `mods/<mod>/songs/<canción>/<canción>.json` + `pack.json`
- **Codename:** `mods/<mod>/songs/<canción>/meta.json` + `charts/<dif>.json`
- **V-Slice:** `mods/<mod>/data/songs/<canción>/<canción>-metadata.json`

No hace falta convertir nada: Chimera detecta el formato automáticamente.

**Compatibilidad:** el motor busca ejecutar contenido de Psych, Codename,
Kade y V-Slice. El resultado depende de las funciones concretas que use cada
mod; no se garantiza que todos funcionen sin cambios.

---

## Capacidades del motor

### Compatibilidad de scripting

- **Lua completo** (con el fork de Nebula the Zorua de `linc_luajit`, el
  estándar de facto en la comunidad FNF).
- **HScript nativo**, compatible con la sintaxis que usan Psych y Codename
  (`create`/`update`, `onCreate`/`onUpdate`, etc.).
- **`.hxc`** (V-Slice) con soporte parcial.

### Rendimiento

Chimera incluye controles de coste para gameplay, scripts y efectos:

- **Tope de scripts configurable** (60 / 120 / 240 / 360 / sin límite). Los
  scripts no corren más veces por segundo de lo que el usuario elija, sin
  afectar el framerate de render.
- **Perfiles gráficos** Baja / Media / Alta / Ultra, además de ajustes
  visuales individuales.
- **Pool de partículas y micro-sprites** con límites por calidad.
- **Limpieza de texturas** con GPU Cache opcional.
- **Textos throttled a 30 Hz** para scripts que escriben texto cada frame.
- **EffectGuard:** desactiva automáticamente shaders que no tienen efecto
  visible (por ejemplo, filtros con uniforms neutros) para ahorrar pasadas
  de GPU.
- **EffectReport:** escribe un reporte en `crash/efectos_*.txt` con cada
  filtro que se desactiva, útil para diagnosticar mods pesados.
- **PerfProfiler (F10):** overlay con desglose por sección (update, draw,
  scripts, GC) para diagnosticar caídas de FPS.

### Ajustes de usuario

Todo accesible desde el menú **Opciones** dentro del juego:

- **Gameplay:** downscroll, middlescroll, ghost tapping, velocidad de scroll,
  offset de calibración, safe frames, health gain/loss, botplay, modo práctica.
- **Gráficos:** perfil Baja / Media / Alta / Ultra, antialiasing, shaders,
  GPU cache, modo memoria baja, trail de personajes, luces parpadeantes y
  zoom de cámara.
- **Audio:** volumen maestro, música, voces, hitsounds, música de pausa.
- **Sistema:** límite de FPS, contador de FPS y tope de scripts.
- **Controles:** todas las teclas reasignables (hasta 2 por acción).

### Atajos de debug (solo en build de desarrollo)

| Tecla | Función |
| ----- | ------- |
| F5    | Hot reload de scripts modificados |
| F7    | Draw simple (sin profiler) |
| F8    | Omitir filtros de cámara uno por uno |
| F9    | Cambiar modo de filtros (todo / sin camGame / sin camHUD / sin camOther / sin ninguna) |
| F10   | PerfProfiler: overlay con desglose de rendimiento |
| F11   | Pantalla completa (también en build normal, salvo que se desactive) |

### Bugs conocidos (v1.0.0)

- **Orden de callbacks en scripts múltiples:** cuando dos o más scripts
  manejan el mismo callback (`onCreatePost`, `onBeatHit`, etc.), el orden de
  ejecución puede no coincidir con el orden de carga (usa orden de hash
  interno). Afecta a pocos mods; en seguimiento.
- **V-Slice:** soporte parcial. Algunos scripts `.hxc` avanzados pueden no
  cargar. Los charts, stages y personajes básicos sí funcionan.
- **Modcharts con shaders de cámara muy complejos** pueden mostrar recortes
  en los bordes si la resolución no es 1280×720.
- **Discord Rich Presence** requiere que la app esté aprobada en el portal
  de desarrolladores de Discord. Si no aparece "Jugando a X", esperar la
  aprobación.
- **Hitches de GC esporádicos** en canciones con muchas asignaciones por
  frame. En seguimiento, mitigado parcialmente.

Si encontrás un bug nuevo, abrí un issue con:

1. Mod y canción exacta donde ocurre.
2. Qué esperabas y qué pasó.
3. Log de consola si es posible (`lime test windows -release` sin cerrar la
   ventana).

---

## Estado del proyecto

Chimera está en desarrollo activo. No está en versión 1.0 estable todavía;
`1.0.0` es la primera versión pública y puede haber bugs.

El desarrollo incluye pruebas con contenido de mods. Los mods y sus recursos
no forman parte de este repositorio.

### Roadmap

- Cerrar el orden de callbacks entre scripts múltiples.
- Ampliar el soporte de V-Slice (scripts `.hxc` completos).
- Sistema de guardado unificado (`ClientPrefs` + `Highscore` + `Mods` en una
  sola ruta).
- Reproducción de video multi-plataforma (hxCodec funciona en Windows, falta
  verificar Mac/Linux).
- Documentación de API para modders.

---

## Video y formatos compatibles

Los videos se reproducen con hxCodec y LibVLC 3.0.18 (VideoLAN, LGPL 2.1).
Para reducir el tamaño y no distribuir componentes GPL, la build de Windows
solo incluye 75 de los 364 plugins de VLC (de 130,7 MB a 26,8 MB), todos LGPL.
La lista está en `tools/vlc/vlc-plugins.txt`; el detalle por plugin y licencia,
en `licenses/vlc/PLUGINS.md`.

**Siguen funcionando** (archivos locales; probados con la build recortada):

- Video: `.mp4`/`.m4v` y `.mov` con H.264 o H.265, `.mkv`, `.webm` (VP8 y VP9),
  `.ogv` (Theora), `.avi` (MPEG-4), `.flv`, `.wmv`, MPEG-TS (`.ts`) y MPEG-PS
  (`.mpg`).
- Audio dentro del video: AAC, MP3, Vorbis, Opus, AC-3 y PCM.
- Archivos de solo audio: `.m4a` (AAC), `.mp3`, `.ogg` (Vorbis y Opus),
  `.flac` y `.wav`.

Es lo que usan los mods habituales: mp4 con H.264 y AAC. H.264 y H.265 pueden
decodificarse en la GPU (D3D11VA o DXVA2).

**Ya no funcionan:**

- Videos por red o streaming (`http://`, `rtsp://`, HLS/DASH) y discos
  (DVD, Blu-ray, CD de audio).
- Subtítulos dentro del video y el texto en pantalla de VLC.
- AV1 (`dav1d`), los formatos de nicho de VLC (RealMedia, Musepack, módulos
  tracker, MIDI, chiptunes) y la grabación o conversión de video.

**Restaurar un plugin para un mod:**

1. Busca el plugin en `licenses/vlc/PLUGINS.md` (por ejemplo `codec/dav1d`
   para AV1 o `codec/subsdec` + `text_renderer/freetype` para subtítulos).
2. Añade una línea `carpeta/nombre` a `tools/vlc/vlc-plugins.txt`.
3. Recompila (`lime build windows -release`). Al terminar, la build vuelve a
   copiar el VLC completo de hxCodec y deja solo los plugins de la lista.

Sin recompilar, también se puede copiar el archivo
`plugins/<carpeta>/lib<nombre>_plugin.dll` desde
`<haxelib>/hxCodec/3,0,2/project/vlc/dll/Windows/plugins` (o desde un VLC
3.0.18 de 64 bits) a la carpeta `plugins` del juego. Los plugins GPL están
marcados en `PLUGINS.md`: no los redistribuyas con Chimera sin cumplir la GPL.

---
## Créditos

Chimera existe gracias a mucho trabajo de terceros. Ver **`CREDITS.md`** para
la lista completa de motores, librerías y atribuciones.

---

## Qué incluye este repositorio (v1)

- `source/`: código del motor.
- `assets/`: recursos mínimos para arrancar (menús, notas, sonidos, fuentes y
  un escenario por defecto). No trae personajes, semanas ni canciones de
  Friday Night Funkin'.
- `art/`: logotipo e iconos de Chimera.
- `licenses/`: textos de licencia que acompañan al ejecutable, incluidas las
  fuentes Road Rage (SIL OFL 1.1), VCR OSD Mono y LibVLC (LGPL 2.1).
- `tools/vlc/`: lista de plugins de VLC que lleva la build y el script que la
  aplica.

No incluye la carpeta `mods/` ni builds (`bin/`, `export/`). Para jugar hay
que añadir mods propios en `mods/`.

---

## Licencia

El código propio de Chimera y sus assets propios están bajo **MIT** (ver
`LICENSE.md`). El nombre y el logotipo identifican al proyecto y no deben
usarse para presentar otro proyecto como Chimera.

- `THIRD_PARTY_NOTICES.md`: código derivado de Psych Engine y Codename Engine
  (Apache 2.0, texto en `LICENSE-APACHE-2.0`), assets de terceros y
  bibliotecas nativas.
- `CREDITS.md`: créditos de motores, librerías y assets, y la diferencia
  entre código adaptado e implementación compatible.

Friday Night Funkin' pertenece a The Funkin' Crew, Inc. Chimera es un proyecto
independiente, no oficial y sin relación con sus autores.

---

## Contacto

- **Repo:** https://github.com/steph-TCE-lab/Chimera-Engine
- **Issues:** usar la pestaña Issues del repo.
