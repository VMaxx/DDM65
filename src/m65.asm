; ===========================================================================
;  M65 - start-up, the frame interrupt, DMA, screen, sound, input
; ===========================================================================
; The picture is 320x200 characters of the VIC-IV, whose numbers are words: below 256 it is text, 1
; bit a pixel; the others have a byte a pixel (FCM). Colours 0-15 are the C64's.
;
; A new view is drawn out of sight; the interrupt then points the VIC-IV at the
; screen that shows it.
;
; Z is 0 except for a moment in the code here: the game's stz (on the 45GS02: store Z)
; and lda (zp) (lda (zp),z) count on it.

poke32  .macro                  ; gq = a 28-bit address
        lda #<(\1)
        sta gq
        lda #>(\1)
        sta gq+1
        lda #`(\1)
        sta gq+2
        lda #(\1) >> 24
        sta gq+3
        .endmacro

start
        .cpu "45gs02"
        sei
        cld
        ldx #$ff
        txs
        ldz #0
        ldx #0                  ; clear the scratch pages and register copies
        txa
-       sta $0400,x
        sta $0500,x
        sta $0600,x
        sta $0700,x
        inx
        bne -
        ldx #2                  ; and the zero page
-       sta $00,x
        inx
        bne -
        lda #<low_end           ; and all that is behind the program
        sta gptr
        lda #>low_end
        sta gptr+1
        ldy #0
        tya
-       sta (gptr),y
        iny
        bne -
        inc gptr+1
        ldx gptr+1
        cpx #$9f
        bne -
        lda #>$a000             ; and the screens
        sta gptr+1
        lda #<$a000
        sta gptr
        ldx #32
        tya
-       sta (gptr),y
        iny
        bne -
        inc gptr+1
        dex
        bne -
        lda #$ff
        sta pal_now
        jsr kb_init
        jsr sid_init
        jsr tv_init
        jsr tex_init
        jsr glide_init          ; (glide.asm)
        lda #$5a
        sta rngA
        lda #$c3
        sta rngB
        lda #1
        sta fullscreen
        sta intro_on            ; the splash picture is still up
        lda #<irq
        sta $fffe
        lda #>irq
        sta $ffff
        lda #<nmi
        sta $fffa
        lda #>nmi
        sta $fffb
        lda #251                ; every frame below the picture
        sta $d012
        lda $d011
        and #$7f
        sta $d011
        lda #1
        sta $d01a
        sta $d019
        cli
        .if TEST
        lda #$0f                ; the key script
        sta fl_bank
        stz FL_FL
        stz FL_FL+1
        stz FL_RAM
        lda #>KEYS
        sta FL_RAM+1
        sta tk_ptr+1
        stz fl_cnt
        lda #4
        sta fl_cnt+1
        jsr fl_read
        .endif
        jsr rd_check
        jsr intro
        jmp title
nmi     rti

; ---------------------------------------------------------------------------
; the DMA controller. dma starts the job list at DL page, low byte A. The lists are in one page.
; Keeps X and Y
dma     php                     ; (the interrupt uses it too)
        sei
        stz $d702
        stz $d704
        pha
        lda #>dma_lists
        sta $d701
        pla
        sta $d705
        plp
        rts

; copy or fill, main program: dl. The step is the target's, for screens of words 2
        .align 128
dma_lists
dl      .byte $0b, $80
dl_sm   .byte 0                 ; megabytes
        .byte $81
dl_dm   .byte 0, $85
dl_st   .byte 1, 0
dl_cmd  .byte 0                 ; 0 copy, 3 fill (with the low byte of the source)
dl_n    .word 0
dl_s    .word 0
dl_sb   .byte 0
dl_d    .word 0
dl_db   .byte 0, 0, 0, 0
; the same for the interrupt
il      .byte $0b, $80
il_sm   .byte 0
        .byte $81
il_dm   .byte 0, $85
il_st   .byte 1, 0
il_cmd  .byte 0
il_n    .word 0
il_s    .word 0
il_sb   .byte 0
il_d    .word 0
il_db   .byte 0, 0, 0, 0
; a column of the view: every 8th byte. With cl_tr = 7 the zeros are left out
cl      .byte $0b, $80
cl_sm   .byte $80, $81, 0, $82
cl_slo  .byte 0, $83            ; texels from line to line, * 256
cl_shi  .byte 1, $85
cl_st   .byte 8, $86, 0
cl_tr   .byte 6, 0
cl_cmd  .byte 0
cl_n    .word 0
cl_s    .word 0
cl_sb   .byte 0
cl_d    .word 0
cl_db   .byte 4, 0, 0, 0
        .cerror (>dma_lists) != (>*), "the DMA lists must be in one page"

