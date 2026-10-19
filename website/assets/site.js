// ForgeForm website. The page is complete without this file; it only draws
// attention to the check-in's figures, one at a time, on the real screenshot.
(function () {
  "use strict";
  var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  function rings(card) {
    var map = {};
    Array.prototype.forEach.call(card.querySelectorAll("[data-ring]"), function (r) { map[r.dataset.ring] = r; });
    return map;
  }
  function show(map, key) {
    Object.keys(map).forEach(function (k) { map[k].classList.toggle("on", k === key); });
  }

  // The hero card: each figure is pointed at once, in the order the trainer
  // reads them, then the card is left alone.
  var hero = document.querySelector("[data-fill]");
  if (hero && !reduce && "IntersectionObserver" in window) {
    var heroRings = rings(hero);
    var order = ["sessions", "calories", "protein", "weight", "answers"];
    var seen = new IntersectionObserver(function (entries) {
      if (!entries[0].isIntersecting) return;
      seen.disconnect();
      order.forEach(function (key, i) {
        setTimeout(function () { show(heroRings, key); }, 600 + i * 700);
      });
      setTimeout(function () { show(heroRings, null); }, 600 + order.length * 700 + 400);
    }, { threshold: 0.5 });
    seen.observe(hero);
  }

  // "Where every number comes from": the pinned card points at the figure
  // whose source is in the middle of the screen.
  var mini = document.querySelector(".trace__mini [data-checkin]");
  if (mini && "IntersectionObserver" in window) {
    var miniRings = rings(mini);
    var watch = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) show(miniRings, entry.target.dataset.source);
      });
    }, { rootMargin: "-45% 0px -45% 0px" });
    Array.prototype.forEach.call(document.querySelectorAll("[data-source]"), function (s) { watch.observe(s); });
  }
})();
