# Pixel reads on client_beta.exe (savepix / cmppix)

Investigation of 2026-12-12/13, branch `feature/pixel-capture` (cut from `main` at 664477b). A reporter's KalOCR
script found nothing on `client_beta.exe` 7.0.119.0; the standard client 7.0.118.46 worked on the same PC. This
note records what was measured, why the fix looks the way it does, and what is still unchecked.

## 1. How pixels were read before

EasyUO 1.5 reads one pixel per call with `GetDC(window)` + `GetPixel`, and Reforged ported that unchanged:
- `TUOCmd.GetPix` (`uo/uocommands.pas:2907`), used by `savepix` and by the `uo.dll` export `GetPix`
  (`uo/uowrap.pas:607`);
- `TStdCmd.GetPix` (`parser/EuoStdCommands.pas:197`), the same code, used by `cmppix`.

`GetPixel` on a window DC reads the window's GDI surface: what Windows last got from the program through GDI.

## 2. What was measured

### The reporter's runs (KalOcrDiag maps)

The maps come from `tests/tools/KalOcrDiag.euo` (pixel maps of the open bulk order book, one `kaldiag_*.txt` per
run) and are drawn as PNG files by `tests/tools/RenderKalOcrDiag.ps1`.

- Runs 214132 and 220443 (beta): the map showed other windows and flat grey where the book was.
- Run 214300 (standard client): the map showed the book.
- Run 225247 (beta maximized, the editor minimized, nothing covering the client): every pixel was 11250603 =
  RGB(171,171,171), `COLOR_APPWORKSPACE`, with a black box at one edge. So this is not about the client being
  covered.
- The beta process has one visible top-level window, class `Ultima Online`, ex-style `$110` (no
  `WS_EX_NOREDIRECTIONBITMAP`): `UOSel.HWnd` is the right window, and reads at a shifted position are ruled out.

### The probe (`tests/tools/PixCaptureProbe.ps1`)

PowerShell with inline C#, run DPI-unaware as Reforged is. It times `GetPixel` on a 20x10 grid, a `BitBlt` of the
window DC, and `PrintWindow` with flags 0, 2 (`PW_RENDERFULLCONTENT`) and 3 (`PW_CLIENTONLY` too), compares them on a
grid, saves PNGs, and tests on a window of its own whether `PrintWindow` waits for a busy window.

Both runs were on the owner's laptop (Intel UHD + RTX 4060 Laptop, Windows 11 build 26300, display at 96 DPI), the
beta maximized at a 2560x1529 client area, logged in.

| | Run A: beta on Intel (default) | Run C: beta on NVIDIA (present method Auto) |
|---|---|---|
| Graphics module | `igxelpicd32.dll` | `nvoglv32.dll` (GPU preference "High performance") |
| `GetPixel` | 0.82 ms per pixel | 0.48 ms per pixel |
| `BitBlt` of the window DC | 8 ms, equal to `GetPixel` 200/200, 127 colours | 10 ms, equal to `GetPixel` 200/200, **2 colours** |
| `PrintWindow` 0 | 22 ms, 100% equal to `BitBlt` | 20 ms, 100% equal to `BitBlt`, 3 colours (stale too) |
| `PrintWindow` 2 | 65 ms, 95.9% equal to `BitBlt`, 200/200 to `GetPixel` | 61 ms, **0%** equal, 203 colours |
| `PrintWindow` 3 | 70 ms, offset 0,0, as flag 2 | 62 ms, offset 0,0, **0%** equal, 201 colours |

- In run C, `bitblt.png` is the flat grey with the black box of the reporter's run 225247, and `printwindow3.png`
  shows the live game with the book readable. So on the NVIDIA GPU the beta never draws into its GDI surface, and
  `PrintWindow` with `PW_RENDERFULLCONTENT` asks Windows (DWM) for the window's real content.
- In run A, flags 2/3 differ from `BitBlt` at 4% of the grid: the game's animation between the two reads.
- Busy test: `PrintWindow` (flags 2 and 0) waited about 1720 ms while the window's thread slept 2 s, so it goes
  through the target's message queue.
