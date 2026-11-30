; fm_sound: the Japanese release's FM music. Its sound driver plays the music on the FM Sound
; Unit (YM2413) when one is there; US/EU v3 dropped it (its driver is the same one without the
; FM code and voices, and the game never looks for the unit).
;
; Bank 36 is the JP ROM's bank 12 as it is (ext/fmsound.bin, written by tools/sourcebuild.py
; from work/ps1jp_stock.sms, never committed) but its last 9 bytes, free there. Its driver keeps
; the US one's RAM ($C001-$C1CE), requests ($C004: music $81-$94, effects $A0-$CF, $D0-$D9)
; and entries ($8000 init, $801F mute) but the update ($8052, the US $8043), and reads $C000:
; 1 = the unit is there. The sound stubs in ps1.asm still page bank 12, but jump to its
; selectors (sound/sound_driver.asm): with the unit they page bank 36 in, without it they run
; the US driver as v3 does. The JP driver's own PSG play is not the US one's (its drums cut tone
; channel 3, which the US driver keeps; the effects differ with it), so a console without the
; unit keeps the US sound, write for write (scenario fmsound).

; From MainSetup's RAM clear (12 bytes there; the mapper as the stock sets it, slot 2 paged to
; this bank): the stock clear, then the JP release's FM check (its $03A4, run at the same point
; of its power-on). With the I/O chip off (port $3E bit 2), port $F2 reads back the low 3 bits
; of what was written to it only when the FM unit is there: seven tries, all matching, is the
; unit. The JP code puts back the port $3E value the BIOS left at $C000; this one writes the
; cartridge's own value, $AB (cartridge and RAM on, BIOS off), which a soft reset (the
; stock's own jump back to MainSetup) can also use, $C000 then holding the flag.
FmBoot:
	ld hl, $C000
	ld de, $C001
	ld bc, $1FFF
	ld (hl), l
	ldir
	ld a, $AB | $04		; the I/O chip off
	out ($3E), a
	ld bc, $0700
-:
	ld a, b
	and $01
	out ($F2), a
	ld e, a
	in a, ($F2)
	and $07
	cp e
	jr nz, +
	inc c
+:
	djnz -
	ld a, c
	cp $07
	jr z, +
	xor a
+:
	and $01
	out ($F2), a		; the audio select as the JP release leaves it: 1 the unit, 0 the PSG
	ld ($C000), a
	ld a, $AB
	out ($3E), a
	jp FmBootDone
