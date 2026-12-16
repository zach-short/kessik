import Foundation

/// The owner's typed answer to a waiting job's plain question (item 113, row K-A of
/// docs/design/answer-jobs-from-chat-2026-12-10.md, section 4.1).
///
/// The reply goes to the job's tmux pane over the admin login, in one script that runs on the Mac
/// in one `link.run`. The script checks the pane, types the owner's text, checks the echo, and
/// only then presses Enter, all inside a deadline of 150 ms from the read to the Enter. No model
/// sees the text on the way. Only a plain question gets a reply field: a permission prompt or a
/// choice dialog in the pane gets the terminal link only, because a job can print a fake dialog.
///
/// The classifier is written twice, once here for the sheet and the tests, and once in the Mac
/// script, which is the one that decides a send. Both read the same patterns from this file.
/// The script's `classify` mode reads a screen on standard input, so the two can be compared on
/// the same screens.
enum JobReply {
    // MARK: Text rules

    /// The longest reply, in Unicode scalars. Claude Code 2.1.345 turns a typed line of about 800
    /// characters into a "[Pasted text]" placeholder, which fails the echo check, so the limit is
    /// well under that (review 3, M8; the close-out of item 113 has the measures).
    static let maxLength = 500

    enum TextProblem: Error, Equatable {
        case empty
        case tooLong
        /// A line break: a reply is one line.
        case twoLines
        /// A control, format, separator, surrogate, private use or unassigned character.
        case badCharacter
        /// A leading `/`, `!`, `#`, `&` or `?`: a slash command, bash mode, memory, background or
        /// the shortcuts panel (a lone `?` in the empty box opens it and types nothing).
        case leadingCommand
        /// A leading digit: if a dialog opens between the read and the typing, a digit 1 to 4
        /// picks one of its options (second review, N4).
        case leadingDigit
        /// A trailing `\`: Claude Code reads Enter after it as a line break, not a send.
        case trailingBackslash
        /// An `@`: Claude Code opens its file picker, where Enter picks a file.
        case fileReference

        var message: String {
            switch self {
            case .empty: "Type a reply first."
            case .tooLong: "A reply can have at most \(JobReply.maxLength) characters."
            case .twoLines: "A reply is one line. Remove the line breaks."
            case .badCharacter: "The reply has a character that cannot go to the job."
            case .leadingCommand: "A reply cannot start with /, !, #, & or ?. Use the terminal for commands."
            case .leadingDigit: "A reply cannot start with a digit, which could pick a dialog option. Start with a word."
            case .trailingBackslash: "A reply cannot end with \\."
            case .fileReference: "A reply cannot hold @. Use the terminal to name a file."
            }
        }
    }

    static let refusedCategories: Set<Unicode.GeneralCategory> = [
        .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned,
    ]
    /// Read on the first Unicode scalar, as the Mac script reads its first code point: a `/` plus a
    /// combining mark is one grapheme that is not `/`, but its first scalar is (item 140, N1).
    static let leadingRefused: Set<Unicode.Scalar> = ["/", "!", "#", "&", "?"]

