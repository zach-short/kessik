({ url, lines, destination, body }) => {
    // This function only runs in the disposable local document. It has no app bridge.
    const fields = () => [...document.querySelectorAll("main textarea")];
    const targets = fields().filter(field => field.dataset.app === destination);
    if (location.href !== url || targets.length !== 1 || !body || document.querySelector("#review")) {
        return false;
    }
    const target = targets[0];
    const original = fields().map(field => [field, field.value, field.dataset.app]);
    const review = document.createElement("aside");
    review.id = "review";
    const title = document.createElement("strong");
    title.textContent = "Local preview for " + destination;
    const text = document.createElement("p");
    text.style.whiteSpace = "pre-wrap";
    text.textContent = body;
    const apply = document.createElement("button");
    apply.textContent = "Place in empty test draft";
    apply.id = "place";
    const stop = document.createElement("button");
    stop.textContent = "Stop";
    stop.id = "stop";
    const status = document.createElement("p");
    status.role = "status";
    review.append(title, text, apply, stop, status);
    document.querySelector("section").prepend(review);
    let pending = true;
    const finish = message => {
        if (!pending) return;
        pending = false;
        apply.disabled = true;
        stop.disabled = true;
        status.textContent = message;
    };
    const cancel = () => finish("Stopped. No text entered.");
    window.addEventListener("blur", cancel, {once: true});
    document.addEventListener("visibilitychange", cancel, {once: true});
    document.addEventListener("input", cancel, {once: true});
    document.addEventListener("keydown", event => { if (event.key === "Escape") cancel(); });
    stop.addEventListener("click", cancel);
    if (target.value !== "") finish("The field already has a draft.");
    apply.addEventListener("click", () => {
        const current = fields();
        const observed = [...document.querySelectorAll("main > h2, main > p")].map(e => e.textContent);
        if (!pending || !document.hasFocus() || document.hidden || location.href !== url ||
            target.value !== "" || target.disabled || target.readOnly || !target.isConnected ||
            text.textContent !== body || title.textContent !== "Local preview for " + destination ||
            JSON.stringify(observed) !== JSON.stringify(lines) ||
            current.length !== original.length || original.some(([field, value, app], index) =>
                current[index] !== field || field.value !== value || field.dataset.app !== app)) {
            cancel();
            return;
        }
        target.value = body;
        finish(target.value === body ? "Verified in the local test field." : "Check the local test field.");
    }, {once: true});
    review.scrollIntoView({block: "nearest", behavior: "instant"});
    return true;
}
