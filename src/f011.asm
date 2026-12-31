; ===========================================================================
;  F011 - the C65's disk controller, without the KERNAL
; ===========================================================================
; Used by the loader (boot.asm) and by the game for the picture and saves. The
; disk is counted in sectors of 512 bytes: 20 a track (10 a side), 1600 in all.
;   dk_open              motor on, head to track 0
;   dk_seek  A/X = sector, to start from
;   dk_read  the next sector to (dk_ptr), C=1 if it failed
;   dk_write the next sector from (dk_ptr), C=1 if it failed
;   dk_close             motor off

FD_CTRL = $d080                 ; motor $20, LED $40, side 8, drive 0-7
FD_CMD  = $d081
FD_STATA = $d082                ; busy $80, DRQ $40, EQ $20, not found $10, CRC 8, protected 2, track 0 1
FD_STATB = $d083
FD_TRACK = $d084
FD_SECT = $d085                 ; 1-10
FD_SIDE = $d086
FD_DATA = $d087
FD_IN   = $18                   ; commands: head one track in, one track out (to 0), as in
FD_OUT  = $10                   ; the C65 specification. Xemu does not mind if they are swapped

dk_open lda #$60
        sta FD_CTRL
        lda #$20                ; let the motor reach its speed
        sta FD_CMD
        jsr dk_wait
        ldx #85
-       lda FD_STATA
        lsr a
        bcs +
        lda #FD_OUT
        sta FD_CMD
        jsr dk_wait
        dex
        bne -
+       lda #0
        sta dk_head
        rts

dk_close
        lda #0
        sta FD_CTRL
        rts

dk_wait lda FD_STATA
        bmi dk_wait
        rts

dk_seek ldy #0                  ; divide by 20: track
        sta dk_s
-       lda dk_s
        sec
        sbc #20
        pha
        txa
        sbc #0
        bcc +
        tax
        pla
        sta dk_s
        iny
        bra -
+       pla
        sty dk_t
        rts

dk_go                           ; head, side and sector for dk_t, dk_s
-       lda dk_head
        cmp dk_t
        beq +
        bcs _out
        inc dk_head
        lda #FD_IN
        bne _step
_out    dec dk_head
        lda #FD_OUT
_step   sta FD_CMD
        jsr dk_wait
        bra -
+       lda dk_t
        sta FD_TRACK
        lda dk_s
        ldx #0
        cmp #10
        bcc +
        sbc #10
        inx
+       inc a
        sta FD_SECT
        stx FD_SIDE
        lda dk_ctrl,x
        sta FD_CTRL
        inc dk_s                ; next time the next one
        lda dk_s
        cmp #20
        bne +
        lda #0
        sta dk_s
        inc dk_t
+       rts
dk_ctrl .byte $68, $60          ; the first side is the one with the bit set

dk_read jsr dk_go
        lda #$01                ; buffer pointers to the start
        sta FD_CMD
        lda #$40
        sta FD_CMD
        jsr dk_wait
        lda FD_STATA
        and #$18
        bne dk_err
        ldy #0
-       jsr dk_slow
        lda FD_DATA
        sta (dk_ptr),y
        iny
        bne -
        inc dk_ptr+1
-       jsr dk_slow
        lda FD_DATA
        sta (dk_ptr),y
        iny
        bne -
        inc dk_ptr+1
        clc
        rts
dk_err  sec
        rts
dk_slow jsr +                   ; F011 needs a moment to go to the next byte of its buffer:
+       rts                     ; without it a C65 gives many of them twice (at 40 MHz this is as slow as the ROM)

dk_write
        jsr dk_go
        lda #$01                ; buffer pointers to the start: they stay there, until
        sta FD_CMD              ; another command lets them go
        lda #0
        sta FD_CMD
        jsr dk_wait
        ldy #0
-       jsr dk_slow
        lda (dk_ptr),y
        sta FD_DATA
        iny
        bne -
        inc dk_ptr+1
-       jsr dk_slow
        lda (dk_ptr),y
        sta FD_DATA
        iny
        bne -
        inc dk_ptr+1
        lda #$80
        sta FD_CMD
        jsr dk_wait
        lda FD_STATA
        and #$1a
        bne dk_err
        clc
        rts

dk_t    .byte 0
dk_s    .byte 0
dk_head .byte 0
