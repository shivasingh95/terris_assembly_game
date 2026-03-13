; =============================================================================
; 8086 TETRIS  -  EMU8086 Edition  (Clean v2)
; =============================================================================
; File   : tetris.asm
; Target : EMU8086 / DOS COM  (org 100h, real mode, MASM/EMU8086 syntax)
;
; BIOS INTERRUPTS USED:
;   INT 10h AH=00h  Set video mode  (AL=03h = 80x25 colour text)
;   INT 10h AH=01h  Set cursor shape  (hide: CH bit5=1)
;   INT 10h AH=02h  Set cursor position  (BH=page, DH=row, DL=col)
;   INT 10h AH=03h  Read cursor position  (returns DH=row, DL=col)
;   INT 10h AH=09h  Write char+attr  (AL=char, BH=page, BL=attr, CX=1)
;   INT 16h AH=00h  Read keystroke  (blocking; AH=scan, AL=ASCII)
;   INT 16h AH=01h  Peek keyboard buffer  (non-blocking; ZF=1 if empty)
;   INT 21h AH=4Ch  Exit to DOS
;
; TETRIS BOARD:
;   10 columns x 20 rows  (standard)
;   board[row*10 + col] = 0 (empty) or 1-7 (piece colour index)
;   Each cell draws as 2 screen columns wide (makes it look square)
;
; PIECES:  7 tetrominoes (I O T S Z J L)
;   Stored as 4x(drow,dcol) byte pairs per rotation (4 rotations each)
;   Offsets are from bounding-box top-left (4x4 grid)
;
; SCREEN LAYOUT:
;   Col 0-31  : left margin
;   Col 32-51 : board (10 cols * 2 chars each)
;   Col 52    : right border
;   Col 53-79 : score panel, next piece, controls
; =============================================================================

        org  100h
        jmp  start

; ==========================================================================
; CONSTANTS
; ==========================================================================
BOARD_W         equ 10
BOARD_H         equ 20
BOARD_SCOL      equ 32          ; board left screen column
BOARD_SROW      equ 2           ; board top screen row

PRV_COL         equ 58          ; preview panel column
PRV_ROW         equ 12          ; preview panel row

SCAN_LEFT       equ 4Bh
SCAN_RIGHT      equ 4Dh
SCAN_DOWN       equ 50h
SCAN_UP         equ 48h
SCAN_ESC        equ 01h
SCAN_SPACE      equ 39h

ATTR_BORDER     equ 0Bh         ; bright cyan
ATTR_EMPTY      equ 08h         ; dark grey (empty cell bg)
ATTR_TEXT       equ 0Fh
ATTR_TITLE      equ 0Eh         ; yellow
ATTR_SCORE      equ 0Ah         ; bright green
ATTR_LABEL      equ 07h
ATTR_OVER       equ 4Fh         ; white on red

CH_TL           equ 0C9h
CH_TR           equ 0BBh
CH_BL           equ 0C8h
CH_BR           equ 0BCh
CH_H            equ 0CDh
CH_V            equ 0BAh
CH_BLOCK        equ 0DBh        ; █
CH_SHADE        equ 0B0h        ; ░  empty cell
CH_SP           equ 20h

INIT_SPEED      equ 25          ; drop ticks at level 1
MIN_SPEED       equ 3           ; fastest speed
TICK_DELAY      equ 8000h       ; inner loop count per tick

; ==========================================================================
; DATA
; ==========================================================================
board           db BOARD_H * BOARD_W dup(0)

cur_piece       db 0
cur_rot         db 0
cur_row         db 0
cur_col         db 0
next_piece      db 0

score           dw 0
total_lines     dw 0
level           db 1
drop_timer      db INIT_SPEED
game_over_f     db 0

rand_seed       dw 01234h

; Colour attribute per piece type (index 1-7)
; I=bright cyan, O=yellow, T=magenta, S=bright green, Z=bright red,
; J=bright blue, L=brown
piece_attr      db 0, 0Bh, 0Eh, 0Dh, 0Ah, 0Ch, 09h, 06h

; Score for 1,2,3,4 lines
score_tbl       dw 40, 100, 300, 1200

