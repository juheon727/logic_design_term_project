/*
 * Logic Design - Term Project
 * Tetris Player Implementation
 *
 * ============================================================
 * 1. BOARD REPRESENTATION
 * ============================================================
 *
 * The game board consists of 20 rows and 10 columns.
 * Both row and column indices start at 0.
 *
 *             10 columns
 *          +--------------+
 *          |              |
 *          |              |
 *          |              |
 * 20 rows  |              |
 *          |              |
 *          |              |
 *          +--------------+
 *
 * Objective:
 *   Maximize the line-clear score for the designated sequence
 *   of tetrominoes.
 *
 *   The host counts each cleared row once, including multi-line clears.
 *
 * ============================================================
 * 2. BASELINE RTL
 * ============================================================
 *
 * The baseline RTL provides several utility functions.
 *
 * shape16(tt, r):
 *   Inputs:
 *     tt : tile type (4 bits)
 *     r  : rotation (2 bits)
 *
 *   Output:
 *     16-bit representation of a 4x4 tetromino pattern.
 *
 *   The pattern is generated through combinational logic.
 *
 * General strategy:
 *   1. Read the entire board.
 *   2. Store the board internally.
 *   3. Evaluate possible tetromino placements.
 *   4. Select the best placement based on a heuristic.
 */


/*
 * ============================================================
 * 3. BIT ORDER AND COORDINATE REPRESENTATION
 * ============================================================
 *
 * The player receives each board row as a 10-bit vector.
 *
 *       MSB                         LSB
 *        9                           0
 *       +-----------------------------+
 *       |                             |
 *       +-----------------------------+
 *        ^                           ^
 *      col 0                       col 9
 *
 * The column value represents the absolute horizontal
 * position measured from the left boundary.
 *
 * Negative horizontal offsets are represented using
 * 4-bit two's complement:
 *
 *     14 (1110) -> -2
 *     15 (1111) -> -1
 *
 * To decode the incoming row correctly for internal
 * processing, the row bit order must be reversed.
 *
 * rev10(row):
 *   Reverses the bit order of the 10-bit input row.
 *
 * Occupancy representation:
 *   1 : occupied cell
 *   0 : unoccupied cell
 *
 * wall_row(row):
 *   Returns a 16-bit row padded with three occupied
 *   cells on both the left and right boundaries.
 *
 *       +-----+--------------------+-----+
 *       | 111 |    10-bit row      | 111 |
 *       +-----+--------------------+-----+
 *
 * These additional bits represent the walls.
 */


/*
 * ============================================================
 * 4. TETROMINO REPRESENTATION
 * ============================================================
 *
 * Every tetromino fits inside a 4x4 bounding box,
 * regardless of its rotation.
 *
 *          +---+---+---+---+
 *      0   |   |   |   |   |
 *          +---+---+---+---+
 *      1   |   |   |   |   |
 *          +---+---+---+---+
 *      2   |   |   |   |   |
 *          +---+---+---+---+
 *      3   |   |   |   |   |
 *          +---+---+---+---+
 *
 * The 4x4 pattern is flattened into a 16-bit vector.
 *
 * To access the dy-th row, where dy is a 2-bit value,
 * the following Verilog indexed part-select is used:
 *
 *     nib = shp[dy * 4 +: 4];
 *
 * This accesses:
 *
 *     shp[dy * 4 + 3 : dy * 4]
 *
 * piece_row():
 *   Extracts the dy-th row of the tetromino pattern
 *   and shifts it to the desired horizontal position.
 *
 *   A base shift of 3 is required to account for the
 *   wall padding in the internal board representation.
 *
 * fits(x, y):
 *   Determines whether the tetromino can be placed
 *   at the specified (x, y) coordinate.
 *
 *     x : column coordinate
 *     y : row coordinate
 *
 * popcnt10(row):
 *   Counts the number of occupied cells in a 10-bit row,
 *   i.e., the number of bits whose value is 1.
 */


/*
 * ============================================================
 * 5. HEURISTIC EVALUATION
 * ============================================================
 *
 * The heuristic score is calculated through combinational
 * logic using the following board characteristics:
 *
 * sum_h:
 *   Sum of the heights of all columns.
 *
 * bump:
 *   Sum of absolute height differences between adjacent
 *   columns.
 *
 * holes:
 *   Number of unoccupied cells below the highest occupied
 *   cell of each column.
 *
 *     holes = sum_h - filled
 *
 * lines:
 *   Number of lines cleared by the candidate placement.
 *
 * wells:
 *   Total excess depth of single-column wells after line removal.
 *   A one-cell dip is easy to fill. Deeper slots restrict which
 *   pieces can be played without sealing empty space underneath.
 *
 * landing:
 *   Height of the lowest occupied cell of the piece above the
 *   floor before clearing rows. Prefer filling low areas.
 *
 * At a fixed turn, sum_h = (previous blocks + 4) - 10*lines + holes.
 * Scoring sum_h as well would implicitly reward each line ten times
 * its weight. Instead, price holes and lines independently.
 */


