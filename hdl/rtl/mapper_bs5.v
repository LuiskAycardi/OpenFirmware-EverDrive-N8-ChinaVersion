`timescale 1ns/1ps
// mapper_bs5.v — Mapper NES 2.0 286 (Waixing BS-5, multicart de 4 juegos). Implementación propia (clean room).
// Cuatro ventanas de PRG de 8 KB ($8000, $A000, $C000, $E000) y cuatro de CHR de 2 KB ($0000, $0800, $1000, $1800),
// elegidas por A11-A10 de la dirección de escritura (no por el dato):
//   $8000-$8FFF: CHR 2 KB de la ventana A11-A10 = A4-A0
//   $A000-$AFFF: PRG 8 KB de la ventana A11-A10 = A3-A0, solo si el bit A(4 + DIP) = 1 (DIP de la placa: 2 interruptores,
//                aquí el valor por defecto de Mesen2, 0, o sea A4 = 1)
// Al encender las ocho ventanas apuntan a la última página (como Mesen2). Sin PRG-RAM. Salidas en activo-alto.

module mapper_bs5 (
    input  wire [14:0] cpu_a,
    input  wire [7:0]  cpu_d,
    input  wire        romsel_n,
    input  wire        cpu_rw,
    input  wire        m2,
    input  wire [13:0] ppu_a,
    input  wire        ppu_rd_n,
    input  wire        ppu_wr_n,
    input  wire [7:0]  cfg,
    input  wire        rst,
    input  wire        clk,
    input  wire [7:0]  map_id,

    output wire [18:10] prg_a,
    output wire        prg_rom_en,
    output wire        prg_ram_en,
    output wire        prg_wr,
    output wire [18:10] chr_a,
    output wire        chr_en,
    output wire        chr_wr,
    output wire        ciram_en,
    output wire        ciram_a10,
    output wire        irq,
    input  wire        repon,       // save states: escribe un programa de la M4K (ss_motor.v)
    input  wire        gancho,
    output wire [63:0] sst         // save states (tools/bios/ss_mapas.py)
);

    reg [5:0] pb [0:3];
    reg [7:0] cb [0:3];
    integer i;
    initial for (i = 0; i < 4; i = i + 1) begin pb[i] = 6'h3F; cb[i] = 8'hFF; end

    wire rom_wr = !romsel_n && !cpu_rw;
    always @(negedge m2) begin
        if (rst) begin
            for (i = 0; i < 4; i = i + 1) begin pb[i] <= 6'h3F; cb[i] <= 8'hFF; end
        end else if (rom_wr) begin
            // (repon: la página es el dato entero, para poder dejar también las del arranque)
            if (cpu_a[14:12] == 3'b000)                      cb[cpu_a[11:10]] <= repon ? cpu_d : {3'd0, cpu_a[4:0]};
            if (cpu_a[14:12] == 3'b010 && (cpu_a[4] || repon)) pb[cpu_a[11:10]] <= repon ? cpu_d[5:0] : {2'd0, cpu_a[3:0]};
        end
    end

    assign prg_rom_en = !romsel_n;
    assign prg_ram_en = 1'b0;
    assign prg_wr     = 1'b0;
    // bancos de 8 KB: A14-A13 eligen la ventana; PRG A18-A13 = página
    assign prg_a      = romsel_n ? 9'd0 : {pb[cpu_a[14:13]][5:0], cpu_a[12:10]};
    assign chr_a      = {cb[ppu_a[12:11]], ppu_a[10]};
    assign chr_en     = !ppu_a[13];
    assign chr_wr     = cfg[7] && !ppu_wr_n && !ppu_a[13];
    assign ciram_en   = ppu_a[13];
    assign ciram_a10  = cfg[0] ? ppu_a[10] : ppu_a[11];
    assign irq        = 1'b0;

    assign sst = {cb[3], cb[2], cb[1], cb[0], 2'd0, pb[3], 2'd0, pb[2], 2'd0, pb[1], 2'd0, pb[0]};

endmodule
