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
| Accent: ring, cursor, send only | `#D97757` |
| Icon on accent | `#1C0F09` |
| START marker | `#7A746A` |

## Type
Newsreader Regular for headings, typed text and replies. Inter Regular/Medium for controls. The mockup uses many sizes; on the watch, merge to about four fonts to save memory. Suggested: Newsreader 48 and 35, Inter Medium 29, Inter Regular 25.

## Shared parts
- **Ring symbol:** 44-unit box. Arc of radius 17, stroke 5, round ends, open at the upper right from about 0 to 40 degrees above horizontal, with a centre dot of radius 5.
- **START marker:** short arc on a 199 px radius beside the START button, from (373, 96) to (389, 124), 5 px wide, round ends.
- **List** (Quick asks, Chats, Follow up): title in Newsreader 38 at 78, 82, 260, 50. Selected row is a pill at 36, 154, 344, 84, radius 42, raised surface, Inter Medium 30. Next row is plain text at y 246, height 66, size 28. The one after is at y 314, height 60, size 26, faintest colour. Scrolling moves items through these slots; the previous item takes the title's place.

## Screens
**Home:** ring 42 px at 187, 62. "Good evening" Newsreader 50 at y 114, height 62 (changes with time of day). Input pill 34, 196, 348, 84, radius 42, with muted "Ask anything" at left (30 px padding) and a 34 px keyboard icon at right. "Quick" and "Chats" as plain text, size 26, in two 120 px halves of 88, 292, 240, 72.

**Keyboard:** text line 73, 46, 270, 58, Newsreader 35, with a 3 x 36 accent cursor. Nine keys in a 3 x 3 grid from 32, 114, total width 352, gap 8, key height 64, radius 24: abc def ghi / jkl mno pqrs / tuv wxyz space. Repeated taps within 900 ms cycle a key's letters. Delete icon 140, 334, 56, 56. Send circle 220, 334, 56, 56 in accent. START also sends. Long text shows its end, with a leading ellipsis. Not designed yet: digits and punctuation (suggest long press).

**Thinking:** ring 104 px, one turn every 1.6 s, with "Thinking" size 29 muted, 30 px below; the pair is centred. Lower the frame rate if it drains the battery or stutters.

**Answer:** question bubble 73, 42, 270, 50, radius 25, raised surface, size 23, cut with an ellipsis. Reply left-aligned from 50, 108, width 322, Newsreader 34, line height 42. Reply button 178, 332, 60, 60, circular. Long replies scroll with UP/DOWN; keep lines inside the round edge.

**Follow up:** list: Type a reply, Tell me more, Shorter.

**Quick asks:** list: Explain simply, Translate, Define a word. Each opens the keyboard, then sends its `mode`.

**Chats:** list of recent chat titles, newest first. Not designed yet: the empty state (suggest "No chats yet" in the list title style).

**Phone not connected:** crossed-out phone icon 46 px at y 62, "No phone nearby" Newsreader 44 at y 118, "Move closer and open Garmin Connect" size 26 muted from y 178 on two lines, white pill "Try again" 103, 284, 210, 76, radius 38, dark text `#171614`.

**Glance:** only the middle strip is ours: ring, "Ask anything" and the last question. Weather and Calendar are stand-ins for neighbouring system glances. The system controls the real strip's size, so adapt the layout to it.