; X = column of the view, A = line: cl_d. Keeps X
col_at  sta ca_t
        asl a
        asl a
        asl a
        sta cl_d
        txa
        and #7
        ora cl_d
        sta cl_d
        lda ca_t
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        sta ca_t
        txa
        lsr a
        and #$7c
        ora ca_t
        clc
        adc backpg
        sta cl_d+1
        rts
ca_t    .byte 0
backpg  .byte 0                 ; page of the view to draw in, 0 or VW_SIZE / 256

; ---------------------------------------------------------------------------
fl_bank .byte 0
fl_cnt  .word 0

fl_read ldx #1                  ; (dl_s to dl_d, from attic RAM)
-       lda FL_FL,x
        sta dl_s,x
        lda FL_RAM,x
        sta dl_d,x
        lda fl_cnt,x
        sta dl_n,x
        dex
        bpl -
        lda fl_bank
        sta dl_sb
        stz dl_db
        stz dl_cmd
        lda #$80
        sta dl_sm
        stz dl_dm
        lda #1
        sta dl_st
        lda #<dl
        jsr dma
        ldy #0
        rts

; the rays to where the view wants them: a saved game may have been there
rays_in stz gl_rays
        lda #<RAY_SRC
        sta FL_FL
        lda #>RAY_SRC
        sta FL_FL+1
        lda #`RAY_SRC
        sta fl_bank
        stz FL_RAM
        lda #>RAYBUF
        sta FL_RAM+1
        stz fl_cnt
        lda #RAY_PAGES
        sta fl_cnt+1
        jmp fl_read

; stretch the big textures' columns from 64 to 256 bytes, so that the DMA controller, which always
; starts on a whole byte, can start on a quarter of a texel
tex_init
        stz tx_c
        stz tx_c+1
_col    lda tx_c+1              ; source: column * 64
        sta gptr+1
        lda tx_c
        sta gptr
        lda #0
        ldx #6
-       asl gptr
        rol gptr+1
        rol a
        dex
        bne -
        clc
        adc #`AT_TEX0
        sta _sb
        lda gptr
        sta _s
        lda gptr+1
        sta _s+1
        lda tx_c                ; target: column * 256
        sta _d+1
        lda tx_c+1
        sta _db
        php
        sei
        stz $d702
        stz $d704
        lda #>_l
        sta $d701
        lda #<_l
        sta $d705
        plp
        inc tx_c
        bne _col
        inc tx_c+1
        lda tx_c+1
        cmp #8                  ; 16 textures of 128 columns
        bne _col
        rts
_l      .byte $0b, $80, $80, $81, $82, $82
        .byte $40, $83, 0, 0    ; a quarter of a texel a byte
        .byte 0
        .word 256
_s      .word AT_TEX0 & $ffff
_sb     .byte 0
_d      .word 0
_db     .byte 0, 0, 0, 0
tx_c    .word 0

; ---------------------------------------------------------------------------
; 50 or 60 frames a second: only at 50 are there raster lines past 263
ntsc    .byte 0                 ; 1: 60 frames a second
ntscc   .byte 6
tv_init stz ntsc
-       lda $d011               ; from the top of the picture to the end
        bmi -
-       lda $d011
        bpl -
        ldx #0
-       lda $d012
        cmp #20
        bcc +
        ldx #1                  ; line 256 + 20
+       lda $d011
        bmi -
        txa
        eor #1
        sta ntsc
        rts

; ---------------------------------------------------------------------------
; the frame interrupt, below the picture
irq     pha
        phx
        phy
        phz
        ldz #0
        lda #1
        sta $d019
        jsr show                ; the picture
        lda ntsc                ; the game runs at 50 ticks a second
        beq +
        dec ntscc
        bne +
        lda #6
        sta ntscc
        bra ++
+       inc frame
        jsr sfx_update
        jsr smp_update
        jsr music_update
+       lda lc_on               ; level change screen
        beq +
        jsr lc_anim