; Piece rotation data:
;   7 pieces * 4 rotations * 4 cells * 2 bytes = 224 bytes
;   Format: dr0,dc0, dr1,dc1, dr2,dc2, dr3,dc3  (row/col offsets)
;   All offsets within a 4x4 bounding box
piece_data:
; 0: I
db 1,0,1,1,1,2,1,3,  0,2,1,2,2,2,3,2,  2,0,2,1,2,2,2,3,  0,1,1,1,2,1,3,1
; 1: O
db 0,1,0,2,1,1,1,2,  0,1,0,2,1,1,1,2,  0,1,0,2,1,1,1,2,  0,1,0,2,1,1,1,2
; 2: T
db 0,1,1,0,1,1,1,2,  0,1,1,1,1,2,2,1,  1,0,1,1,1,2,2,1,  0,1,1,0,1,1,2,1
; 3: S
db 0,1,0,2,1,0,1,1,  0,1,1,1,1,2,2,2,  1,1,1,2,2,0,2,1,  0,0,1,0,1,1,2,1
; 4: Z
db 0,0,0,1,1,1,1,2,  0,2,1,1,1,2,2,1,  1,0,1,1,2,1,2,2,  0,1,1,0,1,1,2,0
; 5: J
db 0,0,1,0,1,1,1,2,  0,1,0,2,1,1,2,1,  1,0,1,1,1,2,2,2,  0,1,1,1,2,0,2,1
; 6: L
db 0,2,1,0,1,1,1,2,  0,1,1,1,2,1,2,2,  1,0,1,1,1,2,2,0,  0,0,0,1,1,1,2,1

msg_title       db ' T E T R I S  -  8086 ASM ',0
msg_score_l     db 'SCORE',0
msg_level_l     db 'LEVEL',0
msg_lines_l     db 'LINES',0
msg_next_l      db 'NEXT',0
msg_ctrl1       db 'MOVE:  Left/Right',0
msg_ctrl2       db 'DROP:  Down/Space',0
msg_ctrl3       db 'SPIN:  Up',0
msg_ctrl4       db 'QUIT:  ESC',0
msg_gameover    db '  GAME  OVER  ',0
msg_restart     db 'ENTER=New  ESC=Quit',0

; temp vars for check_valid
tv_row          db 0
tv_col          db 0
tv_piece        db 0
tv_rot          db 0

; ==========================================================================
; ENTRY POINT
; ==========================================================================
start:
        mov  ax, 0003h          ; 80x25 colour text mode
        int  10h

        mov  ah, 01h            ; hide cursor
        mov  cx, 2000h
        int  10h

        ; seed LFSR from BIOS tick
        in   al, 40h
        mov  byte ptr [rand_seed], al
        in   al, 40h
        mov  byte ptr [rand_seed+1], al
        cmp  word ptr [rand_seed], 0
        jne  seed_rdy
        mov  word ptr [rand_seed], 0ABCDh
seed_rdy:
        call new_game
        call run_game

        mov  ah, 01h
        mov  cx, 0607h
        int  10h
        mov  ax, 4C00h
        int  21h

; ==========================================================================
; PROCEDURE  new_game
; Reset everything and draw initial screen.
; ==========================================================================
new_game:
        ; Clear board
        push cx
        push bx
        mov  cx, BOARD_H * BOARD_W
        mov  bx, offset board
ng_clr:
        mov  byte ptr [bx], 0
        inc  bx
        loop ng_clr
        pop  bx
        pop  cx

        mov  word ptr [score], 0
        mov  word ptr [total_lines], 0
        mov  byte ptr [level], 1
        mov  byte ptr [drop_timer], INIT_SPEED
        mov  byte ptr [game_over_f], 0

        ; Pick two pieces
        call rand7
        mov  byte ptr [next_piece], al
        call rand7
        mov  byte ptr [cur_piece], al
        call reset_piece_pos

        call draw_frame
        call redraw_board
        call redraw_score
        call redraw_next
        ret

; ==========================================================================
; PROCEDURE  reset_piece_pos
; Put current piece at spawn position (top centre).
; ==========================================================================
reset_piece_pos:
        mov  byte ptr [cur_rot], 0
        mov  byte ptr [cur_row], 0
        mov  byte ptr [cur_col], 3
        ret

; ==========================================================================
; PROCEDURE  run_game
; Main game loop.
; ==========================================================================
run_game:
rg_tick:
        call handle_key

        cmp  byte ptr [game_over_f], 1
        je   rg_over

        ; Count down auto-drop timer
        dec  byte ptr [drop_timer]
        cmp  byte ptr [drop_timer], 0
        jne  rg_no_drop

        ; Auto-drop one row
        call try_down
        cmp  al, 0
        je   rg_do_lock         ; blocked -> lock

        call redraw_board
        call calc_drop_timer
        jmp  rg_no_drop

rg_do_lock:
        call lock_and_spawn
        cmp  byte ptr [game_over_f], 1
        je   rg_over

rg_no_drop:
        call do_tick_delay
        jmp  rg_tick

