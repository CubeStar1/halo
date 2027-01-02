import Toybox.Graphics;
import Toybox.Lang;

//! One question and its answer inside the chat. Holds the laid out text only while it is near the screen.
class TurnBlock {
    static const FADE_MS = 730;
    private const LEFT = 56;
    private const WIDTH = 308;
    private const CODE_PAD = 5;
    private const MAX_QUESTION = 7;

    var answer as Answer;
    //! Where it starts in the chat, before scrolling.
    var top as Number = 0;

    private var _question as Array<String> = [] as Array<String>;
    private var _bubbleWidth as Number = 0;
    private var _lines as Array<RichLine>?;
    //! Top of each line, counted from the top of the block.
    private var _tops as Array<Number> = [] as Array<Number>;

    function initialize(answer_ as Answer) {
        answer = answer_;
    }

    //! End of the block in the chat.
    function bottom() as Number {
        return top + answer.height;
    }

    //! Lay out the text, if that is not done already, and measure it.
    function prepare(dc as Dc) as Void {
        if (_lines != null) {
            return;
        }
        _question = Ui.wrap(dc, answer.question, Rez.Fonts.Regular25, 232);
        if (_question.size() > MAX_QUESTION) {
            _question = _question.slice(0, MAX_QUESTION);
            _question[MAX_QUESTION - 1] += "\u2026";
        }
        _bubbleWidth = 0;
        for (var i = 0; i < _question.size(); i++) {
            var w = dc.getTextWidthInPixels(_question[i], Ui.font(Rez.Fonts.Regular25)) + 44;
            _bubbleWidth = w > _bubbleWidth ? w : _bubbleWidth;
        }

        var lines = Markdown.layout(dc, answer.body, WIDTH);
        var tops = [] as Array<Number>;
        var y = 48 + bubbleHeight() + 11;
        for (var i = 0; i < lines.size(); i++) {
            y += i > 0 ? lines[i].gap : (lines[i].code != null ? CODE_PAD + 1 : 0);
            tops.add(y);
            y += lines[i].height;
        }
        _lines = lines;
        _tops = tops;
        answer.height = y;
    }

    //! Free the laid out text. The height is kept.
    function drop() as Void {
        _lines = null;
        _tops = [] as Array<Number>;
        _question = [] as Array<String>;
    }

    private function bubbleHeight() as Number {
        return _question.size() * 31 + 22;
    }

    //! Draw at a scroll position. `fade` from 0 to 1 dims lines at the top edge, to make room for the count.
    //! `age` is the time in ms since the answer arrived: its lines appear one after the other.
    function draw(dc as Dc, scroll as Number, fade as Float, age as Number) as Void {
        var lines = _lines;
        var shift = scroll - top;
        if (lines == null || shift > answer.height || shift < -416) {
            return;
        }
        drawQuestion(dc, 48 - shift, fade);
        drawCodeBackgrounds(dc, lines, shift, age);
        for (var i = 0; i < lines.size(); i++) {
            var y = _tops[i] - shift;
            if (y >= 416) {
                break;
            }
            if (y + lines[i].height > 0) {
                Markdown.draw(dc, lines[i], LEFT, y, light(y + lines[i].height / 2, fade) * arrived(i, age));
            }
        }
    }

    private function drawQuestion(dc as Dc, y as Number, fade as Float) as Void {
        if (y + bubbleHeight() <= 0 || y >= 416) {
            return;
        }
        var left = 346 - _bubbleWidth;
        var surface = Ui.dim(Ui.SURFACE, light(y + bubbleHeight() - 26, fade));
        Ui.pill(dc, left, y, _bubbleWidth, bubbleHeight(), 26, surface);
        for (var i = 0; i < _question.size(); i++) {
            var middle = y + 27 + 31 * i;
            var color = Ui.dim(Ui.TEXT, light(middle, fade));
            Ui.text(dc, left + 22, middle, Rez.Fonts.Regular25, color, _question[i], Ui.LEFT);
        }
    }

    //! The background of a code block goes behind all of its lines, on or off screen.
    private function drawCodeBackgrounds(dc as Dc, lines as Array<RichLine>, shift as Number,
            age as Number) as Void {
        var i = 0;
        while (i < lines.size()) {
            if (lines[i].code == null) {
                i++;
                continue;
            }
            var from = _tops[i];
            var color = Ui.dim(Ui.SURFACE, arrived(i, age));
            do {
                i++;
            } while (i < lines.size() && lines[i].code != null && lines[i].gap == 0);
            var to = _tops[i - 1] + lines[i - 1].height;
            if (to + CODE_PAD > shift && from - CODE_PAD < shift + 416) {
                Ui.pill(dc, 47, from - CODE_PAD - shift, 313, to - from + 2 * CODE_PAD, 14, color);
            }
        }
    }

    //! How far line i has faded in. All are done by FADE_MS.
    private function arrived(i as Number, age as Number) as Float {
        var part = (age - 60 * (i > 8 ? 8 : i)) / 250.0;
        return part < 0 ? 0.0 : (part > 1 ? 1.0 : part);
    }

    //! How bright a line centred at y is: dark at the count, full by y 70.
    private function light(y as Number, fade as Float) as Float {
        var part = (y - 34) / 36.0;
        part = part < 0 ? 0.0 : (part > 1 ? 1.0 : part);
        return 1 - fade * (1 - part);
    }
}
