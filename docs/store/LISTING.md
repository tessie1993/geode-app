# Play listing: keywords, screenshots, Console fields

Researched 2026-12-15. The app is not on Play yet, so there is no ranking, impression or
conversion data behind any of this; revisit with Play Console › Store analysis after launch.
"Evidence" below is something seen on a page that day; everything else is judgement.

## Keywords

Evidence: Play search results and autocomplete (`hl=en&gl=US`), 16 competitor listings, Google's
help pages (answer/9898842, 13393723, 9866151, 4448378, 9958766). No keyword volumes: every tool
that has them is paywalled. Google does not publish how it weighs title, short and full
description; "title weighs most, the full description is indexed" is ASO vendors' claim.

| Term | Evidence | Where it is |
|---|---|---|
| music visualizer | Head term. 13 of 16 competitor titles carry the exact phrase; autocomplete has it with "app", "maker", "widget" | Title; full description: first sentence, first heading |
| audio visualizer | Autocomplete; same competitors rank for it | Short description; full description |
| music player, visualizer music player | Far more searched than the niche, and owned by players with 50M+ installs; "visualizer music player" and "audio visualizer music player" are autocomplete entries | Short description; first sentence; heading |
| 3D | "3d music visualizer" results are small apps apart from one at 1M+ | Title, short description, first paragraph |
| music visualizer video maker, visualizer video maker | Autocomplete entries; competitors from 1K to 10M installs | Heading "Visualizer video maker (Pro)"; "music video" twice; "Make videos" in the short description |
| offline music player | Autocomplete entry | "Offline playback" in the player section only, where it is true; the Privacy section says what uses the internet |
| equalizer, lyrics, sleep timer, widget, presets, fractals, 4K, Cast, TV | Autocomplete has "music player with equalizer", "… with lyrics", "music visualizer widget" | Once each, as features |
| microphone, other apps' audio | Most competitors list it | One bullet |

