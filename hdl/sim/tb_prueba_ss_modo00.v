`timescale 1ns/1ps
// tb_prueba_ss_modo00.v — RBF 110 de prueba (N8_RBF_110), mapper 239: con $5F20 bit 2 el CPLD pasa al modo 00 solo
// en la fase alta de M2 de las lecturas de $4016 (como el 252.RBF del clon) y sigue en 01 en todo lo demás; el espía
// toma el bit del mando en la bajada de M2.
module tb_prueba_ss_modo00;
`include "tb_bus.vh"
    // modo con M2 bajo y en mitad de la fase alta. (Al bajar M2 el banco, sin retardos, ya ve 01; en la consola el
    // modo vuelve a 01 tras la LUT, la pata y el CPLD, decenas de ns, mientras el espía toma el dato en ese flanco con
    // el reloj global: la misma carrera que gana el 252.RBF.)
    reg [1:0] m_bajo, m_alto, m_baja;
    // ciclo con el mando (o lo que sea) conduciendo el bus en una lectura
    task ciclo(input [15:0] addr, input rw, input [7:0] d);
        begin
            m2 = 0; cpu_a = addr[14:0]; cur_a15 = addr[15]; cpu_rw = rw;
            cpu_drive = 1; cpu_dout = d;
            #200; m_bajo = {mode1, mode0};
            m2 = 1; #25; romsel_n = !addr[15]; #150; m_alto = {mode1, mode0};
            #175; m2 = 0; #0.5; m_baja = {mode1, mode0};
            #15; romsel_n = 1; #5; cpu_drive = 0; cpu_rw = 1;
        end
    endtask
    reg [1:0] espera;
    task mando(input [7:0] b);
        integer k;
        begin
            ciclo(16'h4016, 0, 8'h01); check({m_bajo, m_alto} == 4'b0101, "strobe: sigue en 01");
            ciclo(16'h4016, 0, 8'h00);
            for (k = 7; k >= 0; k = k - 1) begin
                ciclo(16'h4016, 1, 8'h40 | b[k]);
                check(m_bajo == 2'b01 && m_alto == espera, "lectura de $4016: modo");
            end
        end
    endtask
    initial begin
        start_game(8'd239, 5'd1, 8'd0, 8'd1);
        repeat (4) cpu_read(16'h8000);
        check({mode1, mode0} == 2'b01, "juego en 01");
        // sin el bit 2: siempre 01 y la FPGA (en el banco ve el bus) toma el mando igual
        espera = 2'b01; mando(8'h81);
        expect_read(16'h5F00, 8'hFF, 8'h81, "espía sin el modo 00");
        // con el bit 2
        cpu_write(16'h5F20, 8'h04);
        expect_read(16'h5F0A, 8'hFF, 8'h04, "$5F0A = 04");
        espera = 2'b00; mando(8'h14);
        expect_read(16'h5F00, 8'hFF, 8'h14, "espía con el modo 00 en $4016");
        ciclo(16'h4017, 1, 8'h40); check(m_alto == 2'b01, "$4017: 01");
        ciclo(16'h0016, 1, 8'h00); check(m_alto == 2'b01, "$0016: 01");
        ciclo(16'hC016, 1, 8'h00); check(m_alto == 2'b01, "$C016: 01");
        ciclo(16'h4016, 0, 8'h00); check(m_alto == 2'b01, "escritura de $4016: 01");
        cpu_read(16'h5F00); check({mode1, mode0} == 2'b01, "registro: 01");
        // el modo 00 fijo y el 11 siguen como antes; 11 manda
        cpu_write(16'h5F20, 8'h05); ciclo(16'h4016, 1, 8'h41); check(m_alto == 2'b11, "11 manda sobre el 00 de $4016");
        cpu_write(16'h5F20, 8'h00); espera = 2'b01; mando(8'h00);
        // bit 3 (23-12-2026): modo 00 solo en la fase alta de M2 de las escrituras de $4000-$4017
        cpu_write(16'h5F20, 8'h08);
        expect_read(16'h5F0A, 8'hFF, 8'h08, "$5F0A = 08");
        ciclo(16'h4003, 0, 8'h3C); check(m_bajo == 2'b01 && m_alto == 2'b00, "escritura de $4003: 00 en la fase alta");
        expect_read(16'h5F0D, 8'hFF, 8'h3C, "$4003 espiado con el 00 de la APU");
        ciclo(16'h4017, 0, 8'h40); check(m_alto == 2'b00, "escritura de $4017: 00");
        ciclo(16'h4018, 0, 8'h00); check(m_alto == 2'b01, "escritura de $4018: 01");
        ciclo(16'h4003, 1, 8'h00); check(m_alto == 2'b01, "lectura de $4003: 01");
        ciclo(16'h0003, 0, 8'h00); check(m_alto == 2'b01, "escritura de $0003: 01");
        ciclo(16'h2007, 0, 8'h00); check(m_alto == 2'b01, "escritura de $2007: 01");
        ciclo(16'h4016, 1, 8'h40); check(m_alto == 2'b01, "lectura de $4016 sin el bit 2: 01");
        cpu_write(16'h5F20, 8'h00);
        // de vuelta al menú: modo 11 y el bit se borra
        cpu_write(16'h5F20, 8'h04);
        back_to_menu;
        check({mode1, mode0} == 2'b11, "menú: 11");
        if (errors == 0) $display("PASS tb_prueba_ss_modo00");
        else $display("FALLOS: %0d", errors);
        $finish;
    end
endmodule
