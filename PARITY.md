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
| Daily leaderboards (one board per game per day; first round of the day counts; top 10, your rank, how many played; ties share a rank; Flag Match ties broken by seconds left; 100 of Us lower wins; names filtered with the caption blocklist; hold/⚑ to report, 3 reports hide a name) | `api/leaderboard.js`, `src/leaderboard.js`, `src/Leaderboard.jsx` (Word Hunt Map of the Day `wh`, Flag Match `f`, Space Facts `r`) | `Leaderboard.swift` (`LeaderboardAPI`, `LeaderboardPanel`, `TodayBoard`, `BoardButton`), posted from `DailyStore.record` (Word Hunt `w`, Flag Match `f`, Space Facts `r`, Magnitudle `m`, 100 of Us `h`) | ✅ both (web adds Magnitudle `m` and 100 of Us `h` from pasted share text) |
| Friend streaks (days in a row you and a friend in the same chat both finished a daily game; the chat shares a random token through its bubbles (`ps`), the server counts a day once 2 devices played it; shown in the Messages bar, a home card, and the bubble caption (`pn`)) | `friendStreaks.js` (link instead of a chat: Home → "Start a streak with a friend" makes `#ps=<token>&pn=<name>`; opening it adds the friend; finishing any daily game counts today with every friend, via `dailyStore.record`), `Today.jsx` (friend cards) | `FriendStreaks.swift`, `GameSession.swift`, `MessagesViewController.swift`, `RootView.swift` (`FriendStreakCard`, `FriendStreakBadge`), `api/streaks.js` | ✅ both (web pairs by link, iOS by chat) |
| Streaks (days in a row you finished any daily game, plus one per game) | `src/dailyStore.js` (`streak`, `anyStreak`), `Today.jsx` (home + rows), `Leaderboard.jsx` (streak line) | `DailyStore.swift` (`streak`, `anyStreak`), `RootView.swift` (home + rows + compact bar), `Leaderboard.swift` (`StreakLine`) | ✅ both |
| Flag Match (daily quiz the same for everyone, then practice rounds; timed flag→country quiz, 12 flags, 60 s (back to 12 on 2026-11-29), getting harder: tiers 1→5 spread across the 12 flags, look-alike wrong answers from flag 3) + challenge | `flags.js`, `FlagMatch.jsx`, `share.js` (`#f=`) | `FlagMatchView.swift`, `FlagMatchGame.swift`, `Flags.swift` (daily seed `hashStr("flags-"+UTC day)`; bubble `g=f`, `ks` = flags right) | ✅ both |
| Random Cafe (not daily, no streak: share your location ("while using"; the browser's or iOS's prompt, explained first) or type a place; `api/cafes.js` finds cafes nearby in OpenStreetMap (Overpass; typed places through Nominatim), coordinates rounded to 3 decimals, 1.5 km then 5 km, nothing stored; a map shows every cafe nearby (web: MapLibre on OpenFreeMap's Positron basemap, tilting in on the pick; iOS: MapKit without points of interest, tilted 3D landing on iOS 17), and the spin hops from pin to pin, slowing down, before landing on the pick (gradient pin with a pulse; reroll avoids repeats; reduced motion skips the spin); pick the day (today + 6), the time (custom picker: big time, ‹ › 15 minutes, quick picks morning/brunch/lunch/afternoon/evening, tap the time for any time), and where to meet (optional free text, left out of the plan when blank); send with a filled button that breathes slowly (still with Reduce Motion) and gives a haptic tap (iOS `Haptics.send`; web `navigator.vibrate` where supported); send the plan; the recipient sees the plan, Open in Maps, and I'm in) | `Cafe.jsx`, `CafeMap.jsx`, `TimePicker.jsx`, `cafe.js`, `cafe.css`, `api/cafes.js` (invite link `#meet=` base64url JSON; Share sheet or clipboard; I'm in = share text back) | `RandomCafe.swift` (`RandomCafe`, `CafeLocator`), `RandomCafeView.swift` (`CafeMapView`, `CafeTimePicker`); `Meetup` in `GameMessage.swift` (bubble `g=a`, `mc` cafe, `ma` address, `mla`/`mlo`, `mt` epoch seconds, `mw` where to meet (optional), `mr=in` for the I'm in reply); the host app has an Allow location button, since Messages may not show the prompt | ✅ both |
| Daily Sammy prototype (one prompt a day, niche answers score more; community games below, Magnitudle card with ad slot) | own page `/mobile/daily/`: `daily/index.html`, `src/daily/` | — | 🌐 web only (prototype) |
| Caption the Art (renamed from Caption the Meme 2026-11-29; daily: one silly public-domain portrait a day (Ducreux, Arcimboldo, Hals, Caravaggio…) from `api/_memes.js`, loaded from Wikimedia Commons, same for everyone; write a caption, friends reply with theirs). Replaced Doodle on 2026-11-26 | `Caption.jsx`, `caption.css` (same board: submit, then see and vote on everyone's; ⚑ hides an author locally; share yours as a `#ct=…&cn=…&cd=…` link, which opens with your caption on top, like a bubble) | `Caption.swift` (pixel-art stand-ins while loading), `CaptionView.swift`, `CaptionsAPI.swift`, `MemeImages.swift` (template = server's `memeFor(day)`; bubble `g=c`, `kd` day, `ct` caption; no score). Shared board: submit (name optional), then see everyone's captions and vote once, not for your own; served by `api/captions.js` | ✅ both |
| Space Facts (replaced Scroll Recall 2026-12-20; flagged "new today" on Home until played, and "new every day" with a countdown to the next set on its own screen; daily: 8 multiple-choice space questions, the same for everyone, from a bank of 132 in `spacefacts.json` (right answer listed first); one fixed shuffle of the bank (`hashStr("spacefacts-order")`), each day takes the next 8 so nothing repeats for ~16 days; choices shuffled with `hashStr("spacefacts-"+day)`; picking an answer reveals a fact, tap on when read; progress bar of right/wrong; result screen with the day's facts; leaderboard `r` out of 8; score to chat) | `SpaceFacts.jsx`, `spacefacts.js`, `spacefacts.css`, `src/spacefacts.json` (share text copies 🟩🟥 row) | `SpaceFactsView.swift`, `SpaceFacts.swift`, `Resources/spacefacts.json` (bubble `g=r`, `ks` = right of 8, `kr` = 1/0 per question; sends itself when done, like Scroll Recall did) | ✅ both |
| Synillion (samarei.com's daily synonym game, Sam's own: 3 words a set, name a synonym, the rarer the answer, the more it scores: per word the Synillion 💎 100, ultra rare (3000 m+) 85, rare (800 m+) 60, common (200 m+) 30, easy 10, no answer 0; a set scores the average out of 100 and today's score is the first set (Sam, 2026-12-26); listed answers checked on the device from 16-hex SHA-256 hashes of `day|round|slot|normalized`, with word-form `variants`; unlisted guesses go to samarei's judge; 3 tries a word, skip; 💎 for the day's Synillion; the first set counts for the streak (`y`), then "dive 3 more" through 5 sets; reveals the rarest answers after each set; progress saved per day under samarei's own key `synillion2:<day>`; no leaderboard) | `Synillion.jsx`, `synillion.js`, `synillion.css` (calls `/api/synillion` on samarei.com hosts, otherwise our pass-through `api/synillion.js`; Share copies samarei's share text) | `Synillion.swift` (`Synillion`, `SynillionGame`; CryptoKit hash; calls `https://www.samarei.com/api/synillion` directly), `SynillionView.swift` (bubble `g=y`, `ks` = today's score out of 100, `kr` = one line of marks per set; Share your dive = samarei's share text) | ✅ both |
| Book Club (a shelf of 16 great public-domain books from Project Gutenberg, split server-side into ~1,500-word daily parts (≈7 min) that start fresh at chapters; commit to one part a day; a reader with chapter headings, A−/A+ text size, prev/next part and "I read part N"; your streak = days in a row you finished a part (also the `b` game streak), the club's streak = days in a row anyone in it did; members list with each reader's part, streak and a tick for today; switching the club's book keeps everyone's place per book; offline fallback keeps progress on the device; no leaderboard) | `Books.jsx`, `books.js`, `books.css` (club from `#club=<room>` link or this browser's own; Invite copies the link) | `BooksView.swift`, `Books.swift` (`BookClub`, `BookAPI`; club = the chat's friend-streak token, merged server-side when two phones' tokens converge; INVITE THIS CHAT sends an invite bubble; after a part, SEND TO CHAT sends `g=b`, `ks` = part, `kr` = your streak, `st` = book title) — server `api/books.js`, shelf + splitter `api/_books.js` | ✅ both |
| Screenplay (shared Google-Docs-style screenplay written together a few lines a day: scene/action/character/parenthetical/dialogue/transition lines on a white Courier page; Enter makes the next element (scene→action, character→dialogue, dialogue→character…), Tab or the toolbar changes it, typing INT./EXT. makes a scene heading and "…TO:" a transition; anyone in the room edits any line, live (2.5 s polling, edits saved ~0.5 s after typing stops), colored bar per writer, name tags where others are typing; script streak = days in a row someone wrote, plus your own Screenplay streak (`s`); a daily scene prompt; offline fallback saves on the device; no leaderboard) | `Screenplay.jsx`, `screenplay.js`, `screenplay.css` (room from `#s=<room>` link or this browser's own; Share copies the link; Copy as text; New script) | `ScreenplayView.swift`, `Screenplay.swift` (`ScriptEditor`, `ScriptAPI`; room = the chat's friend-streak token, merged server-side when two phones' tokens converge; WEB LINK opens the same script on the web; bubble `g=s`, `ks` = your lines today, `ct` = your latest line, `st` = title) — server `api/scripts.js`, prompts `api/_scriptPrompts.js` | ✅ both |
| Pixel-art look, the default (8-bit dusk sky, square bevelled boxes, pixel display font) | `pixel.css` (Silkscreen + Space Mono fonts; every rule scoped to `:where(html:not([data-theme='sleek']))`) | `PixelArt.swift` (5×7 bitmap font, sprites) | ✅ both |
| Sleek look, the only look since 2026-12-26 (no switch; the pixel code stays underneath and still draws the iMessage bubble pictures): the samarei.com look (white page, black serif headings in lowercase, system sans for small UI text, white cards with a gray hairline and 8px corners and no shadows, tiny uppercase gray labels, and samarei's green → teal → lavender gradient on button borders and labels (`.grad-btn`/`.grad-text` style, pastel fill on press), the game of the day and the "word" in the title; game icons stay the pixel sprites in their own solid colors (Sam's pick, 2026-12-20); system fonts) | `sleek.css` (everything under `html[data-theme='sleek']`, same `--creative-gradient` variables as samarei.com), `theme.js`, inline script in `index.html` (applied before first paint) | `Sleek.swift` (`Look`, `Clean`, `CleanStyle`, `CleanBox`, `CleanText`, `CleanSky`; `Look.sleek` is always true); the pixel primitives in `PixelArt.swift` draw these when Sleek is on, so no screen has its own Sleek code (`Pixel.edge`/`Pixel.dropShadow` for the few outlines) | ✅ both |
| Home (replaces the old mode picker on the web): day number, each game's pixel sprite as its icon (web: `Sprite.jsx` + `sprites.js`, the same 12×12 sprites as `Game.sprite`), friend streak cards, game of the day, your streak, Our games, More daily games (Magnitudle, 100 of Us) | `Today.jsx`, `today.js` (`OWN_GAMES`, `WEB_GAMES`), `today.css` | `RootView.swift` (`GameMenu`; compact bar scrolls all games) | ✅ both |
| Game of the day (one featured game a day in turn; day 1 = 2026-11-18, local calendar; played-today ticks) | `today.js` (`ROTATION` = the App Store rotation: Word Hunt ↔ Flag Match; ▶ PLAY on Word Hunt opens today's Map of the Day) | `DailyStore.swift` (`Daily.rotation`) | ✅ both (TestFlight builds also rotate Magnitudle and 100 of Us) |
| Magnitudle, 100 of Us (made by their creators, here with their permission): open on the creator's site, then paste the share text or type the score; it counts toward streaks and today's leaderboard (iOS: and sends a bubble) | `External.jsx`, `today.js` (`parseScore`, same rules as `ScoreParser`) | `ExternalGameView.swift` (`ScoreParser`), `SammyWordApp.swift` (`ForwardGameLinks`) | ✅ both |
| Magnitudle, 100 of Us — TestFlight builds (`HOSTED_EMBED`): the real site in a web view; the finished score sends itself (`g=m/h` + `ks/kd/kr/cn`) | — | `WebGameView.swift`, `ScoreImageRenderer.swift` | ⚠️ iOS only |
| Magnitudle and 100 of Us played in the Sammy Word app with their ads (creators said yes, 2026-11-24/26; ads aren't allowed inside an iMessage extension, guideline 4.4). The extension's "Play in Sammy Word" opens `sammyword://play/<m\|h>`; the app shows the site full screen (off-site links and ad clicks go to Safari) and offers the score as a Messages bubble via `MFMessageComposeViewController` | — | `ExternalGameView.swift` (`InAppGameView`), `WebGamePage.swift` (shared web view engine), `SammyWord/HostedGame.swift`, `SammyWordApp.swift` (`ForwardGameLinks`) | ⚠️ iOS only |

- **App icon (Sam, 2026-12-26):** the samarei S, black serif on white (app, iMessage icons, App Store). Score pictures sent to the chat are sleek too (white, gradient band, round tiles, serif score); Magnitudle and 100 of Us keep their sites' colors.
- **Pixel bursts (Sam, 2026-12-26).** 54 small 8x8 pixel icons in `src/bursts.json` = `ios/SammyWordMessages/Resources/bursts.json` (byte-identical), tagged by game. A few pop out (random, the game's own twice as likely) on: a Word Hunt word (more for longer words), a right Flag Match / Space Facts answer, a Synillion answer (more the rarer), Random Cafe landing on a pick, Reroll, sending the invite and I'm in, Caption submit and vote, Book Club commit and read, Screenplay new line, Magnitudle / 100 of Us save, every share / send to chat. Web: `src/burst.js` (`burst()`, `data-burst="<game>"`), iOS: `Bursts.swift` (`.burst(_:on:)`, `.burst(_:when:)`, `.burstOnTap(_:)`) with a light haptic; reduced motion shows one icon in place.
- **Corners (Sam, 2026-12-26): super round.** Cards 26 (web px / iOS pt, continuous on iOS), buttons, inputs and chips are pills, Word Hunt tiles 14; book covers, the screenplay page and progress dots stay square.

## Known gaps / platform differences

- **Krillion and Eraly removed (2026-12-20).** Only games whose creators gave
  permission stay: Magnitudle and 100 of Us (emails 2026-11-24/26, see
  `outreach/`). Krillion never answered and Eraly asked to stay out. Old
  bubbles with `g=k` or `g=e` no longer open anything. The TestFlight rotation
  is now Word Hunt → Flag Match → Magnitudle → 100 of Us.
- **Sleek (2026-12-20).** First drafted as a metallic chrome look; Sam
  didn't like it, so it now follows samarei.com instead. Chat bubbles (`ScoreImageRenderer`) keep the pixel
  art in both looks, because the friend who receives one may be on either. On
  iOS the host app and the iMessage extension keep separate settings (they
  don't share defaults); each has the switch on its home screen. The iOS side
  was written without an Xcode build in the authoring environment: run the
  `xcodebuild` check in `CLAUDE.md`, then look at both looks in
  `SammyWordPreview`.
- **Synillion's judge (2026-12-20).** samarei.com's judge allows 60 unlisted
  guesses a day per visitor (by IP). iOS and the web app on samarei.com/mobile
  call samarei directly, so each player has their own 60. The web app on
  sammyword.vercel.app has no CORS access to samarei, so it goes through
  `api/synillion.js`, and everyone there shares that server's 60; when it's
  spent, the player is told to try a listed word or finish on samarei.com.
  Listed answers never need the judge.
- **Space Facts replaced Scroll Recall (2026-12-20)** and keeps its letter
  `r`, so streaks and old bubbles carry over (an old Scroll Recall bubble
  opens today's Space Facts). Its leaderboard is now out of 8.
- **Deep Cut was removed (2026-12-25).** It was web-only; its prompt bank
  lives on in `concepts/deepcut.*` for the old concept pages, and the
  community daily's matcher moved to `src/daily/match.js`.
- **Friend streaks on the web (2026-12-20)** pair by link, not by chat: one
  link per friend. A web streak and an iOS chat streak with the same person are
  separate streaks (different tokens).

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
  you pick a board shape and keeps Deep Cut. (Caption the Art reached the web on
  2026-12-20: there you share your caption as a link instead of a bubble.)
- **Two iOS builds from one codebase.** App Store builds play Magnitudle and
  100 of Us in the Sammy Word app (see the matrix) and the game of the day
  rotates only our own games (Word Hunt ↔ Flag Match), as on the web. TestFlight
  builds are archived with `SWIFT_ACTIVE_COMPILATION_CONDITIONS="HOSTED_EMBED"`:
  the sites play inside Messages and four games rotate (Word Hunt → Flag Match
  → Magnitudle → 100 of Us). The web opens the two sites in a new tab.
- **How hosted results are read (TestFlight builds).** Both share
  `WebGameView`: a per-game script injected at document start spots the
  finished result, and a round finished in front of us sends itself
  (`MSConversation.send`, falling back to staging in the input field).
  - Magnitudle: reads the result screen ("ACTUAL ANSWER", "N /100") and waits
    for the counting-up score to hold still for 2 s. Live = the estimate box
    was seen first.
  - 100 of Us: reads `turnsout:v1` → `games["100-of-us"].results[day]`
    (`g` guess, `a` answer) once "Turns out" shows; score = |g − a|, lower wins.
- **Game of the day.** Day 1 = 2026-11-18, local calendar, on both; ticks
  for games finished today. The web home (`Today.jsx`) replaced its old mode
  picker on 2026-12-20.
- **Leaderboards (2026-11-29).** Both call `api/leaderboard.js` (web same-origin,
  iOS `https://sammyword.vercel.app`). Boards are shared where the puzzle is
  the same: Flag Match (`f`, UTC date) and Space Facts (`r`, day number).
  Word Hunt is split because the boards differ: the web's Map of the Day is the
  heart shape (`wh`), iOS plays the classic 4×4 (`w`). The creators' games
  (`k/m/h/e`) are iOS-only and keyed by the site's own puzzle number, so a
  score typed in without its share text has no board. Caption the Meme
  (it has its vote board), Book Club, Screenplay, Synillion and Random Cafe
  have no daily leaderboard.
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

| Letters | Points | Flag Match |
| --- | --- | --- |
| 3 → 100, 4 → 400, 5 → 800, 6 → 1400, 7 → 1800, 8+ → 2200 | | Web: +100 per correct answer. iOS: flags right out of 5 (same quiz rules, the bubble shows the count) |

Caption the Meme (iOS): no score; the caption is the result (shown as "captioned" in the played-today tick).
Round lengths: Word Hunt 30 s (was 80 s), Flag Match 12 flags in 60 s (5 from 2026-11-26 to 11-29), both platforms.
Flag Match's country list (114 countries with tiers 1–5), look-alike groups and `buildQuiz` steps must match byte-for-byte between `src/flags.js` and `Flags.swift`; `src/spacefacts.json` and `Resources/spacefacts.json` must be identical, and so must the sprites in `src/sprites.js` and `Game.sprite`.
