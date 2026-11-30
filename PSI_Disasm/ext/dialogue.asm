; narrow_dialogue: the dialogue window 12 cells wide at r18 c10 (ext/vwf_ram.asm's DLG_*), the
; text's 10 cells the 80 px of a line. LABEL_31D4 far-calls DlgOpen (the screen under it saved
; in the stock buffer $DA18, then the frame), {CLR} DlgFrame; the stock frame (LABEL_B27_B5EF)
; is 20 cells wide and bank 27 has no room for this one, which LABEL_3A68 draws from here
DlgOpen:
	ld	hl, $DA18
	ld	de, DLG_VRAM
	ld	bc, DLG_SIZE
	call	LABEL_3AA6
DlgFrame:
.IF vwf_cutscene == 1
	call	VwfMenuFont		; as LABEL_3A57 does: the font back after a cut-scene
.ENDIF
	ld	hl, DlgMap
	ld	de, DLG_VRAM
	ld	bc, DLG_SIZE
	jp	LABEL_3A68

; the frame, as LABEL_B27_B5EF with 10 inner cells
DlgMap:
.db $F1, $11
.REPT DLG_W - 2
.db $F2, $11
.ENDR
.db $F1, $13
.REPT 4
.db $F3, $11
.REPT DLG_W - 2
.db $C0, $10
.ENDR
.db $F3, $13
.ENDR
.db $F1, $15
.REPT DLG_W - 2
.db $F2, $15
.ENDR
.db $F1, $17
