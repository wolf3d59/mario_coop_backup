; mario2p second stage: installs the co-op patch, then warm-resets the game to the title.
;
; It runs at $0301. smb1j-ace-tc's trampoline (https://github.com/threecreepio/smb1j-ace-tc)
; copies it in from pad 1, one byte per frame, then jumps here.
; The patch then arrives two bytes per frame (pad 1, then pad 2) as records:
;     addr_lo, addr_hi, len, len data bytes      ; addr_hi = 0 ends the stream
;
; Build: ca65 src/loader.s -o build/loader.o && ld65 -C src/loader.cfg build/loader.o -o dist/loader.bin

FDSBIOS_VINTWAIT   = $E1B2      ; wait for the next NMI (the BIOS handles it)
FDSBIOS_READPADS   = $E9EB      ; read both pads into $F5/$F6
READPADS_CTL1      = $F5
READPADS_CTL2      = $F6
PPU_CTRL_REG2      = $2001
SND_MASTERCTRL_REG = $4015

PTR   = $10          ; destination pointer
LEFT  = $12          ; bytes left in this record
PHASE = $13          ; 1 after pad 1 was used: the next byte is pad 2 of the same frame

.segment "STAGE2"
  ldx #$ff           ; we never return: reset the stack so it stays clear of $0160-$01DF
  txs
  lda #0
  sta PPU_CTRL_REG2  ; screen off while streaming
  sta SND_MASTERCTRL_REG
  sta PHASE
record:
  jsr getbyte
  sta PTR
  jsr getbyte
  sta PTR+1
  beq done
  jsr getbyte
  sta LEFT
: jsr getbyte
  ldy #0
  sta (PTR),y
  inc PTR
  bne :+
  inc PTR+1
: dec LEFT
  bne :--
  beq record

done:
  lda #$a5           ; undo the trigger: $9C9D back to LDA zp (PowerUpObjHandler)
  sta $9c9d
  jmp ($fffc)        ; warm reset: the BIOS sees the warm-boot flag and jumps to the game

getbyte:
  lda PHASE
  eor #1
  sta PHASE
  beq :+
  jsr FDSBIOS_VINTWAIT
  jsr FDSBIOS_READPADS
  lda READPADS_CTL1
  rts
: lda READPADS_CTL2
  rts
