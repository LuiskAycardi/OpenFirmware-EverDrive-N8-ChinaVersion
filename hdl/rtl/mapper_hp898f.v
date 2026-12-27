`timescale 1ns/1ps
// mapper_hp898f.v — Mapper NES 2.0 319 (HP-898F / KD-7/9-E, multicart de 4 juegos). Implementación propia (clean room).
// Dos registros, en $6000-$7FFF y $E000-$FFFF (A14 y A13 a 1); A2 elige cuál (0 = R0, 1 = R1):
//   R0: CHR 8 KB = D6-D4 con el bit 2 anulado por D0 y el bit 1 anulado por D1.
//   R1: D5-D3 = PRG 16 KB, D6 = tamaño del bloque (el bit 2 del banco: $8000 lo pone a 0 y $C000 a 1 si D6 = 1),
//       D7 = mirroring (1 V, 0 H).
// Los dos registros arrancan en 0. Sin PRG-RAM ($6000-$7FFF son registros). Salidas en activo-alto.
// Comportamiento contrastado con Mesen2 (Hp898f.h, solo leído).

module mapper_hp898f (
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
    output wire [15:0] sst         // save states (tools/bios/ss_mapas.py)
);

    reg [7:0] r0, r1;
    initial begin r0 = 8'd0; r1 = 8'd0; end
    wire reg_wr = !cpu_rw && (cpu_a[14:13] == 2'b11);       // $6000-$7FFF y $E000-$FFFF
    always @(negedge m2) begin
        if (rst) begin r0 <= 8'd0; r1 <= 8'd0; end
        else if (reg_wr) begin
            if (cpu_a[2]) r1 <= cpu_d;
            else          r0 <= cpu_d;
        end
    end

    wire [2:0] prg_reg  = r1[5:3];
    wire       prg_mask = r1[6];
    wire [2:0] prg_bank = cpu_a[14] ? (prg_reg | {prg_mask, 2'b00}) : (prg_reg & ~{prg_mask, 2'b00});
    wire [2:0] chr_bank = r0[6:4] & ~{r0[0], r0[1], 1'b0};

    assign prg_rom_en = !romsel_n;
    assign prg_ram_en = 1'b0;
    assign prg_wr     = 1'b0;
    assign prg_a      = romsel_n ? 9'd0 : {1'b0, 1'b0, prg_bank, cpu_a[13:10]};
    assign chr_a      = {3'd0, chr_bank, ppu_a[12:10]};
    assign chr_en     = !ppu_a[13];
    assign chr_wr     = cfg[7] && !ppu_wr_n && !ppu_a[13];
    assign ciram_en   = ppu_a[13];
    assign ciram_a10  = r1[7] ? ppu_a[10] : ppu_a[11];
    assign irq        = 1'b0;

    assign sst = {r1, r0};

endmodule
