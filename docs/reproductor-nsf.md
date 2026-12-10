# Reproductor NSF

Abrir un archivo `.nsf` desde el menú lo reproduce en la consola, con los chips de sonido de expansión que declare
(VRC6, MMC5, Namco 163 y Sunsoft 5B) y una pantalla con el título, el autor, el reloj, una barra de volumen por canal,
avance automático y pausa. Probado en una Famicom con el cartucho (salida de audio del cartucho) y en el emulador
EmuDrive N8, que reproduce el 107.RBF registro a registro.

Controles en la pantalla del reproductor: ◀ ▶ pista anterior o siguiente, ▲ ▼ minutos del avance automático (1-9 o
«no»), B pausa, A la pista desde el principio, RESET vuelve al menú.

## Piezas

| Pieza | Archivo | Qué hace |
|---|---|---|
| 107.RBF | `hdl/rtl/mapper_nsf.v`, `snd_n163.v`, `nsf_niveles.v` | mapper 31 con los chips de sonido, RAM del reproductor y niveles de canal |
| Reproductor | `os/nsf/nsfplay.s` (+ `gen_pantalla.py`) | el programa que corre en la consola mientras suena el NSF |
| Lanzador | `os/src/nsf.s` (ROM del OS) y `os/src/nsf_ovl.s` (en `NSFPLAY.BIN`) | reconoce el NSF, elige el 107.RBF y lo carga todo |
| Pruebas | `hdl/sim/tb_nsf.v`, `tb_nsf_niveles.v` | en `make sim` |

En la SD: `EDFC/MAPS/107.RBF` y `EDFC/NSFPLAY.BIN`. El 107.RBF no entra en `MAPROUT.BIN` (`gen_maprout.py`, `SOLO_OS`):
los juegos del mapper 31 siguen en el 102.RBF; el 107 solo lo carga el OS al abrir un `.nsf`.

## Cómo se lanza

El NSF va como un juego del mapper 31 (bancos de 4 KiB en `$5FF8-$5FFF`, como pide el formato), con 512 KiB de PRG,
CHR-RAM y sin partida. En la SRAM PRG:

| Dónde | Qué |
|---|---|
| `0x00000 + (carga & $FFF)` | los datos del NSF (lo que sigue a la cabecera), hasta `0x7F000` (508 KiB) |
| `0x7F000-0x7FFFF` (banco 127) | el reproductor (4 KiB); el mapper lo pone en `$F000` al encender |
| `0x7FE80` | la cabecera del NSF (128 bytes) |
| `0x7FF00` | los chips que suenan (bits de la cabecera, `$7B`) |

Los NSF con bancos usan los bancos de la cabecera; los que no, la ventana de la carga en el banco 0 y las siguientes
seguidas. Los chips que suenan van al registro 134 (`cfg`) del FPGA: bit 2 VRC6, bit 4 MMC5, bit 5 N163 y bit 6 5B.
El volumen del sonido de expansión (registro 137) es el de Opciones para el primero de VRC6, 5B, N163 y MMC5; sin chips,
el calibrado.

### El lanzador no cabe en la ROM del OS

La ROM del OS de la 1.1.1 tenía unos 40 bytes libres. En la ROM solo va `nsf.s`: reconocer la firma `NESM` (también
para la fila de información del menú, que enseña el título) y leer el resto del lanzador. Ese resto (`nsf_ovl.s`,
segmento `NSFOVL`) se enlaza con el OS para correr en `$D500`, pero ld65 lo deja en `build/NSFOVL.BIN` (1 KiB) y el
Makefile lo pone **al principio de `EDFC/NSFPLAY.BIN`**, delante del reproductor en los tres idiomas del menú:

```
NSFPLAY.BIN (13312 bytes) = NSFOVL.BIN (2 sectores: el lanzador)
                          + nsf_en/banco.bin + nsf_es/banco.bin + nsf_pt/banco.bin (8 sectores cada uno)
```

