; nsf_ovl.s — el lanzador de NSF que no cabe en la ROM del OS (docs/reproductor-nsf.md). GPL-3.0-or-later, código
; propio.
;
; Se enlaza con el OS (n8os.cfg: segmento NSFOVL, para correr en $D500) pero no va en OS.BIN: ld65 lo deja en
; build/NSFOVL.BIN y el Makefile lo pone al principio de EDFC/NSFPLAY.BIN, delante del reproductor. nsf.s lo lee a la
; zona de trabajo y salta a su principio con ns_e = 0 (nsf_prep) o 1 (nsf_carga).
;
; nsf_prep: con el NSF recién abierto (r_ini, y su tamaño en ns_atam) comprueba la cabecera (pistas, dirección de
; carga en $8000-$FFFF, sin el chip del FDS, que pide RAM en $6000-$DFFF, y datos + (carga & $FFF) hasta 0x7F000) y
; deja el lanzamiento listo: mapper 31, 512 KiB de PRG, CHR-RAM, sin partida, l_nsf = el RBF, l_cfg = los chips que
; suenan con él y nsf_volv = el volumen del primero. El RBF es el 108 (el reproductor con el VRC7, siempre encendido:
; l_cfg = 0) si el NSF declara el VRC7 y ningún otro chip; si no, el 107 (VRC6, MMC5, N163 y 5B; mapper_nsf.v los lee
; en el reg 134: bits 2, 4, 5 y 6; volumen del primero de VRC6, 5B, N163, MMC5), y un VRC7 junto a otros no suena.
; nsf_carga: con el 107.RBF o el 108.RBF ya en el FPGA (modo OS), copia a la SRAM PRG el reproductor (4 KiB, al banco 127 =
; 0x7F000), la cabecera del NSF (a 0x7FE80, donde el reproductor la lee), en 0x7FF00 los chips que suenan (el
; reproductor los prepara y los enseña) y los datos del NSF desde 0x00000 + (dirección de carga & $FFF).
;
; El NSF se lanza como un juego del mapper 31 (bancos de 4 KiB en $5FF8-$5FFF, como pide el formato); al encender, el
; mapper pone el banco 127 (el reproductor) en $F000 y el juego arranca en su vector de reset.

        .setcpu "6502"
        .include "os.inc"

        .import sector, arch_ini, arch_reabrir, arch_leer, arch_avanzar, arch_abrir, dir_buscar, fat_error
        .import abrir_edfc, n_nsfplay, r_ini, l_prg16, l_chr8, l_cfg, pt_eep_tam, vol_reg, idioma_cargado
        .importzp nombre, l_mapper, l_nsf, nsf_volv, ns_atam, ns_e

NSFOVL_SEC = 2                  ; sectores de este trozo (nsf.s; n8os.cfg: NSFO mide NSFOVL_SEC * 512)
REG_PRG = 128                   ; banco de 2 KiB de la SRAM PRG en $4800-$4FFF
VENTANA = $4800

        .segment "ZEROPAGE"
ns_src: .res 2                  ; origen (en `sector`)
ns_dst: .res 2                  ; destino en la ventana
ns_n:   .res 2                  ; bytes que faltan del trozo
ns_ban: .res 1                  ; banco de la ventana
ns_tam: .res 3                  ; bytes de datos del NSF que faltan por copiar
ns_k:   .res 1
nsf_cfg: .res 1                 ; chips para el reg 134 (0 = ninguno que suene con el 107.RBF; con el 108, siempre 0)
nsf_vol: .res 1                 ; sitio en vol_reg del chip principal ($FF = ninguno)
ns_chip: .res 1                 ; byte $7B de la cabecera

        .segment "NSFOVL"
        lda     ns_e
        beq     prep
        jmp     carga

; ---- nsf_prep: el NSF otra vez desde el principio (la cabecera a `sector`) y las comprobaciones
prep:   ldx     #3
@r:     lda     r_ini,x
        sta     arch_ini,x
        dex
        bpl     @r
        jsr     arch_reabrir
        jsr     arch_leer
        bcc     :+
        jmp     @sd
:       lda     sector+6                ; pistas
        beq     @mal
        lda     sector+9                ; carga en $8000-$FFFF
        bpl     @mal
        lda     sector+$7B              ; chips de expansión: el del FDS no
        sta     ns_chip
        and     #$04
        bne     @fds
        jsr     chips
        sec                             ; datos = tamaño - 128
        lda     ns_atam
        sbc     #128
        sta     ns_tam
        lda     ns_atam+1
        sbc     #0
        sta     ns_tam+1
        lda     ns_atam+2
        sbc     #0
        sta     ns_tam+2
        lda     ns_atam+3
        sbc     #0
        bcc     @mal                    ; menos de 128 bytes
        bne     @grande
        clc                             ; datos + (carga & $FFF) hasta 0x7F000
        lda     ns_tam
        adc     sector+8
        lda     sector+9
        and     #$0F
        adc     ns_tam+1
        tax
        lda     ns_tam+2
        adc     #0
        cmp     #$07
        bcc     @vale
        bne     @grande
        cpx     #$F0
        bcs     @grande
