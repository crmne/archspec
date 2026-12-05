// ArchSpec home page: hero example tabs (auto-advancing until touched) and
// Copy buttons.
(function () {
  function initShow(show) {
    if (show.dataset.asBound) return;
    show.dataset.asBound = "true";

    var tabs = Array.prototype.slice.call(show.querySelectorAll("[data-as-tab]"));
    var panes = Array.prototype.slice.call(show.querySelectorAll("[data-as-pane]"));
    var index = 0;

    function select(i) {
      index = i;
      tabs.forEach(function (tab, j) { tab.setAttribute("aria-selected", String(i === j)); });
      panes.forEach(function (pane, j) { pane.hidden = i !== j; });
    }

    var timer = null;
    var touched = false;
    function stop() { if (timer) { window.clearInterval(timer); timer = null; } }
    function play() {
      if (timer || touched) return;
      timer = window.setInterval(function () { select((index + 1) % tabs.length); }, 6000);
    }

    tabs.forEach(function (tab, i) {
      tab.addEventListener("click", function () { touched = true; stop(); select(i); });
    });
    show.addEventListener("mouseenter", stop);
    show.addEventListener("mouseleave", play);
    show.addEventListener("focusin", stop);

    select(0);
    var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (!reduce) play();
  }

  function copyText(button) {
    var box = button.closest("[data-as-copy-box]");
    var source = box ? box.querySelector("[data-as-copy-text]") : null;
    if (!source) {
      var win = button.closest(".as-win");
      source = win ? win.querySelector("pre") : null;
    }
    return source ? source.textContent.trim() : "";
  }

  function initCopy(button) {
    if (button.dataset.asBound) return;
    button.dataset.asBound = "true";
    button.addEventListener("click", function () {
      var text = copyText(button);
      var done = function (label) {
        button.textContent = label;
        window.setTimeout(function () { button.textContent = "Copy"; }, 1600);
      };
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(function () { done("Copied"); }, function () { done("Select to copy"); });
      } else {
        done("Select to copy");
      }
    });
  }

  function init() {
    document.querySelectorAll("[data-as-show]").forEach(initShow);
    document.querySelectorAll("[data-as-copy]").forEach(initCopy);
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
  document.addEventListener("turbo:load", init);
})();
