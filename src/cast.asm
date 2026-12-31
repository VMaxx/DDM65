; ===========================================================================
;  CAST - the 3D view: textured walls, ray cast from the party's square
; ===========================================================================
; or from a place on the way to it (glide.asm: gl_p). As in C:
;   copy the empty view, floor and ceiling;
;   for (c = 0; c < 192; c++) {
;       for (r = ray[c]; !solid(grid[r->square]); r++)
;           if (grid[r->square]) remember(r);       // pit, plate, open door...
;       draw column r->x of the texture, stretched to r->height lines;
;       draw what was remembered, far to near;
;   }
; The DMA controller does the drawing: a job copies one column, stretching it on the way.
; The rays, textures and tables are made by tools\build_m65.py.

cgp     = $30                   ; the map, while filling the grid
cgs     = $32                   ; start of its row
rp      = $30                   ; the column's ray
ccol    = $40                   ; column
cq      = $43                   ; number of the wall's height
cx      = $44                   ; texture column
ctex    = $5b                   ; texture
cnsp    = $5c                   ; pits, plates, ... in front of the wall

cast_view
-       lda gflip               ; the last one is still waiting to be shown
        bne -
        lda lv_pal              ; its colours: by level and torchlight
        ora dark
        sta pal_new
        lda gl_p
        bmi +
        jsr gl_grid
        bra ++
+       jsr cast_grid
+       stz anim_on
        lda #<AT_BG             ; floor and ceiling
        sta dl_s
        lda #>AT_BG
        sta dl_s+1
        lda v_bank
        inc a
        sta dl_sb
        lda v_mb
        sta dl_sm
        stz dl_dm
        stz dl_cmd
        lda #1
        sta dl_st
        stz dl_n
        lda #>VW_SIZE
        sta dl_n+1
        stz dl_d
        lda backpg
        sta dl_d+1
        lda #4
        sta dl_db
        lda #<dl
        jsr dma
        stz ccol

_col    ldx ccol
        lda RAYBUF,x
        sta rp
        lda RAYBUF+192,x
        sta rp+1
        stz cnsp
        ldy #0
_walk   lda (rp),y              ; the next square on the ray
        tax
        lda cgrid,x
        bne _some
_pass   iny
        iny
        iny
        bra _walk
_some   bmi _hit
        cmp #5
        beq _open
        ldx cnsp                ; something to draw later
        sta sp_kind,x
        iny
        lda (rp),y              ; where its square starts
        phy
        tay
        lda q_half,y
        sta sp_near,x
        ply
        iny
        iny
        iny
        lda (rp),y              ; and where the next one does
        phy
        tay
        lda q_half,y
        sta sp_far,x
        ply
        dey
        inc cnsp
        bra _walk
_open   iny                     ; open door or gate: where its picture has no
        lda (rp),y              ; opening from top to bottom, it is a wall
        tax
        iny
        lda (rp),y
        cpx #NMIP + 1
        bcs +
        and #31
        tax
        lda open32,x
        bra _o
+       and #63
        tax
        lda open64,x
_o      beq _solid
        ldx cnsp                ; elsewhere: drawn later, over what is behind
        sta sp_kind,x           ; (5)
        lda (rp),y
        sta sp_far,x            ; its column and height
        dey
        lda (rp),y
        sta sp_near,x
        inc cnsp
        iny
        iny
        bra _walk
_solid  dey
        dey
        lda #$80 + OPEN_TEX
_hit    and #$7f
        sta ctex
        iny
        lda (rp),y
        sta cq
        iny
        lda (rp),y
        sta cx
        ldx cq
        lda q_half,x
        ldy ccol
        sta zbuf,y              ; for the monsters (things.asm)
        txa
        beq _over               ; nothing but darkness
        ldy ctex
        cpy #$7f
        bne +
        lda #3                  ; the end of the light: a black wall
        sta cl_cmd
        lda q_cnt,x
        sta cl_n
        lda q_line,x
        ldx ccol
        jsr col_at
        stz cl_s
        lda #<cl
        jsr dma
        stz cl_cmd
        bra _over
+       lda tex_move,y
        tsb anim_on
        jsr tex_col

_over   dec cnsp                ; the squares passed, far to near
        bmi _next
        ldx cnsp
        lda sp_kind,x
        cmp #5
        bcs _arch
        tay                     ; pit, plate or teleporter: its strip of the
        cpy #3                  ; floor picture that has one on every square
        bcc +
        sta anim_on
+       lda sp_near,x
        sec
        sbc sp_far,x
        beq _over
        sta cl_n
        lda ccol                ; column * 64 + line
        stz cl_s
        lsr a
        ror cl_s
        lsr a
        ror cl_s
        clc
        adc alt_pg-1,y
        sta cl_s+1
        lda cl_s
        ora sp_far,x            ; (0-63: near is more)
        sta cl_s
        lda v_bank
        sta cl_sb
        lda v_mb
        sta cl_sm
        stz cl_slo
        lda #1
        sta cl_shi
        lda sp_far,x
        ora #64
        ldx ccol
        jsr col_at
        lda #<cl
        jsr dma
        bra _over
