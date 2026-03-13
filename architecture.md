# Architecture — 8086 Tetris

## 1. Board Representation

```
board  db BOARD_H * BOARD_W dup(0)   ; 20 * 10 = 200 bytes
```

- Flat byte array, row-major order
- `board[row * 10 + col]` = 0 (empty) or 1-7 (piece colour index)
- Index formula: `AX = row * 10 + col`

## 2. Piece Data

```
piece_data:  7 pieces × 4 rotations × 4 cells × 2 bytes = 224 bytes
```

Each cell stored as `(drow, dcol)` offset from a 4×4 bounding box top-left.

Offset into table: `piece * 32 + rotation * 8`

## 3. Screen Layout

```
Col 0-31  : Left margin (unused)
Col 32-51 : Board  (10 columns × 2 chars wide each = 20 chars)
Col 52    : Right border wall
Col 53-79 : Score panel, next piece, controls
```

Each board cell = **2 screen columns** so it appears square in 80×25 text mode.

## 4. Game Loop

```
new_game → draw_frame → run_game:
  loop:
    handle_key (non-blocking INT 16h AH=01h)
    decrement drop_timer
    if timer == 0:
        try_down
        if blocked: lock_piece → clear_lines → spawn_next
        reset drop_timer
    do_tick_delay
```

## 5. Collision Detection (check_valid)

Tests proposed (piece, rotation, row, col) via temp variables `tv_*`:

```
for each of 4 cells:
    actual_row = tv_row + cell_drow
    actual_col = tv_col + cell_dcol
    if row >= 20 OR col >= 10 OR board[row*10+col] != 0:
        return INVALID
return VALID
```

## 6. Rotation + Wall Kick

```
try_rotate:
  new_rot = (cur_rot + 1) mod 4
  try at same col           → commit if valid
  try col - 1               → commit if valid
  try col + 1               → commit if valid
  try col - 2               → commit if valid
  else: rotation blocked
```

## 7. Line Clearing

```
scan row bottom-to-top:
  if row full:
    count++
    shift all rows above down by 1
    clear row 0
    re-scan same row index (new content shifted in)
add score = score_table[count-1] * level
```

## 8. Speed System

```
drop_timer counts down each tick.
When it reaches 0: piece drops one row, timer resets.
Timer = max(3, 25 - (level-1)*2)
Level 1 = 25 ticks, Level 13+ = 3 ticks (max speed)
```

## 9. LFSR Random Number Generator

16-bit Galois LFSR, polynomial `x^16+x^14+x^13+x^11+1` (mask 0xB400):

```
shr  ax, 1
jnc  no_feedback
xor  ax, 0B400h
```

Result mapped to 0-6 via `mod 7` using `div` instruction.
Seed initialised from BIOS timer port `40h` for different sequences each game.
