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
- **List** (Length, Chats, Follow up): title in Newsreader 38 at 78, 82, 260, 50. Selected row is a pill at 36, 154, 344, 84, radius 42, raised surface, Inter Medium 30. Next row is plain text at y 246, height 66, size 28. The one after is at y 314, height 60, size 26, faintest colour. Items slide through these slots with the finger and stop with one in the pill; the previous item takes the title's place.

## Screens
**Home:** logo in a 66 px box centred at 208, 80. "Good evening" Newsreader 50 at y 114, height 62 (changes with time of day). Input pill 34, 196, 348, 84, radius 42, with muted "Ask anything" at left (30 px padding) and a 34 px keyboard icon at right. "Chats" and "Length" as plain text, size 26, in two 120 px halves of 88, 292, 240, 72.

**Keyboard:** two layouts, switched with a 34 px keyboard icon. The choice is remembered and typed text is kept. Both have a text line in Inter 28 with a 3 x 36 accent cursor; long text shows its end, with a leading ellipsis. Positions are in `watch/source/Keys.mc`.
- **Full (default):** QWERTY, 54 px high keys, radius 11, about 3 mm wide on the watch. A tap picks the nearest key, and a light bubble above it shows the letter. Bottom row: 123, space, Send. Icon at the bottom centre. See `design/explorations/keyboard-qwerty.png`.
- **Three letters per key:** the original design. Nine keys in a 3 x 3 grid from 32, 114, gap 8, key height 64, radius 24. Repeated taps within 900 ms cycle a key's letters. Bottom row: icon, delete, Send, 123.
- **Digits:** the same 3 x 3 grid, with 0 at the bottom left and "abc" to go back.
- Repeated taps on space give . , ? ! ' -
- Buttons: UP and DOWN choose a row, START enters it, UP and DOWN choose a key, START presses it, BACK leaves the row. With nothing highlighted, START sends.

**Thinking:** (replaces the full-screen ring; see A in `design/explorations/loading.html`) happens in the chat. The question shows in its bubble as typed, and glides up from the end of the last answer. The logo, 52 px and turning once in 2.4 s, sits where the answer's first line will be. Then the watch buzzes, the tidied question replaces the typed one and the answer fades in line by line. BACK stops waiting and puts typed text back on the keyboard.

**Answer:** (replaces the original image; see option A in `design/explorations/answer-question.png`) the whole question in a bubble (at most 7 lines), raised surface, radius 26, Inter 25 with 31 px lines, right edge at 346, top at 48. Answer left-aligned from x 56, width 308, Inter 28, line height 38. Everything scrolls as one piece and follows the finger, glides after a flick and springs back at the ends. Markdown (see `design/explorations/answer-font.png`): bold and headings in Inter SemiBold 28; list markers muted, with wrapped lines indented; inline code in JetBrains Mono 25 on the raised surface; code blocks in JetBrains Mono 22, line height 30, 22 characters a line, on a raised surface with radius 14, wrapped lines indented by two. The reply button, a 60 px circle centred at y 340, follows the last line; START opens Follow up at any point. A chat is one long scroll (option A in `design/explorations/turns.html`): each question follows the last answer after a 52 px space, and the reply button comes after the newest. It opens on the newest turn; earlier ones load above it before the reader gets there. "2 of 3" in muted 23 at y 24 shows while scrolling and for 0.9 s after, with the lines behind it dimmed. Follow up is about the turn being read. UP and DOWN glide by 230 px.

**Follow up:** list: Type a reply, up to three questions suggested by the model, Tell me more, Shorter. Picking a suggestion sends it straight away.

**Length:** (replaces Quick asks, which the owner removed; the original images still show it) list: Short, Medium, Long. Opens on the current choice, which has a tick at x 328. Picking one saves it and returns Home. See `design/explorations/new-features.png`.

**Chats:** list of recent chat titles, newest first. While loading: the title, the empty pill with the 52 px turning logo in its centre, and two bars in the raised surface colour where the next rows go. When empty: "No chats yet", muted 28, centred. Picking one lights its row for 0.2 s and the chat slides in when ready; after 0.5 s a 44 px turning logo shows in the row at x 342. Holding a chat, or holding UP, opens Delete chat.

**Delete chat:** "Delete chat?" Newsreader 44 centred at y 108, the chat's title in muted 25 at y 164, white pill "Delete" 103, 204, 210, 76, radius 38, and "Cancel" in 28 at y 326. START deletes, BACK cancels. The chat leaves the list at once, and comes back with an error screen if the server could not delete it.

**Phone not connected:** crossed-out phone icon 46 px at y 62, "No phone nearby" Newsreader 44 at y 118, "Move closer and open Garmin Connect" size 26 muted from y 178 on two lines, white pill "Try again" 103, 284, 210, 76, radius 38, dark text `#171614`.

**Glance:** only the middle strip is ours: app icon, "Ask anything" and the last question. Weather and Calendar are stand-ins for neighbouring system glances. The system controls the real strip's size, so adapt the layout to it.
