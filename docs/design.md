# Design spec

Screen: 416 x 416, round, centre (208, 208). Positions are x, y, width, height in pixels from the top left. `design/screens/` has each screen at actual size. If this file and the images disagree, follow the images.

## Colours
| Use | Hex |
|---|---|
| Background | `#000000` |
| Main text | `#F5F3EE` |
| Secondary list item | `#C4BEB4` |
| Muted text, icons | `#A39D93` |
| Faintest list item | `#8F897F` |
| Raised surface | `#22211F` |
| Accent: cursor, send only | `#D97757` |
| Icon on accent | `#1C0F09` |
| START marker | `#7A746A` |

## Type
Newsreader Regular for the greeting and screen titles. Inter for everything else, including typed text and replies. JetBrains Mono for code. The mockup uses many sizes; on the watch, merge to about four fonts to save memory. Suggested: Newsreader 48 and 35, Inter Medium 29, Inter Regular 25.

## Shared parts
- **Logo:** two glowing arcs circling each other, from yellow through coral to pink (option D in `design/explorations/logos.png`). It replaces the ring symbol in the original mockups. Drawn by `watch/tools/make_art.py`.
- **START marker:** short arc on a 199 px radius beside the START button, from (373, 96) to (389, 124), 5 px wide, round ends.
- **List** (Quick asks, Chats, Follow up): title in Newsreader 38 at 78, 82, 260, 50. Selected row is a pill at 36, 154, 344, 84, radius 42, raised surface, Inter Medium 30. Next row is plain text at y 246, height 66, size 28. The one after is at y 314, height 60, size 26, faintest colour. Items slide through these slots with the finger and stop with one in the pill; the previous item takes the title's place.

## Screens
**Home:** logo in a 66 px box centred at 208, 80. "Good evening" Newsreader 50 at y 114, height 62 (changes with time of day). Input pill 34, 196, 348, 84, radius 42, with muted "Ask anything" at left (30 px padding) and a 34 px keyboard icon at right. "Quick" and "Chats" as plain text, size 26, in two 120 px halves of 88, 292, 240, 72.

**Keyboard:** two layouts, switched with a 34 px keyboard icon. The choice is remembered and typed text is kept. Both have a text line in Inter 28 with a 3 x 36 accent cursor; long text shows its end, with a leading ellipsis. Positions are in `watch/source/Keys.mc`.
- **Full (default):** QWERTY, 54 px high keys, radius 11, about 3 mm wide on the watch. A tap picks the nearest key, and a light bubble above it shows the letter. Bottom row: 123, space, Send. Icon at the bottom centre. See `design/explorations/keyboard-qwerty.png`.
- **Three letters per key:** the original design. Nine keys in a 3 x 3 grid from 32, 114, gap 8, key height 64, radius 24. Repeated taps within 900 ms cycle a key's letters. Bottom row: icon, delete, Send, 123.
- **Digits:** the same 3 x 3 grid, with 0 at the bottom left and "abc" to go back.
- Repeated taps on space give . , ? ! ' -
- Buttons: UP and DOWN choose a row, START enters it, UP and DOWN choose a key, START presses it, BACK leaves the row. With nothing highlighted, START sends.

**Thinking:** (replaces the original; see option 1 in `design/explorations/thinking.gif`) a ring of light 182 px from the centre, with a bright end, a tail fading to dark red, a soft glow and two faint rims, modelled on Garmin's own loader. One clockwise turn every 1.6 s. "Thinking" in Inter Medium 38 at the centre. It is one image, which the watch rotates; if that stutters or drains the battery, lower the frame rate or simplify it.

**Answer:** (replaces the original image; see option A in `design/explorations/answer-question.png`) the whole question in a bubble (at most 7 lines), raised surface, radius 26, Inter 25 with 31 px lines, right edge at 346, top at 48. Answer left-aligned from x 56, width 308, Inter 28, line height 38. Everything scrolls as one piece and follows the finger, glides after a flick and springs back at the ends. Markdown (see `design/explorations/answer-font.png`): bold and headings in Inter SemiBold 28; list markers muted, with wrapped lines indented; inline code in JetBrains Mono 25 on the raised surface; code blocks in JetBrains Mono 22, line height 30, 22 characters a line, on a raised surface with radius 14, wrapped lines indented by two. The reply button, a 60 px circle centred at y 340, follows the last line; START opens Follow up at any point. In a chat with several questions, "2 of 3" in muted 23 sits at y 24; A drag that starts at the top or end and pulls 45 px past it opens the previous or next question, with "Previous" or "Next" shown while pulling. UP and DOWN glide by 230 px and also change question at the ends.

**Follow up:** list: Type a reply, Tell me more, Shorter.

**Quick asks:** list: Explain simply, Define a word. (The images also show Translate, which is left out for now.) Each opens the keyboard, then sends its `mode`.

**Chats:** list of recent chat titles, newest first. When empty: "No chats yet", muted 28, centred.

**Phone not connected:** crossed-out phone icon 46 px at y 62, "No phone nearby" Newsreader 44 at y 118, "Move closer and open Garmin Connect" size 26 muted from y 178 on two lines, white pill "Try again" 103, 284, 210, 76, radius 38, dark text `#171614`.

**Glance:** only the middle strip is ours: app icon, "Ask anything" and the last question. Weather and Calendar are stand-ins for neighbouring system glances. The system controls the real strip's size, so adapt the layout to it.
