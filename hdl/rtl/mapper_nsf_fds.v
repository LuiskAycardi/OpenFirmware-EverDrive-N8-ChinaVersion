`timescale 1ns/1ps
// mapper_nsf_fds.v — El reproductor NSF del 109.RBF: mapper_nsf.v con el chip del FDS (snd_fds.v) en lugar de los
// del 107.RBF, RAM en $6000-$DFFF (la SRAM PRG) y bancos también en $5FF6/$5FF7, como piden los NSF del FDS. El OS
// lo carga para los NSF que declaran el FDS (docs/reproductor-nsf.md). GPL-3.0-or-later.
module mapper_nsf_fds (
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
    input  wire [5:0]  chr_size,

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
    output wire [7:0]  cpu_dout,
    output wire [7:0]  cpu_doe,
    output wire [9:0]  snd
);
    mapper_nsf #(.FDS(1)) nsf (
        .cpu_a(cpu_a), .cpu_d(cpu_d), .romsel_n(romsel_n), .cpu_rw(cpu_rw), .m2(m2), .ppu_a(ppu_a),
        .ppu_rd_n(ppu_rd_n), .ppu_wr_n(ppu_wr_n), .cfg(cfg), .rst(rst), .clk(clk), .map_id(map_id),
        .chr_size(chr_size), .prg_a(prg_a), .prg_rom_en(prg_rom_en), .prg_ram_en(prg_ram_en), .prg_wr(prg_wr),
        .chr_a(chr_a), .chr_en(chr_en), .chr_wr(chr_wr), .ciram_en(ciram_en), .ciram_a10(ciram_a10), .irq(irq),
        .cpu_dout(cpu_dout), .cpu_doe(cpu_doe), .snd(snd));
endmodule