rg_over:
        call show_game_over
        call wait_over
        ; ENTER -> new game
        call new_game
        jmp  rg_tick

; ==========================================================================
; PROCEDURE  handle_key
; Non-blocking keyboard handler.
; ==========================================================================
handle_key:
        mov  ah, 01h
        int  16h
        jz   hk_done

        mov  ah, 00h
        int  16h                ; AH=scan, AL=ASCII

        cmp  ah, SCAN_ESC
        je   hk_quit

        cmp  al, 0
        jne  hk_ascii

        ; Extended keys
        cmp  ah, SCAN_LEFT
        jne  hk_r
        call try_left
        call redraw_board
        jmp  hk_done
hk_r:
        cmp  ah, SCAN_RIGHT
        jne  hk_d
        call try_right
        call redraw_board
        jmp  hk_done
hk_d:
        cmp  ah, SCAN_DOWN
        jne  hk_u
        call try_down
        cmp  al, 0
        je   hk_soft_land
        add  word ptr [score], 1
        call redraw_board
        call redraw_score
        jmp  hk_done
hk_soft_land:
        call lock_and_spawn
        jmp  hk_done
hk_u:
        cmp  ah, SCAN_UP
        jne  hk_done
        call try_rotate
        call redraw_board
        jmp  hk_done

hk_ascii:
        cmp  ah, SCAN_SPACE
        jne  hk_done
        call do_hard_drop
        jmp  hk_done

hk_done:
        ret

hk_quit:
        mov  ah, 01h
        mov  cx, 0607h
        int  10h
        mov  ax, 4C00h
        int  21h

; ==========================================================================
; PROCEDURE  lock_and_spawn
; Lock piece, check lines, spawn next piece.
; ==========================================================================
lock_and_spawn:
        call lock_piece
        call clear_lines
        call redraw_score
        call spawn_next
        cmp  byte ptr [game_over_f], 1
        je   las_done
        call redraw_board
        call redraw_next
        call calc_drop_timer
las_done:
        ret

; ==========================================================================
; PROCEDURE  try_left
; ==========================================================================
try_left:
        mov  al, byte ptr [cur_piece]
        mov  byte ptr [tv_piece], al
        mov  al, byte ptr [cur_rot]
        mov  byte ptr [tv_rot], al
        mov  al, byte ptr [cur_row]
        mov  byte ptr [tv_row], al
        mov  al, byte ptr [cur_col]
        dec  al
        mov  byte ptr [tv_col], al
        call check_valid
        cmp  al, 1
        jne  tl_done
        dec  byte ptr [cur_col]
tl_done:
        ret

; ==========================================================================
; PROCEDURE  try_right
; ==========================================================================
try_right:
        mov  al, byte ptr [cur_piece]
        mov  byte ptr [tv_piece], al
        mov  al, byte ptr [cur_rot]
        mov  byte ptr [tv_rot], al
        mov  al, byte ptr [cur_row]
        mov  byte ptr [tv_row], al
        mov  al, byte ptr [cur_col]
        inc  al
        mov  byte ptr [tv_col], al
        call check_valid
        cmp  al, 1
        jne  tr_done
        inc  byte ptr [cur_col]
tr_done:
        ret

; ==========================================================================
; PROCEDURE  try_down
; Returns AL=1 if moved, AL=0 if blocked.
; ==========================================================================
try_down:
        mov  al, byte ptr [cur_piece]
        mov  byte ptr [tv_piece], al
        mov  al, byte ptr [cur_rot]
        mov  byte ptr [tv_rot], al
        mov  al, byte ptr [cur_row]
        inc  al
        mov  byte ptr [tv_row], al
        mov  al, byte ptr [cur_col]
        mov  byte ptr [tv_col], al
        call check_valid
        cmp  al, 1
        jne  td_blocked
        inc  byte ptr [cur_row]
        mov  al, 1
        ret
td_blocked:
        mov  al, 0
        ret

; ==========================================================================
; PROCEDURE  try_rotate
; Rotate clockwise with wall-kick.
; ==========================================================================
try_rotate:
        ; New rotation = (cur_rot + 1) mod 4
        mov  al, byte ptr [cur_rot]
        inc  al
        cmp  al, 4
        jb   trot_nw
        xor  al, al
