module tetris(
    input clk,
    input reset,
    input host_ready,
    output reg client_ready,

    input [3:0] tile_type,

    output reg row_req,
    output reg [5:0] row,
    input [9:0] row_info,

    output reg [3:0] col,
    output reg [1:0] rotation,
    output reg set_tile
);

    wire [9:0] norm = {row_info[0], row_info[1], row_info[2], row_info[3], row_info[4],
                       row_info[5], row_info[6], row_info[7], row_info[8], row_info[9]};

    localparam [2:0]
        S_WAIT_TILE   = 3'd0,
        S_REQ_ROW     = 3'd1,
        S_WAIT_ACK0   = 3'd2,
        S_WAIT_RESP1  = 3'd3,
        S_DECIDE      = 3'd4,
        S_SET_HOLD    = 3'd5;

    reg [2:0] state;

    reg [3:0] tile_latched;

    reg [5:0] scan_row; 
    reg       phase;    
    reg [9:0] upper_row;
    reg [9:0] lower_row;

    reg right_pending;    
    reg right_used_col9;  

    function [3:0] enc_posx_vertI(input [3:0] c);
        begin
            if (c < 4'd2) enc_posx_vertI = c + 4'd14;
            else          enc_posx_vertI = c - 4'd2;
        end
    endfunction

    wire [9:0] u = upper_row;
    wire [9:0] l = lower_row;

    wire r8 = u[8] | l[8];
    wire r9 = u[9] | l[9];
    wire right_empty = ~(r8 | r9);
    wire right_one_filled = (r8 ^ r9);

    wire [3:0] pending_target_c = right_used_col9 ? 4'd8 : 4'd9; 
    wire pending_target_free = (pending_target_c == 4'd8) ? (~r8) : (~r9);

    wire used_occ = right_used_col9 ? r9 : r8;

    wire lh0 = (l[3:0] == 4'b0000) && (u[3:0] == 4'b0000);
    wire lh1 = (l[4:1] == 4'b0000) && (u[4:1] == 4'b0000);
    wire lh2 = (l[5:2] == 4'b0000) && (u[5:2] == 4'b0000);
    wire lh3 = (l[6:3] == 4'b0000) && (u[6:3] == 4'b0000);
    wire lh4 = (l[7:4] == 4'b0000) && (u[7:4] == 4'b0000);
    wire hasH_low = lh0 | lh1 | lh2 | lh3 | lh4;

    wire uh0 = (u[3:0] == 4'b0000);
    wire uh1 = (u[4:1] == 4'b0000);
    wire uh2 = (u[5:2] == 4'b0000);
    wire uh3 = (u[6:3] == 4'b0000);
    wire uh4 = (u[7:4] == 4'b0000);
    wire hasH_up = uh0 | uh1 | uh2 | uh3 | uh4;

    wire hasH_left8 = hasH_low | hasH_up;

    wire [3:0] posH_low =
        lh0 ? 4'd0 :
        lh1 ? 4'd1 :
        lh2 ? 4'd2 :
        lh3 ? 4'd3 :
        lh4 ? 4'd4 : 4'd0;

    wire [3:0] posH_up =
        uh0 ? 4'd0 :
        uh1 ? 4'd1 :
        uh2 ? 4'd2 :
        uh3 ? 4'd3 :
        uh4 ? 4'd4 : 4'd0;

    wire [3:0] posH_left8 = hasH_low ? posH_low : (hasH_up ? posH_up : 4'd0);

    wire o0 = ~(|{u[0],u[1],l[0],l[1]});
    wire o1 = ~(|{u[1],u[2],l[1],l[2]});
    wire o2 = ~(|{u[2],u[3],l[2],l[3]});
    wire o3 = ~(|{u[3],u[4],l[3],l[4]});
    wire o4 = ~(|{u[4],u[5],l[4],l[5]});
    wire o5 = ~(|{u[5],u[6],l[5],l[6]});
    wire o6 = ~(|{u[6],u[7],l[6],l[7]});
    wire hasO_left8 = o0|o1|o2|o3|o4|o5|o6;

    wire [3:0] posO_left8 =
        o0 ? 4'd0 :
        o1 ? 4'd1 :
        o2 ? 4'd2 :
        o3 ? 4'd3 :
        o4 ? 4'd4 :
        o5 ? 4'd5 :
        o6 ? 4'd6 : 4'd0;

    wire [3:0] vert_target_c = r8 ? 4'd9 : 4'd8; // if col8 filled -> use col9 else col8

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            client_ready <= 1'b0;
            row_req      <= 1'b0;
            row          <= 6'd0;
            set_tile     <= 1'b0;
            col          <= 4'd0;
            rotation     <= 2'd0;

            state        <= S_WAIT_TILE;
            tile_latched <= 4'd0;

            scan_row     <= 6'd0;
            phase        <= 1'b0;
            upper_row    <= 10'd0;
            lower_row    <= 10'd0;

            right_pending    <= 1'b0;
            right_used_col9  <= 1'b0;
        end else begin
            client_ready <= 1'b1;

            // defaults
            row_req  <= 1'b0;
            set_tile <= 1'b0;

            case (state)
                S_WAIT_TILE: begin
                    if (host_ready) begin
                        tile_latched <= tile_type;
                        scan_row  <= 6'd0;
                        phase     <= 1'b0;
                        upper_row <= 10'd0;
                        lower_row <= 10'd0;
                        state     <= S_REQ_ROW;
                    end
                end

                S_REQ_ROW: begin
                    if (host_ready) begin
                        row     <= scan_row;
                        row_req <= 1'b1;
                        state   <= S_WAIT_ACK0;
                    end
                end

                S_WAIT_ACK0: begin
                    if (!host_ready) begin
                        state <= S_WAIT_RESP1;
                    end
                end

                S_WAIT_RESP1: begin
                    if (host_ready) begin
                        if (!phase) begin
                            if (row_info != 10'd0) begin
                                upper_row <= norm;
                                phase <= 1'b1;
                                if (scan_row == 6'd19) begin
                                    lower_row <= 10'd0;
                                    state <= S_DECIDE;
                                end else begin
                                    scan_row <= scan_row + 6'd1;
                                    state <= S_REQ_ROW;
                                end
                            end else begin
                                if (scan_row == 6'd19) begin
                                    upper_row <= 10'd0;
                                    lower_row <= 10'd0;
                                    state <= S_DECIDE;
                                end else begin
                                    scan_row <= scan_row + 6'd1;
                                    state <= S_REQ_ROW;
                                end
                            end
                        end else begin
                            lower_row <= norm;
                            state <= S_DECIDE;
                        end
                    end
                end

                S_DECIDE: begin
                    if (right_pending && !used_occ) begin
                        right_pending <= 1'b0;
                    end

                    if (tile_latched == 4'd0) begin
                        if (right_pending && used_occ && pending_target_free) begin
                            col      <= enc_posx_vertI(pending_target_c);
                            rotation <= 2'd1;
                            right_pending <= 1'b0;
                        end
                        else begin
                            if (right_one_filled) begin
                                col      <= enc_posx_vertI(vert_target_c);
                                rotation <= 2'd1;
                                right_pending <= 1'b0;
                            end
                            else if (!hasH_left8 && right_empty) begin
                                col      <= enc_posx_vertI(4'd8);
                                rotation <= 2'd1;

                                right_pending   <= 1'b1;
                                right_used_col9 <= 1'b0;
                            end
                            else begin
                                col      <= posH_left8;
                                rotation <= 2'd0;
                            end
                        end
                    end
                    else begin
                        if (right_empty) begin
                            col      <= 4'd8;
                            rotation <= 2'd0;
                        end else begin
                            col      <= hasO_left8 ? posO_left8 : 4'd0;
                            rotation <= 2'd0;
                        end
                    end

                    state <= S_SET_HOLD;
                end

                S_SET_HOLD: begin
                    if (host_ready) begin
                        set_tile <= 1'b1;
                    end
                    if (!host_ready) begin
                        state <= S_WAIT_TILE;
                    end
                end

                default: state <= S_WAIT_TILE;
            endcase
        end
    end

endmodule
