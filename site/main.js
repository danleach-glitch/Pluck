// Pluck landing page. No trackers, no network calls beyond this site's own files.
(function () {
  var reduce = window.matchMedia('(prefers-reduced-motion: reduce)');

  // 1. App Store buttons: computers get the Mac listing. Phones and tablets keep
  //    the plain link, which iOS opens in the App Store app. iPadOS Safari
  //    claims to be a Mac, so touch support tells an iPad apart.
  var ua = navigator.userAgent;
  var mobile = /iPhone|iPad|iPod|Android/.test(ua) || navigator.maxTouchPoints > 1;
  if (!mobile) {
    document.querySelectorAll('a[href^="https://apps.apple.com/"]').forEach(function (a) {
      a.href = a.href + (a.href.indexOf('?') < 0 ? '?' : '&') + 'platform=mac';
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
