import Toybox.Lang;

//! One key on the keyboard.
class Key {
    enum { TYPE, DELETE, SEND, DIGITS, SWAP }

    var action as Number;
    //! For TYPE: the characters it gives. More than one means repeated taps cycle through them.
    var chars as String;
    var label as String;
    var x as Number;
    var y as Number;
    var w as Number;
    var h as Number;

    function initialize(action_ as Number, chars_ as String, label_ as String, x_ as Number, y_ as Number,
            w_ as Number, h_ as Number) {
        action = action_;
        chars = chars_;
        label = label_;
        x = x_;
        y = y_;
        w = w_;
        h = h_;
    }

    function centerX() as Number {
        return x + w / 2;
    }

    function centerY() as Number {
        return y + h / 2;
    }
}

typedef KeyRows as Array<Array<Key> >;

//! Key positions for each layout.
module Keys {
    const SPACE = " .,?!'-";

    function qwerty() as KeyRows {
        var rows = [
            letters("qwertyuiop", 17, 134, 38.2, 34),
            letters("asdfghjkl", 26, 192, 40.5, 36),
            letters("zxcvbnm", 33, 250, 43.0, 39)
        ] as KeyRows;
        rows[2].add(new Key(Key.DELETE, "", "", 336, 250, 45, 54));
        rows.add([
            new Key(Key.DIGITS, "", "123", 98, 312, 52, 50),
            new Key(Key.TYPE, SPACE, "space", 154, 312, 108, 50),
            new Key(Key.SEND, "", "", 267, 312, 50, 50)
        ] as Array<Key>);
        rows.add([new Key(Key.SWAP, "", "", 180, 367, 56, 38)] as Array<Key>);
        return rows;
    }

    function multiTap() as KeyRows {
        var rows = grid(["abc", "def", "ghi", "jkl", "mno", "pqrs", "tuv", "wxyz", SPACE] as Array<String>);
        rows[2][2].label = "space";
        rows.add(bottom(new Key(Key.SWAP, "", "", 80, 334, 56, 56), "123"));
        return rows;
    }

    function digits() as KeyRows {
        var rows = grid(["1", "2", "3", "4", "5", "6", "7", "8", "9"] as Array<String>);
        rows.add(bottom(new Key(Key.TYPE, "0", "0", 80, 334, 56, 56), "abc"));
        return rows;
    }

    function letters(chars as String, x as Number, y as Number, pitch as Float, w as Number) as Array<Key> {
        var row = [] as Array<Key>;
        for (var i = 0; i < chars.length(); i++) {
            var c = chars.substring(i, i + 1) as String;
            row.add(new Key(Key.TYPE, c, c, x + (i * pitch).toNumber(), y, w, 54));
        }
        return row;
    }

    function grid(chars as Array<String>) as KeyRows {
        var rows = [] as KeyRows;
        for (var r = 0; r < 3; r++) {
            var row = [] as Array<Key>;
            for (var c = 0; c < 3; c++) {
                var s = chars[r * 3 + c];
                row.add(new Key(Key.TYPE, s, s, 32 + 120 * c, 114 + 72 * r, 112, 64));
            }
            rows.add(row);
        }
        return rows;
    }

    function bottom(first as Key, digitsLabel as String) as Array<Key> {
        return [
            first,
            new Key(Key.DELETE, "", "", 140, 334, 56, 56),
            new Key(Key.SEND, "", "", 220, 334, 56, 56),
            new Key(Key.DIGITS, "", digitsLabel, 282, 342, 52, 40)
        ] as Array<Key>;
    }
}
