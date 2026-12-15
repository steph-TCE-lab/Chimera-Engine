# Créditos y atribuciones

Chimera Engine es un proyecto que combina código propio, implementaciones
independientes de compatibilidad, sistemas desarrollados tomando otros
motores como referencia y librerías de terceros.

Este documento identifica los proyectos utilizados como referencia,
compatibilidad o dependencia y sus respectivas licencias.

**Última actualización:** 2026-12-12

> **IMPORTANTE:** La licencia MIT de Chimera Engine cubre únicamente el
> código original escrito para Chimera que no constituya código derivado de
> un componente de terceros. Las licencias de terceros permanecen vigentes
> para sus respectivos componentes.

---

## Chimera Engine

- **Creado por:** m28KING
- **Asistencia de desarrollo:** Claude (Anthropic)
- **Licencia del código original:** MIT
- **Repositorio:** https://github.com/steph-TCE-lab/Chimera-Engine

El código desarrollado específicamente para Chimera Engine por m28KING se
distribuye bajo la licencia MIT, salvo que se indique expresamente lo
contrario.

La existencia de una implementación compatible con una API, formato o
comportamiento de otro motor no significa por sí misma que el código de ese
motor haya sido incorporado a Chimera.

---

## Motores de referencia y compatibilidad

Chimera implementa sistemas de compatibilidad destinados a permitir que
mods y contenido creados para diferentes motores de Friday Night Funkin'
puedan funcionar dentro de Chimera.

Cuando una característica fue implementada de forma independiente, el
proyecto correspondiente se identifica como **referencia de compatibilidad**
y no como código incorporado.

Cuando exista código fuente de terceros adaptado o incorporado directamente,
deben conservarse las condiciones de licencia correspondientes.

La atribución fuente por archivo, los archivos de referencia y el nivel de
evidencia están en [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md). Una API,
un nombre de clase o un comportamiento compatible no se consideran por sí
solos prueba de código copiado.

### Psych Engine

- **Autor:** ShadowMario y colaboradores
- **Repositorio:** https://github.com/ShadowMario/FNF-PsychEngine
- **Licencia:** Apache License 2.0

Chimera implementa compatibilidad con características de Psych Engine,
incluyendo:

- API de Lua
- HScript
- sistema de mods
- sistema de eventos
- Note Types
- Chart Editor
- movimiento de cámara
- sistema de ratings
- sustains
- comportamientos de gameplay
- otras funciones de compatibilidad

La compatibilidad puede estar implementada mediante código propio de
Chimera.

Cuando se distribuya código que constituya una adaptación o derivación
directa del código de Psych Engine, deberán conservarse los avisos y
condiciones exigidos por Apache License 2.0.

**Licencia:**
https://github.com/ShadowMario/FNF-PsychEngine/blob/main/LICENSE

Los archivos de Chimera identificados como adaptaciones de Psych y sus rutas
fuente concretas se listan en `THIRD_PARTY_NOTICES.md`. Se incluye una copia
de Apache License 2.0 en `LICENSE-APACHE-2.0`.

---

### Codename Engine

- **Autores:** CodenameCrew y colaboradores
- **Repositorio:** https://github.com/CodenameCrew/CodenameEngine
- **Licencia:** Apache License 2.0

Chimera implementa compatibilidad con características del ecosistema de
Codename Engine, incluyendo:

- `modchart.xml`
- HScript extendido
- XML de stages
- XML de personajes
- `CustomShader`
- `FunkinShader`
- `ScriptedClass`
- APIs y comportamientos compatibles

La compatibilidad puede utilizar implementaciones independientes
desarrolladas para Chimera.

Los componentes derivados directamente del código de Codename Engine
conservan las condiciones de Apache License 2.0.

**Licencia:**
https://github.com/CodenameCrew/CodenameEngine/blob/main/LICENSE

La atribución por archivo de las adaptaciones identificadas de Codename se
documenta en `THIRD_PARTY_NOTICES.md`. La presencia de adaptadores de API no
implica que todos los archivos de `chimera.codename` deriven de Codename.

---

### Kade Engine

