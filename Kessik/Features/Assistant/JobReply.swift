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
        /// A leading `/`, `!`, `#` or `&`: a slash command, bash mode, memory or background.
        case leadingCommand
        /// A trailing `\`: Claude Code reads Enter after it as a line break, not a send.
        case trailingBackslash

        var message: String {
            switch self {
            case .empty: "Type a reply first."
            case .tooLong: "A reply can have at most \(JobReply.maxLength) characters."
            case .twoLines: "A reply is one line. Remove the line breaks."
            case .badCharacter: "The reply has a character that cannot go to the job."
            case .leadingCommand: "A reply cannot start with /, !, # or &. Use the terminal for commands."
            case .trailingBackslash: "A reply cannot end with \\."
            }
        }
    }

    static let refusedCategories: Set<Unicode.GeneralCategory> = [
        .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned,
    ]
    static let leadingRefused: Set<Character> = ["/", "!", "#", "&"]

    /// The text to send, trimmed, or why it cannot go.
    static func check(_ raw: String) -> Result<String, TextProblem> {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failure(.empty) }
        if text.unicodeScalars.contains(where: { $0 == "\n" || $0 == "\r" }) { return .failure(.twoLines) }
        if text.unicodeScalars.contains(where: { refusedCategories.contains($0.properties.generalCategory) }) {
            return .failure(.badCharacter)
        }
        if text.unicodeScalars.count > maxLength { return .failure(.tooLong) }
        if let first = text.first, leadingRefused.contains(first) { return .failure(.leadingCommand) }
        if text.hasSuffix("\\") { return .failure(.trailingBackslash) }
        return .success(text)
    }

    /// Why the text cannot go, or nil when it can.
    static func problem(_ raw: String) -> TextProblem? {
        if case .failure(let problem) = check(raw) { return problem }
        return nil
    }

    // MARK: Classifier

    /// The one line under the input box. Only the plain mode lines are allowed: a background
    /// task, a vim mode, a notice or any other word there makes the screen `unknown`.
    static let footerPattern = #"^\s*(?:(?:⏸ manual mode on|⏵⏵ auto mode on)(?: \(shift\+tab to cycle\))?)?(?:(?: · )?\? for shortcuts)?\s*$"#
    /// Words of a dialog, a menu, a spinner, a survey, a limit, an update or a background task.
    /// Anywhere on the screen, one of them makes it `unknown`, even in the job's own output.
    static let markerPattern = #"(?i)(?:do you want to (?:proceed|make this edit|create|allow)|enter to select|to navigate|esc to cancel|esc to interrupt|tab to amend|ctrl\+c to|press enter|background|for agents|local agent|update installed|update available|/restart|usage limit|limit reached|rate limit|how is claude doing)"#
    /// A spinner line: a spinner glyph, then a word, then an ellipsis.
    static let spinnerPattern = #"^\s*[·✢✳✶✻✽∗*]\s+\S.*…"#
    /// A menu option under the cursor, as in "❯ 1. Yes".
    static let optionPattern = #"^\s*❯\s*[0-9]+\."#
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
        /// The lines above the input box, right trimmed, with the trailing blank lines dropped.
        var above: [String] = []

        static let unknown = Screen(state: .unknown)
    }

    /// The pane's lines, with escapes removed: `plain` keeps every character, `bright` drops the
    /// dim ones. Dim lasts across lines, as tmux writes it.
    static func lines(of capture: String) -> (plain: [String], bright: [String]) {
        var text = capture
        if text.hasSuffix("\n") { text.removeLast() }
        var plain: [String] = []
        var bright: [String] = []
        var dim = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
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
        return (plain, bright)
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
    /// idle input box at the bottom, with only the mode line under it, exactly two rules and one
    /// box prompt on the screen, and no dialog, menu, spinner or other marker anywhere.
    static func classify(_ capture: String) -> Screen {
        var (plain, bright) = lines(of: capture)
        while let last = plain.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            plain.removeLast()
            bright.removeLast()
        }
        let n = plain.count
        guard n >= 4, matches(footerPattern, plain[n - 1]), matches(rulePattern, plain[n - 2]) else { return .unknown }
        var top = -1
        var i = n - 3
        while i >= 0, i >= n - 3 - maxBoxLines {
            if matches(rulePattern, plain[i]) { top = i; break }
            i -= 1
        }
        guard top >= 0, top < n - 3, plain[top + 1].hasPrefix(boxPrefix) else { return .unknown }
        for k in (top + 2)..<(n - 2) where !plain[k].hasPrefix("  ") { return .unknown }
        var rules = 0
        var boxes = 0
        for line in plain {
            if matches(rulePattern, line) { rules += 1 }
            if line.hasPrefix(boxPrefix) { boxes += 1 }
            if matches(markerPattern, line) || matches(spinnerPattern, line) || matches(optionPattern, line) {
                return .unknown
            }
        }
        guard rules == 2, boxes == 1 else { return .unknown }
        var parts = Array(bright[(top + 1)..<(n - 2)])
        if parts[0].hasPrefix(boxPrefix) {
            parts[0] = String(parts[0].dropFirst(boxPrefix.count))
        } else {
            parts[0] = ""
        }
        for k in parts.indices.dropFirst() where parts[k].hasPrefix("  ") { parts[k] = String(parts[k].dropFirst(2)) }
        let text = parts.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        var above = plain[0..<top].map { String($0.reversed().drop(while: { $0.isWhitespace }).reversed()) }
        while above.last == "" { above.removeLast() }
        return Screen(state: text.isEmpty ? .idleEmpty : .idleText, boxText: text, above: above)
    }

    /// The text with all whitespace removed. Claude Code wraps the box at word boundaries and
    /// indents each next line, so the echo is compared without whitespace.
    static func squashed(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { !$0.properties.isWhitespace }))
    }

    /// Step 5: the screen after the typing is still the idle box, nothing new is above it (the
    /// `@` file picker draws there), and the box holds exactly the sent text.
    static func echoHolds(before: Screen, after: Screen, text: String) -> Bool {
        after.state == .idleText && stillAbove(before: before, after: after)
            && squashed(after.boxText) == squashed(text)
    }

    /// The lines above the box after the typing are the lines before, less the top ones that a
    /// taller box pushed off the screen.
    static func stillAbove(before: Screen, after: Screen) -> Bool {
        after.above.count <= before.above.count && Array(before.above.suffix(after.above.count)) == after.above
    }

    /// The clear rule after a missed deadline: only the idle box with a prefix of the text in it
    /// may be cleared.
    static func mayClear(before: Screen, now: Screen, text: String) -> Bool {
        now.state != .unknown && stillAbove(before: before, after: now)
            && squashed(text).hasPrefix(squashed(now.boxText))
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
        /// The job got the line and Enter.
        case sent
        /// No Enter went. The box is empty again, or was never typed into.
        case notSent
        /// No Enter went, and the typed text is still in the job's input box.
        case textLeft
        /// The link dropped before the script's last line came back. The job may have the line.
        case notConfirmed

        var line: String {
            switch self {
            case .sent: "Sent to the job."
            case .notSent: "Not sent. The job's screen changed. Open the terminal to answer."
            case .textLeft: "Not sent. The text is left in the job's input box. Open the terminal."
            case .notConfirmed: "Not confirmed. Check the job."
            }
        }
    }

    static let marker = "__KESSIK_REPLY__"

    /// Step 1: the script runs only while the Mac's newest event for the job is `stop`. A `needs`
    /// event is a permission prompt, which only the terminal answers.
    static func mayRun(lastEvent: String?) -> Bool { lastEvent == "stop" }

    /// Reads the script's output: its one marker line, then the state word.
    static func outcome(of output: String) -> Outcome {
        guard let line = output.split(separator: "\n").last(where: { $0.hasPrefix(marker + " ") }) else {
            return .notConfirmed
        }
        let word = line.dropFirst(marker.count + 1).split(separator: " ").first.map(String.init) ?? ""
        switch word {
        case "sent": return .sent
        case "not-sent": return .notSent
        case "text-left": return .textLeft
        default: return .notConfirmed
        }
    }

    /// A link error. With no connection the script never ran; any other error may come after the
    /// Enter, so it is not a "not sent".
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

    /// The Mac side, in Perl (5 ms to start, with a clock in microseconds). Steps of section 4.1:
    /// (2) one window and one pane, its process an installed Claude Code; (3) read the pane, which
    /// must be the empty idle box; (4) type the text; (5) read again until the box holds exactly
    /// the text and nothing changed above it; (6) Enter, only inside 150 ms of the read at step 3;
    /// (7) a hang-up is ignored, so the clear always runs. A late echo is cleared only after a new
    /// read shows the idle box with a prefix of the text in it, in one tmux command.
    static let script = #"""
    use strict; use warnings; use utf8; use feature 'unicode_strings';
    use Time::HiRes qw(time sleep); use MIME::Base64 qw(decode_base64); use Encode qw(decode encode);
    $SIG{HUP} = 'IGNORE'; $SIG{PIPE} = 'IGNORE'; $| = 1;
    binmode STDOUT, ':encoding(UTF-8)';
    $ENV{PATH} = '/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin';
    my $MARK = '\#(marker)';
    my $BUDGET = 0.150;
    my $MAXLEN = \#(maxLength);
    my $MAXBOX = \#(maxBoxLines);
    my $FOOTER = '\#(footerPattern)'; $FOOTER = qr/$FOOTER/;
    my $MARKERS = '\#(markerPattern)'; $MARKERS = qr/$MARKERS/;
    my $SPINNER = '\#(spinnerPattern)'; $SPINNER = qr/$SPINNER/;
    my $OPTION = '\#(optionPattern)'; $OPTION = qr/$OPTION/;
    my $RULE = '\#(rulePattern)'; $RULE = qr/$RULE/;
    my $BOX = "❯\x{A0}";
    sub done { print "$MARK $_[0]\n"; exit 0; }
    sub out { open(my $fh, '-|', @_) or return undef; local $/; my $o = <$fh>; close $fh; return undef if $?; return decode('UTF-8', $o // ''); }
    sub screen { return out('tmux', \#(Tmux.perlList(Tmux.styledCaptureArguments)), '-t', $_[0]); }
    sub parse {
      my ($raw) = @_; my (@p, @b); my $dim = 0;
      $raw =~ s/\n\z//;
      for my $line (split /\n/, $raw, -1) {
        my ($p, $b) = ('', '');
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
      return (\@p, \@b);
    }
    sub classify {
      my ($pl, $br) = parse($_[0]); my @p = @$pl; my @b = @$br;
      while (@p && $p[-1] =~ /^\s*$/) { pop @p; pop @b; }
      my $n = @p;
      return ('unknown', '', []) unless $n >= 4 && $p[-1] =~ $FOOTER && $p[-2] =~ $RULE;
      my $top = -1;
      for (my $i = $n - 3; $i >= 0 && $i >= $n - 3 - $MAXBOX; $i--) { if ($p[$i] =~ $RULE) { $top = $i; last; } }
      return ('unknown', '', []) unless $top >= 0 && $top < $n - 3 && index($p[$top + 1], $BOX) == 0;
      for my $k ($top + 2 .. $n - 3) { return ('unknown', '', []) unless index($p[$k], '  ') == 0; }
      my ($rules, $boxes) = (0, 0);
      for my $l (@p) {
        $rules++ if $l =~ $RULE; $boxes++ if index($l, $BOX) == 0;
        return ('unknown', '', []) if $l =~ $MARKERS || $l =~ $SPINNER || $l =~ $OPTION;
      }
      return ('unknown', '', []) unless $rules == 2 && $boxes == 1;
      my @t = @b[$top + 1 .. $n - 3];
      $t[0] = index($t[0], $BOX) == 0 ? substr($t[0], length $BOX) : '';
      for my $k (1 .. $#t) { $t[$k] =~ s/^  //; }
      my $text = join(' ', @t); $text =~ s/^[ \t\x{A0}]+|[ \t\x{A0}]+$//g;
      my @above = map { my $x = $_; $x =~ s/\s+\z//; $x } @p[0 .. $top - 1];
      pop @above while @above && $above[-1] eq '';
      return ($text eq '' ? 'idle-empty' : 'idle-text', $text, \@above);
    }
    sub squash { my $x = $_[0]; $x =~ s/\s+//g; return $x; }
    sub still_above {
      my ($before, $after) = @_; my ($nb, $na) = (scalar @$before, scalar @$after);
      return 0 if $na > $nb;
      for my $k (0 .. $na - 1) { return 0 unless $after->[$k] eq $before->[$nb - $na + $k]; }
      return 1;
    }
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
      && $text !~ /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Cs}\p{Co}\p{Cn}]/ && $text !~ /^[\/!#&]/
      && $text !~ /\\\z/ && $text !~ /^\s/ && $text !~ /\s\z/;
    my $list = out('tmux', 'list-panes', '-s', '-t', "=$session", '-F', '\#(Tmux.replyPaneFormat)');
    done('not-sent identity') unless defined $list;
    my @rows = grep { length } split /\n/, $list;
    done('not-sent identity') unless @rows == 1 && $rows[0] =~ /^(%[0-9]+) ([0-9]+)\z/;
    my ($pane, $pid) = ($1, $2);
    my $home = (getpwuid($<))[7];
    my $dir = "$home/\#(Tmux.claudeVersionsFolder)";
    my $exe = out('/usr/sbin/lsof', '-a', '-p', $pid, '-d', 'txt', '-Fn');
    my ($path) = defined $exe ? $exe =~ /^n(.*)$/m : ();
    done('not-sent identity') unless defined $path && index($path, $dir) == 0
      && substr($path, length $dir) =~ /^[0-9][0-9A-Za-z.+-]*\z/;
    my $t0 = time;
    my $raw = screen($pane);
    my ($s0, undef, $above0) = defined $raw ? classify($raw) : ('unknown', '', []);
    done('not-sent screen') unless $s0 eq 'idle-empty';
    sleep $pa if $pa > 0;
    done('not-sent late') if time - $t0 > $BUDGET;
    my $lit = $text; $lit =~ s/;\z/\\;/;
    my $typed = system('tmux', 'send-keys', '-t', $pane, '-l', '--', encode('UTF-8', $lit)) == 0;
    my $want = squash($text);
    my ($ok, $gone) = (0, 0);
    while ($typed) {
      my $r = screen($pane);
      my ($s, $t, $ab) = defined $r ? classify($r) : ('unknown', '', []);
      if ($s eq 'unknown' || !still_above($above0, $ab)) { $gone = 1; last; }
      if ($s eq 'idle-text' && squash($t) eq $want) { $ok = 1; last; }
      last if time - $t0 > $BUDGET;
      sleep 0.003;
    }
    done('not-sent changed') if $gone;
    if ($ok) {
      sleep $pb if $pb > 0;
      if (time - $t0 <= $BUDGET) {
        system('tmux', 'send-keys', '-t', $pane, 'Enter');
        done(sprintf('sent %d', (time - $t0) * 1000));
      }
    }
    my $r = screen($pane);
    my ($s, $t, $ab) = defined $r ? classify($r) : ('unknown', '', []);
    if ($s ne 'unknown' && still_above($above0, $ab) && index($want, squash($t)) == 0) {
      system('tmux', 'send-keys', '-t', $pane, '-N', length($text), 'BSpace') if $s eq 'idle-text';
      done(sprintf('not-sent late %d', (time - $t0) * 1000));
    }
    done('text-left');
    """#
}
