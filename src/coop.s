; Simultaneous 2-player (Mario + Luigi) patch for Super Mario Bros. (FDS, Japan).
;
; Idea: the game has exactly one "player object".  We keep a second copy of every
; per-player variable in a shadow buffer and exchange live<->shadow once per frame.
;
;   frame:  pass 1: GameRoutines for the live player         (input, physics, BG collision, scroll)
;           swap    live <-> shadow, pads swapped too
;           pass 2: GameRoutines for the other player
;           GameEngine (unchanged): enemies/platforms/power-ups collide with, and the
;                                   player sprite is drawn for, whoever is live now
;
; So both players move every frame; enemy collision and (in the FLICKER build) drawing
; alternate between them at 30 Hz.  While GameEngineSubroutine < 8 (level entrance, pipes,
; vine, flagpole, losing a life) nobody is swapped: the other player is made a clone of the
; live one, so both arrive together and the two diverge again when control returns.
;
; Build variants:   -D DUALDRAW   draw both players every frame (needs the OAM re-layout below)

.include "smb_fds.inc"

.ifndef DUALDRAW
DUALDRAW = 0
.endif
.ifndef LIFTSINK
LIFTSINK = 2
.endif
LargePlatformBoundBox = $C278   ; label map was unsure (2 bytes); verified: E8 20 FA D1 CA C9 FE B0

ZPTR        = $00           ; game scratch, free between routines
SHADOW      = $013B         ; $013B-$015F wiped at area load (fine: cloned then), +2 bytes in $0160/61 survive
LUIGI_OAM   = $28           ; DUALDRAW: 8 sprites reserved at $28-$47

; ---------------------------------------------------------------------------------------
; patch 1: GameCoreRoutine head (12 bytes, replaces "use CurrentPlayer's pad; jsr GameRoutines")
.segment "P_CORE"
        lda Live
        beq :+
        jsr SwapPads            ; Luigi is live at frame start: give him pad 2
:       jsr TwoPass
        nop

; patch 2: ScrollHandler's "lda ScrollLock"
.segment "P_SCROLL"
        jsr ScrollCheck

; patch 3: RenderPlayerSub's "lda Player_SprAttrib"
.segment "P_ATTR"
        jsr PlayerAttr

; patch 4: title screen never starts the demo (its code/data is where our table lives)
.segment "P_DEMO"
        ldx #$01
        nop

.if DUALDRAW
; patches 5-7: take sprites $28-$47 out of the shuffled pool and hand them to the 2nd player.
; The game rotates every OAM offset >= preset by one of three amounts per frame; the amounts must
; add up to the pool size (now $B8) and no object may straddle the wrap in any of the 3 phases.
.segment "P_SHUF"
        lda #LUIGI_OAM+$20      ; preset $28 -> $48
.segment "P_SHUFAMT"
        .byte $38               ; SprShuffleAmt+0: $58 -> $38  ($38+$48+$38 = $B8)
.segment "P_SPROFS"
        ;    player  enemy 0-4                slot5 (6)  block1/2  bubbles(=block2)  fireballs
        .byte $04,   $48,$60,$80,$98,$b0,     $c8,  $c8, $e0,$f0,  $f0,$f4,$f8,      $78,$7c
.endif

; ---------------------------------------------------------------------------------------
.segment "STK"                  ; $0160-, never cleared by the game
        .byte 1, 0              ; = SHADOW+NSWAP-2: the other player's PlayerSize (small), PlayerStatus
Live:   .byte 0                 ; 0 = Mario's variables are live, 1 = Luigi's

TwoPass:
        ldx #NTIMER             ; the swapped-out player's private timers still have to tick
@tm:    lda SHADOW+ITIMER-1,x
        beq :+
        dec SHADOW+ITIMER-1,x
:       dex
        bne @tm
        jsr Pass1               ; ---- pass 1
        lda GameEngineSubroutine
        cmp #$08
        bcs :+
        bit @rts                ; V=1: clone live -> shadow (all but size/status)
        ldx #NSWAP-3
        bne Swap                ; (always)