- **Autor:** KadeDev y colaboradores
- **Repositorio:** https://github.com/KadeDev/Kade-Engine
- **Licencia:** Apache License 2.0

Chimera implementa compatibilidad con conceptos y APIs de modcharts de Kade
Engine, incluyendo comportamientos relacionados con actores como:

- `setActorX`
- `tweenActorProperty`
- `getRenderedNote*`

Estas características pueden estar implementadas de forma independiente
dentro de Chimera.

Si se incorpora código derivado directamente de Kade Engine, deben
conservarse sus avisos y condiciones de Apache License 2.0.

**Licencia:**
https://github.com/KadeDev/Kade-Engine/blob/stable/LICENSE

---

### Leather Engine

- **Autor:** Leather128 y colaboradores
- **Repositorio:** https://github.com/Leather128/LeatherEngine
- **Licencia del proyecto de referencia:** GNU General Public License v3.0

Chimera implementa un sistema de compatibilidad basado en el comportamiento,
conceptos y APIs públicas asociados con Leather Engine.

El sistema Leather de Chimera fue implementado de forma independiente
después de investigar y estudiar el funcionamiento del sistema utilizado
por Leather.

Chimera no declara que el código original de su implementación Leather sea
código copiado o portado directamente desde Leather Engine.

La referencia a Leather Engine en este documento existe para atribución y
para identificar el origen conceptual de la compatibilidad implementada.

**Advertencia legal:** Leather Engine se distribuye bajo GPL-3.0, una
licencia copyleft fuerte. Si en el futuro se incorpora código fuente
derivado directamente de Leather Engine, ese código quedará sujeto a
GPL-3.0 y deberá conservar sus avisos y condiciones. La reimplementación
independiente de comportamiento y APIs no constituye, por sí misma,
código derivado; sin embargo, se recomienda una revisión externa antes de
distribuir binarios.

**Licencia del proyecto de referencia:**
https://github.com/Leather128/LeatherEngine

---

### Voiid Chronicles

Voiid Chronicles fue utilizado durante el desarrollo como contexto y
referencia práctica para investigar determinados comportamientos
relacionados con Leather.

No se declara código de Voiid Chronicles como código incorporado a Chimera
Engine.

La implementación del sistema Leather de Chimera se realizó de forma
independiente.

Por lo tanto, Voiid Chronicles no se identifica como una dependencia de
runtime de Chimera. Su mención aquí es únicamente como agradecimiento por
servir de referencia durante la investigación de compatibilidad.

---

### Friday Night Funkin' / V-Slice

- **Autor:** The Funkin' Crew, Inc. y colaboradores
- **Repositorio:** https://github.com/FunkinCrew/Funkin
- **Licencia del código fuente:** Apache License 2.0

Chimera implementa compatibilidad parcial con el formato y los sistemas de
V-Slice, incluyendo características como:

- charts con notas `{t,d,l,k}`
- stages con `props`
- personajes con `renderType`
- scripts `.hxc`

Algunas características avanzadas de V-Slice pueden no estar implementadas.

La licencia del código fuente no debe interpretarse como una licencia de los
assets originales de Friday Night Funkin'. Los assets y demás contenidos
distribuidos por The Funkin' Crew pueden estar sujetos a condiciones
diferentes.

**Licencia del código:**
https://github.com/FunkinCrew/Funkin/blob/main/LICENSE.md

---

## Assets

### Propios de Chimera (m28KING)

- Logotipo, icono y emblema animado del splash (`art/`, `assets/images/chimeraLogo.png`,
  `assets/images/chimeraIcon.png`, `assets/images/splash/`).
- Alfabeto (`alphabet.png` / `alphabet.xml`), con los mismos nombres de
  animación que el formato de Psych para que los mods sigan funcionando.
- Flechas de notas (`NOTE_assets.png`, `note.png`), ratings y cuenta atrás en
  estilo grafiti (`rating_*.png`, `ready.png`, `set.png`, `go.png`).
