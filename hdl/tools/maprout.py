#!/usr/bin/env python3
"""Ver / editar MAPROUT.BIN del EverDrive N8.

  maprout.py show RUTA/MAPROUT.BIN
  maprout.py set  RUTA/MAPROUT.BIN MAPPER RBF [--savestate]

MAPROUT.BIN mide 512 bytes (el de fábrica: 0-255 = RBF por mapper, 256-511 = save states) o 1024 (el propio: el
sector 1, bytes 512-1023, es la tabla de los mappers NES 2.0 256-767). `set` de un mapper 256-767 pide el de 1 KiB.

`set` guarda antes una copia MAPROUT.BIN.bak-AAAAMMDD-HHMMSS junto al original.
RBF = número del archivo .RBF (p. ej. 100 -> MAPS/100.RBF), o 255 para "no soportado".
"""
import shutil
import sys
import time


def load(path):
    data = bytearray(open(path, "rb").read())
    if len(data) not in (512, 1024):
        sys.exit(f"{path}: tamaño {len(data)}, se esperaban 512 o 1024 bytes")
    return data


def show(path):
    data = load(path)
    for name, off in (("normal", 0), ("save state", 256)):
        entries = [f"{m}->{data[off + m]:03d}" for m in range(256) if data[off + m] != 0xFF]
        print(f"[{name}] {len(entries)} mappers")
        print("  " + " ".join(entries))
    if len(data) == 1024:
        entries = [f"{256 + i}->{data[512 + i]:03d}" for i in range(512) if data[512 + i] != 0xFF]
        print(f"[NES 2.0, mappers 256-767] {len(entries)} mappers")
        print("  " + " ".join(entries))


def set_entry(path, mapper, rbf, savestate):
    if not (0 <= mapper <= 767) or not (0 <= rbf <= 255) or (savestate and mapper > 255):
        sys.exit("mapper 0..767 (los de 256 en adelante, sin --savestate), rbf 0..255")
    data = load(path)
    if mapper > 254 and len(data) != 1024:
        sys.exit("el mapper 255 en adelante necesita un MAPROUT de 1024 bytes")
    off = 512 + mapper - 256 if mapper > 255 else (256 if savestate else 0) + mapper
    backup = f"{path}.bak-{time.strftime('%Y%m%d-%H%M%S')}"
    shutil.copy2(path, backup)
    old = data[off]
    data[off] = rbf
    open(path, "wb").write(data)
    print(f"copia: {backup}")
    print(f"offset 0x{off:03X}: {old:03d} -> {rbf:03d}")


if __name__ == "__main__":
    a = sys.argv[1:]
    if len(a) == 2 and a[0] == "show":
        show(a[1])
    elif len(a) in (4, 5) and a[0] == "set":
        set_entry(a[1], int(a[2], 0), int(a[3], 0), "--savestate" in a)
    else:
        sys.exit(__doc__)
