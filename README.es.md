# motion-delivery

**[English](README.md)** · [Prueba de vídeo transparente](https://soylepanke.github.io/motion-delivery/) · [Hoja de ruta](ROADMAP.md)

Siete scripts de ffmpeg para el último paso de todo proyecto de motion: entregarlo. Cubren:
- loops para la cabecera de una web;
- vídeo con transparencia que funciona en todos los navegadores;
- GIF y WebP animado;
- secuencias de imágenes;
- exportaciones para Reels, TikTok, Shorts, YouTube y LinkedIn.

**El hueco que llena.** Una animación preciosa puede acabar como:
- un GIF de 40 MB;
- una cabecera con un recuadro negro donde debía haber transparencia;
- un Reel que la plataforma destroza por un frame rate o unas etiquetas de color equivocados.

Los ajustes correctos de ffmpeg existen, pero están repartidos en respuestas de foros, cambian con cada versión de los navegadores y es fácil equivocarse por poco. Estos scripts llevan los ajustes incorporados, se comprueban solos con vídeos sintéticos en CI y explican sus decisiones.

<p align="center"><a href="https://soylepanke.github.io/motion-delivery/"><img src="docs/preview.webp" alt="Un rótulo transparente reproduciéndose sobre un fondo en movimiento" width="100%"></a></p>

## Úsalo en menos de un minuto

```bash
brew install ffmpeg webp          # Linux: sudo apt install ffmpeg webp
git clone https://github.com/soylepanke/motion-delivery
export PATH="$PWD/motion-delivery/bin:$PATH"

md-hero render.mov --width 1920          # hero.mp4 + hero.webm + póster
md-alpha logo.mov                        # logo.webm + logo.mov (con alfa) + el fragmento <video>
md-social pieza.mov reels --fit blur     # subida de 1080×1920 para Instagram
```

Todos los scripts tienen `--help`. Son Bash normal (funcionan con el bash 3.2 que trae macOS) y solo necesitan ffmpeg.

## Scripts

| Script | Entrada | Salida |
| --- | --- | --- |
| [`md-hero`](bin/md-hero) | cualquier vídeo | MP4 (H.264, sin audio, faststart) + WebM (VP9, o AV1 con `--av1`) + póster JPG |
| [`md-alpha`](bin/md-alpha) | ProRes 4444, secuencia PNG… | WebM VP9 con alfa + HEVC con alfa (macOS) + fragmento HTML |
| [`md-sheet`](bin/md-sheet) | cualquier vídeo | hoja de contacto PNG de 4 × 3 con marcas de tiempo para revisión (requiere `drawtext`, ver `md-sheet --help`) |
| [`md-gif`](bin/md-gif) | cualquier vídeo | GIF con paleta propia (`palettegen` / `paletteuse`); conserva la transparencia |
| [`md-webp`](bin/md-webp) | cualquier vídeo | WebP animado, con o sin pérdida |
| [`md-seq2vid`](bin/md-seq2vid) | `frame_%04d.png` o `"frames/*.png"` | MP4 H.264, o ProRes 4444 si los PNG tienen alfa |
| [`md-vid2seq`](bin/md-vid2seq) | cualquier vídeo | fotogramas PNG (con alfa) o JPG, con rango y fps |
| [`md-social`](bin/md-social) | vídeo + preset | subida H.264/AAC, reencuadrada con recorte, bandas o fondo desenfocado |

## Vídeo con transparencia

No hay un único archivo que conserve la transparencia en todos los navegadores:

| | WebM VP9 con alfa | HEVC con alfa |
| --- | --- | --- |
| Chrome, Edge, Firefox (escritorio) | ✓ | — |
| Safari (macOS, iOS) | lo reproduce, pero **sin** alfa | ✓ (Safari 13+, macOS 10.15+, iOS 13+) |

Por eso `md-alpha` genera los dos y escribe este fragmento. **El HEVC va primero**; si no, Safari elige el WebM y pierde el alfa:

```html
<video autoplay muted loop playsinline>
  <source src="logo.mov"  type='video/quicktime; codecs="hvc1.1.6.H120.b0"'>
  <source src="logo.webm" type='video/webm; codecs="vp09.00.41.08"'>
</video>
```

Lo que sigue abierto a 30 de noviembre de 2026:
- WebKit arregló el alfa de VP9 el 10 de noviembre de 2026 ([bug 275908](https://bugs.webkit.org/show_bug.cgi?id=275908)), pero ningún Safari estable lo incluye todavía.
- En Windows, Chrome y Edge pueden decodificar HEVC por hardware: podrían elegir el `.mov` y mostrarlo sin alfa. Está reportado, pero no confirmado.
- AV1 no tiene canal alfa en los navegadores.
- El HEVC con alfa necesita el codificador VideoToolbox de Apple, así que solo se puede generar en un Mac. En Linux, `md-alpha` genera solo el WebM.

Si tiene que verse idéntico en todas partes, usa **stacked alpha**: el color y el alfa en un vídeo normal, recompuestos con WebGL. Lo explica el artículo de Jake Archibald [Video with alpha transparency on the web](https://jakearchibald.com/2024/video-with-transparency/), junto con el elemento [`stacked-alpha-video`](https://www.npmjs.com/package/stacked-alpha-video). Está en la [hoja de ruta](ROADMAP.md).

Prueba tu navegador en **[soylepanke.github.io/motion-delivery](https://soylepanke.github.io/motion-delivery/)**: te dice qué archivo ha elegido y si se ve el fondo a través del vídeo.

## Presets para redes

`md-social --list` los muestra todos. Están en [`presets/social.conf`](presets/social.conf), una línea por preset, así que es fácil actualizarlos.

| Preset | Tamaño | fps | Notas |
| --- | --- | --- | --- |
| `reels` | 1080×1920 | 30 | MP4/MOV, H.264, AAC de 128 kbps o más. A partir de 3 min no se recomienda a quien no te sigue |
| `tiktok` | 1080×1920 | 30 | H.264 recomendado, de 23 a 60 fps |
| `shorts` | 1080×1920 | 30 | Vertical o cuadrado, hasta 3 minutos |
| `youtube` / `youtube-60` / `youtube-4k` | 1920×1080 / 1920×1080 / 3840×2160 | 30 / 60 / 30 | Bitrate máximo según la tabla de YouTube: 8, 12 y 45 Mbps; AAC estéreo a 384 kbps y 48 kHz |
| `linkedin-landscape` / `-square` / `-portrait` | 1920×1080 / 1080×1080 / 1080×1350 | 30 | Publicaciones: de 10 a 60 fps, hasta 30 Mbps, de 3 s a 15 min. Los anuncios piden menos de 30 fps |

Todas las exportaciones usan:
- H.264 High y yuv420p, con etiquetas de color BT.709;
- GOP cerrado de medio segundo y 2 B-frames;
- AAC estéreo a 48 kHz y faststart.

Si el original no tiene audio, se añade una pista silenciosa.

**Comprobado el 30 de noviembre de 2026** en las páginas oficiales enlazadas en el [README en inglés](README.md#social-presets).
- **Instagram y TikTok:** solo se pudieron leer sus páginas de anuncios y de desarrolladores. Los límites de las publicaciones normales (duración máxima y tamaño) están **por verificar** en las apps.
- **Actualizaciones:** las plataformas cambian a menudo; si ves un cambio, abre un issue.

## ¿Qué formato uso? Guía de decisión

| Necesitas… | Usa | Por qué |
| --- | --- | --- |
| Movimiento de interfaz: hovers, entradas, transiciones de página | **CSS** (mira [web-motion-recipes](https://github.com/soylepanke/web-motion-recipes)) | No descarga archivos, es nítido a cualquier tamaño, respeta el movimiento reducido y se cambia fácil |
| Una ilustración vectorial animada en After Effects, ligera y nítida | **Lottie / dotLottie** | Formas y keyframes como datos, dibujados por un reproductor. dotLottie es el paquete comprimido. No todos los efectos de AE se exportan |
| Animación vectorial interactiva: estados, input, lógica | **Rive** | Su runtime reproduce máquinas de estados que reaccionan al usuario. Se diseña en el editor de Rive |
| Imagen real, 3D, partículas, grano, cualquier cosa rasterizada | **Vídeo** (`md-hero`) | Cualquier acabado, peso predecible y sin runtime. No es interactivo y tiene resolución fija |
| Lo mismo, sobre un fondo que no controlas | **Vídeo con alfa** (`md-alpha`) | Transparencia real, a cambio de dos archivos y las salvedades de navegador de arriba |
| Un loop corto para documentación, chat o email | **WebP** (`md-webp`); **GIF** (`md-gif`) como último recurso | Se reproduce en cualquier sitio donde se vean imágenes. El GIF tiene 256 colores y pesa mucho enseguida |

Una regla práctica:
- Si se puede hacer con transform y opacity, usa CSS.
- Si está dibujado en vectores, usa Lottie o Rive.
- Si es cualquier otra cosa, usa vídeo.

## Pruebas

```bash
test/run.sh
```

Genera vídeos sintéticos con el patrón `testsrc2` de ffmpeg:
- uno opaco con sonido;
- uno transparente en ProRes 4444;
- una secuencia PNG.

Después ejecuta cada script y comprueba los resultados con `ffprobe`:
- códecs, tamaños, frame rate y duración;
- que no haya audio en los loops de cabecera;
- `moov` antes de `mdat` (faststart);
- que el alfa decodificado del WebM y del HEVC coincida con el original;
- la paleta del GIF, el contenedor del WebP y los presets de redes.

GitHub Actions lo ejecuta en Ubuntu y en macOS.

## Parte de un kit de motion

- [motion-tokens](https://github.com/soylepanke/motion-tokens): curvas, duraciones y springs para cualquier herramienta
- [web-motion-recipes](https://github.com/soylepanke/web-motion-recipes): animaciones web listas para copiar
- [ae-expressions](https://github.com/soylepanke/ae-expressions): expresiones y scripts de After Effects
- [remotion-motion-kit](https://github.com/soylepanke/remotion-motion-kit): plantillas de motion graphics en código (el rótulo de la demo sale de aquí)
- **motion-delivery**: exportar para web y redes (este repo)

## Créditos

Hecho por Juan Carlos · [lepanke.com](https://lepanke.com) · [Licencia MIT](LICENSE). Las conclusiones sobre vídeo con alfa en navegadores resumen el artículo de Jake Archibald y el bug de WebKit enlazados arriba.