:       beq @swap               ; 8: normal play
        cmp #$0B
        beq @swap               ; B: death, both play it out
        ; 9/A/C (grow, shrink, fire flower): only the player who touched the item (live since
        ; last frame's GameEngine) runs; the other one waits, as everything else is frozen too
.if DUALDRAW
        jsr Exchange            ; still draw the waiting player
        jsr DrawOther
        jmp Exchange
.else
        rts
.endif
@swap:
        jsr SavePrevA           ; GameEngine only does this for the pass-2 player
.if DUALDRAW
        jsr DrawOther
.endif
        jsr Exchange
        lda Live
        eor #$01
        sta Live
        jsr SwapPads
        jmp GameRoutines        ; ---- pass 2, then back into GameCoreRoutine
@rts = SwapPads_rts

Exchange:                       ; live <-> shadow
        clv
        ldx #NSWAP-1
Swap:   lda #$00                ; V=1: copy live -> shadow[0..X] instead
        sta ZPTR
@lp:    lda #$07                ; table is sorted by page: 00.. | 04.. | 07..
        cpx #N0+N4
        bcs @pg
        lda #$04
        cpx #N0
        bcs @pg
        lda #$00
@pg:    sta ZPTR+1
        ldy SwapTable,x
        lda (ZPTR),y
        bvs @st
        pha
        lda SHADOW,x
        sta (ZPTR),y
        pla
@st:    sta SHADOW,x
        dex
        bpl @lp
        rts

SwapPads:
        lda SavedJoypad1Bits
        ldy SavedJoypad2Bits
        sty SavedJoypad1Bits
        sta SavedJoypad2Bits
SwapPads_rts:
        rts

.segment "DEMO"                 ; former demo data/engine, $6346-$6390
SwapTable:
        ; zero page
        .byte <PreviousA_B_Buttons, <Player_State, <PlayerFacingDir, <Player_MovingDir
        .byte <Player_X_Speed, <Player_PageLoc
IXPOS = * - SwapTable
        .byte <Player_X_Position, <Player_Y_Speed, <Player_Y_HighPos, <Player_Y_Position
N0 = * - SwapTable
        ; page 4
        .byte <SprObject_X_MoveForce, <Player_YMF_Dummy, <Player_Y_MoveForce
        .byte <MaximumLeftSpeed, <MaximumRightSpeed, <Player_CollisionBits
N4 = * - SwapTable - N0
        ; page 7
        .repeat 15, i
        .byte <(Player_XSpeedAbsolute + i)      ; $0700-$070E: physics + animation state
        .endrepeat
        .byte <CrouchingFlag
ITIMER = * - SwapTable
        .byte <PlayerAnimTimer, <JumpSwimTimer, <RunningTimer, <BlockBounceTimer, <SideCollisionTimer
NTIMER = * - SwapTable - ITIMER
        .byte <PlayerSize, <PlayerStatus       ; last two: never cloned
NSWAP = * - SwapTable

; patch: TransposePlayers -> "sec; rts" (its 1-player result). The 2-player alternating mode is
; never used, so picking "2 PLAYER GAME" just plays co-op with shared lives. Frees $728E-$72B3.
.segment "P_TRANS"
        sec
        rts
.segment "TRANS"

; Replaces "lda ScrollLock" in ScrollHandler and must leave A/Z the way that would.
; Normal play: do not scroll while the other player is within 24 px of the left edge.
; Flagpole slide / end of level (sub 4-5): the other player is a clone by then, so let the camera
; catch up at 3 px/frame until the player is left of mid-screen. Without this, a player who reached
; the pole at the right edge (because the partner held the scroll back) can never get off it: the
; right-edge clamp keeps pushing them back onto the pole.
ScrollCheck:
        lda GameEngineSubroutine
        sec
        sbc #$04
        cmp #$02
        bcc :+
        jmp ScrollNormal
:       lda Player_X_Position
        sbc ScreenLeft_X_Pos    ; C=0 here: off by one, harmless
        cmp #$70
        bcc @lock
        lda #$03
        sta Player_X_Scroll
        lda #$00
        rts
@lock:  lda ScrollLock
        rts

.segment "DEMO"
ScrollNormal:
        lda SHADOW+IXPOS
        sec
        sbc ScreenLeft_X_Pos
        cmp #$18
        lda #$01
        bcc :+
        lda ScrollLock
:       rts

; ---------------------------------------------------------------------------------------
; Lifts. Platform collision and carrying happen in GameEngine's enemy code, i.e. only for the
; player who is live there (each player every other frame).
;
;
; Pass1: after pass 1, run the game's own large-platform collision and vertical positioning once
; more, for the pass-1 player (their bounding box was just computed in PlayerCtrlRoutine). With
; GameEngine doing the same for the pass-2 player, both are checked against lifts every frame, as
; in the original. Without it, a player on a lift moving down is "falling" on every other pass,
; and a jump pressed then is lost.
.segment "LUIGIMSG"             ; "THANK YOU LUIGI!" text: never shown (CurrentPlayer is always 0)
Pass1:  jsr GameRoutines        ; (ObjectOffset is left changed: no player code reads it unset)
        ldx #$04
        jmp PlatLoop

; The lift's collision box was computed by GameEngine before it last moved the lift. Recompute it
; so this check sees where the lift is now.
LiftCheck:                      ; as RunLargePlatform does before the collision check
        jsr GetEnemyOffscreenBits
        jsr RelativeEnemyPosition       ; (one shared slot, last set for some other object)
        jsr LargePlatformBoundBox
        jmp LargePlatformCollision

.segment "TRANS"
; Each player is checked once per frame, but on alternate checks their position is one lift-step
; old, so on a descending lift they would hover 1-2 px above it and the game's check would miss
; them. Set them LIFTSINK px into the lift; the next check re-snaps them exactly.
PosOnLift:
        jsr PositionPlayerOnVPlat
        .repeat LIFTSINK
        inc Player_Y_Position
        .endrepeat
        rts

.segment "CHKNAME"              ; CheckPlayerName body (Luigi name swap): dead, entry is now "rts"
PlatLoop:
        stx ObjectOffset
        lda Enemy_Flag,x
        beq @nx
        lda Enemy_ID,x
        cmp #$24                ; large platforms $24-$2A
        bcc @nx
        cmp #$2B
        bcs @nx
        jsr LiftCheck                   ; returns with X = ObjectOffset
        txa
        cmp PlatformCollisionFlag,x     ; landed on this one? (balance: the half itself)
        bne @nx
        jsr PosOnLift
@nx:    dex
        bpl PlatLoop
        rts

.segment "P_CHKNAME"
        rts

; PositionPlayerOnHPlat: carry the player by two frames of platform movement, since each player
; is carried only every other frame. Replaces "lda Player_X_Position; clc" before "adc $00".
.segment "FRAG1"                ; dead demo call in the title code, $6267-$6271
HPlatCarry:
        asl $00
        lda Player_X_Position
        clc
        rts

.segment "P_HPLAT"
        jsr HPlatCarry
.segment "P_DN1"                ; jsr DoNothing1 -> jsr DoNothing2 (both do nothing); frees $72B4-$72B8
        .byte <DoNothing2

; After pass 1, remember A like GameEngine's SaveAB would, or a held A looks newly released every
; other frame (jumps cut short). Leave B alone: B's edge is checked only in GameEngine (fireballs),
; where this player is next live; storing B now would make a fresh press look held there, losing
; half the fireballs.
.segment "TWOTU"                ; "MARIO" prefix of the 2-player TIME UP text: 1P/2P is locked to 1P
SavePrevA:
        asl PreviousA_B_Buttons ; bit7 out, B to bit7
        lda A_B_Buttons
        asl                     ; C = A pressed now
        ror PreviousA_B_Buttons ; bit7 = A now, B back in bit6
        rts

.segment "P_LOCK"               ; title: "eor #1" toggling NumberOfPlayers -> "eor #0"
        .byte $00

; PlayerEnemyCollision (enemies, power-ups) and PlayerHammerCollision only run on every other
; frame (FrameCounter d0). The players alternate in step with the frame counter, so one of them
; would never collide with anything. Remove the check: each player is live in GameEngine every
; other frame, so each is still checked every other frame, as in the original.
.segment "P_PEC"                ; PlayerEnemyCollision: lda FrameCounter / lsr -> clc / bcs (never)
        clc
.segment "P_PHC"                ; PlayerHammerCollision: lda FrameCounter / lsr -> sec / bcc (never)
        sec

; ProcFireball_Bubble only moves fireballs when the GameEngine player has fire power. With a
; non-fire partner live on alternate frames, fireballs would move at half speed and live twice as
; long (blocking new throws). Branch past only the throw code instead.
.segment "P_FBALL"              ; "bcc ProcAirBubbles" -> "bcc ProcFireballs"
        .byte ProcFireballs - ($9631 + 2)

; Luigi (Live=1) is drawn with sprite palette 1
.segment "FRAG2"                ; dead RunDemo, $62C6-$62CE
PlayerAttr:
        lda Player_SprAttrib
        ora Live
        rts

.if DUALDRAW
.segment "DEMO"
; draw the pass-1 player now, into the reserved sprites; the pass-2 player is drawn by GameEngine
DrawOther:
        lda #LUIGI_OAM
        sta Player_SprDataOffset
        jsr PlayerGfxHandler
        lda #$04
        sta Player_SprDataOffset
        rts
.endif

.assert SHADOW + NSWAP - 2 = $0160, error, "shadow size/status must sit in the uncleared stack area"
