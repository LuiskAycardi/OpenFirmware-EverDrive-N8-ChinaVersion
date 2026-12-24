#!/usr/bin/env python3
"""comparar_cpu.py BIOS.bin SD.img [instrucciones] — Comprueba que el acelerador en C (cpu6502_rapida.c) da lo mismo que cpu6502.py.

1. Programas al azar (todos los opcodes oficiales y algunos que no lo son, en RAM, PRG-RAM y PRG-ROM, con accesos a E/S) en dos
   máquinas iguales: registros, banderas, memorias y registro de sucesos idénticos cada pocas instrucciones.
2. La BIOS y el OS de la imagen arrancan en las dos, con NMI y un botón de vez en cuando. Salida 1 si difieren. GPL-3.0-or-later."""
import os, pathlib, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import maquina
from maquina import Maquina, SD


class Lenta(Maquina):
    def rd(self, a):                           # (con rd redefinida, `correr` va entero en Python)
        return Maquina.rd(self, a)


def estado(m):
    c = m.cpu
    return ((c.a, c.x, c.y, c.s, c.pc, c.p(), c.ciclos, c.ilegal, m.n_nmi, m.ppu_addr, m.ppu_ctrl, m.mapper, m.ss_est, m.ss_os,
             len(m.log), len(m.accesos), sorted(m.escrituras_prgram.items()), len(m.map_escrituras)),
            bytes(m.ram), bytes(m.prgram), bytes(m.nt), bytes(m.chr), bytes(m.m4k), bytes(m.oam), bytes(m.pal))


def igual(a, b, que):
    x, y = estado(a), estado(b)
    if x == y and a.log[-50:] == b.log[-50:] and a.accesos == b.accesos:
        a.accesos.clear(); b.accesos.clear()
        return True
    print(f'DIFIEREN en {que}:\n  C      {x[0]}\n  Python {y[0]}\n  memorias distintas: {[i for i in range(1, 8) if x[i] != y[i]]}')
    return False


assert maquina._RAPIDA is not None, 'sin compilador de C no hay nada que comparar'
bios, img = pathlib.Path(sys.argv[1]).read_bytes(), pathlib.Path(sys.argv[2]).read_bytes()
total = int(sys.argv[3]) if len(sys.argv) > 3 else 2_000_000
rnd = random.Random(6502)
vacia = bytes(1 << 20)
bien, casos = True, 0
for caso in range(400):
    ms = [cls(bios, SD(vacia, sdhc=True)) for cls in (Maquina, Lenta)]
    sem = rnd.randrange(1 << 30)
    modo = caso % 4                            # 0 la BIOS, 1 el OS, 2 un juego, 3 un juego con save states
    for m in ms:
        r = random.Random(sem)
        m.prgram[:] = r.randbytes(len(m.prgram)); m.ram[:] = r.randbytes(len(m.ram)); m.prgrom[:] = r.randbytes(len(m.prgrom))
        m.cpld[9] = int(modo > 0)
        m.fpga[129] = r.randrange(16)
        if modo >= 2:
            m.fpga[132] = r.choice((0, 1, 3, 7)); m.fpga[144] = int(modo == 3); m.mapper = r.choice((0, 2, 4, 5)); m.mapper_reiniciar()
        c = m.cpu
        c.a, c.x, c.y, c.s = (r.randrange(256) for _ in range(4))
        c.setp(r.randrange(256))
        c.pc = r.choice((0x0200, 0x6000, 0x7F00, 0x8000, 0xBFF0, 0xC000, 0xFBF0)) + r.randrange(16)
        m.ppu_ctrl = 0x80
    for paso in range(12):
        n, c = rnd.randrange(1, 60), rnd.choice((None, 7, 20))
        res = [m.correr(n, nmi_cada=c) for m in ms]
        casos += 1
        if res[0] != res[1] or not igual(*ms, f'el programa {caso}, tramo {paso}'):
            bien = False
            break
        if res[0] == 'ilegal':                 # seguir en otro sitio
            pc = rnd.randrange(0x10000)
            for m in ms:
                m.cpu.pc = pc
    if not bien:
        break
print(f'programas al azar: {casos} tramos ' + ('iguales' if bien else 'y una diferencia'))
ms = [cls(bios, SD(img, sdhc=True)) for cls in (Maquina, Lenta)]
r = [m.arrancar_bios() for m in ms]
bien = igual(*ms, 'el arranque de la BIOS') and r == ['parada'] * 2 and bien
hechas = 0
while bien and hechas < total:
    n = rnd.randrange(20_000, 200_000)
    boton = rnd.choice((0, 0, 0, 0x04, 0x08, 0x01, 0x02))
    for m in ms:
        m.pad = boton
        m.correr(n, nmi_cada=9000)
    hechas += n
    bien = igual(*ms, f'el OS tras {hechas} instrucciones')
print(f'BIOS y OS: {hechas} instrucciones ' + ('iguales' if bien else 'y una diferencia'))
sys.exit(0 if bien else 1)
