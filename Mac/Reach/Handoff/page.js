async projects => {
    const byId = id => document.getElementById(id);
    const request = byId("request");
    const place = byId("place");
    const notice = byId("status");
    const route = location.href;
    const title = document.title;
    const fields = [];
    const buttons = [];
    let generation = 0;
    let pending = null;
    let history = [];
    let delivered = null;

    function status(state, message) {
        notice.dataset.state = state;
        notice.textContent = message;
    }

    function invalidate() {
        ++generation;
        pending = null;
        place.disabled = true;
    }

    function stop() {
        invalidate();
        if (!delivered) status("stopped", "Stopped. No text entered. Review again to continue.");
    }

    function cancelOnChange() {
        if (pending || notice.dataset.state === "reading") stop();
    }

    for (const project of projects) {
        const button = document.createElement("button");
        button.textContent = project.name;
        button.addEventListener("click", () => revise("use " + project.name));
        byId("projects").append(button);
        buttons.push(button);
        for (const [app, value] of Object.entries(project.fields)) {
            const label = document.createElement("label");
            const name = project.name + " / " + app + " test draft";
            const field = document.createElement("textarea");
            field.dataset.project = project.name;
            field.dataset.app = app;
            field.placeholder = "Empty";
            field.autocomplete = "off";
            field.spellcheck = false;
            field.value = value;
            label.append(name, field);
            byId("fields").append(label);
            fields.push({label, field, name, project: project.name, app});
            field.addEventListener("input", () => {
                invalidate();
                status("edited", "Manual edit. Your text stays in this field.");
            });
        }
    }

    const identitiesIntact = () => {
        const current = document.querySelectorAll("textarea");
        return location.href === route && document.title === title &&
            current.length === fields.length && fields.every(({label, field, name, project, app}, i) =>
                current[i] === field && label.isConnected && field.parentNode === label &&
                label.textContent === name && field.dataset.project === project && field.dataset.app === app);
    };

    function evidence(project, section) {
        buttons.forEach((button, i) => button.setAttribute("aria-pressed", String(project === projects[i])));
        byId("source").replaceChildren(...project.terminal.map(line => {
            const row = document.createElement(/^FAIL\s/.test(line) ? "b" : "span");
            row.textContent = line + "\n";
            return row;
        }));
        const match = project.chrome.indexOf(section);
        byId("guide").replaceChildren(...project.chrome.map((line, i) => {
            const row = document.createElement("p");
            row.textContent = line;
            if (match >= 0 && (i === match || i === match + 1)) row.className = "hit";
            return row;
        }));
    }

    async function review(next) {
        invalidate();
        delivered = null;
        const revision = generation;
        const before = fields.map(({field}) => field.value);
        status("reading", "Matching the check and guide...");
        let answer;
        try {
            answer = await window.reviewDraft(next);
        } catch {
            answer = {error: "Reach could not read the test sources."};
        }
        if (revision !== generation) return;
        if (!document.hasFocus() || document.hidden || !identitiesIntact() ||
            fields.some(({field}, i) => field.value !== before[i])) return stop();
        if (answer.error) {
            status("blocked", answer.error);
            return;
        }
        const project = projects.find(p => p.name === answer.project);
        const targets = fields.filter(t => t.app === answer.destination && t.project === answer.project);
        if (!project || targets.length !== 1 || !answer.body) return stop();
        history = next;
        const target = targets[0];
        evidence(project, answer.section);
        fields.forEach(t => t.label.classList.toggle("selected", t === target));
        byId("undo").disabled = !history.length;
        byId("preview").textContent = answer.body;
        byId("destination").textContent = target.name;
        if (target.field.value !== "") {
            status("occupied", "Existing draft preserved. Choose another destination.");
            return;
        }
        const observed = byId("evidence").innerHTML;
        pending = {revision, target, before, body: answer.body, observed};
        place.disabled = false;
        status("ready", "Empty field verified. Review the text before placing it.");
    }

    function revise(text) {
        const change = text.trim();
        request.value = "";
        if (/^(stop|cancel|never mind)[.!]?$/i.test(change)) return stop();
        if (/^(undo|undo that)$/i.test(change)) return review(history.slice(0, -1));
        return review(change ? [...history, change] : history);
    }

    request.addEventListener("input", () => {
        invalidate();
        status("editing", "Press Return to review the change.");
    });
    request.addEventListener("keydown", event => {
        if (event.key === "Enter" && !event.isComposing && !event.repeat) revise(request.value);
    });
    byId("update").onclick = () => revise(request.value);
    byId("other").onclick = () => revise("the other project");
    byId("omit").onclick = () => revise("omit the guide");
    byId("undo").onclick = () => revise("undo");
    byId("again").onclick = () => revise("");
    byId("stop").onclick = stop;
    window.addEventListener("blur", cancelOnChange);
    window.addEventListener("pagehide", cancelOnChange);
    document.addEventListener("visibilitychange", cancelOnChange);
    document.addEventListener("keydown", event => {
        if (event.key === "Escape") stop();
    });

    place.addEventListener("click", event => {
        const proposal = pending;
        if (!proposal || !event.isTrusted || event.detail > 1) return;
        const {revision, target, before, body, observed} = proposal;
        if (revision !== generation || !document.hasFocus() || document.hidden || request.value ||
            !identitiesIntact() || target.field.value !== "" || target.field.disabled || target.field.readOnly ||
            !target.field.checkVisibility() || !target.label.classList.contains("selected") ||
            byId("destination").textContent !== target.name || byId("preview").textContent !== body ||
            byId("evidence").innerHTML !== observed ||
            fields.some(({field}, i) => field.value !== before[i])) return stop();
        invalidate();
        target.field.value = body;
        if (!identitiesIntact() || fields.some((t, i) => t.field.value !== (t === target ? body : before[i]))) {
            status("failed", "The field check failed. Inspect the drafts. Reach will not retry.");
            return;
        }
        delivered = target;
        status("verified", "Verified in " + target.name + ". Unsent. Other fields unchanged.");
        target.field.focus({preventScroll: true});
        target.field.scrollIntoView({block: "nearest", behavior: "instant"});
    });

    await review([]);
}