/*
 * ============================================================
 * 6. FINITE STATE MACHINE
 * ============================================================
 *
 * The Tetris player is implemented using an FSM consisting
 * of the following eight states:
 *
 *     IDLE
 *     READ
 *     CAND
 *     DROP
 *     SCAN
 *     SCORE
 *     NEXT
 *     OUT
 */


/*
 * IDLE STATE
 * ------------------------------------------------------------
 *
 * Waits until the host provides a valid tile.
 *
 * State transitions:
 *
 *     host_ready  -> READ
 *     !host_ready -> IDLE
 */


/*
 * READ STATE
 * ------------------------------------------------------------
 *
 * Reads the board rows sequentially and stores them
 * in the internal board representation.
 *
 * State transitions:
 *
 *     row != 19 -> READ
 *     row == 19 -> CAND
 */


/*
 * CAND STATE
 * ------------------------------------------------------------
 *
 * Determines whether the current candidate tetromino
 * placement is initially valid.
 *
 * Candidate placement is determined by the current
 * horizontal coordinate and rotation.
 *
 * State transitions:
 *
 *     fits  -> DROP
 *     !fits -> NEXT
 *
 * Additional placement restrictions, if applicable,
 * should be considered at this stage.
 */


/*
 * DROP STATE
 * ------------------------------------------------------------
 *
 * Determines whether the current tetromino can descend
 * further without colliding with the board.
 *
 * If further descent is possible:
 *
 *     cand_y = cand_y + 1;
 *
 * Otherwise, the current landing position is finalized
 * and the FSM proceeds to SCAN.
 *
 * State transitions:
 *
 *     can_drop  -> DROP
 *     !can_drop -> SCAN
 */


/*
 * SCAN STATE
 * ------------------------------------------------------------
 *
 * Scans the resulting board with the candidate tetromino
 * placed at its landing position.
 *
 * Accumulates the following information:
 *
 *     - Number of cleared rows
 *     - Number of retained rows
 *     - Number of occupied cells
 *     - Height of each column
 *
 * Column heights are calculated using the number of
 * retained rows, accounting for line removal.
 *
 * State transitions:
 *
 *     scan_r >  0 -> SCAN
 *     scan_r == 0 -> SCORE
 */


/*
 * SCORE STATE
 * ------------------------------------------------------------
 *
 * Evaluates the heuristic score of the current candidate.
 *
 * Updates the best score and corresponding placement
 * when the current candidate is preferable.
 *
 * State transition:
 *
 *     SCORE -> NEXT
 */


/*
 * NEXT STATE
 * ------------------------------------------------------------
 *
 * Iterates through all candidate placements using a
 * nested-loop structure.
 *
 *     Outer loop : rotation
 *     Inner loop : horizontal coordinate
 *
 * Conceptual iteration:
 *
 *     for (rot = 0; rot < 4; rot++)
 *         for (x = X_MIN; x <= X_MAX; x++)
 *             evaluate_candidate(x, rot);
 *
 * Candidate enumeration is complete when:
 *
 *     cand_x   == X_MAX
 *     cand_rot == 3
 *
 * State transitions:
 *
 *     candidates_remaining -> CAND
 *     enumeration_complete -> OUT
 */


/*
 * OUT STATE
 * ------------------------------------------------------------
 *
 * Writes the selected placement to the output signals
 * and exposes them to the host.
 *
 * Output signals:
 *
 *     col
 *     rotation
 *     set_tile
 *
 * Waits for the host handshake before returning to IDLE.
 *
 * State transitions:
 *
 *     !host_ready -> OUT
 *     host_ready  -> IDLE
 */


