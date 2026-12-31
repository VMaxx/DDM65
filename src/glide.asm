; ===========================================================================
;  GLIDE - the pictures on the way from square to square
; ===========================================================================
; A step or a quarter turn takes GL_N (12) ticks. Meanwhile the view is drawn from the places in
; between, one a tick. There are only 33 of them, so where their rays go and where things stand
; is worked out in advance (tools\build_glide.py). A step back is one forward, seen from the old square,
; with the places in reverse; the same with left and right. As in C:
;   gl_step() {                                     // before each new view
;       if (the party is one step or turn away from where it was && gliding is on)
;           note the kind of move and the time;
;       k = ticks since then + 1;
;       if (k < GL_N) place = first[move] +- k;      // too slow? then some are left out
;       else place = none;                          // the still picture
;   }
; cast.asm then draws the walls as always, but with that place's rays, floors and grid of squares.
; Monsters and items are scaled to their distance.

GL_FIRST = $83                  ; megabytes from here on: two banks a place
GL_DATA = $82                   ; and what glide_init makes them from
GL_WALLS = $bb000               ; (as in build_glide.py)
GL_TEX  = $80000

gl_off  .byte 0                 ; 1: no gliding (key P)
gl_on   .byte 0                 ; 1: on the way
gl_p    .byte $ff               ; the place, $ff: standing still
gl_t    .byte 0                 ; when the move began
gl_mv   .byte 0                 ; 0 forward, 1 right, 2 back, 3 left, 4 turn right, 5 turn left
gl_x    .byte 0                 ; where the last move went
gl_y    .byte 0
gl_d    .byte 0
gl_l    .byte $ff
gb_x    .byte 0                 ; the base square: the places are relative to it
gb_y    .byte 0
gb_d    .byte 0
gl_first .byte 0, GL_N - 1, 0, GL_N - 1, GL_N * 2 - 2, GL_N * 2 - 2
gl_new  .byte 1, 1, 0, 0, 0, 1  ; 1: the base is the new place, 0: the old one
gl_back .byte 0, 0, 1, 1, 0, 1  ; 1: the places in reverse
gl_rays .byte 1                 ; 1: RAYBUF does not have the still picture's rays
v_bank  .byte `AT_ALT           ; floors to draw with: with pits, ..., and in the next bank plain
v_mb    .byte $80
        .if TEST
gl_hold .byte 0                 ; n: every move stays at its picture n
        .endif

; gl_p = the place to draw the view from
gl_step lda p_lvl
        cmp gl_l
        bne _still
        lda fullscreen          ; (behind a full page)
        bne _still
        lda p_x
        cmp gl_x
        bne _new
        lda p_y
        cmp gl_y
        bne _new
        lda p_dir
        cmp gl_d
        beq _go
_new    lda gl_off
        bne _still
        jsr gl_which
        bcc _still
        lda #1
        sta gl_on
        lda frame
        sta gl_t
        jsr _here
_go     lda gl_on
        beq _still
        lda frame
        sec
        sbc gl_t
        .if TEST
        ldx gl_hold
        beq +
        txa
        dec a
+
        .endif
        cmp #GL_N - 1
        bcs _still
        ldx gl_mv
        ldy gl_back,x
        beq +
        eor #$ff                ; GL_N - 2 - A
        clc
        adc #GL_N - 1
+       clc
        adc gl_first,x
        sta gl_p
        tax
        and #7                  ; its floors
        asl a
        sta v_bank
        txa
        lsr a
        lsr a
        lsr a
        clc
        adc #GL_FIRST
        sta v_mb
        rts
_still  stz gl_on
        lda #$ff
        sta gl_p
        lda #`AT_ALT
        sta v_bank
        lda #$80
        sta v_mb
        lda gl_rays
        beq _here
        jsr rays_in
_here   lda p_x
        sta gl_x
        lda p_y
        sta gl_y
        lda p_dir
        sta gl_d
        lda p_lvl
        sta gl_l
        rts

; C = 1: the party has just made a step or a turn, gl_mv. gb_* = the base
gl_which
        lda p_x
        sec
        sbc gl_x
        sta tmp0
        lda p_y
        sec
        sbc gl_y
        sta tmp1
        lda p_dir
        sec
        sbc gl_d
        and #3
        beq _step
        ldx #4
        cmp #1
        beq +
        inx
        cmp #3
        bne _no
+       lda tmp0
        ora tmp1
        beq _yes
_no     clc
        rts
