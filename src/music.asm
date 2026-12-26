; ===========================================================================
;  MUSIC - plays the songs on the four SIDs, from the frame interrupt
; ===========================================================================
; 12 voices; tools\build_music.py makes the songs and explains their format. They are
; read straight from attic RAM. While one is on it has the SIDs, and the simple sound effects wait.

MUS_DEAD  = 0                   ; song numbers
MUS_WIN   = 1
MUS_TITLE = 2
MUS_VOL = $0f                   ; the music's volume
MU_VOICES = 12

music_start                     ; A = song
        sei
        pha
        jsr music_quiet
        plx
        lda song_lo,x
        sta mus_ptr
        lda song_hi,x
        sta mus_ptr+1
        lda song_bank,x
        sta mus_ptr+2
        lda #$08
        sta mus_ptr+3
        jsr mus_get
        sta mus_loop
        ldx #0                  ; the voices' setup
-       ldy mu_reg,x
        jsr mus_get
        sta mu_wave,x
        jsr mus_get
        sta $d405,y
        jsr mus_get
        sta $d406,y
        jsr mus_get
        sta mu_pl,x
        jsr mus_get
        sta mu_ph,x
        inx
        cpx #MU_VOICES
        bne -
        ldx #2                  ; a loop comes back to here
-       lda mus_ptr,x
        sta mus_top,x
        dex
        bpl -
        stz mus_wait
        stz mus_sweep
        lda #1
        sta mus_dir
        sta mf_on
        cli
        rts

mus_get lda [mus_ptr],z         ; the next byte. Keeps X and Y
        inc mus_ptr
        bne +
        inc mus_ptr+1
        bne +
        inc mus_ptr+2
+       cmp #0
        rts

music_quiet
        ldx #$18
        lda #0
        sta sfx_timer
-       sta $d400,x
        sta $d420,x
        sta $d440,x
        sta $d460,x
        dex
        bpl -
        lda #MUS_VOL
        sta $d418
        sta $d438
        sta $d458
        sta $d478
        rts

music_stop                      ; silence, back to sound-effect setup
        php
        sei
        jsr music_quiet
        stz mf_on
        jsr sid_init
        plp
        rts

music_update                    ; called from the interrupt, 50 times a second
        lda mf_on
        bne +
        rts
+       jsr mu_pulse
        lda mus_wait
        beq _next
        dec mus_wait
        beq _next
        rts
_next   jsr mus_get
        cmp #$ff
        beq _end
        cmp #$80
        bcc _event
        and #$7f                ; wait
        sta mus_wait
        rts
_end    lda mus_loop
        beq _over
        ldx #2
-       lda mus_top,x
        sta mus_ptr,x
        dex
        bpl -
        bra _next
_over   ldx #MU_VOICES-1        ; all notes off
-       jsr mu_off
        dex
        bpl -
        stz mf_on
        rts
_event  pha
        and #$0f
        tax
        pla
        cmp #$10
        bcc _on
        cmp #$20
        bcs _sr
        jsr mu_off
        bra _next
_sr     jsr mus_get             ; how loud
        ldy mu_reg,x
        sta $d406,y
        bra _next
_on     jsr mu_off              ; (gate off: the envelope starts again)
        jsr mus_get
        phx
        tax
        lda mf_flo,x
        sta $d400,y
        lda mf_fhi,x
        sta $d401,y
        plx
        lda mu_wave,x
        ora #1
        sta $d404,y
        bra _next

mu_off  ldy mu_reg,x            ; voice X, Y = its registers
        lda mu_wave,x
        sta $d404,y
        rts

mu_pulse                        ; the pulse widths move slowly to and fro, by up to 256
        lda mus_sweep
        clc
        adc mus_dir
        sta mus_sweep
        beq _turn
        cmp #$7f
        bne +
_turn   lda mus_dir
        eor #$fe                ; 1 <-> $ff
        sta mus_dir
+       ldx #MU_VOICES-1
-       lda mu_wave,x
        and #$40
        beq +
        ldy mu_reg,x
        lda mus_sweep
        asl a
        clc
        adc mu_pl,x
        sta $d402,y
        lda mu_ph,x
        adc #0
        sta $d403,y
+       dex
        bpl -
        rts

mu_reg  .byte $00, $07, $0e, $20, $27, $2e, $40, $47, $4e, $60, $67, $6e
mu_wave .fill MU_VOICES, 0
mu_pl   .fill MU_VOICES, 0
mu_ph   .fill MU_VOICES, 0
mus_top .fill 3, 0
mus_loop .byte 0
mus_wait .byte 0
mus_sweep .byte 0
mus_dir .byte 0
