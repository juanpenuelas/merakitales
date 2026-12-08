// No analytics, no cookies. Three small jobs:
(function () {
  // 1. Hand the ad's campaign to the stores, so Play Console and App Store Connect can count installs per campaign.
  var q = new URLSearchParams(location.search);
  var ref = 'utm_source=' + encodeURIComponent(q.get('utm_source') || 'web') +
    '&utm_medium=' + encodeURIComponent(q.get('utm_medium') || 'landing') +
    (q.get('utm_campaign') ? '&utm_campaign=' + encodeURIComponent(q.get('utm_campaign')) : '');
  document.querySelectorAll('a[href^="https://play.google.com/store/apps/details"]').forEach(function (a) {
    a.href += '&referrer=' + encodeURIComponent(ref);
  });
  // pt = our App Store provider token; ct is capped at 30 characters by App Store Connect.
  document.querySelectorAll('a[href^="https://apps.apple.com/app/"]').forEach(function (a) {
    a.href += '?pt=118537295&ct=' + encodeURIComponent((q.get('utm_campaign') || 'web').slice(0, 30)) + '&mt=8';
  });

  // 2. Respect reduced motion: no autoplaying video.
  var video = document.querySelector('.hero-media video');
  if (video && matchMedia('(prefers-reduced-motion: reduce)').matches) {
    video.removeAttribute('autoplay');
    video.pause();
    video.controls = true;
  }

  // 3. Phones: show the download bar once the hero buttons have scrolled away and no other buttons are on screen.
  var bar = document.querySelector('.sticky');
  var groups = document.querySelectorAll('main .stores');
  if (!bar || document.documentElement.dataset.os === 'other' || !('IntersectionObserver' in window)) return;
  var visible = new Set();
  var heroAbove = false;
  bar.inert = true;
  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (e) {
      if (e.isIntersecting) visible.add(e.target); else visible.delete(e.target);
      if (e.target === groups[0]) heroAbove = !e.isIntersecting && e.boundingClientRect.top < 0;
    });
    var show = heroAbove && visible.size === 0;
    bar.classList.toggle('show', show);
    bar.inert = !show;
  });
  groups.forEach(function (g) { io.observe(g); });
})();
