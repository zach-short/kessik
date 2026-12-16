// Anything the operator did not do is the person's input. Reach must stop for it.
for (const type of ['input', 'mousedown']) {
  document.addEventListener(type, e => {
    if (window.__op) return;
    const what = type + ':' + (e.target.id || e.target.tagName);
    (window.__human = window.__human || []).push(what);
    try { webkit.messageHandlers.human.postMessage(what); } catch (_) {}
  }, true);
}
