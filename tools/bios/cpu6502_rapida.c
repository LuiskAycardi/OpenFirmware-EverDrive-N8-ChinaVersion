/* cpu6502_rapida.c — acelerador de cpu6502.py: corre en C las instrucciones que solo tocan memoria sin efectos (RAM de la
 * consola, PRG-RAM, PRG-ROM y BIOS). Ante cualquier otra (E/S, vectores, opcode no oficial) se para ANTES de ejecutarla, sin
 * cambiar nada, y la ejecuta cpu6502.py con el modelo de maquina.py. El resultado es el mismo que solo con Python
 * (maquina.py: N8_CPU_PY=1 lo apaga; prueba: comparar_cpu.py). Código propio, GPL-3.0-or-later. */
#include <stdint.h>

typedef struct {
    int32_t a, x, y, s, pc, c, z, i, d, v, n;
    int64_t ciclos;
    const uint8_t *lee[8];    /* 8 KiB por entrada; 0 = lenta. [0] = RAM (con espejo cada 2 KiB, aparte) */
    uint8_t *esc[8];
    int32_t lim_vec;          /* 1: leer $FFFA-$FFFF es lento */
    int32_t sram_esc;         /* escrituras hechas en $6000-$7FFF (las cuenta maquina.py) */
    /* Los puertos $4400-$45FF (la SD) por LDA/STA y parecidas: se llama al modelo de Python sin salir del lote. leer
     * devuelve el dato, o < 0 si falló; escribir devuelve 1 si algo más que la SD pudo cambiar (acaba el lote). 0 = lentos. */
    int32_t (*io_leer)(int32_t dir, int32_t pc);
    int32_t (*io_escribir)(int32_t dir, int32_t v, int32_t pc);
} Est;

/* región del PC: el lote acaba al cambiar (las condiciones de parada que miran el PC se evalúan ahí) */
static inline int region(int pc) { return pc < 0x8000 ? 0 : pc < 0xC000 ? 1 : pc < 0xFC00 ? 2 : 3; }

#define LENTA goto fuera
#define RD(dst, dir) do { int A_ = (dir) & 0xFFFF; const uint8_t *p_ = e->lee[A_ >> 13]; \
    if (!p_ || (e->lim_vec && A_ >= 0xFFFA)) LENTA; \
    dst = A_ < 0x2000 ? p_[A_ & 0x7FF] : p_[A_ & 0x1FFF]; } while (0)
#define PUEDE_WR(dir) do { if (!e->esc[((dir) & 0xFFFF) >> 13]) LENTA; } while (0)
#define ES_IO(dir) (((dir) & 0xFE00) == 0x4400)
/* el dato de una instrucción de lectura y el de una de escritura (no las de leer y escribir) */
#define DATO(dst, dir) do { if (ES_IO(dir) && e->io_leer) { dst = e->io_leer(dir, q); if (dst < 0) LENTA; } else RD(dst, dir); } while (0)
#define GUARDA(dir, val) do { if (ES_IO(dir) && e->io_escribir) fin = e->io_escribir(dir, val, q); \
    else { PUEDE_WR(dir); wr(e, dir, val); } } while (0)
static inline void wr(Est *e, int a, int v) {
    a &= 0xFFFF;
    if (a < 0x2000) e->esc[0][a & 0x7FF] = v;
    else { e->esc[a >> 13][a & 0x1FFF] = v; if ((a >> 13) == 3) e->sram_esc++; }
}