- Iconos de vida (`icon-face.png`, `icon-unknown.png`) y barras de HUD.
- Fondos de menús, editores, game over y escenario por defecto.
- Barra de vida (`healthBar.png`).
- Sonidos del motor: menú (`chimeraScroll`, `chimeraConfirm`, `chimeraCancel`),
  cuenta atrás, splash, rango, muerte y clic de editor.
- Sonidos de fallo (`missnote1-3.ogg`) y sonido de impacto (`hitsound.ogg`).
- Música de menú, pausa, tienda y game over (`gameOver.ogg`).
- Pistas de música `freakyMenu.ogg`, `breakfast.ogg`, `Tea Time.ogg`, `pause.ogg`,
  `shop.ogg` y `menu.ogg`.
- Shaders `dof.frag` y `sharpen.frag`, escenario por defecto y datos de configuración.
- Layout multikey (`source/chimera/backend/MultikeyLayoutData.hx`) y GLSL de
  `source/chimera/backend/LegacyShaderEffects.hx`. La API `add*Effect` usa nombres
  de forks de Psych solo por compatibilidad.

Los nombres clásicos `scrollMenu`, `confirmMenu` y `cancelMenu` siguen
funcionando como alias para los mods que los usan sin incluir su propio
archivo.

### De terceros

| Asset | Autor | Licencia |
| --- | --- | --- |
| Fuente Road Rage (`HTF.ttf`) | The Road Rage Project Authors / Robert E. Leuschke | SIL OFL 1.1 |
| Fuente VCR OSD Mono (`vcr.ttf`) | Riciery Leal (MrManet) | "100% Free" según dafont |

El detalle por archivo está en `THIRD_PARTY_NOTICES.md`.

---

## Librerías y dependencias

Las siguientes librerías forman parte del entorno técnico utilizado por
Chimera. Cada dependencia conserva su propia licencia.

Las versiones indicadas se observaron en el entorno local el 2026-11-06.
`Project.xml` fija las versiones de las dependencias directas publicadas;
`DEPENDENCIES.lock.json` registra el toolchain, las versiones transitivas y los
commits exactos de los bindings Git, que Haxelib no resuelve mediante un
atributo `version`. Las bibliotecas nativas de LibVLC/OpenAL aún dependen del
paquete de runtime seleccionado para cada plataforma.

### Haxe

- **Proyecto:** Haxe
- **Repositorio:** https://github.com/HaxeFoundation/haxe
- **Versión observada:** 4.3.7

Haxe utiliza diferentes licencias dependiendo del componente:

- **Compilador de Haxe:** GPL-2.0-or-later
- **Biblioteca estándar de Haxe:** MIT

Por esta razón, Haxe no debe describirse simplemente como un proyecto
completamente MIT.

**Repositorio:**
https://github.com/HaxeFoundation/haxe

---

### HaxeFlixel

- **Repositorio:** https://github.com/HaxeFlixel/flixel
- **Versión utilizada:** 6.2.0
- **Licencia:** MIT

---

### OpenFL

- **Repositorio:** https://github.com/openfl/openfl
- **Versión utilizada:** 9.5.2
- **Licencia:** MIT

---

### Lime

- **Repositorio:** https://github.com/openfl/lime
- **Versión utilizada:** 8.3.2
- **Licencia:** MIT

---

### hxcpp

- **Repositorio:** https://github.com/HaxeFoundation/hxcpp
- **Versión utilizada:** 4.3.2
- **Licencia:** BSD

hxcpp debe conservar sus avisos y condiciones de licencia correspondientes.

**Licencia:**
https://github.com/HaxeFoundation/hxcpp/blob/master/LICENSE.txt

El build Windows Release limpio compiló además estas bibliotecas vendorizadas
por hxcpp 4.3.2 dentro del ejecutable:

- **PCRE2 10.42:** BSD.
- **mbedTLS 2.9.0:** Apache-2.0.
- **zlib 1.2.11:** licencia zlib.

Sus avisos deben acompañar la distribución binaria además de la licencia BSD
de hxcpp.

---

### linc_luajit

- **Proyecto:** linc_luajit
- **Fork utilizado:** Nebula the Zorua
- **Repositorio:** https://github.com/nebulazorua/linc_luajit
- **Versión instalada:** 0.0.6 (el `haxelib.json` del fork informa esta versión)
- **Licencia:** MIT

