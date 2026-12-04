#!/usr/bin/env python3
# gen_pantalla.py — genera pantalla.inc para el reproductor NSF: los tiles de más (texto rojo, texto en los
# recuadros negros y los dibujos: barras, botones, banda roja) y los textos fijos ya codificados. GPL-3.0-or-later.
#
# Patrón de fondo (256 tiles): $20-$9F la fuente del OS en el color 1 (como siempre); los tiles de más van desde
# $A0 seguidos ($A0-$FF y luego $01-$1F; el $00 no, que acaba los textos). Cada uno se arma al arrancar desde un glifo de la fuente o un dibujo propio
# de 1 plano, con un estilo:
#   0 color 1            1 color 2            4 color 3 (los dos planos)
#   2 color 1 sobre 3    3 color 2 sobre 3    (texto en los recuadros negros)
# Paletas: 0 blanco/rojo/negro (textos y ayuda), 1 blanco/negro/amarillo (barras), 2 verde/gris/negro («Auto»),
# 3 celeste/blanco/negro (botones). Fondo común: azul.
import sys

SALIDA = sys.argv[1] if len(sys.argv) > 1 else 'pantalla.inc'

# glifos de la fuente del OS (fuente.glf: $20-$9F)
ESP = {'á': 0x80, 'é': 0x81, 'í': 0x82, 'ó': 0x83, 'ú': 0x84, '▶': 0x92, '◀': 0x93}

# dibujos propios (8 filas, bit 7 = izquierda)
GRAF = {
    'banda':   [0xFF, 0xFF, 0x00, 0xFF, 0xFF, 0x00, 0xFF, 0xFF],
    'lleno':   [0xFF] * 7 + [0x00],
    'llenod':  [0xFC] * 7 + [0x00],
    'vacioi':  [0xFF, 0x80, 0x80, 0x80, 0x80, 0x80, 0xFF, 0x00],
    'vaciom':  [0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00],
    'vaciod':  [0xFC, 0x04, 0x04, 0x04, 0x04, 0x04, 0xFC, 0x00],
    'bloque':  [0x00, 0x7E, 0x7E, 0x7E, 0x7E, 0x7E, 0x7E, 0x00],
    'arriba':  [0x10, 0x38, 0x38, 0x7C, 0x7C, 0xFE, 0x00, 0x00],
    'abajo':   [0x00, 0xFE, 0x7C, 0x7C, 0x38, 0x38, 0x10, 0x00],
    # marco de los botones (4x4 tiles)
    'm_si': [0xFF] + [0x80] * 7, 'm_s': [0xFF] + [0] * 7, 'm_sd': [0xFF] + [0x01] * 7,
    'm_i': [0x80] * 8, 'm_d': [0x01] * 8,
    'm_ii': [0x80] * 7 + [0xFF], 'm_in': [0] * 7 + [0xFF], 'm_id': [0x01] * 7 + [0xFF],
}
# iconos de 16x16 (filas de 16 bits) -> 4 tiles: arriba-izq, arriba-der, abajo-izq, abajo-der
ICONOS = {
    'play':  [0x0000, 0x0C00, 0x0F00, 0x0FC0, 0x0FF0, 0x0FFC, 0x0FFE, 0x0FFE, 0x0FFC, 0x0FF0, 0x0FC0, 0x0F00, 0x0C00, 0, 0, 0],
    'pausa': [0x0000] + [0x1E78] * 12 + [0, 0, 0],
    'izq':   [0x0000, 0x0202, 0x0606, 0x0E0E, 0x1E1E, 0x3E3E, 0x7E7E, 0x7E7E, 0x3E3E, 0x1E1E, 0x0E0E, 0x0606, 0x0202, 0, 0, 0],
    'der':   [0x0000, 0x4040, 0x6060, 0x7070, 0x7878, 0x7C7C, 0x7E7E, 0x7E7E, 0x7C7C, 0x7878, 0x7070, 0x6060, 0x4040, 0, 0, 0],
}
for nom, f in ICONOS.items():
    for q in range(4):
        y0, sh = (q >> 1) * 8, 8 if (q & 1) == 0 else 0
        GRAF[f'{nom}{q}'] = [(f[y0 + k] >> sh) & 0xFF for k in range(8)]

tiles = []          # (clave, es_grafico, fuente, estilo)
cod = {}
def tile(clave, graf, src, est):
    if clave in cod: return cod[clave]
    i = len(tiles)
    c = 0xA0 + i if i < 96 else i - 96 + 1          # sin el $00 (los textos acaban en 0)
    tiles.append((clave, graf, src, est)); cod[clave] = c
    return c