trot_nw:
        mov  byte ptr [tv_rot], al
        mov  al, byte ptr [cur_piece]
        mov  byte ptr [tv_piece], al
        mov  al, byte ptr [cur_row]
        mov  byte ptr [tv_row], al
        mov  al, byte ptr [cur_col]
        mov  byte ptr [tv_col], al
        call check_valid
        cmp  al, 1
        je   trot_ok

        ; Kick left
        mov  al, byte ptr [cur_col]
        dec  al
        mov  byte ptr [tv_col], al
        call check_valid
        cmp  al, 1
        je   trot_kick_l

        ; Kick right
        mov  al, byte ptr [cur_col]
        inc  al
        mov  byte ptr [tv_col], al
        call check_valid
        cmp  al, 1
        je   trot_kick_r

        ; Kick left 2
        mov  al, byte ptr [cur_col]
        sub  al, 2
        mov  byte ptr [tv_col], al
        call check_valid
        cmp  al, 1
        je   trot_kick_l2

        ret                 ; all kicks failed

trot_kick_l:
        dec  byte ptr [cur_col]
        jmp  trot_ok
trot_kick_r:
        inc  byte ptr [cur_col]
        jmp  trot_ok
trot_kick_l2:
        sub  byte ptr [cur_col], 2
trot_ok:
        mov  al, byte ptr [cur_rot]
        inc  al
        cmp  al, 4
        jb   trot_set
        xor  al, al
trot_set:
        mov  byte ptr [cur_rot], al
        ret

; ==========================================================================
; PROCEDURE  check_valid
; Tests if piece (tv_piece, tv_rot) at (tv_row, tv_col) fits.
; Returns AL=1 valid, AL=0 invalid.
; All work in AX/BX/CX/DX, pushed/popped.
; ==========================================================================
check_valid:
        push bx
        push cx
        push si
        push dx

        ; SI = offset into piece_data
        ;    = tv_piece*32 + tv_rot*8
        xor  ax, ax
        mov  al, byte ptr [tv_piece]
        mov  cl, 32
        mul  cl                     ; AX = piece * 32
        xor  cx, cx
        mov  cl, byte ptr [tv_rot]
        shl  cx, 1                  ; rot * 2
        shl  cx, 1                  ; rot * 4
        shl  cx, 1                  ; rot * 8
        add  ax, cx
        mov  si, ax
        add  si, offset piece_data

        mov  cx, 4                  ; 4 cells
cv_loop:
        ; row = tv_row + dr
        xor  ax, ax
        mov  al, byte ptr [tv_row]
        add  al, byte ptr [si]
        ; bounds: 0 <= row < BOARD_H
        ; Since values are bytes and tv_row is 0-19, overflow wraps.
        ; Check row < BOARD_H
        cmp  al, BOARD_H
        jae  cv_no

        ; col = tv_col + dc
        xor  bx, bx
        mov  bl, byte ptr [tv_col]
        add  bl, byte ptr [si+1]
        ; bounds: 0 <= col < BOARD_W
        cmp  bl, BOARD_W
        jae  cv_no

        ; board index = row * BOARD_W + col
        push bx
        push cx
        mov  cl, BOARD_W
        mul  cl                     ; AX = row * 10
        pop  cx
        pop  bx
        add  ax, bx                 ; AX = index
        add  ax, offset board
        mov  bx, ax
        cmp  byte ptr [bx], 0
        jne  cv_no                  ; cell occupied

        add  si, 2
        loop cv_loop

        mov  al, 1
        jmp  cv_exit
cv_no:
        mov  al, 0
cv_exit:
        pop  dx
        pop  si
        pop  cx
        pop  bx
        ret

; ==========================================================================
; PROCEDURE  lock_piece
; Write current piece into board array.
; ==========================================================================
lock_piece:
        push bx
        push cx
        push si
        push dx

        ; Piece colour index
        xor  bx, bx
        mov  bl, byte ptr [cur_piece]
        inc  bl                     ; colour = piece+1 (1-7)
        mov  dl, bl                 ; DL = colour to store

        ; SI = piece data
        xor  ax, ax
        mov  al, byte ptr [cur_piece]
        mov  cl, 32
        mul  cl
        xor  cx, cx
        mov  cl, byte ptr [cur_rot]
        shl  cx, 1
        shl  cx, 1
        shl  cx, 1
        add  ax, cx
        mov  si, ax
        add  si, offset piece_data

        mov  cx, 4
lp_loop:
        ; row
        xor  ax, ax
        mov  al, byte ptr [cur_row]
        add  al, byte ptr [si]
        ; col
        xor  bx, bx
        mov  bl, byte ptr [cur_col]
        add  bl, byte ptr [si+1]
        ; index
        push bx
        push cx
        mov  cl, BOARD_W
        mul  cl
        pop  cx
        pop  bx
        add  ax, bx
        add  ax, offset board
        mov  bx, ax
        mov  byte ptr [bx], dl
        add  si, 2
        loop lp_loop

        pop  dx
        pop  si
        pop  cx
        pop  bx
        ret

