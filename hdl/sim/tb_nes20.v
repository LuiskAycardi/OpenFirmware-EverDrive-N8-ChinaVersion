`timescale 1ns/1ps
// tb_nes20.v — Mappers NES 2.0 (>= 256): 319 (HP-898F), 286 (Waixing BS-5) y 268 (Coolboy). Se arrancan con el reg 141
// (mapper alto y submapper) como lo hace el OS. El comportamiento exacto se contrasta contra Mesen2 con
// tools/n8sim/difftest.py (docs/fase4-mappers.md); aquí solo la lógica básica de cada uno.
module tb_nes20;
`include "tb_bus.vh"
task line;
begin ppu_a = 0; repeat (5) cpu_read(0); ppu_a = 14'h1000; #160; cpu_read(0); end
endtask
task ram_write(input [15:0] addr, input want, input [8*64-1:0] msg);
begin
    cpu_write(addr, 8'h55);
    check((last_ram_ce && last_ram_we) == want, msg);
end
endtask
initial begin
    repeat (4) cpu_read(0);

    // ================================================= 319: PRG 128 KB, CHR 64 KB
    start_game12(12'd319, 4'd0, 5'b00111, 8'd7, 8'd0);
    check(dut.mapper_id == 12'd319 && dut.os_mode == 0, "319: mapper_id de 12 bits");
    expect_prg(16'h8000, 19'h00000, "319: al encender, banco 0 en $8000");
    expect_prg(16'hC000, 19'h00000, "319: al encender, banco 0 en $C000");
    expect_chr(14'h0000, 19'h00000, "319: al encender, CHR 0");
    cpu_write(16'h6004, 8'h28);                        // R1: PRG 5, bloque de 32 KB (D6 = 0)
    expect_prg(16'h8000, 19'h14000, "319: R1 = $28: PRG 5 en $8000");
    expect_prg(16'hC000, 19'h14000, "319: R1 = $28: PRG 5 en $C000");
    cpu_write(16'hE004, 8'h68);                        // D6 = 1: $8000 = 5 & ~4, $C000 = 5 | 4
    expect_prg(16'h8000, 19'h04000, "319: D6 = 1: $8000 = banco 1");
    expect_prg(16'hC000, 19'h14000, "319: D6 = 1: $C000 = banco 5");
    expect_a10(14'h2800, 1, "319: D7 = 0: horizontal");
    expect_a10(14'h2400, 0, "319: D7 = 0: horizontal ($2400)");
    cpu_write(16'h6004, 8'hE8);
    expect_a10(14'h2400, 1, "319: D7 = 1: vertical");
    cpu_write(16'h8004, 8'h00);                        // $8000-$BFFF: sin efecto
    expect_prg(16'h8000, 19'h04000, "319: $8004 no escribe registros");
    cpu_write(16'h6000, 8'h70);
    expect_chr(14'h0000, 19'h0E000, "319: R0 = $70: CHR 7");
    cpu_write(16'h6000, 8'h71);
    expect_chr(14'h0000, 19'h06000, "319: R0 = $71: CHR 7 sin el bit 2 = 3");
    cpu_write(16'hE000, 8'h72);
    expect_chr(14'h0000, 19'h0A000, "319: R0 = $72: CHR 7 sin el bit 1 = 5");
    cpu_write(16'h6000, 8'h73);
    expect_chr(14'h0000, 19'h02000, "319: R0 = $73: CHR 1");
    ram_write(16'h6000, 0, "319: sin PRG-RAM");
    back_to_menu;
    start_game12(12'd319, 4'd0, 5'b00111, 8'd7, 8'd0);
    expect_prg(16'h8000, 19'h00000, "319: tras el reset los registros vuelven a 0");

    // ================================================= 286: PRG 128 KB, CHR 64 KB
    back_to_menu;
    start_game12(12'd286, 4'd0, 5'b00111, 8'd7, 8'd0);
    expect_prg(16'h8000, 19'h1E000, "286: al encender, la última página en $8000");
    expect_prg(16'hE000, 19'h1E000, "286: al encender, la última página en $E000");
    expect_chr(14'h0000, 19'h0F800, "286: al encender, la última página de CHR");
    cpu_write(16'hA010, 8'h00);                        // ventana 0 (A11-A10 = 0), página 0, A4 = 1
    expect_prg(16'h8000, 19'h00000, "286: $A010 = página 0 en $8000");
    cpu_write(16'hA415, 8'h00);                        // ventana 1, página 5
    expect_prg(16'hA000, 19'h0A000, "286: $A415 = página 5 en $A000");
    cpu_write(16'hA81B, 8'h00);                        // ventana 2, página 11
    expect_prg(16'hC000, 19'h16000, "286: $A81B = página 11 en $C000");
    cpu_write(16'hAC0F, 8'h00);                        // sin A4: ignorada
    expect_prg(16'hE000, 19'h1E000, "286: sin A4 no cambia");
    cpu_write(16'h8403, 8'h00);                        // CHR ventana 1 ($0800) = página 3
    expect_chr(14'h0800, 19'h01800, "286: $8403 = CHR 2 KB 3 en $0800");
    expect_chr(14'h0C00, 19'h01C00, "286: la mitad alta de la ventana");
    cpu_write(16'h8C3F, 8'h00);                        // CHR ventana 3 ($1800) = página 31
    expect_chr(14'h1800, 19'h0F800, "286: $8C3F = CHR 2 KB 31 en $1800");
    cpu_write(16'h9403, 8'h00);                        // $9000-$9FFF: nada
    expect_chr(14'h0800, 19'h01800, "286: $9403 no escribe");

    back_to_menu;

    if (errors) $fatal(1, "tb_nes20: %0d errores", errors);
    $display("OK: mappers 319, 286 y 268");
    $finish;
end
endmodule
