; ===========================================================================
;  INTRO - the splash picture with the title music, then the credits
; ===========================================================================
; The loader (boot.asm) has put the picture on the screen, with a line of text in it.

CREDITS = 200                   ; the credits stay at least this long, in 1/50 s
SPL_ROW = 8                     ; (as in boot.asm)

intro   lda #MUS_TITLE
        jsr music_start
        #poke32 $40000 + SCRC + SPL_ROW * 80 + 28
        ldx #0
-       lda s_press,x           ; in the place of LOADING...
        beq +
        sta [gq],z
        inz
        lda #0
        sta [gq],z
        inz
        inx
        bne -
+       ldz #0
-       jsr waitkey
        cmp #$20
        bne -
        sei
        lda #$0b                ; dark while the picture goes
        sta $d011
        jsr video_init
        lda #0
        sta pal_new
        jsr cast_pal
        jsr full_on
        stz intro_on
        cli
        lda #<page_credits
        sta ptr0
        lda #>page_credits
        sta ptr0+1
        jsr draw_page
        lda frame
        sta lastframe
-       lda frame               ; until the page is there
        cmp lastframe
        beq -
        lda #$1b
        sta $d011
        jsr kbflush
-       jsr getin               ; a key skips the wait
        bne +
        lda frame
        sec
        sbc lastframe
        cmp #CREDITS
        bcc -
+       jmp music_stop

s_press .null " PRESS SPACE "

page_credits
        .byte 5, 12, 7
        .null "DARKDELVE MEGA65"
        .byte 7, 7, 15
        .null "AN ORIGINAL DUNGEON CRAWL"
        .byte 8, 11, 15
        .null "FOR THE MEGA65"
        .byte 12, 17, 3
        .null "MUSIC"
        .byte 14, 6, 1
        .null format("%cOPENING 03%c AND %cOPENING 02%c", 34, 34, 34, 34)
        .byte 15, 10, 1
        .null "FROM FANTASY MUSICA"
        .byte 16, 12, 15
        .null "BY BEAU BUCKLEY"
        .byte 17, 9, 15
        .null "LICENSED CC BY-SA 4.0"
        .byte 18, 9, 12
        .null "ARRANGED FOR FOUR SIDS"
        .byte $ff