; ==========================================================================
; PROCEDURE  clear_lines
; Remove full rows, shift everything down, update score/level.
; ==========================================================================
clear_lines:
        push bx
        push cx
        push si
        push di
        push dx

        mov  dl, 0              ; line count

        ; Scan rows bottom to top
        mov  bx, BOARD_H - 1   ; current row being checked
cl_scan:
        ; Is row BX full?
        push bx
        xor  ax, ax
        mov  al, bl
        mov  cl, BOARD_W
        mul  cl
        mov  si, ax
        add  si, offset board
        mov  cx, BOARD_W
cl_full_chk:
        cmp  byte ptr [si], 0
        je   cl_not_full
        inc  si
        loop cl_full_chk
        ; Row is full
        inc  dl

        ; Shift rows BX-1 down to BX, all the way to row 0
        push bx
cl_shift:
        cmp  bx, 0
        je   cl_zero_row
        ; Copy row (bx-1) into row bx
        xor  ax, ax
        mov  al, bl
        mov  cl, BOARD_W
        mul  cl
        mov  di, ax
        add  di, offset board       ; destination

        dec  bx
        xor  ax, ax
        mov  al, bl
        mul  cl
        mov  si, ax
        add  si, offset board       ; source

        push cx
        mov  cx, BOARD_W
cl_copy_row:
        mov  al, byte ptr [si]
        mov  byte ptr [di], al
        inc  si
        inc  di
        loop cl_copy_row
        pop  cx

        jmp  cl_shift

cl_zero_row:
        ; Clear row 0
        mov  si, offset board
        mov  cx, BOARD_W
cl_zr:
        mov  byte ptr [si], 0
        inc  si
        loop cl_zr

        pop  bx
        ; Don't change BX -- recheck same row (new content shifted in)
        pop  bx                 ; restore check row
        jmp  cl_scan            ; recheck this row

cl_not_full:
        pop  bx
        dec  bx
        cmp  bx, 0FFFFh         ; underflow (was 0, dec -> FFFFh)
        je   cl_done
        jmp  cl_scan

cl_done:
        ; Add score
        cmp  dl, 0
        je   cl_exit
        xor  bx, bx
        mov  bl, dl
        dec  bx
        cmp  bx, 3
        ja   cl_exit            ; shouldn't happen
        shl  bx, 1              ; word index
        mov  ax, word ptr [score_tbl + bx]
        xor  bx, bx
        mov  bl, byte ptr [level]
        mul  bx
        add  word ptr [score], ax

        ; Total lines
        xor  ax, ax
        mov  al, dl
        add  word ptr [total_lines], ax

        ; Level = (total_lines / 10) + 1, capped at 15
        mov  ax, word ptr [total_lines]
        mov  bl, 10
        xor  ah, ah
        div  bl
        inc  al
        cmp  al, 15
        jbe  cl_setlvl
        mov  al, 15
cl_setlvl:
        mov  byte ptr [level], al

cl_exit:
        pop  dx
        pop  di
        pop  si
        pop  cx
        pop  bx
        ret

; ==========================================================================
; PROCEDURE  spawn_next
; Move next_piece to cur_piece, pick new next_piece.
; Sets game_over_f=1 if spawn blocked.
; ==========================================================================
spawn_next:
        mov  al, byte ptr [next_piece]
        mov  byte ptr [cur_piece], al
        call reset_piece_pos

        ; Check if spawn is valid
        mov  al, byte ptr [cur_piece]
        mov  byte ptr [tv_piece], al
        mov  byte ptr [tv_rot], 0
        mov  byte ptr [tv_row], 0
        mov  byte ptr [tv_col], 3
        call check_valid
        cmp  al, 1
        je   sn_ok
        mov  byte ptr [game_over_f], 1
        ret
sn_ok:
        call rand7
        mov  byte ptr [next_piece], al
        ret

; ==========================================================================
; PROCEDURE  do_hard_drop
; Drop piece all way instantly, score 2 per row.
; ==========================================================================
do_hard_drop:
        push cx
        mov  cx, BOARD_H
dhd_lp:
        call try_down
        cmp  al, 1
        jne  dhd_land
        add  word ptr [score], 2
        loop dhd_lp
dhd_land:
        call lock_and_spawn
        pop  cx
        ret