_step   ldx #3
-       lda dir_dx,x
        cmp tmp0
        bne +
        lda dir_dy,x
        cmp tmp1
        beq _is
+       dex
        bpl -
        bra _no
_is     txa
        sec
        sbc p_dir
        and #3
        tax
_yes    stx gl_mv
        lda gl_new,x
        beq _old
        lda p_x
        sta gb_x
        lda p_y
        sta gb_y
        lda p_dir
        sta gb_d
        sec
        rts
_old    lda gl_x
        sta gb_x
        lda gl_y
        sta gb_y
        lda gl_d
        sta gb_d
        sec
        rts

; ---------------------------------------------------------------------------
; the place's lists, for the picture being drawn
gl_sq   = VIEWBUF               ; how many squares its rays cross, the one it is in, the others
gl_far  = VIEWBUF + 64          ; how far away these are
gl_mo   = VIEWBUF + 128         ; where things can stand, 11 bytes each
g_near  = VIEWBUF + 512         ; items near the party
NNEAR   = 32

; its rays, and cgrid = what is on each square
gl_grid lda #1
        sta gl_rays
        lda v_mb
        sta dl_sm
        lda v_bank
        inc a
        sta dl_sb
        stz dl_s
        lda #$80
        sta dl_s+1
        stz dl_d
        lda #>RAYBUF
        sta dl_d+1
        stz dl_n
        lda #GL_RAYS
        sta dl_n+1
        jsr gl_dma
        ldx gl_p                ; the lists: behind LINES
        lda #GL_DATA
        sta dl_sm
        lda gli_lo,x
        sta dl_s
        lda gli_hi,x
        clc
        adc #3
        sta dl_s+1
        lda gli_bank,x
        sta dl_sb
        lda #<VIEWBUF
        sta dl_d
        lda #>VIEWBUF
        sta dl_d+1
        lda #>$180
        sta dl_n+1
        lda #<$180
        sta dl_n
        jsr gl_dma
        ldx #0
_sq     stx g_i
        lda gl_far,x            ; beyond the light?
        cmp light
        beq +
        lda #$ff
        bcs _put
+       lda gl_sq+2,x
        jsr _kind
_put    ldx g_i
        sta cgrid,x
        inx
        cpx gl_sq
        bne _sq
        lda gl_sq+1             ; the one the party is on: only its floor counts
        phx
        jsr _kind
        plx
        cmp #5
        bcc +
        lda #0
+       sta cgrid,x
        lda #$ff                ; the end of a ray
        sta cgrid+1,x
        rts
_kind   jsr gl_xy
        ldx tx
        ldy ty
        jsr cellat
        jmp cell_kind

; to bank 0, one byte after the other
gl_dma  stz dl_db
        stz dl_dm
        stz dl_cmd
        lda #1
        sta dl_st
        lda #<dl
        jmp dma

; tx, ty = square A: (ahead + 7) * 16 + right + 8 from the base
gl_xy   pha
        and #15
        sec
        sbc #8
        sta tmp0
        pla
        lsr a
        lsr a
        lsr a
        lsr a
        sec
        sbc #7
        tay                     ; north: x + right, y - ahead
        ldx gb_d
        lda tmp0
        cpx #1
        beq +
        cpx #3
        bne ++
+       tya                     ; east: x + ahead, y + right
        ldy tmp0
+       cpx #2                  ; south and west: the opposite
        bcc +
        neg a
+       clc
        adc gb_x
        sta tx
        tya
        cpx #0
        beq +
        cpx #3
        bne ++
+       neg a
+       clc
        adc gb_y
        sta ty
        rts

; ---------------------------------------------------------------------------
; monsters and items: gl_mo has the places far to near
gl_things
        ldy #0                  ; the items near the party
        ldx #NOBJ-1
_obj    lda o_type,x
        beq _next
        lda o_lvl,x
        cmp p_lvl
        bne _next
        lda o_x,x
        sec
        sbc gb_x
        clc
        adc #4
        cmp #9
        bcs _next
        lda o_y,x
        sec
        sbc gb_y
        clc
        adc #4
        cmp #9
        bcs _next
        txa
        sta g_near,y
        iny
        cpy #NNEAR
        beq +
_next   dex
        cpx #$ff
        bne _obj
+       sty g_nn
        ldx #0
_place  stx g_k
        lda gl_mo,x             ; square, distance, middle (2), floor, wall, picture size,
        cmp #$ff                ; its texels a dot (2), its dots a texel (2)
        beq _r
        ldy gl_mo+1,x
        cpy light
        beq +
        bcs _nextp
