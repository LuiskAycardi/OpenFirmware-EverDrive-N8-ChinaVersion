`timescale 1ns/1ps
// snd_n163.v — Solo el sonido del Namco 163, para el reproductor NSF (mapper_nsf.v). Misma lógica que la parte de
// sonido de mapper_n163.v (copiada de allí, del mismo proyecto), sin bancos, nametables ni IRQ. GPL-3.0-or-later.
//
//   $4800-$4FFF  puerto de la RAM interna de 128 bytes (lectura y escritura; avanza con el autoincremento)
//   $F800-$FFFF  D6-D0 = dirección del puerto, D7 = autoincremento
// El sonido va siempre (el NSF no usa el bit de silencio de $E000). Salida: 240 ± 2 x canal (0-480), como el 19.
// `en` = 0 (el NSF no declara el N163): no ve ninguna escritura y queda en silencio.
module snd_n163 (
    input  wire        clk,
    input  wire        m2,
    input  wire        rst,
    input  wire        en,
    input  wire [14:0] cpu_a,
    input  wire [7:0]  cpu_d,
    input  wire        romsel_n,
    input  wire        cpu_rw,
    output wire [9:0]  snd,
    output wire [7:0]  cpu_dout,
    output wire        cpu_doe,
    output wire [7:0]  act,         // canales que suenan (bit k = canal k: activo y con volumen), para el reproductor
    output wire [15:0] niv          // nivel 0-3 de cada canal (bits 2k+1..2k = canal k), para las barras
);
    reg [6:0] ram_pos = 7'd0;
    reg       autoinc = 1'b0;
    reg [3:0] upd_div = 4'd0;
    reg       upd_tgl = 1'b0;
    reg [6:0] wr_addr = 7'd0;
    reg [7:0] wr_data = 8'd0;
    reg       wr_tgl  = 1'b0;
    // copia de lo que el reproductor enseña: canales activos - 1 ($7F D6-D4) y volumen de cada canal ($47 + 8k)
    reg [2:0] a_nch = 3'd0;
    reg [31:0] a_vol = 32'd0;           // volumen de cada canal (bits 4k+3..4k = canal k)

    wire w4800 = en && romsel_n && !cpu_rw && cpu_a[14:11] == 4'b1001;    // $4800-$4FFF
    wire r4800 = en && romsel_n &&  cpu_rw && cpu_a[14:11] == 4'b1001;
    wire wf800 = en && !romsel_n && !cpu_rw && cpu_a[14:11] == 4'b1111;   // $F800-$FFFF

    always @(negedge m2) begin
        if (rst) begin
            ram_pos <= 0; autoinc <= 0; upd_div <= 0; a_nch <= 0; a_vol <= 0;
        end else begin
            if (w4800) begin
                wr_addr <= ram_pos; wr_data <= cpu_d; wr_tgl <= ~wr_tgl;
                if (ram_pos == 7'h7F) a_nch <= cpu_d[6:4];
                if (ram_pos[6] && ram_pos[2:0] == 3'd7) a_vol[{ram_pos[5:3], 2'b00} +: 4] <= cpu_d[3:0];
                if (autoinc) ram_pos <= ram_pos + 7'd1;
            end
            if (r4800 && autoinc) ram_pos <= ram_pos + 7'd1;
            if (wf800) begin ram_pos <= cpu_d[6:0]; autoinc <= cpu_d[7]; end
            if (en) begin
                if (upd_div == 4'd14) begin upd_div <= 4'd0; upd_tgl <= ~upd_tgl; end
                else upd_div <= upd_div + 4'd1;
            end
        end
    end

    // ---------------------------------------------------------------- RAM interna (doble puerto, clk)
    reg [2:0] wr_s = 3'd0;
    always @(posedge clk) wr_s <= {wr_s[1:0], wr_tgl};
    wire       a_we   = (wr_s[2] != wr_s[1]);
    wire [6:0] a_addr = a_we ? wr_addr : ram_pos;
    wire [7:0] a_rd, b_rd;
    reg        b_we = 1'b0;
    reg  [6:0] b_addr = 7'd0;
    reg  [7:0] b_wd = 8'd0;
    ram_dp128 aram (.clk(clk),
        .we_a(a_we), .addr_a(a_addr), .d_a(wr_data), .q_a(a_rd),
        .we_b(b_we), .addr_b(b_addr), .d_b(b_wd), .q_b(b_rd));

    // ---------------------------------------------------------------- motor de sonido (clk), como mapper_n163.v
    reg [2:0]  upd_s = 3'd0;
    always @(posedge clk) upd_s <= {upd_s[1:0], upd_tgl};
    wire upd_go = (upd_s[2] != upd_s[1]);

    localparam S_IDLE = 4'd0, S_RD = 4'd1, S_MOD = 4'd2, S_SAMP = 4'd3, S_SAMP2 = 4'd4,
               S_WR0 = 4'd5, S_WR1 = 4'd6, S_WR2 = 4'd7;
    reg [3:0]  st = S_IDLE;
    reg [3:0]  rd_i = 4'd0;
    reg [2:0]  ch = 3'd7;
    reg [2:0]  nch = 3'd0;
    reg [7:0]  r0, r1, r2, r3, r4, r5, r6, r7;
    reg [24:0] ph;
    reg [24:0] lim;
    reg [7:0]  spos;
    reg signed [7:0] cout = 8'sd0;
    reg [9:0]  level = 10'd240;
    reg [6:0]  clr = 7'd0;

    wire [6:0] base = {1'b1, ch, 3'b000};
    wire [3:0] nib  = spos[0] ? b_rd[7:4] : b_rd[3:0];
    wire [7:0] samp_pos = ph[23:16] + r6;

    always @(posedge clk) begin
        b_we <= 1'b0;
        if (rst) begin
            st <= S_IDLE; ch <= 3'd7; level <= 10'd240; cout <= 8'sd0;
            b_we <= 1'b1; b_addr <= clr; b_wd <= 8'd0; clr <= clr + 7'd1;
        end else case (st)
            S_IDLE: if (upd_go) begin b_addr <= 7'h7F; rd_i <= 4'd0; st <= S_RD; end
            S_RD: begin
                    rd_i <= rd_i + 4'd1;
                    b_addr <= base + {3'd0, rd_i};
                    case (rd_i)
                        4'd1: nch <= b_rd[6:4];
                        4'd2: r0 <= b_rd;  4'd3: r1 <= b_rd;  4'd4: r2 <= b_rd;  4'd5: r3 <= b_rd;
                        4'd6: r4 <= b_rd;  4'd7: r5 <= b_rd;  4'd8: r6 <= b_rd;
                        4'd9: begin
                            r7 <= b_rd;
                            ph  <= {1'b0, r5, r3, r1} + {7'd0, r4[1:0], r2, r0};
                            lim <= {(9'd256 - {1'b0, r4 & 8'hFC}), 16'd0};
                            st  <= S_MOD;
                        end
                        default: ;
                    endcase
                  end
            S_MOD: if (ph >= lim) ph <= ph - lim;
                   else begin spos <= samp_pos; b_addr <= samp_pos[7:1]; st <= S_SAMP; end
            S_SAMP:  st <= S_SAMP2;
            S_SAMP2: begin
                       cout <= ($signed({4'd0, nib}) - 8'sd8) * $signed({4'd0, r7[3:0]});
                       b_addr <= base + 7'd1; b_wd <= ph[7:0]; b_we <= 1'b1; st <= S_WR0;
                     end
            S_WR0: begin b_addr <= base + 7'd3; b_wd <= ph[15:8];  b_we <= 1'b1; st <= S_WR1; end
            S_WR1: begin b_addr <= base + 7'd5; b_wd <= ph[23:16]; b_we <= 1'b1; st <= S_WR2; end
            S_WR2: begin
                     level <= 10'd240 + {{2{cout[7]}}, cout[7:0]} + {{2{cout[7]}}, cout[7:0]};
                     ch <= (ch == 3'd7 - nch) ? 3'd7 : ch - 3'd1;
                     st <= S_IDLE;
                   end
            default: st <= S_IDLE;
        endcase
    end
    assign snd      = level;
    assign cpu_dout = a_rd;
    assign cpu_doe  = r4800;
    // canal k activo: k >= 7 - (canales - 1) y volumen distinto de 0
    genvar gk;
    generate for (gk = 0; gk < 8; gk = gk + 1) begin : g_act
        wire [3:0] vk = a_vol[4 * gk +: 4];
        wire       on = en && (gk >= 7 - a_nch);
        assign act[gk] = on && vk != 4'd0;
        assign niv[2 * gk +: 2] = !on ? 2'd0 : (vk == 4'd0) ? 2'd0 : (vk < 4'd6) ? 2'd1 : (vk < 4'd11) ? 2'd2 : 2'd3;
    end endgenerate
endmodule