enum { NO, IMP, IMM, ZP, ZPX, ZPY, AB, ABX, ABY, IZX, IZY, REL };
static const uint8_t MODO[256] = {
/*0*/ NO,IZX,NO,NO,NO,ZP,ZP,NO,IMP,IMM,IMP,NO,NO,AB,AB,NO,
/*1*/ REL,IZY,NO,NO,NO,ZPX,ZPX,NO,IMP,ABY,NO,NO,NO,ABX,ABX,NO,
/*2*/ IMP,IZX,NO,NO,ZP,ZP,ZP,NO,IMP,IMM,IMP,NO,AB,AB,AB,NO,
/*3*/ REL,IZY,NO,NO,NO,ZPX,ZPX,NO,IMP,ABY,NO,NO,NO,ABX,ABX,NO,
/*4*/ IMP,IZX,NO,NO,NO,ZP,ZP,NO,IMP,IMM,IMP,NO,IMP,AB,AB,NO,
/*5*/ REL,IZY,NO,NO,NO,ZPX,ZPX,NO,IMP,ABY,NO,NO,NO,ABX,ABX,NO,
/*6*/ IMP,IZX,NO,NO,NO,ZP,ZP,NO,IMP,IMM,IMP,NO,IMP,AB,AB,NO,
/*7*/ REL,IZY,NO,NO,NO,ZPX,ZPX,NO,IMP,ABY,NO,NO,NO,ABX,ABX,NO,
/*8*/ NO,IZX,NO,NO,ZP,ZP,ZP,NO,IMP,NO,IMP,NO,AB,AB,AB,NO,
/*9*/ REL,IZY,NO,NO,ZPX,ZPX,ZPY,NO,IMP,ABY,IMP,NO,NO,ABX,NO,NO,
/*A*/ IMM,IZX,IMM,NO,ZP,ZP,ZP,NO,IMP,IMM,IMP,NO,AB,AB,AB,NO,
/*B*/ REL,IZY,NO,NO,ZPX,ZPX,ZPY,NO,IMP,ABY,IMP,NO,ABX,ABX,ABY,NO,
/*C*/ IMM,IZX,NO,NO,ZP,ZP,ZP,NO,IMP,IMM,IMP,NO,AB,AB,AB,NO,
/*D*/ REL,IZY,NO,NO,NO,ZPX,ZPX,NO,IMP,ABY,NO,NO,NO,ABX,ABX,NO,
/*E*/ IMM,IZX,NO,NO,ZP,ZP,ZP,NO,IMP,IMM,IMP,NO,AB,AB,AB,NO,
/*F*/ REL,IZY,NO,NO,NO,ZPX,ZPX,NO,IMP,ABY,NO,NO,NO,ABX,ABX,NO };

#define NZ(val) (n = ((val) >> 7) & 1, z = (val) == 0)
#define PUSH(val) (e->esc[0][0x100 | s] = (val), s = (s - 1) & 0xFF)
#define PULL(dst) (s = (s + 1) & 0xFF, dst = e->esc[0][0x100 | s])