+       jsr sid_play
        jsr kb_scan
        plz
        ply
        plx
        pla
        rti

show    lda intro_on            ; the splash picture is up
        bne _r
        lda VIC+$20             ; border flash
        and #15
        sta $d020
        lda fullscreen
        beq _game
        lda #1
        sta textmode
        ldx #<SCREEN2           ; a page of text
        ldy #>SCREEN2
        lda #<1000
        sta il_n
        lda #>1000
        sta il_n+1
        lda #<SCRC
        sta il_d
        lda #>SCRC
        jsr put_text
        ldx #<COLRAM
        ldy #>COLRAM
        jsr put_colours
        lda #>SCRC
        sta $d061
_r      rts
_game   lda gflip               ; a new view is ready: show it
        beq _same
        jsr cast_pal
        lda backpg
        ldx #>SCRA
        cmp #0
        beq +
        ldx #>SCRB
+       stx front
        eor #>VW_SIZE           ; now draw in the other one
        sta backpg
        stz gflip
_same   lda textmode            ; coming from a page of text: the map's colours are gone
        ora mmflip
        beq +
        jsr show_map
        stz textmode
        stz mmflip
+       lda #<320               ; the text: rows 17-24, on both screens
        sta il_n
        lda #>320
        sta il_n+1
        lda #<(SCRA + 17 * 80)
        sta il_d
        lda #>(SCRA + 17 * 80)
        ldx #<(SCREEN + 17 * 40)
        ldy #>(SCREEN + 17 * 40)
        jsr put_text
        lda #>(SCRB + 17 * 80)
        jsr put_more
        ldx #<(COLRAM + 17 * 40)
        ldy #>(COLRAM + 17 * 40)
        lda #<(17 * 80 + 1)
        sta il_d
        lda #>(17 * 80 + 1)
        jsr put_cram
        lda front
        sta $d061
        rts

; il_n characters from YX to the screen at A, il_d in bank 4
put_text
        stx il_s
        sty il_s+1
put_more
        sta il_d+1
        stz il_dm
        lda #4
        sta il_db
        bra put_go
; il_n colours from YX to the start of the colour RAM
put_colours
        lda #1
        sta il_d
        lda #0
put_cram
        sta il_d+1
        stx il_s
        sty il_s+1
        lda #$ff
        sta il_dm
        lda #$08
        sta il_db
put_go  stz il_sm
        stz il_sb
        lda #2
        sta il_st
        lda #<il
        jmp dma

; the auto-map: rows 0-15, columns 24-39, on both screens
show_map
        lda #16
        sta il_n
        stz il_n+1
        ldx #0
_row    stx irow
        lda r80_lo,x
        clc
        adc #48
        sta il_d
        sta ip0
        lda r80_hi,x
        adc #0
        sta ip0+1
        clc
        adc #>SCRA
        pha
        txa
        asl a
        asl a
        asl a
        asl a
        tax
        ldy #>MMTILE
        pla
        jsr put_text
        lda ip0+1
        clc
        adc #>SCRB
        jsr put_more
        inc il_d
        ldx il_s
        ldy #>MMCOL
        lda ip0+1
        jsr put_cram
        ldx irow
        inx
        cpx #16
        bne _row
        rts
r80_lo  .byte <(range(25) * 80)
r80_hi  .byte >(range(25) * 80)
        .cerror (<SCRA) != 0 || (<SCRB) != 0 || (<MMTILE) != 0 || (<MMCOL) != 0

gflip   .byte 0                 ; 1: a new view waits for the interrupt
mmflip  .byte 0                 ; 1: and a new auto-map
front   .byte >SCRA             ; the screen with the finished view
textmode .byte 1                ; 1: a page of text is up
intro_on .byte 0                ; 1: the splash picture
mm_dirty .byte 0

; the three screens and the colour RAM, once the splash picture is gone
video_init
        #poke32 $4c800          ; spaces everywhere
        ldx #>($4e000 - $4c800)
_p      ldz #0
-       lda #32
        sta [gq],z
        inz
        lda #0
        sta [gq],z
        inz
        bne -
        inc gq+1
        dex
        bne _p
        lda #$f8                ; no attributes in the colour RAM, $ff80000
        sta gq+2
        lda #$0f
        sta gq+3
        stz gq+1
        ldx #8
        lda #0