; ==========================================================================
; PROCEDURE  calc_drop_timer
; Timer = max(MIN_SPEED, INIT_SPEED - level*2)
; ==========================================================================
calc_drop_timer:
        xor  ax, ax
        mov  al, byte ptr [level]
        dec  al
        shl  al, 1              ; level*2
        mov  bl, INIT_SPEED
        sub  bl, al
        cmp  bl, MIN_SPEED
        ja   cdt_ok
        mov  bl, MIN_SPEED
cdt_ok:
        mov  byte ptr [drop_timer], bl
        ret

; ==========================================================================
; PROCEDURE  rand7
; Returns AL = 0..6 (LFSR mod 7)
; ==========================================================================
rand7:
        mov  ax, word ptr [rand_seed]
        shr  ax, 1
        jnc  r7_nf
        xor  ax, 0B400h
r7_nf:
        mov  word ptr [rand_seed], ax
        xor  dx, dx
        mov  bx, 7
        div  bx                 ; DX = AX mod 7
        mov  al, dl
        ret

; ==========================================================================
; PROCEDURE  draw_frame
; Draw entire static UI (border, labels, controls). Called once per game.
; ==========================================================================
draw_frame:
        ; Clear screen
        mov  dh, 0
        mov  dl, 0
        call set_cursor
        push cx
        mov  cx, 80 * 25
dfrm_cls:
        mov  al, CH_SP
        mov  bl, 07h
        call put_char_adv
        loop dfrm_cls
        pop  cx

        ; Title
        mov  dh, 0
        mov  dl, 26
        call set_cursor
        mov  si, offset msg_title
        mov  bl, ATTR_TITLE
        call print_str

        ; Board top border
        mov  dh, BOARD_SROW - 1
        mov  dl, BOARD_SCOL - 1
        call set_cursor
        mov  al, CH_TL
        mov  bl, ATTR_BORDER
        call put_char
        push cx
        mov  cx, BOARD_W * 2
dfrm_th:
        mov  al, CH_H
        mov  bl, ATTR_BORDER
        call put_char_adv
        loop dfrm_th
        pop  cx
        mov  al, CH_TR
        mov  bl, ATTR_BORDER
        call put_char

        ; Board bottom border
        mov  dh, BOARD_SROW + BOARD_H
        mov  dl, BOARD_SCOL - 1
        call set_cursor
        mov  al, CH_BL
        mov  bl, ATTR_BORDER
        call put_char
        push cx
        mov  cx, BOARD_W * 2
dfrm_bh:
        mov  al, CH_H
        mov  bl, ATTR_BORDER
        call put_char_adv
        loop dfrm_bh
        pop  cx
        mov  al, CH_BR
        mov  bl, ATTR_BORDER
        call put_char

        ; Side walls
        mov  dh, BOARD_SROW
        push cx
        mov  cx, BOARD_H
dfrm_sides:
        push cx
        mov  dl, BOARD_SCOL - 1
        call set_cursor
        mov  al, CH_V
        mov  bl, ATTR_BORDER
        call put_char
        mov  dl, BOARD_SCOL + BOARD_W * 2
        call set_cursor
        mov  al, CH_V
        mov  bl, ATTR_BORDER
        call put_char
        inc  dh
        pop  cx
        loop dfrm_sides
        pop  cx

        ; Right panel labels
        mov  dh, 2
        mov  dl, PRV_COL
        call set_cursor
        mov  si, offset msg_score_l
        mov  bl, ATTR_LABEL
        call print_str

        mov  dh, 5
        mov  dl, PRV_COL
        call set_cursor
        mov  si, offset msg_level_l
        mov  bl, ATTR_LABEL
        call print_str

        mov  dh, 8
        mov  dl, PRV_COL
        call set_cursor
        mov  si, offset msg_lines_l
        mov  bl, ATTR_LABEL
        call print_str

        mov  dh, 11
        mov  dl, PRV_COL
        call set_cursor
        mov  si, offset msg_next_l
        mov  bl, ATTR_LABEL
        call print_str

        ; Controls
        mov  dh, 17
        mov  dl, PRV_COL
        call set_cursor
        mov  si, offset msg_ctrl1
        mov  bl, ATTR_LABEL
        call print_str

        mov  dh, 18
        mov  dl, PRV_COL
        call set_cursor
        mov  si, offset msg_ctrl2
        mov  bl, ATTR_LABEL
        call print_str

        mov  dh, 19
        mov  dl, PRV_COL
        call set_cursor
        mov  si, offset msg_ctrl3
        mov  bl, ATTR_LABEL
        call print_str

        mov  dh, 20
        mov  dl, PRV_COL
        call set_cursor
        mov  si, offset msg_ctrl4
        mov  bl, ATTR_LABEL
        call print_str

        ret

