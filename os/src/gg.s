; gg.s — trucos Game Genie al lanzar un .nes. GPL-3.0-or-later, código propio.
;
; Overlay 3 (segmento GGOVL; overlay.s lo lee de la tarjeta al banco 8, $7000, justo antes de cada llamada): si existe
; EDFC/GG/<nombre de la ROM sin extensión>.txt, parchea la copia de la PRG que lanzar.s acaba de dejar en la SRAM (por la
; ventana $4800, reg 128 = PRG A18..A11) antes de saltar al juego. No toca la tarjeta (solo lee) ni el FPGA más que ese reg.
; Entrada desde $7010: gg_aplicar (lo llama lanzar.s en @copiado, solo con .nes). Siempre vuelve; no da error.
;
; El archivo (como mucho 2 KiB, líneas con LF o CR LF; el último puede no llevar salto). Cada línea, sin distinguir
; mayúsculas y con espacios o tabuladores delante:
;   - Código Game Genie de 6 u 8 letras de APZLGITYEOXUKSVN, terminado por fin de línea, espacio, tab, «+», «,» o «#»;
;     se ignoran los «-» dentro del código (SXIO-PO). Varios códigos por línea: SXIOPO+SZXLVK, SXIOPO SZXLVK vidas.
;     El primer token que no es un código empieza el comentario.
;   - Crudo: HHHH:VV o HHHH?CC:VV (hex; con la comparación CC), con la misma terminación. HHHH tiene que ser >= $8000.
;   - Vacías y las que empiezan por «#» o «;» se ignoran sin más. Las demás que no casan cuentan como no válidas.
; Como mucho 32 códigos; los siguientes se ignoran.
;
; Aplicar (P = tamaño de la PRG):
;   con comparación (8 letras o ?CC): en cada página de 8 KiB, el byte de A & $1FFF; si es CC, pasa a VV. Aplicado si cambió
;     en alguna página.
;   sin comparación: P <= 32 KiB -> (A - $8000) & (P - 1); P > 32 KiB y A >= $C000 -> el último banco de 16 KiB
;     (fijo en UxROM, MMC1 modo 3, MMC3 modo 0...); P > 32 KiB y A < $C000 -> saltado (no se sabe qué banco hay).
;
; Registro en el banco 8, $6280: "N8GG", códigos leídos, aplicados, saltados, no válidos y suma ($5A + los cuatro
; contadores). overlay.s lo invalida (firma a cero) antes de cargar el overlay.
;
; Buscar el archivo: EDFC/GG, y en ella la entrada con el nombre de la ROM (el de partida.s, pt_nom y pt_corto) con la
; extensión cambiada a «txt» (con nombre largo, comparando el largo; si no, el 8.3). Se restaura «srm» al acabar.

        .setcpu "6502"
        .include "os.inc"

        .import abrir_edfc, dir_buscar, dir_siguiente, dir_abrir, arch_abrir, arch_avanzar, arch_lba, arch_tam
        .import lfn_val, igual_largo, igual_corto, pt_lfn, pt_corto, pt_nom, pt_len, l_prg16
        .import sd_leer_sector
        .importzp sd_lba, sd_ptr, nombre, dir_ent

REG_PRG  = 128
VENTANA  = $4800
BUF      = $6600                ; un sector del archivo (banco 8)
REG      = $6280                ; el registro N8GG
MAX_COD  = 32
MAX_ARCH = 2048

        .segment "FDSBSS"
g_rest:     .res 2              ; bytes del archivo que faltan por servir
g_pos:      .res 2              ; posición en el búfer (512 = vacío)
g_ini:      .res 1              ; 0 = aún no se ha leído el primer sector
g_len:      .res 1              ; caracteres de la línea
linea:      .res 97             ; la línea (96 caracteres como mucho, y $00)
gn:         .res 8              ; las letras del código, 0-15
g_n:        .res 1              ; letras / posición
g_addr:     .res 2
g_val:      .res 1
g_cmp:      .res 1
g_hay:      .res 1              ; 1 = lleva comparación
g_t:        .res 1
g_t2:       .res 1
g_o:        .res 3              ; desplazamiento en la PRG
g_p:        .res 1              ; página de 8 KiB
g_cambio:   .res 1
g_pags:     .res 1              ; páginas de 8 KiB de la PRG
g_pl:       .res 1              ; posición en la línea (por donde va el siguiente código)

        .segment "GGOVL"
        ovl_cabecera OVL_GG
        jmp     gg_aplicar              ; $7010

