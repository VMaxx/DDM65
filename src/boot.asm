; ===========================================================================
;  BOOT - the program on the disk that BASIC loads (AUTOBOOT.C65)
; ===========================================================================
; It checks for the attic RAM, takes over the machine, shows the splash picture and
; unpacks everything else to where it belongs. Then it starts the game.
; The disk holds one long packed stream (tools\make_d81.py), in parts:
;   4 bytes  the address, 28 bits; or $fe in the highest byte: show the picture; $ff: start
;   packed data:  $01-$7f  so many bytes follow     $80+n o o  n+3 bytes again, from o back
;                 $00      the end of the part
; It works from $c000, which the game leaves alone until it has started.
        .cpu "45gs02"
HOME    = $c000
BUF     = $ce00                 ; a sector
dk_ptr  = $20                   ; zero page
in      = $22
out     = $24                   ; 4 bytes
back    = $28                   ; 4 bytes
cnt     = $2c
sect    = $2d                   ; 2 bytes: the next one
SPL_ROW = 8                     ; (as in intro.asm)
SCREEN  = $4d800
COLOURS = $ff80000

        * = $2001
        .word (+), 10
        .null $fe, $02, "0:", $9e, format("%d", start) ; BANK 0: SYS start
+       .word 0

        .enc "none"
start   sei
        cld
        lda #0                  ; no KERNAL, no BASIC
        tax
        tay
        taz
        map
        eom
        tab                     ; zero page at 0, stack at $01xx: BASIC has its own
        see
        ldy #1
        tys
        ldx #$ff
        txs
        lda #$2f
        sta $00
        lda #$35                ; RAM and I/O
        sta $01
        lda #$47                ; the VIC-IV's registers
        sta $d02f
        lda #$53
        sta $d02f
        lda #65                 ; 40 MHz
        sta $00
        lda #$04                ; no ROM, the palette all in RAM
        sta $d030
        lda #$7f
        sta $dc0d
        sta $dd0d
        lda $dc0d
        lda $dd0d
        lda #0
        sta $d01a
        lda #<body
        sta in
        lda #>body
        sta in+1
        lda #<HOME
        sta dk_ptr
        lda #>HOME
        sta dk_ptr+1
        ldx #>(body_len + 255)
        ldy #0
-       lda (in),y
        sta (dk_ptr),y
        iny
        bne -
        inc in+1
        inc dk_ptr+1
        dex
        bne -
        jmp HOME

body    .logical HOME
        lda #0
        sta $d020
        sta $d021
        sta $d015
        lda #$0b                ; dark until the picture is there. 25 lines, 3 down: this also sets
        sta $d011               ; where the picture and its border are
        lda #$80                ; the old registers set the new ones: a plain
        tsb $d05d               ; screen of 40 columns and 25 lines
        lda #$40
        sta $d031
        lda #$c8
        sta $d016
        lda #$14
        sta $d018
        lda $d012               ; (they do it on the next line)
-       cmp $d012
        beq -
        lda $d012
-       cmp $d012
        beq -
        lda #$80                ; from here on they do not
        trb $d05d
        lda #$45                ; character numbers are words, those from 256 on in full colour; fast
        sta $d054
        lda #80                 ; bytes a row
        sta $d058
        lda #0
        sta $d059
        lda #40                 ; characters a row
        sta $d05e
        lda #<SCREEN
        sta $d060
        lda #>SCREEN
        sta $d061
        lda #`SCREEN
        sta $d062
        lda #0
        sta $d063
        sta $d064               ; colours from the start of the colour RAM
        sta $d065
        sta $d068               ; the text characters at $4e000
        lda #$e0
        sta $d069
        lda #$04
        sta $d06a
        lda #$ff                ; one of the four palettes for everything
        sta $d070
        lda #0                  ; is there attic RAM?
        sta out
        sta out+1
        sta out+2
        lda #$08
        sta out+3
        lda #$a5
        jsr test
        bne noram
        lda #$5a
        jsr test
        bne noram
        jsr dk_open
        lda #0
        sta sect
        sta sect+1
        jsr seek
        jsr fill
