/* First-run practice guide (owner request, 26 Nov 2026, D-211).
   A 2-minute practice run on the real screens (calm Home D-187, full-screen tag player D-171, edit flow D-185) with
   5 sample clips and a practice reel, "My first reel". It teaches how TakeTray is really used:
   Shooting mode on → film → off → tag → send to the editor.
   - At each beat only the control to tap is lit and glows; everything else is dimmed and blocked.
   - Each note says what to do and what it does in real life, with "Step n of 7" and "Skip guide".
   - It runs on a separate practice store: the person's own reels and clips are never touched, and the practice
     data is dropped when the guide ends (Finish, Skip guide, or Leave).
   - The beat is worked out from the practice state (route, clips, Shooting mode), so the gallery states and the
     prototype can never disagree.
   Offered once at the end of setup ("Take a 2-minute practice run?"), and any time from Settings › Replay the guide. */
(function () {
  const RH = window.RH;
  const { fmt, q, h } = RH;
  const { esc, icon } = h;

  /* ------------------------------------------------------- Practice data */
  const REEL = 'gp1';
  const SAMPLES = [ // the 5 bundled sample clips, in filming order
    { theme: 'street', seed: 41, dur: 4 },
    { theme: 'food', seed: 42, dur: 5 },
    { theme: 'night', seed: 45, dur: 2, bad: true }, // an accidental take (dark, shaky, blurred): the one to Skip
    { theme: 'river', seed: 43, dur: 4 },
    { theme: 'sunset', seed: 44, dur: 6 },
  ];
  const N = SAMPLES.length;
  const EDITORS = { capcut: 'CapCut', edits: 'Instagram Edits', vn: 'VN', other: 'your editor' };

  /** Turns a store into the practice store: one empty reel, no clips, Shooting mode off. */
  function practice(s, real) {
    const keep = real || s;
    Object.assign(s, {
      reels: [{ id: REEL, name: 'My first reel', status: 'rec', created: RH.TODAY, desc: '', vn: null, refs: [] }],
      clips: {}, toTag: [], skipped: [], lastTags: [],
      shooting: { on: false, since: null },
      access: 'full', onboarded: true, earlierUsed: true, folderTipSeen: true, lastEditor: null,
      android: keep.android, notifPerm: keep.notifPerm,
      editorsInstalled: { ...(keep.editorsInstalled || { capcut: true, edits: true, vn: true }) },
      notified: { evening: false, vn: false, still: false },
      plan: { st: 'trial', start: '2026-10-09', end: '2026-10-16', product: 'yearly', renew: null, offerSeen: true, tagged: true },
      practice: true,
    });
    return s;
  }
  /** Shooting mode on, as if switched on just now. */
  const switchOn = (s) => { s.shooting.on = true; s.shooting.since = RH.TODAY + 'T19:24:00'; };
  /** Adds sample clip k (0–4) to To tag, as if just filmed with Shooting mode on. */
  function addClip(s, k) {
    const x = SAMPLES[k];
    const [id] = RH.run(s, { start: RH.addSec(RH.TODAY + 'T19:25:00', k * 64), themes: [x.theme], count: 1, seed: x.seed, durs: [x.dur] });
    s.clips[id].practiceBad = !!x.bad;
    s.toTag.push(id);
    s.lastShot = s.clips[id].at;
    return id;
  }
  const recorded = (s) => Object.keys(s.clips).length;
  const kept = (s) => q.clipsOf(s, REEL).length;
  /** The editor the guide points at: CapCut, or the first installed one. */
  const editorKey = (s) => ['capcut', 'edits', 'vn'].find((k) => s.editorsInstalled[k]) || 'other';

  /** The person's store right after setup: the reels they just named, nothing filmed yet. */
  function firstRun(s) {
    s.clips = {}; s.toTag = []; s.skipped = []; s.lastTags = [];
    s.shooting = { on: false, since: null };
    s.reels = [
      { id: 'n1', name: 'London Food', status: 'rec', created: RH.TODAY, desc: '', vn: null, refs: [] },
      { id: 'n2', name: 'Day 1 Vlog', status: 'rec', created: RH.TODAY, desc: '', vn: null, refs: [] },
    ];
    return s;
  }

  /* --------------------------------------------------------------- Beats */
  /* Each beat: its step, the control that is lit (sel; ring = what the glow outlines, if different),
     the actions that control may run, and the note (t = what to do, b = what it does in real life). */
  const BEATS = {
    on: {
      step: 1, sel: '.h2-shoot .sw-hit', ring: '.h2-shoot .sw', acts: ['toggleShoot'], cue: 'Turn on Shooting mode',
      t: () => 'Going out to film? Turn on Shooting mode first.',
      b: () => "While it's on, every new video you record waits for you in To tag.",
    },
    film: {
      // No camera in a practice run: the note's own button adds the 5 sample clips. The Shooting mode card is lit
      // (without a ring: look, don't tap) and shows each clip as it lands.
      step: 2, look: '.h2-shoot', sel: '.gd-film', acts: ['gdFilm'], inNote: true, cue: 'Add 5 sample clips',
      t: (s, u) => (recorded(s) >= N ? 'Done: 5 clips filmed.' : 'Now film like you normally do.'),
      b: (s, u) => (recorded(s) >= N ? 'In real use, they land in To tag by themselves while you film.' : u.guide.filming ? `Adding clips… ${recorded(s)} of 5` : "For practice, TakeTray adds 5 sample clips, as if you'd just filmed them."),
    },
    off: {
      step: 3, sel: '.h2-shoot .sw-hit', ring: '.h2-shoot .sw', acts: ['toggleShoot'], cue: 'Turn off Shooting mode',
      t: () => 'Done filming? Turn Shooting mode off.',
      b: () => "Then the videos you take later don't land in To tag.",
    },
    tab: {
      step: 4, sel: '.navbar [data-tab="totag"]', acts: ['tab'], cue: 'To tag',
      t: () => 'Your clips went straight to To tag.',
      b: () => 'The 5 on the tab are the clips you just filmed. Tap To tag.',
    },
    start: {
      step: 4, sel: '.fab[data-a="startTagging"]', acts: ['startTagging'], cue: 'Start tagging',
      t: () => 'Your 5 clips are already here.',
      b: () => 'No digging through your gallery. Tap Start tagging.',
    },
    tag: {
      step: 5, sel: `.p2-grid .rchip[data-id="${REEL}"]`, acts: ['chip'], light: true, cue: 'My first reel',
      t: (s) => (!kept(s) ? 'Watch the clip, then tap the reel it belongs to.' : s.skipped.length && kept(s) === 2 ? 'Good. Back to one tap per clip.' : 'One tap per clip.'),
      b: (s) => (!kept(s) ? 'For now, that\'s My first reel. In real use, you\'ll see your own reels here.' : 'The next one comes up on its own.'),
    },
    skip: {
      // Clip 3 is an accidental take: Skip is lit instead of the reel.
      step: 5, sel: '.p2-rail [data-a="skipClip"]', acts: ['skipClip'], light: true, cue: 'Skip',
      t: () => 'Not every take is a keeper. Tap Skip.',
      b: () => 'Skip takes it out of To tag. The video stays in your gallery, and you can bring it back from Skipped.',
    },
    done: {
      step: 5, sel: '.done-scr .btn.filled', acts: ['tab'], light: true, cue: 'See your reels',
      t: () => 'All 5 clips are sorted.',
      b: (s) => `${kept(s)} in My first reel, ${s.skipped.length} skipped. Next, send them to your editor: tap See your reels.`,
    },
    reel: {
      step: 6, sel: `.h2-card[data-id="${REEL}"]`, acts: ['openReel'], cue: 'My first reel',
      t: () => 'Open your reel.',
      b: () => 'Every reel you plan lives here, on Reels.',
    },
    edit: {
      step: 6, sel: '.fab[data-a="editVideo"]', acts: ['editVideo'], cue: 'Edit video',
      t: () => 'Your reel has the 4 clips you kept, in the order you filmed them.',
      b: () => "When you're ready to edit, tap Edit video.",
    },
    editor: {
      // Every installed editor works (the whole list is lit as one group): the person picks the one they really use.
      step: 6, sel: '.sheet [data-ed]', ring: '.sheet .sh-body', group: true, acts: ['pickEditor'], cue: 'Your editor',
      t: () => 'Pick the app you edit in.',
      b: () => 'Tap the one you use. A practice run sends nothing.',
    },
    send: { step: 6, page: true, acts: ['gdNext'] },
    end: { step: 7, page: true, acts: ['gdFinish'] },
  };
  const ALWAYS = ['gdSkip', 'gdStay', 'gdLeaveGo'];
  const val = (x, s, u) => (typeof x === 'function' ? x(s, u) : x);

  /** Which beat the practice state is at. */
  function beatOf(s, u) {
    const r = u.route;
    if (r === 'gd-done') return 'end';
    if (r === 'gd-send') return 'send';
    if (r === 'player' || r === 'player-done') {
      if (!u.player || u.player.done) return 'done';
      const c = s.clips[u.player.session[u.player.i]];
      return c && c.practiceBad ? 'skip' : 'tag';
    }
    if (r === 'reel') return u.sheet && u.sheet.type === 'editor' ? 'editor' : 'edit';
    if (r === 'totag') return 'start';
    const n = recorded(s);
    if (n && !s.toTag.length) return 'reel';
    // While the sample clips land (and for a moment after), step 2 stays on screen.
    if (s.shooting.on) return n >= N && !(u.guide && u.guide.filming) ? 'off' : 'film';
    return n >= N ? 'tab' : 'on';
  }
  RH.guideBeat = beatOf;

  /* ---------------------------------------------------------------- Note */
  /** Step 2's control, inside the note: the glowing "Add 5 sample clips", then five slots that fill as clips land. */
  function filmControl(s, u) {
    if (!u.guide.filming && recorded(s) < N) return `<button class="btn filled tap gd-film" data-a="gdFilm">${icon('videocam', 'fill')}<span>Add 5 sample clips</span></button>`;
    const ids = Object.keys(s.clips);
    return `<div class="gd-slots" aria-hidden="true">${SAMPLES.map((x, k) => (ids[k] ? `<i class="on${k === ids.length - 1 && u.guide.filming ? ' new' : ''}" style="background-image:url(&quot;${RH.thumb(x.theme, x.seed, 'v')}&quot;)"></i>` : '<i></i>')).join('')}</div>`;
  }
  const dots = (step) => `<span class="gd-dots" aria-hidden="true">${[1, 2, 3, 4, 5, 6, 7].map((k) => `<i class="${k === step ? 'on' : k < step ? 'done' : ''}"></i>`).join('')}</span>`;
  const top = (step, skip = true) => `<div class="gd-top"><span class="gd-step">Step ${step} of 7</span>${dots(step)}${skip ? '<button class="gd-skip tap" data-a="gdSkip">Skip guide</button>' : ''}</div>`;

  function overlay(s, u, key) {
    const b = BEATS[key];
    const t = b.t(s, u), body = b.b(s, u);
    const cls = ['gd', b.light ? 'light' : '', b.look ? 'look' : '', u.guide.rm ? 'rm' : '', u.guide.first ? 'first' : ''].filter(Boolean).join(' ');
    const ring = b.look || b.ring;
    return `<div class="${cls}" data-beat="${key}" data-sel="${esc(val(b.sel, s, u))}"${ring ? ` data-ring="${esc(ring)}"` : ''}${b.group ? ' data-group="1"' : ''}>
      <div class="gd-hole" aria-hidden="true"></div>
      <div class="gd-note" role="group" aria-label="Practice guide, step ${b.step} of 7" tabindex="-1"><div class="gd-in">${top(b.step)}
        <p class="gd-t">${esc(t)}</p><p class="gd-b" aria-live="polite">${esc(body)}</p>${b.inNote ? filmControl(s, u) : ''}</div><i class="gd-arrow" aria-hidden="true"></i></div></div>`;
  }

  /* -------------------------------------------------------------- Routes */
  /* The accidental take looks like one in the player: dark, tilted and blurred (the bundled clip really is). */
  const basePlayer = RH.routes.player;
  RH.routes.player = (s, u) => {
    const r = basePlayer(s, u);
    const P = u.player;
    const c = s.practice && P && !P.done ? s.clips[P.session[P.i]] : null;
    if (c && c.practiceBad && r && r.html) r.html = r.html.replace('class="p2-vid cover', 'class="p2-vid cover gd-bad');
    return r;
  };

  /* The hand-off: what happens next in real use. Nothing is sent from a practice run. */
  RH.routes['gd-send'] = (s, u) => {
    const key = u.p.ed || editorKey(s);
    const name = EDITORS[key];
    const clips = q.clipsOf(s, REEL);
    const strip = clips.map((c, i) => `<li style="--i:${i}"><img src="${RH.thumb(c.theme, c.seed, 'v')}" alt=""><b>${i + 1}</b></li>`).join('');
    const [title, body] = key === 'vn'
      ? ['In real use, TakeTray copies your 4 clips for VN, then VN opens.', 'VN needs its own copies. TakeTray deletes them when you tap Done editing.']
      : key === 'other'
        ? ["In real use, Android's share menu opens with your 4 clips in order.", 'Pick any app there. A practice run sends nothing.']
        : [`In real use, ${name} opens now with your 4 clips in order.`, 'You edit there as usual. A practice run sends nothing.'];
    return {
      html: `<div class="scr gd-page gd-send"><div class="gd-pbody">${top(6)}
        <div class="gd-art" role="img" aria-label="${esc(`${name === 'your editor' ? 'Your editor' : name} with clips 1, 2, 3 and 4 in filming order`)}"><div class="gd-ed-head">${h.editorIcon(key)}<b>${esc(key === 'other' ? 'Your editor' : name)}</b><span>Practice preview</span></div>
          <div class="gd-ed-prev">${clips[0] ? `<img src="${RH.thumb(clips[0].theme, clips[0].seed, 'v')}" alt="">` : ''}<span class="ms" aria-hidden="true">play_arrow</span></div>
          <ol class="gd-ed-tl">${strip}</ol></div>
        <div class="gd-copy"><h2>${esc(title)}</h2><p>${esc(body)}</p></div>
        </div><div class="gd-pfoot">${h.btn({ label: 'Next', kind: 'filled', size: 'lg block', a: 'gdNext' })}</div></div>`,
    };
  };

  const LOOP = [['videocam', 'On', 'on'], ['fiber_manual_record', 'Film', 'rec'], ['videocam_off', 'Off', ''], ['sell', 'Tag', 'tag'], ['movie_edit', 'Edit', 'ed']];
  const loop = (cls = '') => `<ol class="gd-loop ${cls}" aria-label="Shooting mode on, film, off, tag, edit">${LOOP.map(([ic, l, c]) => `<li class="${c}"><span class="ic">${icon(ic, 'fill')}</span><span>${l}</span></li>`).join('')}</ol>`;

  RH.routes['gd-done'] = () => ({
    html: `<div class="scr gd-page gd-done"><div class="gd-pbody">${top(7, false)}
      <div class="gd-grow"></div>${loop()}
      <div class="gd-copy"><h2>That's TakeTray</h2><p class="gd-line">Shooting mode on → film → off → tag → edit.</p><p>You can replay this guide from Settings.</p></div>
      <p class="gd-small">${icon('verified_user', 'fill')}<span>Finish clears the practice reel and clips. Your own reels stay as they are.</span></p>
      <div class="gd-grow"></div></div><div class="gd-pfoot">${h.btn({ label: 'Finish', kind: 'filled', size: 'lg block', a: 'gdFinish' })}</div></div>`,
  });

  /* The start card, once, at the end of setup. */
  RH.sheets.gdStart = (s, u) => `<div class="sheet gd-start ${u.sheet.fresh ? 'fresh' : ''}" role="dialog" aria-modal="true" aria-labelledby="gds-t"><div class="handle"></div>
    <div class="sh-body">${loop('mini')}<h2 id="gds-t">Take a 2-minute practice run?</h2><p>Film, tag and send to your editor, with 5 sample clips. Your own videos and reels aren't touched.</p>
    <div class="gd-acts">${h.btn({ label: 'Start', kind: 'filled', size: 'lg block', a: 'gdBegin' })}${h.btn({ label: 'Skip', kind: 'text', size: 'block', a: 'gdNotNow' })}</div>
    <p class="gd-foot">You can replay it any time from Settings.</p></div></div>`;

  RH.dialogs.gdLeave = () => RH.dlg(null, 'Leave the practice run?', '<p>The practice reel and clips will be cleared. You can replay the guide from Settings.</p>', h.btn({ label: 'Keep going', kind: 'text', a: 'gdStay' }) + h.btn({ label: 'Leave', kind: 'text', a: 'gdLeaveGo' }));

  /* Settings › Help › Replay the guide. */
  const baseSettings = RH.routes.settings;
  RH.routes.settings = (s, u) => {
    const r = baseSettings(s, u);
    const row = `<button class="li tap" data-a="gdReplay"><span class="lead">${icon('school')}</span><span class="txt"><b>Replay the guide</b><span>A 2-minute practice run with sample clips</span></span>${icon('chevron_right')}</button>`;
    r.html = r.html.replace('<div class="li-h">Help</div>', `<div class="li-h">Help</div>${row}`);
    return r;
  };

  /* Every route gets the overlay while the guide runs (except its own full-screen pages, and under Leave?). */
  const baseRender = RH.renderPhone;
  RH.renderPhone = function (s, u) {
    const out = baseRender(s, u);
    if (!u.guide || (u.dialog && u.dialog.type === 'gdLeave')) return out;
    const key = beatOf(s, u);
    if (BEATS[key].page) return out;
    const i = out.html.lastIndexOf('</div><div class="gbar');
    if (i > 0) out.html = out.html.slice(0, i) + overlay(s, u, key) + out.html.slice(i);
    return out;
  };

  /* ------------------------------------------------------------- Placing */
  /** Puts the lit hole on the control and the note beside it, never over it. Works in scaled gallery frames too. */
  function place(root) {
    root.querySelectorAll('.gd[data-sel]').forEach((gd) => {
      const vp = gd.parentElement;
      const hole = gd.querySelector('.gd-hole');
      const note = gd.querySelector('.gd-note');
      const target = vp.querySelector(gd.dataset.ring || gd.dataset.sel) || vp.querySelector(gd.dataset.sel);
      const W = vp.offsetWidth, H = vp.offsetHeight;
      if (!W) return;
      note.style.width = W - 32 + 'px';
      if (!target) { gd.classList.add('no-target'); note.style.top = 'auto'; note.style.bottom = '96px'; note.classList.add('placed'); return; }
      gd.classList.remove('no-target');
      // Bring the control into view inside its scroll area first.
      const sc = target.closest('.scroll');
      if (sc) {
        const tr0 = target.getBoundingClientRect(), sr = sc.getBoundingClientRect();
        const k0 = sr.height / sc.offsetHeight || 1;
        if (tr0.bottom > sr.bottom - 24 * k0) sc.scrollTop += (tr0.bottom - sr.bottom) / k0 + 120;
        else if (tr0.top < sr.top) sc.scrollTop -= (sr.top - tr0.top) / k0 + 24;
      }
      const vr = vp.getBoundingClientRect();
      const k = vr.width / W || 1;
      const tr = target.getBoundingClientRect();
      const pad = 6;
      let x = (tr.left - vr.left) / k - pad, y = (tr.top - vr.top) / k - pad, w = tr.width / k + pad * 2, hh = tr.height / k + pad * 2;
      x = Math.max(4, x); w = Math.min(w, W - 4 - x);
      const rad = parseFloat(getComputedStyle(target).borderTopLeftRadius) || 0;
      Object.assign(hole.style, { left: x + 'px', top: y + 'px', width: w + 'px', height: hh + 'px', borderRadius: Math.min(rad + pad, hh / 2, w / 2) + 'px' });
      // The note goes on the side with room; at 2× text it may scroll inside, but it never covers the control.
      const video = !!vp.closest('.ph.video');
      const minTop = video ? 40 : 8, gap = 14;
      note.style.maxHeight = 'none'; note.style.top = '0px'; note.style.bottom = 'auto';
      const nh = note.offsetHeight;
      const above = y - gap - minTop, below = H - (y + hh) - gap - 8;
      const side = below >= nh ? 'below' : above >= nh ? 'above' : below >= above ? 'below' : 'above';
      const room = side === 'below' ? below : above;
      const used = Math.min(nh, room);
      note.style.maxHeight = room + 'px';
      note.style.top = (side === 'below' ? y + hh + gap : y - gap - used) + 'px';
      note.dataset.side = side;
      note.style.setProperty('--ax', Math.max(18, Math.min(W - 32 - 32, x + w / 2 - 16 - 7)) + 'px');
      note.classList.add('placed');
    });
  }
  RH.guidePlace = place;

  // Gallery frames: place after each screen page renders, and again once fonts have loaded.
  const watch = () => {
    const v = document.getElementById('v-screen');
    if (!v) return;
    const now = () => { place(v); if (document.fonts) document.fonts.ready.then(() => place(v)); };
    new MutationObserver(now).observe(v, { childList: true });
    window.addEventListener('resize', () => place(v));
    window.addEventListener('load', () => place(v));
    // The hub may already have drawn the first screen (a link straight to a guide screen, or a reload on one).
    now();
  };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', watch); else watch();

  /* ----------------------------------------------------------- Prototype */
  const App = RH.App;
  const A = RH.ACTIONS;

  /** In the prototype: focus the note when the beat changes (TalkBack reads the note first), keep everything else out
      of reach, and Tab moves note → lit control → Skip guide. */
  const baseAppRender = App.render;
  App.render = function () {
    baseAppRender.call(this);
    const ph = this.phone;
    if (!ph) return;
    const gd = ph.querySelector('.gd');
    if (!this.u || !this.u.guide) { this.gdBeat = null; return; }
    if (!gd) {
      // Full-screen guide pages (the hand-off, Done): focus their heading when they appear.
      const page = ph.querySelector('.gd-page');
      const key = RH.guideBeat(this.s, this.u);
      if (page && key !== this.gdBeat) {
        const t = page.querySelector('h2');
        if (t && !document.getElementById('v-prototype').hidden) { t.setAttribute('tabindex', '-1'); t.focus({ preventScroll: true }); }
        this.gdBeat = key;
      }
      return;
    }
    place(ph);
    const key = gd.dataset.beat;
    const note = gd.querySelector('.gd-note');
    const target = ph.querySelector(gd.dataset.sel);
    const lit = (gd.dataset.group && ph.querySelector(gd.dataset.ring)) || target; // a lit group stays whole for TalkBack
    // Others are hidden from screen readers; the lit control and the note stay.
    let el = lit;
    while (el && el !== ph) {
      const p = el.parentElement;
      if (!p) break;
      [...p.children].forEach((c) => { if (c !== el && !c.classList.contains('gd') && !c.classList.contains('gbar')) c.setAttribute('aria-hidden', 'true'); });
      el = p;
    }
    ph.querySelectorAll('button, [data-a], input, a').forEach((b) => { if (!(lit && lit.contains(b)) && !gd.contains(b)) b.setAttribute('tabindex', '-1'); });
    // A new beat, or a new note on the same control (clip 1 → clip 2), is read out first; otherwise focus stays on the
    // lit control after it is used again (clips 2–4).
    const said = key + '|' + note.querySelector('.gd-t').textContent;
    const shown = !document.getElementById('v-prototype').hidden;
    if (said !== this.gdBeat) {
      note.classList.add('fresh');
      if (key !== (this.gdBeat || '').split('|')[0]) gd.classList.add('moved');
      if (shown) note.focus({ preventScroll: true });
      this.gdBeat = said;
    } else if (shown && target && (document.activeElement === document.body || !document.activeElement)) target.focus({ preventScroll: true });
  };

  let lastNudge = 0;
  function nudge(ph) {
    const note = ph && ph.querySelector('.gd-note');
    if (!note || Date.now() - lastNudge < 250) return;
    lastNudge = Date.now();
    note.classList.remove('nudge');
    void note.offsetWidth;
    note.classList.add('nudge');
    const gd = note.parentElement;
    gd.classList.add('nudging');
    setTimeout(() => { note.classList.remove('nudge'); gd.classList.remove('nudging'); }, 620);
  }

  /* Only the lit control works; a tap anywhere else nudges the note. */
  const baseAct = App.act;
  App.act = function (a, d, el) {
    const u = this.u;
    if (!u || !u.guide) return baseAct.call(this, a, d, el);
    if (ALWAYS.includes(a)) return baseAct.call(this, a, d, el);
    if (u.dialog && u.dialog.type === 'gdLeave') return;
    const key = beatOf(this.s, u);
    const b = BEATS[key];
    const ok = el && b.acts.includes(a) && (b.page ? el.closest('.gd-page') : el.closest(val(b.sel, this.s, u)));
    if (!ok) { if (el) nudge(this.phone); return; }
    return baseAct.call(this, a, d, el);
  };

  const once = { ph: null };
  const baseBind = App.bind;
  App.bind = function () {
    baseBind.call(this);
    const ph = this.phone;
    if (once.ph === ph) return;
    once.ph = ph;
    // Taps on blank, dimmed areas nudge too.
    ph.addEventListener('click', (e) => {
      if (!this.u || !this.u.guide || e.target.closest('[data-a], .gd-note, .gd-page, .dlg')) return;
      nudge(ph);
    }, true);
    // Keep the hole on the control if something scrolls.
    let raf = 0;
    ph.addEventListener('scroll', () => { if (!this.u || !this.u.guide) return; cancelAnimationFrame(raf); raf = requestAnimationFrame(() => place(ph)); }, true);
    window.addEventListener('resize', () => { if (this.u && this.u.guide) place(ph); });
    // Tab order while the guide runs: note → lit control → Skip guide → note.
    ph.addEventListener('keydown', (e) => {
      if (e.key !== 'Tab' || !this.u || !this.u.guide) return;
      const gd = ph.querySelector('.gd');
      if (!gd) return;
      const ring = [gd.querySelector('.gd-note'), ...ph.querySelectorAll(gd.dataset.sel), gd.querySelector('.gd-skip')].filter(Boolean);
      const i = ring.indexOf(document.activeElement);
      e.preventDefault();
      ring[(i + (e.shiftKey ? ring.length - 1 : 1) + ring.length) % ring.length].focus();
    });
  };

  /* Snackbars are not shown in a practice run: each note already says what happened. */
  const baseSnack = App.snack;
  App.snack = function (...args) { if (this.u && this.u.guide) return; return baseSnack.apply(this, args); };

  /* Back asks before leaving. */
  const baseBack = App.back;
  App.back = function () {
    if (this.u && this.u.guide) {
      this.u.dialog = this.u.dialog && this.u.dialog.type === 'gdLeave' ? null : { type: 'gdLeave' };
      return this.render();
    }
    return baseBack.call(this);
  };

  function begin(app, from) {
    Object.values(app.timers).forEach((t) => { clearTimeout(t); clearInterval(t); });
    app.gdReal = { s: app.s, u: app.u, hist: app.hist };
    // A copy of the person's settings and folders, then the practice data on top. (Not a fresh fixture: that would
    // restart the clip numbering the real store still uses.)
    app.s = practice(JSON.parse(JSON.stringify(app.s)), app.s);
    app.u = RH.defaultUI();
    app.u.guide = { from, first: true };
    app.hist = [];
    app.gdBeat = null;
    app.render();
    app.u.guide.first = false;
    app.log('Practice run: only the glowing control works. Try tapping something else, or Back.');
  }
  function end(app, how) {
    clearTimeout(app.timers.gdfilm);
    clearTimeout(app.timers.tag);
    const from = app.u.guide ? app.u.guide.from : 'setup';
    const real = app.gdReal;
    app.gdReal = null;
    app.gdBeat = null;
    if (real) { app.s = real.s; app.u = real.u; }
    app.u.guide = null; app.u.sheet = null; app.u.dialog = null; app.u.player = null;
    app.tab(from === 'settings' && how !== 'finish' ? 'settings' : 'home');
    if (how === 'skip') {
      if (from !== 'settings') app.u.hint = 'shoot';
      app.snack('Guide closed. Replay it any time from Settings.');
      app.log('Practice data dropped. Your reels are as they were.');
    } else app.log('Finished: the practice reel and clips are gone; this is your real Home.');
    app.render();
  }
  RH.guideStart = (app, from) => begin(app, from);

  Object.assign(A, {
    gdBegin() { this.u.sheet = null; begin(this, 'setup'); },
    gdNotNow() { this.u.sheet = null; this.u.hint = 'shoot'; this.render(); this.log('Skipped: the "Going out to shoot?" tip shows instead. Settings › Replay the guide starts it later.'); },
    gdReplay() { begin(this, 'settings'); },
    gdSkip() { end(this, 'skip'); },
    gdStay() { this.u.dialog = null; this.render(); },
    gdLeaveGo() { end(this, 'skip'); },
    gdFinish() { end(this, 'finish'); },
    gdNext() { this.nav('gd-done', {}, true); },
    /* Step 2: the sample clips land one by one (all at once with reduced motion), then step 3 follows. */
    gdFilm() {
      const g = this.u.guide;
      if (!g || g.filming || recorded(this.s) >= N) return;
      g.filming = true;
      const quick = this.rm || matchMedia('(prefers-reduced-motion: reduce)').matches;
      const land = () => {
        if (!this.u.guide) return;
        if (quick) while (recorded(this.s) < N) addClip(this.s, recorded(this.s));
        else addClip(this.s, recorded(this.s));
        this.render();
        if (recorded(this.s) < N) { this.timers.gdfilm = setTimeout(land, 450); return; }
        this.timers.gdfilm = setTimeout(() => { if (this.u.guide) { this.u.guide.filming = false; this.render(); } }, 1600);
      };
      this.render();
      this.timers.gdfilm = setTimeout(land, quick ? 0 : 300);
    },
  });

  /* In a practice run, picking an editor shows the hand-off; nothing is sent. */
  const basePick = A.pickEditor;
  A.pickEditor = function (d, el) {
    if (this.u.guide) { this.u.sheet = null; return this.nav('gd-send', { ed: d.ed }); }
    return basePick.call(this, d, el);
  };

  /* The start card replaces the "Going out to shoot?" tip at the end of setup. */
  ['obCreate', 'obFinish'].forEach((k) => {
    const base = A[k];
    A[k] = function (...args) {
      const r = base.apply(this, args);
      if (this.u.route === 'home' && this.u.hint === 'shoot' && !this.u.guide) {
        this.u.hint = null;
        this.u.sheet = { type: 'gdStart', fresh: true };
        this.render();
        this.u.sheet.fresh = false;
      }
      return r;
    };
  });

  /* Prototype flow: setup has just finished. */
  const baseLoad = App.load;
  App.load = function (flow, preset) {
    this.gdReal = null; this.gdBeat = null;
    if (flow !== 'guide') return baseLoad.call(this, flow, preset);
    baseLoad.call(this, 'explore');
    this.flow = 'guide';
    firstRun(this.s);
    this.u.route = 'home';
    this.u.sheet = { type: 'gdStart', fresh: true };
    this.syncPanel();
    this.render();
    this.u.sheet.fresh = false;
    this.log('Setup has just finished. Start the practice run, or Skip.');
  };

  /* -------------------------------------------------- Gallery: 46–53 */
  const go = (u, route, p = {}) => { u.route = route; u.p = p; };
  /** A practice state: n sample clips in, Shooting mode on or off, the first k sorted (kept, or skipped if bad). */
  function prep(s, u, { n = 0, on = false, sorted = 0, filming = false } = {}) {
    practice(s);
    u.guide = { from: 'setup', filming };
    for (let k = 0; k < n; k++) addClip(s, k);
    if (on) switchOn(s); else if (n) s.shooting.since = RH.TODAY + 'T19:24:00';
    const ids = s.toTag.slice(0, sorted);
    ids.forEach((id) => { if (s.clips[id].practiceBad) s.skipped.push(id); else s.clips[id].reels.push(REEL); });
    s.toTag = s.toTag.filter((id) => !ids.includes(id));
    if (kept(s)) s.lastTags = [REEL];
    go(u, 'home');
  }
  const player = (s, u, i, extra = {}) => {
    go(u, 'player');
    u.player = { session: Object.keys(s.clips), i, multi: false, picked: [], muted: true, paused: false, tagged: kept(s) ? { [REEL]: kept(s) } : {}, skippedN: s.skipped.length, ...extra };
  };
  const ALL = { n: 5, sorted: 5 };
  const editorSheet = (s, u) => { go(u, 'reel', { id: REEL }); u.sheet = { type: 'editor', id: REEL, ids: q.clipsOf(s, REEL).map((c) => c.id), all: true }; };

  const NOTE = 'Each note: "Step n of 7", what to do (title) and what it does in real life (body), and Skip guide. Only the lit control works; a tap anywhere else nudges the note.';
  RH.SCREENS.push(
    {
      n: 46, id: 'guide-start', title: 'Practice run: start and replay', group: 'Practice guide',
      notes: [
        'Owner request, 26 Nov 2026 (D-211): after setup, a 2-minute practice run on the real screens teaches how TakeTray is really used: Shooting mode on → film → off → tag → edit.',
        'The start card appears once, on Home, the moment setup ends (it replaces the "Going out to shoot?" tip). Start begins step 1; Skip, or tapping outside, shows the tip as before.',
        'Settings › Help › Replay the guide starts it again, straight to step 1. Finishing returns to Home; leaving early returns to Settings.',
        'It runs on practice data: one reel, "My first reel", and 5 bundled sample clips (one of them a bad take, to practise Skip). The person\'s own reels, clips, Shooting mode and To tag are never read or changed, and the practice data is gone the moment the guide ends.',
      ],
      spec: { Start: 'Step 1 on a practice Home.', Skip: 'Closes the card; the "Going out to shoot?" tip shows.', 'Replay the guide': 'Starts at step 1.', 'Shown again?': 'Never automatically. Only from Settings.' },
      states: [
        { id: 'card', label: 'End of setup: the start card', desc: 'On the person\'s own Home, with the reels they just named.', setup: (s, u) => { firstRun(s); u.sheet = { type: 'gdStart' }; } },
        { id: 'skip', label: 'Skip: the "Going out to shoot?" tip, as before', setup: (s, u) => { firstRun(s); u.hint = 'shoot'; } },
        { id: 'settings', label: 'Settings › Replay the guide', setup: (s, u) => go(u, 'settings') },
        { id: 'big', label: '2× text', setup: (s, u) => { firstRun(s); u.sheet = { type: 'gdStart' }; u.fs2 = true; } },
      ],
    },
    {
      n: 47, id: 'guide-1', title: 'Step 1 · Shooting mode on', group: 'Practice guide',
      notes: [
        'The switch is lit and glows; everything else is dimmed and blocked. ' + NOTE,
        'Glow: a 3 dp marigold ring 6 dp outside the control, and a halo that breathes out to 12 dp every 1.6 s. Dim: black at 62 % (light) or 70 % (dark); 38 % in the tag player so the clip stays watchable.',
        'The note grows from the "Going out to shoot?" tooltip (D-142): same radius family, title + body, an arrow to the control. It sits on whichever side has room and never covers the lit control; at 2× text it wraps and, if it must, scrolls inside.',
        'Reduced motion: a still ring with a soft second ring, no halo; the light jumps between controls instead of gliding; notes fade only.',
        'TalkBack reads the note first ("Practice guide, step 1 of 7. Going out to film?…"), then moves to the lit control; Skip guide comes last. Everything dimmed is hidden from TalkBack.',
        'Back asks "Leave the practice run?"; Skip guide leaves at once (it is always one tap, and the guide can be replayed).',
      ],
      spec: { 'Lit control': 'The Shooting mode switch.', 'Tap it': 'Shooting mode turns on (practice only) → step 2.', 'Tap elsewhere': 'Nothing happens; the note nudges (scale 1.03, 240 ms).', Back: 'Leave the practice run? Keep going / Leave.' },
      states: [
        { id: 'on', label: 'Turn on Shooting mode', setup: (s, u) => prep(s, u) },
        { id: 'big', label: '2× text: the note wraps and stays clear of the switch', setup: (s, u) => { prep(s, u); u.fs2 = true; } },
        { id: 'rm', label: 'Reduced motion: a still ring', setup: (s, u) => { prep(s, u); u.guide.rm = true; } },
        { id: 'leave', label: 'Back: "Leave the practice run?"', setup: (s, u) => { prep(s, u); u.dialog = { type: 'gdLeave' }; } },
      ],
    },
    {
      n: 48, id: 'guide-2', title: 'Step 2 · Film (5 sample clips)', group: 'Practice guide',
      notes: [
        'No camera in a practice run. With Shooting mode on, the note says to film as usual and offers one glowing button, "Add 5 sample clips". Nothing is saved to the gallery.',
        'The Shooting mode card is lit without a ring (look, don\'t tap): each clip shows on it as it lands, one every 0.45 s, while five slots in the note fill and the line counts "Adding clips… 3 of 5".',
        'Then "Done: 5 clips filmed. In real use, they land in To tag by themselves while you film." Step 3 follows by itself after 1.6 s.',
        'Clip 3 is an accidental take (dark, shaky, blurred): step 5 uses it to teach Skip.',
      ],
      spec: { 'Add 5 sample clips': 'The 5 sample clips land in the practice To tag.', 'The lit card': 'Shows the clips arriving; not tappable.', Then: 'Step 3, by itself.' },
      states: [
        { id: 'film', label: 'Film like you normally do: Add 5 sample clips', setup: (s, u) => prep(s, u, { on: true }) },
        { id: 'adding', label: 'Adding clips… 3 of 5', setup: (s, u) => prep(s, u, { on: true, n: 3, filming: true }) },
        { id: 'filmed', label: 'Done: 5 clips filmed', setup: (s, u) => prep(s, u, { on: true, n: 5, filming: true }) },
        { id: 'big', label: '2× text', setup: (s, u) => { prep(s, u, { on: true }); u.fs2 = true; } },
      ],
    },
    {
      n: 49, id: 'guide-3', title: 'Step 3 · Shooting mode off', group: 'Practice guide',
      notes: ['Shooting mode is still on and the card shows the last clip. The switch is lit again: "Done filming? Turn Shooting mode off."', 'The real-life reason is the point of this step: videos taken later (a screen recording, a friend\'s birthday) don\'t land in To tag.'],
      spec: { 'Lit control': 'The Shooting mode switch.', 'Tap it': 'Off → step 4.' },
      states: [
        { id: 'off', label: 'Turn Shooting mode off', setup: (s, u) => prep(s, u, { on: true, n: 5 }) },
        { id: 'big', label: '2× text', setup: (s, u) => { prep(s, u, { on: true, n: 5 }); u.fs2 = true; } },
      ],
    },
    {
      n: 50, id: 'guide-4', title: 'Step 4 · Your clips are in To tag', group: 'Practice guide',
      notes: ['First the To tag tab is lit, its badge showing 5: the clips just filmed went there by themselves.', 'On To tag, the 5 clips are already there in one scene, and Start tagging is lit: "No digging through your gallery."'],
      spec: { 'To tag tab': 'To tag.', 'Start tagging': 'The tag player from the first clip → step 5.' },
      states: [
        { id: 'tab', label: 'The To tag tab, badge 5', setup: (s, u) => prep(s, u, { n: 5 }) },
        { id: 'start', label: 'To tag: Start tagging', setup: (s, u) => { prep(s, u, { n: 5 }); go(u, 'totag'); } },
        { id: 'big', label: '2× text', setup: (s, u) => { prep(s, u, { n: 5 }); go(u, 'totag'); u.fs2 = true; } },
      ],
    },
    {
      n: 51, id: 'guide-5', title: 'Step 5 · Tag the clips, skip the bad take', group: 'Practice guide',
      notes: [
        'The full-screen tag player (D-171) with the practice clips. The dim is lighter here (38 %) so the clip stays watchable: watching it is part of the lesson.',
        'Clips 1, 2, 4 and 5: "My first reel" is lit in the dock. Clip 1: "Watch the clip, then tap the reel it belongs to." Then: "One tap per clip. The next one comes up on its own."',
        'Clip 3 is an accidental take (dark, tilted, blurred): Skip is lit instead. "Not every take is a keeper. Tap Skip." / "Skip takes it out of To tag. The video stays in your gallery, and you can bring it back from Skipped." The reel is blocked on this clip.',
        'Taps feel exactly as in real use (the reel fills, a tick, the next clip slides up). After the 5th: All done ("My first reel +4 · Skipped 1"), and "See your reels" is lit.',
      ],
      spec: { 'My first reel': 'Tags the clip; the next one comes up.', Skip: 'Clip 3 only: moves it to Skipped.', 'See your reels': 'Practice Home → step 6.' },
      states: [
        { id: 'first', label: 'Clip 1: watch, then tap the reel', setup: (s, u) => { prep(s, u, { n: 5 }); player(s, u, 0); } },
        { id: 'next', label: 'Clip 2: one tap per clip', setup: (s, u) => { prep(s, u, { n: 5, sorted: 1 }); player(s, u, 1); } },
        { id: 'skip', label: 'Clip 3, a bad take: Skip', setup: (s, u) => { prep(s, u, { n: 5, sorted: 2 }); player(s, u, 2); } },
        { id: 'after', label: 'Clip 4: back to one tap per clip', setup: (s, u) => { prep(s, u, { n: 5, sorted: 3 }); player(s, u, 3); } },
        { id: 'done', label: 'All done: See your reels', setup: (s, u) => { prep(s, u, ALL); player(s, u, 4, { done: true }); } },
        { id: 'big', label: '2× text: the Skip beat', setup: (s, u) => { prep(s, u, { n: 5, sorted: 2 }); player(s, u, 2); u.fs2 = true; } },
      ],
    },
    {
      n: 52, id: 'guide-6', title: 'Step 6 · Send to your editor', group: 'Practice guide',
      notes: [
        'Home: the practice reel is lit. Reel page: "Your reel has the 4 clips you kept, in the order you filmed them", with Edit video lit (the D-185 flow: every clip goes to the editor sheet).',
        'Editor sheet: the whole list of editors is lit ("Pick the app you edit in. Tap the one you use."), and every installed editor works, so people pick the one they really use. Editors that aren\'t installed stay greyed out, as in real use; "Choose clips instead" is dimmed.',
        'Nothing is sent from a practice run: the hand-off page says what happens next in real use for the editor picked: CapCut or Instagram Edits "opens now with your 4 clips in order"; VN: "TakeTray copies your 4 clips for VN, then VN opens"; Other app: "Android\'s share menu opens". Under it, a preview of the 4 clips in filming order.',
      ],
      spec: { 'My first reel': 'The reel page.', 'Edit video': 'The editor sheet with all 4 clips.', 'Any installed editor': 'The hand-off page for that editor.', Next: 'Step 7.' },
      states: [
        { id: 'reel', label: 'Home: open your reel', setup: (s, u) => prep(s, u, ALL) },
        { id: 'edit', label: 'Reel page: Edit video', setup: (s, u) => { prep(s, u, ALL); go(u, 'reel', { id: REEL }); } },
        { id: 'editor', label: 'Editor sheet: pick the app you edit in', setup: (s, u) => { prep(s, u, ALL); editorSheet(s, u); } },
        { id: 'send', label: 'In real use, CapCut opens now', setup: (s, u) => { prep(s, u, ALL); go(u, 'gd-send', { ed: 'capcut' }); } },
        { id: 'sendvn', label: 'Picked VN: copies first, then VN opens', setup: (s, u) => { prep(s, u, ALL); go(u, 'gd-send', { ed: 'vn' }); } },
        { id: 'sendother', label: "Picked Other app: Android's share menu", setup: (s, u) => { prep(s, u, ALL); go(u, 'gd-send', { ed: 'other' }); } },
        { id: 'nocap', label: 'No CapCut on the phone: it stays greyed out, the rest work', setup: (s, u) => { s.editorsInstalled.capcut = false; prep(s, u, ALL); editorSheet(s, u); } },
      ],
    },
    {
      n: 53, id: 'guide-7', title: 'Step 7 · Done', group: 'Practice guide',
      notes: ['The whole loop in one line, as five steps: On → Film → Off → Tag → Edit. "You can replay this guide from Settings."', 'No Skip guide here: Finish is the only way on. It clears the practice data and lands on the person\'s own Home, as they left it (no tip: they have just learned it).'],
      spec: { Finish: 'Clears the practice reel and clips; the real Home.' },
      states: [
        { id: 'done', label: "That's TakeTray", setup: (s, u) => { prep(s, u, ALL); go(u, 'gd-done'); } },
        { id: 'big', label: '2× text', setup: (s, u) => { prep(s, u, ALL); go(u, 'gd-done'); u.fs2 = true; } },
        { id: 'after', label: 'After Finish: the real Home, untouched', setup: (s) => { firstRun(s); } },
      ],
    },
  );
})();
