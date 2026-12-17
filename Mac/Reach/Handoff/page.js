async projects => {
    const byId = id => document.getElementById(id);
    const request = byId("request");
    const place = byId("place");
    const notice = byId("status");
    const route = location.href;
    const title = document.title;
    const fields = [];
    const buttons = [];
    const guides = {};
    let selected = projects[0];
    let generation = 0;
    let pending = null;
    let history = [];
    let delivered = null;
    let dirty = false;
    let attempted = false;
    const nativeValue = Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, "value").get;
    const readField = field => nativeValue.call(field);
    // Remember intervening changes even if the page restores identical markup.
    let changed = false;
    const observer = new MutationObserver(() => { changed = true; });
    const intact = () => !changed && !observer.takeRecords().length;
    function watch() {
        observer.disconnect();
        changed = false;
        for (const id of ["fields", "evidence", "preview", "destination", "place", "projects"]) {
            observer.observe(byId(id), {subtree: true, characterData: true, childList: true, attributes: true,
                attributeFilter: ["data-app", "data-project", "class", "readonly", "hidden", "aria-pressed", "id"]});
        }
        observer.observe(document.querySelector("title"), {subtree: true, childList: true, characterData: true});
    }
    window.reachCanClose = () => !dirty && fields.every(t => !readField(t.field)) && !request.value;

    function status(state, message) {
        notice.dataset.state = state;
        notice.textContent = message;
    }

    function invalidate() {
        observer.disconnect();
        ++generation;
        pending = null;
        place.disabled = true;
    }

    function stop() {
        invalidate();
        if (!delivered) status("stopped", attempted
            ? "Stopped. Placement unverified. Inspect the drafts."
            : "Stopped. Review again to continue.");
    }

    function cancelOnChange() {
        if (pending || ["reading", "checking"].includes(notice.dataset.state)) stop();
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
                dirty = true;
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

    function evidence(project, section, index, choices = []) {
        selected = project;
        const lines = guides[project.name] || project.chrome;
        byId("guideName").textContent = (guides[project.name] ? "Test guide" : "Build guide") + " / " + lines.length / 2 + " entries";
        buttons.forEach((button, i) => button.setAttribute("aria-pressed", String(project === projects[i])));
        byId("source").replaceChildren(...project.terminal.map(line => {
            const row = document.createElement(/^FAIL\s/.test(line) ? "b" : "span");
            row.textContent = line + "\n";
            return row;
        }));
        const match = section ? (index ?? lines.indexOf(section)) : -1;
        const options = new Set(lines.flatMap((line, i) => i % 2 === 0 &&
            choices.some(choice => choice === line || choice === line + " / " + lines[i + 1]?.slice(0, 100)) ? [i, i + 1] : []));
        byId("guide").replaceChildren(...lines.map((line, i) => {
            const row = document.createElement("p");
            row.textContent = line;
            if (options.has(i) || (match >= 0 && (i === match || i === match + 1))) row.className = "hit";
            return row;
        }));
        const guide = byId("guide");
        const hit = guide.querySelector(".hit");
        guide.scrollTop = hit ? hit.offsetTop - guide.firstElementChild.offsetTop - 25 : 0;
    }

    async function review(next) {
        invalidate();
        delivered = null;
        byId("choices").replaceChildren();
        const revision = generation;
        const before = fields.map(({field}) => readField(field));
        watch();
        status("reading", "Matching the check and guide...");
        let answer;
        try {
            answer = await window.reviewDraft({history: next, guides});
        } catch {
            answer = {error: "Reach could not read the test sources."};
        }
        if (revision !== generation) return;
        if (!intact() || !document.hasFocus() || document.hidden || !identitiesIntact() ||
            fields.some(({field}, i) => readField(field) !== before[i])) return stop();
        observer.disconnect();
        if (answer.error) {
            status("blocked", answer.error);
            return;
        }
        const project = projects.find(p => p.name === answer.project);
        const targets = fields.filter(t => t.app === answer.destination && t.project === answer.project);
        if (!project) return stop();
        history = next;
        evidence(project, answer.section, answer.sectionIndex, answer.choices);
        if (!answer.destination) {
            fields.forEach(t => t.label.classList.remove("selected"));
            byId("undo").disabled = !history.length;
            byId("preview").textContent = answer.body || answer.partial || "";
            byId("destination").textContent = project.name + (answer.choices.length ? " / Choose one" : " / Answer");
            answer.choices.forEach((label, i) => {
                const choice = document.createElement("button");
                choice.textContent = (i + 1) + ". " + label;
                choice.onclick = () => revise(String(i + 1));
                byId("choices").append(choice);
            });
            const message = answer.partial ? answer.status.replace(answer.partial, "").trim() : answer.status;
            status(answer.choices.length ? "asked" : answer.partial ? "blocked" : "answered", message);
            return;
        }
        if (targets.length !== 1 || !answer.body || answer.confirmation !== place.textContent) return stop();
        const target = targets[0];
        fields.forEach(t => t.label.classList.toggle("selected", t === target));
        byId("undo").disabled = !history.length;
        byId("preview").textContent = answer.body;
        byId("destination").textContent = target.name;
        if (readField(target.field) !== "") {
            status("occupied", "Existing draft preserved. Choose another destination.");
            return;
        }
        const observed = byId("evidence").innerHTML;
        pending = {revision, target, before, body: answer.body, observed, confirmation: answer.confirmation};
        watch();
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

    function changeGuide(lines) {
        invalidate();
        if (lines) guides[selected.name] = lines;
        else delete guides[selected.name];
        history = [];
        request.value = "";
        evidence(selected);
        byId("choices").replaceChildren();
        byId("preview").textContent = "";
        byId("destination").textContent = selected.name + " / New guide";
        fields.forEach(t => t.label.classList.remove("selected"));
        byId("undo").disabled = true;
        if (selected !== projects[0]) history.push("use " + selected.name);
        status("changed", "Guide changed. Ask about the failed check or review again.");
    }

    byId("restore").onclick = () => changeGuide(null);
    byId("guideFile").onchange = async event => {
        invalidate();
        const revision = generation;
        const file = event.target.files[0];
        event.target.value = "";
        if (!file || file.size > 48000 || !file.name.toLowerCase().endsWith(".txt")) {
            return status("blocked", "Choose a synthetic text guide up to 48 KB.");
        }
        try {
            const lines = (await file.text()).split(/\r?\n/).map(line => line.trim()).filter(Boolean);
            if (revision !== generation) return;
            if (!lines.length || lines.length % 2 || lines.length > 400 || lines.some(line => line.length > 1200)) {
                return status("blocked", "Use up to 200 pairs of headings and guidance lines.");
            }
            changeGuide(lines);
        } catch {
            if (revision === generation) status("blocked", "Could not read the test guide.");
        }
    };

    request.addEventListener("input", () => {
        dirty = true;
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

    place.addEventListener("click", async event => {
        const proposal = pending;
        if (!proposal || !event.isTrusted || event.detail > 1) return;
        const {revision, target, before, body, observed, confirmation} = proposal;
        pending = null;
        place.disabled = true;
        const valid = () => revision === generation && intact() && document.hasFocus() && !document.hidden &&
            !request.value && identitiesIntact() && byId("place") === place && place.textContent === confirmation &&
            !target.field.disabled && !target.field.readOnly && target.field.checkVisibility() &&
            fields.every(t => t.label.classList.contains("selected") === (t === target)) &&
            byId("destination").textContent === target.name && byId("preview").textContent === body &&
            byId("evidence").innerHTML === observed;
        const unchanged = () => valid() && fields.every((t, i) => readField(t.field) === before[i]);
        if (!unchanged() || readField(target.field) !== "") return stop();
        status("checking", "Checking " + target.name + "...");
        if (typeof window.reviewPermit !== "function" || typeof window.reviewReadback !== "function") return stop();
        let allowed = false;
        try { allowed = await window.reviewPermit(); } catch {}
        if (revision !== generation) return;
        if (!allowed || !unchanged()) return stop();
        const exact = () => valid() && fields.every((t, i) => readField(t.field) === (t === target ? body : before[i]));
        const failed = () => {
            if (generation !== revision) return;
            invalidate();
            status("failed", "Could not verify placement. Inspect the drafts. Reach will not retry.");
        };
        try {
            dirty = true;
            attempted = true;
            target.field.value = body;
            target.field.focus({preventScroll: true});
            target.field.scrollIntoView({block: "nearest", behavior: "instant"});
            if (!exact()) return failed();
            if (!(await window.reviewReadback())) return failed();
            if (!exact()) return failed();
        } catch { return failed(); }
        invalidate();
        delivered = target;
        status("verified", "Verified in " + target.name + ". Unsent. Other fields unchanged.");
    });

    if (projects.length === 1) window.reachShorten = () => revise("Make that shorter");
    await review([]);
}
