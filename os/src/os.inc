; os.inc — constantes comunes del OS propio del N8 clon (GPL-3.0-or-later).

PPUCTRL   = $2000
PPUMASK   = $2001
PPUSTATUS = $2002
PPUSCROLL = $2005
PPUADDR   = $2006
PPUDATA   = $2007
APU_DMC   = $4010
APU_EST   = $4015
MANDO1    = $4016
MANDO2    = $4017
APU_CONT  = $4017
REG_SEL   = $4400               ; número de registro (CPLD y FPGA)
REG_DAT   = $4401               ; dato
CPLD_MODO = $4402               ; modo del CPLD: 3 normal, 5 mientras se configura el FPGA
CPLD_EST  = $4403               ; lectura: estado del CPLD (bit 0: SPI libre)
CPLD_CFG  = $4403               ; escritura: byte de configuración del FPGA (con CPLD_MODO = 5)
REG_CHR   = 130                 ; FPGA, modo OS: banco de la CHR visible en $0000-$1FFF de la PPU

; pantalla del menú (principal.s): filas de la lista por página y letras de cada fila (columnas 1-30 de la nametable)
FILAS     = 20
ANCHO     = 30

; tipos de arranque (arranque.s)
TIPO_FRIO   = 0                 ; la BIOS acaba de cargar el OS.BIN
TIPO_RESET  = 1                 ; reset (botón o kit Lava) estando en el OS
TIPO_VUELTA = 2                 ; reset estando en un juego: el RBF ha vuelto al modo OS

; caracteres de la fuente fuera de ASCII (herramientas/fuente.py)
C_a = $80                       ; á
C_e = $81                       ; é
C_i = $82                       ; í
C_o = $83                       ; ó
C_u = $84                       ; ú
C_n = $85                       ; ñ
C_ud = $86                      ; ü
C_A = $87                       ; Á
C_E = $88                       ; É
C_I = $89                       ; Í
C_O = $8A                       ; Ó
C_U = $8B                       ; Ú
C_N = $8C                       ; Ñ
C_UD = $8D                      ; Ü
C_INT = $8E                     ; ¿
C_EXC = $8F                     ; ¡
C_CURSOR = $92                  ; cursor del menú
C_IZQ = $93                     ; ◀
C_PUNTOS = $94                  ; … (nombre cortado)
C_BLOQUE = $95                  ; bloque macizo (código del modo banco)
C_at = $96                      ; ã
C_ot = $97                      ; õ
C_ac = $98                      ; â
C_ec = $99                      ; ê
C_oc = $9A                      ; ô
C_cc = $9B                      ; ç
C_ag = $9C                      ; à
C_AC = $9D                      ; Â

; motivos por los que no se puede lanzar un juego (lanzar.s)
L_NOINES    = 1                 ; no empieza por "NES" $1A
L_TAM       = 2                 ; PRG o CHR fuera de lo que cabe (512 KiB cada una)
L_MAPROUT   = 3                 ; no está EDFC/MAPROUT.BIN
L_SINMAPPER = 4                 ; MAPROUT no tiene RBF para ese mapper
L_SINRBF    = 5                 ; no está EDFC/MAPS/NNN.RBF
L_FRAG      = 6                 ; el RBF no está contiguo en la tarjeta
L_SD        = 7                 ; error de lectura (fat_error)
L_FPGA      = 8                 ; no llegan los datos durante la configuración
; (9 = M_PROF, en principal.s)
L_SINSAVE   = 10                ; no está la carpeta EDFC/SAVE
L_LLENA     = 11                ; no hay sitio en la SD para una partida nueva
L_ESCRIBIR  = 12                ; error al escribir en la SD (pt_err)
L_PERDIDA   = 13                ; la partida de EDFC/SAVE está vacía (0 bytes)
L_PENDIENTE = 14                ; no se pudo guardar la partida anterior: no se lanza nada (pt_err)
; resultados de partida_pendiente (partida.s), que el menú enseña al arrancar
M_GUARDADA   = 15
M_NOGUARDADA = 16               ; (pt_err)
M_PERDIDA    = 17
M_NOARCH     = 18               ; modo banco: la ruta de la lista no está en la SD
; discos FDS (fds.s)
L_FDSMAL    = 19                ; imagen .fds mal formada (tamaño o bloque 1)
L_FDSNO     = 20                ; disco con rutina de disco propia: no carga con la BIOS parcheada
L_SINBIOS   = 21                ; no está EDFC/DISKSYS.ROM
L_BIOSEMU   = 22                ; BIOS FDS de un emulador (no corre en una consola)
L_BIOSRARA  = 23                ; BIOS FDS desconocida o de otro tamaño
M_DISCO     = 24                ; al arrancar: disco FDS guardado en la SD (fds_ovl.s)
; EEPROM serie del Bandai (eeprom.s)
L_EEPROM    = 25                ; la ventana de la EEPROM no responde (RBF sin ella o lectura que no llega)
M_EEPPERD   = 26                ; al arrancar: la consola se apagó sin RESET y la EEPROM de esa sesión se perdió
; idiomas (idioma.s)
L_SINLANG   = 27                ; no está EDFC/LANG.BIN (o no es de esta versión del OS, o no cuadra su suma)
; reproductor NSF (nsf.s)
L_NSFFDS    = 28                ; NSF con el chip del FDS (necesita RAM que el mapper 31 no tiene)
L_NSFPLAY   = 29                ; no está EDFC/NSFPLAY.BIN


; overlays bajo demanda (overlay.s): código que corre en el banco 8 de la PRG-RAM ($7000-$7FFF) y se lee del OS.BIN de la
; tarjeta (cola de 16 KiB: cuatro ranuras de 4 KiB, offset de archivo id x 4096) justo antes de usarlo.
OVL_RUN   = $7000
OVL_TAB   = OVL_RUN + $10       ; tabla de saltos (jmp, 3 bytes cada entrada)
OVL_FDS   = 0                   ; fds_ovl.s: tabla = fds_cargar, fds_pendiente, fds_bios
OVL_OPC   = 1                   ; opciones.s: tabla = opc_pantalla
OVL_EEP   = 2                   ; eeprom.s: tabla = eep_cargar, eep_volcar, eep_aviso
OVL_GG    = 3                   ; gg.s: tabla = gg_aplicar (trucos Game Genie al lanzar un .nes)
; códigos de ovl_cargar (el mensaje L_SD los enseña como «SD read error: xx», en fat_error)
OVL_E_NOHAY = $F1               ; no está EDFC/OS.BIN, no mide 48 KiB o no está contiguo en la tarjeta
OVL_E_OTRA  = $F2               ; la ranura no tiene cabecera N8OV, su id o el id de compilación del OS
OVL_E_SD    = $F3               ; error de lectura de la tarjeta

; Cabecera de cada ranura: "N8OV", id, id de compilación (4 bytes; sellar_os.py los rellena) y relleno hasta $7010.
.macro ovl_cabecera id
        .byte   "N8OV", id, 0, 0, 0, 0
        .res    7
.endmacro