Left out on purpose: live wallpaper (searched, but the app has none), MilkDrop, Winamp and any
streaming service's name (other products), spectrum analyzer (not what this is), VJ, trippy,
psychedelic (autocomplete for them leads elsewhere), and "free", "no ads", "best" in the title
or short description (Play's policy). "Visualizer" appears 6 times in 3970 characters. Competitors
use the word 2 to 15 times, and the two that lead "music visualizer" have the shortest
descriptions (about 165 words), so there is no case for more.

The title is unchanged: it already holds the brand, "3D" and the exact head term in 30 of 30
characters.

## Screenshots

None can be made in the cloud session (no device, no emulator, local Gradle is off limits, and
the one Compose preview in the code is the Performance settings page). They come from your
device. `StoreShotsTest` already takes this exact set from the free app with a demo track; the
workflow that ran it is not in the repository, so run it yourself (not tried in this session):

```bash
./gradlew :app:connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=dev.geode.store.StoreShotsTest \
  -Pandroid.testInstrumentationRunnerArguments.storeshots=1 \
  -Pandroid.testInstrumentationRunnerArguments.storeForm=phone
python3 tools/store_assets_collect.py <folder with raw/shots-phone>   # checks sizes
```

Or by hand, in this order. Play shows the first three most, so they carry the visual, the choice
and the player's own evidence that music is playing. Captions are optional; if you add them,
Play wants them under 20% of the image, with no "best", "new", "free" or "download now".

| # | Screen | State | Caption |
|---|---|---|---|
| 1 | Visuals, full screen, nothing over it | Neon Chrome Sea, music playing | 3D visuals that move with your music |
| 2 | Visuals › Styles | Nebula Dust behind the sheet; Pro badges left visible | 333 visual styles |
| 3 | Visuals, full screen | Nebula Dust | Every drum hit, note and drop |
| 4 | Visuals › Customize | Terra Ridge | Shape every look |
| 5 | Visuals, full screen | Terra Ridge | Fly through 3D scenes |
| 6 | Player | A track playing, artwork showing | A full music player |
| 7 | Studio › Render | The playing song as the source | Make music videos (Pro) |
| 8 | Visuals › Presets | Bulb Classic | More than 700 presets |

Every style above is one a free user keeps (your rule of 2026-11-11). Use your own or
licence-free music with artwork you may show. Clean status bar: full battery and signal, no
notifications.

| Set | Size | Count | Play's rule |
|---|---|---|---|
| Phone | 1080 x 1920 portrait | 8 | 2 to 8; PNG without alpha or JPEG; at least 4 at 1080 px for recommendation slots |
| 7-inch tablet | 1920 x 1080 | 8 | at least 4; 16:9 or 9:16; sides 1080 to 7680 px |
| 10-inch tablet | 2560 x 1440 | 8 | same |

Without a tablet, `adb shell wm size 1920x1080` (and `wm density`) on the phone gives the tablet
layouts, as the old workflow did; `adb shell wm size reset` afterwards. Tablet sets are not
required to publish, only two screenshots are.

Graphics already in `fastlane/.../images`: icon 512 x 512 PNG with alpha, feature graphic
1024 x 500 without alpha; both meet the spec and carry no banned words. Judgement: the feature
graphic shows bars, not the 3D visuals the title promises; a frame of a real style behind the
wordmark would match the screenshots better. Preview video is optional: a YouTube URL, public or
unlisted, ads off, the visuals within the first 10 seconds, and music you hold the rights to
(copyrighted music can put ads on it, which Play refuses).

## Play Console fields

| Field | Value | Why |
|---|---|---|
| App name, short and full description | the three files in `fastlane/metadata/android/en-US` | |
| App or game / Free or paid | App / Free | Pro is an in-app product |
| Category | Music & Audio | 12 of 16 competitors; the video-only tools sit in Video Players & Editors |
| Tags (up to 5) | Take what Manage tags suggests for music players and music and audio first; add a video tag only if one fits "makes videos" | Google publishes no tag list; none could be read from here |
| Contact email | yours; it is shown publicly | required |
| Website, phone | optional | a website is recommended by Play |
| Privacy policy URL | the public address where `privacy-policy-draft.md` is hosted | required, also in App content |
| Feature graphic alt text | BeatRealms 3D wordmark beside a glowing neon eye made of sound waves, over purple equalizer bars | 140 characters at most |
| Screenshot alt text | the Screen and State columns above, one sentence each | |
| Ads | No | |
| App access | All functions available without special access; Pro is a purchase, testable with a licence tester account | no login exists |
| Content rating | answer the IARC questionnaire: no violence, sex, gambling or user-to-user content | Play has no question or rule on flashing light; the warning in the description is voluntary |
| Target audience | 13 and over, or 18 and over; not children | flashing visuals; including children brings the Families policy |
| Data safety | Collected, not shared, encrypted in transit: purchase history and an install identifier, for app functionality and fraud prevention (the Pro check); deletion on request by email. Cast: see Google's Cast SDK data disclosure | judgement from the privacy draft; check each answer yourself |
| Health apps, Financial features, Government, News, Advertising ID | none / no | |
| Foreground service permissions | [permissions.md](permissions.md) | |
| Countries, Pro price | yours | |
| Android TV and Android Auto | leave off for the first release unless you want their separate reviews | the manifest declares both; TV needs its own screenshots and banner |

## Translations

Not done; your call. Play machine-translates a listing that has none, and Google says a real
translation of the description "can lead to better search results". By Play download share
(AppTweak, all categories): India 22%, Brazil 9%, US 7%, Indonesia 7%, Mexico 5%. Vendors name
Germany, Japan, Korea and France for spend. Judgement: pt-BR and es-419 first for reach, de-DE
and ja-JP for a paid one-time Pro; an en-GB copy spelled "visualiser" is cheap. The app itself is
English only (`locales_config.xml`), so a translated page must say so or it will disappoint.
Each locale is one more copy of the numbers that `store-check.sh` and `store-stats.sh` guard.
