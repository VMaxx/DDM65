; ===========================================================================
;  BOSS - a monster of 96 x 96 up close
; ===========================================================================
; It is drawn as if it stood 2/3 of a square away: half as big again as other
; monsters, and lower down. 2 and 3 squares away it is an ordinary picture of
; 48 or 36 lines.

boss_wall .byte 64, 48, 24, 16  ; half the height of a wall as far off as it looks
boss_y  .byte 0, 112, 88, 80    ; and where the floor is there

; slot X: Y = its picture, th_y the line of the floor, th_lim half the height of a wall
; that would hide it
boss_check
        ldy th_d
        lda th_base,y
        sta th_y
        lda th_wall,y
        sta th_lim
        lda gl_p                ; on the way: glide.asm knows
        bmi +
        lda g_y
        sta th_y
        lda g_lim
        sta th_lim
+       lda s_pic,x
        .if PIC_BOSS < 255
        cmp #PIC_BOSS
        bcc _no
        cmp #PIC_BOSS + 4
        bcs _no
        pha
        lda gl_p
        bpl _way
        lda boss_y,y
        sta th_y
        lda boss_wall,y
        bra _lim
_way    lda g_y                 ; half as much again below the middle
        sec
        sbc #64
        lsr a
        adc g_y
        sta th_y
        lda g_lim
        lsr a
        adc g_lim
        cmp #65
        bcc _lim
        lda #64
_lim    sta th_lim
        pla
        cmp #PIC_BOSS + 1       ; attacking: three pictures, one after the other
        bne _no
        ldy atk_t
        cpy #BOSS_T * 2 / 3 + 1
        bcs _no
        lda #PIC_BOSS2
        cpy #BOSS_T / 3 + 1
        bcs _no
        inc a
        .endif
_no     tay
boss_level                      ; (its pictures are always in memory)
        rts

; A = how long the monster atk_m shows its attack
BOSS_T  = 24
boss_time
        ldy atk_m
        lda m_type,y
        cmp #PIC_BOSS / 4 + 1
        beq +
        lda #16
        rts
+       lda #BOSS_T
        rts

; after dec atk_t: C=1 when the boss's next attack picture is due. Keeps Z.
boss_step
        php
        ldy atk_m
        lda m_type,y
        cmp #PIC_BOSS / 4 + 1
        bne _no
        lda atk_t
        cmp #BOSS_T * 2 / 3
        beq _yes
        cmp #BOSS_T / 3
        beq _yes
_no     plp
        clc
        rts
_yes    plp
        sec
        rts

; monster curmon, of type tmp6, has just died. If it was the boss it drops what
; its level's 'boss_drops' says: that has been in the level all along, hidden
; like the things in a closed chest (on "level" p_lvl+$80), so there is always
; room for it
boss_dead
        lda tmp6
        cmp #PIC_BOSS / 4 + 1
        bne _r
        lda rd_on
        bne _r
        ldx #0
-       lda o_type,x
        cmp #BOSS_DROP
        bne +
        lda o_lvl,x
        eor #$80
        cmp p_lvl
        beq _drop
+       inx
        cpx #NOBJ
        bne -
_r      rts
_drop   sta o_lvl,x
        ldy curmon
        lda m_x,y
        sta o_x,x
        lda m_y,y
        sta o_y,x
        lda #1
        sta redraw
        lda tmp6
        pha
        lda #7
        sta msgcolor
        jsr mb_clear
        lda #<s_drops
        ldy #>s_drops
        jsr mb_str
        lda #BOSS_DROP
        jsr mb_itemname
        jsr msg_push
        pla
        sta tmp6
        rts
s_drops .null "IT DROPS THE "