- The run C state (GPU preference set for the beta's exe, NVIDIA present method left on Auto) reproduces the
  reporter's failure. The "Prefer layered on DXGI swapchain" setting did not need to be tried.

## 3. Ways to read the window

| API | Verdict |
|---|---|
| `GetDC` + `GetPixel` (1.5) | Reads the stale surface on NVIDIA. Kept wherever it works |
| `BitBlt` of the window DC | The same surface as `GetPixel`, so the cheap reference for the check |
| DXGI Desktop Duplication | Reads the screen, not the window: wrong whenever the editor covers the client. Ruled out |
| `PrintWindow(PW_CLIENTONLY or PW_RENDERFULLCONTENT)` | Shows the game in run C, equals `GetPixel` in run A. Chosen, for OpenGL windows only. Gives `client.exe` (DirectDraw) as plain grey whatever the flags, and blanks its window for a frame, a grey flash on screen (section 7) |
| Windows.Graphics.Capture | Would work, but needs WinRT + D3D11 declared by hand and shows a yellow border on Windows 10. Not needed |
| Hooking `SwapBuffers` in the client | Ruled out: injection, anti-cheat |

## 4. The design (`uo/uopixels.pas`, `TPixReader`)

- **OpenGL windows only (the owner's choice, 2026-12-13).** Before anything else the reader asks whether the
  window's process has loaded `opengl32.dll` (a Toolhelp module snapshot, 2 to 6 ms on `client.exe`; asking each
  module's name with `GetModuleBaseName` took 17 to 21 ms). If not, the window is never captured: `GetPixel` mode,
  the 1.5 path, and the question is asked again after 30 s of pixel reading, in case OpenGL came later. A yes is
  kept until the window or its size changes. A process that can't be read counts as no. `client.exe` loads
  `DDRAW.dll` and no `opengl32.dll`; `PrintWindow` blanks its window for a frame (section 7), and `GetPixel`
  reads it right anyway. The NVIDIA failure is in the OpenGL present path, so the beta keeps the check.
- **A per-window check (OpenGL windows).** On the first read of a client window (and after its handle or client
  size changes), a `BitBlt` of the window DC and, right after it, a `PrintWindow` capture are compared on a 48x27
  grid:
  - at least 90% equal: `GetPixel` mode, the 1.5 path unchanged; checked again after 30 s of pixel reading;
  - a flat capture (fewer than 8 distinct colours on the grid) while the `BitBlt` shows at least 8: the same.
    This was `client.exe` before the OpenGL rule: `PrintWindow` gives its DirectDraw window as plain grey;
  - at most 50% equal and a capture that shows a drawn window (at least 8 distinct colours on the grid, and less
    than 10% of it in the undrawn colour below): capture mode for that window, until its handle or size changes,
    or a capture fails or shows an undrawn window (then `GetPixel`, checked again after 2 s);
  - anything else, or a failed `BitBlt` or capture: `GetPixel` for now, checked again after 2 s.
  
  The undrawn colour is `GetSysColor(COLOR_APPWORKSPACE)`, 171,171,171: what Windows shows in a client area
  nothing has drawn. Neither client's window class has a background brush; the beta's stale GDI surface on NVIDIA
  (here and on the reporter's PC) and `client.exe`'s captures are that grey. About one `PrintWindow` in four
  caught `client.exe` half painted: its top bar drawn, 96% of the grid grey, 12 colours, 3% equal to GDI. Without
  the undrawn rule that passed for the game and put `client.exe` in capture mode, every read grey (section 7).
  The OpenGL rule now keeps `client.exe` out of the check; the undrawn and flat rules stay for any window caught
  that way.
  The colour floor keeps a black or flat capture (a window still loading, a capture that drew nothing) from
  winning. Run A sits at 95.9% (animation), run C at 0%, so both thresholds have a wide margin. Without the
  flat-capture rule, `client.exe` fell into "anything else" and paid a check every 2 s of reading: about 7% slower
  than `main` (section 7). In `GetPixel` mode the capture buffer (about 15 MB for a 2560x1529 client) is freed.
- **Freshness.** A capture is reused for 30 ms after it finished. A `wait` tick (50 ms) and the executor's 50 ms
  pause between LPC batches always outlast 30 ms, so a script polling with `cmppix` sees every change. No hooks in
  `click`, `key` or `wait`.
- **Speed in capture mode (measured live, section 7).** A capture took 60-95 ms. At a high `#LPC` the interpreter
  gets through about 100 reads in 30 ms, so reads cost about what `GetPixel` costs (0.4-1.7 ms against 0.5-0.9 ms).
  At the default `#LPC` (10 lines per 50 ms pause), or with a `wait` between reads, every read takes its own
  capture. A `cmppix` poll with `wait 1` takes about 135 ms instead of about 60 ms. Keeping a capture until the
  script pauses would make a burst of reads cost one capture, but needs a hook from the executor; the owner chose
  to keep the 30 ms rule and state the speed in the docs (2026-12-13).
- **When the reader says nothing** (`Read` returns False and the 1.5 `GetPixel` lines run): no window (`Wnd = 0`,
  `GetDC(0)` reads the screen, as `EUOCli run` without a client does), a minimized window, a hung window
  (`IsHungAppWindow`; `PrintWindow` would wait on it), a point outside the client area, or `GetPixel` mode.
- **Colours** are converted from the DIB's BGRX to COLORREF `$00BBGGRR`, the value `GetPixel` returns.
- **Wiring.** `TUOCmd.GetPix` asks `PixReader.Read` first (`uo/uocommands.pas:2912`); `cmppix` now calls
  `UOCmd.GetPix` (`parser/EuoInterpreter.pas:4856`) instead of `StdCmd.GetPix`. One `PixReader` per `TUOCmd`, so
  one per interpreter and per `uo.dll` handle, used on the script's own thread. `#PixCol`, the slots, the `uo.dll`
  ABI, the editor and `EUOCli` are unchanged; no client addresses are involved.
- **Cost where nothing changes.** On the beta on Intel: the check (about 70 ms: one `BitBlt` plus one capture) on
  the first read and every 30 s while a script keeps reading pixels. On `client.exe`: the OpenGL question (2 to
  6 ms) at the same moments, no capture. Everything else is the 1.5 path.

## 5. DPI

Reforged and the probe run DPI-unaware. The beta's exe declares no DPI awareness (no `dpiAware` manifest entry, no
`SetProcessDpiAware*` import, no SDL DPI hint string), and SDL2 stays unaware by default, so the client and Reforged
share the same virtualized coordinates. Only a 96 DPI display was measured; a scaled display is unchecked.

## 6. Tests

`tests/PixReaderTests.pas` (`TPixReaderTests`, 22 tests): the OpenGL rule (a window of a process without OpenGL is
never captured, even with a GDI read that looks stale; it is asked again after 30 s; a yes is kept until the size
changes), the mode choice, thresholds, colour floor (a flat capture
next to a GDI picture keeps `GetPixel` for 30 s, both flat is undecided), the undrawn rule (a half-painted capture
is not trusted; an undrawn capture in capture mode goes back to `GetPixel`), re-check
intervals, `MaxAge` reuse, size and handle changes, unusable windows, points outside the client area, failed
captures and failed GDI reads, all with a fake `TPixSource`; and one test on real windows of its own (a pattern
window partly under a topmost window) that a capture equals `GetPixel` at every sampled point and that the check
keeps `GetPixel` mode. It reports itself ignored where `PrintWindow` can't capture. A last real test asks the
OpenGL question about a window of the test runner: no until the runner loads `opengl32.dll`, yes after (which also
proves the snapshot's record layout).

## 7. Live checks

Done on 2026-12-13 with the Release `EUOCli.exe` of this branch, on the run C state (the beta on NVIDIA, its GDI
surface still 2 colours by the probe right after), client 1, the owner watching:
- `KalOcrDiag.euo`: the book at 1273,658 read exactly. KalOCR's text colour 16777215 and number colour 16185078,
  and the maps show the header and all 10 rows. Before the fix this state read 11250603 everywhere.
- KalOCR's `getBodInfo` (unmodified `kalocr.txt`, the book found with `scangumps`): all 10 rows read, 2.6 s.
- `tests/euo/pixel-capture-hand-test.euo`: 7 of 7 (259 colours on 500 reads, 100% equal on a second pass and
  with a window over the client, `cmppix` saw the backpack close and come back, 135 ms a poll). A first run failed
  only the reopen: the beta ignored Open Backpack right after the backpack closed, while `#ContName` still read
  `container_gump`; the script now waits a second and asks for the backpack by hand if needed.

The same day, the beta restarted on the Intel GPU (`igxelpicd32.dll`; the probe: `BitBlt` equal to `GetPixel` at
200 of 200 points, the flag-3 capture 97% equal to `BitBlt`, so the check keeps `GetPixel`):
- `KalOcrDiag.euo`: the maps are byte for byte the NVIDIA run's (capture mode); only the book's position and the
  gump order differ. 37 s against 38 s.
- `getBodInfo`: the same 10 rows, 1.4 s (2.6 s in capture mode on NVIDIA).
- The hand test: 7 of 7 (312 colours, 100% equal on the second and the covered pass, a poll 63 ms). A first run
  failed only `4-cmppix-t`: the backpack was open at 123,503 before the test, and Open Backpack reopened it at its
  default 48,48, so its saved pixel could not come back. The script now reports that case and asks for a re-run.
- Speed against `main`: a read-only timing script (100 `cmppix` polls with `wait 1`, then 500 grid reads at a
  high `#LPC`, twice) run with this branch's `EUOCli.exe`, `main`'s, then this branch's again gave the same times:
  polls 100 then 62 ms each, grids 406 to 453 ms, 17.4 to 17.5 s in all. The first round's slower poll shows up
  in both builds, so it isn't the reader.

Then `client.exe` 7.0.118.46 (`DDRAW.dll`), client 1:
- The probe: `BitBlt` equal to `GetPixel` at 200 of 200 points (182 colours), but every `PrintWindow` capture plain
  grey 171,171,171 (1 colour with flag 3, 2 with flags 0 and 2), 0% equal. The colour floor kept `GetPixel`, so the
  colours were right, but the check was undecided and ran every 2 s: the timing script took 19.1 and 19.5 s
  against `main`'s 17.9 and 18.2 s (polls 107 against 101 ms, one grid 1047 ms with a check inside it).
- Fixed the same day (the owner's choice): a flat capture next to a GDI picture keeps `GetPixel` for 30 s. After
  the fix: 18.2 and 18.1 s against `main`'s 17.8 and 17.9 s, polls and grids the same; what is left is the one
  check at the first read.
- With the fixed build: `KalOcrDiag.euo` read the book at 165,713 (text colour 16777215, number colour 16250871);
  its first map is identical to the beta's, and the step-4 map shows all 10 rows. 49 s.
- `getBodInfo`: the same 10 rows, 1.7 s.
- The hand test: 7 of 7 (250 colours, 100% equal on the second and the covered pass, a poll 64 ms; `client.exe`
  reopened the backpack where it was).

Then EUOSelfTest stage 2 on both clients, from this branch's editor (02:08 to 02:21): every check passed, but
on `client.exe` case 2.11 read 11250603 (171,171,171) twice, where `main`'s editor read a game colour. That grey
can't be a `client.exe` colour (its colours are 5-bit values widened to 8 bits: 123, 247, multiples of 8). Ruled
out: covering (a window of ours over the point changes nothing on either client). A side effect of `PrintWindow`
looked ruled out too (500 points read before and after five captures: no change), wrongly: see below. `pixdiag2.euo` (untracked: ten timed
reads of that point, then a 10x10 grid) in this branch's editor once read every point grey, 78 to 157 ms a read,
1 colour on the grid: capture mode. A loop of the reader's check found the cause: 38 of 162 checks caught
`client.exe` half painted (above), which the colour floor alone let through. Fixed the same day: the undrawn rule
at the check, and every capture in capture mode is checked the same way. After the fix: 20 runs of `pixdiag2.euo`
with `EUOCli.exe`, no grey read (about 4 or 5 would have been grey before); tests 18 of 18.

From the editor rebuilt with the undrawn rule (13:05): stage 2 passed twice, 2.11 read 1579032 both times, and
`pixdiag2.euo` read the game colour in 49 of 50 reads. The 50th, the one that ran a check (46 ms), read 11250603,
and the owner saw grey flashes on the client. `FlashProbe.ps1` (untracked: eight seconds of plain reads, then
eight of `PrintWindow` twice a second, the window read right after each call and 16 and 50 ms later, for flags 3,
2 and 0) showed `PrintWindow` blanks `client.exe`'s window: right after the call the whole window read grey in 7
of 16 calls with flag 3, 6 of 16 with flag 2 and 13 of 16 with flag 0, back to normal 16 ms later; the periods
of plain reads never read grey. The earlier side-effect probe missed it with five calls. The half-painted
captures were the same thing: the client caught while repainting. A 60 s watch with plain reads only, nothing of
Reforged running, also saw the whole window grey once: something else on this PC (ShareX, NVIDIA Overlay and
Steam run here) or the client itself blanks it now and then, and EasyUO 1.5 reads grey at that moment too. Fixed
the same day (the owner's choice): only OpenGL windows are checked or captured (section 4). Tests 22 of 22.
After the fix (13:29, `EUOCli.exe` rebuilt at 13:26, five runs of `pixdiag2.euo` while `GreyWatch.ps1` read the
window every 16 ms): all 50 timed reads gave the game colour; the first read took 0 to 16 ms (94 to 141 ms with
the check before), so no check ran. The watch saw no grey frame during the runs, and one at 13:30:14.8, about 9 s
after the last run ended: the outside source again. The grids took 250 to 406 ms against 141 to 250 ms in the
earlier runs, with the watch copying the whole 2560x1529 window every 16 ms at the same time. Without the
watch, the timing script (13:31 to 13:33, this branch's `EUOCli.exe`, `main`'s, this branch's, `main`'s) gave the
same times: 17.1 and 16.9 s against `main`'s 17.1 and 17.1 s, polls 99 to 101 then 62 ms each in both builds,
grids 250 to 297 ms against 265 to 329 ms.

Then the beta 7.0.119.0 on Intel (`opengl32.dll` and `igxelpicd32.dll` loaded, so it still gets the check),
`FlashProbe2.ps1` (`FlashProbe.ps1` that also counts a read's distinct colours and the share of its most common
colour, so a flash of any colour shows), twice (13:36 and 13:43), the owner watching: `PrintWindow` changed
nothing. All 192 reads of each run, 144 of them right after, 16 ms after and 50 ms after 48 calls, showed the same
picture (99 colours, the most common 76% of the grid, no grey), and the owner saw no flash. The measure holds: a
GDI read and a capture taken one after the other were 100% equal (194 colours), and no point changed over 1.5 s,
so a blanked frame would have shown.

Then the beta on NVIDIA again (the owner's yes: Windows' per-app GPU preference `GpuPreference=2;` for
`UOCH_n0p3_Client00.exe`, the beta's copy, under `HKCU\Software\Microsoft\DirectX\UserGpuPreferences`; restarted
14:27, `nvoglv32.dll` loaded), with the builds stamped `da518a5`: the stale state again (GDI 2 colours, 1188 of 1296
grid points grey; a capture 183 colours, no point equal). `FlashProbe2.ps1` (14:33, 48 `PrintWindow` calls): the
owner saw no flicker. The probe's own reads can't show it there, since all of them read the stale picture.

Then `tests/euo/pixel-capture-hand-test.euo` on that beta, three times (the owner's yes, `EUOCli run --client 1`),
with the `da518a5` builds, which have every rule:

| | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| First read (with the check) | 140 ms | 203 ms | 157 ms |
| Grids 1, 2, covered: 500 reads | 219, 265, 328 ms | 1000, 1062, 656 ms | 344, 406, 641 ms |
| Colours (grid 1) | 251 | 251 | 266 |
| Grid 2 / covered grid equal to grid 1 | 100% / 98% | 100% / 98% | 100% / 98% |
| Backpack's middle saved | 1343,546: 0 | 1549,645: 2064 | 179,166: 2064 |
| `cmppix` sees it closed | FAIL, 1200 polls of 134 ms | 38 polls of 158 ms | 15 polls of 170 ms |
| Reopened at | (not reached) | 64,64, not 1434,543 | 80,80, not 64,64 |
| Result | 5 pass, 1 fail | 6 pass, 0 fail | 6 pass, 0 fail |

- Run 1 failed on the beta's see-through (grid) backpack skin: the backpack's middle showed the black background, so
  closing the backpack changed nothing. The owner switched the skin off, and the hand test's header now says to.
- The beta opened the backpack again at a new place each time (64,64, then 80,80), so the "colour comes back"
  check could not run with this build on NVIDIA. It passed there earlier in the day, before the flat, undrawn and
  OpenGL rules; none of them touches a window in capture mode except the survey of each capture, which the
  covered grids and the polls went through.
- Run 2's grids were 3 to 4 times slower than runs 1 and 3, with the same build and mode; the beta was slower to
  give a capture then. Nothing failed.

Then, on the same beta (the owner's yes), `KalOcrDiag.euo` with the book at 1169,468: KalOCR's two colours read
right (16777215 and 16185078), and the header and first row map is equal to the night's NVIDIA and Intel runs in
all 16,856 pixels. Inside the book, the step-4 map differs in 41 of 17,556 cells, and each of them is the diag's
`?`: its 84-colour list was full before that colour came up, because what is around the book differs. No cell
with a listed colour differs. `getBodInfo` read the same 10 rows as the book shows, in 1.3 s (2.6 s on NVIDIA
in the night, 1.4 s on Intel).

## 8. Open

- The reporter's PC: the final proof is their run of a test build.
- A display scale above 100%.
- User-side workaround for EasyUO 1.5/1.6 and older Reforged versions: on the integrated GPU (Windows Settings >
  Display > Graphics, "Power saving" for the beta's exe) the beta reads correctly here (run A). Setting NVIDIA's
  "Vulkan/OpenGL present method" to "Prefer native" is the community's advice and was not tried.
