// Pluck landing page. No trackers, no network calls beyond this site's own files.

// 1. App Store link: read the single source of truth, the apple-itunes-app meta tag.
(function () {
  var meta = document.querySelector('meta[name="apple-itunes-app"]');
  var m = meta && /app-id=(\d+)/.exec(meta.content);
  if (!m) return;
  var url = 'https://apps.apple.com/app/id' + m[1];
  document.querySelectorAll('[data-appstore]').forEach(function (a) { a.href = url; });
})();

// 2. Lazy-load the looping demo videos; play only while on screen.
(function () {
  var videos = document.querySelectorAll('video[data-lazy]');
  var reduce = window.matchMedia('(prefers-reduced-motion: reduce)');

  function load(v) {
    if (v.dataset.loaded) return;
    v.querySelectorAll('source[data-src]').forEach(function (s) { s.src = s.dataset.src; });
    v.dataset.loaded = '1';
    v.load();
  }

  function applyMotionPref() {
    videos.forEach(function (v) {
      if (reduce.matches) {
        v.removeAttribute('autoplay');
        v.controls = true;
        v.pause();
      } else {
        v.controls = false;
      }
    });
  }
  applyMotionPref();
  if (reduce.addEventListener) reduce.addEventListener('change', applyMotionPref);

  if (!('IntersectionObserver' in window)) {
    videos.forEach(load);
    return;
  }
  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (e) {
      var v = e.target;
      if (e.isIntersecting) {
        load(v);
        if (!reduce.matches) { var p = v.play(); if (p && p.catch) p.catch(function () {}); }
      } else if (v.dataset.loaded) {
        v.pause();
      }
    });
  }, { rootMargin: '200px 0px' });
  videos.forEach(function (v) { io.observe(v); });
})();