_part   ldx #0
-       jsr get
        sta out,x
        inx
        cpx #4
        bne -
        cmp #$ff
        beq _start
        cmp #$fe
        bne +
        jsr picture
        bra _part
+       jsr unpack
        bra _part
_start  jsr dk_close
        jmp GAME_START

noram   lda #2                  ; no attic RAM: a red screen
        sta $d020
        sta $d021
        lda #$1b
        sta $d011
        bra *

test    ldz #0
        sta [out],z
        cmp [out],z
        rts

get     lda (in),z              ; the stream's next byte. Keeps X and Y
        inc in
        bne +
        inc in+1
        pha
        lda in+1
        cmp #>(BUF + 512)
        bne _r
        jsr fill
_r      pla
+       rts

fill    phx                     ; the next sector
        phy
        lda #<BUF
        sta in
        sta dk_ptr
        lda #>BUF
        sta in+1
        sta dk_ptr+1
        lda sect
        cmp #<DIR_FIRST
        bne +
        lda sect+1
        cmp #>DIR_FIRST
        bne +
        lda #<DIR_NEXT          ; not the directory, nor this program
        sta sect
        lda #>DIR_NEXT
        sta sect+1
        jsr seek
+       jsr dk_read
        bcs _bad
        inc sect
        bne +
        inc sect+1
+       ldz #0
        ply
        plx
        rts
_bad    inc $d020               ; a read error: it blinks
        bra _bad
seek    lda sect
        ldx sect+1
        jmp dk_seek

unpack  jsr get
        cmp #0
        beq _done
        bmi _again
        sta cnt
-       jsr get
        sta [out],z
        jsr next
        dec cnt
        bne -
        bra unpack
_done   rts
_again  and #$7f
        clc
        adc #3
        sta cnt
        jsr get                 ; back = out - offset
        sta back
        jsr get
        sta back+1
        sec
        lda out
        sbc back
        sta back
        lda out+1
        sbc back+1
        sta back+1
        lda out+2
        sbc #0
        sta back+2
        lda out+3
        sta back+3
-       lda [back],z
        sta [out],z
        jsr next
        inc back
        bne +
        inc back+1
        bne +
        inc back+2
+       dec cnt
        bne -
        bra unpack
next    inc out
        bne _r
        inc out+1
        bne _r
        inc out+2
_r      rts

; the splash picture is there: 1000 characters, and LOADING... over them
picture lda #<SCREEN
        sta out
        lda #>SCREEN
        sta out+1
        lda #`SCREEN
        sta out+2
        lda #0
        sta out+3
        lda #<COLOURS
        sta back
        lda #>COLOURS
        sta back+1
        lda #`COLOURS
        sta back+2
        lda #COLOURS >> 24
        sta back+3
        lda #0
        sta sp_n
        lda #>$1400
        sta sp_n+1
_c      lda sp_n
        sta [out],z
        lda #0
        sta [back],z
        inc out
        inc back
        lda sp_n+1
        sta [out],z
        lda #1                  ; (white)
        sta [back],z
        inc back
        bne +
        inc back+1
+       inc out
        bne +
        inc out+1
+       inc sp_n
        bne +
        inc sp_n+1
+       lda sp_n
        cmp #<($1400 + 1000)
        bne _c
        lda sp_n+1
        cmp #>($1400 + 1000)
        bne _c
        lda #<(SCREEN + SPL_ROW * 80 + 30)
        sta out
        lda #>(SCREEN + SPL_ROW * 80 + 30)
        sta out+1
        ldx #0
-       lda text,x
        sta [out],z
        inc out
        lda #0
        sta [out],z
        inc out
        inx
        cpx #10
        bne -
        lda #$1b
        sta $d011
        rts
sp_n    .word 0
        .enc "scr"
        .cdef "..", 46
        .cdef "AZ", 1
text    .text "LOADING..."
        .enc "none"
        .include "f011.asm"
        .cerror * > BUF, "the loader is too long"
        .endlogical
body_len = * - body