-       sta [gq],z
        inz
        bne -
        inc gq+1
        dex
        bne -
        lda #3                  ; both views black
        sta dl_cmd
        lda #1
        sta dl_st
        stz dl_dm
        stz dl_s
        stz dl_d
        stz dl_d+1
        stz dl_n
        lda #>(VW_SIZE * 2)
        sta dl_n+1
        lda #4
        sta dl_db
        lda #<dl
        jsr dma
        #poke32 $40000 + SCRA
        lda #<CH_VIEW
        ldx #>CH_VIEW
        jsr _view
        #poke32 $40000 + SCRB
        lda #<(CH_VIEW + CH_SET)
        ldx #>(CH_VIEW + CH_SET)
_view   sta ip0                 ; characters XA on, down the columns
        stx ip0+1
        ldy #0
_row    ldz #0
        lda ip0
        sta gptr
        lda ip0+1
        sta gptr+1
-       lda gptr
        sta [gq],z
        inz
        lda gptr+1
        sta [gq],z
        inz
        lda gptr
        clc
        adc #16
        sta gptr
        bcc +
        inc gptr+1
+       cpz #48
        bne -
-       inz                     ; the auto-map's: only the low byte changes
        lda #>CH_MAP
        sta [gq],z
        inz
        cpz #80
        bne -
        lda gq
        clc
        adc #80
        sta gq
        bcc +
        inc gq+1
+       inc ip0
        iny
        cpy #16
        bne _row
        ldz #0
        lda #$ff
        sta pal_now
        rts
        .cerror (<CH_MAP) != 0

; the rest of a new picture: the interrupt shows it, all at once
gfx_commit
        lda mm_dirty
        beq +
        stz mm_dirty
        lda #1
        sta mmflip
+       .if TEST
        jsr tm_show
        .endif
        lda #1
        sta gflip
        rts

        .if TEST
; test builds: how long drawing took, in tenths of a millisecond (hex), at the right of line 24
tm_start
        lda #0
        sta $dd0e
        sta $dd0f
        lda #<98
        sta $dd04
        lda #>98
        sta $dd05
        lda #$ff
        sta $dd06
        sta $dd07
        lda #$51                ; B counts what A counts out
        sta $dd0f
        lda #$11
        sta $dd0e
        rts
tm_show lda #0
        sta $dd0e
        lda $dd07
        eor #$ff
        ldx #0
        jsr _hex
        lda $dd06
        eor #$ff
_hex    pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr _put
        pla
        and #15
_put    ora #48
        cmp #58
        bcc +
        sbc #57
+       sta SCREEN + 24 * 40 + 36,x
        lda #11
        sta COLRAM + 24 * 40 + 36,x
        inx
        rts
        .endif

; ---------------------------------------------------------------------------
; sound: the game's register copies go to one SID on each side, except while a song plays
sid_trig .byte 0                ; not 0: a new note, even if the gate never closed
sid_play
        lda mf_on
        bne _r
        lda sid_trig
        beq +
        lda #0
        sta sid_trig
        lda SID+$04
        and #$fe
        sta $d404
        sta $d444
+       ldx #0
-       lda SID,x
        cpx #4
        beq +
        sta $d400,x
        sta $d440,x
+       inx
        cpx #$19
        bne -
        lda SID+$04
        sta $d404
        sta $d444
_r      rts

; The recorded sounds: copied whole into bank 5, from where the audio DMA plays them by itself.
SND_VOL = $60                   ; 0-$ff, the volume of the recordings
FADE_LEN = 80                   ; ticks a dying monster's attack sound may last,
FADE_AT = 64                    ; and how many are left when it starts to fade
smp_on  .byte 0                 ; 1: one is playing
smp_t   .word 0                 ; ticks left
smp_after .byte 0               ; effect + 1 to play after this one
smp_fade .byte 0                ; 1: it fades out

; X = effect: C=1 if it has a recording, which starts. Interrupts are off. Keeps X
smp_play
        lda smp_len,x
        bne smp_set
        clc
        rts
smp_set stz $d720
        stz $d740
        lda smp_page,x
        sta il_s+1
        lda smp_bk,x
        sta il_sb
        lda smp_len,x
        sta il_n+1
        stz il_n
        stz il_s
        stz il_d
        stz il_d+1
        lda #5
        sta il_db
        lda #$81
        sta il_sm
        stz il_dm
        lda #1
        sta il_st
        lda #<il
        jsr dma
        ldy #0
        cpx #SFX_DEATH
        bcc +
        iny
