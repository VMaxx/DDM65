; ===========================================================================
;  MEGA65: memory map and hardware registers
; ===========================================================================
; The game code still draws as it did on the C64: into a character screen, a
; colour screen and copies of the VIC and SID registers. Here these are
; ordinary RAM, and m65.asm shows them.
;
; Bank 0, all of it RAM and always visible (but I/O at $d000):
;   $0400-$06ff  scratch (main.asm)
;   $0700-$07ff  the VIC and SID register copies
;   $0800-$9eff  the program, its tables, then buffers and the game state
;   $a000-$bfff  screens, the level map
;   $c000-$cfff  test builds: the key script
;   $e000-$fff0  the rays of the 3D view; a saved game on its way to and from the disk
; Bank 4, for the VIC-IV:
;   $40000, $46000  the view, 24 x 16 characters of 64 bytes, twice: one is
;                shown while the other is drawn
;   $4c000       the auto-map's 16 characters
;   $4c800, $4d000, $4d800  screens of 40 x 25 words: the game with the first view and with the
;                second; a page of text (or the splash picture)
;   $4e000       the text characters, 1 bit a pixel
; Bank 5: the splash picture, then the recorded sound that is playing
; Attic RAM, megabytes:
;   $80 pictures, textures, palettes, levels, songs (tools\build_m65.py)
;   $81 recorded sounds
;   $82 the big textures, stretched (tex_init); from $80000 on what glide_init works from
;   $83-$87 the places the glide passes, two banks each (glide.asm)

SCREEN  = $a000                 ; game screen (only text rows 17-24 are shown)
SCREEN2 = $a400                 ; full-screen text pages (title, inventory, ...)
COLRAM  = $a800                 ; text colours of both
MMTILE  = $ae00                 ; auto-map: 16x16 tiles
MMCOL   = $af00                 ; and their colours
map     = $bc00                 ; the current level, page aligned
KEYS    = $c000
RAYBUF  = $e000
SAVEBUF = $e000

; low memory
VIC     = $0700                 ; copy of $d000-$d02e
SID     = $0740                 ; copy of $d400-$d418

; bank 4
VW_SIZE = $6000
CH_VIEW = $1000                 ; character numbers: address / 64
CH_SET  = VW_SIZE / 64
CH_MAP  = $1300
CH_SPLASH = $1400
SCRA    = $c800
SCRB    = $d000
SCRC    = $d800
CHARS   = $e000

; attic RAM, megabyte $80 (as in tools\build_m65.py)
AT_ALT  = $00000                ; floors with a pit, a plate, ... 64 bytes a column, $3000 each
AT_BG   = $10000                ; the empty view, in the screen's order
AT_PAL  = $16000                ; 768 bytes each
AT_MIP  = $20000                ; small textures: 32 bytes a column, $1000 each
AT_TEX0 = $30000                ; big ones: 64 bytes a column, $2000 each
                                ; megabyte $82: 256 bytes a column, $8000 each

; sectors of the disk (tools\make_d81.py)
SAVE_SEC = 1580
UNLOCK_SEC = 1579

; zero page
FL_FL    = $e0                  ; fl_read: from (fl_bank, FL_FL) in attic RAM
FL_RAM   = $e2                  ; to here
dk_ptr   = $e4
gptr     = $e6
gq       = $08                  ; 4 bytes: a 32-bit address
tk_ptr   = $e8                  ; test builds: the key script
; the interrupt's
mus_ptr  = $0c                  ; 4 bytes
ip0      = $ea
ip1      = $ec
irow     = $ee