.macro asl4
        asl
        asl
        asl
        asl
.endmacro

.macro cuenta n                 ; n = 4..7: contador del registro (saturado en 255)
        lda     REG + n
        cmp     #$FF
        beq     :+
        inc     REG + n
:
.endmacro

gg_aplicar:
        ldx     #3
@f:     lda     firma,x
        sta     REG,x
        dex
        bpl     @f
        lda     #0
        sta     REG + 4
        sta     REG + 5
        sta     REG + 6
        sta     REG + 7
        jsr     trabajo
        lda     #$5A
        clc
        adc     REG + 4
        adc     REG + 5
        adc     REG + 6
        adc     REG + 7
        sta     REG + 8
        rts

; Busca el archivo y aplica sus códigos. Cualquier fallo: vuelve.
trabajo:
        lda     pt_lfn
        bne     @largo
        ; ---- nombre 8.3: ZELDA.NES -> ZELDA.TXT (y de vuelta a SRM)
        lda     #'T'
        sta     pt_corto + 8
        lda     #'X'
        sta     pt_corto + 9
        lda     #'T'
        sta     pt_corto + 10
        jsr     buscar_y_aplicar
        lda     #'S'
        sta     pt_corto + 8
        lda     #'R'
        sta     pt_corto + 9
        lda     #'M'
        sta     pt_corto + 10
        rts
@largo: ldx     #0                      ; nombre largo: .srm -> .txt
        jsr     ext
        jsr     buscar_y_aplicar
        ldx     #3
; Los tres últimos caracteres del nombre largo (pt_nom, UCS-2, pt_len caracteres) = ext_tab[X..X+2].
ext:    lda     pt_len
        sec
        sbc     #3
        sta     nombre
        lda     #0
        sta     nombre + 1
        asl     nombre
        rol     nombre + 1
        clc
        lda     nombre
        adc     #<pt_nom
        sta     nombre
        lda     nombre + 1
        adc     #>pt_nom
        sta     nombre + 1
        ldy     #0
@l:     lda     ext_tab,x
        sta     (nombre),y
        iny
        iny
        inx
        cpy     #6
        bne     @l
        rts

buscar_y_aplicar:
        jsr     abrir_edfc
        bcc     :+
        rts
:       lda     #<n_gg
        sta     nombre
        lda     #>n_gg
        sta     nombre + 1
        jsr     dir_buscar
        bcs     @no
        ldy     #11
        lda     (dir_ent),y
        and     #$10
        beq     @no                     ; no es una carpeta
        jsr     dir_abrir
@sig:   jsr     dir_siguiente
        bcs     @no
        ldy     #11
        lda     (dir_ent),y
        and     #$18                    ; carpetas y etiqueta: no
        bne     @sig
        lda     pt_lfn
        bne     @largo
        jsr     igual_corto
        bne     @sig
        beq     @hay
@largo: lda     lfn_val
        beq     @sig
        jsr     igual_largo
        bne     @sig
@hay:   jsr     arch_abrir
        ; ---- bytes que se leen: como mucho 2 KiB
        lda     arch_tam + 2
        ora     arch_tam + 3
        bne     @tope
        lda     arch_tam + 1
        cmp     #>MAX_ARCH
        bcc     @tam
@tope:  lda     #<MAX_ARCH
        sta     g_rest
        lda     #>MAX_ARCH
        sta     g_rest + 1
        bne     @ini
@tam:   lda     arch_tam
        sta     g_rest
        lda     arch_tam + 1
        sta     g_rest + 1