/* Corre hasta `max` instrucciones; devuelve las hechas. Se para antes de una lenta y tras un cambio de región del PC. */
int64_t correr(Est *e, int64_t max) {
    int a = e->a, x = e->x, y = e->y, s = e->s, pc = e->pc, c = e->c, z = e->z, i = e->i, d = e->d, v = e->v, n = e->n;
    int64_t k = 0;
    int fin = 0;
    if (!e->lee[0] || !e->esc[0]) return 0;
    const int reg = region(pc);
    while (k < max) {
        int op, q = pc, t = 0, m = 0, lo, hi, zz;
        RD(op, q); q = (q + 1) & 0xFFFF;
        const int modo = MODO[op];
        if (modo == NO) { if (op != 0) LENTA; LENTA; }   /* no oficial, o BRK (lee el vector): a Python */
        switch (modo) {                                    /* t = dirección efectiva; q = PC siguiente */
        case IMM: t = q; q = (q + 1) & 0xFFFF; break;
        case ZP:  RD(t, q); q = (q + 1) & 0xFFFF; break;
        case ZPX: RD(t, q); t = (t + x) & 0xFF; q = (q + 1) & 0xFFFF; break;
        case ZPY: RD(t, q); t = (t + y) & 0xFF; q = (q + 1) & 0xFFFF; break;
        case AB: case ABX: case ABY:
            RD(lo, q); RD(hi, q + 1); q = (q + 2) & 0xFFFF;
            t = ((lo | hi << 8) + (modo == ABX ? x : modo == ABY ? y : 0)) & 0xFFFF; break;
        case IZX: RD(zz, q); q = (q + 1) & 0xFFFF; zz = (zz + x) & 0xFF;
            RD(lo, zz); RD(hi, (zz + 1) & 0xFF); t = lo | hi << 8; break;
        case IZY: RD(zz, q); q = (q + 1) & 0xFFFF;
            RD(lo, zz); RD(hi, (zz + 1) & 0xFF); t = ((lo | hi << 8) + y) & 0xFFFF; break;
        case REL: RD(m, q); q = (q + 1) & 0xFFFF; break;
        }
        if (modo == REL) {
            static const uint8_t cual[4] = { 0, 1, 2, 3 };
            int f = cual[op >> 6] == 0 ? n : cual[op >> 6] == 1 ? v : cual[op >> 6] == 2 ? c : z;
            if (f == ((op >> 5) & 1)) q = (q + (m > 127 ? m - 256 : m)) & 0xFFFF;
        } else if (modo == IMP) switch (op) {
            case 0x0A: c = a >> 7; a = (a << 1) & 0xFF; NZ(a); break;
            case 0x4A: c = a & 1; a >>= 1; NZ(a); break;
            case 0x2A: t = ((a << 1) | c) & 0xFF; c = a >> 7; a = t; NZ(a); break;
            case 0x6A: t = (a >> 1) | (c << 7); c = a & 1; a = t; NZ(a); break;
            case 0x20: RD(lo, q); RD(hi, q + 1); t = (q + 1) & 0xFFFF; PUSH(t >> 8); PUSH(t & 0xFF); q = lo | hi << 8; break;
            case 0x4C: RD(lo, q); RD(hi, q + 1); q = lo | hi << 8; break;
            case 0x6C: RD(lo, q); RD(hi, q + 1); t = lo | hi << 8; RD(lo, t); RD(hi, (t & 0xFF00) | ((t + 1) & 0xFF)); q = lo | hi << 8; break;
            case 0x60: PULL(lo); PULL(hi); q = ((hi << 8 | lo) + 1) & 0xFFFF; break;
            case 0x40: PULL(m); n = m >> 7 & 1; v = m >> 6 & 1; d = m >> 3 & 1; i = m >> 2 & 1; z = m >> 1 & 1; c = m & 1;
                       PULL(lo); PULL(hi); q = hi << 8 | lo; break;
            case 0x18: c = 0; break;  case 0x38: c = 1; break;  case 0x58: i = 0; break;  case 0x78: i = 1; break;
            case 0xB8: v = 0; break;  case 0xD8: d = 0; break;  case 0xF8: d = 1; break;
            case 0xAA: x = a; NZ(x); break;  case 0xA8: y = a; NZ(y); break;
            case 0x8A: a = x; NZ(a); break;  case 0x98: a = y; NZ(a); break;
            case 0xBA: x = s; NZ(x); break;  case 0x9A: s = x; break;
            case 0xE8: x = (x + 1) & 0xFF; NZ(x); break;  case 0xCA: x = (x - 1) & 0xFF; NZ(x); break;
            case 0xC8: y = (y + 1) & 0xFF; NZ(y); break;  case 0x88: y = (y - 1) & 0xFF; NZ(y); break;
            case 0x48: PUSH(a); break;
            case 0x08: PUSH(n << 7 | v << 6 | 0x30 | d << 3 | i << 2 | z << 1 | c); break;
            case 0x68: PULL(a); NZ(a); break;
            case 0x28: PULL(m); n = m >> 7 & 1; v = m >> 6 & 1; d = m >> 3 & 1; i = m >> 2 & 1; z = m >> 1 & 1; c = m & 1; break;
            case 0xEA: break;
            default: LENTA;
        } else {
            const int g = op & 3, f = op >> 5;
            if (g == 1) {
                if (f == 4) GUARDA(t, a);
                else {
                    DATO(m, t);
                    switch (f) {
                    case 0: a |= m; NZ(a); break;  case 1: a &= m; NZ(a); break;  case 2: a ^= m; NZ(a); break;
                    case 7: m ^= 0xFF; /* fallthrough */
                    case 3: { int r = a + m + c; v = (~(a ^ m) & (a ^ r) & 0x80) ? 1 : 0; c = r > 0xFF; a = r & 0xFF; NZ(a); break; }
                    case 5: a = m; NZ(a); break;
                    case 6: c = a >= m; m = (a - m) & 0xFF; NZ(m); break;
                    }
                }
            } else if (g == 2) {
                if (f == 4) GUARDA(t, x);
                else if (f == 5) { DATO(m, t); x = m; NZ(x); }
                else {
                    PUEDE_WR(t); RD(m, t);
                    int r;
                    switch (f) {
                    case 0: r = (m << 1) & 0xFF; c = m >> 7; break;
                    case 1: r = ((m << 1) | c) & 0xFF; c = m >> 7; break;
                    case 2: r = m >> 1; c = m & 1; break;
                    case 3: r = (m >> 1) | (c << 7); c = m & 1; break;
                    case 6: r = (m - 1) & 0xFF; break;
                    default: r = (m + 1) & 0xFF; break;
                    }
                    NZ(r); wr(e, t, m); wr(e, t, r);      /* las dos escrituras, como cpu6502.py */
                }
            } else {
                if (f == 4) GUARDA(t, y);
                else {
                    DATO(m, t);
                    switch (f) {
                    case 1: z = (a & m) == 0; n = m >> 7 & 1; v = m >> 6 & 1; break;
                    case 5: y = m; NZ(y); break;
                    case 6: c = y >= m; m = (y - m) & 0xFF; NZ(m); break;
                    case 7: c = x >= m; m = (x - m) & 0xFF; NZ(m); break;
                    default: LENTA;
                    }
                }
            }
        }
        pc = q; k++;
        if (fin || region(pc) != reg) break;
    }
fuera:
    e->a = a; e->x = x; e->y = y; e->s = s; e->pc = pc; e->c = c; e->z = z; e->i = i; e->d = d; e->v = v; e->n = n;
    e->ciclos += 3 * k;
    return k;
}
