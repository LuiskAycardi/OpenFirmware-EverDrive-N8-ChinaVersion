// tb_nsf_niveles.v — los niveles (0-3) de $5810-$5837 del 107.RBF (nsf_niveles.v y mapper_nsf.v) contra un modelo
// de referencia independiente (en JavaScript, en el emulador EmuDrive N8): 400 muestras de una secuencia de escrituras
// al sonido de la consola (envolventes, contadores de duración, triángulo, DMC con y sin bucle) y a los chips.
// sim/nsf_niveles_vec.txt: W dirección dato | I ciclos | R (leer los 22 registros). sim/nsf_niveles_ref.hex: lo esperado.
// GPL-3.0-or-later.
`timescale 1ns/1ps
module tb;
  reg [14:0] cpu_a = 0; reg [7:0] cpu_d = 0; reg romsel_n = 1, cpu_rw = 1, m2 = 0, rst = 1, clk = 0;
  wire [18:10] prg_a, chr_a; wire prg_rom_en, prg_ram_en, prg_wr, chr_en, chr_wr, ciram_en, ciram_a10, irq; wire [7:0] dout, doe; wire [9:0] snd;
  always #10 clk = ~clk;
  mapper_nsf dut (.cpu_a(cpu_a), .cpu_d(cpu_d), .romsel_n(romsel_n), .cpu_rw(cpu_rw), .m2(m2), .ppu_a(14'd0), .ppu_rd_n(1'b1), .ppu_wr_n(1'b1),
    .cfg(8'hF4), .rst(rst), .clk(clk), .map_id(8'd31), .chr_size(6'd0), .prg_a(prg_a), .prg_rom_en(prg_rom_en), .prg_ram_en(prg_ram_en),
    .prg_wr(prg_wr), .chr_a(chr_a), .chr_en(chr_en), .chr_wr(chr_wr), .ciram_en(ciram_en), .ciram_a10(ciram_a10), .irq(irq), .cpu_dout(dout), .cpu_doe(doe), .snd(snd));
  task ciclo; begin #30 m2 = 1; #30 m2 = 0; #10; end endtask
  integer f, r, n, k, j = 0, fallos = 0, muestras = 0; reg [1:0] esperado [0:8799]; reg [8*2:1] op; reg [15:0] aa; reg [7:0] dd; reg [255:0] lin;
  initial begin
    ciclo; rst = 0; f = $fopen("../sim/nsf_niveles_vec.txt", "r"); $readmemh("../sim/nsf_niveles_ref.hex", esperado);
    while (!$feof(f)) begin
      r = $fscanf(f, "%s", op);
      if (r == 1) begin
        if (op == "W") begin r = $fscanf(f, "%h %h", aa, dd); cpu_a = aa[14:0]; romsel_n = !aa[15]; cpu_d = dd; cpu_rw = 0; ciclo; cpu_rw = 1; romsel_n = 1; cpu_a = 0; end
        else if (op == "I") begin r = $fscanf(f, "%d", n); for (k = 0; k < n; k = k + 1) ciclo; end
        else if (op == "R") begin
          muestras = muestras + 1;
          for (k = 0; k < 64; k = k + 1) if ((k >= 16 && k <= 20) || (k >= 32 && k <= 40) || (k >= 48 && k <= 55)) begin cpu_a = 15'h5800 + k; romsel_n = 1; cpu_rw = 1; #2;
            if (dout !== {6'd0, esperado[j]}) begin fallos = fallos + 1; if (fallos <= 10) $display("FALLO muestra %0d, registro $58%h: %0d (esperado %0d)", muestras, k[5:0], dout, esperado[j]); end
            j = j + 1; end
          cpu_a = 0;
        end
      end
    end
    if (j != 8800) begin fallos = fallos + 1; $display("FALLO: %0d valores comparados (esperados 8800)", j); end
    if (fallos == 0) $display("tb_nsf_niveles: %0d muestras de %0d canales iguales al modelo de referencia", muestras, j / muestras);
    else $display("tb_nsf_niveles: %0d FALLOS", fallos);
    $finish;
  end
endmodule