Debe conservarse el LICENSE del fork exacto utilizado por Chimera si se
distribuye una copia del mismo.

**Nota:** El fork de Nebula the Zorua es el estándar de facto en la
comunidad de modding de FNF. El repositorio original está archivado, pero
su uso es intencional y crítico para la compatibilidad con mods reales.

---

### hscript

- **Repositorio:** https://github.com/HaxeFoundation/hscript
- **Versión utilizada:** 2.7.0
- **Licencia:** MIT

---

### hxCodec

- **Repositorio:** https://github.com/polybiusproxy/hxCodec
- **Versión utilizada:** 3.0.2
- **Licencia:** Mozilla Public License 2.0 (MPL-2.0)

hxCodec no debe identificarse como MIT.

El proyecto utiliza componentes adicionales, incluyendo LibVLC, que pueden
tener sus propias condiciones de licencia.

hxCodec 3.0.2 incluye LibVLC 3.0.18 para Windows. Chimera distribuye
`libvlc.dll`, `libvlccore.dll` y 75 de sus 364 plugins, todos LGPL 2.1 o
posterior; el resto se quita al compilar (`tools/vlc/vlc-plugins.txt`).

### LibVLC (VideoLAN)

- **Autores:** VideoLAN y los autores de VLC — https://www.videolan.org/
- **Versión utilizada:** 3.0.18 (Windows x64, sin modificar)
- **Licencia:** GNU LGPL 2.1 o posterior (`licenses/vlc/COPYING.LIB.txt`)
- **Código fuente:** https://download.videolan.org/pub/videolan/vlc/3.0.18/vlc-3.0.18.tar.xz

La licencia de cada plugin y los enlaces a las fuentes de sus bibliotecas
están en `licenses/vlc/`.

**Repositorio:**
https://github.com/polybiusproxy/hxCodec

---

### flxanimate

- **Proyecto:** FlxAnimate
- **Repositorio:** https://github.com/HaxeFlixel/flxanimate
- **Versión utilizada:** 4.0.0
- **Licencia:** MIT

Debe conservarse el LICENSE del repositorio o fork exacto utilizado por
Chimera.

---

### flixel-addons

- **Repositorio:** https://github.com/HaxeFlixel/flixel-addons
- **Versión utilizada:** 4.0.2
- **Licencia:** MIT

---

### flixel-ui

- **Repositorio:** https://github.com/HaxeFlixel/flixel-ui
- **Versión utilizada:** 2.6.5
- **Licencia:** MIT

**Licencia:**
https://github.com/HaxeFlixel/flixel-ui/blob/master/LICENSE.md

---

### flixel-waveform

- **Repositorio:** https://github.com/ACrazyTown/flixel-waveform
- **Versión utilizada:** 2.1.2
- **Licencia:** MIT

---

### haxe-gif

- **Repositorio:** https://github.com/fbricker/haxe-gif
- **Versión utilizada:** 0.3.3
- **Licencia:** MIT

---

### tjson

- **Repositorio:** https://github.com/martamius/TJSON
- **Versión utilizada:** 1.4.0
- **Licencia:** BSD

tjson no debe identificarse como MIT.

---

### hxtea

- **Repositorio:** https://github.com/andyli/hxtea
- **Versión utilizada:** 1.2.0
- **Licencia:** BSD (`haxelib.json` local)

hxtea es una implementación de TEA (Tiny Encryption Algorithm) en Haxe,
utilizada por Chimera para funciones de cifrado/hash.

---

### hxdiscord_rpc

- **Proyecto:** hxdiscord_rpc
- **Repositorio:** https://github.com/MAJigsaw77/hxdiscord_rpc
- **Versión utilizada:** 1.3.0
- **Licencia:** MIT (`haxelib.json` local)

La licencia del wrapper concreto debe verificarse independientemente del
SDK o biblioteca de Discord RPC que utilice.

La copia local confirma MIT también para el código fuente de Discord RPC.
RapidJSON se compila desde sus cabeceras; su `license.txt` indica MIT para el
código fuente, con componentes de terceros separados. La licencia JSON del
archivo corresponde a `bin/jsonchecker`, que no está en el árbol de cabeceras
usado por `Build.xml`.

