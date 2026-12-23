// The HTML layer: swiping between eight pages, the pager and the controls on each page.

const NONE = {};
// Each page's field and ink. Header and pager take them on as you swipe.
const FIELD = [[13, 10, 38], [6, 5, 14], [24, 48, 214], [226, 221, 210], [6, 30, 34], [4, 4, 8], [62, 9, 66], [15, 8, 10]];
const LIGHT = [247, 245, 255], INK = [22, 19, 28];
const INKS = [LIGHT, LIGHT, LIGHT, INK, LIGHT, LIGHT, LIGHT, LIGHT];
const WORLDS = {
  neon_city: 'Crystal towers under a sky that ripples.',
  black_hole: 'Light bends round the bass.',
  terra_volcano: 'A lava floor with a storm behind it.',
  arbor_grove: 'One tree at dusk. The bass is its wind.',
};
const SKINS = {
  geode: 'Geode. Cut crystal on dark stone, in the colour of your song.',
  hifi: 'Hi-Fi. Brass knobs on black leather.',
  glass: 'Glass. Clear panes that let the picture through.',
  vivid: 'Vivid. Violet, pink and a glow.',
  black: 'Luminous Black. True black, drawn in light.',
  calm: 'Calm. Flat and soft, nothing shines.',
};
const FILMS = { wide: 'Wide, for a TV.', tall: 'Vertical, for a phone.', square: 'Square, for a feed.', cinema: 'Cinema, for showing off.' };

