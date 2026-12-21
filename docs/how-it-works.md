# How co-op works

The FDS game runs from RAM: the BIOS loads two 16 KB program files into `$6000-$DFFF`, and the
game never reloads them during play. That RAM is writable, so the game can be patched while it
runs, which ROM cartridges don't allow. Both delivery routes rely on this.

## One player object, two players

SMB1 has exactly one player object. Its state is spread over about 40 variables: position, speed,
state, size, power-up, collision bits and timers. The patch gives the game a second player by
keeping a **shadow copy** of all of them and running the player code twice per frame:

1. **Pass 1:** the game's own `GameRoutines` for the live player, then the large-lift collision
   check for that player (`Pass1` / `PlatLoop` in `src/coop.s`).
2. **Swap:** exchange live and shadow variables (`SwapTable`, 39 entries, shadow at
   `$013B-$0161`), swap the two pads, toggle `Live` (`$0162`).
3. **Pass 2:** `GameRoutines` for the other player, then the rest of `GameEngine` (enemies,
   items, lifts, scrolling) as normal. The enemy code sees whoever is live after the swap. That
   alternates every frame, so both players get hit, stomp, collect and ride.

Special engine states (`GameEngineSubroutine`):

- **Below 8** (level entrance, pipes, vines, flagpole, losing a life): no swap. The shadow
  becomes a copy of the live player (except size and fire), so both arrive together.
- **9, 10, 12** (grow, shrink, fire flower): only the player who touched the item runs. The
  original game freezes everything else during these too.
- **11** (death): both play it, and both lose the life.

The camera can't scroll while the other player is within 24 px of the left edge. During the
flagpole slide it catches up instead (`ScrollCheck`). Luigi uses sprite palette 1 (`PlayerAttr`).

### Sprites

In `flicker`, the second player is drawn on alternate frames. In `dual`, sprite slots `$28-$47`
are reserved for the second player, and the game's sprite shuffler is retuned to match (`P_SHUF`,
`P_SHUFAMT`, `P_SPROFS`). The three shuffle amounts must add up to the pool size, `$B8`.

## Where it hooks in

| Site | Address | Change |
|---|---|---|
| `GameCoreRoutine` | `$8EF2` | swap pads if Luigi is live, `jsr TwoPass` |
| `ScrollHandler` | `$8FA5` | `jsr ScrollCheck` |
| `RenderPlayerSub` | `$CFD5` | `jsr PlayerAttr` |
| title `ChkSelect` | `$6262` | the attract demo never starts (its space holds new code) |
| title 1P/2P toggle | `$6298` | locked: co-op is always on |
| `TransposePlayers` | `$728C` | `sec; rts`, its 1-player result; frees `$728E-$72B8` |
| `jsr DoNothing1` | `$70C9` | retargeted to `DoNothing2`; frees 5 more bytes |
| `CheckPlayerName` | `$6865` | `rts`; frees `$6866-$6886` |
| `PositionPlayerOnHPlat` | `$B61C` | `jsr HPlatCarry`: carry 2 steps (each player is carried every other frame) |
| `PlayerEnemyCollision` | `$B85A` | drop the every-other-frame check |
| `PlayerHammerCollision` | `$B7CB` | same |
| `ProcFireball_Bubble` | `$9632` | a player without fire skips only the throw, not fireball movement |
| `dual` only | `$61CF`, `$70AB`, `$6FC2` | sprite shuffler for the reserved slots |

## Where the new code lives

The game has no free space, so the code goes in features co-op makes dead, plus a stretch of the
stack page the game never reaches.

| Area | Bytes | Was |
|---|---|---|
| `$0160-$01DF` | 128 | stack page; play never goes below `$01E9`, and `InitializeMemory` never clears it. `dual` uses 127 |
| `$6346-$6390` | 75 | attract demo data and engine |
| `$728E-$72B8` | 43 | `TransposePlayers`, `DoNothing1` |
| `$6866-$6886` | 33 | `CheckPlayerName` |
| `$6D6E-$6D81` | 20 | "THANK YOU LUIGI!" text |
| `$6267-$6271`, `$62C6-$62CE` | 11 + 9 | demo calls in the title code |
| `$679E-$67A5` | 8 | "MARIO" prefix of the 2-player TIME UP text |

## Bugs worth knowing about (all fixed)

- **Mario was immune to everything.** `PlayerEnemyCollision` and `PlayerHammerCollision` return
  on odd frames, and the two players alternate in step with the frame counter. So Mario's turn
  always fell on the skipped frame. The parity checks are gone.
- **Jumps were cut short.** `GameEngine` only updates `PreviousA_B_Buttons` for the pass-2
  player. After pass 1 the patch copies the **A** bit only (`SavePrevA`). Copying B too would lose
  fireballs, because B's press is only checked in `GameEngine`.
- **Flagpole hang.** A partner holding the camera back left the leader grabbing the pole at the
  right screen edge, and the edge clamp pushed them back onto it every frame. Now the camera
  catches up during the slide.
- **Fireballs at half speed** when the `GameEngine` player had no fire.
- **Lifts:**
  - Horizontal lifts carried each player at half speed.
  - On descending lifts, the pass-1 player was "falling" every other frame and lost jumps. Fixed
    by running the game's own lift check for that player, with the enemy position slot and the
    lift's box refreshed first.
  - The player is placed 2 px into the lift, because their position is one lift-step old on
    alternate checks.
