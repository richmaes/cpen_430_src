`timescale 1ns/1ps

module lcd_ip_tb;

    // parameters
    localparam int CLK_MHZ = 1;
    localparam int PWR_US  = 20;
    localparam int CMD_US  = 50;
    localparam int CLR_US  = 2000;
    localparam real CLK_PERIOD_NS = 20.0;     // 50 MHz board clock
    localparam int US_CYC = 1;
    // DUT connections
    logic       CLK;
    logic       RST;
    logic       DISPLAY_CLEAR;
    logic       DISPLAY_ON;
    logic [7:0] DATA;
    logic       DATA_VALID;
    logic [1:0] DATA_SOL;
    wire        DATA_RDY;

    // LCD_out = {E, RS, DB[7:0]}
    wire       LCD_E;
    wire       LCD_RS;
    wire [7:0] LCD_DB;

    LCD_IP #(
        .US_CYC (US_CYC)
    ) dut (
        .CLK          (CLK),
        .RST          (RST),
        .DISPLAY_CLEAR(DISPLAY_CLEAR),
        .DISPLAY_ON   (DISPLAY_ON),
        .DATA         (DATA),
        .DATA_VALID   (DATA_VALID),
        .DATA_SOL     (DATA_SOL),
        .DATA_RDY     (DATA_RDY),
	.LCD_RS(LCD_RS),
	.LCD_E(LCD_E),
	.LCD_DB(LCD_DB)
    );

    // clock 
    initial CLK = 1'b0;
    always #(CLK_PERIOD_NS/2.0) CLK = ~CLK;

initial begin
    RST           = 1'b1;                  // asserted at time 0
    DISPLAY_CLEAR = 1'b0;
    DISPLAY_ON    = 1'b1;
    DATA          = 8'h00;
    DATA_VALID    = 1'b0;
    DATA_SOL      = 2'b00;

    repeat (5) @(posedge CLK);
    #1 RST = 1'b0;                         // release reset
    $display("[%0t] reset released", $time);

    // Wait for the IP to finish initialization and send DATA_RDY
    wait (DATA_RDY === 1'b1);
    $display("[%0t] initialization finished", $time);

	// Line 1: "HELLO WORLD"

    // Line 1: "HELLO WORLD" (DATA_SOL = 2'b01 ONLY on 'H')
    send_char("H", 2'b01);
    send_char("E", 2'b00);
    send_char("L", 2'b00);
    send_char("L", 2'b00);
    send_char("O", 2'b00);
    send_char(" ", 2'b00);
    send_char("W", 2'b00);
    send_char("O", 2'b00);
    send_char("R", 2'b00);
    send_char("L", 2'b00);
    send_char("D", 2'b00);

    // Line 2: "CPEN 430" (DATA_SOL = 2'b10 ONLY on 'C')
    send_char("C", 2'b10);
    send_char("P", 2'b00);
    send_char("E", 2'b00);
    send_char("N", 2'b00);
    send_char(" ", 2'b00);
    send_char("4", 2'b00);
    send_char("3", 2'b00);
    send_char("0", 2'b00);
    check_results();
    $finish;
end
task automatic send_char(input byte char_val, input logic [1:0] line_sel);
    @(posedge CLK);
    DATA       <= char_val;
    DATA_SOL   <= line_sel;
    DATA_VALID <= 1'b1;
    @(posedge CLK);
    DATA_VALID <= 1'b0;
    DATA_SOL   <= 2'b00;
    wait (DATA_RDY === 1'b0);
    wait (DATA_RDY === 1'b1);
endtask
    // initiation checker
    // Capture every byte clocked into the LCD
    logic [7:0] seen_byte [0:44];
    logic       seen_rs   [0:44];
    int         nbytes = 0;

    always @(negedge LCD_E) begin
        if (!RST && nbytes < 28) begin
            seen_byte[nbytes] = LCD_DB;
            seen_rs[nbytes]   = LCD_RS;
            $display("[%0t] LCD byte #%0d  RS=%b  DB=0x%02h", $time, nbytes, LCD_RS, LCD_DB);
            nbytes++;
        end
    end

    task automatic check_results();
        int errors = 0;
        logic [7:0] exp_b [0:27] = '{
            // LCD Initialization Commands (7 bytes)
            8'h38, 8'h38, 8'h38, 8'h08, 8'h01, 8'h06, 8'h0C,

            // Line 1: 0x80 + "HELLO WORLD" (1 + 11 = 12 bytes)
            8'h80, "H", "E", "L", "L", "O", " ", "W", "O", "R", "L", "D",

            // Line 2: 0xC0 + "CPEN 430" (1 + 8 = 9 bytes)
            8'hC0, "C", "P", "E", "N", " ", "4", "3", "0"
        };

        logic exp_r [0:27] = '{
            // LCD Initialization Commands (RS = 0)
            1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0,

            // Line 1: Address (0) + 11 chars (1)
            1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,

            // Line 2: Address (0) + 8 chars (1)
            1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1
        };
        for (int i = 0; i < 28; i++) begin
            if (i >= nbytes || seen_byte[i] !== exp_b[i] || seen_rs[i] !== exp_r[i]) begin
                $display("FAIL: byte #%0d expected RS=%b DB=0x%02h", i, exp_r[i], exp_b[i]);
                errors++;
            end
        end
        if (errors == 0) $display("PASS: LCD initialization, address 0x80, HELLO WORLD, 0xC0,CPEN 430 write");
        else             $display("FAILED with %0d error(s)", errors);
    endtask


endmodule
