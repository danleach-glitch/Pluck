// Pluck landing page. No trackers, no network calls beyond this site's own files.
(function () {
  var reduce = window.matchMedia('(prefers-reduced-motion: reduce)');

  // 1. App Store: "Coming soon" until the apple-itunes-app meta tag exists.
  //    With it, every [data-appstore] element links to the listing.
  var meta = document.querySelector('meta[name="apple-itunes-app"]');
  var m = meta && /app-id=(\d+)/.exec(meta.content);
  if (m) {
    var url = 'https://apps.apple.com/app/id' + m[1];
    document.querySelectorAll('[data-appstore]').forEach(function (a) {
      a.href = url;
      var small = a.querySelector('.badge-small');
      if (small) { small.textContent = 'Download on the'; a.setAttribute('aria-label', 'Download on the App Store'); }
      var label = a.querySelector('.cta-label');
      if (label) { label.textContent = 'Get Pluck'; a.setAttribute('aria-label', 'Get Pluck on the App Store'); }
    });
  }

  var hasIO = 'IntersectionObserver' in window;

  // 2. CSS animations (.anim) run only while on screen; they start the first
  //    time they scroll into view and pause when they leave.
  var anims = document.querySelectorAll('.anim');
  if (!hasIO) {
    anims.forEach(function (el) { el.classList.add('in-view'); });
  } else {
    var aio = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) { e.target.classList.toggle('in-view', e.isIntersecting); });
    }, { threshold: 0.2 });
    anims.forEach(function (el) { aio.observe(el); });
  }

  // 3. Videos: load when near the screen. Autoplay videos play while visible;
  //    step videos play only while their step is showing.
  function load(v) {
    if (v.dataset.loaded) return;
    v.querySelectorAll('source[data-src]').forEach(function (s) { s.src = s.dataset.src; });
    v.dataset.loaded = '1';
    v.load();
  }
  function play(v) {
    if (reduce.matches) return;
    load(v);
    var p = v.play();
    if (p && p.catch) p.catch(function () {});
  }
  var videos = document.querySelectorAll('video[data-lazy]');
  if (reduce.matches) videos.forEach(function (v) { v.removeAttribute('autoplay'); v.controls = true; });
  if (!hasIO) {
    videos.forEach(load);
  } else {
    var vio = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        var v = e.target;
        if (e.isIntersecting) {
          load(v);
          if (!v.hasAttribute('data-step')) play(v);
        } else if (!v.hasAttribute('data-step')) {
          v.pause();
        }
      });
    }, { rootMargin: '300px 0px' });
    videos.forEach(function (v) { vio.observe(v); });
  }

  // 4. Sticky phone: the last step whose heading has passed 75% of the viewport is active.
  var steps = Array.prototype.slice.call(document.querySelectorAll('.step'));
  var screens = document.querySelectorAll('.screen');
  var current = -1;
  function setStep(i) {
    if (i === current) return;
    current = i;
    steps.forEach(function (s, n) { s.classList.toggle('on', n === i); });
    screens.forEach(function (sc, n) {
      var on = n === i;
      sc.classList.toggle('on', on);
      var v = sc.querySelector('video');
      if (!v) return;
      if (on) { v.currentTime = 0; play(v); } else { v.pause(); }
    });
  }
  var ticking = false;
  function update() {
    ticking = false;
    var line = window.innerHeight * 0.75, active = 0;
    steps.forEach(function (s, n) { if (s.querySelector('h3').getBoundingClientRect().top < line) active = n; });
    setStep(active);
  }
  if (steps.length) {
    window.addEventListener('scroll', function () {
      if (!ticking) { ticking = true; requestAnimationFrame(update); }
    }, { passive: true });
    window.addEventListener('resize', update);
    update();
  }
})();