+       jsr smp_rate
        lda #0                  ; from $50000 to $50000 + length, on channels 0 (left)
        .for ch in $00, $20     ; and 2 (right)
        sta $d721+ch
        sta $d722+ch
        sta $d72a+ch
        sta $d72b+ch
        sta $d727+ch
        .next
        lda #5
        .for ch in $00, $20
        sta $d723+ch
        sta $d72c+ch
        .next
        lda smp_len,x
        sta $d728
        sta $d748
        lda #SND_VOL
        jsr smp_volume
        lda #$80
        sta $d711
        lda #$82                ; on, 8 bits. ($20 would be for samples that are not signed)
        sta $d720
        sta $d740
        lda smp_flo,x
        sta smp_t
        lda smp_fhi,x
        sta smp_t+1
        stz smp_after
        stz smp_fade
        lda #1
        sta smp_on
        sec
        rts
smp_rate
        lda snd_rlo,y
        sta $d724
        sta $d744
        lda snd_rhi,y
        sta $d725
        sta $d745
        lda #0
        sta $d726
        sta $d746
        rts
smp_volume
        sta $d729               ; left, right
        sta $d749
        rts

; the recording that has just started is a dying monster's attack
smp_dying
        ldy #2
        jsr smp_rate
        lda #FADE_LEN
        sta smp_t
        stz smp_t+1
        lda #1
        sta smp_fade
        rts

; X = effect: C=1 if it will be played after the present one. Keeps X.
smp_queue
        lda smp_on
        beq _no
        lda smp_len,x
        beq _no
        txa
        inc a
        sta smp_after
        sec
        rts
_no     clc
        rts

smp_stop
        lda #0
        sta $d720
        sta $d740
        sta smp_on
        sta smp_after
        rts

; 50 times a second, from the interrupt
smp_update
        lda smp_on
        beq _r
        lda smp_t
        bne +
        dec smp_t+1
+       dec smp_t
        lda smp_t
        ora smp_t+1
        beq _end
        lda smp_fade
        beq _r
        lda smp_t
        cmp #FADE_AT
        bcs _r
        lsr a                   ; * 1.5: from $60 down
        clc
        adc smp_t
        jmp smp_volume
_r      rts
_end    ldx smp_after
        beq smp_stop
        dex
        jmp smp_set

; ---------------------------------------------------------------------------
; the keyboard, once a frame. The keys typed wait in kbuf.
kb_init lda #$ff
        sta $dc02
        lda #0
        sta $dc03
        sta $dc0e
        sta $dc0f
        rts

KB_DELAY = 22                   ; frames before a held key repeats
KB_RATE = 5                     ; and from then on
KBUF    = 8
kb_scan ldx #7
        lda #$7f
_row    sta $dc00
        pha
        ldy #20                 ; (the lines need a moment at 40 MHz)
-       dey
        bne -
-       lda $dc01
        cmp $dc01
        bne -
        eor #$ff
        sta kb_now,x
        pla
        sec
        ror a
        dex
        bpl _row
        lda #$ff
        sta $dc00
        lda $dc00               ; joystick in port 2
        eor #$ff
        and #$1f
        sta kb_joy
        lda kb_now+1            ; the shift keys
        and #$80
        sta kb_shift
        lda kb_now+6
        and #$10
        ora kb_shift
        sta kb_shift
        lda kb_now+1
        and #$7f
        sta kb_now+1
        lda kb_now+6
        and #$ef
        sta kb_now+6
        ldx #7                  ; a key that was not down the last time
_new    lda kb_old,x
        eor #$ff
        and kb_now,x
        bne _found
        dex
        bpl _new
        lda kb_key              ; the last one, still held?
        beq _save
        lsr a
        lsr a
        lsr a
        tax
        lda kb_key
        and #7
        tay
        lda kb_now,x
        and kb_bit,y
        beq _up
        dec kb_t
        bne _save
        lda #KB_RATE
        sta kb_t
        lda kb_key
        jsr _put
        bra _save
_up     lda #0
        sta kb_key
        bra _save
_found  ldy #0
-       lsr a
        bcs +
        iny
        bra -
+       sty kb_t
        txa
        asl a
        asl a
        asl a
        ora kb_t
        sta kb_key              ; (key 0, DEL, does not repeat)
        ldy #KB_DELAY
        sty kb_t
        jsr _put