/*
 * ============================================================
 * 7. FSM TRANSITION DIAGRAM
 * ============================================================
 *
 *                   +--------+
 *                   |  IDLE  |<------+
 *                   +--------+       |
 *                       |            |
 *                  host_ready        |
 *                       |            |
 *                   +--------+       |
 *                   |  READ  |       |
 *                   +--------+       |
 *                       |            |
 *                   row == 19        |
 *                       |            |
 *              +--->+--------+       |
 *              |    |  CAND  |       |
 *              |    +--------+       |
 *              |      |    |         |
 *              |    fits   |         |
 *              |      |   !fits      |
 *              |      v    |         |
 *              |    +------+--+      |
 *              |    |  DROP   |      |
 *              |    +---------+      |
 *              |        |  |         |
 *              |        |  +--+      |
 *              |        |     |      |
 *              |        |<----+      |
 *              |        | can_drop   |
 *              |        |            |
 *              |    !can_drop        |
 *              |        |            |
 *              |    +--------+       |
 *              |    |  SCAN  |       |
 *              |    +--------+       |
 *              |        |            |
 *              |    scan_r == 0      |
 *              |        |            |
 *              |    +--------+       |
 *              |    | SCORE  |       |
 *              |    +--------+       |
 *              |        |            |
 *              |    +--------+       |
 *              +----|  NEXT  |       |
 *       remaining   +--------+       |
 *                       |            |
 *                    complete        |
 *                       |            |
 *                   +--------+       |
 *                   |  OUT   |-------+
 *                   +--------+   host_ready
 *
 * Host-facing states:
 *     IDLE, READ, OUT
 *
 * Internal candidate evaluation states:
 *     CAND, DROP, SCAN, SCORE, NEXT
 *
 * ============================================================
 */

 /*
 * ============================================================
 * 8. SHAPE ENCODING AND ALGORITHM EXTENSIBILITY
 * ============================================================
 *
 * The output of shape16() is represented as a 16-bit integer.
 * Each bit corresponds to a cell within the 4x4 bounding box.
 *
 * Bit index mapping:
 *
 *          +----+----+----+----+
 *          |  0 |  1 |  2 |  3 |
 *          +----+----+----+----+
 *          |  4 |  5 |  6 |  7 |
 *          +----+----+----+----+
 *          |  8 |  9 | 10 | 11 |
 *          +----+----+----+----+
 *          | 12 | 13 | 14 | 15 |
 *          +----+----+----+----+
 *
 * Occupancy representation:
 *
 *     0 : unoccupied cell
 *     1 : occupied cell
 *
 * When represented using hexadecimal notation, the pattern
 * follows the conceptual Verilog format:
 *
 *     16'hr3r2r1r0
 *
 * Each hexadecimal digit represents one row of the pattern.
 *
 *     r0 : bits [3:0]
 *     r1 : bits [7:4]
 *     r2 : bits [11:8]
 *     r3 : bits [15:12]
 *
 * Algorithm extensibility:
 *
 *   1. Introduction of a new shape:
 *
 *      Modify the shape16() function to accommodate the
 *      new shape and its corresponding rotation patterns.
 *
 *   2. Introduction of placement restrictions:
 *
 *      Filter forbidden candidate placements at the CAND
 *      state before proceeding to the DROP state.
 *
 * The baseline algorithm is already sufficiently effective
 * for the purpose of sustaining the game.
 *
 * ============================================================
 */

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
//  평가 점수 = 8*지운 줄 - 48*구멍 수 - 5*울퉁불퉁함 - 16*우물 초과 깊이 - 8*착지 높이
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

    // The 4x4 box may have empty rows at the bottom. Count only the
    // rows below the lowest occupied cell (zero for a floor landing).
    wire [5:0] bottom_offset = (|shp[15:12]) ? 6'd3 :
                               (|shp[11:8])  ? 6'd2 : 6'd1;
    wire [5:0] landing = 6'd19 - cand_y - bottom_offset;

    // Use the lower rim of a well. At either edge the wall acts as
    // a full-height neighbor. Ignore the first cell of each dip.
    function [4:0] well_penalty;
        input [4:0] left_h, center_h, right_h;
        reg [4:0] rim;
        begin
            rim = (left_h < right_h) ? left_h : right_h;
            well_penalty = (rim > center_h) ? rim - center_h - 5'd1 : 5'd0;
        end
    endfunction

    // S_SCORE uses the compacted skyline from S_SCAN. Each sum fits
    // in 8 bits (10 columns of at most 20 rows).
    reg [7:0] sum_h, holes, bump, wells;
    reg signed [16:0] score;
    integer c;
    always @(*) begin
        sum_h = 8'd0;
        bump  = 8'd0;
        wells = {3'd0, well_penalty(5'd20, height[0], height[1])}
              + {3'd0, well_penalty(height[8], height[9], 5'd20)};
        for (c = 0; c < 10; c = c + 1)
            sum_h = sum_h + {3'd0, height[c]};
        for (c = 0; c < 9; c = c + 1)
            bump = bump + ((height[c] > height[c+1]) ? height[c] - height[c+1]
                                                     : height[c+1] - height[c]);
        for (c = 1; c < 9; c = c + 1)
            wells = wells + {3'd0, well_penalty(height[c-1], height[c], height[c+1])};

        holes = sum_h - filled;
        score = $signed({14'd0, lines})   * 17'sd8
              - $signed({9'd0, holes})    * 17'sd48
              - $signed({9'd0, bump})     * 17'sd5
              - $signed({9'd0, wells})    * 17'sd16
              - $signed({11'd0, landing}) * 17'sd8;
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