    /// The text to send, trimmed, or why it cannot go.
    static func check(_ raw: String) -> Result<String, TextProblem> {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failure(.empty) }
        if text.unicodeScalars.contains(where: { $0 == "\n" || $0 == "\r" }) { return .failure(.twoLines) }
        if text.unicodeScalars.contains(where: { refusedCategories.contains($0.properties.generalCategory) }) {
            return .failure(.badCharacter)
        }
        if text.unicodeScalars.count > maxLength { return .failure(.tooLong) }
        if let first = text.unicodeScalars.first, leadingRefused.contains(first) { return .failure(.leadingCommand) }
        if text.unicodeScalars.first?.properties.generalCategory == .decimalNumber { return .failure(.leadingDigit) }
        if text.hasSuffix("\\") { return .failure(.trailingBackslash) }
        if text.unicodeScalars.contains("@") { return .failure(.fileReference) }
        return .success(text)
    }

    /// Why the text cannot go, or nil when it can.
    static func problem(_ raw: String) -> TextProblem? {
        if case .failure(let problem) = check(raw) { return problem }
        return nil
    }

    /// Splits the output of `Tmux.styledPaneCommand`: the version on its first line (nil when the
    /// line is missing or empty) and the capture after it. The line holds the executable path under
    /// the versions folder, which `version(fromPath:)` reads; a path it cannot read gives nil.
    static func paneRead(_ output: String) -> (version: String?, capture: String) {
        let head = Tmux.paneVersionMarker + " "
        guard output.hasPrefix(head) else { return (nil, output) }
        let end = output.firstIndex(of: "\n") ?? output.endIndex
        // Not trimmed: the script reads the path as lsof prints it, so "2.1.346 " is no version here
        // either (item 140 review, F1).
        let version = output[output.index(output.startIndex, offsetBy: head.count)..<end]
        let capture = end < output.endIndex ? String(output[output.index(after: end)...]) : ""
        return (JobReply.version(fromPath: String(version)), capture)
    }

    // MARK: Classifier

    /// The one line under the input box. Only the plain mode lines are allowed: a background
    /// task, a vim mode, a notice or any other word there makes the screen `unknown`.
    static let footerPattern = #"^\s*(?:(?:⏸ manual mode on|⏵⏵ auto mode on)(?: \(shift\+tab to cycle\))?)?(?:(?: · )?\? for shortcuts)?\s*$"#
    /// Words of a dialog, a menu, a spinner, a survey, a limit, an update, a queue or a background
    /// task. On any line outside the input box, one of them makes the screen `unknown`, even in
    /// the job's own output. The box lines are the owner's text and are left out of every scan:
    /// the echo check compares them exactly (fix round 1, B1).
    static let markerPattern = #"(?i)(?:do you want to (?:proceed|make this edit|create|allow)|enter to select|to navigate|esc to cancel|esc to interrupt|tab to amend|ctrl\+c to|press enter|background|for agents|local agent|update installed|update available|/restart|usage limit|limit reached|rate limit|how is claude doing|[0-9]: dismiss|queued|send or clear your message|to stash)"#
    /// A spinner line: a spinner glyph, then a word, then an ellipsis.
    static let spinnerPattern = #"^\s*[·✢✳✶✻✽∗*●]\s+\S.*…"#
    /// A status line at the left edge that is not the "✻ Worked for 3s" line of a finished turn.
    static let statusPattern = #"^[·✢✳✶✻✽∗*●] (?!\S+ for [0-9])"#
    /// A menu option under the cursor, as in " ❯ 1. Yes", or any indented cursor. A past prompt in
    /// the transcript starts at the left edge.
    static let optionPattern = #"^(?:\s+❯|\s*❯\s*[0-9０-９]+\.)"#
    /// The Claude Code versions whose dialogs and keys proof P11 recorded (2.1.345 in item 113,
    /// 2.1.341 in its fix round 1, 2.1.346 in fix round 2, 2.1.348 by
    /// scripts/job-reply/p11.sh in item 140). A pane that runs any other version
    /// gets no reply: the script refuses it, and the sheet shows no field.
    static let claudeVersions = ["2.1.341", "2.1.345", "2.1.346", "2.1.348"]

    /// Whether a version read from the pane's process is one that P11 checked. No version, or
    /// one not on the list, is not.
    static func versionChecked(_ version: String?) -> Bool {
        guard let version else { return false }
        return claudeVersions.contains(version)
    }
    /// The path of a Claude Code executable under the versions folder: the version file itself
    /// (2.1.346 and before), or, since 2.1.347, the app bundle that the version file links to,
    /// `bundles/<version>@<build>/claude.app/Contents/MacOS/claude`. lsof names the bundle, so
    /// without the second form every version from 2.1.347 on reads as unchecked (item 140). The
    /// version is group 1 or group 2. Anything else, a longer name included, is no version.
    static let versionPathPattern = #"^(?:([0-9]+\.[0-9]+\.[0-9]+)|bundles/([0-9]+\.[0-9]+\.[0-9]+)@[0-9a-f]+\.[0-9a-f]+/claude\.app/Contents/MacOS/claude)\z"#

    /// The version that an executable path under the versions folder runs, read as the send
    /// script reads it, or nil.
    static func version(fromPath path: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: versionPathPattern),
              let match = regex.firstMatch(in: path, range: NSRange(path.startIndex..., in: path)) else { return nil }
        for group in 1...2 {
            if let range = Range(match.range(at: group), in: path) { return String(path[range]) }
        }
        return nil
    }
    /// A full rule line, as above and below the input box.
    static let rulePattern = #"^\s*─{20,}\s*$"#
    /// The first line of the input box: the prompt and a no-break space. A past prompt in the
    /// transcript has a plain space.
    static let boxPrefix = "❯\u{00A0}"
    /// At most this many lines of input box.
    static let maxBoxLines = 60

    enum State: String, Equatable {
        /// The idle input box, empty, and nothing else that waits on the screen.
        case idleEmpty = "idle-empty"
        /// The idle input box with text in it, and nothing else that waits.
        case idleText = "idle-text"
        /// Anything else. Fails closed.
        case unknown
    }

    /// One read of the pane.
    struct Screen: Equatable {
        var state: State
        /// The bright text in the input box, its lines joined with a space. A dim suggestion is
        /// not text.
        var boxText = ""
        /// Every character in the input box, dim or not, joined the same way.
        var boxPlain = ""
        /// The lines above the input box, right trimmed, with the trailing blank lines dropped.
        var above: [String] = []

        static let unknown = Screen(state: .unknown)
    }

    /// The pane's lines, with escapes removed: `plain` keeps every character, `bright` drops the
    /// dim ones, and `dimAtStart` says whether a line starts dim. Dim lasts across lines, as tmux
    /// writes it.
    static func lines(of capture: String) -> (plain: [String], bright: [String], dimAtStart: [Bool]) {
        var text = capture
        if text.hasSuffix("\n") { text.removeLast() }
        var plain: [String] = []
        var bright: [String] = []
        var dimAtStart: [Bool] = []
        var dim = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            dimAtStart.append(dim)
            let scalars = Array(line.unicodeScalars)
            var p = String.UnicodeScalarView()
            var b = String.UnicodeScalarView()
            var i = 0
            while i < scalars.count {
                let c = scalars[i]
                guard c == "\u{1B}" else {
                    p.append(c)
                    if !dim { b.append(c) }
                    i += 1
                    continue
                }
                i += 1
                guard i < scalars.count else { break }
                if scalars[i] == "[" {
                    // CSI: parameters, intermediates, one final byte.
                    var j = i + 1
                    while j < scalars.count, (0x30...0x3F).contains(scalars[j].value) { j += 1 }
                    let params = String(String.UnicodeScalarView(scalars[(i + 1)..<j]))
                    while j < scalars.count, (0x20...0x2F).contains(scalars[j].value) { j += 1 }
                    guard j < scalars.count else { i = j; break }
                    if scalars[j] == "m" { dim = sgrDim(params, dim: dim) }
                    i = j + 1
                } else if scalars[i] == "]" {
                    // OSC, such as a hyperlink: up to BEL or ESC backslash.
                    var j = i + 1
                    while j < scalars.count, scalars[j] != "\u{07}", scalars[j] != "\u{1B}" { j += 1 }
                    if j < scalars.count, scalars[j] == "\u{1B}" { j += 1 }
                    i = j + 1
                } else {
                    i += 1
                }
            }
            plain.append(String(p))
            bright.append(String(b))
        }
        return (plain, bright, dimAtStart)
    }

    /// The dim state after one SGR sequence. 38, 48 and 58 take a colour, whose numbers are not
    /// attributes.
    static func sgrDim(_ params: String, dim: Bool) -> Bool {
        var dim = dim
        var values = params.split(omittingEmptySubsequences: false, whereSeparator: { $0 == ";" || $0 == ":" })
            .map { Int($0) ?? 0 }
        if values.isEmpty { values = [0] }
        var i = 0
        while i < values.count {
            let v = values[i]
            if v == 38 || v == 48 || v == 58 {
                let kind = i + 1 < values.count ? values[i + 1] : -1
                i += kind == 5 ? 3 : kind == 2 ? 5 : 2
                continue
            }
            if v == 2 { dim = true }
            if v == 0 || v == 22 { dim = false }
            i += 1
        }
        return dim
    }

    private static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    /// Classifies one capture of the pane, taken with `capture-pane -p -e -J`. Strict: only the
    /// idle input box at the bottom, with only the mode line under it; outside the box, exactly
    /// two rules, no other box prompt, and no dialog, menu, spinner, status or other marker. The
    /// box lines are the owner's text, so no scan reads them (fix round 1, B1).
    static func classify(_ capture: String) -> Screen {
        var (plain, bright, dimAtStart) = lines(of: capture)
        while let last = plain.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            plain.removeLast()
            bright.removeLast()
            dimAtStart.removeLast()
        }
        let n = plain.count
        guard n >= 4, matches(footerPattern, plain[n - 1]), matches(rulePattern, plain[n - 2]) else { return .unknown }
        // The box: the lowest line that starts with the prompt, with a rule right above it. Its next
        // lines are indented two spaces, so none of them can start with the prompt.
        var start = -1
        var i = n - 3
        while i >= 1, i >= n - 3 - maxBoxLines {
            if plain[i].hasPrefix(boxPrefix) { start = i; break }
            i -= 1
        }
        guard start >= 1, matches(rulePattern, plain[start - 1]), !dimAtStart[start] else { return .unknown }
        for k in (start + 1)..<(n - 2) where !plain[k].hasPrefix("  ") { return .unknown }
        let box = start..<(n - 2)
        var rules = 0
        for (k, line) in plain.enumerated() where !box.contains(k) {
            if matches(rulePattern, line) { rules += 1 }
            if line.hasPrefix(boxPrefix) || matches(markerPattern, line) || matches(spinnerPattern, line)
                || matches(statusPattern, line) || matches(optionPattern, line) {
                return .unknown
            }
        }
        guard rules == 2 else { return .unknown }
        let text = boxText(Array(bright[box]))
        let all = boxText(Array(plain[box]))
        var above = plain[0..<(start - 1)].map { String($0.reversed().drop(while: { $0.isWhitespace }).reversed()) }
        while above.last == "" { above.removeLast() }
        return Screen(state: text.isEmpty ? .idleEmpty : .idleText, boxText: text, boxPlain: all, above: above)
    }

    private static let edgeSpace = CharacterSet(charactersIn: " \t\u{00A0}")

    /// The box lines as one text: the prompt off the first, the two-space indent off the others,
    /// joined with a space, trimmed.
    static func boxText(_ lines: [String]) -> String {
        var parts = lines
        guard !parts.isEmpty else { return "" }
        parts[0] = parts[0].hasPrefix(boxPrefix) ? String(parts[0].dropFirst(boxPrefix.count)) : ""
        for k in parts.indices.dropFirst() where parts[k].hasPrefix("  ") { parts[k] = String(parts[k].dropFirst(2)) }
        return parts.joined(separator: " ").trimmingCharacters(in: edgeSpace)
    }

    /// The text with all whitespace removed. Claude Code wraps the box at word boundaries and
    /// indents each next line, so the echo is compared without whitespace.
    static func squashed(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { !$0.properties.isWhitespace }))
    }

    /// Step 5: the screen after the typing is still the idle box, nothing new is above it (the
    /// `@` file picker draws there), and the box holds exactly the sent text, in its bright text
    /// and in all its text (fix round 1, N5).
    static func echoHolds(before: Screen, after: Screen, text: String) -> Bool {
        after.state == .idleText && stillAbove(before: before, after: after)
            && squashed(after.boxText) == squashed(text) && squashed(after.boxPlain) == squashed(text)
    }

    /// The lines above the box after the typing are the lines before, less the top ones that a
    /// taller box pushed off the screen.
    static func stillAbove(before: Screen, after: Screen) -> Bool {
        after.above.count <= before.above.count && Array(before.above.suffix(after.above.count)) == after.above
    }

    /// The clear rule after a missed deadline: only the idle box holding text that is a prefix of
    /// the sent text may be cleared.
    static func mayClear(before: Screen, now: Screen, text: String) -> Bool {
        now.state == .idleText && stillAbove(before: before, after: now)
            && squashed(text).hasPrefix(squashed(now.boxPlain))
    }

    /// The job's last message, from the lines above the box: from the last "⏺ " line up to the
    /// "✻ ... for 3s" line, paragraphs kept. Nil when there is none. Shown as plain text only.
    static func lastMessage(_ screen: Screen, max: Int = 1200) -> String? {
        guard let start = screen.above.lastIndex(where: { $0.hasPrefix("⏺ ") }) else { return nil }
        var paragraphs: [String] = []
        var current: [String] = []
        for (offset, raw) in screen.above[start...].enumerated() {
            if matches(#"^[·✢✳✶✻✽∗*] "#, raw) { break }
            var line = raw
            if offset == 0 { line = String(line.dropFirst(2)) }
            line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if !current.isEmpty { paragraphs.append(current.joined(separator: " ")); current = [] }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { paragraphs.append(current.joined(separator: " ")) }
        let text = paragraphs.joined(separator: "\n\n")
        guard !text.isEmpty else { return nil }
        return JobFollow.capped(text, max: max)
    }

    // MARK: The send

    /// What came of one send.
    enum Outcome: Equatable {
        /// The job got the line and Enter, and a read after the Enter saw the box let go of it.
        case sent
        /// No Enter went and no key was typed: the script stopped before the typing, or it never
        /// ran.
        case notSent
        /// No Enter went; the typed text was cleared, and a read after the clear saw the empty box.
        case cleared
        /// No Enter went, and the typed text may still be in the job's input box.
        case textLeft
        /// The result is not known: the link dropped, or a read after the Enter still saw the text.
        case notConfirmed

        var line: String {
            switch self {
            case .sent: "Sent to the job."
            case .notSent: "Not sent. This send typed nothing. Open the terminal to answer."
            case .cleared: "Not sent. The typed text was cleared, and the job's input box is empty. Open the terminal to answer."
            case .textLeft: "Not sent. The text may still be in the job's input box. Open the terminal to check it."
            case .notConfirmed: "Not confirmed. The text may have reached the job, or may still be in its input box. Check the job."
            }
        }
    }

    static let marker = "__KESSIK_REPLY__"

    /// Step 1: the script runs only while the Mac's newest event for the job is `stop`. A `needs`
    /// event is a permission prompt, which only the terminal answers.
    static func mayRun(lastEvent: String?) -> Bool { lastEvent == "stop" }

    /// Reads the script's output: its one marker line, then the state word. `not-sent` comes only
    /// before any key; `cleared` only after a read-back of the empty box; everything else after
    /// the typing starts is `text-left`, or `unconfirmed` after the Enter.
    static func outcome(of output: String) -> Outcome {
        guard let line = output.split(separator: "\n").last(where: { $0.hasPrefix(marker + " ") }) else {
            return .notConfirmed
        }
        let word = line.dropFirst(marker.count + 1).split(separator: " ").first.map(String.init) ?? ""
        switch word {
        case "sent": return .sent
        case "not-sent": return .notSent
        case "cleared": return .cleared
        case "text-left": return .textLeft
        default: return .notConfirmed
        }
    }

    /// A link error. With no connection the script never ran; any other error may come after the
    /// typing or the Enter, so it is not a "not sent".
    static func outcome(of error: Error) -> Outcome {
        error is MacLink.NotConnected ? .notSent : .notConfirmed
    }

    /// The test switch of proof P11: seconds to pause between steps 3 and 4 and between steps 5
    /// and 6. The app never sets it.
    struct Pauses: Equatable {
        var beforeTyping: Double = 0
        var beforeEnter: Double = 0
    }

    /// The command for `link.run`. The session name and the text are the only variables; both are
    /// checked again in the script, and the text travels as base64.
    static func command(session: String, text: String, pauses: Pauses = Pauses()) -> String {
        let b64 = Data(text.utf8).base64EncodedString()
        let args = ["send", session, b64, String(format: "%.3f", pauses.beforeTyping),
                    String(format: "%.3f", pauses.beforeEnter)]
        return Tmux.pathPrefix + "/usr/bin/perl -e " + Tmux.quote(script) + " -- "
            + args.map(Tmux.quote).joined(separator: " ")
    }

    /// The script's own classifier, for comparing it with `classify` on the same screen: it reads
    /// a capture on standard input and prints the state, then the box text.
    static let classifyCommand = "/usr/bin/perl -e " + Tmux.quote(script) + " -- classify"

    /// The Mac side, in Perl (5 ms to start, with a monotonic clock in microseconds). The same
    /// text is in `scripts/job-reply.pl`, which `scripts/check-job-reply.sh` runs on fixed screens
    /// and fake panes; a test checks that the two are the same. Steps of section 4.1: (2) one
    /// window and one pane, not in copy mode, its process an allowed Claude Code version; (3) read
    /// the pane, which must be the empty idle box; (4) type the text, only inside the deadline;
    /// (5) read again until the box holds exactly the text and nothing changed above it; (6) Enter,
    /// only inside 150 ms of the read at step 3, then a read that the box let go of the text;
    /// (7) a hang-up is ignored, so the clear always runs. A late echo is cleared only after a new
    /// read shows the idle box with a prefix of the text in it, in one tmux command, and then a
    /// read must show the empty box. `$TMUX` and `$LSOF` are on their own lines, so the gate can
    /// point a copy at fake programs.
    static let script = #"""
    use strict; use warnings; use utf8; use feature 'unicode_strings';
    use Time::HiRes qw(clock_gettime CLOCK_MONOTONIC sleep); use MIME::Base64 qw(decode_base64); use Encode qw(decode encode);
    $SIG{HUP} = 'IGNORE'; $SIG{PIPE} = 'IGNORE'; $| = 1;
    binmode STDOUT, ':encoding(UTF-8)';
    $ENV{PATH} = '/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin';
    my $TMUX = 'tmux';
    my $LSOF = '/usr/sbin/lsof';
    my $MARK = '\#(marker)';
    my $BUDGET = 0.150;
    my $MAXLEN = \#(maxLength);
    my $MAXBOX = \#(maxBoxLines);
    my $FOOTER = '\#(footerPattern)'; $FOOTER = qr/$FOOTER/;
    my $MARKERS = '\#(markerPattern)'; $MARKERS = qr/$MARKERS/;
    my $SPINNER = '\#(spinnerPattern)'; $SPINNER = qr/$SPINNER/;
    my $STATUS = '\#(statusPattern)'; $STATUS = qr/$STATUS/;
    my $OPTION = '\#(optionPattern)'; $OPTION = qr/$OPTION/;
    my $RULE = '\#(rulePattern)'; $RULE = qr/$RULE/;
    my %VERSIONS = map { $_ => 1 } (\#(Tmux.perlList(claudeVersions)));
    my $VERPATH = q'\#(versionPathPattern)'; $VERPATH = qr/$VERPATH/;
    my $BOX = "❯\x{A0}";
    sub now { return clock_gettime(CLOCK_MONOTONIC); }
    sub done { print "$MARK $_[0]\n"; exit 0; }
    sub out { open(my $fh, '-|', @_) or return undef; local $/; my $o = <$fh>; close $fh; return undef if $?; return decode('UTF-8', $o // ''); }
    sub screen { return out($TMUX, \#(Tmux.perlList(Tmux.styledCaptureArguments)), '-t', $_[0]); }
    sub press { return system($TMUX, 'send-keys', '-t', @_) == 0; }
    sub parse {
      my ($raw) = @_; my (@p, @b, @d); my $dim = 0;
      $raw =~ s/\n\z//;
      for my $line (split /\n/, $raw, -1) {
        my ($p, $b) = ('', ''); push @d, $dim;
        while (length $line) {
          if ($line =~ s/^\e\[([0-?]*)[ -\/]*([@-~])//) {
            next unless $2 eq 'm';
            my @n = map { $_ eq '' ? 0 : $_ + 0 } split /[;:]/, $1, -1; @n = (0) unless @n;
            for (my $i = 0; $i < @n; ) {
              my $v = $n[$i];
              if ($v == 38 || $v == 48 || $v == 58) { my $k = $n[$i + 1] // -1; $i += $k == 5 ? 3 : $k == 2 ? 5 : 2; next; }
              $dim = 1 if $v == 2; $dim = 0 if $v == 0 || $v == 22; $i++;
            }
          } elsif ($line =~ s/^\e\][^\a\e]*(?:\a|\e.?)?//s) {
          } elsif ($line =~ s/^\e.?//s) {
          } elsif ($line =~ s/^([^\e]+)//) { $p .= $1; $b .= $1 unless $dim; }
        }
        push @p, $p; push @b, $b;
      }
      return (\@p, \@b, \@d);
    }
    sub boxtext {
      my @t = @_; return '' unless @t;
      $t[0] = index($t[0], $BOX) == 0 ? substr($t[0], length $BOX) : '';
      for my $k (1 .. $#t) { $t[$k] =~ s/^  //; }
      my $x = join(' ', @t); $x =~ s/^[ \t\x{A0}]+|[ \t\x{A0}]+$//g; return $x;
    }
    sub classify {
      my ($pl, $br, $ds) = parse($_[0]); my @p = @$pl; my @b = @$br; my @d = @$ds;
      while (@p && $p[-1] =~ /^\s*$/) { pop @p; pop @b; pop @d; }
      my $n = @p; my @no = ('unknown', '', '', []);
      return @no unless $n >= 4 && $p[-1] =~ $FOOTER && $p[-2] =~ $RULE;
      my $start = -1;
      for (my $i = $n - 3; $i >= 1 && $i >= $n - 3 - $MAXBOX; $i--) { if (index($p[$i], $BOX) == 0) { $start = $i; last; } }
      return @no unless $start >= 1 && $p[$start - 1] =~ $RULE && !$d[$start];
      for my $k ($start + 1 .. $n - 3) { return @no unless index($p[$k], '  ') == 0; }
      my $rules = 0;
      for my $k (0 .. $n - 1) {
        next if $k >= $start && $k <= $n - 3;
        my $l = $p[$k];
        $rules++ if $l =~ $RULE;
        return @no if index($l, $BOX) == 0 || $l =~ $MARKERS || $l =~ $SPINNER || $l =~ $STATUS || $l =~ $OPTION;
      }
      return @no unless $rules == 2;
      my $bt = boxtext(@b[$start .. $n - 3]); my $pt = boxtext(@p[$start .. $n - 3]);
      my @above = map { my $x = $_; $x =~ s/\s+\z//; $x } @p[0 .. $start - 2];
      pop @above while @above && $above[-1] eq '';
      return ($bt eq '' ? 'idle-empty' : 'idle-text', $bt, $pt, \@above);
    }
    sub squash { my $x = $_[0]; $x =~ s/\s+//g; return $x; }
    sub still_above {
      my ($before, $after) = @_; my ($nb, $na) = (scalar @$before, scalar @$after);
      return 0 if $na > $nb;
      for my $k (0 .. $na - 1) { return 0 unless $after->[$k] eq $before->[$nb - $na + $k]; }
      return 1;
    }
    sub read_pane { my $r = screen($_[0]); return defined $r ? classify($r) : ('unknown', '', '', []); }
    my ($mode, $session, $b64, $pa, $pb) = @ARGV;
    $mode //= '';
    if ($mode eq 'classify') {
      local $/; my $raw = <STDIN>; my ($s, $t) = classify(decode('UTF-8', $raw // ''));
      print "$MARK $s\n$t\n"; exit 0;
    }
    done('not-sent args') unless $mode eq 'send' && defined $session && $session =~ /^job-[0-9]{1,9}\z/
      && defined $b64 && $b64 =~ m{^[A-Za-z0-9+/=]+\z};
    for ($pa, $pb) { $_ = 0 unless defined $_ && /^[0-9]{1,3}(?:\.[0-9]{1,3})?\z/; }
    my $text = eval { decode('UTF-8', decode_base64($b64), Encode::FB_CROAK) };
    done('not-sent text') unless defined $text && length($text) >= 1 && length($text) <= $MAXLEN
      && $text !~ /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Cs}\p{Co}\p{Cn}]/ && $text !~ /^[\/!#&?]/ && $text !~ /^\p{Nd}/
      && $text !~ /\\\z/ && $text !~ /\@/ && $text !~ /^\s/ && $text !~ /\s\z/;
    my $list = out($TMUX, 'list-panes', '-s', '-t', "=$session", '-F', '\#(Tmux.replyPaneFormat)');
    done('not-sent identity') unless defined $list;
    my @rows = grep { length } split /\n/, $list;
    done('not-sent identity') unless @rows == 1 && $rows[0] =~ /^(%[0-9]+) ([0-9]+) 0\z/;
    my ($pane, $pid) = ($1, $2);
    my $home = (getpwuid($<))[7];
    my $dir = "$home/\#(Tmux.claudeVersionsFolder)";
    my $exe = out($LSOF, '-a', '-p', $pid, '-d', 'txt', '-Fn');
    my ($path) = defined $exe ? $exe =~ /^n(.*)$/m : ();
    my $ver = defined $path && index($path, $dir) == 0 && substr($path, length $dir) =~ $VERPATH ? ($1 // $2) : undef;
    done('not-sent identity') unless defined $ver && $VERSIONS{$ver};
    my $t0 = now();
    my ($s0, undef, undef, $above0) = read_pane($pane);
    done('not-sent screen') unless $s0 eq 'idle-empty';
    sleep $pa if $pa > 0;
    done('not-sent late') if now() - $t0 > $BUDGET;
    my $lit = $text; $lit =~ s/;\z/\\;/;
    my $typed = press($pane, '-l', '--', encode('UTF-8', $lit));
    my $want = squash($text);
    my ($ok, $gone) = (0, !$typed);
    while ($typed) {
      my ($s, $t, $pt, $ab) = read_pane($pane);
      if ($s eq 'unknown' || !still_above($above0, $ab)) { $gone = 1; last; }
      if ($s eq 'idle-text' && squash($t) eq $want && squash($pt) eq $want) { $ok = 1; last; }
      last if now() - $t0 > $BUDGET;
      sleep 0.003;
    }
    done('text-left changed') if $gone;
    if ($ok) {
      sleep $pb if $pb > 0;
      if (now() - $t0 <= $BUDGET) {
        press($pane, 'Enter');
        my $ms = (now() - $t0) * 1000;
        my $until = now() + 1.0;
        while (1) {
          my $r = screen($pane);
          if (defined $r) {
            my ($s, undef, $pt) = classify($r);
            done(sprintf('sent %d', $ms)) unless $s eq 'idle-text' && squash($pt) eq $want;
          }
          last if now() > $until;
          sleep 0.01;
        }
        done('unconfirmed');
      }
    }
    my ($s, $t, $pt, $ab) = read_pane($pane);
    if ($s eq 'idle-text' && still_above($above0, $ab) && index($want, squash($pt)) == 0) {
      press($pane, '-N', length($text), 'BSpace');
      my $until = now() + 0.5;
      while (1) {
        my ($s2, undef, undef, $ab2) = read_pane($pane);
        done(sprintf('cleared %d', (now() - $t0) * 1000)) if $s2 eq 'idle-empty' && still_above($above0, $ab2);
        last if now() > $until;
        sleep 0.01;
      }
      done('text-left clear');
    }
    done('text-left late');
    """#
}


/// Display only. A worker report never authorizes another action or proves a test.
enum WorkerUpdate {
    static func reports(_ capture: String) -> [String] {
        var notes = [String]()
        for row in JobReply.lines(of: capture).plain.suffix(120) {
            let line = row.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("⏺ ") else { continue }
            let text = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            guard ["Progress:", "Result:", "Blocked:"].contains(where: text.hasPrefix),
                  notes.last != text else { continue }
            notes.append(JobFollow.capped(text))
        }
        return Array(notes.suffix(3))
    }

    static func headline(_ capture: String, lastEvent: String?) -> String? {
        if lastEvent == "stop", let message = JobReply.lastMessage(JobReply.classify(capture), max: 230) {
            return message
        }
        return reports(capture).last
    }
}