export function initUI(callbacks = NONE) {
  const root = document.documentElement;
  root.dataset.ui = '1';

  const $ = (sel, el = document) => el.querySelector(sel);
  const $$ = (sel, el = document) => [...el.querySelectorAll(sel)];
  const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
  const call = (name, ...values) => {
    // A hiccup in the 3D must never take the controls down with it.
    try { callbacks[name]?.(...values); } catch (error) { console.error(error); }
  };

  const scroller = $('#pages');
  const pages = $$('[data-page]', scroller);
  const last = pages.length - 1;
  const stops = $$('.pager [data-go]');
  const nav = $('.pager');
  const cells = $$('li', nav);
  const thumb = $('.thumb', nav);
  const still = $('img.still');
  const theme = $('meta[name="theme-color"]');
  const prev = $('.step-prev');
  const next = $('.step-next');
  const announcer = $('#announce');
  const calm = matchMedia('(prefers-reduced-motion: reduce)');

  let width = scroller.clientWidth || innerWidth;
  let current = 0;
  let shownP = -1;

  const indexOfHash = () => pages.findIndex((page) => '#' + page.id === location.hash);

  /* ---------- words that lag and settle ---------- */

  function split(node, out) {
    for (const child of [...node.childNodes]) {
      if (child.nodeType === 1) { split(child, out); continue; }
      if (child.nodeType !== 3) continue;
      const frag = document.createDocumentFragment();
      for (const part of child.textContent.split(/(\s+)/)) {
        if (!part) continue;
        if (/^\s+$/.test(part)) { frag.append(part); continue; }
        const word = document.createElement('span');
        word.className = 'word';
        word.textContent = part;
        out.push(word);
        frag.append(word);
      }
      child.replaceWith(frag);
    }
    return out;
  }

  const spring = (el, factor, k, c, back = factor) => ({ el, factor, back, k, c, x: 0, v: 0, y: 0, vy: 0, wait: 0, set: '' });
  const movers = pages.map((page) => {
    const heading = $('[data-split]', page);
    const words = heading ? split(heading, []) : [];
    return {
      fades: $$('.intro, .deck', page),
      fade: 1,
      list: [
        // Words only ever spread apart: coming from the right the last lags most, leaving left the first leads.
        ...words.map((w, i) => spring(w, 14 + Math.min(i, 6) * 3, 320 - Math.min(i, 6) * 14, 27, 14 + Math.min(words.length - 1 - i, 6) * 3)),
        ...$$('[data-par]', page).map((el) => spring(el, Number(el.dataset.par), 260, 27)),
      ],
    };
  });

  function rest() {
    for (const page of movers) {
      for (const m of page.list) { m.x = m.v = m.y = m.vy = m.wait = 0; m.el.style.transform = ''; m.set = ''; }
      for (const el of page.fades) el.style.opacity = '';
      page.fade = 1;
    }
  }

  // Returns true while anything is still on its way.
  function settleWords(p, dt) {
    if (calm.matches) return false;
    let busy = false;
    movers.forEach((page, i) => {
      const d = clamp(i - p, -1.2, 1.2);
      const fade = Math.abs(d) < 0.002 ? 1 : Math.max(0, 1 - Math.abs(d) * 2.4);
      if (Math.abs(fade - page.fade) > 0.004 || (fade === 1 && page.fade !== 1)) {
        page.fade = fade;
        for (const el of page.fades) el.style.opacity = fade === 1 ? '' : fade.toFixed(3);
      }
      for (const m of page.list) {
        const target = d * (d > 0 ? m.factor : m.back);
        if (m.wait > 0) { m.wait -= dt; busy = true; }
        else {
          // Small fixed steps keep the springs stable on slow frames.
          for (let left = dt; left > 0; left -= 1 / 120) {
            const h = Math.min(left, 1 / 120);
            m.v += (-m.k * (m.x - target) - m.c * m.v) * h; m.x += m.v * h;
            m.vy += (-m.k * m.y - m.c * m.vy) * h; m.y += m.vy * h;
          }
          if (Math.abs(m.x - target) < 0.25 && Math.abs(m.v) < 4) { m.x = target; m.v = 0; } else busy = true;
          if (Math.abs(m.y) < 0.3 && Math.abs(m.vy) < 4) { m.y = 0; m.vy = 0; } else busy = true;
        }
        const set = m.x || m.y ? `translate3d(${m.x.toFixed(1)}px, ${m.y.toFixed(1)}px, 0)` : '';
        if (set !== m.set) { m.el.style.transform = set; m.set = set; }
      }
    });
    return busy;
  }

  function hop(i) {
    if (calm.matches) return;
    movers[i].list.forEach((m, n) => { m.vy += 80; m.wait = Math.min(n, 8) * 0.022; });
  }

  /* ---------- one clock for scrolling, the pager and the words ---------- */

  let frame = 0, lastTime = 0, movedAt = 0, tween = null;

  function wake() {
    if (frame) return;
    lastTime = performance.now();
    frame = requestAnimationFrame(tick);
  }

  function tick(now) {
    frame = 0;
    const dt = clamp((now - lastTime) / 1000, 0.001, 0.1);
    lastTime = now;

    if (tween) stepTween(dt, now);

    const p = clamp(scroller.scrollLeft / width, 0, last);
    if (p !== shownP) { shownP = p; movedAt = now; paint(p); call('onProgress', p); }

    const catching = moveThumb(dt);
    const settling = settleWords(p, dt);
    if (tween || drag?.active || settling || catching || now - movedAt < 200) frame = requestAnimationFrame(tick);
  }

  /* ---------- colours and the segmented pager, both driven by p ---------- */

  const rgb = (a, b, t) => `rgb(${a.map((v, i) => Math.round(v + (b[i] - v) * t)).join(' ')})`;
  const mag = { x: 0, v: 0, to: 0, set: false };
  let grow = 1;

  function paint(p) {
    const i = Math.min(Math.floor(p), last - 1), f = p - i;
    // the ink flips quickly in the middle of a swipe, so it is never a muddy grey for long
    const t = clamp((f - 0.35) / 0.3, 0, 1);
    root.style.setProperty('--chrome', rgb(INKS[i], INKS[i + 1], t));
    root.style.setProperty('--field', rgb(FIELD[i], FIELD[i + 1], f));
    root.style.setProperty('--inside', clamp(1 - Math.abs(p - 1) * 1.7, 0, 1).toFixed(3));
    theme?.setAttribute('content', rgb(FIELD[i], FIELD[i + 1], f));

    // The active segment is wider; together they always add up to the whole line.
    const unit = 100 / (cells.length + grow);
    const centres = [];
    let left = 0;
    cells.forEach((cell, n) => {
      const w = Math.max(0, 1 - Math.abs(n - p));
      const size = (1 + grow * w) * unit;
      cell.style.width = size.toFixed(3) + '%';
      cell.style.setProperty('--w', w.toFixed(3));
      centres.push(left + size / 2);
      left += size;
    });
    // magnetic: the thumb holds on near a stop and jumps across the middle
    const e = f * f * f * (f * (f * 6 - 15) + 10);
    mag.to = centres[i] + (centres[i + 1] - centres[i]) * e;
    if (!mag.set || calm.matches) { mag.x = mag.to; mag.v = 0; mag.set = true; thumb.style.left = mag.x.toFixed(3) + '%'; }
  }

  // Returns true while the thumb is still settling.
  function moveThumb(dt) {
    if (mag.x === mag.to && !mag.v) return false;
    for (let left = dt; left > 0; left -= 1 / 240) {
      const h = Math.min(left, 1 / 240);
      mag.v += (-900 * (mag.x - mag.to) - 38 * mag.v) * h;
      mag.x += mag.v * h;
    }
    const busy = Math.abs(mag.x - mag.to) > 0.02 || Math.abs(mag.v) > 0.5;
    if (!busy) { mag.x = mag.to; mag.v = 0; }
    thumb.style.left = mag.x.toFixed(3) + '%';
    return busy;
  }

  function measurePager() {
    // inactive segments stay at least 44px wide
    grow = clamp(nav.clientWidth / 45 - cells.length, 0.45, 1);
    mag.set = false;
    paint(clamp(shownP < 0 ? current : shownP, 0, last));
  }
  new ResizeObserver(measurePager).observe(nav);

  /* ---------- going to a page ---------- */

  const tweenTarget = () => (tween ? tween.index : current);

  function endTween(arrive = true) {
    if (!tween) return;
    const { to, timer } = tween;
    clearTimeout(timer);
    tween = null;
    if (arrive) scroller.scrollLeft = to;
    scroller.style.scrollSnapType = '';
  }

  function stepTween(dt, now) {
    for (let left = dt; left > 0; left -= 1 / 120) {
      const h = Math.min(left, 1 / 120);
      tween.v += (-tween.k * (tween.x - tween.to) - tween.c * tween.v) * h;
      tween.x += tween.v * h;
    }
    if ((Math.abs(tween.x - tween.to) < 0.6 && Math.abs(tween.v) < 30) || now - tween.start > 1400) endTween();
    else scroller.scrollLeft = tween.x;
  }

  function goTo(i, { instant = false, velocity = 0 } = {}) {
    const index = clamp(Math.round(Number(i) || 0), 0, last);
    endTween(false);
    const to = index * width;
    const from = scroller.scrollLeft;
    setCurrent(index);
    if (instant || calm.matches || document.hidden || Math.abs(to - from) < 1) {
      scroller.style.scrollSnapType = '';
      scroller.scrollLeft = to;
    } else {
      const k = 210 / (1 + Math.max(0, Math.abs(to - from) / width - 1) * 0.25);
      scroller.style.scrollSnapType = 'none';
      tween = { index, to, x: from, v: velocity, k, c: 2 * Math.sqrt(k) * 0.9, start: performance.now(), timer: 0 };
      // If frames stop coming (a hidden tab), still arrive.
      tween.timer = setTimeout(() => { endTween(); wake(); }, 1800);
    }
    wake();
  }

  /* ---------- which page is in front ---------- */

  let announceTimer = 0;

  function setCurrent(i, { quiet = false } = {}) {
    const changed = i !== current;
    current = i;
    const held = pages.findIndex((page) => page.contains(document.activeElement));
    pages.forEach((page, n) => { page.inert = n !== i; });
    // Don't let the focus fall off the page when a swipe leaves its control behind.
    if (held >= 0 && held !== i) pages[i].focus({ preventScroll: true });
    stops.forEach((stop, n) => {
      if (n === i) stop.setAttribute('aria-current', 'page'); else stop.removeAttribute('aria-current');
    });
    prev.disabled = i === 0;
    next.disabled = i === last;
    if (!changed) return;
    if (!quiet) { root.classList.add('swiped'); hop(i); }
    clearTimeout(announceTimer);
    announceTimer = setTimeout(() => {
      announcer.textContent = pages[current].dataset.name;
      const url = '#' + pages[current].id;
      try { history.replaceState(history.state, '', url); } catch { /* sandboxed frames may refuse */ }
    }, 350);
    root.dataset.page = pages[i].id;
  }

  scroller.addEventListener('scroll', () => {
    // While the window is changing size the old position means nothing.
    if (scroller.clientWidth !== width) return;
    if (!tween && !drag?.active) {
      const i = clamp(Math.round(scroller.scrollLeft / width), 0, last);
      if (i !== current) setCurrent(i);
    }
    wake();
  }, { passive: true });

  new ResizeObserver(() => {
    const w = scroller.clientWidth;
    if (!w) return;
    if (w !== width) {
      endTween(false);
      drag = null;
      scroller.classList.remove('dragging');
      scroller.style.scrollSnapType = '';
      width = w;
      scroller.scrollLeft = current * width;
      wake();
    }
    measureFaq();
  }).observe(scroller);

  /* ---------- mouse drag ---------- */

  let drag = null, swallowClick = false;

  scroller.addEventListener('touchstart', () => { endTween(false); scroller.style.scrollSnapType = ''; }, { passive: true });

  scroller.addEventListener('pointerdown', (e) => {
    if (e.pointerType === 'touch' || e.button !== 0) return;
    if (e.target.closest('a, input, label, button:not(.poke), .knob, .faq')) return;
    drag = { id: e.pointerId, x: e.clientX, y: e.clientY, left: scroller.scrollLeft, from: tweenTarget(), active: false, trail: [] };
  });

  addEventListener('pointermove', (e) => {
    if (!drag || e.pointerId !== drag.id) return;
    const dx = e.clientX - drag.x;
    if (!drag.active) {
      if (Math.abs(dx) < 7 || Math.abs(dx) < Math.abs(e.clientY - drag.y)) return;
      endTween(false);
      drag.active = true;
      drag.left = scroller.scrollLeft + dx;
      scroller.style.scrollSnapType = 'none';
      scroller.classList.add('dragging');
      try { scroller.setPointerCapture(e.pointerId); } catch { /* pointer already gone */ }
      getSelection()?.removeAllRanges();
    }
    e.preventDefault();
    scroller.scrollLeft = drag.left - dx;
    drag.trail.push({ x: e.clientX, t: performance.now() });
    if (drag.trail.length > 12) drag.trail.shift();
    wake();
  });

  function release(e) {
    if (!drag || e.pointerId !== drag.id) return;
    const d = drag;
    drag = null;
    if (!d.active) return;
    scroller.classList.remove('dragging');
    swallowClick = true;
    setTimeout(() => { swallowClick = false; }, 0);

    const now = performance.now();
    const recent = d.trail.filter((s) => now - s.t < 110);
    let speed = 0; // px per ms, positive when the hand moves right
    if (recent.length > 1) {
      const a = recent[0], b = recent[recent.length - 1];
      speed = (b.x - a.x) / Math.max(16, b.t - a.t);
    }
    const travelled = scroller.scrollLeft - d.from * width;
    let target = d.from;
    if (Math.abs(travelled) > width) target = Math.round(scroller.scrollLeft / width);
    else if (Math.abs(speed) > 0.4) target = d.from + (speed < 0 ? 1 : -1);
    else if (Math.abs(travelled) > width * 0.12) target = d.from + Math.sign(travelled);
    goTo(target, { velocity: clamp(-speed * 1000, -3200, 3200) });
  }
  addEventListener('pointerup', release);
  addEventListener('pointercancel', release);

  scroller.addEventListener('click', (e) => {
    if (swallowClick) { e.preventDefault(); e.stopPropagation(); }
  }, true);
  addEventListener('dragstart', (e) => { if (e.target.closest?.('#pages')) e.preventDefault(); });

  /* ---------- wheel: one flick, one page ---------- */

  const wheel = { at: 0, stepped: 0, sum: 0, size: 0, locked: false };

  addEventListener('wheel', (e) => {
    if (e.ctrlKey) return; // pinch zoom
    const unit = e.deltaMode === 1 ? 40 : e.deltaMode === 2 ? innerHeight : 1;
    const dy = e.deltaY * unit;
    if (Math.abs(e.deltaX * unit) >= Math.abs(dy)) return; // sideways stays native
    const list = e.target.closest?.('.faq');
    if (list && list.scrollHeight > list.clientHeight + 1) return;
    const page = e.target.closest?.('[data-page]');
    if (page && page.scrollHeight > page.clientHeight + 2) return; // enlarged text scrolls itself
    e.preventDefault();

    const now = performance.now();
    if (now - wheel.at > 220) { wheel.locked = false; wheel.sum = 0; }
    wheel.at = now;
    const size = Math.abs(dy);
    if (wheel.locked) {
      // Inertia only ever fades. A clear new push, or a long steady spin, earns another step.
      const since = now - wheel.stepped;
      if ((since > 600 && size > wheel.size * 1.7 + 12) || (since > 1300 && size >= 80)) { wheel.locked = false; wheel.sum = 0; }
    }
    wheel.size = size;
    if (wheel.locked) return;
    wheel.sum += dy;
    if (Math.abs(wheel.sum) < 24) return;
    goTo(tweenTarget() + Math.sign(wheel.sum));
    wheel.locked = true;
    wheel.stepped = now;
    wheel.sum = 0;
  }, { passive: false });

  /* ---------- keyboard ---------- */

  addEventListener('keydown', (e) => {
    if (e.defaultPrevented || e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
    const from = tweenTarget();
    const to = { ArrowLeft: from - 1, ArrowRight: from + 1, PageUp: from - 1, PageDown: from + 1, Home: 0, End: last }[e.key];
    if (to === undefined) return;
    const el = document.activeElement || document.body;
    if (el.matches('input, textarea, select, [role="radio"], [role="slider"], [contenteditable="true"]')) return;
    if (!e.key.startsWith('Arrow')) {
      // Scrolling keys belong to whatever can scroll up and down.
      const box = el.closest('.faq') || pages[current];
      if (box.scrollHeight > box.clientHeight + 2) return;
    }
    e.preventDefault();
    const index = clamp(to, 0, last);
    if (index === from) return;
    const onPager = el.matches('.pager button');
    const onSide = el === prev || el === next;
    const inPage = el === document.body || el === scroller || !!el.closest('[data-page]');
    goTo(index);
    if (onPager) stops[index].focus({ preventScroll: true });
    else if (inPage || (onSide && el.disabled)) pages[index].focus({ preventScroll: true });
  });

  // Anything that pulls focus to another page brings the whole page with it.
  scroller.addEventListener('focusin', (e) => {
    const i = pages.indexOf(e.target.closest('[data-page]'));
    if (i >= 0 && i !== tweenTarget()) goTo(i, { instant: true });
  });

  stops.forEach((stop) => stop.addEventListener('click', () => goTo(Number(stop.dataset.go))));
  function side(button, step) {
    button.addEventListener('click', () => {
      goTo(tweenTarget() + step);
      // A button that has just run out must not swallow the focus.
      if (button.disabled) pages[current].focus({ preventScroll: true });
    });
  }
  side(prev, -1);
  side(next, 1);

  $$('a[href^="#"]').forEach((link) => link.addEventListener('click', (e) => {
    const i = pages.findIndex((page) => '#' + page.id === link.getAttribute('href'));
    if (i < 0 || e.metaKey || e.ctrlKey || e.shiftKey) return;
    e.preventDefault();
    goTo(i);
  }));
  addEventListener('hashchange', () => {
    const i = indexOfHash();
    if (i >= 0) goTo(i, { instant: true });
  });

  /* ---------- the song ---------- */

  let sound = 'silent';
  const sounders = $$('[data-sound]');
  const restNote = $('#rest-note');

  function paintSound() {
    const on = sound === 'sound';
    root.classList.toggle('playing', on);
    sounders.forEach((b) => {
      b.setAttribute('aria-pressed', String(on));
      const label = $('.sound-label', b);
      if (label) label.textContent = on ? b.dataset.stop : b.dataset.play;
    });
    restNote.textContent = on ? 'Playing, so it moves.' : 'Nothing is playing, so nothing moves.';
  }
  async function setSound(on) {
    const before = sound;
    sound = on ? 'sound' : 'silent';
    paintSound();
    try { await callbacks.onSound?.(sound); } catch (error) { console.info('No sound here.', error); sound = before; paintSound(); }
  }
  sounders.forEach((b) => b.addEventListener('click', () => setSound(sound !== 'sound')));
  $$('.poke').forEach((b) => b.addEventListener('click', () => call('onTap')));

  /* ---------- one-of-many choices ---------- */

  function replay(el, name = 'pop') { el.classList.remove(name); void el.offsetWidth; el.classList.add(name); }

  function choices(group, pick) {
    const items = $$('[role="radio"]', group);
    const choose = (item, tell = true) => {
      items.forEach((b) => { b.setAttribute('aria-checked', String(b === item)); b.tabIndex = b === item ? 0 : -1; });
      group.style.setProperty('--i', items.indexOf(item));
      pick(item, tell);
    };
    items.forEach((b, i) => {
      b.addEventListener('click', () => choose(b));
      b.addEventListener('keydown', (e) => {
        const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key];
        const to = step ? (i + step + items.length) % items.length : { Home: 0, End: items.length - 1 }[e.key];
        if (to === undefined) return;
        e.preventDefault();
        items[to].focus({ preventScroll: true });
        choose(items[to]);
      });
    });
    choose(items.find((b) => b.getAttribute('aria-checked') === 'true') || items[0], false);
  }

  const worldSaid = $('#world-said'), filmWorld = $('#film-world'), filmSaid = $('#film-said');
  choices($('.worlds'), (b, tell) => {
    worldSaid.textContent = WORLDS[b.dataset.world];
    filmWorld.textContent = b.textContent.trim();
    root.dataset.world = b.dataset.world;
    if (tell) { replay(worldSaid); call('onWorld', b.dataset.world); }
  });
  const skinSaid = $('#skin-said');
  choices($('.skins'), (b, tell) => {
    skinSaid.textContent = SKINS[b.dataset.skin];
    root.dataset.skin = b.dataset.skin;
    if (tell) { replay(skinSaid); call('onSkin', b.dataset.skin); }
  });
  choices($('.films'), (b, tell) => {
    filmSaid.textContent = FILMS[b.dataset.film];
    root.dataset.film = b.dataset.film;
    if (tell) { replay(filmSaid); call('onFilm', b.dataset.film); }
  });

  /* ---------- what it hears ---------- */

  const heard = $('#heard');
  const stems = $$('.stem');
  stems.forEach((b) => b.addEventListener('click', () => {
    const on = b.getAttribute('aria-checked') !== 'true';
    b.setAttribute('aria-checked', String(on));
    call('onStem', b.dataset.stem, on);
    const left = stems.filter((s) => s.getAttribute('aria-checked') === 'true').length;
    heard.textContent = left === 0 ? 'Nothing left to hear.' : on ? b.dataset.on : b.dataset.off;
    replay(heard);
  }));

  /* ---------- four knobs ---------- */

  const knobs = $$('.knob'), knobSaid = $('#knob-said'), knobAt = new Map();
  function turn(knob, to, tell = true) {
    const v = clamp(Math.abs(to) < 0.04 ? 0 : to, -1, 1), shown = Math.round(v * 100);
    knobAt.set(knob, v);
    knob.style.setProperty('--v', v.toFixed(3));
    knob.setAttribute('aria-valuenow', shown);
    knob.setAttribute('aria-valuetext', shown === 0 ? 'centre' : `${Math.abs(shown)} percent ${shown < 0 ? 'down' : 'up'}`);
    if (tell) call('onKnob', knob.dataset.knob, v);
  }
  function explain(knob) {
    const v = knobAt.get(knob);
    knobSaid.textContent = `${knob.dataset.name}: ${v === 0 ? 'back at the centre' : v < 0 ? knob.dataset.down : knob.dataset.up}.`;
  }
  knobs.forEach((knob) => {
    let grab = null;
    turn(knob, 0, false);
    knob.addEventListener('pointerdown', (e) => {
      if (e.button) return;
      grab = { id: e.pointerId, x: e.clientX, y: e.clientY, v: knobAt.get(knob) };
      try { knob.setPointerCapture(e.pointerId); } catch { /* pointer already gone */ }
      knob.classList.add('held');
    });
    knob.addEventListener('pointermove', (e) => {
      if (!grab || e.pointerId !== grab.id) return;
      turn(knob, grab.v + (e.clientX - grab.x + grab.y - e.clientY) / 130);
      explain(knob);
    });
    const drop = () => { grab = null; knob.classList.remove('held'); };
    knob.addEventListener('pointerup', drop);
    knob.addEventListener('pointercancel', drop);
    knob.addEventListener('dblclick', () => { turn(knob, 0); explain(knob); });
    knob.addEventListener('keydown', (e) => {
      const v = knobAt.get(knob);
      const to = { ArrowRight: v + 0.1, ArrowUp: v + 0.1, ArrowLeft: v - 0.1, ArrowDown: v - 0.1, PageUp: v + 0.3, PageDown: v - 0.3, Home: -1, End: 1 }[e.key];
      if (to === undefined) return;
      e.preventDefault();
      e.stopPropagation();
      turn(knob, to);
      explain(knob);
    });
  });
  $('#knobs-reset').addEventListener('click', () => { knobs.forEach((k) => turn(k, 0)); knobSaid.textContent = 'All four back at the centre.'; });

  // The 3D says where its knobs are; the real sliders go exactly on top of them.
  function placeKnobs(list) {
    for (const { id, x, y, r } of list) {
      const k = knobs.find((n) => n.dataset.knob === id);
      k.style.setProperty('--x', x.toFixed(1) + 'px');
      k.style.setProperty('--y', y.toFixed(1) + 'px');
      k.style.setProperty('--r', r.toFixed(1) + 'px');
    }
  }

  /* ---------- free and Pro ---------- */

  const pro = $('#pro-switch'), proSaid = $('#pro-said');
  pro.addEventListener('click', () => {
    const on = pro.getAttribute('aria-checked') !== 'true';
    pro.setAttribute('aria-checked', String(on));
    proSaid.textContent = on ? pro.dataset.on : pro.dataset.off;
    root.classList.toggle('pro', on);
    replay(proSaid);
    call('onPro', on);
  });

  /* ---------- questions ---------- */

  const faq = $('.faq'), questions = $$('.q', faq);
  const answer = (q) => document.getElementById(q.getAttribute('aria-controls'));
  function measureFaq() { faq.classList.toggle('more', faq.scrollHeight - faq.scrollTop - faq.clientHeight > 6); }
  questions.forEach((q) => {
    answer(q).inert = true;
    q.addEventListener('click', () => {
      const open = q.getAttribute('aria-expanded') !== 'true';
      questions.forEach((other) => {
        const on = open && other === q;
        other.setAttribute('aria-expanded', String(on));
        answer(other).classList.toggle('open', on);
        answer(other).inert = !on;
      });
      setTimeout(() => {
        const item = q.closest('.qa'), bottom = item.offsetTop + item.offsetHeight;
        if (bottom > faq.scrollTop + faq.clientHeight || item.offsetTop < faq.scrollTop) {
          faq.scrollTo({ top: Math.min(item.offsetTop, bottom - faq.clientHeight), behavior: calm.matches ? 'auto' : 'smooth' });
        }
        measureFaq();
      }, calm.matches ? 0 : 340);
    });
  });
  faq.addEventListener('scroll', measureFaq, { passive: true });
  document.fonts?.ready.then(measureFaq);

  /* ---------- no 3D: plain fields, and the lead's still picture behind the first page ---------- */

  function showStill() {
    if (!still || still.src || !root.classList.contains('no-3d')) return;
    still.addEventListener('error', () => { still.hidden = true; }, { once: true });
    still.src = still.dataset.src;
  }
  new MutationObserver(showStill).observe(root, { attributes: true, attributeFilter: ['class'] });
  showStill();

  /* ---------- start ---------- */

  if ('scrollRestoration' in history) history.scrollRestoration = 'manual';
  const start = Math.max(0, indexOfHash());
  current = start;
  setCurrent(start, { quiet: true });
  scroller.scrollLeft = start * width;
  // Tell the 3D where we are before its first frame, so a #plans link does not slide there from home.
  shownP = start;
  measurePager();
  call('onProgress', start);
  // The browser may still try its own jump to the hash once everything has loaded.
  addEventListener('load', () => { if (current === start && !tween) scroller.scrollLeft = start * width; }, { once: true });
  root.dataset.page = pages[start].id;
  paintSound();
  measureFaq();

  if (!calm.matches) {
    // A first hop for the headline. Position only, so the words are readable even if frames stall.
    movers[start].list.forEach((m, n) => { m.y = 10 + Math.min(n, 8) * 1.5; m.wait = 0.06 + Math.min(n, 8) * 0.03; });
  }
  calm.addEventListener?.('change', () => { rest(); wake(); });
  wake();

  return {
    placeKnobs,
    goTo: (i) => goTo(i),
    get page() { return current; },
  };
}