_save   ldx #7
-       lda kb_now,x
        sta kb_old,x
        dex
        bpl -
        rts
_put    tax
        lda kb_tab,x
        beq _r
        ldy kb_shift
        beq +
        cmp #$11                ; with shift only the cursor keys differ
        beq _shift
        cmp #$1d
        bne +
_shift  ora #$80
+       ldx kb_n
        cpx #KBUF
        bcs _r
        sta kbuf,x
        inc kb_n
_r      rts
kb_bit  .byte 1, 2, 4, 8, 16, 32, 64, 128
kb_now  .fill 8, 0
kb_old  .fill 8, $ff
kb_shift .byte 0
kb_joy  .byte 0
kb_key  .byte 0
kb_t    .byte 0
kb_n    .byte 0
kbuf    .fill KBUF, 0
kb_tab  .byte $14, $0d, $1d, $88, $85, $86, $87, $11
        .byte $33, $57, $41, $34, $5a, $53, $45, 0
        .byte $35, $52, $44, $36, $43, $46, $54, $58
        .byte $37, $59, $47, $38, $42, $48, $55, $56
        .byte $39, $49, $4a, $30, $4d, $4b, $4f, $4e
        .byte $2b, $50, $4c, $2d, $2e, $3a, $40, $2c
        .byte 0, $2a, $3b, $13, 0, $3d, $5e, $2f
        .byte $31, $5f, 0, $32, $20, 0, $51, 3

GETIN                           ; A = key or 0 (Z set when none)
        .if TEST
        jmp test_key
        .else
        lda kb_n
        beq +
        phx
        sei
        lda kbuf
        pha
        ldx #0
-       lda kbuf+1,x
        sta kbuf,x
        inx
        cpx #KBUF-1
        bne -
        dec kb_n
        cli
        pla
        plx
        cmp #0
+       rts
        .endif

kbflush lda #0                  ; forget the keys typed so far
        sta kb_n
        sta keyq_n
        rts

; the joystick as the X16's controller. 1 = pressed:
;   A, jmove   bit 0 right, 1 left, 2 down, 3 up (4 R, 5 L)
;   jbtn       bit 7 B (use), ...
joyread phx
        ldx #0
        stx jbtn
        lda kb_joy              ; fire right left down up
        and #$10
        beq +
        lda #$80
        sta jbtn
+       lda kb_joy              ; up, down, left, right are bits 0-3 here
        and #15
        tax
        lda joybits,x
        sta jmove
        plx
        lda jmove
        rts
joybits .byte 0, 8, 4, 12, 2, 10, 6, 14, 1, 9, 5, 13, 3, 11, 7, 15
jmove   .byte 0
jbtn    .byte 0
jpad    .byte 0

        .if TEST
; test builds play the key script at KEYS: (frames to wait, key) pairs. Key $ff ends the
; emulator (with -testing), which then saves its picture (tools\test.py)
test_key
        phx
        phy
        lda frame
        sec
        sbc tk_last
        cmp (tk_ptr),z
        bcc _no
        lda frame
        sta tk_last
        jsr _more
        ply
        plx
        cmp #$f0
        bcs +
        cmp #0
        rts
_no     ply
        plx
        lda #0
        rts
+       cmp #$ff
        beq _end
        cmp #$f3
        bcs _hold
        ldx #$ff                ; $f0: the party is dead, $f1: it has won,
        txs
        cmp #$f1                ; $f2: go to level, x, y, facing, torch; $f3 + n: glides stay at picture n
        bcc _dead
        beq _won
        jsr _more
        pha
        jsr stash_level
        pla
        sta p_lvl
        jsr _more
        sta p_x
        jsr _more
        sta p_y
        jsr _more
        sta p_dir
        jsr _more
        sta p_light
        cli
        jmp start_game
_hold   sbc #$f3
        sta gl_hold
        lda #0
        rts
_dead   jmp game_over
_won    jmp win_game
_more   ldy #1                  ; the next number (each has a filler before it)
        lda (tk_ptr),y
        pha
        lda tk_ptr
        clc
        adc #2
        sta tk_ptr
        bcc +
        inc tk_ptr+1
+       pla
        rts
_end    lda #$42
        sta $d6cf
        bra _end
tk_last .byte 0
        .endif