+       jsr gl_xy
        ldy #0
        ldx g_k
-       lda gl_mo+2,x
        sta g_x,y
        inx
        iny
        cpy #9
        bne -
        jsr clear_slots
        lda #4
        sta ibest
        sta ibest+1
        sta ibest+2
        ldy #0
_item   cpy g_nn
        beq _items
        ldx g_near,y
        lda o_x,x
        cmp tx
        bne _nexti
        lda o_y,x
        cmp ty
        bne _nexti
        phy
        ldy #1                  ; (the middle one of the still picture's columns)
        lda ibest,y
        cmp #4
        bne +
        lda g_size
        sta th_d
        lda #96
        sta th_x
        jsr pile_new
        bra ++
+       jsr pile_add
+       ply
_nexti  iny
        bra _item
_items  jsr mon_at
        bcc _nomon
        ldy g_size
        beq _nomon              ; (never on the party's own square)
        tya
        sta s_d
        lda #96
        sta s_x
        lda m_flash,x
        sta s_fl
        lda m_type,x
        dec a
        asl a
        asl a
        clc
        adc mon_view,y
        sta s_pic
        cpy #1                  ; attacking
        bne _nomon
        lda atk_t
        beq _nomon
        cpx atk_m
        bne _nomon
        inc s_pic
        lda #3
        sta s_dy
_nomon  lda ibest+1             ; (a chest and its heap)
        cmp #4
        beq +
        jsr item_slots
+       jsr draw_slots
_nextp  lda g_k
        clc
        adc #11
        tax
        bra _place
_r      rts

; slot X, on the way: as draw_slot, but scaled. It may stick out of the view on every side
gl_slot lda s_fl,x
        sta th_fl
        stx g_i
        jsr boss_check          ; Y = picture, th_y the floor, th_lim
        ldx g_i
        sty g_pic
        lda s_x,x               ; left edge
        sec
        sbc #96
        clc
        adc pic_x,y
        jsr gl_scale
        lda g_r
        clc
        adc g_x
        sta th_x
        lda g_r+1
        adc g_x+1
        sta th_xh
        ldy g_pic
        lda pic_h,y             ; lines and columns
        sta th_k
        jsr gl_mul
        lda g_r
        sta th_n
        lda pic_w,y
        jsr gl_mul
        lda g_r
        sta th_c
        beq _r
        ldx g_i                 ; top edge
        lda pic_t,y
        sec
        sbc s_dy,x
        jsr gl_mul
        stz g_skip
        lda th_y
        sec
        sbc g_r
        sta th_v
        bcs +
        eor #$ff                ; above the view: so many lines less
        inc a
        sta g_skip
        stz th_v
        lda th_n
        sec
        sbc g_skip
        beq _r
        bcc _r
        sta th_n
+       lda #128                ; not below the view
        sec
        sbc th_v
        beq _r
        bcc _r
        cmp th_n
        bcs +
        sta th_n
+       lda th_n
        bne +
_r      rts
+       sta cl_n
        lda g_skip              ; the first texel
        sta $d770
        lda g_step
        sta $d774
        lda g_step+1
        sta $d775
        lda $d779
        clc
        adc pic_lo,y
        sta th_p
        lda pic_hi,y
        adc #0
        sta th_p+1
        lda pic_bank,y
        sta th_p+2
        lda g_step
        sta cl_slo
        lda g_step+1
        sta cl_shi
        stz g_fr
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
_next   lda g_fr                ; on by so many of the picture's columns
        clc
        adc g_step
        sta g_fr
        lda g_step+1
        adc #0
        tax
        beq _same
-       lda th_p
        clc
        adc th_k
        sta th_p
        bcc +
        inc th_p+1
+       dex
        bne -
_same   inc th_x
        bne +
        inc th_xh
+       dec th_c
        bne _col
        dec cl_tr
        rts
_flash  ldx th_k                ; just hit: in white
        jsr flash_col
        bra _draw

; g_r = A * dots a texel. gl_scale: A has a sign. Keep X and Y
gl_scale
        bpl gl_mul
        neg a
        jsr gl_mul
        lda #0
        sec
        sbc g_r
        sta g_r
        lda #0
        sbc g_r+1
        sta g_r+1
        rts
gl_mul  sta $d770
        stz $d771
        stz $d772
        stz $d773
        lda g_scale
        sta $d774
        lda g_scale+1
        sta $d775
        stz $d776
        stz $d777
        lda $d779
        sta g_r
        lda $d77a
        sta g_r+1
        rts

g_x     .word 0                 ; from gl_mo: the middle of what stands there,
g_y     .byte 0                 ; line of the floor,
g_lim   .byte 0                 ; half the height of a wall,
g_size  .byte 0                 ; size of the pictures 0-3
g_step  .word 0                 ; and how to scale them: texels a dot * 256,
g_scale .word 0                 ; dots a texel * 256
g_i     .byte 0
g_k     .byte 0
g_nn    .byte 0
g_r     .word 0
g_fr    .byte 0
g_skip  .byte 0
g_pic   .byte 0

; ---------------------------------------------------------------------------
; When the game starts: fill each place's two banks. As in C:
;   for (p) rays[p] = mirror[p] == p ? unpacked : those of mirror[p] with left and right exchanged;
;   for (t = ceiling, floor, pit, plate, teleporters)
;       for (p) {
;           for (64 lines) for (192 columns) picture[column][line] = shade[t[v][u]], u += du, v += dv;
;           if (t == pit) draw the pits' walls in it;
;           copy it to the place's banks;
;       }
; The textures are in bank 1 meanwhile, and the picture behind them at $18000.
gi_par  = VIEWBUF               ; LINES: 11 numbers for each of 64 lines, first all of the first
gi_buf  = zbuf                  ; a line
gi_pt   = $30                   ; zero page: a ray,
gi_pr   = $32                   ; and the one before
gi_u    = $40
gi_v    = $41                   ; 2 bytes
gi_n    = $43

glide_init
        ldx #0
-       stx gl_p
        jsr gi_at
        jsr gi_rays
        ldx gl_p
        inx
        cpx #GL_PLACES
        bne -
        stz gi_t
_tex    jsr gi_tex
        ldx #0
-       stx gl_p
        jsr gi_at
        jsr gi_floor
        ldx gl_p
        inx
        cpx #GL_PLACES
        bne -
        inc gi_t
        lda gi_t
        cmp #6
        bne _tex
        lda #$ff
        sta gl_p
        rts
gi_t    .byte 0                 ; texture
gi_l    .byte 0                 ; line

; v_bank, v_mb = place X's
gi_at   txa
        and #7
        asl a
        sta v_bank
        txa
        lsr a
        lsr a
        lsr a
        clc
        adc #GL_FIRST
        sta v_mb
        rts

gi_rays ldy gl_mirror,x
        cpy gl_p
        bne _mirror
        lda glr_lo,x
        sta dl_s
        lda glr_hi,x
        sta dl_s+1
        lda glr_bank,x
        sta dl_sb
        lda #GL_DATA
        sta dl_sm
        stz dl_n                ; the 192 lengths, for now in gi_buf
        lda #192
        sta dl_n
        stz dl_n+1
        lda #<gi_buf
        sta dl_d
        lda #>gi_buf
        sta dl_d+1
        jsr gl_dma
        lda dl_s
        clc
        adc #192
        sta dl_s
        bcc +
        inc dl_s+1
+       lda #<(RAYBUF + 384)
        sta dl_d
        sta gi_pt
        lda #>(RAYBUF + 384)
        sta dl_d+1
        sta gi_pt+1
        stz dl_n
        lda #GL_RAYS            ; (that is more than enough)
        sta dl_n+1
        jsr gl_dma
        ldx #0
_ray    lda gi_pt
        sta RAYBUF,x
        lda gi_pt+1
        sta RAYBUF+192,x
        cpx #0
        beq +
        ldy #0                  ; add the ray before
-       lda (gi_pt),y
        clc
        adc (gi_pr),y
        sta (gi_pt),y
        iny
        tya
        cmp gi_buf,x
        bne -
+       lda gi_pt
        sta gi_pr
        clc
        adc gi_buf,x
        sta gi_pt
        lda gi_pt+1
        sta gi_pr+1
        adc #0
        sta gi_pt+1
        inx
        cpx #192
        bne _ray
        bra _out

_mirror phy                     ; fetch those of place Y
        tya
        tax
        jsr gi_at
        lda v_mb
        sta dl_sm
        lda v_bank
        inc a
        sta dl_sb
        stz dl_s
        lda #$80
        sta dl_s+1
        jsr _all
        jsr gl_dma
        plx
        ldx #0                  ; the columns the other way round
        ldy #191
-       lda RAYBUF,x
        pha
        lda RAYBUF,y
        sta RAYBUF,x
        pla
        sta RAYBUF,y
        lda RAYBUF+192,x
        pha
        lda RAYBUF+192,y
        sta RAYBUF+192,x
        pla
        sta RAYBUF+192,y
        inx
        dey
        cpx #96
        bne -
        lda #<(RAYBUF + 384)    ; and the textures' columns
        sta gi_pt
        lda #>(RAYBUF + 384)
        sta gi_pt+1
_flip   ldy #1
        lda (gi_pt),y
        cmp #NMIP + 1
        lda #31
        bcc +
        lda #63
+       iny
        eor (gi_pt),y
        sta (gi_pt),y
        lda gi_pt
        clc
        adc #3
        sta gi_pt
        bcc _flip
        inc gi_pt+1
        lda gi_pt+1
        cmp #>RAYBUF + GL_RAYS
        bcc _flip
        ldx gl_p
        jsr gi_at
_out    stz dl_sb               ; to the place's bank
        stz dl_sm
        stz dl_s
        lda #>RAYBUF
        sta dl_s+1
        jsr _all
        stz dl_d
        lda #$80
        sta dl_d+1
        lda v_bank
        inc a
        sta dl_db
        lda v_mb
        sta dl_dm
        stz dl_cmd
        lda #1
        sta dl_st
        lda #<dl
        jmp dma
_all    stz dl_n
        lda #GL_RAYS
        sta dl_n+1
        stz dl_d
        lda #>RAYBUF
        sta dl_d+1
        rts

; texture gi_t, 32K, to bank 1
gi_tex  lda #GL_DATA
        sta dl_sm
        lda gi_t
        lsr a
        clc
        adc #`GL_TEX
        sta dl_sb
        lda #0
        ror a
        sta dl_s+1
        stz dl_s
        stz dl_d
        stz dl_d+1
        stz dl_n
        lda #$80
        sta dl_n+1
        stz dl_dm
        stz dl_cmd
        lda #1
        sta dl_db
        sta dl_st
        lda #<dl
        jmp dma

; the texture as floor (or ceiling) of place gl_p
gi_floor
        ldx gl_p
        lda #GL_DATA
        sta dl_sm
        lda gli_lo,x
        sta dl_s
        lda gli_hi,x
        sta dl_s+1
        lda gli_bank,x
        sta dl_sb
        lda #<gi_par
        sta dl_d
        lda #>gi_par
        sta dl_d+1
        stz dl_n
        lda #3
        sta dl_n+1
        jsr gl_dma
        stz gq
        lda #1
        sta gq+2
        stz gq+3
        ldy #0
_line   sty gi_l
        lda gi_par,y            ; where it starts
        sta gi_u
        lda gi_par+64,y
        taz
        lda gi_par+128,y        ; the way to the next column
        sta _dul+1
        lda gi_par+192,y
        sta _duh+1
        lda gi_par+256,y
        sta gi_v
        lda gi_par+320,y
        sta gi_v+1
        lda gi_par+384,y
        sta _dvl+1
        lda gi_par+448,y
        sta _dvh+1
        lda gi_par+512,y        ; the texture's size
        sta _page+1
        lda gi_par+576,y
        sta _mask+1
        lda gi_par+640,y        ; shade
        asl a
        tax
        lda _shades,x
        sta _shade+1
        lda _shades+1,x
        sta _shade+2
        ldy #0
        lda _dvl+1              ; most lines stay in one row of the texture: that is quicker
        ora _dvh+1
        bne _first
        lda _shade+1
        sta _shade2+1
        lda _shade+2
        sta _shade2+2
        lda _dul+1
        sta _dul2+1
        lda _duh+1
        sta _duh2+1
        lda _mask+1
        and gi_v+1
        ora _page+1
        sta gq+1
-       lda [gq],z
        tax
_shade2 lda gl_shade,x
        sta gi_buf,y
        clc
        lda gi_u
_dul2   adc #0
        sta gi_u
        tza
_duh2   adc #0
        taz
        iny
        cpy #192
        bne -
        bra _drawn
_dot    clc
        lda gi_u
_dul    adc #0
        sta gi_u
        tza
_duh    adc #0
        taz
        clc
        lda gi_v
_dvl    adc #0
        sta gi_v
        lda gi_v+1
_dvh    adc #0
        sta gi_v+1
_first  lda gi_v+1
_mask   and #0
_page   ora #0
        sta gq+1
        lda [gq],z
        tax
_shade  lda gl_shade,x
        sta gi_buf,y
        iny
        cpy #192
        bne _dot
_drawn  ldz #0
        lda #<gi_buf            ; into the picture: 64 bytes a column
        sta dl_s
        lda #>gi_buf
        sta dl_s+1
        stz dl_sb
        stz dl_sm
        lda gi_t
        cmp #1
        lda gi_l
        bcs +
        eor #63                 ; the ceiling is upside down
+       sta dl_d
        lda #$80
        sta dl_d+1
        lda #1
        sta dl_db
        stz dl_dm
        lda #192
        sta dl_n
        stz dl_n+1
        lda #64
        sta dl_st
        stz dl_cmd
        lda #<dl
        jsr dma
        ldy gi_l
        iny
        cpy #64
        beq +
        jmp _line
+
        lda #1                  ; now to where it belongs
        sta dl_sb
        stz dl_sm
        stz dl_s
        lda #$80
        sta dl_s+1
        lda v_mb
        sta dl_dm
        lda gi_t
        cmp #2
        bcc _plain
        bne +
        jsr gi_pits
+       ldx gi_t                ; the floors with something on them: as it is
        lda alt_pg-2,x
        sta dl_d+1
        stz dl_d
        lda v_bank
        sta dl_db
        stz dl_n
        lda #>$3000
        sta dl_n+1
        lda #1
        sta dl_st
        lda #<dl
        jmp dma
_plain  lda v_bank              ; floor and ceiling: in the screen's order
        inc a
        sta dl_db
        lda #64
        sta dl_n
        stz dl_n+1
        lda #8
        sta dl_st
        ldx #0
_col    txa                     ; column X: (X / 8) * 1024 + (X & 7), the floor 64 lines on
        and #7
        sta dl_d
        txa
        lsr a
        and #$7c
        ldy gi_t
        beq +
        ora #>512
+       sta dl_d+1
        lda #<dl
        jsr dma
        lda dl_s
        clc
        adc #64
        sta dl_s
        bcc +
        inc dl_s+1
+       inx
        cpx #192
        bne _col
        rts

_shades .word range(7) * 64 + gl_shade

; the pits' walls over the picture: 6 bytes a column each (pits in build_glide.py)
gi_pits ldx gl_p
        lda dl_dm
        pha
        lda #GL_DATA
        sta dl_sm
        lda glp_lo,x
        sta dl_s
        lda glp_hi,x
        sta dl_s+1
        lda glp_bank,x
        sta dl_sb
        stz dl_d
        lda #>RAYBUF
        sta dl_d+1
        stz dl_n
        lda #$1f
        sta dl_n+1
        jsr gl_dma
        ldx #5                  ; what the source's end would take over: at a bank's border the
-       stz gi_e,x              ; rest is of no use, and never looked at
        dex
        bpl -
        lda gl_p
        tax
        eor gl_mirror,x
        sta gi_n                ; not 0: mirrored
        stz gi_pt
        lda #>RAYBUF
        sta gi_pt+1
        lda #1                  ; to bank 1, a byte a line
        sta cl_db
        sta cl_st
        lda #GL_DATA
        sta cl_sm
_wall   ldy #5
-       lda (gi_pt),y
        clc
        adc gi_e,y
        sta gi_e,y
        dey
        bpl -
        lda gi_e
        cmp #$ff
        beq _end
        lda gi_n
        beq +
        lda #191
        sec
        sbc gi_e
        bra ++
+       lda gi_e
+       stz cl_d                ; column * 64 + line
        lsr a
        ror cl_d
        lsr a
        ror cl_d
        ora #$80
        sta cl_d+1
        lda cl_d
        ora gi_e+1
        sta cl_d
        lda gi_e+2
        sta cl_n
        lda gi_n
        beq +
        lda #15
+       eor gi_e+3
        stz cl_s
        lsr a
        ror cl_s
        lsr a
        ror cl_s
        clc
        adc #>(GL_WALLS & $ffff)
        sta cl_s+1
        lda #`GL_WALLS
        sta cl_sb
        lda gi_e+4
        sta cl_slo
        lda gi_e+5
        sta cl_shi
        lda #<cl
        jsr dma
        lda gi_pt
        clc
        adc #6
        sta gi_pt
        bcc _wall
        inc gi_pt+1
        bra _wall
_end    lda #4                  ; as they were
        sta cl_db
        lda #8
        sta cl_st
        lda #1                  ; and dl for the picture again
        sta dl_sb
        stz dl_sm
        stz dl_s
        lda #$80
        sta dl_s+1
        pla
        sta dl_dm
        rts
gi_e    .fill 6, 0
        .cerror (<GL_WALLS) != 0
