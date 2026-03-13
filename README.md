# 🎮 8086 Tetris — EMU8086 Edition

> Complete Tetris game in 8086 Assembly Language for EMU8086.
> All 7 tetrominoes, rotation with wall-kick, line clearing, scoring, levels, and next-piece preview.

---

## 📁 Project Structure

```
8086-tetris/
├── src/
│   └── tetris.asm       ← Full game source (1300+ lines)
├── docs/
│   └── architecture.md  ← Design and algorithm docs
├── assets/
└── README.md
```

---

## 🎮 Controls

| Key | Action |
|---|---|
| `←` Left | Move piece left |
| `→` Right | Move piece right |
| `↓` Down | Soft drop (+1 point/row) |
| `↑` Up | Rotate clockwise |
| `Space` | Hard drop (+2 points/row) |
| `ESC` | Quit |
| `ENTER` | Restart after game over |

---

## 🏗 Features

- All 7 tetrominoes: I O T S Z J L
- 4 rotations per piece with wall-kick
- 10×20 board (standard Tetris dimensions)
- Line clearing with downward shift
- Scoring: 40 / 100 / 300 / 1200 points for 1 / 2 / 3 / 4 lines × level
- Level increases every 10 lines (1→15)
- Speed increases with level
- Next-piece preview panel
- Hard drop and soft drop
- Coloured pieces using BIOS text attributes

---

## 🛠 How to Run in EMU8086

1. Open **EMU8086**
2. `File → Open` → select `src/tetris.asm`
3. Click **Emulate** (F5) to assemble
4. Click **Run** (F9) in the emulator window
5. Click inside the virtual screen to focus keyboard
6. Press any arrow key to start playing

**Speed tuning:** Change `TICK_DELAY equ 8000h` — larger = slower, smaller = faster.

---

## 🔬 BIOS Interrupts Used

```
INT 10h AH=00h  Set video mode 3 (80×25 colour text)
INT 10h AH=01h  Hide cursor
INT 10h AH=02h  Position cursor before every draw
INT 10h AH=03h  Read cursor (used to advance after write)
INT 10h AH=09h  Write character + colour attribute
INT 16h AH=00h  Blocking key read (game over screen)
INT 16h AH=01h  Non-blocking key peek (game loop)
INT 21h AH=4Ch  Exit to DOS
```
