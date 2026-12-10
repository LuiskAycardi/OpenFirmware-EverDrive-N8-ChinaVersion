; fds_prueba.s — NSF de prueba del FDS para el 109.RBF (docs/reproductor-nsf.md). GPL-3.0-or-later, código propio.
; Una onda triangular en el FDS (la nota cambia con la pista, 3 pistas) y el NSF se escribe a sí mismo: PLAY cuenta
; los fotogramas en BASE + $1000 y BASE + $3000, e INIT guarda en $11/$12 lo que había al empezar (0 si el
; reproductor repuso el NSF). Ver LEEME.md para compilarlo con y sin bancos.
        .segment "HDR"
        .byte "NESM", $1A, 1, 3, 1
        .word BASE, init, play
        .byte "FDS prueba"
        .res 22, 0
        .res 32, 0
        .res 32, 0
        .word 16639
        .byte B0,B1,B2,B3,B4,B5,B6,B7
        .word 0
        .byte 0, $04, 0, 0, 0, 0
        .segment "CODE"
        .org BASE
init:   sta     $10             ; la pista
        lda     cuenta          ; lo que había al empezar (debe ser 0 en cada pista)
        sta     $11
        lda     cuenta2
        sta     $12
        lda     #$80
        sta     $4089
        ldx     #0
@w:     txa
        cmp     #32
        bcc     :+
        eor     #63
:       asl
        and     #63
        sta     $4040,x
        inx
        cpx     #64
        bne     @w
        lda     #0
        sta     $4089
        lda     #$80
        sta     $4087
        lda     #$E8
        sta     $408A
        lda     #$A0            ; volumen 32
        sta     $4080
        ldx     $10
        lda     notas,x
        sta     $4082
        lda     #$02
        sta     $4083
        rts
play:   inc     cuenta
        inc     cuenta2
        lda     cuenta
        and     #$3F
        bne     :+
        lda     $4080           ; (solo para tocar algo)
:       rts
notas:  .byte $40, $80, $C0
        .res    BASE + $1000 - *, $EA
cuenta: .byte 0                 ; $7000
        .res    $2000 - 1, $EA
cuenta2: .byte 0                ; $9000
        .res    $100, $EA