; ==========================================================================
; PROCEDURE  redraw_board
; Draw board cells + falling piece.
; ==========================================================================
redraw_board:
        push bx
        push cx
        push si
        push dx

        ; Draw board rows
        xor  si, si
        mov  dh, BOARD_SROW
        push cx
        mov  cx, BOARD_H
rb_row:
        push cx
        mov  dl, BOARD_SCOL
        call set_cursor
        push dh
        push cx
        mov  cx, BOARD_W
rb_col:
        xor  bx, bx
        mov  bl, byte ptr [board + si]
        inc  si
        cmp  bl, 0
        je   rb_empty
        ; Filled: draw 2 block chars with piece colour
        mov  al, byte ptr [piece_attr + bx]
        mov  bl, al
        mov  al, CH_BLOCK
        call put_char_adv
        mov  al, CH_BLOCK
        call put_char_adv
        jmp  rb_col_nx
rb_empty:
        mov  al, CH_SHADE
        mov  bl, ATTR_EMPTY
        call put_char_adv
        mov  al, CH_SHADE
        call put_char_adv
rb_col_nx:
        loop rb_col
        pop  cx
        pop  dh
        inc  dh
        pop  cx
        loop rb_row
        pop  cx

        ; Overlay: draw falling piece
        ; SI -> piece data
        xor  ax, ax
        mov  al, byte ptr [cur_piece]
        mov  cl, 32
        mul  cl
        xor  cx, cx
        mov  cl, byte ptr [cur_rot]
        shl  cx, 1
        shl  cx, 1
        shl  cx, 1
        add  ax, cx
        mov  si, ax
        add  si, offset piece_data

        ; piece colour
        xor  bx, bx
        mov  bl, byte ptr [cur_piece]
        inc  bx
        mov  dl, byte ptr [piece_attr + bx]

        push cx
        mov  cx, 4
rb_piece:
        push cx
        ; screen row
        xor  ax, ax
        mov  al, byte ptr [cur_row]
        add  al, byte ptr [si]
        cmp  al, BOARD_H
        jae  rb_skip
        add  al, BOARD_SROW
        mov  dh, al
        ; screen col
        xor  ax, ax
        mov  al, byte ptr [cur_col]
        add  al, byte ptr [si+1]
        cmp  al, BOARD_W
        jae  rb_skip
        shl  al, 1
        add  al, BOARD_SCOL
        mov  bh, al             ; save col in BH
        push dx
        mov  dl, bh
        call set_cursor
        pop  dx
        mov  al, CH_BLOCK
        mov  bl, dl
        call put_char_adv
        mov  al, CH_BLOCK
        call put_char_adv
rb_skip:
        add  si, 2
        pop  cx
        loop rb_piece
        pop  cx

        pop  dx
        pop  si
        pop  cx
        pop  bx
        ret

; ==========================================================================
; PROCEDURE  redraw_score
; ==========================================================================
redraw_score:
        ; Score row 3
        mov  dh, 3
        mov  dl, PRV_COL
        call set_cursor
        push cx
        mov  cx, 10
rds_c1:
        mov  al, CH_SP
        mov  bl, ATTR_SCORE
        call put_char_adv
        loop rds_c1
        pop  cx
        mov  dh, 3
        mov  dl, PRV_COL
        call set_cursor
        mov  ax, word ptr [score]
        call print_num

        ; Level row 6
        mov  dh, 6
        mov  dl, PRV_COL
        call set_cursor
        push cx
        mov  cx, 4
rds_c2:
        mov  al, CH_SP
        mov  bl, ATTR_SCORE
        call put_char_adv
        loop rds_c2
        pop  cx
        mov  dh, 6
        mov  dl, PRV_COL
        call set_cursor
        xor  ax, ax
        mov  al, byte ptr [level]
        call print_num

        ; Lines row 9
        mov  dh, 9
        mov  dl, PRV_COL
        call set_cursor
        push cx
        mov  cx, 6
rds_c3:
        mov  al, CH_SP
        mov  bl, ATTR_SCORE
        call put_char_adv
        loop rds_c3
        pop  cx
        mov  dh, 9
        mov  dl, PRV_COL
        call set_cursor
        mov  ax, word ptr [total_lines]
        call print_num
        ret

; ==========================================================================
; PROCEDURE  redraw_next
; Draw next piece in preview area.
; ==========================================================================
redraw_next:
        ; Clear 4 rows of preview
        push cx
        mov  dh, PRV_ROW
        mov  cx, 4
rdn_clr:
        push cx
        mov  dl, PRV_COL
        call set_cursor
        push cx
        mov  cx, 10