def glifo(ch): return ESP.get(ch, ord(ch))
def rojo(ch):   return tile(('R', ch), False, glifo(ch), 1)
def cblanco(ch):
    if ch in ('▲', '▼'): return tile(('BW', ch), True, 'arriba' if ch == '▲' else 'abajo', 2)
    return tile(('BW', ch), False, glifo(ch), 2)
def crojo(ch):  return tile(('BR', ch), False, glifo(ch), 3)

# orden fijo para lo que el código usa con un número: cifras seguidas, iconos seguidos
for d in '0123456789': cblanco(d)
for nom in ('play', 'pausa', 'izq', 'der'):
    for q in range(4): tile(('G', f'{nom}{q}'), True, f'{nom}{q}', 1)
tile(('G', 'banda'), True, 'banda', 1)
for g in ('lleno', 'llenod'): tile(('G', g), True, g, 4)
for g in ('vacioi', 'vaciom', 'vaciod'): tile(('G', g), True, g, 1)
for g in ('m_si', 'm_s', 'm_sd', 'm_i', 'm_d', 'm_ii', 'm_in', 'm_id'): tile(('G', g), True, g, 0)
tile(('BW', 'bloque'), True, 'bloque', 2)
tile(('BR', 'bloque'), True, 'bloque', 3)
NEGRO = cblanco(' ')

# ---- textos: lista de trozos (estilo, texto): 'b' blanco, 'r' rojo, 'cb' / 'cr' en recuadro
def cod_texto(trozos):
    out = []
    for est, t in trozos:
        for ch in t:
            if est == 'b': out.append(glifo(ch))
            elif est == 'r': out.append(rojo(ch))
            elif est == 'cb': out.append(cblanco(ch))
            elif est == 'cr': out.append(crojo(ch))
            elif est == 'g': out.append(cod[('G', ch)])
    return out
def fila(f, c): return 0x2000 + f * 32 + c

textos = []         # (dirección, bytes)
def T(f, c, *trozos): textos.append((fila(f, c), cod_texto(trozos)))
def TB(f, c, bytes_): textos.append((fila(f, c), bytes_))

T(1, 1, ('b', 'OPENFIRMWARE - NSF PLAYER'))
T(1, 27, ('r', 'NSF5'))
TB(2, 0, [cod[('G', 'banda')]] * 32)
T(4, 1, ('r', 'TITULO:'))
T(6, 1, ('r', 'AUTOR:'))
T(8, 1, ('r', 'DERECHOS:'))
T(11, 1, ('r', 'PISTA'))
# recuadro de «Auto» (fila 18, columnas 2-29): lo que cambia lo escribe `vivo`
TB(18, 2, [NEGRO] + cod_texto([('cr', 'Auto')]) + [NEGRO] * 23)
# botones (filas 20-23) y sus letras (fila 24)
marco = [['m_si', 'm_s', 'm_s', 'm_sd'], ['m_i', None, None, 'm_d'], ['m_i', None, None, 'm_d'], ['m_ii', 'm_in', 'm_in', 'm_id']]
for x, ic in ((7, 'izq'), (14, 'play'), (21, 'der')):
    for y in range(4):
        fila_b = []
        for k, m in enumerate(marco[y]):
            if m: fila_b.append(cod[('G', m)])
            else: fila_b.append(cod[('G', f'{ic}{(y - 1) * 2 + (k - 1)}')])
        TB(20 + y, x, fila_b)
T(24, 8, ('b', 'L')); T(24, 15, ('b', 'A')); T(24, 22, ('b', 'R'))
# ayuda (filas 25-27, columnas 2-29)
def ayuda(trozos):
    b = cod_texto(trozos)
    return [NEGRO] + b + [NEGRO] * (28 - 1 - len(b))
TB(25, 2, ayuda([('cb', '◀ ▶'), ('cb', ' '), ('cr', 'pista'), ('cb', '      '), ('cb', '▲ ▼'), ('cb', ' '), ('cr', 'avance')]))
TB(26, 2, ayuda([('cb', 'B'), ('cb', ' '), ('cr', 'pausa'), ('cb', '        '), ('cb', 'A'), ('cb', ' '), ('cr', 'de nuevo')]))
TB(27, 2, ayuda([('cb', 'RESET'), ('cb', ' '), ('cr', 'volver al menú')]))

# nombres de los chips en rojo (los que no suenan) y «PAL»
CHIPS = ['VRC6', 'VRC7', 'FDS', 'MMC5', 'N163', '5B']
rojos = [cod_texto([('r', n)]) for n in CHIPS]
pal = cod_texto([('r', 'PAL')])
min_ = cod_texto([('cr', 'min')])
no_ = cod_texto([('cb', 'no')])

