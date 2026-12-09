`timescale 1ns/1ps
// tb_nes20_sub.v — Submapper NES 2.0 (reg 141, bits 7-4) en mappers que ya existían (fase A2): VRC2/4 (21, 23, 25), protección
// de CHR del 185, Holy Diver / Cosmo Carrier (78) y MC-ACC del mapper 4 (IRQ cada 8 bajadas de A12). Con submapper 0 cada
// mapper sigue con su heurística de siempre (también se comprueba). El comportamiento fino frente a Mesen2 está en
// tools/n8sim/difftest.py (docs/fase4-mappers.md).
module tb_nes20_sub;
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

    // ================================================= 21: VRC4a (sub 1: A1/A2) y VRC4c (sub 2: A6/A7)
    start_game12(12'd21, 4'd2, 5'd7, 8'd7, 8'd0);
    cpu_write(16'hB000, 8'h0F);                        // CHR 0, nibble bajo
    cpu_write(16'hB040, 8'h01);                        // A6 = 1 -> registro alto (VRC4c)
    expect_chr(14'h0000, 19'h07C00, "21.2: A6 elige el registro alto: banco $1F");
    cpu_write(16'hB002, 8'h03);                        // A1 = 1 no cuenta en el VRC4c: otra vez el bajo
    expect_chr(14'h0000, 19'h04C00, "21.2: A1 no cuenta: banco $13");
    back_to_menu;
    start_game12(12'd21, 4'd1, 5'd7, 8'd7, 8'd0);
    cpu_write(16'hB000, 8'h0F);
    cpu_write(16'hB002, 8'h01);                        // A1 = 1 -> registro alto (VRC4a)
    expect_chr(14'h0000, 19'h07C00, "21.1: A1 elige el registro alto: banco $1F");
    cpu_write(16'hB040, 8'h03);                        // A6 no cuenta en el VRC4a: otra vez el bajo
    expect_chr(14'h0000, 19'h04C00, "21.1: A6 no cuenta: banco $13");
    back_to_menu;
    start_game12(12'd21, 4'd0, 5'd7, 8'd7, 8'd0);      // sin submapper: se mezclan (OR) las dos
    cpu_write(16'hB000, 8'h0F);
    cpu_write(16'hB040, 8'h01);
    expect_chr(14'h0000, 19'h07C00, "21.0: A6 sigue valiendo (heurística)");
    cpu_write(16'hB000, 8'h0F);
    cpu_write(16'hB002, 8'h02);
    expect_chr(14'h0000, 19'h0BC00, "21.0: A1 sigue valiendo (heurística): banco $2F");

    // ================================================= 23: VRC4e (sub 2: A2/A3) y VRC2b (sub 3: A0/A1)
    back_to_menu;
    start_game12(12'd23, 4'd2, 5'd7, 8'd7, 8'd0);
    cpu_write(16'h9000, 8'h02);                        // VRC4: 2 = pantalla A
    expect_a10(14'h2400, 0, "23.2: mirroring de 2 bits (pantalla A)");
    cpu_write(16'hF000, 8'h0E); cpu_write(16'hF004, 8'h0F);   // latch $FE (A2 = 1 -> nibble alto)
    cpu_write(16'hF008, 8'h06);                        // control: IRQ activa, por ciclos
    repeat (8) cpu_read(16'h0000);
    check(irq_n === 0, "23.2: VRC4e con IRQ");
    back_to_menu;
    start_game12(12'd23, 4'd3, 5'd7, 8'd7, 8'd0);
    cpu_write(16'h9000, 8'h02);                        // VRC2: solo D0 = 0 -> vertical
    expect_a10(14'h2400, 1, "23.3: VRC2b: mirroring de 1 bit (vertical)");
    cpu_write(16'hF000, 8'h0E); cpu_write(16'hF001, 8'h0F);   // latch $FE (A0 = 1 -> nibble alto)
    cpu_write(16'hF002, 8'h06);                        // control (A1 = 1): IRQ activa por ciclos (un VRC4)
    repeat (8) cpu_read(16'h0000);
    check(irq_n === 1, "23.3: VRC2b sin IRQ");
    cpu_write(16'hB000, 8'h0F);
    cpu_write(16'hB001, 8'h01);                        // A0 = 1 -> registro alto (VRC2b: A0 = A0)
    expect_chr(14'h0000, 19'h07C00, "23.3: A0 elige el registro alto: banco $1F");
    back_to_menu;
    start_game12(12'd23, 4'd0, 5'd7, 8'd7, 8'd0);
    cpu_write(16'h9000, 8'h02);
    expect_a10(14'h2400, 0, "23.0: mirroring de 2 bits como siempre");

    // ================================================= 25: VRC4d (sub 2: A3/A2) y VRC2c (sub 3)
    back_to_menu;
    start_game12(12'd25, 4'd2, 5'd7, 8'd7, 8'd0);
    cpu_write(16'hB000, 8'h0F);
    cpu_write(16'hB008, 8'h01);                        // A3 = 1 -> registro alto
    expect_chr(14'h0000, 19'h07C00, "25.2: A3 elige el registro alto: banco $1F");
    cpu_write(16'hB001, 8'h03);                        // A0/A1 no cuentan en el VRC4d
    expect_chr(14'h0000, 19'h04C00, "25.2: A0 no cuenta: banco $13");
    back_to_menu;
    start_game12(12'd25, 4'd1, 5'd7, 8'd7, 8'd0);
    cpu_write(16'hB000, 8'h0F);
    cpu_write(16'hB002, 8'h01);                        // A1 = 1 -> registro alto (VRC4b)
    expect_chr(14'h0000, 19'h07C00, "25.1: A1 elige el registro alto: banco $1F");
    cpu_write(16'hB008, 8'h03);                        // A3 no cuenta en el VRC4b
    expect_chr(14'h0000, 19'h04C00, "25.1: A3 no cuenta: banco $13");
    back_to_menu;
    start_game12(12'd25, 4'd3, 5'd7, 8'd7, 8'd0);
    cpu_write(16'h9000, 8'h02);
    expect_a10(14'h2400, 1, "25.3: VRC2c: mirroring de 1 bit (vertical)");

    // ================================================= 185: protección de CHR por submapper
    back_to_menu;
    start_game12(12'd185, 4'd5, 5'd1, 8'd0, 8'd0);
    cpu_write(16'h8000, 8'h01);
    ppu_access(14'h0000, 0); check(!chr_ce_n, "185.5: D1-D0 = 1: CHR activa");
    cpu_write(16'h8000, 8'h02);
    ppu_access(14'h0000, 0); check(chr_ce_n, "185.5: D1-D0 = 2: CHR desactivada");
    cpu_write(16'h8000, 8'h00);
    ppu_access(14'h0000, 0); check(chr_ce_n, "185.5: D1-D0 = 0: CHR desactivada");
    back_to_menu;
    start_game12(12'd185, 4'd4, 5'd1, 8'd0, 8'd0);
    cpu_write(16'h8000, 8'h00);
    ppu_access(14'h0000, 0); check(!chr_ce_n, "185.4: D1-D0 = 0: CHR activa");
    cpu_write(16'h8000, 8'h01);
    ppu_access(14'h0000, 0); check(chr_ce_n, "185.4: D1-D0 = 1: CHR desactivada");
    back_to_menu;
    start_game12(12'd185, 4'd7, 5'd1, 8'd0, 8'd0);
    cpu_write(16'h8000, 8'h13);
    ppu_access(14'h0000, 0); check(!chr_ce_n, "185.7: D1-D0 = 3 ($13): CHR activa");
    back_to_menu;
    start_game12(12'd185, 4'd0, 5'd1, 8'd0, 8'd0);     // heurística: (D & $0F) != 0 y D != $13
    cpu_write(16'h8000, 8'h02);
    ppu_access(14'h0000, 0); check(!chr_ce_n, "185.0: D = 2: CHR activa (heurística)");
    cpu_write(16'h8000, 8'h13);
    ppu_access(14'h0000, 0); check(chr_ce_n, "185.0: D = $13: CHR desactivada (heurística)");
    cpu_write(16'h8000, 8'h00);
    ppu_access(14'h0000, 0); check(chr_ce_n, "185.0: D = 0: CHR desactivada (heurística)");

    // ================================================= 78: Holy Diver (sub 3) y Cosmo Carrier (sub 1)
    back_to_menu;
    start_game12(12'd78, 4'd3, 5'd7, 8'd7, 8'd0);       // sin la marca de 4 pantallas en la cabecera
    cpu_write(16'h8000, 8'h08);
    expect_a10(14'h2400, 1, "78.3: Holy Diver: D3 = 1 vertical ($2400)");
    expect_a10(14'h2000, 0, "78.3: Holy Diver: D3 = 1 vertical ($2000)");
    back_to_menu;
    start_game12(12'd78, 4'd1, 5'd7, 8'd7, 8'h08);      // con la marca: el submapper manda
    cpu_write(16'h8000, 8'h08);
    expect_a10(14'h2000, 1, "78.1: Cosmo Carrier: D3 = 1 pantalla B ($2000)");
    expect_a10(14'h2400, 1, "78.1: Cosmo Carrier: D3 = 1 pantalla B ($2400)");
    back_to_menu;
    start_game12(12'd78, 4'd0, 5'd7, 8'd7, 8'h08);      // heurística: la marca elige Holy Diver
    cpu_write(16'h8000, 8'h08);
    expect_a10(14'h2000, 0, "78.0: con la marca de 4 pantallas, Holy Diver");
    back_to_menu;

    // ================================================= 4: MC-ACC (sub 3): una IRQ de cada 8 bajadas de A12
    begin : mcacc
        integer n;
        back_to_menu;
        start_game12(12'd4, 4'd0, 5'd7, 8'd7, 8'd0);
        cpu_write(16'hC000, 8'd1); cpu_write(16'hC001, 8'd0); cpu_write(16'hE001, 8'd0);
        n = 0; while (irq_n !== 0 && n < 40) begin line; n = n + 1; end
        check(n == 2, "4.0: MMC3: la IRQ salta a la segunda subida");
        back_to_menu;
        start_game12(12'd4, 4'd3, 5'd7, 8'd7, 8'd0);
        cpu_write(16'hC000, 8'd1); cpu_write(16'hC001, 8'd0); cpu_write(16'hE001, 8'd0);
        n = 0; while (irq_n !== 0 && n < 40) begin line; n = n + 1; end
        check(n == 9, "4.3: MC-ACC: cuenta una de cada 8 bajadas de A12 (la 1.ª y la 9.ª)");
        cpu_write(16'hE000, 8'd0); #100;
        check(irq_n === 1, "4.3: $E000 reconoce la IRQ");
        back_to_menu;
    end

    if (errors) $fatal(1, "tb_nes20_sub: %0d errores", errors);
    $display("OK: submappers NES 2.0 en los mappers existentes");
    $finish;
end
endmodule