rdn_clr2:
        mov  al, CH_SP
        mov  bl, 07h
        call put_char_adv
        loop rdn_clr2
        pop  cx
        inc  dh
        pop  cx
        loop rdn_clr
        pop  cx

        ; Draw next piece (rotation 0)
        xor  ax, ax
        mov  al, byte ptr [next_piece]
        mov  cl, 32
        mul  cl
        mov  si, ax
        add  si, offset piece_data

        xor  bx, bx
        mov  bl, byte ptr [next_piece]
        inc  bx
        mov  dl, byte ptr [piece_attr + bx]

        push cx
        mov  cx, 4
rdn_cell:
        push cx
        ; row
        xor  ax, ax
        mov  al, byte ptr [si]
        add  al, PRV_ROW
        mov  dh, al
        ; col
        xor  ax, ax
        mov  al, byte ptr [si+1]
        shl  al, 1
        add  al, PRV_COL
        push dx
        mov  bh, al
        mov  dl, bh
        call set_cursor
        pop  dx
        mov  al, CH_BLOCK
        mov  bl, dl
        call put_char_adv
        mov  al, CH_BLOCK
        call put_char_adv
        add  si, 2
        pop  cx
        loop rdn_cell
        pop  cx
        ret

; ==========================================================================
; PROCEDURE  show_game_over
; ==========================================================================
show_game_over:
        mov  dh, 11
        mov  dl, 30
        call set_cursor
        mov  si, offset msg_gameover
        mov  bl, ATTR_OVER
        call print_str

        mov  dh, 13
        mov  dl, 29
        call set_cursor
        mov  si, offset msg_restart
        mov  bl, ATTR_TEXT
        call print_str
        ret

; ==========================================================================
; PROCEDURE  wait_over
; ==========================================================================
wait_over:
wo_lp:
        mov  ah, 00h
        int  16h
        cmp  ah, 1Ch            ; ENTER
        je   wo_ok
        cmp  ah, SCAN_ESC
        jne  wo_lp
        mov  ah, 01h
        mov  cx, 0607h
        int  10h
        mov  ax, 4C00h
        int  21h
wo_ok:
        ret

; ==========================================================================
; PROCEDURE  do_tick_delay
; ==========================================================================
do_tick_delay:
        push cx
        mov  cx, TICK_DELAY
dtd_lp:
        nop
        loop dtd_lp
        pop  cx
        ret

; ==========================================================================
; PROCEDURE  print_num
; Print unsigned word AX at current cursor, colour ATTR_SCORE.
; ==========================================================================
print_num:
        push bx
        push cx
        push dx
        mov  bx, 10
        xor  cx, cx
        cmp  ax, 0
        jne  pn_div
        mov  al, '0'
        mov  bl, ATTR_SCORE
        call put_char_adv
        jmp  pn_exit
pn_div:
        cmp  ax, 0
        je   pn_prn
        xor  dx, dx
        div  bx
        push dx
        inc  cx
        jmp  pn_div
pn_prn:
        pop  dx
        add  dl, '0'
        mov  al, dl
        mov  bl, ATTR_SCORE
        call put_char_adv
        loop pn_prn
pn_exit:
        pop  dx
        pop  cx
        pop  bx
        ret

; ==========================================================================
; PRIMITIVE  set_cursor
; ==========================================================================
set_cursor:
        push ax
        push bx
        mov  ah, 02h
        mov  bh, 0
        int  10h
        pop  bx
        pop  ax
        ret

; ==========================================================================
; PRIMITIVE  put_char
; ==========================================================================
put_char:
        push ax
        push bx
        push cx
        mov  ah, 09h
        mov  bh, 0
        mov  cx, 1
        int  10h
        pop  cx
        pop  bx
        pop  ax
        ret

; ==========================================================================
; PRIMITIVE  put_char_adv
; Write AL/BL then advance cursor right by 1.
; ==========================================================================
put_char_adv:
        push ax
        push bx
        push cx
        push dx
        mov  ah, 09h
        mov  bh, 0
        mov  cx, 1
        int  10h
        mov  ah, 03h
        mov  bh, 0
        int  10h
        inc  dl
        mov  ah, 02h
        mov  bh, 0
        int  10h
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        ret

; ==========================================================================
; PRIMITIVE  print_str
; ==========================================================================
print_str:
        push ax
        push si
pstr_lp:
        mov  al, [si]
        cmp  al, 0
        je   pstr_dn
        call put_char_adv
        inc  si
        jmp  pstr_lp
pstr_dn:
        pop  si
        pop  ax
        ret

; ==========================================================================
; END
; ==========================================================================