assert len(tiles) <= 97, f'demasiados tiles: {len(tiles)}'   # $02-$1F quedan libres: repeticiones en los textos

def rle(b):
    # repeticiones: un byte de $02-$1F = el anterior otras tantas veces
    o, i = [], 0
    while i < len(b):
        j = i
        while j < len(b) and b[j] == b[i]: j += 1
        n = j - i
        o.append(b[i]); n -= 1
        while n >= 2:
            k = min(n, 0x1F); o.append(k); n -= k
        o += [b[i]] * n
        i = j
    return o

# glifos de $80-$9F que hacen falta (la fuente sube entera solo hasta $7F)
altas = sorted({x for _, b in textos for x in b if 0x80 <= x < 0xA0} | {s for _, g, s, e in tiles if not g and s >= 0x80})

L = ['; Generado por gen_pantalla.py: no editar. GPL-3.0-or-later.', f'TILES_N   = {len(tiles)}']
nombres = {('G', g): g for g in GRAF}
for (k, c) in cod.items():
    if k[0] == 'G': L.append(f'T_{k[1].upper():<9} = ${c:02X}')
L += [f'T_CIFRA   = ${cod[("BW", "0")]:02X}             ; cifras 0-9 en el recuadro (seguidas)',
      f'T_NEGRO   = ${NEGRO:02X}', f'T_BLQ_V   = ${cod[("BW", "bloque")]:02X}', f'T_BLQ_G   = ${cod[("BR", "bloque")]:02X}',
      f'T_PLAY    = ${cod[("G", "play0")]:02X}             ; 4 tiles: ▶ (y luego los 4 de ❚❚)', f'T_PAUSA   = ${cod[("G", "pausa0")]:02X}',
      f'T_MIN_M   = ${min_[0]:02X}', f'T_MIN_I   = ${min_[1]:02X}', f'T_MIN_N   = ${min_[2]:02X}',
      f'T_NO_N    = ${no_[0]:02X}', f'T_NO_O    = ${no_[1]:02X}']
L.append('.segment "FUENTE"')
L.append('fuente: .incbin "fuente.glf", 0, 768          ; $20-$7F')
for a in altas: L.append(f'        .incbin "fuente.glf", ${(a - 0x20) * 8:03X}, 8  ; ${a:02X}')
L.append(f'ALTAS_N   = {len(altas)}')
L.append('.segment "RODATA"')
L.append('altas:  .byte ' + ', '.join(f'${a:02X}' for a in altas))
# tabla de tiles: estilo (bit 7 = dibujo propio) y fuente (código de la fuente o índice del dibujo)
gl = list(GRAF.keys())
L.append('tiles_est: .byte ' + ', '.join(f'${(0x80 if g else 0) | e:02X}' for _, g, s, e in tiles))
L.append('tiles_src: .byte ' + ', '.join(f'${(gl.index(s) if g else s):02X}' for _, g, s, e in tiles))
L.append('graficos:')
for g in gl: L.append(f'        .byte ' + ', '.join(f'${b:02X}' for b in GRAF[g]) + f'   ; {g}')
# junta los textos cercanos (el hueco va en espacios: la pantalla ya está borrada) si sale más corto que otra entrada
textos.sort()
juntos = [list(textos[0])]
for d, b in textos[1:]:
    d0, b0 = juntos[-1]; g = d - (d0 + len(b0))
    assert g >= 0, f'textos solapados en ${d:04X}'
    if g <= 2 or (g <= 32 and b0[-1] != 0x20):
        juntos[-1][1] = b0 + [0x20] * g + b
    else:
        juntos.append([d, b])
textos = juntos
L.append('.segment "TEXTOS"')
L.append('textos:')
for d, b in textos:
    L.append(f'        .byte ${d >> 8:02X}, ${d & 0xFF:02X}, ' + ', '.join(f'${x:02X}' for x in rle(b)) + ', 0')
L.append('        .byte 0')
L.append('.segment "RODATA"')
L.append('ch_rojo:')
ini, o = [], 0
for n, b in zip(CHIPS, rojos):
    L.append('        .byte ' + ', '.join(f'${x:02X}' for x in b) + f', 0   ; {n}'); ini.append(o); o += len(b) + 1
L.append('ch_rojo_ini: .byte ' + ', '.join(str(x) for x in ini))
L.append('txt_pal: .byte ' + ', '.join(f'${x:02X}' for x in pal) + ', 0')
open(SALIDA, 'w').write('\n'.join(L) + '\n')
print(f'{SALIDA}: {len(tiles)} tiles de más, {sum(len(rle(b)) + 3 for _, b in textos) + 1} bytes de textos, {len(altas)} glifos altos')