@ini:   lda     #0
        sta     g_ini
        sta     g_pos
        lda     #2
        sta     g_pos + 1               ; búfer vacío
        lda     l_prg16
        asl
        sta     g_pags                  ; páginas de 8 KiB
@lin:   lda     REG + 4
        cmp     #MAX_COD
        bcs     @no
        jsr     leer_linea
        bcs     @no
        jsr     parsear
        jmp     @lin
@no:    rts

; ---------------------------------------------------------------------------------------------- lectura
; A = el siguiente byte del archivo; acarreo = 1 si no hay más (o falla la tarjeta).
getc:   lda     g_rest
        ora     g_rest + 1
        beq     @eof
        lda     g_pos + 1
        cmp     #2
        bcc     @ok
        lda     g_ini
        beq     @leer
        jsr     arch_avanzar
        bcs     @eof
@leer:  inc     g_ini
        ldx     #3
@c:      lda    arch_lba,x
        sta     sd_lba,x
        dex
        bpl     @c
        lda     #<BUF
        sta     sd_ptr
        lda     #>BUF
        sta     sd_ptr + 1
        jsr     sd_leer_sector
        bcs     @eof
        lda     #0
        sta     g_pos
        sta     g_pos + 1
@ok:    ldx     g_pos
        lda     g_pos + 1
        bne     @alto
        lda     BUF,x
        jmp     @sirve
@alto:  lda     BUF + 256,x
@sirve: inc     g_pos
        bne     :+
        inc     g_pos + 1
:       ldx     g_rest
        bne     :+
        dec     g_rest + 1
:       dec     g_rest
        clc
        rts
@eof:   sec
        rts

; Una línea en `linea` (96 caracteres como mucho, acabada en $00; sin CR). Acarreo = 1 si no queda nada.
leer_linea:
        lda     #0
        sta     g_len
@c:     jsr     getc
        bcs     @eof
        cmp     #10
        beq     @fin
        cmp     #13
        beq     @c
        ldx     g_len
        cpx     #96
        bcs     @c                      ; lo que sobra se descarta
        sta     linea,x
        inc     g_len
        bne     @c
@eof:   lda     g_len
        beq     @nada
@fin:   ldx     g_len
        lda     #0
        sta     linea,x
        clc
        rts
@nada:  sec
        rts

; ---------------------------------------------------------------------------------------------- interpretar
; A = carácter -> mayúscula si es letra minúscula.
mayus:  cmp     #'a'
        bcc     @ya
        cmp     #'z' + 1
        bcs     @ya
        and     #$DF
@ya:    rts

