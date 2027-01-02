import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! A piece of text in one style, placed on a line.
class Run {
    enum { NORMAL, BOLD, CODE }

    var text as String;
    var style as Number;
    var width as Number;
    var x as Number = 0;

    function initialize(dc as Dc, text_ as String, style_ as Number) {
        text = text_;
        style = style_;
        // Inline code has 4 px of background on each side.
        width = dc.getTextWidthInPixels(text, font()) + (style == CODE ? 8 : 0);
    }

    function font() as FontResource {
        return Ui.font(style == BOLD ? Rez.Fonts.SemiBold28 : (style == CODE ? Rez.Fonts.Mono25 : Rez.Fonts.Regular28));
    }
}

class RichLine {
    var runs as Array<Run> = [] as Array<Run>;
    //! Set for a line of a code block, which has no runs.
    var code as String?;
    var height as Number = 38;
    //! Extra space above, unless the line is first on screen.
    var gap as Number = 0;
    var indent as Number = 0;
    //! "1." for a numbered item, "-" for a bullet, on its first line only.
    var marker as String?;

    function initialize() {
    }
}

//! Lays out the markdown that server/halo/text.py lets through: # headings, - and 1. lists,
//! **bold**, `code` and ``` blocks. Anything else is shown as it is.
module Markdown {
    const CODE_CHARS = 22;

    function layout(dc as Dc, source as String, width as Number) as Array<RichLine> {
        var lines = [] as Array<RichLine>;
        var inCode = false;
        var gap = 0;
        var rest = source as String?;
        while (rest != null) {
            var at = rest.find("\n");
            var line = at == null ? rest : rest.substring(0, at) as String;
            rest = at == null ? null : rest.substring(at + 1, rest.length());

            var first = lines.size();
            if (line.find("```") == 0) {
                inCode = !inCode;
                gap = 12;
                continue;
            }
            if (inCode) {
                addCode(lines, line);
            } else if (line.length() > 0) {
                addText(dc, lines, line, width);
            }
            if (first > 0 && first < lines.size() && gap > 0) {
                lines[first].gap = gap;
            }
            if (first < lines.size()) {
                gap = 0;
            }
        }
        return lines;
    }

    //! Long code lines wrap at a space where possible, with the rest indented.
    function addCode(lines as Array<RichLine>, source as String) as Void {
        var rest = source;
        var lead = "";
        // Continue two spaces deeper than the line itself, within reason.
        var deeper = "  ";
        while (deeper.length() < 10 && rest.find(deeper) == 0) {
            deeper += "  ";
        }
        do {
            var room = CODE_CHARS - lead.length();
            var cut = rest.length();
            if (cut > room) {
                cut = lastSpace(rest, room);
            }
            var line = new RichLine();
            line.height = 30;
            line.code = lead + rest.substring(0, cut);
            lines.add(line);
            rest = rest.substring(cut, rest.length()) as String;
            if (rest.find(" ") == 0) {
                rest = rest.substring(1, rest.length()) as String;
            }
            lead = deeper;
        } while (rest.length() > 0);
    }

    //! Where to cut a line: the last space up to a limit that has text before it, else the limit.
    function lastSpace(s as String, limit as Number) as Number {
        var chars = s.toCharArray();
        var found = limit;
        var seenText = false;
        for (var i = 0; i <= limit; i++) {
            if (chars[i] != ' ') {
                seenText = true;
            } else if (seenText) {
                found = i;
            }
        }
        return found;
    }

    function addText(dc as Dc, lines as Array<RichLine>, source as String, width as Number) as Void {
        var first = lines.size();
        if (source.find("# ") == 0) {
            flow(dc, lines, [[new Run(dc, source.substring(2, source.length()) as String, Run.BOLD)]] as Array<Array<Run> >,
                0, width);
            if (first > 0) {
                lines[first].gap = 6;
            }
            return;
        }
        var text = source;
        var marker = null;
        var indent = 0;
        var dot = source.find(". ");
        if (source.find("- ") == 0) {
            marker = "-";
            indent = 22;
            text = source.substring(2, source.length()) as String;
        } else if (dot != null && dot > 0 && dot < 3 && isNumber(source.substring(0, dot) as String)) {
            marker = source.substring(0, dot + 1) as String;
            text = source.substring(dot + 2, source.length()) as String;
            indent = dc.getTextWidthInPixels(marker, Ui.font(Rez.Fonts.Regular28)) + 10;
            indent = indent < 36 ? 36 : indent;
        }
        flow(dc, lines, words(dc, text), indent, width);
        if (first < lines.size()) {
            lines[first].marker = marker;
        }
    }

