// ArchSpec home page: the hero's findings tabs and Copy buttons.
(function () {
  function initShow(show) {
    if (show.dataset.asBound) return;
    show.dataset.asBound = "true";

    var tabs = Array.prototype.slice.call(show.querySelectorAll("[data-as-tab]"));
    var panes = Array.prototype.slice.call(show.querySelectorAll("[data-as-pane]"));

    // Tabs change only when the reader picks one. All panes share one grid
    // cell (see the CSS), so the panel keeps its height.
    function select(i, focus) {
      tabs.forEach(function (tab, j) {
        tab.setAttribute("aria-selected", String(i === j));
        tab.tabIndex = i === j ? 0 : -1;
      });
      panes.forEach(function (pane, j) {
        pane.classList.toggle("is-active", i === j);
        pane.setAttribute("aria-hidden", String(i !== j));
        if ("inert" in pane) pane.inert = i !== j;
      });
      if (focus) tabs[i].focus();
    }

    tabs.forEach(function (tab, i) {
      tab.addEventListener("click", function () { select(i); });
      tab.addEventListener("keydown", function (event) {
        var next = null;
        if (event.key === "ArrowRight") next = (i + 1) % tabs.length;
        if (event.key === "ArrowLeft") next = (i - 1 + tabs.length) % tabs.length;
        if (next !== null) { event.preventDefault(); select(next, true); }
      });
    });

    select(0);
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
