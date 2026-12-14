# Feature parity: web ↔ iOS

Sammy Word ships as **two independent codebases** that must stay feature-equal:

- **Web** — Vite + React prototype in the repo root (`src/`, `api/`).
- **iOS** — native iMessage extension in `ios/SammyWordMessages/`.

They share **no source** — every feature is hand-implemented (and hand-ported)
on each side. This file is the contract that keeps them in sync.

> **Rule:** any change that adds, removes, or alters user-facing behavior on
> either platform MUST be mirrored on the other in the same change, and this
> table MUST be updated to match. If you intentionally leave a gap, record it in
> "Known gaps" below with a reason. (See the repo `CLAUDE.md`.)

## Feature matrix

| Feature | Web files | iOS files | Status |
| --- | --- | --- | --- |
| Word Hunt (drag-to-spell, 80s timer, scoring) | `App.jsx`, `board.js` | `WordHuntView.swift`, `WordHuntGame.swift`, `Scoring.swift` | ✅ both |
| Board shapes (classic/donut/plus/diamond/heart) | `board.js` (`MAPS`, `HEART`) | `GameBoard.swift` (`GameMap`; iOS plays the classic 4×4 only) | ⚠️ web picks shapes |
| Guaranteed-"fun" boards (vowel band + ≥2 core vowels + solver gate: ≥8 words len ≥5 & ≥12 words len 4) | `board.js` (`generateBoard`, `minLong=8`/`minMid=12`) | `BoardGenerator.swift` | ✅ both |
| Daily board (same board for everyone, seeded from the UTC day) | `board.js` (`generateDailyBoard`) | `BoardGenerator.dailyBoard` | ✅ both |
| Dictionary + board solver (curated ~57k common-word list) | `board.js` (`buildTrie`/`solveBoard`), `public/words.txt` | `WordDictionary.swift`, `Resources/words.txt` | ✅ both |
| Length-scaled haptics | `App.jsx` (`hapticForWord`) | `Haptics.swift` | ✅ both |
| Challenge a friend (Word Hunt, both players' words, head-to-head results) | `share.js`, `App.jsx` (`Compare`/`ScoreDuel`) | `FriendBanner` + score bubble (`g=w`, `ks` score, `kd` day, `kr` best 3 words) | ⚠️ iOS shows score to beat, not both word lists |
| Daily leaderboards (one board per game per day; first round of the day counts; top 10, your rank, how many played; ties share a rank; Flag Match ties broken by seconds left; 100 of Us lower wins; names filtered with the caption blocklist; hold/⚑ to report, 3 reports hide a name) | `api/leaderboard.js`, `src/leaderboard.js`, `src/Leaderboard.jsx` (Word Hunt Map of the Day `wh`, Flag Match `f`, Scroll Recall `r`) | `Leaderboard.swift` (`LeaderboardAPI`, `LeaderboardPanel`, `TodayBoard`, `BoardButton`), posted from `DailyStore.record` (Word Hunt `w`, Flag Match `f`, Scroll Recall `r`, Krillion `k`, Magnitudle `m`, 100 of Us `h`, Eraly `e`) | ⚠️ see gaps |
| Friend streaks (days in a row you and a friend in the same chat both finished a daily game; the chat shares a random token through its bubbles (`ps`), the server counts a day once 2 devices played it; shown in the Messages bar, a home card, and the bubble caption (`pn`)) | — | `FriendStreaks.swift`, `GameSession.swift`, `MessagesViewController.swift`, `RootView.swift` (`FriendStreakCard`, `FriendStreakBadge`), `api/streaks.js` | ⚠️ iOS only |
| Streaks (days in a row you finished any daily game, plus one per game) | `src/dailyStore.js` (`streak`, `anyStreak`), `App.jsx` (`ModeSelect`), `Leaderboard.jsx` (streak line) | `DailyStore.swift` (`streak`, `anyStreak`), `RootView.swift` (home + rows + compact bar), `Leaderboard.swift` (`StreakLine`) | ✅ both |
| Flag Match (daily quiz the same for everyone, then practice rounds; timed flag→country quiz, 12 flags, 60 s (back to 12 on 2026-11-29), getting harder: tiers 1→5 spread across the 12 flags, look-alike wrong answers from flag 3) + challenge | `flags.js`, `FlagMatch.jsx`, `share.js` (`#f=`) | `FlagMatchView.swift`, `FlagMatchGame.swift`, `Flags.swift` (daily seed `hashStr("flags-"+UTC day)`; bubble `g=f`, `ks` = flags right) | ✅ both |
| Deep Cut (rare-answer trivia) + challenge | `deepcut.js`, `DeepCut.jsx`, `src/deepcut.json`, `share.js` (`#d=`) | — | 🌐 web only |
| Daily Sammy prototype (one prompt a day, niche answers score more; community games below, Magnitudle card with ad slot) | own page `/mobile/daily/`: `daily/index.html`, `src/daily/` | — | 🌐 web only (prototype) |
| Caption the Art (renamed from Caption the Meme 2026-11-29; daily: one silly public-domain portrait a day (Ducreux, Arcimboldo, Hals, Caravaggio…) from `api/_memes.js`, loaded from Wikimedia Commons, same for everyone; write a caption, friends reply with theirs). Replaced Doodle on 2026-11-26 | — | `Caption.swift` (pixel-art stand-ins while loading), `CaptionView.swift`, `CaptionsAPI.swift`, `MemeImages.swift` (template = server's `memeFor(day)`; bubble `g=c`, `kd` day, `ct` caption; no score). Shared board: submit (name optional), then see everyone's captions and vote once, not for your own; served by `api/captions.js` | ⚠️ iOS only |
| Scroll Recall (daily: 8 NASA public-domain reels; each fact is read aloud by a robot-ish voice (Fred where available) and shown at the bottom, no meme captions; a reel moves on after ~8 s and once its fact is read, or drag it up (it follows your finger, the next reel underneath); hold a finger on it to play at 2× (the reel's clock runs 2× too); no going back; then 5 questions; score to chat) | `Reels.jsx`, `reels.js`, `src/reels.json` | `ReelsView.swift` (`Narrator`), `Reels.swift`, `Resources/reels.json` (bubble `g=r`, `ks` = right of 5, `kr` = 1/0 per question) | ✅ both |
| Book Club (a shelf of 16 great public-domain books from Project Gutenberg, split server-side into ~1,500-word daily parts (≈7 min) that start fresh at chapters; commit to one part a day; a reader with chapter headings, A−/A+ text size, prev/next part and "I read part N"; your streak = days in a row you finished a part (also the `b` game streak), the club's streak = days in a row anyone in it did; members list with each reader's part, streak and a tick for today; switching the club's book keeps everyone's place per book; offline fallback keeps progress on the device; no leaderboard) | `Books.jsx`, `books.js`, `books.css` (club from `#club=<room>` link or this browser's own; Invite copies the link) | `BooksView.swift`, `Books.swift` (`BookClub`, `BookAPI`; club = the chat's friend-streak token, merged server-side when two phones' tokens converge; INVITE THIS CHAT sends an invite bubble; after a part, SEND TO CHAT sends `g=b`, `ks` = part, `kr` = your streak, `st` = book title) — server `api/books.js`, shelf + splitter `api/_books.js` | ✅ both |
| Screenplay (shared Google-Docs-style screenplay written together a few lines a day: scene/action/character/parenthetical/dialogue/transition lines on a white Courier page; Enter makes the next element (scene→action, character→dialogue, dialogue→character…), Tab or the toolbar changes it, typing INT./EXT. makes a scene heading and "…TO:" a transition; anyone in the room edits any line, live (2.5 s polling, edits saved ~0.5 s after typing stops), colored bar per writer, name tags where others are typing; script streak = days in a row someone wrote, plus your own Screenplay streak (`s`); a daily scene prompt; offline fallback saves on the device; no leaderboard) | `Screenplay.jsx`, `screenplay.js`, `screenplay.css` (room from `#s=<room>` link or this browser's own; Share copies the link; Copy as text; New script) | `ScreenplayView.swift`, `Screenplay.swift` (`ScriptEditor`, `ScriptAPI`; room = the chat's friend-streak token, merged server-side when two phones' tokens converge; WEB LINK opens the same script on the web; bubble `g=s`, `ks` = your lines today, `ct` = your latest line, `st` = title) — server `api/scripts.js`, prompts `api/_scriptPrompts.js` | ✅ both |
| Pixel-art look (8-bit dusk sky, square bevelled boxes, pixel display font) | `pixel.css` (Silkscreen + Space Mono fonts) | `PixelArt.swift` (5×7 bitmap font, sprites) | ✅ both |
| Mode picker | `App.jsx` (`ModeSelect`: Word Hunt / Flag Match / Deep Cut / Scroll Recall / Book Club / Screenplay) | `RootView.swift` (`GameMenu`: Our games + More daily games; compact bar scrolls all games) | ⚠️ different game lists |
| Game of the day home (one featured game a day in turn, day number, played-today ticks, streak) | — | `RootView.swift` (`GameMenu`), `DailyStore.swift` (`Daily.rotation`) | ⚠️ iOS only |
| Krillion, Magnitudle, 100 of Us, Eraly — App Store builds: open on the creator's site in Safari, then paste the share text or type the score to send a bubble | — | `ExternalGameView.swift` (`ScoreParser`), `SammyWordApp.swift` (`ForwardGameLinks`) | ⚠️ iOS only |
| Krillion, Magnitudle, 100 of Us, Eraly — TestFlight builds (`HOSTED_EMBED`): the real site in a web view; the finished score sends itself (`g=k/m/h/e` + `ks/kd/kr/cn`) | — | `WebGameView.swift`, `ScoreImageRenderer.swift` | ⚠️ iOS only |

| Magnitudle and 100 of Us played in the Sammy Word app with their ads (creators said yes, 2026-11-24/26; ads aren't allowed inside an iMessage extension, guideline 4.4). The extension's "Play in Sammy Word" opens `sammyword://play/<m\|h>`; the app shows the site full screen (off-site links and ad clicks go to Safari) and offers the score as a Messages bubble via `MFMessageComposeViewController` | — | `ExternalGameView.swift` (`InAppGameView`), `WebGamePage.swift` (shared web view engine), `SammyWord/HostedGame.swift`, `SammyWordApp.swift` (`ForwardGameLinks`) | ⚠️ iOS only |
| Eraly stays a Safari link in every build (its creators asked to stay out until they've tried the app, 2026-11-24) | — | `RootView.swift` (`GameScreen`) | ⚠️ iOS only |

## Known gaps / platform differences

- **Book Club (2026-12-14).** Same room model as Screenplay: iOS has one
  club per chat (its friend-streak token), the web has this browser's own club
  or one opened from a `#club=` link; only iOS sends bubbles. Book text comes
  from gutenberg.org at request time (cached at the CDN for 30 days per part),
  so the parts for a book only change if Gutenberg's file or the splitter in
  `api/_books.js` changes. The splitter was tuned on GitHub mirrors of the
  Gutenberg texts (gutenberg.org wasn't reachable while building this); check a
  couple of books' part 1 on the deployed site, especially Gatsby and the
  Odyssey, which weren't in the mirror. iOS was not compiled in the authoring
  environment either: run the `xcodebuild` check in `CLAUDE.md` before merging.
- **Screenplay rooms (2026-12-13).** iOS writes one script per chat (the
  room is the chat's friend-streak token, so it needs no extra setup); the web
  writes this browser's own script or one opened from a `#s=` link, and iOS's
  WEB LINK button gives that link for a chat's script. Only iOS sends bubbles
  (the web has no chat), and only iOS line editing lacks Tab/Backspace-to-delete
  (the toolbar's element buttons and DEL do the same on a phone keyboard). The
  iOS side was written without an Xcode build in the authoring environment:
  run the `xcodebuild` check in `CLAUDE.md` before merging.

- **Daily Sammy is a web-only prototype (2026-11-26).** It is its own page at
  `/mobile/daily/`, separate from the app's mode picker, so the App Store build
  is untouched. Port it to iOS only once the game and scoring are settled; the
  answer shares are hand-made seed estimates until live tallies exist. The
  Magnitudle card's ad slot is a labelled placeholder awaiting their creative.

- **Own games are back on iOS (by request, 2026-11-23).** Word Hunt and Flag
  Match were restored from git (`59445d3^`) and redrawn in the pixel style, and
  a new turn-based game, Doodle, was added (replaced by Caption the Meme on
  2026-11-26). iOS plays each day's board/quiz
  (same for everyone), then lets you practice on random ones; web still lets
  you pick a board shape and keeps Deep Cut. Caption the Meme is iOS-only because
  it needs Messages to trade captions between players; the web has no chat to
  send them through.
- **Two iOS builds from one codebase.** App Store builds can't embed other
  people's sites without their permission, so the four web games open in
  Safari there (a Messages extension can only open its own app, so the app
  passes the link on to Safari, for those four sites only) and the game of the
  day rotates only our own games (Word Hunt ↔ Flag Match). TestFlight builds
  are archived with `SWIFT_ACTIVE_COMPILATION_CONDITIONS="HOSTED_EMBED"`: the
  sites play inside Messages and all six daily games rotate (Word Hunt →
  Krillion → Flag Match → Magnitudle → 100 of Us → Eraly). The web prototype
  has none of the hosted games.
- **How hosted results are read (TestFlight builds).** All four share
  `WebGameView`: a per-game script injected at document start spots the
  finished result, and a round finished in front of us sends itself
  (`MSConversation.send`, falling back to staging in the input field).
  - Krillion: auto-presses "Begin descent"; reads `krillion:stats:v1` history.
  - Magnitudle: reads the result screen ("ACTUAL ANSWER", "N /100") and waits
    for the counting-up score to hold still for 2 s. Live = the estimate box
    was seen first.
  - 100 of Us: reads `turnsout:v1` → `games["100-of-us"].results[day]`
    (`g` guess, `a` answer) once "Turns out" shows; score = |g − a|, lower wins.
  - Eraly: auto-presses a visible "Start the journey"; reads
    `eraly:result:<day>` (`total`, `results[].pts`) once the "N/700" screen
    shows.
- **Game of the day (iOS only).** Day 1 = 2026-11-18, local calendar; ticks
  for games finished today and a streak of days the featured game was
  finished (kept on the device, ~60 days). The web keeps its mode picker.
- **Leaderboards (2026-11-29).** Both call `api/leaderboard.js` (web same-origin,
  iOS `https://sammyword.vercel.app`). Boards are shared where the puzzle is
  the same: Flag Match (`f`, UTC date) and Scroll Recall (`r`, day number).
  Word Hunt is split because the boards differ: the web's Map of the Day is the
  heart shape (`wh`), iOS plays the classic 4×4 (`w`). The creators' games
  (`k/m/h/e`) are iOS-only and keyed by the site's own puzzle number, so a
  score typed in without its share text has no board. Deep Cut (web) and
  Caption the Meme (iOS, has its vote board) have no daily leaderboard.
- **Friend streaks (iOS only, 2026-11-29).** They need a chat, which the web
  doesn't have. Results sent from the Sammy Word app itself (Magnitudle, 100
  of Us via the Messages sheet) don't count yet: that sheet doesn't say which
  chat it went to.
- **Compact picker (iOS only).** The Messages bar shows all 8 games in a
  4×2 grid with the streak; the web has no compact mode.
- **Redesign concepts (web only, temporary).** `concepts/` holds three playable
  pixel-art prototypes of the rare-answer game (Motherlode, Liftoff, Quill Duel)
  served at `/mobile/concepts/`. They are exploration, not shipped modes, and are
  not linked from the app.

## Scoring tables (both)

| Letters | Points | Flag Match | Deep Cut (tier → points, from `deepcut.json`) |
| --- | --- | --- | --- |
| 3 → 100, 4 → 400, 5 → 800, 6 → 1400, 7 → 1800, 8+ → 2200 | | Web: +100 per correct answer. iOS: flags right out of 5 (same quiz rules, the bubble shows the count) | Common 100, Solid 250, Rare 500, Deep cut! 1000; miss/timeout 0 |

Caption the Meme (iOS): no score; the caption is the result (shown as "captioned" in the played-today tick).
Round lengths: Word Hunt 30 s (was 80 s), Flag Match 12 flags in 60 s (5 from 2026-11-26 to 11-29), both platforms.
Flag Match's country list (114 countries with tiers 1–5), look-alike groups and `buildQuiz` steps must match byte-for-byte between `src/flags.js` and `Flags.swift`; `src/reels.json` and `Resources/reels.json` must be identical.
