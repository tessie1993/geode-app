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
or short description (Play's policy). "Visualizer" appears 6 times in 3997 characters. Competitors
use the word 2 to 15 times, and the two that lead "music visualizer" have the shortest
descriptions (about 165 words), so there is no case for more.

The title is unchanged: it already holds the brand, "3D" and the exact head term in 30 of 30
characters.

## Screenshots

The set is in `fastlane/metadata/android/en-US/images/` (`phoneScreenshots`,
`sevenInchScreenshots`, `tenInchScreenshots`): the redesigned app (#1633) in its default Geode theme, captured
2026-12-23 from the free app on an emulator by `.github/workflows/store-assets.yml` (Actions › Store assets › Run
workflow), then saved as JPEG at quality 95. It runs at the Saver render quality, because High and Balanced time out without a
GPU, so pictures from a real phone at High would look sharper. Take the set again after any change to the app's look, and look at
every picture: a run can catch a system window or a page that is still loading.

Upload in this order; every set has all eight. Play shows the first three most. Captions are optional; if you add them,
Play wants them under 20% of the image, with no "best", "new", "free" or "download now".

| File | Caption | Alt text (140 characters at most) |
|---|---|---|
| `01-visual-neon-chrome-sea` | 3D visuals that move with your music | A coral-like globe over a rippling chrome sea, with lightning across a pink, orange and blue sky |
| `02-styles` | 333 visual styles | Styles page with pictures of Neon Chrome Sea, Black Hole and more, under the running visual |
| `03-visual-glass-orb` | Every song looks different | A patterned glass orb with small floating spheres above flower-shaped platforms |
| `04-customize` | Shape every look | Customize page with quick knobs for shape, motion, colour and depth, and a button to save a preset |
| `05-visual-terrain` | Fly through 3D scenes | A dream landscape of striped hills and mushroom shapes under a glowing, hollow moon |
| `06-player` | A full music player | Music player with a crystal play button, a seek line and Auto Director switched on |
| `07-studio-render` | Make music videos (Pro) | Studio page set to render the playing song as a 1080p video, with shape and size choices |
| `08-presets` | More than 700 presets | Presets page with Save as preset, Import and presets such as Chill, Punchy and Hypno |

Every style shown running is one a free user keeps (your rule of 2026-11-11); the crown marks Pro. Use your own or
licence-free music with artwork you may show if you retake any. Clean status bar: full battery and
signal, no notifications.

| Set | Size | Count | Play's rule |
|---|---|---|---|
| Phone | 1080 x 1920 portrait | 8 | 2 to 8; PNG without alpha or JPEG; at least 4 at 1080 px for recommendation slots |
| 7-inch tablet | 1920 x 1080 | 8 | at least 4; 16:9 or 9:16; sides 1080 to 7680 px |
| 10-inch tablet | 2560 x 1440 | 8 | same |

Without a tablet, `adb shell wm size 1920x1080` (and `wm density`) on the phone gives the tablet
layouts, as the workflow does; `adb shell wm size reset` afterwards. Tablet sets are not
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
| Website, phone | `https://beatrealms3d.pages.dev`, once the new site is live; phone optional | a website is recommended by Play |
| Privacy policy URL | `https://beatrealms3d.pages.dev/privacy-policy` | required, also in App content |
| Feature graphic alt text | BeatRealms 3D wordmark beside a glowing neon eye made of sound waves, over purple equalizer bars | 140 characters at most |
| Screenshot alt text | the last column of the screenshot table above | 140 characters at most |
| Ads, App access, Content rating, Target audience, Data safety and the rest of App content | [APP-CONTENT.md](APP-CONTENT.md) | |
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