---

### systools

- **Repositorio:** https://github.com/waneck/systools
- **Versión utilizada:** 1.1.0
- **Licencia:** GNU Lesser General Public License 2.1 (LGPL-2.1)

systools no debe identificarse como MIT.

El paquete local incluye `systools.ndll` para Windows/Neko bajo LGPL-2.1.
Que el archivo exista en Haxelib no demuestra que forme parte del ejecutable
Windows C++ de Chimera; el contenido del build debe verificarse aparte.

---

### grig.audio

- **Repositorio:** https://github.com/FunkinCrew/grig.audio
- **Versión utilizada:** 0.0.5
- **Licencia:** MIT

---

### hxaudio

- **Repositorio:** https://github.com/corecathx/hxaudio
- **Versión utilizada:** 0.1.0
- **Licencia:** MIT

hxaudio puede depender de otras bibliotecas. Las licencias de dichas
dependencias deben conservarse independientemente.

---

### linc_openal

- **Repositorio:** https://github.com/snowkit/linc_openal
- **Versión observada:** Git `0.0.0`; SHA fijado en `DEPENDENCIES.lock.json`
- **Licencia del binding:** MIT (`LICENSE.md` local)

linc_openal es un binding para OpenAL. Las bibliotecas nativas utilizadas
en cada plataforma pueden tener sus propias licencias y avisos.

Por este motivo, la licencia del binding no debe utilizarse para describir
automáticamente la licencia de OpenAL/OpenAL Soft.

La copia local usa OpenAL Soft en Windows; el `COPYING` incluido en el
checkout de `linc_openal` declara la GNU Library General Public License
versión 2. El proyecto también contiene el runtime Android `openal-android`,
con licencia LGPL-3.0. Son componentes distintos: conservar el MIT del
binding no reemplaza los avisos ni las condiciones de los runtimes.

En el build limpio, `lime.ndll` coincide con el binario de Lime 8.3.2 instalado
y contiene cadenas de OpenAL Soft; ni ese módulo ni el EXE importan
`OpenAL32.dll`. El paquete local de Lime no aporta evidencia suficiente para
confirmar la versión, fuente y modo de enlace del OpenAL que usa. El informe y
la evidencia binaria están en `licenses/manifests/` y
`CHE_AR/_notas/NATIVE_LIBRARY_LICENSE_AUDIT_CLEAN_BUILD_r508.md`; este punto
sigue abierto para distribución.

El binding `linc_luajit` y el runtime LuaJIT incluido en su carpeta `lib`
declaran MIT. `COPYRIGHT` también conserva la atribución y licencia de Lua
(PUC-Rio), igualmente MIT.

---

### actuate

- **Proyecto:** Actuate
- **Repositorio:** https://github.com/jgranick/actuate
- **Versión utilizada:** 1.9.0
- **Licencia:** MIT

---

### box2d

- **Repositorio:** http://github.com/jgranick/box2d
- **Versión utilizada:** 1.2.4
- **Licencia:** MIT

La distribución Haxe conserva las atribuciones correspondientes al código
original de Box2D.

---

## Resumen de licencias

