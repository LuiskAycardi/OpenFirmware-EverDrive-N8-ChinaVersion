`timescale 1ns/1ps
// nsf_niveles.v — Niveles (0-3) de los canales para las barras del reproductor NSF (mapper_nsf.v, 107.RBF).
// GPL-3.0-or-later.
//
// El cartucho ve todas las escrituras de la CPU, también las de $4000-$4017 (el sonido de la consola, que no se
// puede leer). Aquí se lleva una copia de lo que decide el volumen de cada canal: envolvente, contador de duración,
// contador lineal del triángulo y lo que le queda al DMC, con el secuenciador de 240 Hz de la consola (cada 7457
// ciclos, NTSC). Es un medidor de volumen, no de la onda: un pulso sin frecuencia o un barrido que lo calla se ven
// igual. Lo mismo para los dos pulsos del MMC5 (sus registros $5000-$5007 y $5015 son iguales).
//
// Nivel = 0 si el volumen es 0; 1 hasta 5; 2 hasta 10; 3 hasta 15.

// ---------------------------------------------------------------- un canal con envolvente y duración
module nsf_env (
    input  wire       m2,
    input  wire       rst,
    input  wire       w0,       // escritura del registro 0 (D5 detener/bucle, D4 volumen fijo, D3-D0 volumen)
    input  wire       w3,       // escritura del registro 3 (D7-D3 duración; reinicia la envolvente)
    input  wire       en,       // el canal está activado ($4015 / $5015)
    input  wire       qf,       // cuarto de fotograma (envolvente)
    input  wire       hf,       // medio fotograma (duración)
    input  wire [7:0] d,
    output wire [3:0] vol
);
    reg       halt = 1'b0, cvol = 1'b0, start = 1'b0;
    reg [3:0] v = 4'd0, dv = 4'd0, dec = 4'd0;
    reg [7:0] len = 8'd0;
    function [7:0] duracion(input [4:0] i);
        case (i)
            5'd0: duracion = 8'd10;   5'd1: duracion = 8'd254;  5'd2: duracion = 8'd20;   5'd3: duracion = 8'd2;
            5'd4: duracion = 8'd40;   5'd5: duracion = 8'd4;    5'd6: duracion = 8'd80;   5'd7: duracion = 8'd6;
            5'd8: duracion = 8'd160;  5'd9: duracion = 8'd8;    5'd10: duracion = 8'd60;  5'd11: duracion = 8'd10;
            5'd12: duracion = 8'd14;  5'd13: duracion = 8'd12;  5'd14: duracion = 8'd26;  5'd15: duracion = 8'd14;
            5'd16: duracion = 8'd12;  5'd17: duracion = 8'd16;  5'd18: duracion = 8'd24;  5'd19: duracion = 8'd18;
            5'd20: duracion = 8'd48;  5'd21: duracion = 8'd20;  5'd22: duracion = 8'd96;  5'd23: duracion = 8'd22;
            5'd24: duracion = 8'd192; 5'd25: duracion = 8'd24;  5'd26: duracion = 8'd72;  5'd27: duracion = 8'd26;
            5'd28: duracion = 8'd16;  5'd29: duracion = 8'd28;  5'd30: duracion = 8'd32;  default: duracion = 8'd30;
        endcase
    endfunction
    always @(negedge m2) begin
        if (rst) begin
            halt <= 0; cvol <= 0; start <= 0; v <= 0; dv <= 0; dec <= 0; len <= 0;
        end else begin
            if (w0) begin halt <= d[5]; cvol <= d[4]; v <= d[3:0]; end
            if (qf) begin
                if (start) begin start <= 1'b0; dec <= 4'd15; dv <= v; end
                else if (dv == 4'd0) begin
                    dv <= v;
                    if (dec != 4'd0) dec <= dec - 4'd1;
                    else if (halt) dec <= 4'd15;
                end else dv <= dv - 4'd1;
            end
            if (hf && !halt && len != 8'd0) len <= len - 8'd1;
            if (w3 && en) begin len <= duracion(d[7:3]); start <= 1'b1; end
            if (!en) len <= 8'd0;
        end
    end
    assign vol = (len == 8'd0) ? 4'd0 : (cvol ? v : dec);
endmodule

// ---------------------------------------------------------------- los canales de la consola y del MMC5
module nsf_niveles (
    input  wire        m2,
    input  wire        rst,
    input  wire [14:0] cpu_a,
    input  wire [7:0]  cpu_d,
    input  wire        romsel_n,
    input  wire        cpu_rw,
    input  wire        e_mmc5,
    output wire [1:0]  n_p1, n_p2, n_tr, n_ns, n_dm,     // la consola
    output wire [1:0]  n_m1, n_m2, n_mp                  // el MMC5
);
    function [1:0] nivel(input [3:0] v);
        nivel = (v == 4'd0) ? 2'd0 : (v < 4'd6) ? 2'd1 : (v < 4'd11) ? 2'd2 : 2'd3;
    endfunction

    wire wr  = romsel_n && !cpu_rw;
    wire apu = wr && cpu_a[14:5] == 10'h200;                 // $4000-$401F
    wire m5  = wr && e_mmc5 && cpu_a[14:4] == 11'h500;       // $5000-$500F
    wire [4:0] r = cpu_a[4:0];

    // secuenciador: cuartos de fotograma cada 7457 ciclos (240 Hz), medios cada dos; $4017 lo reinicia
    reg [12:0] fc = 13'd0;
    reg        fh = 1'b0;
    wire       qf = (fc == 13'd7456);
    wire       hf = qf && fh;
    always @(negedge m2) begin
        if (rst || (apu && r == 5'h17)) begin fc <= 0; fh <= 0; end
        else if (qf) begin fc <= 0; fh <= ~fh; end
        else fc <= fc + 13'd1;
    end

    reg [4:0] en = 5'd0;                                     // $4015 D4-D0
    reg [1:0] m5en = 2'd0;                                   // $5015 D1-D0
    always @(negedge m2) begin
        if (rst) begin en <= 0; m5en <= 0; end
        else begin
            if (apu && r == 5'h15) en <= cpu_d[4:0];
            if (wr && e_mmc5 && cpu_a == 15'h5015) m5en <= cpu_d[1:0];
        end
    end

    wire [3:0] v_p1, v_p2, v_ns, v_m1, v_m2;
    nsf_env e_p1 (.m2(m2), .rst(rst), .w0(apu && r == 5'h00), .w3(apu && r == 5'h03), .en(en[0]), .qf(qf), .hf(hf), .d(cpu_d), .vol(v_p1));
    nsf_env e_p2 (.m2(m2), .rst(rst), .w0(apu && r == 5'h04), .w3(apu && r == 5'h07), .en(en[1]), .qf(qf), .hf(hf), .d(cpu_d), .vol(v_p2));
    nsf_env e_ns (.m2(m2), .rst(rst), .w0(apu && r == 5'h0C), .w3(apu && r == 5'h0F), .en(en[3]), .qf(qf), .hf(hf), .d(cpu_d), .vol(v_ns));
    nsf_env e_m1 (.m2(m2), .rst(rst), .w0(m5 && cpu_a[3:0] == 4'h0), .w3(m5 && cpu_a[3:0] == 4'h3), .en(m5en[0]), .qf(qf), .hf(hf), .d(cpu_d), .vol(v_m1));
    nsf_env e_m2 (.m2(m2), .rst(rst), .w0(m5 && cpu_a[3:0] == 4'h4), .w3(m5 && cpu_a[3:0] == 4'h7), .en(m5en[1]), .qf(qf), .hf(hf), .d(cpu_d), .vol(v_m2));

    // triángulo: contador lineal + duración; sin sonido si el periodo es menor que 2 (el truco para callarlo)
    reg       t_ctl = 0, t_rl = 0;
    reg [6:0] t_val = 0, t_lin = 0;
    reg [7:0] t_len = 0;
    reg [10:0] t_per = 0;
    wire [7:0] t_dur;
    nsf_env_tabla tt (.i(cpu_d[7:3]), .o(t_dur));
    always @(negedge m2) begin
        if (rst) begin t_ctl <= 0; t_rl <= 0; t_val <= 0; t_lin <= 0; t_len <= 0; t_per <= 0; end
        else begin
            if (apu && r == 5'h08) begin t_ctl <= cpu_d[7]; t_val <= cpu_d[6:0]; end
            if (apu && r == 5'h0A) t_per[7:0] <= cpu_d;
            if (qf) begin
                if (t_rl) t_lin <= t_val; else if (t_lin != 0) t_lin <= t_lin - 7'd1;
                if (!t_ctl) t_rl <= 1'b0;
            end
            if (hf && !t_ctl && t_len != 0) t_len <= t_len - 8'd1;
            if (apu && r == 5'h0B) begin t_per[10:8] <= cpu_d[2:0]; t_rl <= 1'b1; if (en[2]) t_len <= t_dur; end
            if (!en[2]) t_len <= 0;
        end
    end

    // DMC: suena mientras le quedan bytes (longitud x 16 + 1, 8 bits cada uno al ritmo de $4010); si no, el
    // último valor de $4011 (los que tocan muestras a mano)
    reg [3:0]  d_rate = 0;
    reg        d_loop = 0;
    reg [7:0]  d_lenr = 0;
    reg [6:0]  d_raw = 0;
    reg [23:0] d_quedan = 0;
    function [8:0] dmc_per(input [3:0] k);      // (función y assign: en simulación, un always @* sin cambios no corre)
        case (k)
            4'd0: dmc_per = 9'd428; 4'd1: dmc_per = 9'd380; 4'd2: dmc_per = 9'd340; 4'd3: dmc_per = 9'd320;
            4'd4: dmc_per = 9'd286; 4'd5: dmc_per = 9'd254; 4'd6: dmc_per = 9'd226; 4'd7: dmc_per = 9'd214;
            4'd8: dmc_per = 9'd190; 4'd9: dmc_per = 9'd160; 4'd10: dmc_per = 9'd142; 4'd11: dmc_per = 9'd128;
            4'd12: dmc_per = 9'd106; 4'd13: dmc_per = 9'd84; 4'd14: dmc_per = 9'd72; default: dmc_per = 9'd54;
        endcase
    endfunction
    wire [8:0]  d_per = dmc_per(d_rate);
    wire [23:0] d_total = ({12'd0, d_lenr, 4'd0} + 24'd1) * {12'd0, d_per, 3'd0};
    always @(negedge m2) begin
        if (rst) begin d_rate <= 0; d_loop <= 0; d_lenr <= 0; d_raw <= 0; d_quedan <= 0; end
        else begin
            if (apu && r == 5'h10) begin d_rate <= cpu_d[3:0]; d_loop <= cpu_d[6]; end
            if (apu && r == 5'h11) d_raw <= cpu_d[6:0];
            if (apu && r == 5'h13) d_lenr <= cpu_d;
            if (apu && r == 5'h15) begin
                if (!cpu_d[4]) d_quedan <= 0;
                else if (d_quedan == 0) d_quedan <= d_total;
            end else if (d_quedan != 0) begin
                if (d_quedan == 24'd1 && d_loop) d_quedan <= d_total; else d_quedan <= d_quedan - 24'd1;
            end
        end
    end

    // PCM del MMC5: el último valor de $5011
    reg [7:0] m5raw = 0;
    always @(negedge m2) if (rst) m5raw <= 0; else if (wr && e_mmc5 && cpu_a == 15'h5011) m5raw <= cpu_d;

    assign n_p1 = nivel(v_p1);
    assign n_p2 = nivel(v_p2);
    assign n_ns = nivel(v_ns);
    assign n_tr = (t_len != 0 && t_lin != 0 && t_per > 11'd1) ? 2'd3 : 2'd0;
    assign n_dm = (d_quedan != 0) ? 2'd3 : nivel(d_raw[6:3]);
    assign n_m1 = e_mmc5 ? nivel(v_m1) : 2'd0;
    assign n_m2 = e_mmc5 ? nivel(v_m2) : 2'd0;
    assign n_mp = e_mmc5 ? nivel(m5raw[7:4]) : 2'd0;
endmodule

module nsf_env_tabla (input wire [4:0] i, output reg [7:0] o);
    always @* case (i)
        5'd0: o = 8'd10;   5'd1: o = 8'd254;  5'd2: o = 8'd20;   5'd3: o = 8'd2;
        5'd4: o = 8'd40;   5'd5: o = 8'd4;    5'd6: o = 8'd80;   5'd7: o = 8'd6;
        5'd8: o = 8'd160;  5'd9: o = 8'd8;    5'd10: o = 8'd60;  5'd11: o = 8'd10;
        5'd12: o = 8'd14;  5'd13: o = 8'd12;  5'd14: o = 8'd26;  5'd15: o = 8'd14;
        5'd16: o = 8'd12;  5'd17: o = 8'd16;  5'd18: o = 8'd24;  5'd19: o = 8'd18;
        5'd20: o = 8'd48;  5'd21: o = 8'd20;  5'd22: o = 8'd96;  5'd23: o = 8'd22;
        5'd24: o = 8'd192; 5'd25: o = 8'd24;  5'd26: o = 8'd72;  5'd27: o = 8'd26;
        5'd28: o = 8'd16;  5'd29: o = 8'd28;  5'd30: o = 8'd32;  default: o = 8'd30;
    endcase
endmodule
