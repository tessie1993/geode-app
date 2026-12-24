# The side-scrolling website

Three sets of pages you swipe sideways with a radio tuning dial, laid out like the owner's manual of a hi-fi: Home (10 pages that explain the app), Features (14) and Guides (17). Plus the two plain pages Google Play needs. Plain HTML, CSS and modules.

    python3 -m http.server -d docs/site-next 8803

then open http://localhost:8803. `?q=20000` draws the app's styles very small, for machines without a graphics chip.

- `index.html`, `features.html`, `tutorials.html`: written by `python3 docs/site-next-src/build.py`. Change the words in `home.py`, `features.py`, `guides.py` and `content.py` there.
- `css/manual.css`: the look of all three. On a computer `1rem` is ten units of a 1440 by 860 drawing, so a page scales as a whole; under 1000 px wide or 560 px high it becomes one column.
- `js/pages.js`: swiping, dial, links, buttons. `js/live.js`: Home only, the song and the live pictures. `js/song.js`: the song, made in the browser. `js/world.js`: runs a style.
- `worlds/*.js`: seven of the app's own shaders with their includes pasted in. If a shader changes in the app, these copies do not follow.
- `privacy-policy.html` and `delete-account.html`: made from the agreed texts. Check them against the latest text, and set "Last updated", on the day they go live.
- `assets/screens`: emulator screenshots of the app at 838 by 1840 (419 by 920 dp). The songs and artists in them are invented. Guides point at places on these pictures by percentage, so a new picture must have the same size and layout.
- `assets/styles.webp`, `assets/styles/`: the app's own style pictures. Fluid and Sound plates have none.

It is not live. Putting it on beatrealms3d.pages.dev replaces the whole current site.