| Componente                              | Licencia                               |
| --------------------------------------- | -------------------------------------- |
| Código original de Chimera              | MIT                                    |
| Psych Engine                            | Apache License 2.0                     |
| Codename Engine                         | Apache License 2.0                     |
| Kade Engine (referencia de compatibilidad) | Sin código atribuido en esta auditoría |
| Leather Engine (referencia)             | GPL-3.0                                |
| Voiid Chronicles                        | Referencia, sin código incorporado     |
| V-Slice (referencia de compatibilidad)  | Sin código atribuido en esta auditoría |
| Haxe compiler                           | GPL-2.0-or-later                       |
| Haxe stdlib                             | MIT                                    |
| HaxeFlixel 6.2.0                        | MIT                                    |
| OpenFL 9.5.2                            | MIT                                    |
| Lime 8.3.2                              | MIT                                    |
| hxcpp 4.3.2                             | BSD                                    |
| linc_luajit 0.0.6 (fork Nebula, Git)    | MIT                                    |
| hscript 2.7.0                           | MIT                                    |
| hxCodec 3.0.2                           | MPL-2.0                                |
| LibVLC 3.0.18 (75 plugins)              | LGPL-2.1-or-later                      |
| flxanimate 4.0.0                        | MIT                                    |
| flixel-addons 4.0.2                     | MIT                                    |
| flixel-ui 2.6.5                         | MIT                                    |
| flixel-waveform 2.1.2                   | MIT                                    |
| haxe-gif 0.3.3                          | MIT                                    |
| tjson 1.4.0                             | BSD                                    |
| hxtea 1.2.0                             | BSD                                    |
| hxdiscord_rpc 1.3.0                     | MIT                                    |
| systools 1.1.0                          | LGPL-2.1                               |
| grig.audio 0.0.5                        | MIT                                    |
| PortAudio (dentro de grig.audio 0.0.5)  | Licencia permisiva tipo MIT; texto en `licenses/portaudio/LICENSE.txt` |
| hxaudio 0.1.0                           | MIT                                    |
| linc_openal                             | MIT (binding); runtime OpenAL pendiente de procedencia exacta |
| actuate 1.9.0                           | MIT                                    |
| box2d 1.2.4                             | MIT                                    |

---

## Dependencias transitivas

Las siguientes librerías no se declaran directamente en `Project.xml`, pero
se instalan como dependencias de otras. También conservan sus licencias
originales.

- `format` 3.8.0
- `hscript-iris` 1.1.3
- `hxcpp` 4.3.2
- `layout` 1.2.1
- `lime` 8.3.2
- `newgrounds` 1.1.5
- `openfl` 9.5.2
- `SScript` 21.0.1
- `stb_ogg_sound` 0.0.2
- `TeaScript` 1.0.1
- `tink_core` 1.26.0

Si Chimera utiliza directamente alguna de estas librerías (por ejemplo,
`SScript` o `TeaScript` para compatibilidad con otros engines), deberían
declararse en `Project.xml` y documentarse con su licencia correspondiente.

---

## Distribución de licencias

El directorio `licenses/` contiene copias de los textos verificados para las
versiones locales fijadas y se copia junto al juego en builds no web. Incluye
también los avisos MIT/Apache de Chimera y los manifiestos SHA-256 de los
artefactos nativos revisados. `licenses/README.md` explica el alcance y los
puntos aún abiertos.

La licencia MIT de Chimera no reemplaza ni relicencia las licencias de
terceros. El runtime VLC distribuido se limita a componentes LGPL; su texto,
crédito y enlaces a la fuente están en `licenses/vlc/`.

---

## Compatibilidad e implementación independiente

La implementación de una API compatible no implica necesariamente que el
código fuente del proyecto original haya sido utilizado.

Chimera puede implementar de forma independiente comportamientos,
estructuras, APIs y formatos necesarios para ejecutar contenido creado para
otros motores.

Cuando se haya utilizado código fuente de terceros, ese código debe
identificarse y conservar su licencia correspondiente.

Esta distinción es especialmente importante para Leather Engine: Chimera
utiliza Leather como referencia de compatibilidad, pero el sistema Leather
de Chimera fue implementado independientemente.

---

## Agradecimientos

Chimera Engine agradece a:

- ShadowMario y colaboradores de Psych Engine.
- CodenameCrew y colaboradores de Codename Engine.
- KadeDev y colaboradores de Kade Engine.
- Leather128 y colaboradores de Leather Engine.
- TheZoroForce240 y colaboradores de Voiid Chronicles como referencia
  durante la investigación de compatibilidad.
- The Funkin' Crew, Inc. y colaboradores de Friday Night Funkin'.
- Haxe Foundation.
- HaxeFlixel.
- OpenFL.
- Lime.
- Los autores y colaboradores de todas las librerías utilizadas.
- La comunidad de modding de Friday Night Funkin'.
- Los testers y colaboradores de Chimera Engine.

---

*Última actualización: 2026-12-12*
