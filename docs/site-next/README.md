# The side-scrolling website

Eight swiped pages over one 3D scene, side-scrolling Features and Guides pages, and the two plain pages Google Play needs. Plain HTML, CSS and modules.

    python3 -m http.server -d docs/site-next 8803

then open http://localhost:8803. `?q=20000` draws the app's worlds very small, for machines without a graphics chip.

- `js/ui.js`: swiping, pager, controls. `js/song.js`: the song and what the pictures hear. `js/world.js`: runs a style. `js/phone.js`, `js/room.js`, `js/sets.js`, `js/studio.js`: the 3D.
- `worlds/*.js`: seven of the app's own shaders with their includes pasted in. If a shader changes in the app, these copies do not follow.
- `privacy-policy.html` and `delete-account.html`: made from the agreed texts. Check them against the latest text, and set "Last updated", on the day they go live.
- `features.html` and `tutorials.html`: written by `docs/site-next-src/build.py` from `content.py`, so change the words there. They use `js/deck.js` and `css/deck.css`, keep the old site's addresses and anchors, and need no 3D.
- `assets/screens`, `assets/themes.webp`: emulator screenshots of the redesigned app (PR 1633). `assets/styles`: the app's own style pictures.

It is not live. Putting it on beatrealms3d.pages.dev replaces the whole current site.
