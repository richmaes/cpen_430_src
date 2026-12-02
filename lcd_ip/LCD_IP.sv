// LCD_IP.sv 
// HD44780U (LCD-II) controller  
// timing module for LCD_2x16_driver 
// takes in clock, pos reset, Display clear, Display on 
// data, data_valid, Data_SOL 
// outputs data ready LCD register select, LCD enable, and LCD data bits 
 
module LCD_IP #( 
    parameter int unsigned US_CYC = 50 
)( 
    input  logic       CLK, 
    input  logic       RST, 
    input  logic       DISPLAY_CLEAR, 
    input  logic       DISPLAY_ON, 
    input  logic [7:0] DATA, 
    input  logic       DATA_VALID, 
    input  logic [1:0] DATA_SOL, 
    output logic       DATA_RDY, 
    // LCD interface 
    output logic       LCD_RS, 
    output logic       LCD_E, 
    output logic [7:0] LCD_DB 
); 
 
    // timings 
    localparam int unsigned SETUP_CYC = 8;       // RS/DB stable before E rises 
    localparam int unsigned HIGH_CYC  = 25;      // E high 
    localparam int unsigned HOLD_CYC  = 3;       // RS/DB hold after E falls 
 
    localparam int unsigned T_POWERON_US = 20000;   // > 15 ms 
    localparam int unsigned T_FUNC1_US   = 4500;    // > 4.1 ms 
    localparam int unsigned T_FUNC2_US   = 150;     // > 100 us 
    localparam int unsigned T_CMD_US     = 60;      // > 37 us 
    localparam int unsigned T_CLEAR_US   = 2000;    // > 1.52 ms 
 
    localparam int unsigned C_POWERON = T_POWERON_US * US_CYC; 
    localparam int unsigned C_FUNC1   = T_FUNC1_US   * US_CYC; 
    localparam int unsigned C_FUNC2   = T_FUNC2_US   * US_CYC; 
    localparam int unsigned C_CMD     = T_CMD_US     * US_CYC; 
    localparam int unsigned C_CLEAR   = T_CLEAR_US   * US_CYC; 
 
    localparam logic [7:0] LCD_CMD_CLEAR = 8'h01; 
    localparam int unsigned PWR_CNT_W = $clog2(C_POWERON + 1); 
    localparam int unsigned ENG_WAIT_MAX = (C_FUNC1 > C_CLEAR) ? C_FUNC1 : C_CLEAR; 
    localparam int unsigned ENG_CNT_W = $clog2(ENG_WAIT_MAX + 1); 
 
    // LCD transfer state machine 
    logic        w_cmd, is_done; 
    logic        txfer_rs; 
    logic [7:0]  txfer_byte; 
    logic [ENG_CNT_W-1:0] txfer_wait; 
 
    typedef enum logic [2:0] { 
        E_IDLE, 
        E_SETUP, 
        E_HIGH, 
        E_HOLD, 
        E_WAIT 
    } txfer_t; 
    txfer_t txfer; 
    logic [ENG_CNT_W-1:0] txfer_cnt; 
 
    always_ff @(posedge CLK) begin 
        if (RST) begin 
            txfer   <= E_IDLE; 
            LCD_E    <= 1'b0; 
            LCD_RS   <= 1'b0; 
            LCD_DB   <= 8'h00; 
            is_done <= 1'b0; 
            txfer_cnt    <= 0; 
        end else begin 
            is_done <= 1'b0; 
            case (txfer) 
                E_IDLE: if (w_cmd) begin 
                    LCD_RS <= txfer_rs; 
                    LCD_DB <= txfer_byte; 
                    txfer_cnt  <= 0; 
                    txfer <= E_SETUP; 
                end 
                E_SETUP: if (txfer_cnt == SETUP_CYC - 1) begin 
                    LCD_E  <= 1'b1; 
                    txfer_cnt  <= 0; 
                    txfer <= E_HIGH; 
                end else txfer_cnt <= txfer_cnt + 1; 
                E_HIGH: if (txfer_cnt == HIGH_CYC - 1) begin 
                    LCD_E  <= 1'b0;                 // LCD latches on this falling edge 
                    txfer_cnt  <= 0; 
                    txfer <= E_HOLD; 
                end else txfer_cnt <= txfer_cnt + 1; 
                E_HOLD: if (txfer_cnt == HOLD_CYC - 1) begin 
                    txfer_cnt  <= 0; 
                    txfer <= E_WAIT; 
                end else txfer_cnt <= txfer_cnt + 1; 
                E_WAIT: if (txfer_cnt >= txfer_wait - 1) begin 
                    is_done <= 1'b1; 
                    txfer   <= E_IDLE; 
                end else txfer_cnt <= txfer_cnt + 1; 
                default: begin 
                    txfer <= E_IDLE; 
                    LCD_E  <= 1'b0; 
                    txfer_cnt  <= '0; 
                end 
            endcase 
        end 
    end 
 
    // LCD command/control state machine 
    typedef enum logic [3:0] { 
        S_PWRON, 
        S_INIT_GO, 
        S_INIT_WAIT, 
        S_IDLE, 
        S_ADDR_GO, 
        S_ADDR_WAIT, 
        S_CHAR_GO, 
        S_CHAR_WAIT, 
        S_CMD_GO, 
        S_CMD_WAIT 
    } ltssm_t; 
    ltssm_t ltssm; 
 
    logic [PWR_CNT_W-1:0] pwr_cnt; 
    logic [2:0] init_idx; 
    logic       clr_pend;        // DISPLAY_CLEAR pulse ready 
    logic       on_applied;      // ltssm currently set in the LCD 
    logic       line;            // 0 = line 1 1 = line 2 
    logic [4:0] col;             // past Chars on current line 
    logic [7:0] ch;              // current char 
    logic [7:0] addr_cmd; 
    logic [7:0] cmd_byte;        // clear / display on-off 
 
 
    logic accept; 
    assign accept = DATA_VALID && DATA_RDY; 
 
    always_ff @(posedge CLK) begin 
        if (RST) begin 
            ltssm        <= S_PWRON; 
            pwr_cnt      <= 0; 
            init_idx     <= 3'd0; 
            clr_pend     <= 1'b0; 
            on_applied   <= 1'b0; 
            line         <= 1'b0; 
            col          <= 5'd0; 
            ch           <= 8'h00; 
            addr_cmd     <= 8'h80; 
            cmd_byte     <= 8'h00; 
            DATA_RDY     <= 1'b0; 
            w_cmd       <= 1'b0; 
            txfer_rs       <= 1'b0; 
            txfer_byte     <= 8'h00; 
            txfer_wait     <= 1; 
        end else begin 
            w_cmd <= 1'b0; 
            if (DISPLAY_CLEAR) clr_pend <= 1'b1;       // remember pulses 
 
            case (ltssm) 
                // wait LCD power-on busy 
                S_PWRON: begin 
                    if (pwr_cnt >= C_POWERON - 1) ltssm <= S_INIT_GO; 
                    else pwr_cnt <= pwr_cnt + 1; 
                end 
 
                S_INIT_GO: begin 
                    w_cmd <= 1'b1; 
                    txfer_rs <= 1'b0; 
 
                    // initialization command & required wait times 
                    case (init_idx) 
                        3'd0: begin 
                            txfer_byte <= 8'h38;  // Function set 
                            txfer_wait <= C_FUNC1; 
                        end 
                        3'd1: begin 
                            txfer_byte <= 8'h38;  // Function set 
                            txfer_wait <= C_FUNC2; 
                        end 
                        3'd2: begin 
                            txfer_byte <= 8'h38;  // Function set 
                            txfer_wait <= C_CMD; 
                        end 
                        3'd3: begin 
                            txfer_byte <= 8'h08;  // Display off 
                            txfer_wait <= C_CMD; 
                        end 
                        3'd4: begin 
                            txfer_byte <= 8'h01;  // Clear display 
                            txfer_wait <= C_CLEAR; 
                        end 
                        3'd5: begin 
                            txfer_byte <= 8'h06;  // Entry mode: increment, no shift 
                            txfer_wait <= C_CMD; 
                        end 
                        default: begin 
                            txfer_byte <= 8'h0C;  // Display on, cursor off, blink off 
                            txfer_wait <= C_CMD; 
                        end 
                    endcase 
 
                    ltssm <= S_INIT_WAIT; 
                end 
                S_INIT_WAIT: if (is_done) begin 
                    if (init_idx == 3'd6) begin 
                        on_applied <= 1'b1;             // last init command turned the display on 
                        line       <= 1'b0; 
                        col        <= 5'd0; 
                        clr_pend   <= 1'b0;             // init already cleared the display 
                        DATA_RDY   <= DISPLAY_ON;       // (if DISPLAY_ON = 0, S_IDLE sends the display-off command first) 
                        ltssm      <= S_IDLE; 
                    end else begin 
                        init_idx <= init_idx + 3'd1; 
                        ltssm    <= S_INIT_GO; 
                    end 
                end 
 
                // idle: accept a character, or run a pending command 
                S_IDLE: begin 
                    if (accept) begin 
                        DATA_RDY <= 1'b0; 
                        ch       <= DATA; 
                        if (DATA_SOL[0]) begin                  // start of line 1 
                            addr_cmd <= 8'h80; 
                            line     <= 1'b0; 
                            col      <= 5'd1; 
                        end else if (DATA_SOL[1]) begin         // start of line 2 
                            addr_cmd <= 8'hC0; 
                            line     <= 1'b1; 
                            col      <= 5'd1; 
                        end else if (col == 5'd16) begin        // wraparound 
                            addr_cmd  <= line ? 8'h80 : 8'hC0; 
                            line      <= ~line; 
                            col       <= 5'd1; 
                        end else begin 
                            col       <= col + 5'd1; 
                        end 
                        if (DATA_SOL[0] || DATA_SOL[1] || col == 5'd16) ltssm <= S_ADDR_GO; 
                        else                                            ltssm <= S_CHAR_GO; 
                    end else if (clr_pend) begin 
                        DATA_RDY     <= 1'b0; 
                        clr_pend     <= 1'b0; 
                        cmd_byte     <= LCD_CMD_CLEAR; 
                        ltssm        <= S_CMD_GO; 
                    end else if (DISPLAY_ON != on_applied) begin 
                        DATA_RDY     <= 1'b0; 
                        cmd_byte     <= DISPLAY_ON ? 8'h0C : 8'h08; 
                        ltssm        <= S_CMD_GO; 
                    end else if (!DATA_RDY) begin 
                        DATA_RDY     <= 1'b1;                   // nothing pending any more 
                    end 
                end 
 
                S_ADDR_GO: begin 
                    w_cmd   <= 1'b1; 
                    txfer_rs   <= 1'b0; 
                    txfer_byte <= addr_cmd; 
                    txfer_wait <= C_CMD; 
                    ltssm    <= S_ADDR_WAIT; 
                end 
                S_ADDR_WAIT: if (is_done) ltssm <= S_CHAR_GO; 
 
                S_CHAR_GO: begin 
                    w_cmd   <= 1'b1; 
                    txfer_rs   <= 1'b1; 
                    txfer_byte <= ch; 
                    txfer_wait <= C_CMD; 
                    ltssm    <= S_CHAR_WAIT; 
                end 
                S_CHAR_WAIT: if (is_done) begin 
                    DATA_RDY <= !(clr_pend || DISPLAY_CLEAR || (DISPLAY_ON != on_applied)); 
                    ltssm    <= S_IDLE; 
                end 
 
                S_CMD_GO: begin 
                    w_cmd   <= 1'b1; 
                    txfer_rs   <= 1'b0; 
                    txfer_byte <= cmd_byte; 
                    txfer_wait <= (cmd_byte == LCD_CMD_CLEAR) ? C_CLEAR : C_CMD; 
                    ltssm    <= S_CMD_WAIT; 
                end 
                S_CMD_WAIT: if (is_done) begin 
                    if (cmd_byte == LCD_CMD_CLEAR) begin 
                        line <= 1'b0;                  // clear homes the cursor 
                        col  <= 5'd0; 
                        DATA_RDY <= !(clr_pend || DISPLAY_CLEAR || (DISPLAY_ON != on_applied)); 
                    end else begin 
                        on_applied <= cmd_byte[2]; 
                        DATA_RDY <= !(clr_pend || DISPLAY_CLEAR || (DISPLAY_ON != cmd_byte[2])); 
                    end 
                    ltssm    <= S_IDLE; 
                end 
 
                default: ltssm <= S_PWRON; 
            endcase 
        end 
    end 
 
endmodule