; Z = 1 si el carácter A cierra un código (fin de línea, espacio, tab, «+», «,» o «#»).
es_fin: cmp     #0
        beq     @si
        cmp     #' '
        beq     @si
        cmp     #9
        beq     @si
        cmp     #'+'
        beq     @si
        cmp     #','
        beq     @si
        cmp     #'#'
@si:    rts

; A = letra (mayúscula) -> A = su valor 0-15 con acarreo = 0, o acarreo = 1 si no es de APZLGITYEOXUKSVN.
valor_letra:
        ldy     #15
@b:     cmp     letras,y
        beq     @si
        dey
        bpl     @b
        sec
        rts
@si:    tya
        clc
        rts

; A = cifra hexadecimal (mayúscula) -> A = valor y acarreo = 0, o acarreo = 1.
hex:    cmp     #'0'
        bcc     @no
        cmp     #'9' + 1
        bcc     @num
        cmp     #'A'
        bcc     @no
        cmp     #'F' + 1
        bcs     @no
        sbc     #'A' - 11               ; (acarreo = 0 aquí: A - 'A' + 10)
        clc
        rts
@num:   sec
        sbc     #'0'
        clc
        rts
@no:    sec
        rts

; Dos cifras en linea[X], linea[X+1] -> A (X avanza 2). Acarreo = 1 si no son hexadecimales.
hex2:   lda     linea,x
        jsr     mayus
        jsr     hex
        bcs     @no
        asl4
        sta     g_t
        inx
        lda     linea,x
        jsr     mayus
        jsr     hex
        bcs     @no
        ora     g_t
        inx
        clc
        rts
@no:    sec
        rts

; Una línea: códigos seguidos, separados por espacios, tabs, «+» o «,» (en las letras se ignoran los «-»). Se leen tokens
; mientras cada uno sea un código válido; el primero que no lo es empieza el comentario. Un token de solo letras Game Genie
; de otra longitud, o un crudo con la dirección < $8000, cuenta como no válido (y acaba la línea).
parsear:
        lda     #0
        sta     g_pl
@tok:   ldx     g_pl
@b:     lda     linea,x
        beq     @fin
        cmp     #' '
        beq     @sp
        cmp     #9
        beq     @sp
        cmp     #'+'
        beq     @sp
        cmp     #','
        bne     @t
@sp:    inx
        bne     @b
@t:     cmp     #'#'
        beq     @fin
        cmp     #';'
        beq     @fin
        stx     g_t2                    ; el principio del código
        lda     #0
        sta     g_n
@g:     lda     linea,x
        jsr     mayus
        cmp     #'-'
        beq     @gui
        jsr     valor_letra
        bcs     @fing
        ldy     g_n
        cpy     #8
        bcs     @mas                    ; más de 8 letras: no vale (se sigue contando)
        sta     gn,y
@mas:   inc     g_n
@gui:   inx
        bne     @g
@fing:  lda     linea,x
        jsr     es_fin
        bne     @crudo
        lda     g_n
        beq     @crudo                  ; ni una letra (solo guiones): no es un código
        cmp     #6
        beq     @g6
        cmp     #8
        beq     @g6
        cuenta  7                       ; solo letras, de otra longitud
@fin:   rts
@g6:    stx     g_pl
        jsr     gg_decodificar
        jmp     @tok
@crudo: ldx     g_t2
        jsr     hex2
        bcs     @fin
        sta     g_addr + 1
        jsr     hex2
        bcs     @fin
        sta     g_addr
        lda     #0
        sta     g_hay
        lda     linea,x
        cmp     #'?'
        bne     @dp
        inx
        jsr     hex2
        bcs     @fin
        sta     g_cmp
        inc     g_hay
        lda     linea,x
@dp:    cmp     #':'
        bne     @fin
        inx
        jsr     hex2
        bcs     @fin
        sta     g_val
        lda     linea,x
        jsr     es_fin
        bne     @fin
        stx     g_pl
        lda     g_addr + 1
        bpl     @bajo
        jsr     aplicar                 ; >= $8000
        jmp     @tok
@bajo:  cuenta  7
        rts

; Letras (gn[0..g_n-1]) -> dirección, valor y comparación.
gg_decodificar:
        ; dirección alta = $80 | (n3 & 7) << 4 | (n5 & 7) | (n4 & 8)
        lda     gn + 3
        and     #7
        asl4
        sta     g_t
        lda     gn + 5
        and     #7
        ora     g_t
        sta     g_t
        lda     gn + 4
        and     #8
        ora     g_t
        ora     #$80
        sta     g_addr + 1
        ; dirección baja = (n2 & 7) << 4 | (n1 & 8) << 4 | (n4 & 7) | (n3 & 8)
        lda     gn + 2
        and     #7
        asl4
        sta     g_t
        lda     gn + 1
        and     #8
        asl4
        ora     g_t
        sta     g_t
        lda     gn + 4
        and     #7
        ora     g_t
        sta     g_t
        lda     gn + 3
        and     #8
        ora     g_t
        sta     g_addr
        ; valor = (n1 & 7) << 4 | (n0 & 8) << 4 | (n0 & 7) | (n5 o n7 & 8)
        lda     #5
        ldy     g_n
        cpy     #8
        bne     :+
        lda     #7
:       ldx     #1
        ldy     #0
        jsr     mezcla
        sta     g_val
        lda     #0
        sta     g_hay
        lda     g_n
        cmp     #8
        beq     :+
        jmp     aplicar
:       inc     g_hay
        ; comparación = (n7 & 7) << 4 | (n6 & 8) << 4 | (n6 & 7) | (n5 & 8)
        ldx     #7
        ldy     #6
        lda     #5
        jsr     mezcla
        sta     g_cmp
        jmp     aplicar

; ((gn[X] & 7) << 4) | ((gn[Y] & 8) << 4) | (gn[Y] & 7) | (gn[A] & 8)
mezcla: sta     g_t2
        lda     gn,x
        and     #7
        asl4
        sta     g_t
        lda     gn,y
        and     #8
        asl4
        ora     g_t
        sta     g_t
        lda     gn,y
        and     #7
        ora     g_t
        sta     g_t
        ldx     g_t2
        lda     gn,x
        and     #8
        ora     g_t
        rts

; ---------------------------------------------------------------------------------------------- aplicar
; g_addr ($8000-$FFFF), g_val, g_hay y g_cmp.
aplicar:
        lda     REG + 4
        cmp     #MAX_COD
        bcc     :+
        rts                             ; ya hay 32: los demás se ignoran
:       cuenta  4                       ; leídos
        lda     g_hay
        bne     @cmp
        ; ---- sin comparación
        lda     l_prg16
        cmp     #3
        bcs     @grande
        ; PRG de 16 o 32 KiB: (A - $8000) & (P - 1)
        lda     g_addr + 1
        and     #$7F
        ldx     l_prg16
        cpx     #2
        beq     :+
        and     #$3F
:       sta     g_o + 1
        lda     g_addr
        sta     g_o
        lda     #0
        sta     g_o + 2
        bpl     @poke
@grande:
        lda     g_addr + 1
        cmp     #$C0
        bcs     :+
        jmp     saltado                 ; en $8000-$BFFF: no se sabe qué banco hay
:       lda     l_prg16                 ; último banco de 16 KiB: ((P16 - 1) << 14) | (A & $3FFF)
        sec
        sbc     #1
        pha
        lsr
        lsr
        sta     g_o + 2
        pla
        and     #3
        asl
        asl
        asl
        asl
        asl
        asl
        sta     g_t
        lda     g_addr + 1
        and     #$3F
        ora     g_t
        sta     g_o + 1
        lda     g_addr
        sta     g_o
@poke:  jsr     acceso
        lda     g_val
        sta     (nombre),y
        cuenta  5
        rts
        ; ---- con comparación: cada página de 8 KiB
@cmp:   lda     #0
        sta     g_p
        sta     g_cambio
@pag:   lda     g_p                     ; desplazamiento = p << 13 | (A & $1FFF)
        lsr
        lsr
        lsr
        sta     g_o + 2
        lda     g_p
        and     #7
        asl
        asl
        asl
        asl
        asl
        sta     g_t
        lda     g_addr + 1
        and     #$1F
        ora     g_t
        sta     g_o + 1
        lda     g_addr
        sta     g_o
        jsr     acceso
        lda     (nombre),y
        cmp     g_cmp
        bne     @sig
        lda     g_val
        sta     (nombre),y
        inc     g_cambio
@sig:   inc     g_p
        lda     g_p
        cmp     g_pags
        bne     @pag
        lda     g_cambio
        beq     saltado
        cuenta  5
        rts
saltado:
        cuenta  6
        rts

; Pone el reg 128 y `nombre` (zp) en la ventana para el desplazamiento g_o (24 bits); Y = 0.
acceso: lda     g_o + 1
        lsr
        lsr
        lsr
        sta     g_t
        lda     g_o + 2
        asl
        asl
        asl
        asl
        asl
        ora     g_t
        ldx     #REG_PRG
        stx     REG_SEL
        sta     REG_DAT
        ldx     #0
        stx     REG_SEL                 ; el dato SPI otra vez en $4401
        lda     g_o + 1
        and     #7
        ora     #>VENTANA
        sta     nombre + 1
        lda     g_o
        sta     nombre
        ldy     #0
        rts

        .segment "GGOVL"
firma:  .byte   "N8GG"
n_gg:   .byte   "GG         "
letras: .byte   "APZLGITYEOXUKSVN"
ext_tab: .byte   "txtsrm"
