// =====================================================================
//  Tetris Player - task2 베이스라인 (간략화 버전)
//
//  동작 순서 (타일 하나마다 반복)
//    1. Host에게 맵 20행을 한 줄씩 요청해서 board에 저장
//    2. 가능한 모든 (회전 0~3, 열 -2~8) 조합에 대해
//         - 타일을 위에서 떨어뜨려 멈추는 위치를 찾고
//         - 그 위치에 놓았을 때의 맵을 평가해 점수를 계산
//    3. 점수가 가장 높은 (회전, 열)을 Host에게 전달
//
//  평가 점수 = 76*지운 줄 - 51*높이 합 - 36*구멍 수 - 18*울퉁불퉁함
//    - 높이 합      : 각 열의 높이를 모두 더한 값
//    - 구멍 수      : 위에 블록이 있는데 비어 있는 칸의 수
//    - 울퉁불퉁함   : 이웃한 두 열의 높이 차를 모두 더한 값
//
//  좌표 규칙
//    - board[r][c] : r번째 행(0=맨 위, 19=맨 아래), c번째 열(0=왼쪽, 9=오른쪽). 1이면 블록 있음
//    - 타일은 4x4 칸 안의 모양으로 표현하고, (x, y)는 그 4x4 칸의 왼쪽 위 좌표
// =====================================================================
module tetris(
    input            clk,
    input            reset,
    input            host_ready,
    output reg       client_ready,

    input      [3:0] tile_type,

    output reg       row_req,
    output reg [5:0] row,
    input      [9:0] row_info,

    output reg [3:0] col,
    output reg [1:0] rotation,
    output reg       set_tile
);

    // ------------------------------------------------------------------
    // 타일 종류 번호
    // ------------------------------------------------------------------
    localparam [3:0] TT_I = 4'd0;   // ㅡ자
    localparam [3:0] TT_O = 4'd1;   // ㅁ자
    localparam [3:0] TT_L = 4'd2;
    localparam [3:0] TT_J = 4'd3;
    localparam [3:0] TT_T = 4'd4;   // ㅗ자

    // 한 줄이 꽉 찬 상태 (이 값과 같으면 줄이 지워짐)
    localparam [9:0] FULL_ROW = 10'b11_1111_1111;

    // ------------------------------------------------------------------
    // 타일 모양 표
    //   16비트 = 4x4 칸. [3:0]이 맨 윗줄, [15:12]가 맨 아랫줄
    //   각 4비트 안에서는 bit0이 왼쪽 칸
    //   예) 16'h0072 : 윗줄 0010 -> 가운데 한 칸, 둘째 줄 0111 -> 세 칸  => ㅗ 모양
    //   r은 시계 방향 회전 횟수 (Host의 rotation과 같은 의미)
    // ------------------------------------------------------------------
    function [15:0] shape16;
        input [3:0] tt;
        input [1:0] r;
        begin
            case (tt)
                TT_I: case (r)
                    2'd0: shape16 = 16'h00F0;
                    2'd1: shape16 = 16'h4444;
                    2'd2: shape16 = 16'h0F00;
                    default: shape16 = 16'h2222;
                endcase
                TT_O: shape16 = 16'h0033;
                TT_L: case (r)
                    2'd0: shape16 = 16'h0071;
                    2'd1: shape16 = 16'h0226;
                    2'd2: shape16 = 16'h0470;
                    default: shape16 = 16'h0322;
                endcase
                TT_J: case (r)
                    2'd0: shape16 = 16'h0074;
                    2'd1: shape16 = 16'h0622;
                    2'd2: shape16 = 16'h0170;
                    default: shape16 = 16'h0223;
                endcase
                TT_T: case (r)
                    2'd0: shape16 = 16'h0072;
                    2'd1: shape16 = 16'h0262;
                    2'd2: shape16 = 16'h0270;
                    default: shape16 = 16'h0232;
                endcase
                default: shape16 = 16'h0033;
            endcase
        end
    endfunction

    // ------------------------------------------------------------------
    // 저장된 맵
    // ------------------------------------------------------------------
    reg [9:0] board [0:19];

    // Host의 row_info는 bit9가 0번 열이므로 순서를 뒤집어 bit0 = 0번 열로 맞춤
    function [9:0] rev10;
        input [9:0] v;
        integer i;
        begin
            for (i = 0; i < 10; i = i + 1) rev10[i] = v[9 - i];
        end
    endfunction

    // 맵의 r번째 행에 양옆 벽(3칸씩)을 붙인 16비트 값
    //   [2:0]과 [15:13]은 벽, [12:3]이 0~9번 열
    //   r >= 20 (맵 아래)은 바닥이므로 전부 1
    function [15:0] wall_row;
        input [5:0] r;
        begin
            if (r > 6'd19) wall_row = 16'hFFFF;
            else           wall_row = {3'b111, board[r[4:0]], 3'b111};
        end
    endfunction

    // 타일 모양의 dy번째 줄을 x열 위치로 옮긴 16비트 값 (wall_row와 같은 좌표)
    function [15:0] piece_row;
        input [15:0] shp;
        input [1:0] dy;
        input signed [4:0] x;
        reg [3:0] nib;
        begin
            nib = shp[dy*4 +: 4];
            piece_row = {12'd0, nib} << (x + 5'sd3);
        end
    endfunction

    // 타일이 (x, y)에 놓일 수 있는가? (벽, 바닥, 기존 블록과 겹치지 않으면 1)
    function fits;
        input [15:0] shp;
        input signed [4:0] x;
        input [5:0] y;
        integer dy;
        begin
            fits = 1'b1;
            for (dy = 0; dy < 4; dy = dy + 1)
                if (piece_row(shp, dy, x) & wall_row(y + dy)) fits = 1'b0;
        end
    endfunction

    // 타일을 (x, y)에 놓은 뒤의 r번째 행
    function [9:0] placed_row;
        input [15:0] shp;
        input signed [4:0] x;
        input [5:0] y;
        input [4:0] r;
        reg [15:0] p;
        begin
            if (r >= y && r < y + 6'd4) p = piece_row(shp, r - y, x);
            else                        p = 16'd0;
            placed_row = board[r] | p[12:3];
        end
    endfunction

    function [3:0] popcnt10;
        input [9:0] v;
        integer i;
        begin
            popcnt10 = 4'd0;
            for (i = 0; i < 10; i = i + 1) popcnt10 = popcnt10 + v[i];
        end
    endfunction

    // ------------------------------------------------------------------
    // 상태 머신
    // ------------------------------------------------------------------
    localparam [2:0]
        S_IDLE  = 3'd0,   // 새 타일을 기다림
        S_READ  = 3'd1,   // 맵 20행 읽기
        S_CAND  = 3'd2,   // 후보 (rot, x) 하나 시작
        S_DROP  = 3'd3,   // 후보를 한 칸씩 떨어뜨림
        S_SCAN  = 3'd4,   // 놓은 뒤의 맵을 아래에서 위로 한 행씩 훑음
        S_SCORE = 3'd5,   // 점수 계산 후 최고 기록과 비교
        S_NEXT  = 3'd6,   // 다음 후보로
        S_OUT   = 3'd7;   // 최종 결과를 Host에 전달

    localparam signed [4:0] X_MIN = -5'sd2;   // 4x4 칸 왼쪽 끝이 갈 수 있는 가장 왼쪽 열
    localparam signed [4:0] X_MAX =  5'sd8;   // 가장 오른쪽 열 (col 출력이 4비트라 9 이상은 불가)

    reg [2:0]  st;
    reg [3:0]  tile;

    // 현재 후보
    reg [1:0]        cand_rot;
    reg signed [4:0] cand_x;
    reg [5:0]        cand_y;
    wire [15:0]      shp = shape16(tile, cand_rot);

    // 맵 평가용 (S_SCAN에서 누적)
    reg [4:0] scan_r;          // 지금 보고 있는 행
    reg [4:0] kept;            // 지금까지 지워지지 않고 남은 행 수 (= 다음 행의 높이)
    reg [2:0] lines;           // 지워지는 줄 수
    reg [7:0] filled;          // 남은 행들에 있는 블록 수
    reg [4:0] height [0:9];    // 각 열의 높이

    // 최고 기록
    reg                best_valid;
    reg signed [16:0]  best_score;
    reg [1:0]          best_rot;
    reg signed [4:0]   best_x;

    // S_SCAN에서 보는 행 (타일을 놓은 뒤)
    wire [9:0] cur_row = placed_row(shp, cand_x, cand_y, scan_r);

    // S_SCORE에서 쓰는 조합 논리: 높이 합, 구멍 수, 울퉁불퉁함, 최종 점수
    reg [7:0]  sum_h;
    reg [7:0]  holes;
    reg [7:0]  bump;
    reg signed [16:0] score;
    integer c;
    always @(*) begin
        sum_h = 8'd0;
        bump  = 8'd0;
        for (c = 0; c < 10; c = c + 1) sum_h = sum_h + height[c];
        for (c = 0; c < 9; c = c + 1)
            bump = bump + ((height[c] > height[c+1]) ? height[c] - height[c+1]
                                                     : height[c+1] - height[c]);
        // 열 높이 합 - 실제 블록 수 = 블록 아래에 갇힌 빈칸 수
        holes = sum_h - filled;
        score = $signed({14'd0, lines}) * 17'sd76
              - $signed({9'd0, sum_h})  * 17'sd51
              - $signed({9'd0, holes})  * 17'sd36
              - $signed({9'd0, bump})   * 17'sd18;
    end

    integer i;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            st           <= S_IDLE;
            client_ready <= 1'b0;
            row_req      <= 1'b0;
            row          <= 6'd0;
            set_tile     <= 1'b0;
            col          <= 4'd0;
            rotation     <= 2'd0;
            tile         <= 4'd0;
        end else begin
            client_ready <= 1'b1;
            row_req      <= 1'b0;   // row_req, set_tile은 1 cycle만 켬
            set_tile     <= 1'b0;

            case (st)
                // 새 타일이 오면 저장하고 0번 행부터 요청
                S_IDLE: begin
                    if (host_ready) begin
                        tile    <= tile_type;
                        row     <= 6'd0;
                        row_req <= 1'b1;
                        st      <= S_READ;
                    end
                end

                // Host가 다시 ready가 되면 row_info가 준비된 것
                S_READ: begin
                    if (host_ready) begin
                        board[row[4:0]] <= rev10(row_info);
                        if (row == 6'd19) begin
                            cand_rot   <= 2'd0;
                            cand_x     <= X_MIN;
                            best_valid <= 1'b0;
                            best_rot   <= 2'd0;
                            best_x     <= 5'sd4;
                            st         <= S_CAND;
                        end else begin
                            row     <= row + 6'd1;
                            row_req <= 1'b1;
                        end
                    end
                end

                // 맨 위(y=0)에 들어가지 않으면 불가능한 후보 -> 건너뜀
                S_CAND: begin
                    cand_y <= 6'd0;
                    if (fits(shp, cand_x, 6'd0)) st <= S_DROP;
                    else                         st <= S_NEXT;
                end

                // 한 칸 아래로 갈 수 있으면 내려가고, 아니면 여기서 멈춤
                S_DROP: begin
                    if (fits(shp, cand_x, cand_y + 6'd1)) begin
                        cand_y <= cand_y + 6'd1;
                    end else begin
                        scan_r <= 5'd19;
                        kept   <= 5'd0;
                        lines  <= 3'd0;
                        filled <= 8'd0;
                        for (i = 0; i < 10; i = i + 1) height[i] <= 5'd0;
                        st <= S_SCAN;
                    end
                end

                // 아래(19행)에서 위(0행)로 훑으며
                //   - 꽉 찬 행은 지워질 행이므로 세기만 하고 건너뜀
                //   - 남는 행이면 kept를 1 늘리고, 블록이 있는 열의 높이를 kept로 갱신
                S_SCAN: begin
                    if (cur_row == FULL_ROW) begin
                        lines <= lines + 3'd1;
                    end else begin
                        kept   <= kept + 5'd1;
                        filled <= filled + popcnt10(cur_row);
                        for (i = 0; i < 10; i = i + 1)
                            if (cur_row[i]) height[i] <= kept + 5'd1;
                    end
                    if (scan_r == 5'd0) st <= S_SCORE;
                    else                scan_r <= scan_r - 5'd1;
                end

                S_SCORE: begin
                    if (!best_valid || score > best_score) begin
                        best_valid <= 1'b1;
                        best_score <= score;
                        best_rot   <= cand_rot;
                        best_x     <= cand_x;
                    end
                    st <= S_NEXT;
                end

                // x를 X_MIN..X_MAX, 회전을 0..3 순서로 모두 시도
                S_NEXT: begin
                    if (cand_x == X_MAX) begin
                        cand_x <= X_MIN;
                        if (cand_rot == 2'd3) st <= S_OUT;
                        else begin
                            cand_rot <= cand_rot + 2'd1;
                            st <= S_CAND;
                        end
                    end else begin
                        cand_x <= cand_x + 5'sd1;
                        st <= S_CAND;
                    end
                end

                // col은 4비트 2의 보수 (예: -2 -> 4'b1110). Host가 음수로 해석함
                S_OUT: begin
                    if (host_ready) begin
                        col      <= best_x[3:0];
                        rotation <= best_rot;
                        set_tile <= 1'b1;
                        st       <= S_IDLE;
                    end
                end

                default: st <= S_IDLE;
            endcase
        end
    end

endmodule