El lanzador copia el banco del idioma que muestra el menú (`idioma_cargado`: 0 inglés, 1 español, 2 portugués; si
está a medio copiar, el inglés). `gen_pantalla.py SALIDA idioma` genera los textos de cada banco (tabla `TXT`); el
código es el mismo en los tres. Para que quepan: los tiles de más van en `$A0-$FF` y `$10-$1F` (las repeticiones de
los textos, `$02-$0F`), la banda roja la dibuja el código y la fuente del banco llega hasta `$7A` (`` ` { | } ~ ``
salen como espacio en el título, el autor y los derechos).

`nsf_prep` y `nsf_carga` leen esos 2 sectores a la zona de trabajo (`$D500`, la del índice del orden alfabético) y
saltan a ellos. Si el lanzamiento falla, `principal.s` vuelve a recorrer la carpeta (lo hace tras cualquier fallo) y
el índice se rehace. Como `NSFOVL.BIN` sale del mismo enlace que `OS.BIN`, cada OS va con su `NSFPLAY.BIN`.

Además, la macro `copia32` de `fat.s` pasa a ser un bucle (conserva X y el acarreo, como antes; cambia A y los flags N
y Z, que ninguno de sus 50 usos lee después): unos 320 bytes menos de ROM, con lo que cabe todo y quedan unos 70 libres.

## El 107.RBF

`mapper_nsf.v` es el mapper 31 (bancos con la decodificación exacta de `$5FF8-$5FFF`, PRG-RAM de 8 KiB en `$6000`,
CHR-RAM) más los chips que declare el NSF; un chip no declarado no ve ninguna escritura (así el `$F800` del N163 no le
llega al 5B). Mezcla: cada chip con la ganancia base de su juego, sumados y recortados a 0-1023. Para el reproductor:

| Dirección | Qué |
|---|---|
| `$5400-$57FF` | 1 KiB de RAM propia (página `0x2400` de la PRG-RAM): el núcleo del reproductor vive ahí, así el NSF tiene para él toda la RAM de la consola, como manda el formato (en la RAM de la consola, el driver de Konami de *Akumajou Densetsu* lo pisaba) |
| `$5800-$5802` | (lectura) canales de los chips encendidos y con volumen |
| `$5810-$5814` | (lectura) nivel 0-3 de la consola: pulso 1, pulso 2, triángulo, ruido, DMC |
| `$5820-$5828` | VRC6 (pulso 1, pulso 2, sierra), MMC5 (pulsos y PCM), 5B (A, B, C) |
| `$5830-$5837` | N163, canales 0-7 |

Nivel: 0 si el volumen es 0; 1 hasta 5; 2 hasta 10; 3 hasta 15. El sonido de la consola no se puede leer, pero el
cartucho ve todas las escrituras de la CPU: `nsf_niveles.v` lleva una copia de lo que decide el volumen de cada canal
(envolvente, contador de duración, contador lineal del triángulo, bytes que le quedan al DMC, con el secuenciador de
240 Hz). Es un medidor de volumen, no de la onda.

Compilado con Quartus II 13.0sp1: 2 545 elementos lógicos (55 % del EP2C5), tiempos con margen en todos los relojes.

## El reproductor

Banco de 4 KiB en `$F000`. Mientras suena, `$8000-$FFFF` es del NSF: el núcleo (en `$5400`) pone los bancos, llama a
INIT y a PLAY una vez por fotograma (medido con el *sprite 0 hit*, o con el vblank), lleva el reloj, lee el mando y
hace la pausa. La pantalla en vivo: tras PLAY, en el vblank, el núcleo pone un momento el banco del reproductor en la
ventana de PLAY (comprueba antes, fuera del vblank, con una suma que sigue el banco de INIT), llama a `vivo` (código
que no depende de dónde está) y vuelve a poner el del NSF. `vivo` va en ciclos de 4 fotogramas: en uno el reloj, el
botón y el avance (y prepara las barras fuera del vblank) y en cada uno de los otros tres una fila de barras, así que
cada vblank escribe como mucho unos 32 bytes. Si PLAY acaba ya dentro del vblank (un fotograma pesado), no se sabe
cuánto queda de él: ese fotograma no toca la pantalla (el reloj no se atrasa). Escribir fuera del vblank, con la PPU
dibujando, deja artefactos en la pantalla y en la CHR-RAM (la fuente), que se acumulan: pasaba con las tres filas de
barras a la vez, que casi llenaban el vblank (*Gimmick!* al cambiar de pista), y con un PLAY de unos 26 700 ciclos
(un NSF del N163 hacia el segundo 38). En EmuDrive, la última escritura queda ahora en la línea 250 (el vblank acaba
en la 261).

## Limitaciones

- NSF con el chip del FDS: no (piden RAM en `$6000-$DFFF`); el menú lo dice.
- VRC7: el NSF suena sin el chip (sale en rojo en la pantalla). Faltaría un RBF con el VRC7.
- Un NSF que use dos chips que no caben en el mismo RBF (muy pocos).

## Pruebas

- `tb_nsf`: bancos, cada chip con su ganancia y solo si está declarado, multiplicador y ExRAM del MMC5, RAM en `$5400`
  y registros de canales.
- `tb_nsf_niveles`: los 22 niveles de `$5810-$5837` en 400 muestras de una secuencia de escrituras (envolventes,
  duración, triángulo, DMC con y sin bucle, chips) contra un modelo de referencia independiente (el de EmuDrive N8).
- En la consola y en EmuDrive: *Akumajou Densetsu* (VRC6), *Gimmick!* (5B), *Super Mario Bros. 3*, `db_mmc5`,
  `db_n163` y `db_vrc7` de nes-audio-tests; un NSF de FDS (rechazado) y sin `NSFPLAY.BIN` (mensaje); después, otro
  NSF y un juego con partida se lanzan bien.