_arch   lda sp_near,x           ; open door or gate: on top of what is behind it
        sta cq
        lda sp_far,x
        sta cx
        lda #OPEN_TEX
        sta ctex
        inc cl_tr               ; leave out the bytes that are 0: the opening
        jsr tex_col
        dec cl_tr
        bra _over

_next   inc ccol
        lda ccol
        cmp #192
        beq +
        jmp _col
+       rts
alt_pg  .byte $00, $30, $60, $90
        .cerror AT_ALT != 0 || AT_BG != $10000

; column cx of texture ctex, as high as cq says, in column ccol of the view
tex_col ldx cq
        lda q_slo,x
        sta cl_slo
        lda q_shi,x
        sta cl_shi
        lda q_cnt,x
        sta cl_n
        cpx #NMIP + 1
        bcs _full
        lda cx                  ; far: 32 bytes a column, 4K a texture
        stz cl_s
        lsr a
        ror cl_s
        lsr a
        ror cl_s
        lsr a
        ror cl_s
        sta cl_s+1
        lda ctex
        asl a
        asl a
        asl a
        asl a
        ora cl_s+1
        sta cl_s+1
        lda q_first,x
        ora cl_s
        sta cl_s
        lda #`AT_MIP
        sta cl_sb
        lda #$80
        bra _go
_full   lda q_first,x           ; 256 bytes a column, 32K a texture
        sta cl_s
        lda ctex
        lsr a
        sta cl_sb
        lda #0
        ror a
        ora cx
        sta cl_s+1
        lda #$82
_go     sta cl_sm
        lda q_line,x
        ldx ccol
        jsr col_at
        lda #<cl
        jmp dma

; cgrid = what is on each square the rays can reach (cg_kind), row by row
cast_grid
        ldy fy                  ; one step ahead and one to the right on the map
        ldx fx
        jsr _delta
        sta cgf
        stx cgf+1
        ldy ry
        ldx rx
        jsr _delta
        sta cgr
        stx cgr+1
        ldx p_x
        ldy p_y
        jsr cellat
        lda cp
        sta cgs
        lda cp+1
        sta cgs+1
        stz cgi
        stz cgd
_row    ldx cgd                 ; from the party's column to the left end
        cpx light               ; beyond the light: darkness
        beq +
        bcc +
        ldx cgi
        lda #$ff
-       sta cgrid,x
        inx
        cpx #GEND
        bne -
        bra _end
+
        lda cg_wide,x
        sta cgn
        tax
        lda cgs
        sta cgp
        lda cgs+1
        sta cgp+1
-       lda cgp
        sec
        sbc cgr
        sta cgp
        lda cgp+1
        sbc cgr+1
        sta cgp+1
        dex
        bne -
        asl cgn
        inc cgn
        ldx cgi
_sq     lda (cgp),z             ; (squares off the map are behind its walls:
        jsr cell_kind           ; whatever is read there is never looked at)
        sta cgrid,x
        inx
        lda cgp
        clc
        adc cgr
        sta cgp
        lda cgp+1
        adc cgr+1
        sta cgp+1
        dec cgn
        bne _sq
        stx cgi
        lda cgs
        clc
        adc cgf
        sta cgs
        lda cgs+1
        adc cgf+1
        sta cgs+1
        inc cgd
        lda cgd
        cmp #CGDEPTH
        bne _row
_end    lda #$ff                ; the end of a ray
        sta cgrid+GEND
        rts
_delta  tya                     ; XA = Y * 32 + X, for steps of -1, 0, 1
        bmi _up
        beq _flat
        lda #32
        ldx #0
        rts
_up     lda #<(-32)
        ldx #$ff
        rts
_flat   txa
        ldx #0
        cmp #0
        bpl +
        dex
+       rts

; A = how to draw map byte A (KIND in tools\build_cast.py). Keeps X
cell_kind
        tay
        and #$0f
        cmp #T_LOCKED
        beq _lock
        cmp #T_SWITCH
        beq _lever
        ora anim                ; 16 every other half second
        tay
        lda cg_kind,y
        rts
_lock   tya                     ; the lock has its key's colour
        lsr a
        lsr a
        lsr a
        lsr a
        and #3
        clc
        adc #$81
        rts
_lever  tya
        and #F_UP
        beq +
        lda #$8c                ; the lever is up
        rts
+       lda #$88
        rts

; the palette for pal_new: from the interrupt, with the new view
cast_pal
        lda pal_new
        cmp pal_now
        beq _r
        sta pal_now
        asl a                   ; * 3 pages
        adc pal_now             ; (C = 0)
        adc #>AT_PAL
        sta il_s+1
        stz il_s
        lda #`AT_PAL
        sta il_sb
        lda #$80
        sta il_sm
        lda #<$d100             ; reds, greens and blues in one go
        sta il_d
        lda #>$3100
        sta il_d+1
        lda #$0d                ; ($ffd3100)
        sta il_db
        lda #$ff
        sta il_dm
        lda #1
        sta il_st
        stz il_n
        lda #3
        sta il_n+1
        lda #<il
        jmp dma
_r      rts
pal_new .byte 0
pal_now .byte $ff
anim    .byte 0                 ; 0 or 16 (game_loop): which pictures of what moves
anim_on .byte 0                 ; not 0: something that moves is in view