    function isNumber(s as String) as Boolean {
        var chars = s.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            if (chars[i] < '0' || chars[i] > '9') {
                return false;
            }
        }
        return true;
    }

    //! Split into words. A word can hold several runs, such as bold text and the full stop after it.
    function words(dc as Dc, source as String) as Array<Array<Run> > {
        var all = [] as Array<Array<Run> >;
        var word = [] as Array<Run>;
        var bold = false;
        var rest = source;
        while (rest.length() > 0) {
            var star = rest.find("**");
            var tick = rest.find("`");
            var end = rest.length();
            if (star != null) {
                end = star;
            }
            if (tick != null && tick < end) {
                end = tick;
            }
            // Plain text up to the next mark
            var text = rest.substring(0, end) as String;
            while (text.length() > 0) {
                var space = text.find(" ");
                var piece = space == null ? text : text.substring(0, space) as String;
                if (piece.length() > 0) {
                    word.add(new Run(dc, piece, bold ? Run.BOLD : Run.NORMAL));
                }
                if (space == null) {
                    break;
                }
                if (word.size() > 0) {
                    all.add(word);
                    word = [] as Array<Run>;
                }
                text = text.substring(space + 1, text.length()) as String;
            }
            rest = rest.substring(end, rest.length()) as String;
            if (rest.length() == 0) {
                break;
            }
            if (rest.find("`") == 0) {
                rest = rest.substring(1, rest.length()) as String;
                var close = rest.find("`");
                var code = close == null ? rest : rest.substring(0, close) as String;
                if (code.length() > 0) {
                    word.add(new Run(dc, code, Run.CODE));
                }
                rest = close == null ? "" : rest.substring(close + 1, rest.length()) as String;
            } else {
                bold = !bold;
                rest = rest.substring(2, rest.length()) as String;
            }
        }
        if (word.size() > 0) {
            all.add(word);
        }
        return all;
    }

    //! Place words on lines that fit the width.
    function flow(dc as Dc, lines as Array<RichLine>, all as Array<Array<Run> >, indent as Number,
            width as Number) as Void {
        var space = dc.getTextWidthInPixels(" ", Ui.font(Rez.Fonts.Regular28));
        var room = width - indent;
        var line = new RichLine();
        line.indent = indent;
        var used = 0;
        for (var i = 0; i < all.size(); i++) {
            var word = all[i];
            var total = 0;
            for (var j = 0; j < word.size(); j++) {
                total += word[j].width;
            }
            var x = used > 0 ? used + space : 0;
            if (used > 0 && x + total > room) {
                lines.add(line);
                line = new RichLine();
                line.indent = indent;
                x = 0;
            }
            for (var j = 0; j < word.size(); j++) {
                var run = word[j];
                // Only a word too wide for a whole line gets here with no room left: split it.
                while (x + run.width > room) {
                    var n = fitting(dc, run, room - x);
                    if (n > 0) {
                        var head = new Run(dc, trimEnd(run.text.substring(0, n) as String), run.style);
                        head.x = x;
                        line.runs.add(head);
                        run = new Run(dc, run.text.substring(n, run.text.length()) as String, run.style);
                    }
                    lines.add(line);
                    line = new RichLine();
                    line.indent = indent;
                    x = 0;
                }
                run.x = x;
                var last = line.runs.size() > 0 ? line.runs[line.runs.size() - 1] : null;
                if (j == 0 && last != null && last.style == run.style && run.style != Run.CODE) {
                    // One longer piece is quicker to draw than separate words.
                    last.text += " " + run.text;
                    last.width = x + run.width - last.x;
                } else {
                    line.runs.add(run);
                }
                x += run.width;
            }
            used = x;
        }
        if (line.runs.size() > 0) {
            lines.add(line);
        }
    }

    function trimEnd(s as String) as String {
        var n = s.length();
        while (n > 1 && (s.substring(n - 1, n) as String).equals(" ")) {
            n--;
        }
        return s.substring(0, n) as String;
    }

    //! How many characters of a run fit, preferring to stop after a space. Can be 0 part-way along a line.
    function fitting(dc as Dc, run as Run, room as Number) as Number {
        var font = run.font();
        var pad = run.style == Run.CODE ? 8 : 0;
        var n = run.text.length();
        while (n > 0 && dc.getTextWidthInPixels(run.text.substring(0, n) as String, font) + pad > room) {
            n--;
        }
        if (n > 0 && n < run.text.length()) {
            var cut = lastSpace(run.text, n);
            if (cut < n) {
                n = cut + 1;
            }
        }
        return n;
    }

    //! Draw a line whose box starts at y, at a brightness from 0 to 1.
    function draw(dc as Dc, line as RichLine, left as Number, y as Number, light as Float) as Void {
        var color = Ui.dim(Ui.TEXT, light);
        var muted = Ui.dim(Ui.MUTED, light);
        var middle = y + line.height / 2;
        if (line.code != null) {
            Ui.text(dc, left + 2, middle, Rez.Fonts.Mono22, color, line.code as String, Ui.LEFT);
            return;
        }
        if (line.marker != null) {
            if ((line.marker as String).equals("-")) {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(left + 7, middle + 1, 4);
            } else {
                Ui.text(dc, left, middle, Rez.Fonts.Regular28, muted, line.marker as String, Ui.LEFT);
            }
        }
        for (var i = 0; i < line.runs.size(); i++) {
            var run = line.runs[i];
            var x = left + line.indent + run.x;
            if (run.style == Run.CODE) {
                Ui.pill(dc, x, middle - 16, run.width, 32, 8, Ui.dim(Ui.SURFACE, light));
                x += 4;
            }
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, middle, run.font(), run.text, Ui.LEFT as TextJustification);
        }
    }
}
