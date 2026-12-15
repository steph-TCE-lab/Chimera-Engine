# LibVLC 3.0.18 (VideoLAN)

Chimera reproduce video con hxCodec 3.0.2, que trae LibVLC 3.0.18 para Windows x64
(`libvlc.dll` y `libvlccore.dll`, versión de archivo 3.0.18.0, "Copyright © 1996-2022
VideoLAN and VLC Authors").

- **Autores:** VideoLAN y los autores de VLC — https://www.videolan.org/
- **Licencia:** GNU Lesser General Public License 2.1 o posterior. El texto está en
  `COPYING.LIB.txt`, copiado sin cambios de
  https://code.videolan.org/videolan/vlc/-/raw/3.0.18/COPYING.LIB
- **Código fuente de esta versión exacta:**
  - Etiqueta 3.0.18: https://code.videolan.org/videolan/vlc/-/tree/3.0.18
  - Tarball: https://download.videolan.org/pub/videolan/vlc/3.0.18/vlc-3.0.18.tar.xz
  - Binarios oficiales de los que provienen estas DLL: https://download.videolan.org/pub/videolan/vlc/3.0.18/win64/
  - Bibliotecas de terceros que VLC enlaza dentro de los plugins (FFmpeg/libavcodec 58.134.100,
    mpg123, libvorbis, libopus, libFLAC, speexdsp…): sus versiones y parches están en
    `contrib/src/` del tarball, y las fuentes que usa VideoLAN están en
    https://download.videolan.org/pub/videolan/contrib/

Chimera no modifica ninguna de estas bibliotecas: las DLL distribuidas son idénticas
byte a byte a las de hxCodec 3.0.2 (ver `../manifests/windows-hxcodec-vlc-payload.json`).
Se pueden reemplazar por otra build compatible de LibVLC 3.0.x poniendo las DLL junto a
`ChimeraEngine.exe`.

## Recorte

El paquete solo incluye los 75 plugins necesarios para video y audio locales, todos con
licencia LGPL-2.1-or-later. Se quitaron los 34 plugins GPL y los LGPL que el juego no usa.
`PLUGINS.md` lista cada plugin conservado y quitado con su licencia. La lista que aplica
la compilación está en `tools/vlc/vlc-plugins.txt` del código fuente de Chimera.