@vale:  lda     #31                     ; mapper 31, 512 KiB de PRG, CHR-RAM, sin partida
        sta     l_mapper
        lda     #32
        sta     l_prg16
        lda     #0
        sta     l_chr8
        sta     pt_eep_tam
        sta     pt_eep_tam+1
        lda     nsf_cfg                 ; chips de expansión que suenan con el 107.RBF (con el 108: 0)
        sta     l_cfg
        ldx     nsf_vol                 ; volumen: el del chip principal; sin chips ($FF), el calibrado (4)
        bmi     @v4
        lda     vol_reg,x
        .byte   $2C                     ; (bit abs: se salta el lda #4)
@v4:    lda     #4
        sta     nsf_volv
        lda     ns_k                    ; el RBF (chips)
        sta     l_nsf
        clc
        rts
@grande:
        lda     #L_TAM
        sec
        rts
@fds:   lda     #L_NSFFDS
        sec
        rts
@mal:   lda     #L_NOINES
        sec
        rts
@sd:    lda     #L_SD
        sec
        rts

; ---- nsf_carga
carga:
        ; ---- el reproductor: EDFC/NSFPLAY.BIN, detrás de este trozo (8 sectores por idioma: inglés, español y
        ;      portugués; el del idioma del menú), a 0x7F000
        jsr     abrir_edfc
        bcc     :+
        jmp     @sd
:
        lda     #<n_nsfplay
        sta     nombre
        lda     #>n_nsfplay
        sta     nombre+1
        jsr     dir_buscar
        bcc     @hay
        lda     fat_error
        beq     :+
        jmp     @sd
:
        lda     #L_NSFPLAY
        sec
        rts
@hay:   jsr     arch_abrir
        lda     idioma_cargado          ; 0 inglés, 1 español, 2 portugués ($FF, a medio copiar: inglés)
        cmp     #3
        bcc     :+
        lda     #0
:       asl
        asl
        asl
        adc     #NSFOVL_SEC             ; (acarreo = 0) los primeros sectores son este trozo y los idiomas de antes
        sta     ns_k
@salta: jsr     arch_avanzar
        bcc     :+
        jmp     @sd
:
        dec     ns_k
        bne     @salta
        lda     #$FE
        jsr     ventana_ini
        lda     #8
        sta     ns_k
@s:     jsr     arch_leer
        bcc     :+
        jmp     @sd
:
        jsr     sector_entero
        jsr     arch_avanzar            ; (después del último puede no haber más: da igual)
        dec     ns_k
        bne     @s
        ; ---- el NSF desde el principio: la cabecera a $FE80 del reproductor
        ldx     #3
@r:     lda     r_ini,x
        sta     arch_ini,x
        dex
        bpl     @r
        jsr     arch_reabrir
        jsr     arch_leer
        bcc     :+
        jmp     @sd
:
        lda     #$FF
        jsr     ventana_ini
        lda     #<(VENTANA + $680)
        sta     ns_dst
        lda     #>(VENTANA + $680)
        sta     ns_dst+1
        lda     #<sector
        sta     ns_src
        lda     #>sector
        sta     ns_src+1
        lda     #128
        sta     ns_n
        lda     #0
        sta     ns_n+1
        jsr     copiar
        ; ---- 0x7FF00: los chips que suenan (los de la cabecera que lleva el RBF)
        lda     #$39                    ; 107: VRC6, MMC5, N163 y 5B
        ldx     l_nsf
        cpx     #108
        bne     :+
        lda     #$02                    ; 108: el VRC7
:       and     ns_chip
        ldy     #0
        sta     (ns_dst),y              ; (ns_dst = la ventana + $700, justo detrás de la cabecera)
        ; ---- los datos, desde 0x00000 + (carga & $FFF)
        lda     sector+9
        and     #$0F
        lsr
        lsr
        lsr
        jsr     ventana_ini
        lda     sector+9
        and     #$07
        ora     #>VENTANA
        sta     ns_dst+1
        lda     sector+8
        sta     ns_dst
        lda     #<(sector + 128)
        sta     ns_src
        lda     #>(sector + 128)
        sta     ns_src+1
        lda     #<384
        sta     ns_n
        lda     #>384
        sta     ns_n+1
        jsr     trozo
@sig:   lda     ns_tam
        ora     ns_tam+1
        ora     ns_tam+2
        beq     @fin
        jsr     arch_avanzar
        bcc     :+
        jmp     @sd
:
        jsr     arch_leer
        bcc     :+
        jmp     @sd
:
        jsr     sector_entero_tam
        jmp     @sig
@fin:   clc
        rts
@sd:    lda     #L_SD
        sec
        rts

; nsf_cfg y nsf_vol desde ns_chip. Bits de la cabecera: 0 VRC6, 1 VRC7, 2 FDS, 3 MMC5, 4 N163, 5 5B. Volumen: el
; primero en este orden: VRC6, 5B, N163, MMC5 (sitios 1, 3, 4 y 5 de vol_reg). Y l_nsf = el RBF: el 108 si el único
; chip es el VRC7 (nsf_cfg = 0, volumen el del VRC7: sitio 2); si no, el 107. Lo deja en ns_k: prep lo pasa a l_nsf
; solo si el NSF vale.
chips:  ldx     #107
        lda     ns_chip
        and     #$3B                    ; VRC6, VRC7, MMC5, N163 y 5B
        cmp     #$02
        bne     :+
        ldx     #108
:       stx     ns_k
        lda     #0
        sta     nsf_cfg
        lda     #$FF
        sta     nsf_vol
        ldx     #3
@c:     lda     ns_chip
        and     ch_bit,x
        beq     @n
        lda     nsf_cfg
        ora     ch_cfg,x
        sta     nsf_cfg
        lda     ch_vol,x
        sta     nsf_vol
@n:     dex
        bpl     @c
        lda     ns_k
        cmp     #108
        bne     :+
        lda     #2
        sta     nsf_vol
:       rts

; Ventana $4800 = banco A de 2 KiB de la SRAM PRG, destino al principio de la ventana.
ventana_ini:
        sta     ns_ban
        jsr     pon_ventana
        lda     #<VENTANA
        sta     ns_dst
        lda     #>VENTANA
        sta     ns_dst+1
        rts
pon_ventana:
        ldx     #REG_PRG
        stx     REG_SEL
        sta     REG_DAT
        lda     #0
        sta     REG_SEL
        rts

; Los 512 bytes de `sector` a la ventana (sector_entero), o hasta lo que quede del NSF (sector_entero_tam).
sector_entero:
        lda     #<sector
        sta     ns_src
        lda     #>sector
        sta     ns_src+1
        lda     #0
        sta     ns_n
        lda     #2
        sta     ns_n+1
        jmp     copiar
sector_entero_tam:
        lda     #<sector
        sta     ns_src
        lda     #>sector
        sta     ns_src+1
        lda     #0
        sta     ns_n
        lda     #2
        sta     ns_n+1
        ; sigue en trozo
; ns_n = el mínimo de ns_n y ns_tam; ns_tam -= ns_n; copia.
trozo:  lda     ns_tam+2
        bne     @resta
        lda     ns_tam+1
        cmp     ns_n+1
        bcc     @queda
        bne     @resta
        lda     ns_tam
        cmp     ns_n
        bcs     @resta
@queda: lda     ns_tam
        sta     ns_n
        lda     ns_tam+1
        sta     ns_n+1
@resta: sec
        lda     ns_tam
        sbc     ns_n
        sta     ns_tam
        lda     ns_tam+1
        sbc     ns_n+1
        sta     ns_tam+1
        lda     ns_tam+2
        sbc     #0
        sta     ns_tam+2
        lda     ns_n
        ora     ns_n+1
        bne     copiar
        rts

; Copia ns_n bytes (> 0) de (ns_src) a (ns_dst), pasando al banco siguiente al llegar al final de la ventana.
copiar: ldy     #0
@b:     lda     (ns_src),y
        sta     (ns_dst),y
        inc     ns_src
        bne     :+
        inc     ns_src+1
:       inc     ns_dst
        bne     @c
        inc     ns_dst+1
        lda     ns_dst+1
        cmp     #>(VENTANA + $800)
        bne     @c
        lda     #>VENTANA
        sta     ns_dst+1
        inc     ns_ban
        lda     ns_ban
        jsr     pon_ventana
        ldy     #0
@c:     lda     ns_n
        bne     :+
        dec     ns_n+1
:       dec     ns_n
        lda     ns_n
        ora     ns_n+1
        bne     @b
        rts


; (tablas) de menos a más prioridad para el volumen (el último que se encuentra manda): MMC5, N163, 5B, VRC6
ch_bit:     .byte $08, $10, $20, $01
ch_cfg:     .byte $10, $20, $40, $04
ch_vol:     .byte 5, 4, 3, 1
