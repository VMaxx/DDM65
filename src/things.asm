; ===========================================================================
;  THINGS - the monsters and items in the 3D view
; ===========================================================================
; What is shown: the nearest monster straight ahead, and the nearest one and
; the nearest items to the left, straight ahead and to the right, up to 3
; squares away. Each gets a slot; then the slots are drawn into the hidden view, far to near.
; zbuf has the height of the wall in each column of the view (cast.asm), so a column of a
; picture is left out where the wall is nearer. As in C:
;   for (c = 0; c < width; c++)
;       if (zbuf[x + c] <= height of a wall at the thing's distance)
;           draw the picture's column, but not its zeros;
; The pictures come from tools\build_art.py and build_m65.py.

NSLOT   = 15                    ; 0-2 monsters: ahead, left, right. 3-5 items:
                                ; left, ahead, right, 6-8 the second of a pile;
                                ; at a chest 6-14 are up to 3 items before it

draw_things
        jsr clear_slots
        sta monvis
        jsr find_monsters
        jsr find_items
draw_slots
        lda #3                  ; far to near
        sta th_d
_d      ldy #NSLOT-1
_s      ldx s_ord,y
        lda s_d,x
        cmp th_d
        bne +
        sty th_s
        jsr draw_slot
        ldy th_s
+       dey
        bpl _s
        dec th_d
        bpl _d
        rts
; at the same distance, front to back: monsters, items, chests
s_ord   .byte 0, 1, 2, 12, 13, 14, 9, 10, 11, 6, 7, 8, 3, 4, 5

clear_slots                     ; (A = $ff)
        lda #$ff
        ldx #NSLOT-1
-       sta s_d,x               ; empty
        stz s_dy,x
        dex
        bpl -
        rts

; ---------------------------------------------------------------------------
find_monsters
        lda #1
        sta th_col              ; straight ahead
        jsr mon_column
        bcc _sides
        stx monvis
        lda th_d
        cmp #1                  ; attacking: its attack picture, and a lunge,
        bne _sides              ; 3 lines nearer the party
        lda atk_t
        beq _sides
        cpx atk_m
        bne _sides
        inc s_pic
        lda #3
        sta s_dy
_sides  stz th_col
        jsr mon_column
        lda #2
        sta th_col
        ; (runs on)

; the nearest monster in column th_col, 1-3 ahead: C=1, X = monster, th_d
mon_column
        lda p_x
        sta tx
        lda p_y
        sta ty
        lda th_col              ; one to the left or right
        cmp #1
        beq _go
        bcs _right
        lda tx
        sec
        sbc rx
        sta tx
        lda ty
        sec
        sbc ry
        sta ty
        bra _go
_right  lda tx                  ; (C = 1 here)
        clc
        adc rx
        sta tx
        lda ty
        clc
        adc ry
        sta ty
_go     stz th_d
_d      inc th_d
        lda th_d
        cmp #4
        bcs _none
        cmp light
        beq +
        bcs _none               ; beyond the light
+       lda tx
        clc
        adc fx
        sta tx
        lda ty
        clc
        adc fy
        sta ty
        lda th_col
        cmp #1
        bne +
        ldx th_d                ; straight ahead a wall ends it
        lda vgcenter,x
        tax
        lda vg,x
        and #$0f
        tax
        lda solidtab,x
        bne _none
+       jsr mon_at
        bcc _d
        stx th_i
        jsr th_place
        jsr th_seen             ; all behind a wall: look further
        bcc _d
        ldy th_col
        ldx mon_slot,y
        lda th_d
        sta s_d,x
        lda th_x
        sta s_x,x
        phx
        ldx th_i
        lda m_flash,x
        plx
        sta s_fl,x
        ldy th_i
        lda m_type,y            ; picture: type * 4 + 0 near, 2, 3
        dec a
        asl a
        asl a
        ldy th_d
        clc
        adc mon_view,y
        sta s_pic,x
        ldx th_i
        sec
        rts
_none   clc
        rts
mon_slot .byte 1, 0, 2
mon_view .byte 0, 0, 2, 3
vgcenter .byte 5, 16, 27, 38

; th_x = the middle of a thing th_d ahead in column th_col
th_place
        lda th_col
        asl a
        asl a
        ora th_d
        tay
        lda th_mid,y
        sta th_x
        rts
th_mid  .byte 96, 32, 64, 75
        .byte 96, 96, 96, 96
        .byte 96, 160, 128, 117
th_base .byte 113, 96, 80, 75   ; the floor there: 64 + 32 / distance
th_wall .byte 64, 32, 16, 10    ; half the height of a wall there

; C=1 if a thing at th_x, th_d can be seen (its middle or either side)
th_seen ldy th_d
        lda th_x
        sec
        sbc th_side,y
        tax
        lda th_wall,y
        cmp zbuf,x
        bcs _yes
        ldx th_x
        cmp zbuf,x
        bcs _yes
        txa
        adc th_side,y           ; (C = 0)
        tax
        lda th_wall,y
        cmp zbuf,x
_yes    rts
th_side .byte 10, 10, 6, 4

; ---------------------------------------------------------------------------
; the nearest item in each column, 0-3 ahead, and if there are more on its
; square one of them too, or with a chest up to 3. The chest itself always
; ends up in slots 3-5.
find_items
        lda #4
        sta ibest
        sta ibest+1
        sta ibest+2
        ldx #NOBJ-1
_obj    lda o_type,x
        beq _next0
        lda o_lvl,x
        cmp p_lvl
        beq +
_next0  jmp _next
+       lda o_x,x
        sec
        sbc p_x
        sta idx
        lda o_y,x
        sec
        sbc p_y
        sta idy
        ; rotate into (depth -> tmp0, lateral -> tmp1) for the facing
        lda p_dir
        beq _n
        cmp #1
        beq _e
        cmp #2
        beq _s
        lda #0                  ; west: d = -dx, i = -dy
        sec
        sbc idx
        sta tmp0
        lda #0
        sec
        sbc idy
        sta tmp1
        bra _rot
_n      lda #0                  ; north: d = -dy, i = dx
        sec
        sbc idy
        sta tmp0
        lda idx
        sta tmp1
        bra _rot
_e      lda idx                 ; east: d = dx, i = dy
        sta tmp0
        lda idy
        sta tmp1
        bra _rot
_s      lda idy                 ; south: d = dy, i = -dx
        sta tmp0
        lda #0
        sec
        sbc idx
        sta tmp1
_rot    lda tmp0
        cmp #4
        bcs _next               ; behind or too far
        cmp light               ; beyond the light?
        beq +
        bcs _next
+       lda tmp1
        inc a
        cmp #3
        bcs _next
        sta th_col
        tay
        lda tmp0
        bne +
        cpy #1                  ; beside the party: not in view
        bne _next
+       cmp ibest,y
        beq _pile
        bcs _next               ; already have a nearer one
        sta th_d
        stx th_i
        jsr th_place
        jsr th_seen
        ldx th_i
        bcc _next
        ldy th_col
        jsr pile_new
        bra _next
_pile   jsr pile_add
_next   dex
        cpx #$ff
        beq +
        jmp _obj
+
        ; (runs on)

; the pictures and places of what pile_new and pile_add have found
item_slots
        ldx #2                  ; the slots
_col    lda ibest,x
        cmp #4
        beq _nextc
        sta s_d+3,x
        stz s_fl+3,x
        tay                     ; size: 0 own square, 1-3
        lda s_pic+6,x
        beq _one
        lda s_pic+3,x
        jsr is_chest
        beq _chest
        lda ibest,x             ; two: a size smaller, side by side
        sta s_d+6,x
        stz s_fl+6,x
        lda s_x+3,x
        clc
        adc pile_dx,y
        sta s_x+6,x
        lda s_x+3,x
        sec
        sbc pile_dx,y
        sta s_x+3,x
        cpy #3
        beq +
        iny
+       lda s_pic+6,x
        jsr _pic
        sta s_pic+6,x
_one    lda s_pic+3,x
        jsr _pic
        sta s_pic+3,x
_nextc  dex
        bmi +
        jmp _col
+       rts

; a chest: it keeps its size and place, with the items in a heap before it
_chest  sty th_d
        stx th_col
        lda s_x+3,x
        sta th_x
        ldy #0                  ; place in the heap: 0 left, 1 right, 2 middle
        lda s_pic+9,x
        bne +
        ldy #3                  ; or 3: the only one
+       sty th_i
_heap   lda s_pic+6,x
        beq _done
        lda th_d
        sta s_d+6,x
        stz s_fl+6,x
        lda th_i
        asl a
        asl a
        ora th_d
        tay
        lda th_x
        clc
        adc heap_dx,y
        sta s_x+6,x
        lda heap_dy,y
        sta s_dy+6,x
        ldy th_d                ; a size smaller
        cpy #3
        beq +
        iny
+       lda s_pic+6,x
        jsr _pic
        sta s_pic+6,x
        inc th_i
        inx
        inx
        inx
        cpx #9
        bcc _heap
_done   ldx th_col
        ldy th_d
        bra _one
_pic    dec a                   ; item A, size Y -> its picture
        asl a
        asl a
        sty tmp0
        adc tmp0                ; (C = 0)
        adc #PIC_ITEM
        rts
pile_dx .byte 13, 7, 5, 5
heap_dx .char -13, -7, -4, -3   ; own square, 1-3 away
        .char 13, 7, 4, 3
        .char 0, 0, 0, 0
        .char 0, 0, 0, 0
heap_dy .byte 8, 5, 2, 2        ; this much nearer than the chest
        .byte 8, 5, 2, 2
        .byte 13, 8, 4, 3
        .byte 10, 6, 3, 2

is_chest                        ; Z = 1 if item A is a chest
        cmp #IT_CHEST
        beq +
        cmp #IT_OPENCH
+       rts

; ---------------------------------------------------------------------------
; item X is the first in column Y, th_d away with its middle at th_x
pile_new
        lda th_d
        sta ibest,y
        lda o_type,x
        sta s_pic+3,y           ; (the item, for now)
        lda #0
        sta s_pic+6,y
        sta s_pic+9,y
        sta s_pic+12,y
        lda th_x
        sta s_x+3,y
        rts
; one more in front, the others move up
pile_add
        lda s_pic+9,y
        sta s_pic+12,y
        lda s_pic+6,y
        sta s_pic+9,y
        lda o_type,x
        sta s_pic+6,y
        jsr is_chest
        bne +
        lda s_pic+3,y           ; a chest: change places with the first
        sta s_pic+6,y
        lda o_type,x
        sta s_pic+3,y
+       rts

; ---------------------------------------------------------------------------
; slot X into the view
draw_slot
        lda gl_p
        bmi +
        jmp gl_slot             ; on the way: scaled (glide.asm)
+
        lda s_fl,x
        sta th_fl
        lda s_x,x
        sta th_x
        lda s_dy,x
        sta th_v
        jsr boss_check          ; Y = picture, th_y the floor, th_lim (boss.asm)
        lda th_y                ; top edge
        sec
        sbc pic_t,y
        clc
        adc th_v
        sta th_v
        lda #128                ; not below the view
        sec
        sbc th_v
        beq _r
        bcc _r
        cmp pic_h,y
        bcc +
        lda pic_h,y
+       sta th_n
        stz th_xh               ; left edge
        lda pic_x,y
        bpl +
        dec th_xh
+       clc
        adc th_x
        sta th_x
        lda th_xh
        adc #0
        sta th_xh
        lda pic_w,y
        sta th_c
        lda pic_h,y
        sta th_k
        lda pic_lo,y
        sta th_p
        lda pic_hi,y
        sta th_p+1
        lda pic_bank,y
        sta th_p+2
        stz cl_slo
        lda #1
        sta cl_shi
        lda th_n
        sta cl_n
        inc cl_tr               ; without the zeros
_col    lda th_xh
        bne _next               ; left or right of the view
        ldx th_x
        cpx #192
        bcs _next
        lda th_lim
        cmp zbuf,x
        bcc _next               ; the wall is nearer
        lda th_v
        jsr col_at
        lda th_fl
        bne _flash
        lda th_p
        sta cl_s
        lda th_p+1
        sta cl_s+1
        lda th_p+2
        sta cl_sb
        lda #$80
        sta cl_sm
_draw   lda #<cl
        jsr dma
_next   lda th_p                ; the picture's next column
        clc
        adc th_k
        sta th_p
        bcc +
        inc th_p+1
+       inc th_x
        bne +
        inc th_xh
+       dec th_c
        bne _col
        dec cl_tr
_r      rts
_flash  ldx th_n                ; just hit: in white
        jsr flash_col
        bra _draw

; X lines of the picture's column at th_p in white: the source for cl
flash_col
        lda th_p
        sta gq
        lda th_p+1
        sta gq+1
        lda th_p+2
        sta gq+2
        lda #$08
        sta gq+3
        stx tmp0
        ldy #0
-       tya
        taz
        lda [gq],z
        tax
        lda flashcol,x
        sta flbuf,y
        iny
        cpy tmp0
        bne -
        ldz #0
        lda #<flbuf
        sta cl_s
        lda #>flbuf
        sta cl_s+1
        stz cl_sb
        stz cl_sm
        rts
